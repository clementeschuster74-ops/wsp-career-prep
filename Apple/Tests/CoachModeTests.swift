import Foundation
import Testing
@testable import WSPPrep

/// src/lib/coachMode.ts has no web test; this pins it to what the web module does
/// (Apple/scripts/goldens/coach-mode.json, written by coach-mode.goldens.ts in jsdom): every mode's
/// copy with the role line for every real role, what each remembered choice reads back for valid
/// and unknown saved values, where Back to the start screen (the web's `openStart`) leaves the
/// choices and the screen, and the screen and one-time payload `openMockSetup` and `openStudy` push
/// (a real bank question attached).
@MainActor
struct CoachModeTests {
    struct Golden: Decodable {
        struct Mode: Decodable {
            let mode: CoachMode
            let name: String
            let heading: String
            let placeholder: String
        }
        struct Saved: Decodable { let key: String; let saved: String?; let value: String }
        struct Start: Decodable {
            let mode: CoachMode
            let tab: CoachMode.CoachTab
            let type: CoachMode.SessionType
            let savedTab: String
            let savedType: String
            let path: String
        }
        struct MockState: Decodable { let message: String?; let voice: Bool? }
        struct MockOpen: Decodable {
            let start: String?
            let message: String?
            let voice: Bool?
            let path: String
            let state: MockState?
        }
        struct Attached: Decodable, Equatable { let questionId: String; let open: Bool; let shown: Bool }
        struct StudyState: Decodable {
            let message: String
            let files: [CoachBridge.CoachFile]
            let attached: Attached?
            let voice: Bool
        }
        struct Study: Decodable {
            let lesson: String
            let message: String
            let files: [CoachBridge.CoachFile]
            let attached: Attached?
            let voice: Bool?
            let path: String
            let state: StudyState
        }
        let modes: [Mode]
        let remembered: [Saved]
        let starts: [Start]
        let mocks: [MockOpen]
        let studies: [Study]
    }

    private let golden: Golden

    init() throws {
        golden = try MetaOrderGoldens.load(Golden.self, "coach-mode")
    }

    private func suite() -> (UserDefaults, String) {
        let name = "CoachModeTests-\(UUID().uuidString)"
        return (UserDefaults(suiteName: name)!, name)
    }

    @Test func copyMatchesTheWebForEveryRole() {
        #expect(golden.modes.map(\.mode) == CoachMode.allCases)
        // The redesign's Composer v2 field is narrower (Figma "Redesign · Coach"), so two
        // placeholders say less than the web's.
        let shortened: [CoachMode: String] = [.study: "Name a topic", .mock: "Describe a mock"]
        for g in golden.modes {
            #expect(g.mode.name == g.name)
            #expect(g.mode.heading == g.heading)
            #expect(g.mode.placeholder == shortened[g.mode] ?? g.placeholder)
        }
    }

    @Test func rememberedChoicesFallBackOnMissingOrUnknownValues() {
        #expect(golden.remembered.count == 12)
        for g in golden.remembered {
            let (defaults, name) = suite()
            defer { defaults.removePersistentDomain(forName: name) }
            if let saved = g.saved { defaults.set(saved, forKey: g.key) }
            let value = g.key == CoachMode.coachTab.key
                ? CoachMode.coachTab.get(defaults).rawValue
                : CoachMode.sessionType.get(defaults).rawValue
            #expect(value == g.value, "\(g.key) saved \(g.saved ?? "nil")")
        }
        #expect(CoachMode.sessionType.key == "coach-session-type")
    }

    @Test func backToTheStartSavesThePlaceAsTheWebsOpenStart() throws {
        // One screen of each mode, directly above the start screen.
        let screens: [CoachMode: Route] = [
            .ask: .chat,
            .study: .studySession(lesson: "acc-fs-1", conversation: "new"),
            .mock: .mock(id: "m1"),
        ]
        for g in golden.starts {
            let (defaults, name) = suite()
            defer { defaults.removePersistentDomain(forName: name) }
            // The web case starts from the other place and type, inside a conversation.
            CoachMode.coachTab.set(g.tab == .chat ? .sessions : .chat, defaults)
            CoachMode.sessionType.set(g.mode == .study ? .mock : .study, defaults)
            let router = Router(defaults: defaults)
            router.open(try #require(screens[g.mode]))

            // The system back button.
            router.path(for: .coach).wrappedValue = []

            #expect(CoachMode.coachTab.get(defaults) == g.tab)
            #expect(CoachMode.sessionType.get(defaults) == g.type)
            #expect(defaults.string(forKey: "coach-tab") == g.savedTab)
            #expect(defaults.string(forKey: "coach-session-type") == g.savedType)
            #expect(g.path == "/coach")
            #expect(router.page == .coach)
            #expect(router.paths[.coach] == [])
        }
    }

    @Test func mockSetupCarriesAPayloadOnlyWithAMessageOrVoice() {
        #expect(golden.mocks.count == 7)
        for g in golden.mocks {
            let router = Router()
            CoachMode.openMockSetup(g.start, message: g.message, voice: g.voice ?? false, router: router)
            let route = Route.mockSetup(start: g.start)
            #expect(g.path == "/mock-interviews/new" + (g.start.map { "?start=\($0)" } ?? ""))
            #expect(router.paths[.coach]?.last == route)
            let entry = router.takeState(CoachMode.MockEntry.self, for: route)
            if let state = g.state {
                #expect(entry == CoachMode.MockEntry(message: state.message, voice: state.voice ?? false))
            } else {
                #expect(entry == nil)
            }
            // Handed over once.
            #expect(router.takeState(CoachMode.MockEntry.self, for: route) == nil)
        }
        // An empty suggestion id opens the plain setup, as the web's falsy `start`.
        let router = Router()
        CoachMode.openMockSetup("", router: router)
        #expect(router.paths[.coach] == [.mockSetup(start: nil)])
    }

    @Test func studyOpensANewConversationWithItsFirstTurn() async throws {
        let catalog = try await ContentStore.shared.content()
        #expect(golden.studies.count == 3)
        for g in golden.studies {
            let attached = try g.attached.map { a in
                CoachMode.Attached(question: try #require(catalog.question(id: a.questionId)), open: a.open, shown: a.shown)
            }
            let router = Router()
            CoachMode.openStudy(
                g.lesson, message: g.message, files: g.files, attached: attached,
                voice: g.voice ?? false, router: router)
            let route = Route.studySession(lesson: g.lesson, conversation: "new")
            #expect(g.path == "/sessions/\(g.lesson)?c=new")
            #expect(router.page == .coach)
            #expect(router.paths[.coach] == [route])

            let entry = try #require(router.takeState(CoachMode.StudyEntry.self, for: route))
            #expect(entry.message == g.state.message)
            #expect(entry.files == g.state.files)
            #expect(entry.voice == g.state.voice)
            #expect(entry.attached.map { Golden.Attached(questionId: $0.question.id, open: $0.open, shown: $0.shown) } == g.state.attached)
            #expect(router.takeState(CoachMode.StudyEntry.self, for: route) == nil)
        }
    }

    @Test func goToStartAlwaysEmptiesTheCoachStack() {
        let router = Router()
        router.open(.chat)
        let question = Route.question(number: "ACC-1", list: QuestionView())
        router.open(question)
        CoachMode.goToStart(router)
        #expect(router.page == .coach)
        #expect(router.paths[.coach] == [])
        #expect(router.paths[.questions] == [question])
    }
}
