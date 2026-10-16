import Foundation
import Testing
@testable import WSPPrep

/// The mock interview runner (src/components/mock/InterviewRunner.tsx): InterviewRunner.test.tsx
/// and InterviewRunner.race.test.tsx ported against `InterviewRunnerModel`, with a fake interviewer
/// in place of the stubbed `fetch` (the same replies), plus the Superday break, ending early, and the
/// counter and results lines. React-only checks (the textbox's role and placeholder, the details
/// element's visibility, the h2 tag) are in the port's report.
@MainActor
struct InterviewRunnerTests {
    static let ib = "Investment Banking"

    /// What the interviewer was asked for, in order: "answer", "followup", "summary".
    @MainActor final class Log {
        var kinds: [String] = []
        func record(_ kind: String) { kinds.append(kind) }
    }

    /// A fake interviewer standing in for server/interview.ts: every answer hits every key point,
    /// with no follow-ups, and the summary comes back at the end.
    static func allHit(_ log: Log) -> InterviewRunnerModel.AI {
        InterviewRunnerModel.AI(
            answer: { _, x, _, last, _, _ in
                await log.record("answer")
                return InterviewAI.AnswerReply(
                    results: Array(repeating: Drill.PointResult.hit, count: InterviewAI.count(x)), takeaway: "", follow_up: "",
                    reply: last ? "Great, that’s everything I had." : "Okay.")
            },
            followUp: { _, x, _, _, _ in
                await log.record("followup")
                return InterviewAI.FollowUpReply(results: Array(repeating: Drill.PointResult.hit, count: InterviewAI.count(x)), takeaway: "", reply: "Okay.")
            },
            summary: { _, _ in
                await log.record("summary")
                return InterviewAI.SummaryReply(overall: "A steady interview.", strengths: ["Clear structure"], improve: ["More depth"])
            }
        )
    }

    static func setup(_ change: (inout Mock.Setup) -> Void) -> Mock.Setup {
        var s = Mock.DEFAULT_SETUP
        change(&s)
        return s
    }

    // MARK: InterviewRunner.test.tsx

    @Test func aMockInterviewAsksQuestionAfterQuestionWithNoScoresThenAssessesItAtTheEnd() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let log = Log()
        let m = Mock.startMock(Self.setup { $0.mix = .technical; $0.length = .quick }, Self.ib, Mock.Lists(), in: catalog)
        store.saveMock(m)
        let model = InterviewRunnerModel(id: m.id, progress: store, catalog: catalog, ai: Self.allHit(log))
        #expect(m.rounds[0].turns[0].text.hasPrefix("Hi, thanks for coming in."))
        #expect(InterviewStage(m).counter == "1 of 8")
        // The phone's bar title: the mix with no topic picked, the topic when there's one.
        #expect(InterviewStage(m).shortTitle == "Technical")
        let one = Mock.startMock(Self.setup { $0.topics = ["Valuation"] }, Self.ib, Mock.Lists(), in: catalog)
        #expect(InterviewStage(one).shortTitle == "Valuation")

        for i in 0..<8 {
            let work = try #require(model.send("Answer \(i + 1)"))
            await work.value
            if i < 7 {
                let now = try #require(store.mockById(m.id))
                #expect(InterviewStage(now).counter == "\(i + 2) of 8")
                // No scores while it runs
                #expect(!now.done)
                #expect(!now.rounds[0].turns.contains { $0.text.contains("/10") })
            }
        }

