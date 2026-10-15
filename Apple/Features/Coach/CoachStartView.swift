import SwiftUI

// The AI Coach start screen (src/components/coach/CoachStart.tsx, the web's /coach), laid out like
// a chat app's: the title, the small Chat | Study switch and the role on top; then the greeting with
// a short list of actions under it, and the composer at the bottom, where it stays in a
// conversation.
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
// iPhone presentation, against the web at 375 px: the web's phone header puts "AI Coach" and the
// role on one row and the switch on a row under them (the Coach mark already drops below 400 px).
// Natively that header is the system navigation bar: "AI Coach" as the tab root's large title
// (collapsing on scroll, like the web's page heading), the role picker in the bar beside it, and
// New conversation as its own bar button after it (the web's phone top bar pencil); the switch
// keeps its own full-width row at the top of the screen. The greeting, the starters directly
// above the composer (within thumb reach), and the composer with the disclaimer under it keep the
// web's order; the composer sits in the bottom safe-area inset above the tab bar and the keyboard,
// as every composer does, and the screen scrolls under it when the greeting and rows don't fit
// (the web's short-screen rule). Nothing is hidden or reordered.
// iPad and Mac: the web's Laptop L header row (the title with its mark, the switch centred, the
// role at the end) moved into the system navigation bar, per Apple's guidelines, so the bar and its
// back button show at every depth: "AI Coach" is the bar title (the window title on the Mac) in
// place of the in-page h1, the switch is the bar's centre item on its own Surface track, and the
// role select and New conversation are its trailing items. At accessibility sizes, or when the bar
// has no room for the switch (a narrow Split View window), the switch drops back into the page as
// its first row. The 760 pt column stays, with the starters just above the composer as on the web.
// Layout: the gap between the greeting and the starters is the screen's height less what's above
// and below it, measured (the web's `margin-top: auto`); a Spacer can't grow inside a ScrollView.
// Native touches: large title on iPhone; New conversation and the role picker as separate glass
// bar items (a fixed `ToolbarSpacer` keeps iOS 26 from grouping them); on iPad and Mac the title,
// the switch and the role in the system bar instead of an in-page header row.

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
    @State private var width: CGFloat = 0
    /// The bar is too narrow for the switch (iPad and Mac), so it shows in the page instead.
    @State private var barFull = false
    /// Heights of the switch row (none while the switch is in the bar), the greeting and the
    /// starters, for the gap that puts the starters just above the composer.
    @State private var headerHeight: CGFloat = 0
    @State private var greetingHeight: CGFloat = 0
    @State private var actionsHeight: CGFloat = 0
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

    /// iPad and Mac put the switch in the bar, unless the text is at an accessibility size or the
    /// bar has no room for it.
    private var switchInBar: Bool { regular && !typeSize.isAccessibilitySize && !barFull }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if !switchInBar {
                    CoachSwitch(value: tab, onChange: showTab)
                        .frame(maxWidth: .infinity)
                        .padding(.top, regular ? 12 : 4)
                        .padding(.bottom, 12)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                }
                intro
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(mode.name)
            }
            .frame(maxWidth: 1120)
            .padding(.horizontal, gutter)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.containerSize.height - geometry.contentInsets.top - geometry.contentInsets.bottom
        } action: { _, height in
            viewport = max(0, height)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { dock }
        .background(.page)
        .navigationTitle("AI Coach")
        #if os(iOS)
        .navigationBarTitleDisplayMode(regular ? .inline : .large)
        #endif
        .toolbar {
            if regular && !typeSize.isAccessibilitySize {
                ToolbarItem(placement: .principal) { barSwitch }
                    .sharedBackgroundVisibility(.hidden)
            }
            // The bar's menu on iPhone, the web's labelled select (`.field`) on iPad and Mac; at
            // accessibility sizes the bar's menu everywhere (its label capped, with the large
            // content viewer), since the stacked select doesn't fit in a bar.
            ToolbarItem(placement: .primaryAction) {
                RolePicker(regular && typeSize.isAccessibilitySize ? .toolbar : .automatic)
            }
            if let newConversation {
                NewConversationItem(action: newConversation)
            }
        }
        // The row's height leaves the gap once the switch moves up into the bar.
        .onChange(of: switchInBar) { _, inBar in
            if inBar { headerHeight = 0 }
        }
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

    /// The switch in the bar's centre (iPad and Mac). When the bar can't fit it, the empty choice
    /// shows instead and the switch moves into the page; it comes back once there is room.
    private var barSwitch: some View {
        ViewThatFits(in: .horizontal) {
            CoachSwitch(value: tab, onChange: showTab)
                .fixedSize()
            Color.clear
                .frame(width: 0, height: 0)
                .onAppear { barFull = true }
                .onDisappear { barFull = false }
        }
    }

    // MARK: Greeting and actions (C-05, C-06)

    /// The greeting under the header, the actions just above the composer (`margin-top: auto`).
    private var intro: some View {
        VStack(alignment: .leading, spacing: 0) {
            CoachGreeting(mode: mode, role: roles.role)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { greetingHeight = $0 }
            Color.clear
                .frame(height: Self.gap(
                    viewport: viewport, above: headerHeight + Self.introTop + greetingHeight, actions: actionsHeight))
                .accessibilityHidden(true)
            actions
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionsHeight = $0 }
        }
        .frame(maxWidth: 760, alignment: .top)
        .padding(.top, Self.introTop)
        .frame(maxWidth: .infinity)
    }

    /// The greeting's distance below the header (`padding-top: 32px`).
    nonisolated static let introTop: CGFloat = 32

    /// The space between the greeting and the starters: what the screen has left once the header,
    /// the greeting and the starters are in, none when they don't fit (then the screen scrolls).
    nonisolated static func gap(viewport: CGFloat, above: CGFloat, actions: CGFloat) -> CGFloat {
        max(0, viewport - above - actions)
    }

    @ViewBuilder private var actions: some View {
        Group {
            if tab == .chat {
                ActionList(title: "Suggestions", hideTitle: true) {
                    ActionRow(systemImage: "list.clipboard", title: "Build a prep plan") {
                        bridge.openCoach(.ask(text: Self.prepPlan(roles.role)))
                    }
                    ActionRow(systemImage: "target", title: "Quiz a weak area") {
                        bridge.openCoach(.ask(text: "Quiz a weak area"))
                    }
                    ActionRow(systemImage: "person.2", title: "Run a mock drill", action: mockDrill)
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
        // The page under the composer, the rows above fading out as they scroll under it.
        .background(alignment: .top) {
            VStack(spacing: 0) {
                LinearGradient(colors: [Color.page.opacity(0), Color.page], startPoint: .top, endPoint: .bottom)
                    .frame(height: 24)
                Color.page
            }
            .padding(.top, -24)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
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
                ? AnyView(SessionPicker(value: type) { next in
                    switch next {
                    case .study: pick(.study)
                    case .mock: pick(.mock)
                    case .ask:
                        showTab(.chat)
                        field = true
                    }
                })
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
                : nil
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
        switch Self.outcome(mode: mode, text: text, files: files, attached: attached, in: catalog) {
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
            ? [ComposerAction(systemImage: "person.2", label: "Browse all interviews", action: browse)]
            : [ComposerAction.addFiles(addFiles), ComposerAction.attachQuestion(attach)]
    }
}

// MARK: - Action list (shared with SessionListsView)

extension EnvironmentValues {
    /// The start screen's first view: its action rows rise in, 30 ms apart.
    @Entry var coachActionsRise: Bool = false
}

/// A short list of actions above the composer, like a chat app's starters (`.coach-actions`): a
/// 13 pt heading with an optional action at its end (Study's See all), then one row per action,
/// no card borders. `hideTitle` names it for VoiceOver only, when the rows speak for themselves.
/// It fades in when it appears; on the start screen's first view its rows also rise in turn.
struct ActionList<Rows: View, Action: View>: View {
    let title: String
    let hideTitle: Bool
    let rows: Rows
    let action: Action

    @Environment(\.coachActionsRise) private var rise
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var entered = false

    init(
        title: String,
        hideTitle: Bool = false,
        @ViewBuilder rows: () -> Rows,
        @ViewBuilder action: () -> Action
    ) {
        self.title = title
        self.hideTitle = hideTitle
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
            Group(subviews: rows) { subviews in
                ForEach(Array(subviews.enumerated()), id: \.element.id) { index, row in
                    row
                        .opacity(rise && !entered ? 0 : 1)
                        .offset(y: rise && !entered && !reduceMotion ? 8 : 0)
                        .animation(
                            Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)
                                .delay(Double(index) * 0.03),
                            value: entered
                        )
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
    init(title: String, hideTitle: Bool = false, @ViewBuilder rows: () -> Rows) {
        self.init(title: title, hideTitle: hideTitle, rows: rows) { EmptyView() }
    }
}

/// One action (`.coach-action`): a small muted icon, the title (two lines at most), and a meta line
/// under it, Bankers' Green for a suggestion and muted for work in progress.
struct ActionRow: View {
    let systemImage: String
    let title: String
    let meta: String?
    let suggestion: Bool
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var icon: CGFloat = 18

    init(
        systemImage: String,
        title: String,
        meta: String? = nil,
        suggestion: Bool = false,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.title = title
        self.meta = meta
        self.suggestion = suggestion
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.system(size: icon))
                    .foregroundStyle(.iconMuted)
                    .frame(width: icon)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.custom(TextStyle.Weight.regular.postScriptName, size: 15, relativeTo: .body))
                        .foregroundStyle(.inkStrong)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    if let meta {
                        Text(meta)
                            .font(.custom(TextStyle.Weight.regular.postScriptName, size: 12.5, relativeTo: .footnote))
                            .foregroundStyle(suggestion ? Color.brand : Color.cardBody)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                            .truncationMode(.tail)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(ActionRowStyle())
    }
}

/// The row's Row-colored fill on hover and press, and DESIGN.md's 2 pt focus ring.
private struct ActionRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ActionRowBody(configuration: configuration)
    }
}

private struct ActionRowBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        configuration.label
            .background { shape.fill(hovering || configuration.isPressed ? Color.row : Color.clear) }
            .motion(Motion.feedback, value: hovering || configuration.isPressed)
            .overlay {
                if isFocused { shape.strokeBorder(.focus, lineWidth: 2) }
            }
            .focusEffectDisabled()
            .onHover { hovering = $0 }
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
}
