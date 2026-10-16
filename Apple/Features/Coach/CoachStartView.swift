import SwiftUI

// The AI Coach start screen (src/components/coach/CoachStart.tsx, the web's /coach), laid out like
// a chat app's: the Chat | Study switch in the bar; the greeting centred, a short list of actions
// above the composer, and the composer at the bottom, where it stays in a conversation.
//   Chat: the general Coach. Sending, or a starter, opens the Chat with that message (C-06, C-07).
//   The + menu's Attach question puts a bank question on the composer; sent alone it opens the
//   Chat about that question, and with words it goes as their first line (C-08, C-09).
//   Study: sending opens the best matching session, or the attached question's; with files or a
//   question added, as a new conversation that starts with the message and them; with no session
//   to match, the Chat answers it (C-29). Mock interview: sending starts setup with it as the first
//   message; its voice button starts setup in voice, with the message if one is typed (C-32).
//   Chat's and Study's voice is the web's GPT-Live, deferred this round: their voice button shows
//   the web's own unavailable state (dimmed, "Voice isn't available right now. You can keep
//   typing."), as the web does where live voice can't run.
//
// Header (clemente, 2026-10-16, after ChatGPT's iOS app: the Coach took too much room): on every
// width the system bar holds the Chat | Study switch as its centre item (on iPhone after a leading
// Chats button, CoachChatsSheet.swift), with no visible title
// ("AI Coach" stays the navigation title for VoiceOver, the back menu and the Mac window), New
// conversation as its trailing item, then the profile's initials on iPhone; the role ("Preparing
// for") is set in Profile and settings, not on this page (clemente, 2026-10-15). At accessibility
// sizes the switch drops back into the page as its first row. The greeting, the starters directly
// above the composer (within thumb reach), and the composer with the disclaimer under it keep the
// web's order; the composer sits in the bottom safe-area inset above the tab bar and the keyboard,
// as every composer does, and the screen scrolls under it when the greeting and rows don't fit
// (the web's short-screen rule). Nothing is hidden or reordered.
// iPad and Mac: the 760 pt column stays, with the starters just above the composer as on the web.
// Layout: the page is at least the screen's height, and Spacers above and below the greeting share
// what's left, so it sits centred and the starters stay just above the composer (the web's
// `margin-top: auto`); nothing is measured, so a switch moves nothing below the greeting.
// Native touches: New conversation as its own glass bar item; the web's Chat | Study switch
// (CoachSwitch.tsx, C-02) is the system's segmented control in the bar, tinted Bankers' Green,
// with a selection haptic; the composer in the system's safe-area bar, with the scroll
// edge effect in place of a painted fade.

/// The AI Coach start screen: the AI Coach destination's root.
struct CoachStartView: View {
    /// Opens a study session (the web's `openLesson`, App.tsx): the shell passes it, as the web's
    /// App does, so every place that opens a session opens it the same way.
    let onOpenLesson: (String) -> Void
    /// New conversation's fresh start (App.tsx `newConversation`): the composer takes focus when
    /// the screen first shows.
    let focusComposer: Bool

    @AppStorage(CoachMode.coachTab.key) private var tab: CoachMode.CoachTab = CoachMode.coachTab.fallback
    @AppStorage(CoachMode.sessionType.key) private var type: CoachMode.SessionType = CoachMode.sessionType.fallback
    @State private var draft = ""
    @State private var notice = ""
    @State private var picking = false
    @State private var importing = false
    @State private var attached: CoachMode.Attached?
    /// Files from Add files, sent with the next Chat or Study message. Mock has no use for them, so
    /// there they stay staged but hidden.
    @State private var files: [CoachBridge.CoachFile] = []
    /// The action rows rise in once, on the first view; after that a switch only crossfades them.
    @State private var rise = true
    /// Bumped on leaving, so coming back is a first view again (the web remounts CoachStart).
    @State private var visit = 0
    @State private var speech = SpeechRecognizer()
    @State private var viewport: CGFloat = 0
    /// Kept at the end, so the starters sit on the composer (see `viewport`'s change).
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var width: CGFloat = 0
    @FocusState private var field: Bool
    /// focusComposer is used once per mount, not on every return to the screen.
    @State private var focusUsed = false

