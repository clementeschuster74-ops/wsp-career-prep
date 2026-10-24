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
//   Chat's voice opens a new chat by voice (`CoachRequest.voice`), as ChatGPT's voice button does:
//   the orb sits above the composer and what is said becomes the chat's messages, so the
//   conversation stays once voice ends (the web talks in place and keeps nothing). Study's voice (opening the session in voice) waits for the study session's
//   own voice; its button shows the web's unavailable state (dimmed, "Voice isn't available right
//   now. You can keep typing.").
//
// After ChatGPT's iOS app (owner, 2026-10-23: "as similar as possible to ChatGPT in terms of UX and
// icons, keep our color scheme"; Design canvas, "AI Coach, after ChatGPT"): this is the empty chat.
// Sending turns it into the conversation in place (`CoachMode.inPlace`: the Chat replaces it with no
// push), the starters are ChatGPT's suggestion rows (a pastel duotone icon, one line each), and the
// composer is the same one the conversation has (words on top; +, mic and Talk under them).
// Header (clemente, 2026-10-16, after ChatGPT's iOS app: the Coach took too much room): on every
// width the system bar holds the Chat | Study switch as its centre item (on iPhone after the leading
// sidebar button that opens the Chats drawer, CoachDrawer.swift), with no visible title
// ("AI Coach" stays the navigation title for VoiceOver, the back menu and the Mac window) and New
// conversation as its trailing item; on iPhone the profile's initials live in the Chats sheet, as
// ChatGPT keeps the profile in its sidebar (now the drawer's foot), so the switch can be wide (clemente, 2026-10-18); the role ("Preparing
// for") is set in Profile and settings, not on this page (clemente, 2026-10-15). At accessibility
// sizes the switch drops back into the page as its first row. The greeting, the starters directly
// above the composer (within thumb reach), and the composer with the disclaimer under it keep the
// web's order; the composer sits in the bottom safe-area inset above the tab bar and the keyboard,
// as every composer does, and the screen scrolls under it when the greeting and rows don't fit
// (the web's short-screen rule). Nothing is hidden or reordered.
// iPad and Mac: the 760 pt column stays, with the starters just above the composer as on the web.
// Layout: the page is at least the screen's height; the greeting centres in what the actions leave,
// so the starters sit directly above the composer (the web's `margin-top: auto`).
// Native touches: New conversation as its own glass bar item; the web's Chat | Study switch
// (CoachSwitch.tsx, C-02) is the system's segmented control in the bar, tinted Prep Cyan,
// with a selection haptic; the composer in the system's safe-area bar, with the scroll
// edge effect in place of a painted fade.

