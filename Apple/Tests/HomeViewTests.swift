import Foundation
import Testing
@testable import WSPPrep

/// Parity with src/components/home/Home.tsx and its Home.test.tsx, against the web's rendered page
/// for an empty student, the reviewers' demo progress for several roles, and students at the goal
/// (Apple/scripts/goldens/home.json, written by home.goldens.tsx in UTC): the greeting, Your next
/// step, the practice streak and its freezes, the strip (the stage, the level, the four counts),
/// Quick actions, Achievements, Weak spots, Mock interviews and every By topic row.
///
/// The streak's days are local calendar days, so they match the web's only where the machine's zone
/// is the golden's: run with `TEST_RUNNER_TZ=UTC` for those checks (the rest holds in any zone).
struct HomeViewTests {
    struct Golden: Decodable {
        struct Action: Decodable {
            let label: String
            let name: String
        }
        struct Topic: Decodable {
            let topic: String
            let level: String?
            let count: String?
            let concepts: String?
            let avg: String?
            let goal: String?
            let action: Action?
            let done: String?
        }
        struct Hero: Decodable {
            let name: String
            let title: String
        }
        struct Streak: Decodable {
            let count: String
            let best: String?
            let days: [String]
            let freezes: String?
            let nudge: String?
        }
        struct Level: Decodable {
            let name: String
            let text: String
        }
        struct Achievements: Decodable {
            let count: String
            let shown: [String]
            let next: String?
        }
        struct Scenario: Decodable {
            let label: String
            let role: String
            let name: String
            let backup: String
            let greeting: String
            let hero: Hero
            let streak: Streak
            let stats: [String]
            let level: Level
            let quick: [[String]]
            let achievements: Achievements
            let weakSpots: [String]
            let mockInterviews: [String]
            let topics: [Topic]
        }
        let timeZone: String
        let made: Double
        let scenarios: [Scenario]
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
        #expect(topics.contains { $0.level == "Managing Director" })
        #expect(topics.contains { $0.avg == nil } && topics.contains { $0.avg != nil })
        #expect(topics.contains { $0.action == nil } && topics.contains { $0.action != nil })
        #expect(golden.scenarios.contains { $0.weakSpots.isEmpty } && golden.scenarios.contains { !$0.weakSpots.isEmpty })
        #expect(golden.scenarios.contains { $0.level.text.hasSuffix("the top level") })
        #expect(golden.scenarios.contains { $0.streak.nudge == nil } && golden.scenarios.contains { $0.streak.nudge != nil })
        #expect(golden.scenarios.contains { $0.quick[0] == ["Drill a topic"] } && golden.scenarios.contains { $0.quick[0][0] == "Jump back in" })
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

            let first = HomeRules.firstName(Student.studentName(s.name))
            #expect(HomeRules.greeting(returning: HomeRules.returning(progress), first: first) == s.greeting, "\(at)")

            // Your next step: the rules' pick (the AI unreachable), as one mock interview.
            let steps = NextStep.candidates(data.here, data.hereItems, in: catalog)
            let hero = HomeRules.hero(data.here, data.hereItems, picked: steps.first, in: catalog)
            #expect(hero.label == s.hero.name, "\(at)")
            #expect(hero.title == s.hero.title, "\(at)")

            // The practice streak and its freezes (local days; see the suite's note).
            if zone {
                let days = Activity.practiceDays(progress)
                let streak = Activity.streakState(days, now: golden.made)
                #expect(String(streak.current) == s.streak.count, "\(at)")
                #expect(HomeRules.best(streak.longest) == s.streak.best, "\(at)")
                let week = HomeRules.week(days, frozen: streak.frozen, now: golden.made)
                #expect(week.map(\.label) == s.streak.days, "\(at)")
                let freezes = "\(HomeRules.freezeCount(streak.freezes)): each one keeps your streak when you miss a day"
                    + (streak.toNext > 0 ? "+1 in \(streak.toNext) \(streak.toNext == 1 ? "day" : "days")" : "")
                #expect(freezes == s.streak.freezes, "\(at)")
                let nudge = !(week.last?.practiced ?? false) && data.nextItem != nil ? HomeRules.nudge(current: streak.current) : nil
                #expect(nudge == s.streak.nudge, "\(at)")
            }

