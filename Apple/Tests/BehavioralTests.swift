import Foundation
import Testing
@testable import WSPPrep

/// src/data/behavioral.test.ts: the milestones per role, a milestone done when its question is
/// nailed on the latest try, mocks by kind, and the pass rule. (The web's own milestone and mock
/// outputs for every role are pinned in ReadinessTests, from readiness.json.)
struct BehavioralTests {
    static let ib = "Investment Banking"

    /// A drill on this question, nailed (every point hit) or not.
    static func drilled(_ number: String, nailed: Bool, in catalog: Catalog) throws -> Readiness.Drills {
        let x = try #require(catalog.question(number: number))
        var points = (x.keyPoints ?? []).filter { !Drill.isWatchOut($0) }.map { _ in Drill.PointResult.hit }
        if !nailed { points[0] = .missed }
        return [x.id: Progress.DrillRecord(verdict: .ready, at: 1, attempts: [Progress.Attempt(at: 1, verdict: .ready, points: points)])]
    }

    /// A question that isn't always-asked for Investment Banking, so a low score on it can't fail a mock.
    static func filler(in catalog: Catalog) throws -> String {
        try #require((catalog.topicQuestions["Brainteasers"] ?? []).first { Relevance.askTierOf(ib, $0, in: catalog) != .always }).number
    }

    static func mock(_ mix: String, _ scores: [Double], topics: [String] = [], difficulty: String = "adaptive", length: String = "interview", numbers: [String] = [], filler: String, done: Bool = true) -> Progress.MockInterview {
        Progress.MockInterview(
            id: "m", role: ib,
            setup: .init(mix: mix, topics: topics, source: "all", difficulty: difficulty, length: length),
            startedAt: 1, updatedAt: 1, done: done, target: "standard",
            rounds: [.init(turns: [], answers: scores.enumerated().map { i, s in
                Progress.MockAnswer(number: i < numbers.count ? numbers[i] : filler, asked: "", score: s, takeaway: "")
            })]
        )
    }

    @Test func everyHardCodedQuestionNumberIsALiveQuestion() async throws {
        let catalog = try await ContentStore.shared.content()
        for n in Behavioral.MILESTONE_QUESTIONS { #expect(catalog.question(number: n)?.number == n, "\(n)") }
        #expect(Set(Behavioral.MILESTONE_QUESTIONS).isSuperset(of: ["BEH-2", "BEH-3", "LBO-53"]))
    }

    @Test func perRoleYourStoryTheFourStoriesThePieceAndThreeMocksNoneDoneToStart() async throws {
        let catalog = try await ContentStore.shared.content()
        for role in catalog.roles {
            let m = Behavioral.milestones(role, Progress.State(), in: catalog)
            var groups: [Behavioral.MilestoneGroup] = []
            for x in m where !groups.contains(x.group) { groups.append(x.group) }
            #expect(groups == [.story, .stories, .piece, .mock], "\(role)")
            #expect(m.filter { $0.group == .stories }.count == 4)
            #expect(m.filter { $0.group == .mock }.map(\.mock) == [.behavioral, .technical, .final])
            #expect(m.allSatisfy { !$0.done })
            let numbers = m.compactMap(\.number)
            #expect(Set(numbers).count == numbers.count, "\(role)")
        }
    }

    @Test func aMilestoneIsDoneWhenItsQuestionIsNailedOnTheLatestTry() async throws {
        let catalog = try await ContentStore.shared.content()
        func about(_ nailed: Bool) throws -> Bool {
            var p = Progress.State()
            p.drills = try Self.drilled("BEH-2", nailed: nailed, in: catalog)
            return Behavioral.milestones(Self.ib, p, in: catalog).first { $0.number == "BEH-2" }!.done
        }
        #expect(try about(false) == false)
        #expect(try about(true) == true)
    }

    @Test func mocksCountByKind() async throws {
        let catalog = try await ContentStore.shared.content()
        let f = try Self.filler(in: catalog)
        func passed(_ m: Progress.MockInterview) -> [String] {
            var p = Progress.State()
            p.mocks["m"] = m
            return Behavioral.milestones(Self.ib, p, in: catalog).filter { $0.group == .mock && $0.done }.map(\.id)
        }
        #expect(passed(Self.mock("behavioral", [8, 8, 7, 9], filler: f)) == ["mock-behavioral"])
        #expect(passed(Self.mock("behavioral", [8, 8, 3, 3], filler: f)).isEmpty)
        var coffee = Self.mock("behavioral", [8, 8, 7, 9], filler: f)
        coffee.setup.format = .coffeeChat
        #expect(passed(coffee).isEmpty)
        #expect(passed(Self.mock("technical", [8, 8, 7, 9], filler: f)) == ["mock-technical"])
        // One category's mock isn't a technical mock
        #expect(passed(Self.mock("technical", [8, 8, 7, 9], topics: ["Accounting"], filler: f)).isEmpty)
        #expect(passed(Self.mock("full", [8, 8, 7, 9], length: "superday", filler: f)) == ["mock-final"])
        #expect(passed(Self.mock("full", [8, 8, 7, 9], difficulty: "advanced", filler: f)) == ["mock-final"])
        #expect(passed(Self.mock("full", [8, 8, 7, 9], filler: f)).isEmpty)
        #expect(Behavioral.mockKindOfSetup(mix: "full", topics: [], difficulty: "adaptive") == nil)
        #expect(Behavioral.mockKindOfSetup(mix: "full", topics: [], difficulty: "adaptive", length: "superday") == .final)
    }

    @Test func thePassRuleNeedsFinishedFourAnswersThreeQuartersGoodAndNoAlwaysAskedShaky() async throws {
        let catalog = try await ContentStore.shared.content()
        let f = try Self.filler(in: catalog)
        func result(_ m: Progress.MockInterview) -> Behavioral.MockResult { Behavioral.mockResult(Self.ib, m, in: catalog) }
        #expect(Behavioral.PASS.share == 0.75 && Behavioral.PASS.min == 4)
        // Three answers is too short, however good
        #expect(!result(Self.mock("behavioral", [10, 10, 10], filler: f)).passed)
        #expect(result(Self.mock("behavioral", [10, 10, 10, 10], filler: f)).passed)
        // 3 of 4 is exactly 75%; 7 is the lowest Almost There score, 6 is Shaky
        #expect(result(Self.mock("behavioral", [7, 7, 7, 6], filler: f)).passed)
        #expect(!result(Self.mock("behavioral", [7, 7, 6, 6], filler: f)).passed)
        // Not finished
        #expect(!result(Self.mock("behavioral", [10, 10, 10, 10], filler: f, done: false)).passed)
        // One always-asked question Shaky fails it, however good the rest; any other Shaky doesn't
        let rest: [Double] = [10, 10, 10, 10, 10, 10, 10]
        func withShaky(_ n: String) -> Progress.MockInterview {
            Self.mock("behavioral", rest + [3], numbers: rest.map { _ in f } + [n], filler: f)
        }
        #expect(result(withShaky("BEH-2")) == Behavioral.MockResult(answers: 8, good: 7, shakyAlways: 1, passed: false))
        let other = result(withShaky(f))
        #expect(other.shakyAlways == 0 && other.passed)
        // Said in the checklist: the best try so far
        var p = Progress.State()
        p.mocks["m"] = withShaky("BEH-2")
        let near = Behavioral.milestones(Self.ib, p, in: catalog).first { $0.id == "mock-behavioral" }
        #expect(near?.detail == "Best 7 of 8 · 1 shaky")
    }
}
