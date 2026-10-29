import SwiftUI

// iPhone (the web at 375 px): nothing moved. `CoachGreeting`, the only view here, takes the web's
// phone sizes (24/32 heading) at compact width and its laptop ones (28/36) at regular width.

/// The AI Coach's modes and places (src/lib/coachMode.ts). The Coach has two places, like a chat
/// app's Chat / Work split: Chat (the general Coach, Ask) and Sessions (structured practice), where
/// the composer's picker chooses Study or Mock interview. The start screen remembers which place
/// and which session type were last chosen (C-03). Inside a conversation its mode is fixed; Back
/// returns to the start screen on that place and type (`remember(_:defaults:)`).
enum CoachMode: String, Codable, CaseIterable, Sendable {
    case ask, study, mock

    /// The Coach's two places on the start screen.
    enum CoachTab: String, Codable, CaseIterable, Sendable {
        case chat, sessions
    }

    /// What Sessions starts: a study session or a mock interview.
    enum SessionType: String, Codable, CaseIterable, Sendable {
        case study, mock
    }

    // MARK: Copy (the web's `COACH_MODES`, C-04)

    var name: String {
        switch self {
        case .ask: "Chat"
        case .study: "Study"
        case .mock: "Mock interview"
        }
    }

    /// The web's Lucide glyph, as an `Image(icon:)` name: its own MessageSquareText and UsersRound,
    /// and SF's book for BookOpen (the same shape).
    var symbol: String {
        switch self {
        case .ask: "lucide.message-square-text"
        case .study: "book"
        case .mock: "lucide.users-round"
        }
    }

    var heading: String {
        switch self {
        case .ask: "What can I help you with?"
        case .study: "What do you want to learn?"
        case .mock: "Practice for the real conversation."
        }
    }

    /// Chat's heading instead of the web's one line: a few friendly prep lines, one picked per
    /// visit to the start screen, some with the student's first name (clemente, 2026-10-16: "make
    /// the text centered and fun, such as what are we going to learn today").
    nonisolated static func askHeadings(name: String) -> [String] {
        let first = name.split(separator: " ").first.map(String.init) ?? ""
        let you = first.isEmpty ? "" : ", \(first)"
        return [
            "What are we going to learn today\(you)?",
            "Which deal are we cracking today?",
            "Ready to sharpen your technicals\(you)?",
            "What should we master today?",
            "Let's get you interview-ready\(you).",
        ]
    }

    /// The line under the heading, for the role being prepared for.
    func sub(_ role: String) -> String {
        switch self {
        case .ask:
            "Ask about any question or concept. Attach a question from the bank so your coach sees it."
        case .study:
            "Your tutor teaches one concept at a time and checks you understood it before moving on."
        case .mock: "A realistic mock for \(role). Focused feedback when you finish."
        }
    }

    var placeholder: String {
        switch self {
        case .ask: "Ask Coach"
        case .study: "Name a topic, like terminal value"
        case .mock: "Describe the mock you want"
        }
    }

    // MARK: Remembered choices (C-03, SD-40)

    /// One remembered choice in UserDefaults under the web's key. A missing or unknown saved value
    /// reads as the default, as the web's `options.includes(saved)` check does. Views bind it with
    /// `@AppStorage(CoachMode.coachTab.key) private var tab = CoachMode.coachTab.fallback`, which
    /// reads and writes the same key and falls back the same way.
    struct Remembered<Value>: Sendable
    where Value: RawRepresentable & Sendable, Value.RawValue == String {
        let key: String
        let fallback: Value

        func get(_ defaults: UserDefaults = StoreFiles.defaults) -> Value {
            defaults.string(forKey: key).flatMap(Value.init(rawValue:)) ?? fallback
        }

        func set(_ next: Value, _ defaults: UserDefaults = StoreFiles.defaults) {
            defaults.set(next.rawValue, forKey: key)
        }
    }