            // The strip: the stage, the level and the four counts, by their VoiceOver names.
            let counts = HomeRules.counts(progress, role: s.role, in: catalog)
            #expect([HomeRules.stageName(data.path, here: data.here)] + HomeRules.statList(counts).map(\.label) == s.stats, "\(at)")
            let level = HomeRules.levelLine(report)
            #expect(level.label == s.level.name, "\(at)")
            #expect("\(level.level) · \(level.toNext)" == s.level.text, "\(at)")

            // Quick actions, the resume row being the rules' first (no tracker, no AI).
            let resume = HomeRules.resumeSteps([], goals: GoalsStore.Goals(interviewDate: nil, bank: "", weeklyGoal: 20))[0]
            let quick = HomeRules.quickActions(progress, role: s.role, in: catalog)
                + [HomeRules.Quick(icon: "", title: resume.title, detail: resume.detail, to: resume.action.to)]
            #expect(quick.map { [$0.title] + ($0.detail.map { [$0] } ?? []) } == s.quick, "\(at)")

            // Achievements: the count, the emblems shown, the next one.
            let badges = Badges.badgeStatus(progress, s.role, in: catalog)
            let card = HomeRules.achievementsCard(badges)
            #expect("\(badges.filter(\.earned).count)of \(badges.count)" == s.achievements.count, "\(at)")
            #expect(card.shown.map(\.name) == s.achievements.shown, "\(at)")
            let next = card.next.map { "Next: \($0.badge.name)\($0.badge.have ?? 0)/\($0.badge.need ?? 0)" }
                ?? card.first.map { "Next: \($0.name): \($0.detail)" }
            #expect(next == s.achievements.next, "\(at)")

