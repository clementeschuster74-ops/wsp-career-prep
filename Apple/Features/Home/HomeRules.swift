import Foundation

/// The Home page's decisions as plain values (src/components/home/Home.tsx, Achievements.tsx,
/// BadgeWatcher.tsx and report/ReportCard.tsx), so HomeViewTests can hold them to the web's
/// rendered page (Apple/scripts/goldens/home.json, written by home.goldens.tsx).
enum HomeRules {
    // MARK: Greeting

    /// Anything practiced, studied, talked through or interviewed: the greeting says "back"
    /// (Home.tsx:141-143).
    nonisolated static func returning(_ p: Progress.State) -> Bool {
        !p.drills.isEmpty || !p.sessions.isEmpty || !p.conversations.isEmpty || !p.mocks.isEmpty
    }

    /// `useStudentName().split(' ')[0]`.
    nonisolated static func firstName(_ name: String) -> String {
        name.split(separator: " ", omittingEmptySubsequences: false).first.map(String.init) ?? ""
    }

    nonisolated static func greeting(returning: Bool, first: String) -> String {
        "\(returning ? "Welcome back" : "Welcome"), \(first)"
    }

    /// The line under the greeting while the interview date is today or later; the role isn't
    /// repeated there (Home.tsx:156-168). `days` is `daysUntil(interviewDate)`, nil without a date.
    nonisolated static func countdown(days: Int?) -> String? {
        guard let days, days >= 0 else { return nil }
        return days == 0 ? "Interview today" : days == 1 ? "Interview tomorrow" : "Interview in \(days) days"
    }

    // MARK: Your level

    /// The top level, the goal.
    nonisolated static var goal: String { Readiness.LEVELS[Readiness.LEVELS.count - 1].rawValue }

    /// The title: Managing Director once ready, else the technical level (Home.tsx:621-623).
    nonisolated static func levelTitle(_ r: Readiness.Report) -> String {
        r.ready ? goal : r.technical.level.rawValue
    }

    /// "Goal: Managing Director." then what's left.
    nonisolated static func goalLine(_ m: Readiness.Measure) -> String {
        "Goal: \(goal). \(Readiness.goalText(m))"
    }

    /// "2 of 5 stages done."
    nonisolated static func stagesDone(_ path: [ReadyPath.Stage]) -> String {
        "\(path.filter(\.done).count) of \(path.count) stages done."
    }

    /// `Math.round` for the non-negative values here.
    nonisolated static func round(_ x: Double) -> Int { Int((x).rounded(.toNearestOrAwayFromZero)) }

    /// A rung's fill in percent: full below the current level, at least 4% on it, empty above.
    nonisolated static func ladderFill(_ i: Int, index: Int, progress: Double) -> Int {
        i < index ? 100 : i == index ? max(4, round(progress * 100)) : 0
    }

    // MARK: Path

    /// The strip's button name for a stage: "Core Technicals: 39 of 58 drilled · 7 Shaky".
    nonisolated static func stageLabel(_ s: ReadyPath.Stage, here: Bool) -> String {
        "\(s.name): \(s.done ? "done" : s.status)\(here ? ", you’re here" : "")"
    }

    /// The strip's right action.
    nonisolated static func pathAction(_ path: [ReadyPath.Stage]) -> String {
        "\(path.filter(\.done).count) of \(path.count) stages done · Open"
    }

    /// "Show checklist (3)" / "Hide checklist".
    nonisolated static func checklistToggle(open: Bool, count: Int) -> String {
        open ? "Hide checklist" : "Show checklist (\(count))"
    }

    /// Your path's sub-line.
    nonisolated static func pathSubline(role: String, _ path: [ReadyPath.Stage]) -> String {
        "Five stages to ready for \(role) · \(path.filter(\.done).count) of \(path.count) done"
    }

    // MARK: Up next

    /// The step Up next shows: the AI's pick when it names one of the steps and says why, else the
    /// rules' first; with none left, the done state (Home.tsx:437-447).
    nonisolated static func recommended(_ steps: [NextStep.Step], pickId: String?, reason: String?) -> (step: NextStep.Step, reason: String?)? {
        if let pickId, let reason, let chosen = steps.first(where: { $0.id == pickId }) {
            return (chosen, reason)
        }
        return steps.first.map { ($0, nil) }
    }

    nonisolated static let DONE_STEP = NextStep.Step(
        id: "done", title: "Every stage is done", detail: "Keep it fresh with a mock interview.",
        action: NextStep.Action(label: "Mock interviews", to: Routes.WebPage.mockInterviews.path)
    )

    /// The whole card's one accessibility name: "Continue: Core Valuation. Drill its 8 questions".
    nonisolated static func upNextLabel(_ step: NextStep.Step) -> String {
        "\(step.action.label): \(step.title). \(step.detail)"
    }

