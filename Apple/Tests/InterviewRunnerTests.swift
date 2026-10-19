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
            answer: { _, x, _, last, _, _, _, _, _ in
                await log.record("answer")
                return InterviewAI.AnswerReply(
                    results: Array(repeating: Drill.PointResult.hit, count: InterviewAI.count(x)), takeaway: "", follow_up: "",
                    reply: last ? "Great, that’s everything I had." : "Okay.")
            },
            followUp: { _, x, _, _, _, _ in
                await log.record("followup")
                return InterviewAI.FollowUpReply(results: Array(repeating: Drill.PointResult.hit, count: InterviewAI.count(x)), takeaway: "", reply: "Okay.")
            },
            summary: { _, _, _, _ in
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
            answer: { _, x, _, _, _, _, _, _, _ in
                InterviewAI.AnswerReply(
                    results: Array(repeating: Drill.PointResult.missed, count: InterviewAI.count(x)), takeaway: "Missed it.",
                    follow_up: "And what if the tax rate were zero?", reply: "And what if the tax rate were zero?")
            },
            followUp: { _, x, _, _, _, _ in
                InterviewAI.FollowUpReply(results: Array(repeating: Drill.PointResult.hit, count: InterviewAI.count(x)), takeaway: "", reply: "Okay.")
            },
            summary: { _, _, _, _ in nil }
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

    // MARK: Contracts (interviewAI.ts: format, long, learner, delivery)

    /// What the interviewer was sent, per call.
    @MainActor final class Seen {
        var answer: [(format: InterviewAI.Format?, long: Bool, learner: Bool, followUps: Bool)] = []
        var followUp: [InterviewAI.Format?] = []
        var summary: [(format: InterviewAI.Format?, learner: Bool, delivery: [Drill.Delivery?])] = []
        func record(answer: (InterviewAI.Format?, Bool, Bool, Bool)) { self.answer.append(answer) }
        func record(followUp: InterviewAI.Format?) { self.followUp.append(followUp) }
        func record(summary: (InterviewAI.Format?, Bool, [Drill.Delivery?])) { self.summary.append(summary) }
    }

    static func recording(_ seen: Seen, delivery: Drill.Delivery?, followUp: String = "") -> InterviewRunnerModel.AI {
        InterviewRunnerModel.AI(
            answer: { _, x, followUps, _, _, _, format, long, learner in
                await seen.record(answer: (format, long, learner != nil, followUps))
                return InterviewAI.AnswerReply(
                    results: Array(repeating: Drill.PointResult.hit, count: InterviewAI.count(x)), takeaway: "", delivery: delivery,
                    follow_up: followUp, reply: "Okay.")
            },
            followUp: { _, x, _, _, _, format in
                await seen.record(followUp: format)
                return InterviewAI.FollowUpReply(
                    results: Array(repeating: Drill.PointResult.hit, count: InterviewAI.count(x)), takeaway: "", reply: "Okay.")
            },
            summary: { _, answers, format, learner in
                await seen.record(summary: (format, learner != nil, answers.map(\.delivery)))
                return InterviewAI.SummaryReply(overall: "Fine.", strengths: [], improve: [])
            }
        )
    }

    @Test func aFormatInterviewSendsItsFormatAndAnswerDeliveryAndPressesWithAFollowUp() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let seen = Seen()
        let m = Mock.startMock(Self.setup { $0.format = .resumeStory }, Self.ib, Mock.Lists(), in: catalog)
        store.saveMock(m)
        let model = InterviewRunnerModel(
            id: m.id, progress: store, catalog: catalog, ai: Self.recording(seen, delivery: .fail, followUp: "Why that move?"))
        try await #require(model.send("I started in audit.")).value
        // The resume walkthrough always gets a follow-up; the student model rides along.
        #expect(seen.answer.count == 1)
        #expect(seen.answer[0].format == .resumeStory && seen.answer[0].followUps && seen.answer[0].learner && !seen.answer[0].long)
        // A delivery fail caps a question that hit every point below Nailed It, and is kept.
        let asked = try #require(store.mockById(m.id))
        #expect(asked.rounds[0].answers[0].delivery == .fail)
        #expect(asked.rounds[0].answers[0].score == 9)

        // The follow-up carries the format (no student model), and the first answer's delivery still caps.
        try await #require(model.send("Because of the team.")).value
        #expect(seen.followUp == [.resumeStory])
        #expect(try #require(store.mockById(m.id)).rounds[0].answers[0].score == 9)

        // The one-question script is done: the assessment carries the format, the student model and the delivery.
        #expect(seen.summary.count == 1)
        #expect(seen.summary[0].format == .resumeStory && seen.summary[0].learner && seen.summary[0].delivery == [.fail])
    }

    @Test func aPassingDeliveryKeepsFullMarksAndAnAnswerPastItsTimeIsCutIn() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let seen = Seen()
        let m = Mock.startMock(Self.setup { $0.mix = .technical; $0.length = .quick }, Self.ib, Mock.Lists(), in: catalog)
        store.saveMock(m)
        let model = InterviewRunnerModel(id: m.id, progress: store, catalog: catalog, ai: Self.recording(seen, delivery: .pass))
        try await #require(model.send("Short and built well.")).value
        #expect(try #require(store.mockById(m.id)).rounds[0].answers[0].score == 10)
        #expect(seen.answer[0].format == nil && !seen.answer[0].long)

        // 120 seconds allows 420 words typed (150 a minute, 1.4 over); more is cut in on and fails.
        #expect(InterviewRunnerModel.ranLong(Array(repeating: "word", count: 420).joined(separator: " "), seconds: 120) == false)
        #expect(InterviewRunnerModel.ranLong(Array(repeating: "word", count: 421).joined(separator: " "), seconds: 120))
        try await #require(model.send(Array(repeating: "word", count: 450).joined(separator: " "))).value
        #expect(seen.answer[1].long)
        let now = try #require(store.mockById(m.id))
        #expect(now.rounds[0].answers[1].delivery == .fail && now.rounds[0].answers[1].score == 9)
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
            answer: { _, _, _, _, _, _, _, _, _ in await gate.wait(); return nil },
            followUp: { _, _, _, _, _, _ in await gate.wait(); return nil },
            summary: { _, _, _, _ in await gate.wait(); return nil }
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
        #expect(InterviewStage(m).counter == "Round 1 of 4 · 1 of 24")
        for i in 0..<6 {
            try await #require(model.send("Answer \(i + 1)")).value
        }
        let between = try #require(store.mockById(m.id))
        #expect(!between.done)
        #expect(InterviewStage(between).between)
        #expect(InterviewStage(between).counter == "Round 1 of 4 · 6 of 24")
        #expect(!log.kinds.contains("summary"))

        model.startRound()
        let next = try #require(store.mockById(m.id))
        #expect(next.rounds.count == 2)
        #expect(next.current != nil)
        #expect(!InterviewStage(next).between)
        #expect(next.rounds[1].turns[0].text.hasPrefix(
            "Hi, thanks for coming in. I'm a Vice President on the team, and this is round 2 of 4. Let's get into it."))
        #expect(InterviewStage(next).counter == "Round 2 of 4 · 7 of 24")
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

    // MARK: Live voice

    /// Spoken, it ran long by the clock: past 1.5 × the limit, not by length (InterviewRunner.tsx:259).
    @Test func aSpokenAnswerRunsLongPast15TimesTheLimit() {
        #expect(!InterviewRunnerModel.ranLong(spokenFor: 179, seconds: 120))
        #expect(!InterviewRunnerModel.ranLong(spokenFor: 180, seconds: 120))
        #expect(InterviewRunnerModel.ranLong(spokenFor: 181, seconds: 120))
    }

    final class Longs: @unchecked Sendable { var seen: [Bool] = [] }

    private func spokenRig(askedMsAgo: Double) async throws -> (InterviewRunnerModel, ProgressStore, Longs) {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let longs = Longs()
        var m = Mock.startMock(Self.setup { $0.mix = .technical; $0.length = .quick }, Self.ib, Mock.Lists(), in: catalog)
        m.current?.at = AnswerClock.nowMs - askedMsAgo
        store.saveMock(m)
        let ai = InterviewRunnerModel.AI(
            answer: { _, x, _, _, _, _, _, long, _ in
                longs.seen.append(long)
                return InterviewAI.AnswerReply(
                    results: Array(repeating: Drill.PointResult.hit, count: InterviewAI.count(x)), takeaway: "", follow_up: "", reply: "Next question.")
            },
            followUp: { _, _, _, _, _, _ in nil },
            summary: { _, _, _, _ in nil })
        let model = InterviewRunnerModel(id: m.id, progress: store, catalog: catalog, ai: ai)
        model.since = 0
        return (model, store, longs)
    }

    @Test func aSpokenAnswerIsTheTypedAnswerAndVoiceSaysWhatTheInterviewerSaidAfterIt() async throws {
        let (model, store, longs) = try await spokenRig(askedMsAgo: 30_000)
        let reply = try await model.voiceTurn("It is the discount rate.")
        #expect(reply.hasPrefix("Next question.") || reply.contains("Next question."))
        let turns = try #require(store.mockById(model.id)?.rounds.last?.turns)
        #expect(turns.contains { $0.from == .student && $0.text == "It is the discount rate." })
        #expect(longs.seen == [false])
    }

    @Test func aLongSpokenAnswerIsCutInByTheClock() async throws {
        let (model, store, longs) = try await spokenRig(askedMsAgo: 181_000)
        _ = try await model.voiceTurn("Short words, long wait.")
        #expect(longs.seen == [true])
        // Delivery fails, so the score is capped.
        let answer = try #require(store.mockById(model.id)?.rounds.last?.answers.last)
        #expect(answer.delivery == .fail)
    }
}
