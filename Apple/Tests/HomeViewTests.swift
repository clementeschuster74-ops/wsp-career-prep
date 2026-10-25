import Foundation
import Testing
@testable import WSPPrep

/// Parity with src/components/home/Home.tsx and its Home.test.tsx: Home's greeting, Up next (the
/// rules' step with no AI, the AI's pick with its reason), the practice streak, the four counts,
/// Your level (level, ladder fills, stages done, the goal line), the path strip, Weak spots, Mock
/// interviews and every By topic row, against the web's rendered page for an empty student, the
/// reviewers' demo progress for several roles, and a student at the goal
/// (Apple/scripts/goldens/home.json, written by home.goldens.tsx in UTC).
///
/// The streak's days are local calendar days, so they match the web's only where the machine's zone
/// is the golden's: run with `TEST_RUNNER_TZ=UTC` for those checks (the rest holds in any zone).
struct HomeViewTests {
    struct Golden: Decodable {
        struct Rung: Decodable {
            let label: String
            let current: Bool
            let width: String
        }
        struct Action: Decodable {
            let label: String
            let name: String
        }
        struct Topic: Decodable {
            let topic: String
            let level: String
            let count: String
            let concepts: String?
            let avg: String?
            let goal: String?
            let action: Action?
            let done: String?
        }
        struct UpNext: Decodable {
            let button: String
            let texts: [String]
        }
        struct Streak: Decodable {
            let count: String
            let best: String?
            let days: [String]
            let nudge: String?
        }
        struct Scenario: Decodable {
            let label: String
            let role: String
            let name: String
            let backup: String
            let greeting: String
            let interviewLine: String?
            let upNext: UpNext
            let streak: Streak
            let stats: [String]
            let level: String
            let ladder: [Rung]
            let stagesDone: String
            let goal: String
            let path: [String]
            let weakSpots: [String]
            let mockInterviews: [String]
            let topics: [Topic]
        }
        struct AI: Decodable {
            let reason: String
            let button: String
            let texts: [String]
        }
        let timeZone: String
        let made: Double
        let scenarios: [Scenario]
        let ai: AI
    }

    static func golden() throws -> Golden {
        try MetaOrderGoldens.load(Golden.self, "home")
    }

