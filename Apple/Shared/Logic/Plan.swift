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
    /// plan.ts `PlanItem`: one row of a week, a study session (lesson id), a question (number) or a
    /// mock interview (its kind).
    struct PlanItem: Codable, Hashable, Sendable {
        enum Kind: String, Codable, Hashable, Sendable {
            case session, question, mock
        }

        var kind: Kind
        var id: String
        var done: Bool
    }

    private static let DAY: Double = 86_400_000

    // MARK: The request

    /// The questions on the role's path, each in the stage it belongs to: Your Story and Behavioral
    /// Stories (their sets, which hold the signature piece), then the technical list's always-asked
    /// (core) and often-asked (depth) questions. A question is on the path once, in the first stage
    /// that names it: a signature piece can also be a technical question.
    static func pathQuestions(_ role: String, in catalog: Catalog) -> [(x: Question, stage: PlanSchema.PlanStage)] {
        let technical = Curriculum.technicalChaptersFor(role, in: catalog)
        let list = Relevance.yourList(role, in: catalog).filter { technical.contains($0.topic) }
        let staged: [([Question], PlanSchema.PlanStage)] = [
            (Behavioral.setQuestions(role, .story, in: catalog).compactMap { catalog.question(number: $0) }, .story),
            (Behavioral.setQuestions(role, .stories, in: catalog).compactMap { catalog.question(number: $0) }, .stories),
            (list.flatMap(\.always), .core),
            (list.flatMap(\.usually), .depth),
        ]
        var seen = Set<String>()
        var path: [(x: Question, stage: PlanSchema.PlanStage)] = []
        for (xs, stage) in staged {
            for x in xs where seen.insert(x.id).inserted { path.append((x, stage)) }
        }
        return path
    }

    /// What the planner gets: the test by topic, the path questions still to do (a story or stories
    /// question until Nailed It, a core or depth one until 8+), the mock interviews not yet passed,
    /// and the study sessions for the student's weak concepts, most-missed first.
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

        func todo(_ x: Question, _ stage: PlanSchema.PlanStage) -> Bool {
            let score = Progress.lastScore(progress.drills[x.id])
            return stage == .story || stage == .stories
                ? QuestionMeta.bandOf(score.map(Double.init)) != .nailed
                : (score ?? 0) < 8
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
            questions: pathQuestions(role, in: catalog).filter { todo($0.x, $0.stage) }.map { x, stage in
                PlanSchema.PlanRequest.Question(
                    number: x.number,
                    topic: catalog.topic(of: x) ?? "",
                    stage: stage,
                    difficulty: x.difficulty,
                    test: results[x.id],
                    score: Progress.lastScore(progress.drills[x.id])
                )
            },
            mocks: Behavioral.MOCKS.filter { !Behavioral.mockProgress(role, progress, $0, in: catalog).passed }.map(\.rawValue),
            sessions: order.compactMap { sessions[$0] }
        )
    }

    // MARK: Dates

    /// "Fri, Nov 13", from a YYYY-MM-DD date (local midnight, as `new Date('…T00:00')` reads it:
    /// month 1–12, day 1–31 rolling into the next month). Anything else is "your interview", where
    /// the web prints "Invalid Date": every caller passes the interview date, in a "plan to …" line.
    static func formatDay(_ date: String) -> String {
        let c = Array(date.utf8)
        let digit = { (b: UInt8) in (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(b) }
        guard c.count == 10,
              c.indices.allSatisfy({ i in i == 4 || i == 7 ? c[i] == UInt8(ascii: "-") : digit(c[i]) })
        else { return "your interview" }
        let parts = date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else {
            return "your interview"
        }
        // An ISO date keeps its year as written (0099 is the year 99).
        return formatter().string(from: localDate(parts[0], parts[1], parts[2], twoDigitYears: false))
    }

    /// "Fri, Nov 13", from a timestamp (milliseconds since 1970), in local time.
    static func formatDay(_ ms: Double) -> String {
        guard ms.isFinite else { return "an unknown date" }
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

    /// The rule-based plan, in the path's order: Your Story first (weeks 1 and 2), then the test's
    /// wrong and partly right questions, the untested always-asked ones (weakest topic on the test
    /// first), practiced always-asked ones under 8, the Behavioral Stories, and last the often-asked
    /// ones. Each week starts with up to two study sessions. A mock comes the week after the
    /// questions it follows (the final round in the last week).
    static func rulePlan(_ req: PlanSchema.PlanRequest, in catalog: Catalog) -> PlanSchema.PlanReply {
        let n = PlanSchema.weeksUntil(req.today, req.interviewDate)
        let cap = PlanSchema.weekQuestions(req.weeklyGoal)
        func rightShare(_ topic: String) -> Double {
            guard let t = req.topics.first(where: { $0.topic == topic }) else { return 0.5 }
            let asked = t.right + t.partly + t.wrong
            return asked > 0 ? Double(t.right) / Double(asked) : 0.5
        }
        // The queue is indices into the request's questions: one entry each, as the web's Set of
        // objects holds one.
        let q = req.questions
        let all = Array(q.indices)
        func byTopic(_ list: [Int]) -> [Int] { list.stableSorted { rightShare(q[$0].topic) < rightShare(q[$1].topic) } }
        func stage(_ s: PlanSchema.PlanStage) -> [Int] { all.filter { q[$0].stage == s } }
        func missed(_ r: PlanSchema.TestResult) -> [Int] { all.filter { q[$0].stage != .story && q[$0].test == r } }
        let queue: [Int] = Array(stage(.story).prefix(min(n, 2) * cap))
            + missed(.wrong) + missed(.partly)
            + byTopic(stage(.core).filter { q[$0].score == nil })
            + byTopic(stage(.core).filter { q[$0].score != nil })
            + stage(.stories)
            + byTopic(stage(.depth))
        var seenIndex = Set<Int>()
        var todo = queue.filter { seenIndex.insert($0).inserted }
        var sessions = req.sessions
        let perWeek = min(PlanSchema.WEEK_SESSIONS, Int((Double(sessions.count) / Double(n)).rounded(.up)))
        let weeks = (0..<n).map { _ -> (s: [PlanSchema.PlanRequest.Session], qs: [Int]) in
            let s = Array(sessions.prefix(perWeek))
            sessions.removeFirst(s.count)
            let qs = Array(todo.prefix(cap))
            todo.removeFirst(qs.count)
            return (s, qs)
        }
        func lastWith(_ match: (PlanSchema.PlanRequest.Question) -> Bool) -> Int {
            weeks.indices.reduce(-1) { at, i in weeks[i].qs.contains { match(q[$0]) } ? i : at }
        }
        let mockWeek: [String: Int] = [
            "behavioral": min(lastWith { $0.stage == .story || $0.stage == .stories } + 1, n - 1),
            "technical": min(lastWith { $0.stage == .core } + 1, n - 1),
            "final": n - 1,
        ]
        let result = weeks.enumerated().map { i, week -> PlanSchema.PlanWeek in
            let mocks = req.mocks.filter { mockWeek[$0] == i }
            // Topics counted in first-seen order, then the two most common (a stable sort).
            var counts: [(topic: String, count: Int)] = []
            for t in week.s.map(\.topic) + week.qs.map({ q[$0].topic }) {
                if let at = counts.firstIndex(where: { $0.topic == t }) {
                    counts[at].count += 1
                } else {
                    counts.append((topic: t, count: 1))
                }
            }
            let topics = counts.stableSorted { $0.count > $1.count }
                .prefix(2)
                .map { Curriculum.short($0.topic, in: catalog) }
            let focus = mocks.isEmpty ? topics : topics + ["then a mock interview"]
            let line = focus.isEmpty ? "Keep your scores fresh" : focus.joined(separator: ", ")
            return PlanSchema.PlanWeek(
                focus: Utils.trim(Progress.slice(line, 80)),
                sessions: week.s.map(\.id),
                questions: week.qs.map { q[$0].number },
                mocks: mocks
            )
        }
        let planned = result.reduce(0) { $0 + $1.questions.count }
        let count = req.sessions.count
        let studied = count > 0
            ? "\(count) study \(count == 1 ? "session" : "sessions") for your weak spots and "
            : ""
        let missedFirst = q.contains { $0.test != nil && $0.test != .right } ? ", the ones you missed first" : ""
        let mocked = req.mocks.isEmpty
            ? ""
            : " plus \(req.mocks.count) mock \(req.mocks.count == 1 ? "interview" : "interviews")"
        return PlanSchema.PlanReply(
            summary: "\(n) \(n == 1 ? "week" : "weeks") to \(formatDay(req.interviewDate)) at \(req.weeklyGoal) a week: \(studied)\(planned) questions\(missedFirst)\(mocked).",
            weeks: result
        )
    }

    /// Whether the plan fits everything that matters, worked out here rather than taken from the
    /// AI: the questions before Depth (Your Story, Core Technicals, Behavioral Stories) and the
    /// missed ones it leaves out, and the weekly goal that would fit them. Not exported on the web;
    /// internal here so the parity test can pin it.
    static func coverage(_ req: PlanSchema.PlanRequest, _ plan: PlanSchema.PlanReply) -> String {
        let planned = Set(plan.weeks.flatMap(\.questions))
        let needed = req.questions.filter { $0.stage != .depth || $0.test != nil }
        let left = needed.filter { !planned.contains($0.number) }.count
        guard left > 0 else { return "" }
        let n = plan.weeks.count
        let what = "\(left) essential \(left == 1 ? "question doesn’t" : "questions don’t") fit"
        if let enough = PlanSchema.WEEKLY_GOALS.first(where: { n * PlanSchema.weekQuestions($0) >= needed.count }) {
            return " \(what); \(enough) a week would fit them."
        }
        return " \(what), more than 50 a week can cover."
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
    /// with a concept understood in its quick checks, a mock interview of its kind finished (id: the
    /// kind).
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
        let mocks = w.mocks.map { k in
            PlanItem(
                kind: .mock,
                id: k,
                done: progress.mocks.values.contains { $0.done && Behavioral.mockKindOf($0)?.rawValue == k && since($0.updatedAt) }
            )
        }
        return sessions + questions + mocks
    }

    /// A plan item's name: the question, "Study: lesson", or the mock ("A technical mock").
    static func itemTitle(_ item: PlanItem, in catalog: Catalog) -> String {
        switch item.kind {
        case .mock: Behavioral.MockKind(rawValue: item.id).flatMap { Behavioral.MOCK_NAME[$0] } ?? item.id
        case .question: catalog.question(number: item.id)?.q ?? item.id
        case .session: "Study: \(Sessions.findLesson(item.id, in: catalog)?.lesson.title ?? item.id)"
        }
    }

    /// Where a plan item opens: the question's drill, the session, or Mock interviews.
    static func itemPath(_ item: PlanItem) -> String {
        switch item.kind {
        case .mock: Routes.WebPage.mockInterviews.path
        case .session: "\(Routes.WebPage.coaching.path)/\(item.id)"
        case .question: "\(Routes.WebPage.questionBank.path)/\(item.id)?drill=1"
        }
    }

    /// Whether the plan lists a question that's no longer on the role's path (its rating changed, or
    /// the question was merged). Worked out from who's on the path, not from scores: a question
    /// drilled to Nailed It is progress, not a reason to rebuild.
    static func planStale(_ plan: Progress.StudyPlan, _ role: String, in catalog: Catalog) -> Bool {
        let path = Set(pathQuestions(role, in: catalog).map(\.x.number))
        return plan.weeks.contains { $0.questions.contains { !path.contains($0) } }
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

    // MARK: Building and saving

    /// `/api/plan`'s body: the request's fields, then the student model. Sent with exactly the
    /// server's keys: its check rejects any other.
    private struct Body: Encodable, Sendable {
        let request: PlanSchema.PlanRequest
        let learner: OrderedJSON

        private enum CodingKeys: String, CodingKey {
            case role, today, interviewDate, bank, weeklyGoal, topics, questions, mocks, sessions, learner
        }

        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(request.role, forKey: .role)
            try c.encode(request.today, forKey: .today)
            try c.encode(request.interviewDate, forKey: .interviewDate)
            try c.encode(request.bank, forKey: .bank)
            try c.encode(request.weeklyGoal, forKey: .weeklyGoal)
            try c.encode(request.topics, forKey: .topics)
            try c.encode(request.questions, forKey: .questions)
            try c.encode(request.mocks, forKey: .mocks)
            try c.encode(request.sessions, forKey: .sessions)
            try c.encode(learner, forKey: .learner)
        }
    }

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
            // The student model goes with the request (the web's `withLearner`), read as it leaves.
            let body = Body(
                request: req,
                learner: Learner.learnerModel(role: req.role, progress: progress.state, goals: goals.goals, in: catalog)
            )
            let task = Task { () -> Progress.StudyPlan in
                // No gateway, no key, offline, too slow (80 s) or cancelled: nil, and the rules plan.
                let raw: Progress.Raw? = await client.post("/api/plan", body, timeout: .seconds(80))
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