    /// The card's kicker: "Up next · Your Story"; bare in the done state.
    nonisolated static func kicker(step: NextStep.Step?, stage: ReadyPath.Stage?) -> String {
        "Up next" + (step != nil && stage != nil ? " · \(stage!.name)" : "")
    }

    // MARK: Practice streak

    /// "Practice today to keep your streak" / "Answer a question to start one".
    nonisolated static func nudge(current: Int) -> String {
        current > 0 ? "Practice today to keep your streak" : "Answer a question to start one"
    }

    /// "day" / "days" in a row.
    nonisolated static func streakUnit(_ current: Int) -> String {
        current == 1 ? "day" : "days"
    }

    /// The bar flame (Duolingo's cue): coral once today is practiced, grey while the run is alive
    /// but today is not yet done, and grey at zero.
    enum Flame: Sendable { case lit, grey }

    nonisolated static func flame(current: Int, doneToday: Bool) -> Flame {
        current > 0 && doneToday ? .lit : .grey
    }

    /// The bar item's VoiceOver value: "12 days in a row, not practiced today".
    nonisolated static func streakValue(current: Int, doneToday: Bool) -> String {
        "\(current) \(streakUnit(current)) in a row, \(doneToday ? "practiced" : "not practiced") today"
    }

    nonisolated static func best(_ longest: Int) -> String? {
        longest > 0 ? "Best: \(longest)" : nil
    }

    struct Tile: Hashable, Sendable, Identifiable {
        enum State: Sendable { case practiced, today, missed }
        let key: String
        /// "T", the weekday's narrow name.
        let weekday: String
        /// The day of the month.
        let day: Int
        let isToday: Bool
        let practiced: Bool
        /// "Friday, Oct 9: practiced" / "not yet" (today) / "missed".
        let label: String
        var id: String { key }
        var state: State { practiced ? .practiced : isToday ? .today : .missed }
    }