    init(onOpenLesson: @escaping (String) -> Void, focusComposer: Bool = false) {
        self.onOpenLesson = onOpenLesson
        self.focusComposer = focusComposer
    }

    @Environment(\.content) private var catalog
    @Environment(Router.self) private var router
    @Environment(CoachBridge.self) private var bridge
    @Environment(RoleStore.self) private var roles
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.shellNewConversation) private var newConversation

    private var mode: CoachMode {
        guard tab == .sessions else { return .ask }
        switch type {
        case .study: return .study
        case .mock: return .mock
        }
    }

    private var text: String {
        (speech.listening ? speech.transcript : draft).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The web's workspace gutter: 12 pt on phones, clamp(28px, 3.5vw, 64px) wider.
    private var gutter: CGFloat { regular ? min(64, max(28, width * 0.035)) : 12 }

    /// The switch is the bar's centre item, unless the text is at an accessibility size.
    private var switchInBar: Bool { !typeSize.isAccessibilitySize }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if !switchInBar {
                    modeSwitch
                        .controlSize(.large)
                        .frame(maxWidth: regular ? 320 : .infinity)
                        .padding(.top, regular ? 12 : 4)
                        .padding(.bottom, 12)
                }
                intro
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(mode.name)
            }
            // Fills the screen when it all fits, so the starters sit just above the composer.
            .frame(maxWidth: 1120, minHeight: viewport, alignment: .top)
            .padding(.horizontal, gutter)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.containerSize.height - geometry.contentInsets.top - geometry.contentInsets.bottom
        } action: { old, height in
            viewport = max(0, height)
            // The keyboard or a growing draft shrinks the room through the bar's inset, which no
            // scroll anchor follows: the end comes back into view, so the starters keep sitting on
            // the composer and the greeting scrolls off the top, never a starter cut under the bar.
            // Only on shrinking, so an interactive keyboard swipe isn't fought while it drags.
            if height < old { position.scrollTo(edge: .bottom) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        // Opens at the end too: at large text sizes the page is taller than the screen.
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom, spacing: 0) { dock }
        .background(.page)
        .navigationTitle("AI Coach")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if switchInBar {
                // The prototype's 148 pt capsule (design bb5510e), after ChatGPT's Chat | Work switch.
                ToolbarItem(placement: .principal) { modeSwitch.frame(width: 148) }
            }
            if let newConversation {
                NewConversationItem(action: newConversation)
            }
            #if os(iOS)
            // iPhone: Chats leading, where ChatGPT keeps its sidebar (design bb5510e); iPad and Mac
            // have the system sidebar.
            if !regular {
                ToolbarItem(placement: .topBarLeading) { CoachChatsButton(onOpenLesson: onOpenLesson) }
            }
            // The tab root's profile initials on iPhone, a fixed space after New conversation.
            if !regular {
                ToolbarSpacer(.fixed, placement: .primaryAction)
                ProfileBarItem()
            }
            #endif
        }
        #if os(iOS)
        // iPhone: while the field is focused the tab bar gets out of the way; letting the field go
        // (the keyboard swiped down) brings it back with the draft kept (clemente, 2026-10-16: "make
        // the bottom bar disappear, and if you need it should open up").
        .toolbarVisibility(!regular && field ? .hidden : .automatic, for: .tabBar)
        #endif
        .environment(\.coachActionsRise, rise)
        .composerFileImporter(isPresented: $importing, files: $files, text: text, notice: $notice, field: $field)
        .task {
            if focusComposer, !focusUsed {
                focusUsed = true
                // The web focuses on the next frame, once the remounted composer is in place.
                await Task.yield()
                field = true
            }
            // The rows' first rise is over (the web clears it when their animations end).
            try? await Task.sleep(for: .milliseconds(400))
            rise = false
        }
        // Leaving is the web's unmount: the mic stops, and coming back starts fresh on the
        // remembered tab and type.
        .onDisappear {
            speech.stop()
            field = false
            rise = true
            visit += 1
            draft = ""
            notice = ""
            picking = false
            attached = nil
            files = []
        }
    }

    // MARK: Header (C-01)

    /// The web's Chat | Study switch (CoachSwitch.tsx, C-02) as the system's segmented control,
    /// named "AI Coach" as the web's tab bar is. The system gives the arrow keys and VoiceOver's
    /// selected state.
    private var modeSwitch: some View {
        Picker("AI Coach", selection: Binding(get: { tab }, set: { showTab($0) })) {
            Text("Chat").tag(CoachMode.CoachTab.chat)
            Text("Study").tag(CoachMode.CoachTab.sessions)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .tint(.brand)
        .sensoryFeedback(.selection, trigger: tab)
    }

    // MARK: Greeting and actions (C-05, C-06)

    /// The greeting centred in the room above the actions, which sit just above the composer, as in
    /// ChatGPT's app (clemente, 2026-10-16).
    private var intro: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            CoachGreeting(mode: mode, role: roles.role)
            Spacer(minLength: 0)
            actions
        }
        .frame(maxWidth: 760, alignment: .top)
        .padding(.top, Self.introTop)
        .frame(maxWidth: .infinity)
    }

    /// The greeting's least distance below the header (`padding-top: 32px`).
    nonisolated static let introTop: CGFloat = 32

    @ViewBuilder private var actions: some View {
        Group {
            if tab == .chat {
                ActionList(title: "Suggestions", hideTitle: true, arrangement: .row) {
                    ActionRow(icon: "list.clipboard", title: "Build a prep plan") {
                        bridge.openCoach(.ask(text: Self.prepPlan(roles.role)))
                    }
                    ActionRow(icon: "target", title: "Quiz a weak area") {
                        bridge.openCoach(.ask(text: "Quiz a weak area"))
                    }
                    ActionRow(icon: "lucide.users-round", title: "Run a mock drill", action: mockDrill)
                }
            } else {
                // While dictating, the list waits for the words to settle.
                JumpBackIn(
                    type: type,
                    query: speech.listening ? draft.trimmingCharacters(in: .whitespacesAndNewlines) : text,
                    onOpenLesson: onOpenLesson
                )
                .id(type)
            }
        }
        .id("\(tab.rawValue)-\(visit)")
    }

    // MARK: Dock (C-07 to C-10, C-17, C-18, C-54)

    private var dock: some View {
        VStack(spacing: 0) {
            composer
            Text("AI Coach can make mistakes. Double-check important answers.")
                .font(.custom(TextStyle.Weight.regular.postScriptName, size: 12, relativeTo: .caption))
                .foregroundStyle(.cardBody)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
        .frame(maxWidth: 760)
        .padding(.horizontal, gutter)
        .padding(.bottom, regular ? 20 : 12)
        .frame(maxWidth: .infinity)
    }

    private var composer: some View {
        AIComposer(
            value: speech.listening ? speech.transcript : draft,
            onChange: { value in
                draft = value
                notice = ""
            },
            onSend: send,
            label: "\(mode.name) message",
            placeholder: Self.placeholder(mode, attached: attached != nil),
            field: $field,
            dictating: speech.listening,
            level: { speech.level() },
            onDictate: {
                if speech.listening {
                    speech.stop()
                    draft = speech.transcript
                } else {
                    speech.start(from: draft)
                }
            },
            onVoice: {
                // Read the words before stopping: `text` reads the draft once listening ends.
                let text = self.text
                speech.stop()
                // Only Mock's voice runs natively (the setup's speech in and out); Chat's and
                // Study's are GPT-Live, so their button is unavailable (`voiceReady` below).
                guard mode == .mock else { return }
                CoachMode.openMockSetup(message: text.isEmpty ? nil : text, voice: true, router: router)
            },
            voiceReady: mode == .mock && SpeechRecognizer.speechSupported && SpeechVoice.voiceSupported,
            actions: Self.menu(
                mode,
                addFiles: { importing = true },
                attach: { picking = true },
                browse: { router.open(.mockHome) }
            ),
            error: notice.isEmpty ? speech.error : notice,
            mode: tab == .sessions
                ? AnyView(SessionPicker(value: type) { pick($0) })
                : nil,
            attachment: attachment,
            sendEmpty: mode == .ask && attached != nil,
            popover: picking
                ? AnyView(QuestionPopover(note: "It goes with your next message. Its answer stays hidden.") { picked in
                    picking = false
                    guard let picked else { return }
                    attached = CoachMode.Attached(question: picked, open: false, shown: false)
                    field = true
                })
                : nil,
            // The ChatGPT-like pill (design 98cd0e4): Surface with a hairline everywhere here, and
            // one row on the Chat tab. It keys to the tab and text size only, never to an attachment
            // or the picker, so nothing jumps under a tap (an attachment adds its own row above).
            style: .surface,
            oneRow: tab == .chat && !typeSize.isAccessibilitySize
        )
    }

    /// The attached question (showing its answer tells the Coach) and the staged files; Mock shows
    /// neither.
    private var attachment: AnyView? {
        guard mode != .mock, attached != nil || !files.isEmpty else { return nil }
        return AnyView(VStack(alignment: .leading, spacing: 6) {
            if let current = attached {
                AttachedQuestion(
                    question: current.question,
                    open: current.open,
                    onToggle: {
                        attached?.open.toggle()
                        attached?.shown = true
                    },
                    onRemove: {
                        attached = nil
                        field = true
                    }
                )
            }
            ComposerFileChips(files: $files, notice: $notice, field: $field)
        })
    }

    // MARK: Actions

    private func showTab(_ next: CoachMode.CoachTab) {
        tab = next
        notice = ""
    }

    private func pick(_ next: CoachMode.SessionType) {
        type = next
        notice = ""
    }

    /// The Coach's own mock drill is the structured Mock interview here: Study with Mock interview
    /// picked, and the field focused; nothing is sent (C-52).
    private func mockDrill() {
        pick(.mock)
        showTab(.sessions)
        field = true
    }

    private func send() {
        // Read the words before stopping: `text` reads the draft once listening ends.
        let text = self.text
        speech.stop()
        let outcome = Self.outcome(mode: mode, text: text, files: files, attached: attached, in: catalog)
        // A send that opens another screen lets go of the field first: a focus left set while the
        // Chat is pushed came back stale, and the next tap raised the keyboard without its inset
        // (P-85). A notice keeps the student typing here.
        if case .notice = outcome {} else { field = false }
        switch outcome {
        case .notice(let message):
            notice = message
        case .coach(let request):
            bridge.openCoach(request)
        case .lesson(let id):
            onOpenLesson(id)
        case .study(let lesson, let message, let files, let attached):
            CoachMode.openStudy(lesson, message: message, files: files, attached: attached, router: router)
        case .mockSetup(let message):
            CoachMode.openMockSetup(message: message, router: router)
        }
    }

    // MARK: Rules (pinned by CoachStartTests)

    /// What sending does.
    enum SendOutcome: Equatable, Sendable {
        /// The status line says why nothing was sent.
        case notice(String)
        /// The Chat opens with this request.
        case coach(CoachBridge.CoachRequest)
        /// The study session opens as the tutor starts it.
        case lesson(String)
        /// The study session opens as a new conversation that starts with these.
        case study(lesson: String, message: String, files: [CoachBridge.CoachFile], attached: CoachMode.Attached?)
        /// A new mock's setup opens with this as the student's first message.
        case mockSetup(message: String)
    }

    /// The web's `send` and `study` (voice aside): `text` is the trimmed message.
    nonisolated static func outcome(
        mode: CoachMode,
        text: String,
        files: [CoachBridge.CoachFile],
        attached: CoachMode.Attached?,
        in catalog: Catalog
    ) -> SendOutcome {
        switch mode {
        case .ask:
            if let attached, text.isEmpty, files.isEmpty {
                return .coach(.question(id: attached.question.id, answerShown: attached.shown))
            }
            let message = [attached.map { "\($0.question.number) · \($0.question.q)" }, text]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: "\n\n")
            if CoachBridge.tooLarge(message, files) { return .notice(CoachBridge.TOO_LARGE) }
            return .coach(.ask(text: message, files: files))
        case .mock:
            return .mockSetup(message: text)
        case .study:
            // The attached question's session, else the best match (an attached question's empty
            // lesson counts as none, as the web's `!lesson`).
            let lesson = attached.map(\.question.lesson)
                ?? Sessions.matchingLessons(text, in: catalog).first?.id
            guard let lesson, !lesson.isEmpty else {
                if text.isEmpty { return .notice("Type a topic to study, or pick a session above.") }
                if CoachBridge.tooLarge(text, files) { return .notice(CoachBridge.TOO_LARGE) }
                return .coach(.ask(text: text, files: files))
            }
            if files.isEmpty && attached == nil { return .lesson(lesson) }
            if CoachBridge.tooLarge(text, files) { return .notice(CoachBridge.TOO_LARGE) }
            return .study(lesson: lesson, message: text, files: files, attached: attached)
        }
    }

    /// The Build a prep plan starter's message.
    nonisolated static func prepPlan(_ role: String) -> String {
        "Build a \(role) interview preparation plan."
    }

    /// With a question attached (Chat or Study) the field asks about it (C-54).
    nonisolated static func placeholder(_ mode: CoachMode, attached: Bool) -> String {
        attached && mode != .mock ? "Ask about this question" : mode.placeholder
    }

    /// The + menu: Add files and Attach question in Chat and Study; Mock's library in Mock, since
    /// Study's sessions are all one See all away above the list and Mock's aren't (C-10).
    static func menu(
        _ mode: CoachMode,
        addFiles: @escaping @MainActor () -> Void,
        attach: @escaping @MainActor () -> Void,
        browse: @escaping @MainActor () -> Void
    ) -> [ComposerAction] {
        mode == .mock
            ? [ComposerAction(icon: "lucide.users-round", label: "Browse all interviews", action: browse)]
            : [ComposerAction.addFiles(addFiles), ComposerAction.attachQuestion(attach)]
    }
}