    /// Whether this machine's zone is the golden's, so the streak's local days are the web's.
    static func inGoldenZone(_ golden: Golden) -> Bool {
        TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: golden.made / 1000)) == 0
    }

    @Test func goldensCoverEveryState() throws {
        let golden = try Self.golden()
        let topics = golden.scenarios.flatMap(\.topics)
        #expect(golden.scenarios.contains { $0.greeting.hasPrefix("Welcome back") })
        #expect(golden.scenarios.contains { !$0.greeting.hasPrefix("Welcome back") })
        #expect(topics.contains { $0.level == "Not tested" })
        #expect(topics.contains { $0.level == "Managing Director" })
        #expect(topics.contains { $0.avg == nil } && topics.contains { $0.avg != nil })
        #expect(topics.contains { $0.action == nil } && topics.contains { $0.action != nil })
        #expect(golden.scenarios.contains { $0.weakSpots.isEmpty } && golden.scenarios.contains { !$0.weakSpots.isEmpty })
        #expect(golden.scenarios.contains { $0.goal.contains("You’ve reached it") })
        #expect(golden.scenarios.contains { $0.streak.nudge == nil } && golden.scenarios.contains { $0.streak.nudge != nil })
    }

    @Test func matchesTheWebsRenderedPage() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        let zone = Self.inGoldenZone(golden)
        for s in golden.scenarios {
            let at = s.label
            let progress = try Progress.readBackup(s.backup, in: catalog).progress
            let data = HomeData(progress, role: s.role, in: catalog)
            let report = data.report

            // The greeting, and no countdown without an interview date.
            let first = HomeRules.firstName(Student.studentName(s.name))
            #expect(HomeRules.greeting(returning: HomeRules.returning(progress), first: first) == s.greeting, "\(at)")
            #expect(HomeRules.countdown(days: nil) == s.interviewLine, "\(at)")

            // Up next: the rules' first step, with no reason, under the stage's name.
            let steps = NextStep.candidates(data.here, data.hereItems, in: catalog)
            let chosen = try #require(HomeRules.recommended(steps, pickId: nil, reason: nil))
            #expect(chosen.reason == nil)
            #expect([HomeRules.kicker(step: chosen.step, stage: data.here), chosen.step.title, chosen.step.detail, chosen.step.action.label] == s.upNext.texts, "\(at)")
            #expect(HomeRules.upNextLabel(chosen.step) == s.upNext.button, "\(at)")

            // The practice streak (local days; see the suite's note).
            if zone {
                let days = Activity.practiceDays(progress)
                let streak = Activity.streaks(days, now: golden.made)
                #expect(String(streak.current) == s.streak.count, "\(at)")
                #expect(HomeRules.best(streak.longest) == s.streak.best, "\(at)")
                let week = HomeRules.week(days, now: golden.made)
                #expect(week.map(\.label) == s.streak.days, "\(at)")
                let nudge = !(week.last?.practiced ?? false) && data.nextItem != nil ? HomeRules.nudge(current: streak.current) : nil
                #expect(nudge == s.streak.nudge, "\(at)")
            }

            // The four counts.
            let counts = HomeRules.counts(progress, role: s.role, in: catalog)
            #expect([
                HomeRules.count(counts.drilled) + "Questions drilled",
                HomeRules.count(counts.nailed) + "Questions nailed",
                HomeRules.count(counts.sessions) + "Study sessions completed",
                HomeRules.count(counts.passed) + "Mock interviews passed",
            ] == s.stats, "\(at)")

            // Your level.
            let m = report.technical
            #expect(HomeRules.levelTitle(report) == s.level, "\(at)")
            #expect(Readiness.LEVELS.map(\.rawValue) == s.ladder.map(\.label), "\(at)")
            for (i, rung) in s.ladder.enumerated() {
                #expect("\(HomeRules.ladderFill(i, index: m.levelIndex, progress: m.progress))%" == rung.width, "\(at) rung \(i)")
                #expect((i == m.levelIndex) == rung.current, "\(at) rung \(i)")
            }
            #expect(HomeRules.stagesDone(data.path) == s.stagesDone, "\(at)")
            #expect(HomeRules.goalLine(m) == s.goal, "\(at)")

            // The path strip.
            #expect(data.path.map { HomeRules.stageLabel($0, here: $0.id == data.here?.id) } == s.path, "\(at)")

            // Weak spots and Mock interviews: each row's text, as the web's list item reads.
            let weak = Focus.focusAreas(progress.drills, progress.focus, progress.sessions, in: catalog).concepts
            #expect(weak.map { $0.concept.title + HomeRules.weakMeta($0, in: catalog) + HomeRules.weakLink($0).label } == s.weakSpots, "\(at)")
            let mocks = Progress.mocksByDate(progress).filter(\.done)
            #expect(mocks.map { m in
                Progress.mockTitle(m) + HomeRules.mockMeta(m) + (HomeRules.mockResult(m, role: s.role, in: catalog)?.text ?? "")
            } == s.mockInterviews, "\(at)")

            // By topic.
            #expect(report.card.topics.map(\.topic) == s.topics.map(\.topic), "\(at)")
            for (t, w) in zip(report.card.topics, s.topics) {
                let row = "\(at) \(w.topic)"
                #expect(HomeRules.levelText(t).text == w.level, "\(row)")
                #expect(HomeRules.countText(t) == w.count, "\(row)")
                #expect(HomeRules.conceptsText(HomeRules.concepts(t.topic, progress, in: catalog)) == w.concepts, "\(row)")
                #expect(HomeRules.average(t) == w.avg, "\(row)")
                #expect((HomeRules.started(t) ? HomeRules.toGoal(t) : nil) == w.goal, "\(row)")
                let action = NextStep.topicAction(t)
                #expect(action?.label == w.action?.label, "\(row)")
                #expect(action.map { "\($0.label): \(t.topic)" } == w.action?.name, "\(row)")
                #expect((action == nil ? "Done" : nil) == w.done, "\(row)")
            }
        }
    }

    /// Home.test.tsx: the rules' step until the AI answers, then the AI's pick (the second
    /// candidate it was offered) with its reason under it.
    @Test func theAIsPickReplacesTheRulesStep() async throws {
        let catalog = try await ContentStore.shared.content()
        let ai = try Self.golden().ai
        let data = HomeData(Progress.State(), role: "Investment Banking", in: catalog)
        let steps = NextStep.candidates(data.here, data.hereItems, in: catalog)
        #expect(steps.count > 1)

        let picked = try #require(HomeRules.recommended(steps, pickId: steps[1].id, reason: ai.reason))
        #expect(picked.reason == ai.reason)
        #expect([
            HomeRules.kicker(step: picked.step, stage: data.here), picked.step.title, picked.step.detail,
            "\(ai.reason) · Picked by AI", picked.step.action.label,
        ] == ai.texts)
        #expect(HomeRules.upNextLabel(picked.step) == ai.button)

        // A pick that names no offered step, or comes without a reason, leaves the rules' step.
        #expect(HomeRules.recommended(steps, pickId: "nope", reason: ai.reason)?.step.id == steps.first?.id)
        #expect(HomeRules.recommended(steps, pickId: steps[1].id, reason: nil)?.reason == nil)
    }

    /// With no unfinished item (every stage done) the card says so and offers a mock interview.
    @Test func theDoneStateOffersAMock() {
        #expect(HomeRules.recommended([], pickId: nil, reason: nil) == nil)
        #expect(HomeRules.DONE_STEP.title == "Every stage is done")
        #expect(HomeRules.DONE_STEP.detail == "Keep it fresh with a mock interview.")
        #expect(HomeRules.DONE_STEP.action.label == "Mock interviews")
        #expect(HomeRules.DONE_STEP.action.to == "/mock-interviews")
        #expect(HomeRules.kicker(step: nil, stage: nil) == "Up next")
    }
}