            // Weak spots and Mock interviews: each row as the web's names or reads it.
            let weak = Focus.focusAreas(progress.drills, progress.focus, progress.sessions, in: catalog).concepts
            #expect(weak.map { HomeRules.weakLabel($0, in: catalog) } == s.weakSpots, "\(at)")
            let mocks = Progress.mocksByDate(progress).filter(\.done)
            #expect(mocks.map { m in
                Progress.mockTitle(m) + HomeRules.mockMeta(m) + (HomeRules.mockResult(m, role: s.role, in: catalog)?.text ?? "")
            } == s.mockInterviews, "\(at)")

            // By topic.
            #expect(report.card.topics.map(\.topic) == s.topics.map(\.topic), "\(at)")
            for (t, w) in zip(report.card.topics, s.topics) {
                let row = "\(at) \(w.topic)"
                // A topic not practiced yet is its name and its step alone.
                #expect((HomeRules.started(t) ? HomeRules.levelText(t).text : nil) == w.level, "\(row)")
                #expect((HomeRules.started(t) ? HomeRules.conceptsText(HomeRules.concepts(t.topic, progress, in: catalog)) : nil) == w.concepts, "\(row)")
                #expect(HomeRules.average(t) == w.avg, "\(row)")
                #expect((HomeRules.started(t) ? HomeRules.toGoal(t) : nil) == w.goal, "\(row)")
                let action = NextStep.topicAction(t)
                #expect(action?.label == w.action?.label, "\(row)")
                #expect(action.map { "\($0.label): \(t.topic)" } == w.action?.name, "\(row)")
                #expect((action == nil ? "Done" : nil) == w.done, "\(row)")
            }
        }
    }

    /// The daily reminder's shortcut names the same next item as Home, for every golden student.
    @Test func theReminderNamesHomesNextItem() async throws {
        let catalog = try await ContentStore.shared.content()
        for s in try Self.golden().scenarios {
            let progress = try Progress.readBackup(s.backup, in: catalog).progress
            #expect(HomeData.nextTitle(progress, role: s.role, in: catalog) == HomeData(progress, role: s.role, in: catalog).nextItem?.title, "\(s.label)")
        }
    }

    /// With no unfinished item (every stage done) the step is a mock interview.
    @Test func theDoneStateOffersAMock() async throws {
        let catalog = try await ContentStore.shared.content()
        #expect(HomeRules.recommended([], pickId: nil, reason: nil) == nil)
        let hero = HomeRules.hero(nil, [], picked: nil, in: catalog)
        #expect(hero.title == "Every stage is done")
        #expect(hero.to == "/mock-interviews")
        #expect(hero.numbers.isEmpty)
    }

    /// Under the step: study sessions not started and suggested mocks, by turns, study first; one
    /// mock until a study session is done; five at most; the AI's pick leads.
    @Test func otherStepsTakeTurnsStudyFirst() async throws {
        let catalog = try await ContentStore.shared.content()
        let others = HomeRules.others("Investment Banking", Progress.State(), in: catalog)
        #expect(others.count <= HomeRules.OTHERS && !others.isEmpty)
        #expect(others.first?.kind == .study)
        #expect(others.filter { $0.kind == .mock }.count == 1)
        #expect(others.allSatisfy { $0.kind == .study ? $0.step.detail == "Study session" : $0.meta.hasPrefix("Mock interview · ") })
        let last = others[others.count - 1]
        #expect(HomeRules.leading(others, pickId: last.step.id).first == last)
        #expect(HomeRules.leading(others, pickId: "nope") == others)
    }

    /// resumeSteps.test.ts: jobs applied to first, soonest closing first; then banks followed; then
    /// the interview's bank, one per bank; the score always last.
    @Test func theResumeRowGoesWhereTheResumeIsNeeded() {
        func app(_ firm: String, _ stage: ApplicationStage, closes: String? = nil, starred: Bool = false) -> JobApplication {
            JobApplication(
                id: firm, firm: firm, program: .sa2027, role: "", stage: stage, opens: nil, closes: closes, lastYear: nil,
                applied: nil, latest: "", locations: "", coverLetter: nil, link: "", notes: "", starred: starred, updated: 0
            )
        }
        let steps = HomeRules.resumeSteps(
            [app("Lazard", .applied, closes: "2026-12-01"), app("Evercore", .interested, closes: "2026-11-15"),
             app("Moelis", .notApplied, starred: true), app("Evercore", .phone)],
            goals: GoalsStore.Goals(interviewDate: "2026-11-20", bank: "PJT", weeklyGoal: 20),
            today: "2026-10-29"
        )
        #expect(steps.map(\.title) == [
            "Tailor your resume for Evercore", "Tailor your resume for Lazard", "Tailor your resume for Moelis",
            "Tailor your resume for PJT", "Improve your resume score",
        ])
        #expect(steps[0].detail == "Interested · closes Nov 15")
        #expect(steps[2].detail == "Summer Analyst 2027")
        #expect(steps[3].detail == "Your interview, Nov 20")
    }

    /// Home works its data out again once the day changes, with nothing else changed.
    @Test func theDataKeyChangesAtMidnight() {
        let calendar = Calendar.current
        func at(_ day: Int, _ hour: Int, _ minute: Int) -> Double {
            calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!.timeIntervalSince1970 * 1000
        }
        func key(_ now: Double) -> HomeView.Key {
            HomeView.Key(state: Progress.State(), role: "ib", catalog: ObjectIdentifier(HomeViewTests.self), now: now)
        }
        #expect(key(at(10, 0, 1)) == key(at(10, 23, 59)))
        #expect(key(at(10, 23, 59)) != key(at(11, 0, 1)))
    }
}
