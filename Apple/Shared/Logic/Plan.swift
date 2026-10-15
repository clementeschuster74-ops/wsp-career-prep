import Foundation
import Observation

/// The study plan (src/data/plan.ts; docs/CURRENT_STATE.md): the weeks from today to the interview,
/// built from the placement test and everything practiced so far. DeepSeek plans it when the
/// gateway has a key (`/api/plan`, server/plan.ts); otherwise, or if its reply fails a check, the
/// rules below do, and the plan says so (`by: .rules`).
///
/// Layout: none. This file is logic only (no screen), so there is no iPhone presentation to adapt;
/// Progress's This week and Study plan (Features/Progress) show what it returns.
///
/// The pure functions are `static` on `enum Plan` and nonisolated. The web's module state
/// (`building`, `generation`, `pending`, `usePlanBuilding`) is `Plan.Builder`, a main-actor store
/// with `static let shared`, which `RootView` injects like the other stores.
enum Plan {
    /// plan.ts `PlanItem`: one row of a week, a study session (lesson id) or a question (number).
    struct PlanItem: Codable, Hashable, Sendable {
        enum Kind: String, Codable, Hashable, Sendable {
            case session, question
        }

        var kind: Kind
        var id: String
        var done: Bool
    }

    /// `nextPlanItem`'s result: the item and the week (0-based) it's in.
    struct NextItem: Codable, Hashable, Sendable {
        var kind: PlanItem.Kind
        var id: String
        var done: Bool
        var week: Int
    }

    private static let DAY: Double = 86_400_000

    // MARK: The request

    /// What the planner gets: the test by topic, the role's list questions not already at 8+, and
    /// the study sessions for the student's weak concepts, most-missed first.
    static func planRequest(
        _ role: String,
        interviewDate: String,
        bank: String,
        weeklyGoal: Int,
        _ progress: Progress.State,
        today: String = Activity.dayKey(Progress.now()),
        in catalog: Catalog
    ) -> PlanSchema.PlanRequest {
        let test = progress.placement?.role == role ? progress.placement : nil
        let items = test.map { Placement.testItems($0, progress.drills, in: catalog) } ?? []
        var results: [String: PlanSchema.TestResult] = [:]
        for item in items {
            // A Map built from pairs: a later entry replaces an earlier one, null included.
            results[item.question.id] = item.result
        }

        var order: [String] = []
        var sessions: [String: PlanSchema.PlanRequest.Session] = [:]
        for weak in Focus.focusAreas(progress.drills, [:], progress.sessions, in: catalog).concepts {
            guard let lesson = weak.concept.lessons.first,
                  let found = Sessions.findLesson(lesson, in: catalog)
            else { continue }
            if sessions[lesson] == nil {
                order.append(lesson)
                sessions[lesson] = PlanSchema.PlanRequest.Session(
                    id: lesson, title: found.lesson.title, topic: found.chapter, weak: []
                )
            }
            sessions[lesson]?.weak.append(weak.concept.title)
        }

        // The always- and usually-asked questions only, whatever the depth: a plan's weeks are short.
        let questions = Relevance.yourListFlat(role, "focused", in: catalog).compactMap { x -> PlanSchema.PlanRequest.Question? in
            let score = Progress.lastScore(progress.drills[x.id])
            guard (score ?? 0) < 8 else { return nil }
            return PlanSchema.PlanRequest.Question(
                number: x.number,
                topic: catalog.topic(of: x) ?? "",
                tier: Relevance.tierOf(role, "focused", x, in: catalog) == .always ? .always : .usually,
                difficulty: x.difficulty,
                test: results[x.id],
                score: score
            )
        }

        return PlanSchema.PlanRequest(
            role: role,
            today: today,
            interviewDate: interviewDate,
            bank: bank,
            weeklyGoal: weeklyGoal,
            topics: Placement.testTopics(items).map {
                PlanSchema.PlanRequest.Topic(
                    topic: $0.topic, right: $0.right, partly: $0.partly, wrong: $0.wrong, stopped: $0.stopped
                )
            },
            questions: questions,
            sessions: order.compactMap { sessions[$0] }
        )
    }

    // MARK: Dates

