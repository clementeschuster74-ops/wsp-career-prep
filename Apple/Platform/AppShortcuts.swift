import AppIntents

// Shortcuts and Siri, a native-only system feature (approved by clemente, 2026-10-16): actions that
// open the app where the student wants to be, on iPhone, iPad and the Mac. Each one hands an
// in-app address (Routes.swift) to `QuickActions`, the same way a Home Screen quick action does,
// so it lands where the same link would and waits behind the welcome like any link. The four
// places are App Shortcuts (ready in Shortcuts and Spotlight, with Siri phrases, no setup);
// Open question takes a question's number ("ACC-12"), for the student's own shortcuts.

struct OpenCoachIntent: AppIntent {
    static let title: LocalizedStringResource = "Open AI Coach"
    static var description: IntentDescription { IntentDescription("Opens the AI Coach.") }
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        QuickActions.shared.pending = DeepLinks.Location("/coach")
        return .result()
    }
}

struct OpenQuestionsIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Questions"
    static var description: IntentDescription { IntentDescription("Opens your question list.") }
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        QuickActions.shared.pending = DeepLinks.Location("/questions")
        return .result()
    }
}

struct OpenStudySessionsIntent: AppIntent {
    static let title: LocalizedStringResource = "Open study sessions"
    static var description: IntentDescription { IntentDescription("Opens the study sessions.") }
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        QuickActions.shared.pending = DeepLinks.Location("/sessions")
        return .result()
    }
}

struct StartMockInterviewIntent: AppIntent {
    static let title: LocalizedStringResource = "Start a mock interview"
    static var description: IntentDescription { IntentDescription("Opens a new mock interview's setup.") }
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        QuickActions.shared.pending = DeepLinks.Location("/mock-interviews/new")
        return .result()
    }
}

struct OpenQuestionIntent: AppIntent {
    static let title: LocalizedStringResource = "Open question"
    static var description: IntentDescription {
        IntentDescription("Opens a question by its number, like ACC-12.")
    }
    static let openAppWhenRun = true

    @Parameter(title: "Number")
    var number: String

    @MainActor func perform() async throws -> some IntentResult {
        QuickActions.shared.pending = SpotlightIndex.link(for: number.trimmingCharacters(in: .whitespacesAndNewlines))
        return .result()
    }
}

struct WSPPrepShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenCoachIntent(),
            phrases: ["Open \(.applicationName) AI Coach", "Ask \(.applicationName) Coach"],
            shortTitle: "AI Coach",
            systemImageName: "bubble.left.and.text.bubble.right"
        )
        AppShortcut(
            intent: OpenQuestionsIntent(),
            phrases: ["Open \(.applicationName) questions", "Practice \(.applicationName) questions"],
            shortTitle: "Questions",
            systemImageName: "books.vertical"
        )
        AppShortcut(
            intent: OpenStudySessionsIntent(),
            phrases: ["Open \(.applicationName) study sessions", "Study with \(.applicationName)"],
            shortTitle: "Study sessions",
            systemImageName: "book"
        )
        AppShortcut(
            intent: StartMockInterviewIntent(),
            phrases: ["Start a \(.applicationName) mock interview", "Start a mock interview in \(.applicationName)"],
            shortTitle: "Mock interview",
            systemImageName: "person.2"
        )
    }
}
