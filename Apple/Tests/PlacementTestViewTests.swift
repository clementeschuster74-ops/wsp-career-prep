import Foundation
import Testing
@testable import WSPPrep

/// src/components/report/PlacementTest.race.test.tsx ("reset wins over placement scoring that
/// finishes later"), plus the web's own screen copy for real students (start pages for several
/// interview dates and roles, a runner part answered with a topic stopped early, results with and
/// without a plan): Apple/scripts/goldens/placement-test.json, written by
/// placement-test.goldens.tsx. React-only assertions (the DOM, the textbox's role) aren't ported.
@MainActor
struct PlacementTestViewTests {
    static let role = "Investment Banking"

    // MARK: The web's race test

    /// A scoring call held open until the test releases it, like the web's unresolved fetch.
    @MainActor final class Gate {
        private var continuation: CheckedContinuation<DrillAI.AIAttempt?, Never>?
        private var released = false
        private(set) var waiting = false

        func wait() async -> DrillAI.AIAttempt? {
            if released { return nil }
            return await withCheckedContinuation { c in
                continuation = c
                waiting = true
            }
        }

        /// The web's `finish({ ok: false })`: the gateway answered with an error, so no AI reply.
        func release() {
            released = true
            continuation?.resume(returning: nil)
            continuation = nil
        }
    }