// MARK: - Action list (shared with SessionListsView)

extension EnvironmentValues {
    /// The start screen's first view: its action rows rise in, 30 ms apart.
    @Entry var coachActionsRise: Bool = false
}

/// A short list of actions above the composer, like ChatGPT's starters (design 98cd0e4): a 13 pt
/// heading with an optional action at its end (Study's See all), then the actions as quiet chips:
/// Chat's three share one row (`.row`), Study's and Mock's scroll sideways (`.rail`), and at
/// accessibility sizes they stack in a column so none is cut at the screen's edge. A row's chips
/// share the tallest one's height, so no title is clipped. `hideTitle` names it for VoiceOver only,
/// when the chips speak for themselves; `empty` replaces the chips with a line (no match). It fades
/// in when it appears; on the start screen's first view its chips also rise in turn.
struct ActionList<Rows: View, Action: View>: View {
    enum Arrangement { case row, rail }

    let title: String
    let hideTitle: Bool
    let arrangement: Arrangement
    let empty: String?
    let rows: Rows
    let action: Action

    @Environment(\.coachActionsRise) private var rise
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var chipWidth: CGFloat = 175
    @State private var entered = false

    init(
        title: String,
        hideTitle: Bool = false,
        arrangement: Arrangement = .rail,
        empty: String? = nil,
        @ViewBuilder rows: () -> Rows,
        @ViewBuilder action: () -> Action
    ) {
        self.title = title
        self.hideTitle = hideTitle
        self.arrangement = arrangement
        self.empty = empty
        self.rows = rows()
        self.action = action()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !hideTitle {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(title)
                        .font(.custom(TextStyle.Weight.medium.postScriptName, size: 13, relativeTo: .footnote))
                        .foregroundStyle(.cardBody)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    action
                }
                .frame(minHeight: 24)
                .padding(.horizontal, 14)
                .padding(.bottom, 4)
            }
            if let empty {
                // `.coach-action-empty`: 12/14 padding, 13.5 pt Card Body.
                Text(empty)
                    .font(.inter(.regular, size: 13.5, relativeTo: .subheadline))
                    .foregroundStyle(.cardBody)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 12)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Group(subviews: rows) { subviews in
                    let chips = ForEach(Array(subviews.enumerated()), id: \.element.id) { index, row in
                        row
                            .frame(width: arrangement == .rail && !typeSize.isAccessibilitySize ? chipWidth : nil)
                            .opacity(rise && !entered ? 0 : 1)
                            .offset(y: rise && !entered && !reduceMotion ? 8 : 0)
                            .animation(
                                Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)
                                    .delay(Double(index) * 0.03),
                                value: entered
                            )
                    }
                    // Each arrangement is held at its ideal height, so a chip's flexible frame
                    // takes the tallest chip's height, not the page's spare room.
                    if typeSize.isAccessibilitySize {
                        VStack(spacing: 8) { chips }
                            .fixedSize(horizontal: false, vertical: true)
                    } else if arrangement == .row {
                        HStack(alignment: .top, spacing: 8) { chips }
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        ScrollView(.horizontal) {
                            HStack(alignment: .top, spacing: 8) { chips }
                                .fixedSize(horizontal: false, vertical: true)
                                .scrollTargetLayout()
                        }
                        .scrollTargetBehavior(.viewAligned)
                        .scrollIndicators(.hidden)
                        // Chips scroll past the page's gutter to the screen's edge.
                        .scrollClipDisabled()
                    }
                }
            }
        }
        .padding(.bottom, 10)
        .opacity(entered ? 1 : 0)
        .motion(Motion.reveal, value: entered)
        .onAppear { entered = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

extension ActionList where Action == EmptyView {
    init(
        title: String,
        hideTitle: Bool = false,
        arrangement: Arrangement = .rail,
        empty: String? = nil,
        @ViewBuilder rows: () -> Rows
    ) {
        self.init(title: title, hideTitle: hideTitle, arrangement: arrangement, empty: empty, rows: rows) { EmptyView() }
    }
}

/// One action as a chip (`.coach-act`, design 98cd0e4): a 20 pt muted icon above the title (beside
/// it at accessibility sizes), a meta line under the title, Bankers' Green for a suggestion and
/// muted for work in progress, on a flat Row fill with 18 pt corners and no border. Titles wrap
/// rather than truncate.
struct ActionRow: View {
    /// An `Image(icon:)` name: an SF Symbol, or the web's own Lucide glyph.
    let icon: String
    let title: String
    let meta: String?
    let suggestion: Bool
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 20

    init(
        icon: String,
        title: String,
        meta: String? = nil,
        suggestion: Bool = false,
        action: @escaping () -> Void
    ) {
        self.icon = icon
        self.title = title
        self.meta = meta
        self.suggestion = suggestion
        self.action = action
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
        Button(action: action) {
            layout {
                // Lucide at stroke 2 is SF medium.
                Image(icon: icon)
                    .font(.system(size: iconSize, weight: .medium))
                    .foregroundStyle(.iconMuted)
                    .frame(width: iconSize, height: iconSize)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.custom(TextStyle.Weight.medium.postScriptName, size: 15, relativeTo: .body))
                        .foregroundStyle(.inkStrong)
                    if let meta {
                        Text(meta)
                            .font(.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote))
                            .foregroundStyle(suggestion ? Color.brand : Color.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .frame(minHeight: 60)
        }
        .buttonStyle(ActionChipStyle())
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
    }
}

/// The chip's flat fill, a shade darker while pressed (`.coach-act:active`); only the fill changes.
private struct ActionChipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        configuration.label
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(configuration.isPressed ? Color.tab : Color.row, in: shape)
            .contentShape(shape)
    }
}

#Preview {
    let router = Router()
    let chats = ChatStore(fileURL: nil)
    NavigationStack {
        CoachStartView(onOpenLesson: { router.open(.studySession(lesson: $0)) })
    }
    .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
    .environment(router)
    .environment(CoachBridge(router: router, chats: chats))
    .environment(chats)
    .environment(ProgressStore(fileURL: nil))
    .environment(RoleStore(defaults: nil))
    .environment(GoalsStore(defaults: nil))
    .environment(LearnerStore(defaults: nil))
    .environment(AppearanceStore(defaults: nil))
}