    static let coachTab = Remembered<CoachTab>(key: "coach-tab", fallback: .chat)
    static let sessionType = Remembered<SessionType>(key: "coach-session-type", fallback: .study)

    // MARK: Navigation

    /// The start screen (the web's `/coach`): AI Coach selected with its stack emptied. The Coach
    /// entry always opens here, never on its last place (SH-06): the shell and the sidebar call
    /// this for AI Coach instead of `router.select(.coach)`.
    @MainActor static func goToStart(_ router: Router) {
        router.paths[.coach] = []
        router.page = .coach
    }

    /// The Chat is the AI Coach's first screen: a conversation opened from the empty chat or the
    /// drawer, which has no Back (ChatGPT's), only the drawer and New chat.
    nonisolated static func isTopLevelChat(_ path: [Route]) -> Bool {
        path == [.chat]
    }

    /// ChatGPT's switch between the empty chat and a conversation: the AI Coach's stack changes
    /// with no push or pop, so the screen seems to turn into the other in place.
    @MainActor static func inPlace(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }

    /// The web's `openStart` without its navigation: the start screen's place (and session type)
    /// for a mode. The router calls it when a system Back reaches the start screen
    /// (`Router.path(for:)`), which is already the navigation.
    static func remember(_ mode: CoachMode, defaults: UserDefaults = StoreFiles.defaults) {
        coachTab.set(mode == .ask ? .chat : .sessions, defaults)
        if let type = SessionType(rawValue: mode.rawValue) { sessionType.set(type, defaults) }
    }

    /// The payload a new mock's setup is opened with (SH-38): the student's own first message to
    /// the coordinator, and whether it opens in voice. Read once with
    /// `router.takeState(CoachMode.MockEntry.self, for: route)`.
    struct MockEntry: Hashable, Sendable {
        var message: String?
        var voice = false
    }

    /// A new mock interview's setup: on a suggested interview (`start`), or with the student's own
    /// first message, and in voice when asked. Both ride on the pushed screen, not in the route,
    /// and only when there is a message or voice, as on the web.
    @MainActor static func openMockSetup(
        _ start: String? = nil, message: String? = nil, voice: Bool = false, router: Router
    ) {
        // An empty `start` is no suggestion, as the web's `start ? … : ''`.
        let route = Route.mockSetup(start: start?.isEmpty == false ? start : nil)
        if message?.isEmpty == false || voice {
            router.open(route, state: MockEntry(message: message, voice: voice))
        } else {
            router.open(route)
        }
    }

    /// A mock interview of exactly these questions (bank numbers such as "BEH-1"), called `name`: the
    /// setup opens on "Ready to begin?" (the web's `navigate(mockListUrl(name, numbers))`). A study
    /// set and Home's next step start one. Numbers the bank doesn't know (a student's own MY-n) are
    /// left out; with none left it opens a plain setup, as the web's link does.
    @MainActor static func openMockList(_ name: String, _ numbers: [String], in catalog: Catalog, router: Router) {
        router.open(.mockSetup(list: Mock.listOf(name: name, numbers: numbers, in: catalog)))
    }

    /// A question attached to a study turn, and whether the student has shown its answer (`open`:
    /// it shows now; `shown`: it has been shown, which the tutor is told, S-43).
    struct Attached: Hashable, Sendable {
        var question: Question
        var open: Bool
        var shown: Bool
    }

    /// The payload a study session is opened with (SH-38): the student's first message, files and
    /// attached question, sent in place of the tutor's opening (nil message: the tutor opens), and
    /// whether it opens talking. Read once with
    /// `router.takeState(CoachMode.StudyEntry.self, for: route)`.
    struct StudyEntry: Hashable, Sendable {
        var message: String?
        var files: [CoachBridge.CoachFile] = []
        var attached: Attached?
        var voice = false
    }

