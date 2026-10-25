import Foundation
import Testing
@testable import WSPPrep

/// The study plan (src/data/plan.ts): src/data/plan.test.ts ported (saving a new date rebuilds the
/// plan; a superseded build can't overwrite the latest or clear its building state; a reset wins
/// over a build in flight), then the web code's own outputs (Apple/scripts/goldens/plan.json,
/// written by plan.goldens.ts): planRequest over seeded progress for every role, the rules plan,
/// the saved plan when the AI is unavailable, when its plan passes every check and when it fails
/// one, each week's items, whether it is stale and which week it is, made-up requests for every
/// summary branch, and formatDay.
@MainActor
struct PlanTests {
    /// nonisolated: read from the transport's @Sendable `base` closure, off the main actor.
    private nonisolated static let gateway = URL(string: "http://127.0.0.1:18990")!
    private static let role = "Investment Banking"

    // MARK: Helpers

    /// Holds each request until the test lets it go, whether or not its task is cancelled.
    private actor Hold {
        private var waiting: [CheckedContinuation<Void, Never>] = []
        var count: Int { waiting.count }
        func enter() async { await withCheckedContinuation { waiting.append($0) } }
        func releaseAll() {
            for c in waiting { c.resume() }
            waiting = []
        }
    }

    /// A gateway that answers `/api/plan` with a 500 once released (the web test's `{ ok: false }`).
    private static func held(_ hold: Hold) -> APIClient {
        APIClient(base: { Self.gateway }, ownerKey: { _ in nil }) { request, _ in
            await hold.enter()
            return (Data(), HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!)
        }
    }