    /// "Fri, Nov 13", from a YYYY-MM-DD date (local midnight, as `new Date('…T00:00')` reads it:
    /// month 1–12, day 1–31 rolling into the next month; anything else is "Invalid Date").
    static func formatDay(_ date: String) -> String {
        let c = Array(date.utf8)
        let digit = { (b: UInt8) in (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(b) }
        guard c.count == 10,
              c.indices.allSatisfy({ i in i == 4 || i == 7 ? c[i] == UInt8(ascii: "-") : digit(c[i]) })
        else { return "Invalid Date" }
        let parts = date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else {
            return "Invalid Date"
        }
        // An ISO date keeps its year as written (0099 is the year 99).
        return formatter().string(from: localDate(parts[0], parts[1], parts[2], twoDigitYears: false))
    }

    /// "Fri, Nov 13", from a timestamp (milliseconds since 1970), in local time.
    static func formatDay(_ ms: Double) -> String {
        guard ms.isFinite else { return "Invalid Date" }
        return formatter().string(from: Date(timeIntervalSince1970: ms / 1000))
    }

    /// toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric' }).
    private static func formatter() -> DateFormatter {
        let calendar = localCalendar()
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "EEE, MMM d"
        return f
    }

    private static func localCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// `new Date(y, m - 1, d)`: local midnight; an out-of-range month or day rolls over, and a year
    /// from 0 to 99 means 1900 to 1999, as there (`twoDigitYears`).
    private static func localDate(_ y: Int, _ m: Int, _ d: Int, twoDigitYears: Bool = true) -> Date {
        let calendar = localCalendar()
        let year = twoDigitYears && (0...99).contains(y) ? 1900 + y : y
        let first = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? .distantPast
        let month = calendar.date(byAdding: .month, value: m - 1, to: first) ?? first
        return calendar.date(byAdding: .day, value: d - 1, to: month) ?? month
    }

    // MARK: The rule-based plan

    /// The rule-based plan: up to two study sessions at the start of each week while they last,
    /// then questions: the test's wrong and partly right ones, the untested always-asked ones
    /// (weakest topic on the test first), practiced always-asked ones under 8, then untested
    /// usually-asked ones.
    static func rulePlan(_ req: PlanSchema.PlanRequest, in catalog: Catalog) -> PlanSchema.PlanReply {
        let n = PlanSchema.weeksUntil(req.today, req.interviewDate)
        func rightShare(_ topic: String) -> Double {
            guard let t = req.topics.first(where: { $0.topic == topic }) else { return 0.5 }
            let asked = t.right + t.partly + t.wrong
            return asked > 0 ? Double(t.right) / Double(asked) : 0.5
        }
        let q = req.questions
        func byTopic(_ list: [PlanSchema.PlanRequest.Question]) -> [PlanSchema.PlanRequest.Question] {
            list.stableSorted { rightShare($0.topic) < rightShare($1.topic) }
        }
        var queue = q.filter { $0.test == .wrong }
            + q.filter { $0.test == .partly }
            + byTopic(q.filter { $0.tier == .always && $0.test == nil && $0.score == nil })
            + byTopic(q.filter { $0.tier == .always && $0.test == nil && $0.score != nil })
            + byTopic(q.filter { $0.tier == .usually && $0.test == nil })
        var sessions = req.sessions
        let perWeek = max(2, Int((Double(sessions.count) / Double(n)).rounded(.up)))
        let weeks = (0..<n).map { i -> PlanSchema.PlanWeek in
            let s = Array(sessions.prefix(max(0, min(perWeek, req.weeklyGoal))))
            sessions.removeFirst(s.count)
            let qs = Array(queue.prefix(max(0, req.weeklyGoal - s.count)))
            queue.removeFirst(qs.count)
            // Topics counted in first-seen order, then the two most common (a stable sort).
            var counts: [(topic: String, count: Int)] = []
            for t in s.map(\.topic) + qs.map(\.topic) {
                if let at = counts.firstIndex(where: { $0.topic == t }) {
                    counts[at].count += 1
                } else {
                    counts.append((topic: t, count: 1))
                }
            }
            let topics = counts.stableSorted { $0.count > $1.count }
                .prefix(2)
                .map { Curriculum.short($0.topic, in: catalog) }
            let focus = i == n - 1 && n > 1 ? topics + ["then a mock interview"] : topics
            let line = focus.isEmpty ? "Keep your scores fresh" : focus.joined(separator: ", ")
            return PlanSchema.PlanWeek(
                focus: Utils.trim(Progress.slice(line, 80)),
                sessions: s.map(\.id),
                questions: qs.map(\.number)
            )
        }
        let planned = weeks.reduce(0) { $0 + $1.questions.count }
        let count = req.sessions.count
        let studied = count > 0
            ? "\(count) study \(count == 1 ? "session" : "sessions") for your weak spots and "
            : ""
        let missedFirst = q.contains { $0.test != nil && $0.test != .right } ? ", the ones you missed first" : ""
        return PlanSchema.PlanReply(
            summary: "\(n) \(n == 1 ? "week" : "weeks") to \(formatDay(req.interviewDate)) at \(req.weeklyGoal) a week: \(studied)\(planned) questions\(missedFirst).",
            weeks: weeks
        )
    }

    /// Whether the plan fits everything that matters, worked out here rather than taken from the
    /// AI: the always-asked and missed questions it leaves out, and the weekly goal that would fit
    /// them. Not exported on the web; internal here so the parity test can pin it.
    static func coverage(_ req: PlanSchema.PlanRequest, _ plan: PlanSchema.PlanReply) -> String {
        let planned = Set(plan.weeks.flatMap(\.questions))
        let needed = req.questions.filter { $0.tier == .always || $0.test != nil }
        let left = needed.filter { !planned.contains($0.number) }.count
        guard left > 0 else { return "" }
        let n = plan.weeks.count
        let questions = left == 1 ? "question doesn’t" : "questions don’t"
        if let enough = PlanSchema.WEEKLY_GOALS.first(where: { n * $0 >= needed.count + req.sessions.count }) {
            return " \(left) always-asked or missed \(questions) fit; \(enough) a week would fit them."
        }
        return " \(left) always-asked or missed \(questions) fit, more than 50 a week can cover."
    }

    // MARK: Reading a plan

    /// The plan's current week (0-based), counted in 7-day steps from the day it was made.
    static func planWeek(_ plan: Progress.StudyPlan, now: Double = Progress.now()) -> Int {
        let parts = plan.start.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) ?? 0 }
        let start = localDate(parts.first ?? 0, parts.count > 1 ? parts[1] : 0, parts.count > 2 ? parts[2] : 0)
        let ms = Activity.startOfDay(now) - start.timeIntervalSince1970 * 1000
        // Math.round: halves round up, also below zero.
        let days = (ms / DAY + 0.5).rounded(.down)
        return min(plan.weeks.count - 1, max(0, Int((days / 7).rounded(.down))))
    }

    /// A week's items, done once practiced since the plan was made: a question drilled, a session
    /// with a concept understood in its quick checks.
    static func weekItems(_ plan: Progress.StudyPlan, _ week: Int, _ progress: Progress.State, in catalog: Catalog) -> [PlanItem] {
        guard plan.weeks.indices.contains(week) else { return [] }
        let w = plan.weeks[week]
        let since = { (at: Double) in at >= plan.createdAt }
        let sessions = w.sessions.map { id in
            PlanItem(
                kind: .session,
                id: id,
                done: (progress.sessions[id] ?? [:]).values.contains { $0.status == .understood && since($0.at) }
            )
        }
        let questions = w.questions.map { n in
            PlanItem(
                kind: .question,
                id: n,
                done: progress.drills[catalog.question(number: n)?.id ?? ""]?.attempts?.contains { since($0.at) } ?? false
            )
        }
        return sessions + questions
    }

    /// Whether the plan still applies: same role and interview date, and the date hasn't passed.
    static func planApplies(
        _ plan: Progress.StudyPlan?,
        _ role: String,
        _ interviewDate: String?,
        now: Double = Progress.now()
    ) -> Bool {
        guard let plan, let interviewDate else { return false }
        return plan.role == role && plan.interviewDate == interviewDate && interviewDate >= Activity.dayKey(now)
    }

    /// The next thing to do on the plan: the first item not done, this week or after.
    static func nextPlanItem(
        _ plan: Progress.StudyPlan,
        _ progress: Progress.State,
        now: Double = Progress.now(),
        in catalog: Catalog
    ) -> NextItem? {
        var w = planWeek(plan, now: now)
        while w >= 0 && w < plan.weeks.count {
            if let item = weekItems(plan, w, progress, in: catalog).first(where: { !$0.done }) {
                return NextItem(kind: item.kind, id: item.id, done: item.done, week: w)
            }
            w += 1
        }
        return nil
    }

    // MARK: Building and saving

    /// Builds plans and saves them (the web's `buildPlan`, `saveGoals`, `replan` and
    /// `usePlanBuilding`). DeepSeek's plan is used only if it passes the same checks the server ran
    /// and every ID is one this app has. A newer build wins: an older one is cancelled and its
    /// result is never saved; a reset since a build started discards its result (P-43).
    @MainActor @Observable final class Builder {
        static let shared = Builder(progress: .shared, goals: .shared, client: .shared)

        /// `usePlanBuilding()`: a plan is being built for the latest request.
        private(set) var building = false

        @ObservationIgnored private var generation = 0
        @ObservationIgnored private var pending: Task<Progress.StudyPlan, Never>?
        private let progress: ProgressStore
        private let goals: GoalsStore
        private let client: APIClient

        init(progress: ProgressStore, goals: GoalsStore, client: APIClient) {
            self.progress = progress
            self.goals = goals
            self.client = client
        }

        /// The web's `buildPlan`: starts building at once (the write guard, the generation and the
        /// building state are taken now, as the web does before its first await) and returns the
        /// task, whose value is the plan made, saved or not.
        @discardableResult
        func buildPlan(_ req: PlanSchema.PlanRequest, in catalog: Catalog) -> Task<Progress.StudyPlan, Never> {
            let valid = progress.progressWriteGuard()
            generation += 1
            let request = generation
            pending?.cancel()
            let client = self.client
            let task = Task { () -> Progress.StudyPlan in
                // No gateway, no key, offline, too slow (80 s) or cancelled: nil, and the rules plan.
                let raw: Progress.Raw? = await client.post("/api/plan", req, timeout: .seconds(80))
                let reply = raw.flatMap { PlanSchema.checkPlan($0, req) }
                let real = reply.map { r in
                    r.weeks.allSatisfy { w in
                        w.questions.allSatisfy { catalog.question(number: $0) != nil }
                            && w.sessions.allSatisfy { Sessions.findLesson($0, in: catalog) != nil }
                    }
                } ?? false
                let made = real ? reply! : Plan.rulePlan(req, in: catalog)
                let plan = Progress.StudyPlan(
                    summary: made.summary + Plan.coverage(req, made),
                    weeks: made.weeks,
                    role: req.role,
                    interviewDate: req.interviewDate,
                    weeklyGoal: Double(req.weeklyGoal),
                    start: req.today,
                    createdAt: Progress.now(),
                    by: real ? .ai : .rules
                )
                if request == self.generation && valid() { self.progress.savePlan(plan) }
                if request == self.generation {
                    self.pending = nil
                    self.building = false
                }
                return plan
            }
            pending = task
            building = true
            return task
        }

        /// Saves the student's goals; a new role (`roleChanged`), bank, date or weekly goal
        /// rebuilds the plan from that role's test. Progress's This week and the welcome screen's
        /// setup both save through here.
        func saveGoals(
            _ was: GoalsStore.Goals,
            _ next: GoalsStore.Goals,
            _ role: String,
            roleChanged: Bool = false,
            in catalog: Catalog
        ) {
            goals.setGoals(next)
            // setGoals stores what it is given, so the saved goals are `next`.
            let saved = goals.goals
            if roleChanged || saved.interviewDate != was.interviewDate || saved.bank != was.bank
                || saved.weeklyGoal != was.weeklyGoal {
                replan(role, saved, in: catalog)
            }
        }

        /// Rebuilds the plan from the role's finished test, when there's an interview date still
        /// ahead. Any build in progress is dropped first.
        func replan(_ role: String, _ goals: GoalsStore.Goals, in catalog: Catalog) {
            generation += 1
            pending?.cancel()
            pending = nil
            if building { building = false }
            let state = progress.state
            guard let date = goals.interviewDate, GoalsStore.daysUntil(date) >= 0 else { return }
            guard let test = state.placement, test.role == role, let done = test.finishedAt, done != 0 else { return }
            buildPlan(
                Plan.planRequest(
                    role, interviewDate: date, bank: goals.bank, weeklyGoal: goals.weeklyGoal, state, in: catalog
                ),
                in: catalog
            )
        }
    }
}