    /// The start's rows (clemente's own canvas edit, 2026-10-16): the count, the time from the
    /// test's length, one short line each, and the plan to the interview only when there is a date
    /// to come.
    @Test func startFactsAreShortAndTheTimeIsTheTests() async throws {
        let catalog = try await ContentStore.shared.content()
        let items = Array(repeating: "x", count: Placement.TEST_SIZE)
        let full = PlacementCopy.facts(items, interviewDate: "2099-11-20", in: catalog)
        #expect(full.map(\.title) == [
            "50 questions from your list", "75 min", "Out loud or typed", "Scored at the end", "Stop whenever you like",
        ])
        #expect(full.dropFirst().map(\.detail) == [
            "90 seconds a question, never cut off.",
            "Dictate or type two to four sentences.",
            "Right, partly right or wrong. It builds your plan to \(Plan.formatDay("2099-11-20")).",
            "Saved as you go, and counts as practice.",
        ])
        // No date, or one already past: no plan clause.
        #expect(PlacementCopy.facts(items, interviewDate: nil, in: catalog)[3].detail == "Right, partly right or wrong.")
        #expect(PlacementCopy.facts(items, interviewDate: "2000-01-03", in: catalog)[3].detail == "Right, partly right or wrong.")
        #expect(PlacementCopy.facts(["x"], interviewDate: nil, in: catalog)[0].title == "1 question from your list")
        // A short list (few questions left for the role): 20 × 90 s.
        #expect(PlacementCopy.facts(Array(repeating: "x", count: 20), interviewDate: nil, in: catalog)[1].title == "30 min")
    }

    @Test func resetWinsOverPlacementScoringThatFinishesLater() async throws {
        let catalog = try await ContentStore.shared.content()
        let progress = ProgressStore(fileURL: nil)
        progress.resetProgress()
        progress.savePlacement { _ in
            Progress.Placement(
                role: Self.role, items: ["acc-statements-001"], startedAt: Progress.now(), finishedAt: nil, byRules: 0)
        }
        let gate = Gate()
        let model = PlacementTestModel(scorer: { _, _ in await gate.wait() })
        let x = try #require(catalog.question(id: "acc-statements-001"))

        let scoring = model.submit(x, "Synthetic answer", progress: progress)
        #expect(model.pending == [x.id])
        while !gate.waiting { await Task.yield() }
        progress.resetProgress()
        gate.release()
        await scoring?.value

        #expect(progress.state.placement == nil)
        #expect(progress.state.drills.isEmpty)
        #expect(model.pending.isEmpty)

        // Start the test, then I don't know: that answer saves.
        let items = Placement.selectTest(Self.role, progress.state.drills, in: catalog)
        PlacementTestModel.start(Self.role, items, progress: progress)
        let test = try #require(PlacementTestModel.test(progress.state.placement, role: Self.role))
        let run = PlacementTestModel.run(Placement.testItems(test, progress.state.drills, in: catalog), pending: model.pending)
        let next = try #require(run.next)
        model.submit(next.question, nil, progress: progress)
        #expect(progress.state.drills.count == 1)
        #expect(progress.state.drills[next.question.id]?.verdict == .needsWork)
    }

    /// A reply that lands after the test restarted belongs to the old test: it is dropped, so it
    /// never counts in the new one (break-it round 1; the web has the same race).
    @Test func aReplyFromBeforeARestartIsDropped() async throws {
        let catalog = try await ContentStore.shared.content()
        let progress = ProgressStore(fileURL: nil)
        progress.resetProgress()
        let first = Progress.Placement(
            role: Self.role, items: ["acc-statements-001"], startedAt: 1_000, finishedAt: nil, byRules: 0)
        progress.savePlacement { _ in first }
        let gate = Gate()
        let model = PlacementTestModel(scorer: { _, _ in await gate.wait() })
        let x = try #require(catalog.question(id: "acc-statements-001"))

        let scoring = model.submit(x, "Synthetic answer", progress: progress)
        while !gate.waiting { await Task.yield() }
        progress.savePlacement { _ in
            Progress.Placement(role: first.role, items: first.items, startedAt: 2_000, finishedAt: nil, byRules: 0)
        }
        gate.release()
        await scoring?.value

        #expect(progress.state.drills.isEmpty)
        #expect(progress.state.placement?.byRules == 0)
        #expect(model.pending.isEmpty)
    }

    /// A late reply that still applies is saved, scored by key terms when AI isn't available, and
    /// counted in `byRules`.
    @Test func lateScoringWithoutAIUsesKeyTerms() async throws {
        let catalog = try await ContentStore.shared.content()
        let progress = ProgressStore(fileURL: nil)
        progress.savePlacement { _ in
            Progress.Placement(
                role: Self.role, items: ["acc-statements-001"], startedAt: Progress.now(), finishedAt: nil, byRules: 0)
        }
        let model = PlacementTestModel(scorer: { _, _ in nil })
        let x = try #require(catalog.question(id: "acc-statements-001"))
        await model.submit(x, "Synthetic answer", progress: progress)?.value
        #expect(progress.state.drills[x.id]?.attempts?.count == 1)
        #expect(progress.state.placement?.byRules == 1)
        #expect(model.pending.isEmpty)
    }

    @Test func iDontKnowMissesEveryPointButTheTrap() async throws {
        let catalog = try await ContentStore.shared.content()
        let x = try #require(catalog.all.first { ($0.keyPoints ?? []).contains(where: Drill.isWatchOut) })
        let score = PlacementTestModel.blank(x)
        #expect(score.points.map(\.point) == (x.keyPoints ?? []).filter { !Drill.isWatchOut($0) })
        #expect(score.points.allSatisfy { $0.result == .missed })
        #expect(score.verdict == .needsWork)
        #expect(score.by == .rules)
    }

    @Test func copyHelpers() {
        #expect(PlacementCopy.timer(90) == "1:30")
        #expect(PlacementCopy.timer(61) == "1:01")
        #expect(PlacementCopy.timer(0) == "0:00")
        #expect(PlacementCopy.scoringLine(pending: 1) == "Scoring your last answer…")
        #expect(PlacementCopy.scoringLine(pending: 3) == "Scoring your last 3 answers…")
        #expect(PlacementCopy.number(20) == "20")
        #expect(PlacementCopy.number(2.5) == "2.5")
        #expect(PlacementCopy.topicsLine([.init(label: "EV & Cap Structure", count: 7)]) == "EV\u{00A0}&\u{00A0}Cap\u{00A0}Structure\u{00A0}7")
    }

    // MARK: The web's screens

    struct Golden: Decodable {
        struct Goals: Decodable {
            let interviewDate: String?
        }
        struct Fact: Decodable {
            let title: String
            let detail: String
        }
        struct Topic: Decodable {
            let topic: String
            let note: String?
            let counts: String
        }
        struct Answer: Decodable {
            let number: String
            let q: String
            let label: String
        }
        struct Case: Decodable {
            let label: String
            let role: String
            let goals: Goals
            let backup: String
            let heading: String
            let screen: String
            // Start
            let intro: String?
            let facts: [Fact]?
            let start: String?
            let note: String?
            // Runner
            let line: String?
            let timer: String?
            let question: String?
            let footer: String?
            // Runner and results
            let meta: String?
            // Results
            let summary: String?
            let status: String?
            let action: String?
            let topics: [Topic]?
            let answers: [Answer]?
        }

        let made: Double
        let cases: [Case]
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/placement-test.json")
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    @Test func matchesTheWebsScreens() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        let now = golden.made
        #expect(Set(golden.cases.map(\.screen)) == ["start", "runner", "results"])
        for c in golden.cases {
            let progress = ProgressStore(fileURL: nil)
            try progress.restoreBackup(c.backup, in: catalog)
            let date = c.goals.interviewDate
            let test = PlacementTestModel.test(progress.state.placement, role: c.role)
            let fresh = c.label == "start-again"
            let screen = test == nil || fresh ? "start" : (test?.finishedAt ?? 0) == 0 ? "runner" : "results"
            #expect(screen == c.screen, "\(c.label)")

            switch c.screen {
            case "start":
                #expect(c.heading == "Placement test")
                let items = Placement.selectTest(c.role, progress.state.drills, in: catalog)
                #expect(PlacementCopy.intro(count: items.count, role: c.role, interviewDate: date, now: now) == c.intro, "\(c.label)")
                let facts = PlacementCopy.facts(items, interviewDate: date, now: now, in: catalog).map {
                    Golden.Fact(title: $0.title, detail: $0.detail.replacingOccurrences(of: "\u{00A0}", with: " "))
                }
                // The first fact's topics line is the web's; the titles and the other lines are
                // clemente's (web-fixes "Placement test, start").
                #expect(facts.first?.detail == c.facts?.first?.detail, "\(c.label)")
                #expect(facts.count == c.facts?.count, "\(c.label)")
                #expect((test == nil ? "Start the test" : "Start again") == c.start, "\(c.label)")
                #expect(test.map { PlacementCopy.replaceNote($0.startedAt) } == c.note, "\(c.label)")

            case "runner":
                let t = try #require(test)
                #expect(c.heading == "Placement test")
                let run = PlacementTestModel.run(Placement.testItems(t, progress.state.drills, in: catalog), pending: [])
                let next = try #require(run.next)
                #expect(PlacementCopy.runLine(run) == c.line, "\(c.label)")
                let always = Relevance.tierOf(c.role, "focused", next.question, in: catalog) == .always
                #expect(PlacementCopy.askMeta(next.topic, always: always, in: catalog) == c.meta, "\(c.label)")
                #expect(PlacementCopy.timerLabel(Placement.SECONDS_PER_QUESTION) == c.timer)
                #expect(next.question.q == c.question)
                #expect(c.footer == "Answers save as you go. Results and your plan come at the end.")

            default:
                let t = try #require(test)
                #expect(c.heading == "Placement test results")
                let items = Placement.testItems(t, progress.state.drills, in: catalog)
                let topics = Placement.testTopics(items)
                #expect(PlacementCopy.resultsMeta(t, role: c.role, topics: topics, in: catalog) == c.meta, "\(c.label)")
                #expect(PlacementCopy.summary(PlacementCopy.Tally(topics)) == c.summary, "\(c.label)")
                let plan = Plan.planApplies(progress.state.plan, c.role, date, now: now) ? progress.state.plan : nil
                #expect(PlacementCopy.statusLine(building: false, plan: plan, interviewDate: date, now: now) == c.status, "\(c.label)")
                #expect(PlacementCopy.action(building: false, plan: plan, interviewDate: date, now: now)?.label == c.action, "\(c.label)")
                let rows = topics.map { tp in
                    Golden.Topic(
                        topic: tp.topic,
                        note: tp.stopped ? "Stopped early: study it before more questions" : nil,
                        counts: PlacementCopy.topicCounts(tp))
                }
                #expect(rows.map(\.topic) == c.topics?.map(\.topic), "\(c.label)")
                #expect(rows.map(\.note) == c.topics?.map(\.note), "\(c.label)")
                #expect(rows.map(\.counts) == c.topics?.map(\.counts), "\(c.label)")
                let answers = items.compactMap { i in i.result.map { (i.question, $0) } }
                #expect(answers.map { $0.0.number } == c.answers?.map(\.number), "\(c.label)")
                #expect(answers.map { $0.0.q } == c.answers?.map(\.q), "\(c.label)")
                #expect(answers.map { PlacementCopy.resultLabel($0.1) } == c.answers?.map(\.label), "\(c.label)")
            }
        }
    }

    /// While a plan builds the status says so and offers nothing; with a date but no plan it offers
    /// Build my plan.
    @Test func planStatusWhileBuilding() throws {
        let golden = try Self.golden()
        let now = golden.made
        #expect(PlacementCopy.statusLine(building: true, plan: nil, interviewDate: "2026-11-14", now: now)
            == "Building your plan to Sat, Nov 14…")
        #expect(PlacementCopy.action(building: true, plan: nil, interviewDate: "2026-11-14", now: now) == nil)
        #expect(PlacementCopy.action(building: false, plan: nil, interviewDate: "2026-11-14", now: now) == .buildPlan)
    }
}