    /// A gateway that answers with `body` at once.
    private static func answering(_ body: Data) -> APIClient {
        APIClient(base: { Self.gateway }, ownerKey: { _ in nil }) { request, _ in
            (body, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
    }

    /// No gateway set: every call is nil at once.
    private static let offline = APIClient(base: { nil }, ownerKey: { _ in nil })

    private static func builder(_ progress: ProgressStore, _ client: APIClient, goals: GoalsStore = GoalsStore(defaults: nil)) -> Plan.Builder {
        Plan.Builder(progress: progress, goals: goals, client: client)
    }

    /// The web test's `waitFor`: true once `check` holds, false after `timeout`.
    private static func eventually(_ timeout: Duration = .seconds(5), _ check: () async -> Bool) async -> Bool {
        let clock = ContinuousClock()
        let end = clock.now + timeout
        while clock.now < end {
            if await check() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return await check()
    }

    private static func request(_ date: String, _ progress: ProgressStore, in catalog: Catalog) -> PlanSchema.PlanRequest {
        Plan.planRequest(role, interviewDate: date, bank: "", weeklyGoal: 20, progress.state, in: catalog)
    }

    // MARK: plan.test.ts

    /// The welcome screen's date step and This week save goals the same way: a new date rebuilds the
    /// study plan from a finished placement test, so Progress keeps showing one.
    @Test func savingANewInterviewDateRebuildsThePlanForIt() async throws {
        let catalog = try await ContentStore.shared.content()
        let name = "PlanTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let goals = GoalsStore(defaults: defaults)
        let progress = ProgressStore(fileURL: nil)
        let now = Progress.now()
        progress.savePlacement { _ in
            Progress.Placement(
                role: Self.role,
                items: Placement.selectTest(Self.role, [:], in: catalog),
                startedAt: now - 1000,
                finishedAt: now,
                byRules: 0
            )
        }
        let builder = Self.builder(progress, Self.offline, goals: goals)
        let was = GoalsStore.Goals(interviewDate: nil, bank: "", weeklyGoal: 20)
        var next = was
        next.interviewDate = "2099-11-20"
        builder.saveGoals(was, next, Self.role, in: catalog)
        #expect(GoalsStore.read(defaults.string(forKey: GoalsStore.KEY)).interviewDate == "2099-11-20")
        #expect(goals.goals.interviewDate == "2099-11-20")
        let rebuilt = await Self.eventually { progress.state.plan?.interviewDate == "2099-11-20" }
        #expect(rebuilt)
        #expect(progress.state.plan?.by == .rules)
        #expect(!builder.building)
    }

    @Test func unchangedGoalsDoNotReplanAndNoDateOrNoFinishedTestBuildsNothing() async throws {
        let catalog = try await ContentStore.shared.content()
        let progress = ProgressStore(fileURL: nil)
        let builder = Self.builder(progress, Self.offline)
        let goals = GoalsStore.Goals(interviewDate: "2099-11-20", bank: "", weeklyGoal: 20)
        // No finished test for the role.
        builder.replan(Self.role, goals, in: catalog)
        #expect(!builder.building)
        progress.savePlacement { _ in Progress.Placement(role: Self.role, items: [], startedAt: 1, byRules: 0) }
        builder.replan(Self.role, goals, in: catalog)
        #expect(!builder.building)
        progress.savePlacement { _ in Progress.Placement(role: Self.role, items: [], startedAt: 1, finishedAt: 2, byRules: 0) }
        // A date already passed, or none.
        builder.replan(Self.role, GoalsStore.Goals(interviewDate: "2000-01-01", bank: "", weeklyGoal: 20), in: catalog)
        #expect(!builder.building)
        builder.replan(Self.role, GoalsStore.Goals(interviewDate: nil, bank: "", weeklyGoal: 20), in: catalog)
        #expect(!builder.building)
        // The same goals saved again: nothing to rebuild.
        builder.saveGoals(goals, goals, Self.role, in: catalog)
        #expect(!builder.building)
        // A new role with the same goals rebuilds.
        builder.saveGoals(goals, goals, Self.role, roleChanged: true, in: catalog)
        #expect(builder.building)
        let rebuilt = await Self.eventually { progress.state.plan?.interviewDate == "2099-11-20" }
        #expect(rebuilt)
    }

    @Test func aSupersededPlanCannotOverwriteTheLatestRequestOrClearItsBuildingState() async throws {
        let catalog = try await ContentStore.shared.content()
        let progress = ProgressStore(fileURL: nil)
        let hold = Hold()
        let builder = Self.builder(progress, Self.held(hold))
        let req = Self.request("2099-11-20", progress, in: catalog)
        var later = req
        later.interviewDate = "2099-11-21"
        let first = builder.buildPlan(req, in: catalog)
        let last = builder.buildPlan(later, in: catalog)
        #expect(builder.building)
        // The first build is cancelled by the second; let anything it sent go, and wait for it.
        await hold.releaseAll()
        let firstPlan = await first.value
        #expect(firstPlan.interviewDate == "2099-11-20")
        #expect(builder.building)
        #expect(progress.state.plan == nil)
        let sent = await Self.eventually { await hold.count == 1 }
        #expect(sent)
        await hold.releaseAll()
        _ = await last.value
        #expect(!builder.building)
        #expect(progress.state.plan?.interviewDate == "2099-11-21")
    }

    @Test func resetWinsOverAnInFlightPlanBuild() async throws {
        let catalog = try await ContentStore.shared.content()
        let progress = ProgressStore(fileURL: nil)
        let hold = Hold()
        let builder = Self.builder(progress, Self.held(hold))
        let pending = builder.buildPlan(Self.request("2099-11-20", progress, in: catalog), in: catalog)
        let sent = await Self.eventually { await hold.count == 1 }
        #expect(sent)
        progress.resetProgress()
        await hold.releaseAll()
        _ = await pending.value
        #expect(progress.state.plan == nil)
        let fresh = builder.buildPlan(Self.request("2099-11-21", progress, in: catalog), in: catalog)
        let sentAgain = await Self.eventually { await hold.count == 1 }
        #expect(sentAgain)
        await hold.releaseAll()
        _ = await fresh.value
        #expect(progress.state.plan?.interviewDate == "2099-11-21")
    }

    // MARK: planApplies and planWeek

    private static func plan(start: String, weeks: Int, role: String = role, interviewDate: String = "2099-11-20") -> Progress.StudyPlan {
        Progress.StudyPlan(
            summary: "A plan.",
            weeks: Array(repeating: PlanSchema.PlanWeek(focus: "Accounting", sessions: [], questions: []), count: weeks),
            role: role,
            interviewDate: interviewDate,
            weeklyGoal: 20,
            start: start,
            createdAt: 0,
            by: .rules
        )
    }

    /// Local noon `days` after 2026-10-15, as the goldens' `new Date(2026, 9, 15 + days, 12)`.
    private static func noon(_ days: Int) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let start = calendar.date(from: DateComponents(year: 2026, month: 10, day: 15, hour: 12))!
        let date = calendar.date(byAdding: .day, value: days, to: start)!
        return date.timeIntervalSince1970 * 1000
    }

    @Test func aPlanAppliesOnlyToItsRoleAndDateUntilThatDate() {
        let now = Self.noon(0)
        let plan = Self.plan(start: "2026-10-15", weeks: 3, interviewDate: "2026-11-01")
        #expect(Plan.planApplies(plan, Self.role, "2026-11-01", now: now))
        #expect(!Plan.planApplies(nil, Self.role, "2026-11-01", now: now))
        #expect(!Plan.planApplies(plan, "Private Equity", "2026-11-01", now: now))
        #expect(!Plan.planApplies(plan, Self.role, "2026-11-02", now: now))
        #expect(!Plan.planApplies(plan, Self.role, nil, now: now))
        // On the day it still applies; the day after, it doesn't.
        #expect(Plan.planApplies(plan, Self.role, "2026-11-01", now: Self.noon(17)))
        #expect(!Plan.planApplies(plan, Self.role, "2026-11-01", now: Self.noon(18)))
    }

    @Test func theCurrentWeekCountsSevenDayStepsFromTheStartWithinThePlan() {
        let plan = Self.plan(start: "2026-10-15", weeks: 3)
        #expect(Plan.planWeek(plan, now: Self.noon(-5)) == 0)
        #expect(Plan.planWeek(plan, now: Self.noon(6)) == 0)
        #expect(Plan.planWeek(plan, now: Self.noon(7)) == 1)
        #expect(Plan.planWeek(plan, now: Self.noon(14)) == 2)
        #expect(Plan.planWeek(plan, now: Self.noon(400)) == 2)
    }

    // MARK: Goldens (plan.goldens.ts)

    struct Golden: Decodable {
        struct Goals: Decodable {
            let interviewDate: String
            let bank: String
            let weeklyGoal: Int
        }

        struct Built: Decodable {
            let summary: String
            let weeks: [PlanSchema.PlanWeek]
            let by: Progress.StudyPlan.By
        }

        struct Next: Decodable {
            let days: Int
            let week: Int
        }

        struct Scenario: Decodable {
            let role: String
            let goals: Goals
            let progress: Progress.Raw
            let request: PlanSchema.PlanRequest
            let rules: PlanSchema.PlanReply
            let failed: Built
            let ai: Built
            let refused: Built
            let createdAt: Double
            /// Drills and session marks added after the plan was made.
            let changed: Progress.Raw
            let weekItems: [[Plan.PlanItem]]
            /// Whether the plan lists a question no longer on the role's path.
            let stale: Bool
            let next: [Next]
        }

        struct Synthetic: Decodable {
            let name: String
            let request: PlanSchema.PlanRequest
            let rules: PlanSchema.PlanReply
            let failed: Built
        }

        let today: String
        let scenarios: [Scenario]
        let synthetic: [Synthetic]
        /// [date, formatDay(date)].
        let formatDay: [[String]]
    }

    /// `progress` with `changed`'s drills replaced and session marks added, as the generator did.
    private static func merged(_ base: Progress.Raw, _ changed: Progress.Raw) -> Progress.Raw {
        guard case .object(var p) = base, case .object(let c) = changed else { return base }
        if case .object(var drills) = p["drills"] ?? .object([:]), case .object(let add) = c["drills"] ?? .object([:]) {
            for (id, record) in add { drills[id] = record }
            p["drills"] = .object(drills)
        }
        if case .object(var sessions) = p["sessions"] ?? .object([:]), case .object(let add) = c["sessions"] ?? .object([:]) {
            for (lesson, marks) in add {
                guard case .object(var current) = sessions[lesson] ?? .object([:]), case .object(let more) = marks else { continue }
                for (concept, mark) in more { current[concept] = mark }
                sessions[lesson] = .object(current)
            }
            p["sessions"] = .object(sessions)
        }
        return .object(p)
    }

    private static func check(_ plan: Progress.StudyPlan, _ golden: Golden.Built, _ req: PlanSchema.PlanRequest, _ label: String) {
        #expect(Wave1Goldens.same(plan.summary, golden.summary), "\(label): \(plan.summary)")
        #expect(plan.weeks == golden.weeks, "\(label)")
        #expect(plan.by == golden.by, "\(label)")
        #expect(plan.role == req.role && plan.interviewDate == req.interviewDate && plan.start == req.today, "\(label)")
        #expect(plan.weeklyGoal == Double(req.weeklyGoal), "\(label)")
    }

    @Test func formatDayMatchesTheWeb() throws {
        let golden = try MetaOrderGoldens.load(Golden.self, "plan")
        for row in golden.formatDay {
            // Where the web prints "Invalid Date" the app says "your interview".
            #expect(Plan.formatDay(row[0]) == (row[1] == "Invalid Date" ? "your interview" : row[1]), "\(row[0])")
        }
    }

    @Test func requestsAndRulePlansMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "plan")
        #expect(golden.scenarios.count == 16)
        for (i, s) in golden.scenarios.enumerated() {
            let progress = Progress.read(s.progress)
            let req = Plan.planRequest(
                s.role,
                interviewDate: s.goals.interviewDate,
                bank: s.goals.bank,
                weeklyGoal: s.goals.weeklyGoal,
                progress,
                today: golden.today,
                in: catalog
            )
            #expect(req == s.request, "scenario \(i)")
            #expect(Plan.rulePlan(s.request, in: catalog) == s.rules, "scenario \(i)")
        }
        for s in golden.synthetic {
            #expect(Plan.rulePlan(s.request, in: catalog) == s.rules, "\(s.name)")
            #expect(
                Wave1Goldens.same(s.rules.summary + Plan.coverage(s.request, s.rules), s.failed.summary),
                "\(s.name)"
            )
        }
    }

    @Test func builtPlansMatchTheWebOfflineAcceptedAndRefused() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "plan")
        var sources: Set<Progress.StudyPlan.By> = []
        for (i, s) in golden.scenarios.enumerated() {
            let req = s.request
            let offline = await Self.builder(ProgressStore(fileURL: nil), Self.offline).buildPlan(req, in: catalog).value
            Self.check(offline, s.failed, req, "scenario \(i) offline")

            // The generator's replies: the rules plan's weeks under a new summary (passes every
            // check), and the same with the first list question added twice (fails one).
            let good = PlanSchema.PlanReply(summary: "Your plan, weakest topics first.", weeks: s.rules.weeks)
            var bad = PlanSchema.PlanReply(summary: "Your plan.", weeks: [])
            if let first = req.questions.first?.number {
                bad.weeks = s.rules.weeks
                if !bad.weeks.isEmpty { bad.weeks[0].questions.append(first) }
            }
            let goodJSON = try JSONEncoder().encode(good)
            let badJSON = try JSONEncoder().encode(bad)
            let store = ProgressStore(fileURL: nil)
            let accepted = await Self.builder(store, Self.answering(goodJSON)).buildPlan(req, in: catalog).value
            Self.check(accepted, s.ai, req, "scenario \(i) ai")
            #expect(store.state.plan?.by == s.ai.by, "scenario \(i) saved")
            let refused = await Self.builder(ProgressStore(fileURL: nil), Self.answering(badJSON)).buildPlan(req, in: catalog).value
            Self.check(refused, s.refused, req, "scenario \(i) refused")
            sources.formUnion([offline.by, accepted.by, refused.by])
        }
        // Both an accepted AI plan and a rules plan among the goldens.
        #expect(sources == [.ai, .rules])
        for s in golden.synthetic {
            let built = await Self.builder(ProgressStore(fileURL: nil), Self.offline).buildPlan(s.request, in: catalog).value
            Self.check(built, s.failed, s.request, s.name)
        }
    }

    @Test func weekItemsStaleAndTheWeekMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "plan")
        var done = 0
        var open = 0
        for (i, s) in golden.scenarios.enumerated() {
            let later = Progress.read(Self.merged(s.progress, s.changed))
            let plan = Progress.StudyPlan(
                summary: s.failed.summary,
                weeks: s.failed.weeks,
                role: s.role,
                interviewDate: s.request.interviewDate,
                weeklyGoal: Double(s.request.weeklyGoal),
                start: golden.today,
                createdAt: s.createdAt,
                by: .rules
            )
            #expect(s.weekItems.count == plan.weeks.count)
            for (w, items) in s.weekItems.enumerated() {
                let mine = Plan.weekItems(plan, w, later, in: catalog)
                #expect(mine == items, "scenario \(i) week \(w)")
                done += items.filter(\.done).count
                open += items.filter { !$0.done }.count
            }
            #expect(Plan.planStale(plan, s.role, in: catalog) == s.stale, "scenario \(i)")
            for n in s.next {
                #expect(Plan.planWeek(plan, now: Self.noon(n.days)) == n.week, "scenario \(i) day \(n.days)")
            }
        }
        // Items both done and not done among the goldens, and mocks among them.
        #expect(done > 0 && open > 0)
        #expect(golden.scenarios.contains { $0.weekItems.joined().contains { $0.kind == .mock } })
    }

    /// A plan that lists a question off the role's path is stale; one drilled to Nailed It is not.
    @Test func aPlanIsStaleOnlyWhenItListsAQuestionOffThePath() async throws {
        let catalog = try await ContentStore.shared.content()
        let onPath = try #require(Plan.pathQuestions(Self.role, in: catalog).first).x.number
        func plan(_ numbers: [String]) -> Progress.StudyPlan {
            var p = Self.plan(start: "2026-10-15", weeks: 1)
            p.weeks = [PlanSchema.PlanWeek(focus: "x", sessions: [], questions: numbers)]
            return p
        }
        #expect(!Plan.planStale(plan([onPath]), Self.role, in: catalog))
        #expect(!Plan.planStale(plan([]), Self.role, in: catalog))
        #expect(Plan.planStale(plan([onPath, "NOPE-1"]), Self.role, in: catalog))
        // A question is on the path once, in the first stage that names it.
        let path = Plan.pathQuestions(Self.role, in: catalog)
        #expect(Set(path.map(\.x.id)).count == path.count)
        #expect(path.prefix(5).allSatisfy { $0.stage == .story })
    }

    @Test func itemsAreNamedAndOpenedByKind() async throws {
        let catalog = try await ContentStore.shared.content()
        let x = try #require(catalog.question(number: "ACC-1"))
        let lesson = try #require(Sessions.findLesson(x.lesson, in: catalog)).lesson
        #expect(Plan.itemTitle(.init(kind: .question, id: "ACC-1", done: false), in: catalog) == x.q)
        #expect(Plan.itemTitle(.init(kind: .session, id: lesson.id, done: false), in: catalog) == "Study: \(lesson.title)")
        #expect(Plan.itemTitle(.init(kind: .mock, id: "technical", done: false), in: catalog) == "A technical mock")
        #expect(Plan.itemTitle(.init(kind: .question, id: "NOPE-1", done: false), in: catalog) == "NOPE-1")
        #expect(Plan.itemPath(.init(kind: .question, id: "ACC-1", done: false)) == "/questions/ACC-1?drill=1")
        #expect(Plan.itemPath(.init(kind: .session, id: lesson.id, done: false)) == "/sessions/\(lesson.id)")
        #expect(Plan.itemPath(.init(kind: .mock, id: "final", done: false)) == "/mock-interviews")
    }

    /// A finished mock of its kind since the plan was made ticks its item.
    @Test func aMockItemIsDoneOnceItsKindIsFinishedSinceThePlan() async throws {
        let catalog = try await ContentStore.shared.content()
        var plan = Self.plan(start: "2026-10-15", weeks: 1)
        plan.createdAt = 1000
        plan.weeks = [PlanSchema.PlanWeek(focus: "x", sessions: [], questions: [], mocks: ["technical", "final"])]
        func mock(_ id: String, mix: String, topics: [String] = [], done: Bool, at: Double) -> Progress.MockInterview {
            Progress.MockInterview(
                id: id, role: Self.role,
                setup: .init(mix: mix, topics: topics, source: "all", difficulty: "adaptive", length: "interview"),
                startedAt: 0, updatedAt: at, done: done, target: "medium", rounds: []
            )
        }
        var progress = Progress.State()
        progress.mocks["old"] = mock("old", mix: "technical", done: true, at: 500)
        progress.mocks["unfinished"] = mock("unfinished", mix: "technical", done: false, at: 2000)
        #expect(Plan.weekItems(plan, 0, progress, in: catalog).map(\.done) == [false, false])
        progress.mocks["new"] = mock("new", mix: "technical", done: true, at: 2000)
        #expect(Plan.weekItems(plan, 0, progress, in: catalog).map(\.done) == [true, false])
        #expect(Plan.weekItems(plan, 0, progress, in: catalog).map(\.id) == ["technical", "final"])
    }
}