/// The AI Coach start screen: the AI Coach destination's root.
struct CoachStartView: View {
    /// Opens a study session (the web's `openLesson`, App.tsx): the shell passes it, as the web's
    /// App does, so every place that opens a session opens it the same way.
    let onOpenLesson: (String) -> Void
    /// New conversation's fresh start (App.tsx `newConversation`): on the Mac the composer takes
    /// focus when the screen first shows; on iPhone and iPad the keyboard waits for a tap
    /// (`AIComposer.focusesUnasked`).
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
    /// Which of Chat's headings this visit shows: picked once, again on leaving, never while shown.
    @State private var greeting = Int.random(in: 0..<5)
    @State private var speech = SpeechRecognizer()
    /// Only for whether voice is available (the button dims when it isn't); the Chat runs it.
    @State private var live = LiveVoice()
    @State private var viewport: CGFloat = 0
    @State private var width: CGFloat = 0
    /// Where the bar put its centre item's centre, in the window (see `centredSwitch`).
    @State private var itemMid: CGFloat = 0
    /// The actions' height, so the greeting centres in the room above them.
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
    @Environment(LearnerStore.self) private var learner
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.shellNewConversation) private var newConversation
    @Environment(ChatModel.self) private var chat
    #if os(iOS)
    @Environment(\.openCoachDrawer) private var openDrawer
    #endif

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

    private var voiceReady: Bool {
        switch mode {
        case .ask: live.voiceReady
        case .mock: SpeechRecognizer.speechSupported && SpeechVoice.voiceSupported
        case .study: false
        }
    }

    /// The switch is the bar's centre item, unless the text is at an accessibility size.
    private var switchInBar: Bool { !typeSize.isAccessibilitySize }

    /// A Temporary chat is starting: ChatGPT's page says so in place of the greeting, with no
    /// switch and no starters.
    private var temporary: Bool { tab == .chat && chat.temporary }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    if !switchInBar && !temporary {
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
            .onScrollGeometryChange(for: CGFloat.self) { $0.visibleHeight } action: { old, height in
                viewport = max(0, height)
                // The keyboard or a growing draft shrinks the room through the bar's inset, which no
                // scroll anchor follows: the starters come back into view from their first row, so they
                // sit on the composer when they fit (the scroll stops at the end) and the greeting
                // scrolls off the top; at large text sizes the first starter stays at the top, never
                // under the bar. Only on shrinking, so an interactive keyboard swipe isn't fought.
                if height < old { proxy.scrollTo(actionsID, anchor: .top) }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        // Opens at the top: at large text sizes the page is taller than the screen and scrolls.
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom, spacing: 0) { dock }
        .background(.page)
        .navigationTitle("Coach")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        // Temporary chat says so on the page; the bar stays bare, as ChatGPT's.
        .toolbar(removing: temporary ? .title : nil)
        #endif
        .toolbar {
            if switchInBar && !temporary {
                // After ChatGPT's Chat | Work switch, centred in the bar (see `centredSwitch`).
                ToolbarItem(placement: .principal) { centredSwitch }
                    .sharedBackgroundVisibility(.hidden)
            }
            // ChatGPT's corner: on the Chat tab, Temporary chat; New chat is in the drawer.
            if tab == .chat {
                TemporaryChatItem(on: chat.temporary) { chat.setTemporary(!chat.temporary) }
            } else if let newConversation {
                NewConversationItem(action: newConversation)
            }
            #if os(iOS)
            // iPhone: ChatGPT's sidebar button, opening the Chats drawer; iPad and Mac have the
            // system sidebar.
            if let openDrawer, !regular {
                CoachDrawerItem(open: openDrawer.open)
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
        .task { await live.refreshAvailability() }
        .task {
            if focusComposer, !focusUsed {
                focusUsed = true
                // The web focuses on the next frame, once the remounted composer is in place.
                await Task.yield()
                focusField()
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
            greeting = Int.random(in: 0..<5)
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
        Picker("Coach", selection: Binding(get: { tab }, set: { showTab($0) })) {
            Text("Chat").tag(CoachMode.CoachTab.chat)
            Text("Study").tag(CoachMode.CoachTab.sessions)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .tint(.brand)
        .sensoryFeedback(.selection, trigger: tab)
    }

    /// The bar lays its centre item out after the leading Chats button, not on the screen's centre
    /// (the Mac measured it 55 pt left on the 17e), so the item takes the whole free width and the
    /// switch moves to the window's centre inside it, staying inside the item so all of it takes
    /// taps. It is as wide as the room on both sides of the centre allows, up to ChatGPT's switch
    /// width (clemente, 2026-10-18: "make it wider, more like ChatGPT"). The segmented control draws
    /// its own track, so the item's glass is hidden, or it would stay behind where the bar put it.
    private var centredSwitch: some View {
        modeSwitch
            .frame(width: switchWidth)
            .offset(x: regular || width == 0 || itemMid == 0 ? 0 : width / 2 - itemMid)
            .frame(maxWidth: .infinity)
            // The item's own frame, outside the offset: the offset moves what's inside it, so a
            // measure under it would read its own shift back.
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { itemMid = $0 }
    }

    /// The widest switch centred on the window that stays clear of the bar's one button on each
    /// side (16 pt margin, a 44 pt button, 16 pt gap). The bar sizes its centre item to this, so
    /// it can't be read back from the item.
    private var switchWidth: CGFloat {
        guard !regular, width > 0 else { return Self.switchMax }
        return min(Self.switchMax, max(128, width - 2 * 76))
    }

    nonisolated static let switchMax: CGFloat = 240

    // MARK: Greeting and actions (C-05, C-06)

    /// The greeting centred in the room above the actions, which sit just above the composer, as in
    /// ChatGPT's app (clemente, 2026-10-16).
    @ViewBuilder private var intro: some View {
        if temporary {
            VStack(spacing: 12) {
                Text("Temporary chat")
                    .font(.inter(.semibold, size: 26, relativeTo: .title))
                    .tracking(-0.4)
                    .foregroundStyle(.inkStrong)
                    .accessibilityAddTraits(.isHeader)
                Text("This chat won’t appear in your history.")
                    .font(.inter(.regular, size: 15, relativeTo: .subheadline))
                    .foregroundStyle(.muted)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: max(0, viewport - Self.introTop))
            .padding(.top, Self.introTop)
        } else {
            greetingAndActions
        }
    }

    private var greetingAndActions: some View {
        VStack(alignment: .leading, spacing: 0) {
            CoachGreeting(mode: mode, role: roles.role, askHeading: askHeading)
                // Centred in what the actions leave; at large sizes it just stacks and scrolls.
                .frame(maxWidth: .infinity, minHeight: max(0, viewport - Self.introTop - actionsHeight))
            actions
                .padding(.bottom, 8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionsHeight = $0 }
        }
        .frame(maxWidth: 760, alignment: .top)
        .padding(.top, Self.introTop)
        .frame(maxWidth: .infinity)
    }

    private var askHeading: String {
        let lines = CoachMode.askHeadings(name: learner.learner.name)
        return lines[greeting % lines.count]
    }

    /// The greeting's least distance below the header (`padding-top: 32px`).
    nonisolated static let introTop: CGFloat = 32

    @ViewBuilder private var actions: some View {
        Group {
            if tab == .chat {
                CoachStarters { starter in
                    if starter == ChatModel.STARTERS[2] {
                        mockDrill()
                    } else {
                        let text = starter == ChatModel.STARTERS[0] ? Self.prepPlan(roles.role) : starter
                        CoachMode.inPlace { bridge.openCoach(.ask(text: text)) }
                    }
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
        .id(actionsID)
    }

    private var actionsID: String { "\(tab.rawValue)-\(visit)" }

    // MARK: Dock (C-07 to C-10, C-17, C-18, C-54)

    private var dock: some View {
        VStack(spacing: 0) {
            composer
            Text("Coach can make mistakes. Double-check important answers.")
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
            transcribing: speech.transcribing,
            onCancelDictate: { speech.abort() },
            level: { speech.level() },
            onDictate: {
                if speech.listening {
                    // The gateway's last words land a moment after the mic stops.
                    Task { draft = await speech.finish() }
                } else {
                    speech.start(from: draft)
                }
            },
            onVoice: {
                // Read the words before stopping: `text` reads the draft once listening ends.
                let text = self.text
                speech.stop()
                // Chat opens a new chat by voice (GPT-Live) and Mock's setup talks with the system's
                // speech in and out; Study's voice waits for the session's own (`voiceReady` below).
                switch mode {
                case .ask:
                    field = false
                    CoachMode.inPlace { bridge.openCoach(.voice) }
                case .mock: CoachMode.openMockSetup(message: text.isEmpty ? nil : text, voice: true, router: router)
                case .study: break
                }
            },
            voiceReady: voiceReady,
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
                    focusField()
                })
                : nil,
            // ChatGPT's composer (design 98cd0e4): Surface with a hairline, the words on their own
            // row, as the conversation's, so sending changes nothing under the thumb.
            style: .surface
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
                        focusField()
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
    /// picked, and the field focused on the Mac; nothing is sent (C-52).
    private func mockDrill() {
        pick(.mock)
        showTab(.sessions)
        focusField()
    }

    /// The field after an action: on the Mac only, as the keyboard waits for a tap elsewhere.
    private func focusField() {
        if AIComposer.focusesUnasked { field = true }
    }

    private func send() {
        // Dictating: wait for the last words, then send them.
        if speech.listening {
            Task {
                draft = await speech.finish()
                send()
            }
            return
        }
        let text = self.text
        let outcome = Self.outcome(mode: mode, text: text, files: files, attached: attached, in: catalog)
        // A send that opens another screen lets go of the field first: a focus left set while the
        // Chat is pushed came back stale, and the next tap raised the keyboard without its inset
        // (P-85). A notice keeps the student typing here.
        if case .notice = outcome {} else { field = false }
        switch outcome {
        case .notice(let message):
            notice = message
        case .coach(let request):
            CoachMode.inPlace { bridge.openCoach(request) }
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
        "Build my \(role) interview prep plan."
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

// MARK: - Starters (shared with ChatView)

/// The Chat's conversation starters as ChatGPT's suggestions: stacked lines just above the
/// composer, each a pastel duotone icon (the website's icon fills, which say what something is)
/// and its words on one line. A tap acts at once; nothing goes into the field.
struct CoachStarters: View {
    let pick: (String) -> Void

    /// Phosphor's MapTrifold, Target and UsersThree, on light blue, salmon and violet.
    private static let icons: [(name: String, fill: Int)] = [("map-trifold", 0), ("target", 3), ("users-three", 2)]

    var body: some View {
        ActionList(title: "Conversation starters", hideTitle: true) {
            ForEach(Array(ChatModel.STARTERS.enumerated()), id: \.offset) { i, starter in
                StarterRow(icon: Self.icons[i].name, fill: Curriculum.iconFill(row: Self.icons[i].fill), title: starter) {
                    pick(starter)
                }
            }
        }
    }
}

/// One suggestion: a 28 pt duotone icon, then the words in 17 pt Ink, whole and wrapped (the
/// Whole Words Rule), at least 54 pt tall, with the system's press.
struct StarterRow: View {
    let icon: String
    let fill: Color
    let title: String
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 28

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    Image(icon: "phosphor.\(icon).fill").foregroundStyle(fill)
                    Image(icon: "phosphor.\(icon)").foregroundStyle(.inkStrong)
                }
                .font(.system(size: size))
                .frame(width: size, height: size)
                .accessibilityHidden(true)
                Text(title)
                    .font(.inter(.regular, size: 17, relativeTo: .body))
                    .foregroundStyle(.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.borderless)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
    }
}

// MARK: - Action list (shared with SessionListsView)

extension EnvironmentValues {
    /// The start screen's first view: its action rows rise in, 30 ms apart.
    @Entry var coachActionsRise: Bool = false
}

/// A short list of actions above the composer, as ChatGPT's starters (clemente, 2026-10-16: "lines
/// stack on top of each other with the most useful at the top, make the lines a little thicker"):
/// a 13 pt heading with an optional action at its end (Study's See all), then one line per action,
/// stacked, no fills or borders. `hideTitle` names it for VoiceOver only, when the lines speak for
/// themselves; `empty` replaces the lines with a sentence (no match). It fades in when it appears;
/// on the start screen's first view its lines also rise in turn.
struct ActionList<Rows: View, Action: View>: View {
    let title: String
    let hideTitle: Bool
    let empty: String?
    let rows: Rows
    let action: Action

    @Environment(\.coachActionsRise) private var rise
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var entered = false

    init(
        title: String,
        hideTitle: Bool = false,
        empty: String? = nil,
        @ViewBuilder rows: () -> Rows,
        @ViewBuilder action: () -> Action
    ) {
        self.title = title
        self.hideTitle = hideTitle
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
    init(title: String, hideTitle: Bool = false, empty: String? = nil, @ViewBuilder rows: () -> Rows) {
        self.init(title: title, hideTitle: hideTitle, empty: empty, rows: rows) { EmptyView() }
    }
}

/// One action as a line (ChatGPT's starter rows, a little thicker): a 20 pt muted icon, the title
/// in 16 pt, wrapping rather than truncating, and a meta line under it, Bankers' Green for a
/// suggestion and muted for work in progress; at least 56 pt tall, with the system's press.
struct ActionRow: View {
    /// An `Image(icon:)` name: an SF Symbol, or the web's own Lucide glyph.
    let icon: String
    let title: String
    let meta: String?
    let suggestion: Bool
    let action: () -> Void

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
        Button(action: action) {
            HStack(spacing: 14) {
                // Lucide at stroke 2 is SF medium.
                Image(icon: icon)
                    .font(.system(size: iconSize, weight: .medium))
                    .foregroundStyle(.iconMuted)
                    .frame(width: iconSize)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.custom(TextStyle.Weight.regular.postScriptName, size: 16, relativeTo: .body))
                        .foregroundStyle(.inkStrong)
                    if let meta {
                        Text(meta)
                            .font(.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote))
                            .foregroundStyle(suggestion ? Color.brand : Color.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        // The system's press, focus effect and (iPad) pointer highlight.
        .buttonStyle(.borderless)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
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