        // The assessment, and every answer saved like a drill
        let done = try #require(store.mockById(m.id))
        #expect(done.done)
        #expect(done.summary?.overall == "A steady interview.")
        let answers = done.rounds.flatMap(\.answers)
        #expect(Mock.outOf(Mock.average(answers.map(\.score))) == "10.0/10")
        #expect(InterviewStage.averageLine(done) == "Average across 8 questions")
        #expect(answers.count == 8)
        #expect(Mock.outOf(answers[0].score) == "10.0/10")
        // Each answer opens its question.
        #expect(InterviewStage.questionRoute(answers[0].number) == .question(number: answers[0].number, list: QuestionView()))
        #expect(answers[0].number.range(of: #"^[A-Z]+-\d+$"#, options: .regularExpression) != nil)
        #expect(log.kinds.filter { $0 == "answer" }.count == 8)
        #expect(log.kinds.last == "summary")
        #expect(store.state.drills.count == 8)
    }

    @Test func aFollowUpAnswerCountsTowardTheQuestionScoredOnBothAnswersTogether() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let ai = InterviewRunnerModel.AI(
            answer: { _, x, _, _, _, _ in
                InterviewAI.AnswerReply(
                    results: Array(repeating: Drill.PointResult.missed, count: InterviewAI.count(x)), takeaway: "Missed it.",
                    follow_up: "And what if the tax rate were zero?", reply: "And what if the tax rate were zero?")
            },
            followUp: { _, x, _, _, _ in
                InterviewAI.FollowUpReply(results: Array(repeating: Drill.PointResult.hit, count: InterviewAI.count(x)), takeaway: "", reply: "Okay.")
            },
            summary: { _, _ in nil }
        )
        let m = Mock.startMock(
            Self.setup { $0.mix = .technical; $0.length = .quick; $0.difficulty = .advanced }, Self.ib, Mock.Lists(), in: catalog)
        store.saveMock(m)
        let model = InterviewRunnerModel(id: m.id, progress: store, catalog: catalog, ai: ai)

        try await #require(model.send("Not sure.")).value
        let asked = try #require(store.mockById(m.id))
        #expect(asked.rounds[0].turns.last?.text == "And what if the tax rate were zero?")
        #expect(asked.current?.followUp == true)
        #expect(InterviewStage(asked).counter == "1 of 8")

        try await #require(model.send("Then no shield.")).value
        let next = try #require(store.mockById(m.id))
        #expect(InterviewStage(next).counter == "2 of 8")
        #expect(next.rounds[0].answers[0].score == 10)
    }

    @Test func aRunningInterviewKeepsTheRecordedSetupConversation() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        var m = Mock.startMock(Self.setup { $0.mix = .technical; $0.length = .quick }, Self.ib, Mock.Lists(), in: catalog)
        m.setupTurns = [.student(text: "Set up a technical interview for this check.")]
        store.saveMock(m)
        let model = InterviewRunnerModel(id: m.id, progress: store, catalog: catalog, ai: Self.allHit(Log()))
        try await #require(model.send("An answer")).value
        let now = try #require(store.mockById(m.id))
        #expect(now.setupTurns == [.student(text: "Set up a technical interview for this check.")])
        #expect(now.rounds[0].turns[0].text.hasPrefix("Hi, thanks for coming in."))
    }

    // MARK: InterviewRunner.race.test.tsx

    /// Holds every interviewer call until the test lets it answer.
    @MainActor final class Gate {
        private var waiters: [CheckedContinuation<Void, Never>] = []
        var waiting: Bool { !waiters.isEmpty }

        func wait() async {
            await withCheckedContinuation { waiters.append($0) }
        }

        func open() {
            let all = waiters
            waiters = []
            for w in all { w.resume() }
        }
    }

    @Test(arguments: ["reset", "replace"])
    func removingProgressWinsOverAnInFlightInterviewScore(_ remove: String) async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let gate = Gate()
        // The web's stub answers { ok: false }: no AI reply, so the rules would score it.
        let ai = InterviewRunnerModel.AI(
            answer: { _, _, _, _, _, _ in await gate.wait(); return nil },
            followUp: { _, _, _, _, _ in await gate.wait(); return nil },
            summary: { _, _ in await gate.wait(); return nil }
        )
        let m = Mock.startMock(Mock.DEFAULT_SETUP, Self.ib, Mock.Lists(), in: catalog)
        store.saveMock(m)
        let model = InterviewRunnerModel(id: m.id, progress: store, catalog: catalog, ai: ai)
        let work = try #require(model.send("Synthetic answer"))
        var spins = 0
        while !gate.waiting, spins < 10_000 {
            await Task.yield()
            spins += 1
        }
        #expect(gate.waiting)
        if remove == "reset" {
            store.resetProgress()
        } else {
            var replaced = store.state
            replaced.mocks = [:]
            try store.restoreBackup(Progress.backupText(replaced), in: catalog)
        }
        gate.open()
        await work.value
        #expect(store.mockById(m.id) == nil)
        #expect(store.state.drills.isEmpty)
    }

    // MARK: Superday, ending early, and the lines on screen

    @Test func aSuperdayBreaksBetweenRoundsWithANewInterviewer() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let log = Log()
        let m = Mock.startMock(Self.setup { $0.mix = .technical; $0.length = .superday }, Self.ib, Mock.Lists(), in: catalog)
        store.saveMock(m)
        let model = InterviewRunnerModel(id: m.id, progress: store, catalog: catalog, ai: Self.allHit(log))
        #expect(InterviewStage(m).counter == "Round 1 of 4 · 1 of 48")
        for i in 0..<12 {
            try await #require(model.send("Answer \(i + 1)")).value
        }
        let between = try #require(store.mockById(m.id))
        #expect(!between.done)
        #expect(InterviewStage(between).between)
        #expect(InterviewStage(between).counter == "Round 1 of 4 · 12 of 48")
        #expect(!log.kinds.contains("summary"))

        model.startRound()
        let next = try #require(store.mockById(m.id))
        #expect(next.rounds.count == 2)
        #expect(next.current != nil)
        #expect(!InterviewStage(next).between)
        #expect(next.rounds[1].turns[0].text.hasPrefix(
            "Hi, thanks for coming in. I'm a Vice President on the team, and this is round 2 of 4. Let's get into it."))
        #expect(InterviewStage(next).counter == "Round 2 of 4 · 13 of 48")
    }

    @Test func endingBeforeAnyAnswerFinishesWithNoAssessment() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let log = Log()
        let m = Mock.startMock(Mock.DEFAULT_SETUP, Self.ib, Mock.Lists(), in: catalog)
        store.saveMock(m)
        let model = InterviewRunnerModel(id: m.id, progress: store, catalog: catalog, ai: Self.allHit(log))
        try await #require(model.end()).value
        let done = try #require(store.mockById(m.id))
        #expect(done.done)
        #expect(done.summary == nil)
        #expect(done.current == nil)
        #expect(log.kinds.isEmpty)
        #expect(InterviewStage.averageLine(done) == "Average across 0 questions")
        #expect(Mock.outOf(Mock.average([])) == "—")
    }

    @Test func nothingIsSentWhileHiddenBusyOrEmpty() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let m = Mock.startMock(Mock.DEFAULT_SETUP, Self.ib, Mock.Lists(), in: catalog)
        store.saveMock(m)
        let model = InterviewRunnerModel(id: m.id, progress: store, catalog: catalog, ai: Self.allHit(Log()))
        #expect(model.send("   ") == nil)
        model.active = false
        #expect(model.send("An answer") == nil)
        #expect(model.end() == nil)
        model.active = true
        let work = try #require(model.send("An answer"))
        #expect(model.send("Another") == nil)
        await work.value
        #expect(!model.busy)
    }

    @Test func aSuperdaysResultsLineGivesEachRound() {
        let a = Progress.MockAnswer(number: "ACC-1", asked: "Q", score: 8, takeaway: "")
        let b = Progress.MockAnswer(number: "ACC-2", asked: "Q", score: 6, takeaway: "")
        let m = Progress.MockInterview(
            id: "m", role: Self.ib, setup: Mock.Setup(mix: .full, topics: [], source: .all, difficulty: .adaptive, length: .superday).stored,
            setupTurns: nil, startedAt: 0, updatedAt: 0, done: true, current: nil, target: "medium",
            rounds: [.init(turns: [], answers: [a, b]), .init(turns: [], answers: [a])], summary: nil)
        #expect(InterviewStage.averageLine(m) == "Average across 3 questions · Round 1: 7.0/10 · Round 2: 8.0/10")
    }
}