    /// The last seven days, today last (Home.tsx:664-671, 689-725).
    nonisolated static func week(_ days: Set<String>, now: Double = Progress.now()) -> [Tile] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let long = DateFormatter()
        long.locale = Locale(identifier: "en_US_POSIX")
        long.calendar = calendar
        long.timeZone = .current
        long.dateFormat = "EEEE, MMM d"
        let narrow = DateFormatter()
        narrow.locale = Locale(identifier: "en_US_POSIX")
        narrow.calendar = calendar
        narrow.timeZone = .current
        narrow.dateFormat = "EEEEE"
        let today = Activity.dayKey(now)
        return (0..<7).map { i in
            let date = calendar.date(byAdding: .day, value: i - 6, to: Date(timeIntervalSince1970: now / 1000))!
            let key = Activity.dayKey(date.timeIntervalSince1970 * 1000)
            let practiced = days.contains(key)
            let isToday = key == today
            return Tile(
                key: key, weekday: narrow.string(from: date), day: calendar.component(.day, from: date),
                isToday: isToday, practiced: practiced,
                label: "\(long.string(from: date)): \(practiced ? "practiced" : isToday ? "not yet" : "missed")"
            )
        }
    }

    // MARK: The four counts

    struct Counts: Hashable, Sendable {
        var drilled: Int
        var nailed: Int
        var sessions: Int
        var passed: Int
    }

    /// Questions drilled and nailed, study sessions completed, mock interviews passed (Home.tsx:838-870).
    nonisolated static func counts(_ progress: Progress.State, role: String, in catalog: Catalog) -> Counts {
        let records = Array(progress.drills.values)
        let lessons = Curriculum.chaptersFor(role, in: catalog)
            .flatMap { Curriculum.sections($0, in: catalog).flatMap(\.lessons) }
        return Counts(
            drilled: records.filter { Progress.lastScore($0) != nil }.count,
            nailed: records.filter { QuestionMeta.bandOf(Progress.lastScore($0).map(Double.init)) == .nailed }.count,
            sessions: lessons.filter { SessionStatus.sessionStatus($0, progress, in: catalog) == .complete }.count,
            passed: progress.mocks.values.filter { Behavioral.mockResult(role, $0, in: catalog).passed }.count
        )
    }

    /// The four counts with their labels and where each opens, in the web's order.
    nonisolated static func statList(_ c: Counts) -> [(value: Int, label: String, to: String)] {
        [
            (c.drilled, "Questions drilled", DRILLED_URL),
            (c.nailed, "Questions nailed", NAILED_URL),
            (c.sessions, "Study sessions completed", Routes.WebPage.coaching.path),
            (c.passed, "Mock interviews passed", Routes.WebPage.mockInterviews.path),
        ]
    }

    /// `value.toLocaleString()`: "1,852".
    nonisolated static func count(_ n: Int) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US")
        f.numberStyle = .decimal
        return f.string(from: NSNumber(value: n)) ?? String(n)
    }

    /// Where each count opens: All questions on the scores, the study library, Mock interviews.
    nonisolated static let DRILLED_URL = scoresUrl([.shaky, .almost, .nailed])
    nonisolated static let NAILED_URL = scoresUrl([.nailed])
    private nonisolated static func scoresUrl(_ scores: [QuestionMeta.ScoreBand]) -> String {
        var view = NextStep.ALL
        view.scores = scores
        return Routes.questionsUrl(view)
    }

    // MARK: Weak spots and mocks

    nonisolated static let SHOWN = 5

    /// "Show all 8" / "Show fewer".
    nonisolated static func showAll(_ all: Bool, count: Int) -> String {
        all ? "Show fewer" : "Show all \(count)"
    }

    nonisolated static let WEAK_EMPTY = "None right now. An idea you miss on more than one question shows up here."
    nonisolated static let MOCKS_EMPTY = "None yet. A finished mock interview shows up here, with whether it passed."

    /// "Accounting · missed in 2 questions · Shaky in a study session".
    nonisolated static func weakMeta(_ w: Focus.WeakConcept, in catalog: Catalog) -> String {
        let n = w.missedIn.count
        return Curriculum.short(w.concept.topic, in: catalog)
            + (n > 0 ? " · missed in \(n) \(n == 1 ? "question" : "questions")" : "")
            + (w.shaky ? " · Shaky in a study session" : "")
    }

    /// The weak spot's one action: its concept drill once learned, else its study session opened on
    /// the concept (Home.tsx:956-962).
    nonisolated static func weakLink(_ w: Focus.WeakConcept) -> (label: String, to: String) {
        if w.learned, let first = Focus.conceptDrillSet(w).first {
            var view = NextStep.ALL
            view.topic = w.concept.topic
            view.concept = w.concept.id
            return ("Test yourself", Routes.questionsUrl(view, number: first.number, drill: true))
        }
        let lesson = w.concept.lessons.first ?? ""
        return ("Learn", "\(Routes.WebPage.coaching.path)/\(lesson)?focus=\(encodeComponent(w.concept.id))")
    }

    /// `encodeURIComponent`: everything but letters, digits and `-_.!~*'()`.
    private nonisolated static func encodeComponent(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")) ?? text
    }

    /// A finished mock's right side: Passed / Not passed for the three kinds the path counts, else
    /// the band of its average (Home.tsx:1005-1018). nil without a result to say.
    nonisolated static func mockResult(_ m: Progress.MockInterview, role: String, in catalog: Catalog) -> (text: String, counts: Bool, passed: Bool)? {
        let answers = m.rounds.flatMap(\.answers)
        let counts = Behavioral.mockKindOf(m) != nil
        let passed = Behavioral.mockResult(role, m, in: catalog).passed
        if counts { return (passed ? "Passed" : "Not passed", true, passed) }
        guard !answers.isEmpty else { return nil }
        let average = answers.reduce(0) { $0 + $1.score } / Double(answers.count)
        return ("\(QuestionMeta.bandLabel(average)) on average", false, false)
    }

    /// "Oct 12 · 3 answers".
    nonisolated static func mockMeta(_ m: Progress.MockInterview) -> String {
        let n = m.rounds.flatMap(\.answers).count
        return "\(ScoreTrendRules.date(m.updatedAt, calendar: ScoreTrendRules.calendar)) · \(n) \(n == 1 ? "answer" : "answers")"
    }

    // MARK: Jump back in

    struct Jump: Hashable, Sendable, Identifiable {
        let key: String
        let title: String
        let meta: String
        let at: Double
        let to: String
        var id: String { key }
    }

    /// What the student started and hasn't finished, most recent first, at most three: a Core or
    /// Depth set once some but not all of it is drilled, a study session in progress; then their
    /// starred questions as a drill (Home.tsx:762-806). Nothing started and nothing starred: none.
    nonisolated static func jumpBackIn(_ progress: Progress.State, role: String, home: String = ReadyPath.HOME, in catalog: Catalog) -> [Jump] {
        let drills = progress.drills
        var items: [Jump] = []
        for topic in Curriculum.chaptersFor(role, in: catalog) {
            for tier in DrillOrder.SET_TIERS {
                let xs = DrillOrder.setQuestions(role, topic, tier, in: catalog)
                let drilled = xs.filter { drills[$0.id] != nil }
                guard !drilled.isEmpty, drilled.count < xs.count, let start = DrillOrder.tierStart(xs, drills) else { continue }
                items.append(Jump(
                    key: "set-\(topic)-\(tier.rawValue)", title: DrillOrder.setName(topic, tier, in: catalog),
                    meta: "Drill · \(drilled.count) of \(xs.count)",
                    at: drilled.compactMap { drills[$0.id]?.at }.max() ?? 0,
                    to: DrillOrder.setUrl(topic, tier, start.number, from: home)
                ))
            }
            for lesson in Curriculum.sections(topic, in: catalog).flatMap(\.lessons)
            where SessionStatus.sessionStatus(lesson, progress, in: catalog) == .inProgress {
                let checks = (progress.sessions[lesson.id] ?? [:]).values.map(\.at)
                let talks = progress.conversations.values.filter { $0.lessonId == lesson.id }.map(\.updatedAt)
                items.append(Jump(
                    key: "study-\(lesson.id)", title: lesson.title,
                    meta: "Study session · \(Curriculum.short(topic, in: catalog))",
                    at: (checks + talks).max() ?? 0, to: "\(Routes.WebPage.coaching.path)/\(lesson.id)"
                ))
            }
        }
        var recent = Array(items.stableSorted { $0.at > $1.at }.prefix(3))
        let starred = DrillOrder.drillSetQuestions(role, .starred, drills, starred: progress.starred, in: catalog)
        if let first = starred.first {
            recent.append(Jump(
                key: "starred", title: "Starred questions",
                meta: "Drill · \(starred.count) \(starred.count == 1 ? "question" : "questions")", at: 0,
                to: DrillOrder.drillSetUrl(.starred, first.number, from: home)
            ))
        }
        return recent
    }

    // MARK: By topic

    /// The level cell's first line, and whether it is the muted "Not tested".
    nonisolated static func levelText(_ t: Readiness.TopicGrade) -> (text: String, muted: Bool) {
        t.practiced > 0 ? (t.level.rawValue, false) : ("Not tested", true)
    }

    nonisolated static func countText(_ t: Readiness.TopicGrade) -> String {
        "\(t.practiced) of \(t.total) practiced"
    }

    /// The topic's concepts understood, over every study session of the topic.
    nonisolated static func concepts(_ topic: String, _ p: Progress.State, in catalog: Catalog) -> Focus.Understood {
        Focus.conceptsUnderstood(
            Curriculum.sections(topic, in: catalog).flatMap { $0.lessons.map(\.id) },
            p.drills, p.sessions, in: catalog
        )
    }

    nonisolated static func conceptsText(_ u: Focus.Understood) -> String? {
        u.total > 0 ? "\(u.understood) of \(u.total) concepts understood" : nil
    }

    nonisolated static let CONCEPTS_NOTE = "Ideas behind these questions you’ve shown you understand, in a study session or your drills"

    /// The average shown, as a band; nil shows a dash.
    nonisolated static func average(_ t: Readiness.TopicGrade) -> String? {
        t.strength.map { QuestionMeta.bandLabel($0) }
    }

    nonisolated static func started(_ t: Readiness.TopicGrade) -> Bool { t.practiced > 0 }

    nonisolated static func toGoal(_ t: Readiness.TopicGrade) -> String { "\(round(t.goalProgress * 100))% to goal" }

    // MARK: Achievements

    /// The page's kinds and headings, in order (Achievements.tsx:73-82).
    static let KINDS: [(kind: Badges.Kind, title: String)] = [
        (.first, "Firsts"), (.level, "Readiness"), (.category, "Categories"), (.nailed, "Nailed It"),
        (.learning, "Learning"), (.streak, "Streaks"), (.mock, "Mock interviews"), (.game, "Brain Teasers"),
    ]

    /// "Earned Oct 17", "Earned", "3 of 10" or "Not yet".
    nonisolated static func badgeStatus(_ b: Badges.Status) -> String {
        if b.earned { return b.at.map { "Earned \(ScoreTrendRules.date($0, calendar: ScoreTrendRules.calendar))" } ?? "Earned" }
        if let need = b.need { return "\(min(b.have ?? 0, need)) of \(need)" }
        return "Not yet"
    }

    /// The Home card's latest three, newest first.
    nonisolated static func latest(_ badges: [Badges.Status]) -> [Badges.Status] {
        Array(badges.filter(\.earned).stableSorted { ($0.at ?? 0) > ($1.at ?? 0) }.prefix(3))
    }

    /// The count badge the student is nearest to, once started on one.
    nonisolated static func next(_ badges: [Badges.Status]) -> (badge: Badges.Status, part: Double)? {
        badges.compactMap { b -> (Badges.Status, Double)? in
            guard !b.earned, let have = b.have, have != 0, let need = b.need, need != 0 else { return nil }
            return (b, Double(have) / Double(need))
        }
        .stableSorted { $0.1 > $1.1 }
        .first
    }

    /// The toast: one badge by name, several by count (BadgeWatcher.tsx:23-29).
    nonisolated static func toast(_ won: [Badges.Status]) -> String {
        won.count == 1 ? "Achievement earned: \(won[0].name)" : "\(won.count) achievements earned"
    }
}
