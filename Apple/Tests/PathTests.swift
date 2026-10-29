import Foundation
import Testing
@testable import WSPPrep

/// The path to ready (src/data/path.ts) against the web code's outputs (next-step.json, written by
/// Apple/scripts/goldens/next-step.goldens.ts): for each role's new student, the web test's student,
/// one with unfinished work and a ladder of students at each stage, the five stages with their
/// fills and status lines and every stage's checklist with the addresses its rows open. Then the
/// rule the stages exist for: all five done is ready.
struct PathTests {
    typealias Golden = NextStepTests.Golden

    private static func golden() throws -> Golden { try MetaOrderGoldens.load(Golden.self, "next-step") }

    @Test func stagesAndChecklistsMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        for c in try Self.golden().cases {
            let r = Readiness.readiness(c.role, c.progress, in: catalog)
            let stages = ReadyPath.stages(r, c.progress.drills)
            #expect(
                stages.map { Golden.Stage(id: $0.id.rawValue, name: $0.name, about: $0.about, done: $0.done, fill: $0.fill, status: $0.status, have: $0.have, total: $0.total, shaky: $0.shaky) } == c.stages,
                "\(c.name)"
            )
            #expect(ReadyPath.currentStage(stages)?.id.rawValue == c.stage, "\(c.name)")
            for stage in ReadyPath.STAGE_IDS {
                let items = ReadyPath.stageItems(stage, r, c.progress.drills, in: catalog)
                #expect(
                    items.map { Golden.Item(id: $0.id, title: $0.title, detail: $0.detail, task: $0.task, to: $0.to, done: $0.done, band: $0.band?.rawValue, numbers: $0.numbers) } == c.items[stage.rawValue],
                    "\(c.name) \(stage)"
                )
            }
        }
    }

    /// The path in words follows the stages done, none to all five (path.test.ts).
    @Test func standingFollowsTheStagesDone() {
        func path(_ done: Int) -> [ReadyPath.Stage] {
            (0..<5).map { i in
                ReadyPath.Stage(id: .story, name: "", about: "", done: i < done, fill: 0, status: "", have: 0, total: 0, shaky: 0)
            }
        }
        #expect(ReadyPath.standing(path(0)) == "Just getting started")
        #expect(ReadyPath.standing(path(1)) == "Off to a good start")
        #expect(ReadyPath.standing(path(4)) == "Almost ready")
        #expect(ReadyPath.standing(path(5)) == "Interview ready")
    }

    /// Every row says where it opens: a sealed drill whose address is the row's `to`, or a mock.
    @Test func everyRowOpensASealedDrillOrAMock() async throws {
        let catalog = try await ContentStore.shared.content()
        var drills = 0
        var mocks = 0
        for c in try Self.golden().cases {
            let r = Readiness.readiness(c.role, c.progress, in: catalog)
            for stage in ReadyPath.STAGE_IDS {
                for item in ReadyPath.stageItems(stage, r, c.progress.drills, home: ReadyPath.PATH, in: catalog) {
                    switch item.target {
                    case .drill(let link):
                        drills += 1
                        #expect(link.url == item.to, "\(c.name) \(item.id)")
                        #expect(link.from == ReadyPath.PATH)
                        #expect(catalog.question(number: link.number) != nil, "\(c.name) \(item.id)")
                        switch stage {
                        case .story: #expect(link.set == .story)
                        case .stories: #expect(link.set == .stories)
                        case .core: #expect(link.set == .core(topic: item.title))
                        case .depth: #expect(link.set.kind == "depth")
                        case .mocks: Issue.record("a mock row opened a drill")
                        }
                    case .mock(let start):
                        mocks += 1
                        #expect(stage == .mocks)
                        #expect(start == nil)
                        #expect(item.to == "/mock-interviews", "\(c.name)")
                    }
                }
            }
        }
        #expect(drills > 100 && mocks > 0)
    }

    /// The suggested interview of each kind opens at its setup.
    @Test func mockRowsOpenTheSuggestedInterview() async throws {
        let catalog = try await ContentStore.shared.content()
        let r = Readiness.readiness("Investment Banking", Progress.State(), in: catalog)
        let items = ReadyPath.stageItems(
            .mocks, r, [:], mockStart: [.behavioral: "behavioral-fit", .final: "superday"], in: catalog
        )
        #expect(items.map(\.id) == ["mock-behavioral", "mock-technical", "mock-final"])
        #expect(items.map(\.to) == ["/mock-interviews/new?start=behavioral-fit", "/mock-interviews", "/mock-interviews/new?start=superday"])
        #expect(items[0].target == .mock(start: "behavioral-fit"))
        #expect(items[1].target == .mock(start: nil))
        #expect(items.map(\.task) == Array(repeating: "Take one and pass it", count: 3))
        #expect(items.map(\.detail) == Array(repeating: "Not yet", count: 3))
    }

    /// The stages split the readiness rule exactly: all five done is ready, over every role, drill
    /// history and mock set readiness.json holds.
    @Test func allFiveStagesDoneIsReady() async throws {
        let catalog = try await ContentStore.shared.content()
        struct Golden: Decodable {
            struct Case: Decodable {
                let role: String
                let pattern: String
                let mocks: String
                let ready: Bool
            }
            let patterns: [String: Readiness.Drills]
            let mockSets: [String: [String: [String: Progress.MockInterview]]]
            let readinessCases: [Case]
        }
        let golden = try MetaOrderGoldens.load(Golden.self, "readiness")
        for c in golden.readinessCases {
            var progress = Progress.State()
            progress.drills = try #require(golden.patterns[c.pattern])
            progress.mocks = try #require(golden.mockSets[c.role]?[c.mocks])
            let r = Readiness.readiness(c.role, progress, in: catalog)
            let stages = ReadyPath.stages(r, progress.drills)
            #expect(stages.allSatisfy(\.done) == c.ready, "\(c.role) \(c.pattern) \(c.mocks)")
            #expect((ReadyPath.currentStage(stages) == nil) == c.ready, "\(c.role) \(c.pattern) \(c.mocks)")
        }
        #expect(golden.readinessCases.contains { $0.ready } && golden.readinessCases.contains { !$0.ready })
    }
}