    /// A study session as a new conversation (the web's `?c=new`, C-30) that starts with the
    /// student's message, files and attached question. `voice`: it opens talking.
    @MainActor static func openStudy(
        _ lessonId: String,
        message: String,
        files: [CoachBridge.CoachFile],
        attached: Attached? = nil,
        voice: Bool = false,
        router: Router
    ) {
        router.open(
            .studySession(lesson: lessonId, conversation: "new"),
            state: StudyEntry(message: message, files: files, attached: attached, voice: voice))
    }
}

/// The start screen's greeting: the mode's heading and the line under it (`.coach-start-greeting`
/// in src/index.css). A mode change swaps it with a short fade in, as the web's keyed `enter-fade`.
struct CoachGreeting: View {
    let mode: CoachMode
    /// The role being prepared for (`RoleStore.role`), named in Mock interview's line.
    let role: String
    /// Chat's heading for this visit (`askHeadings`); nil keeps the web's.
    let askHeading: String?

    /// Explicit: the private `@ScaledMetric` would make the memberwise init file-private.
    init(mode: CoachMode, role: String, askHeading: String? = nil) {
        self.mode = mode
        self.role = role
        self.askHeading = askHeading
    }

    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize
    /// max-width: 56ch at 14px: Inter's "0" is 1292/2048 em, so 56 × 8.83 ≈ 495pt, scaled with
    /// the line's Dynamic Type size.
    @ScaledMetric(relativeTo: .subheadline) private var subWidth: CGFloat = 495

    var body: some View {
        ZStack(alignment: .top) {
            // Hidden copies of every start-screen greeting hold the tallest one's height, and the
            // shown one hangs from the top, so its top edge never moves when Chat | Study or the
            // session type changes. Not at accessibility sizes: there Mock's longer greeting would
            // leave a screen of blank under Chat's and push the starters under the composer.
            if !typeSize.isAccessibilitySize {
                ForEach([CoachMode.ask, .study, .mock], id: \.self) { reserved in
                    copy(reserved).hidden().accessibilityHidden(true)
                }
            }
            copy(mode)
                .id(mode)
                .transition(.asymmetric(insertion: .opacity, removal: .identity))
        }
        .frame(maxWidth: .infinity)
        .motion(Motion.reveal, value: mode)
    }

    private func copy(_ mode: CoachMode) -> some View {
        // 28/36 on desktop, 24/30 at phone width; Inter's own line is 1.21em. Medium, lighter than a
        // page title, centred, as ChatGPT's greeting (clemente, 2026-10-16; design 98cd0e4).
        let size: CGFloat = isRegularWidth ? 28 : 24
        let line: CGFloat = isRegularWidth ? 36 : 30
        return VStack(spacing: 8) {
            Text(mode == .ask ? askHeading ?? mode.heading : mode.heading)
                .font(.custom(TextStyle.Weight.medium.postScriptName, size: size, relativeTo: .title2))
                .tracking(-0.02 * size)
                .lineSpacing(max(0, line - size * 1.21))
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
            // iPhone shows Chat's and Study's heading alone, as ChatGPT does (the design prototype's
            // Coach drops the explanatory line); the placeholder and the chips say the rest. Mock
            // interview keeps its line, which names the role being practised for (C-04).
            // Chat's greeting stands alone on every width, as ChatGPT's (owner, 2026-10-23).
            if mode == .mock || (isRegularWidth && mode == .study) {
                Text(mode.sub(role))
                    .font(.custom(TextStyle.Weight.regular.postScriptName, size: 14, relativeTo: .subheadline))
                    .lineSpacing(14 * (1.5 - 1.21))
                    .foregroundStyle(.cardBody)
                    .frame(maxWidth: subWidth)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14)
        .padding(.bottom, 20)
    }
}

#Preview {
    @Previewable @State var mode = CoachMode.mock
    VStack(alignment: .leading) {
        CoachGreeting(mode: mode, role: Curriculum.ROLES[0])
        Button("Next mode") {
            mode = CoachMode.allCases[(CoachMode.allCases.firstIndex(of: mode)! + 1) % CoachMode.allCases.count]
        }
        .padding(14)
    }
    .padding()
    .background(.page)
}
