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

    /// The level at a glance (Home.tsx `StatStrip`): the technical level, then what the next one
    /// takes ("18 to Associate", "raise your average to reach Associate", "the top level"), and the
    /// cell's VoiceOver name ("Analyst, 18 questions to Associate").
    nonisolated static func levelLine(_ r: Readiness.Report) -> (level: String, toNext: String, label: String) {
        let t = r.technical
        let more = Readiness.questionsToNext(t)
        let next = t.levelIndex + 1 < Readiness.LEVELS.count ? Readiness.LEVELS[t.levelIndex + 1].rawValue : goal
        let toNext = t.done ? "the top level" : more > 0 ? "\(more) to \(next)" : "raise your average to reach \(next)"
        let spoken = t.done || more == 0 ? toNext : "\(more) \(more == 1 ? "question" : "questions") to \(next)"
        return (t.level.rawValue, toNext, "\(t.level.rawValue), \(spoken)")
    }

    /// The stage at a glance: its VoiceOver name ("Core Technicals, stage 2 of 5, off to a good
    /// start"), or where the path stands once every stage is done.
    nonisolated static func stageName(_ path: [ReadyPath.Stage], here: ReadyPath.Stage?) -> String {
        guard let here, let i = path.firstIndex(where: { $0.id == here.id }) else { return ReadyPath.standing(path) }
        return "\(here.name), stage \(i + 1) of \(path.count), \(ReadyPath.standing(path).lowercased())"
    }

    /// "2 of 5 stages done": the Your path row's count.
    nonisolated static func pathCount(_ path: [ReadyPath.Stage]) -> String {
        "\(path.filter(\.done).count) of \(path.count) stages done"
    }

    /// The web's sentence, with its full stop.
    nonisolated static func stagesDone(_ path: [ReadyPath.Stage]) -> String {
        pathCount(path) + "."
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

    /// The AI's reason as the student reads it: a question it names by number ("BEH-2") by its own
    /// words instead, in quotes, without a closing full stop (its question mark stays); a number
    /// with no question stays as it is.
    nonisolated static func readable(_ reason: String, title: (String) -> String?) -> String {
        let numbers = /\b[A-Z]{2,6}-\d{1,4}\b/
        return reason.replacing(numbers) { match in
            guard let words = title(String(match.output)) else { return String(match.output) }
            return "“\(words.hasSuffix(".") ? String(words.dropLast()) : words)”"
        }
    }

    nonisolated static let DONE_STEP = NextStep.Step(
        id: "done", title: "Every stage is done", detail: "Keep it fresh with a mock interview.",
        action: NextStep.Action(label: "Mock interviews", to: Routes.WebPage.mockInterviews.path)
    )

    /// Your next step (Home.tsx `NextStep`): one mock interview on what's left of the stage. A stage
    /// of single questions (Your Story, Behavioral Stories) takes them all at once; a stage of topics
    /// the picked item, up to ten of its questions not yet right; Mock Interviews opens the one to
    /// pass. `picked` is the step the AI (or the rules) chose; with every stage done, a mock interview.
    struct Hero: Hashable, Sendable {
        let title: String
        /// The mock's questions by number, called `title` (`CoachMode.openMockList`); none: `to`.
        var numbers: [String] = []
        let to: String
        /// The card's VoiceOver name: "Start mock interview: Core Valuation, 39 of 58 drilled".
        let label: String
    }
    nonisolated static let MOCK_MAX = 10

    nonisolated static func hero(_ stage: ReadyPath.Stage?, _ items: [ReadyPath.Item], picked: NextStep.Step?, in catalog: Catalog) -> Hero {
        guard let stage else {
            return Hero(title: DONE_STEP.title, to: Routes.WebPage.mockInterviews.path, label: "Start mock interview: \(DONE_STEP.title)")
        }
        let left = items.filter { !$0.done }
        let item = left.first { "path:\($0.id)" == picked?.id } ?? left.first
        let whole = stage.id == .story || stage.id == .stories
        let numbers = whole ? left.flatMap(\.numbers) : Array((item?.numbers ?? []).prefix(MOCK_MAX))
        let name = item == nil ? "" : whole ? stage.name : itemName(stage.id, item!, in: catalog)
        let title = !numbers.isEmpty ? name : item?.title ?? name
        return Hero(title: title, numbers: numbers, to: item?.to ?? ReadyPath.PATH, label: "Start mock interview: \(title), \(stage.status)")
    }

    /// An item's name where it stands alone (stages.ts `itemName`): a category's Core or Depth set
    /// by its set name ("Core Valuation"), anything else as it is.
    nonisolated static func itemName(_ stage: ReadyPath.StageId, _ x: ReadyPath.Item, in catalog: Catalog) -> String {
        (stage == .core || stage == .depth) && x.id != "depth:average"
            ? DrillOrder.setName(x.title, stage == .core ? .always : .usually, in: catalog)
            : x.title
    }

    /// What else to do, under Your next step (Home.tsx `useOtherSteps`): study sessions not started
    /// (those teaching weak spots first) and the mock interviews AI Coach suggests, taken by turns,
    /// study first, since the step above is a mock; one mock until a study session is done. At most
    /// five, for the AI to pick the lead from (its own cache, `OTHERS_LIST`).
    struct Other: Hashable, Sendable {
        enum Kind: Hashable, Sendable { case study, mock }
        let step: NextStep.Step
        let kind: Kind
        /// "Mock interview · 20 min" / "Study session".
        let meta: String
    }
    nonisolated static let OTHERS = 5
    nonisolated static let OTHERS_LIST = "others"

    nonisolated static func others(_ role: String, _ progress: Progress.State, in catalog: Catalog) -> [Other] {
        let weak = WeakLessons.useWeakLessons(progress, in: catalog)
        let studies = ForYou.forYouSessions(role, progress, weak, 8, in: catalog)
            .filter { SessionStatus.sessionStatus($0.lesson, progress, in: catalog) == .notStarted }
            .map { pick in
                Other(
                    step: NextStep.Step(
                        id: "study:\(pick.lesson.id)", title: pick.lesson.title, detail: "Study session",
                        action: NextStep.Action(label: "Study", to: "\(Routes.WebPage.coaching.path)/\(pick.lesson.id)")
                    ),
                    kind: .study, meta: "Study session"
                )
            }
        let studied = Curriculum.chaptersFor(role, in: catalog)
            .flatMap { Curriculum.sections($0, in: catalog).flatMap(\.lessons) }
            .contains { SessionStatus.sessionStatus($0, progress, in: catalog) == .complete }
        let lists = Mock.Lists(drills: progress.drills, starred: progress.starred)
        let mocks = MockSuggestions.suggestionsFor(
            role, { Mock.sourceQuestions($0, role, lists, in: catalog).count }, progress.drills, in: catalog
        )
        .prefix(studied ? 2 : 1)
        .map { s in
            Other(
                step: NextStep.Step(
                    id: "mock:\(s.id)", title: s.title, detail: "Mock interview",
                    action: NextStep.Action(label: "Start", to: "\(Routes.WebPage.mockInterviews.path)/new?start=\(s.id)")
                ),
                kind: .mock, meta: "Mock interview · \(s.time)"
            )
        }
        var mixed: [Other] = []
        var i = 0
        while mixed.count < OTHERS && (i < studies.count || i < mocks.count) {
            if i < studies.count { mixed.append(studies[i]) }
            if i < mocks.count { mixed.append(mocks[i]) }
            i += 1
        }
        return Array(mixed.prefix(OTHERS))
    }

    /// The AI's pick leads; the rest keep their order. With no pick, as they are.
    nonisolated static func leading(_ xs: [Other], pickId: String?) -> [Other] {
        guard let lead = xs.first(where: { $0.step.id == pickId }) else { return xs }
        return [lead] + xs.filter { $0.step.id != lead.step.id }
    }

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

    /// The bar item's VoiceOver value: "12 days in a row, not practiced today, 1 streak freeze".
    nonisolated static func streakValue(current: Int, doneToday: Bool, freezes: Int = 0) -> String {
        "\(current) \(streakUnit(current)) in a row, \(doneToday ? "practiced" : "not practiced") today"
            + (freezes > 0 ? ", \(freezeCount(freezes))" : "")
    }

    /// "1 streak freeze" / "2 streak freezes".
    nonisolated static func freezeCount(_ n: Int) -> String { "\(n) \(n == 1 ? "streak freeze" : "streak freezes")" }

    nonisolated static func best(_ longest: Int) -> String? {
        longest > 0 ? "Best: \(longest)" : nil
    }

    struct Tile: Hashable, Sendable, Identifiable {
        enum State: Sendable { case practiced, frozen, today, missed }
        let key: String
        /// "T", the weekday's narrow name.
        let weekday: String
        /// The day of the month.
        let day: Int
        let isToday: Bool
        let practiced: Bool
        /// A missed day a streak freeze covered.
        var frozen = false
        /// "Friday, Oct 9: practiced" / "missed, a streak freeze kept your streak" / "not yet"
        /// (today) / "missed".
        let label: String
        var id: String { key }
        var state: State { practiced ? .practiced : frozen ? .frozen : isToday ? .today : .missed }
    }

    /// The last seven days, today last (Home.tsx:664-671, 689-725).
    nonisolated static func week(_ days: Set<String>, frozen: Set<String> = [], now: Double = Progress.now()) -> [Tile] {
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
            let kept = frozen.contains(key)
            return Tile(
                key: key, weekday: narrow.string(from: date), day: calendar.component(.day, from: date),
                isToday: isToday, practiced: practiced, frozen: kept,
                label: "\(long.string(from: date)): \(practiced ? "practiced" : kept ? "missed, a streak freeze kept your streak" : isToday ? "not yet" : "missed")"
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

    /// The four counts with their units, icons and where each opens, in the web's order
    /// (Home.tsx `StatStrip`): "25 drilled", "3 nailed", "1 session", "0 mocks passed".
    struct Stat: Hashable, Sendable {
        let value: Int
        let unit: String
        let icon: String
        let to: String
        /// "25 drilled", the cell's VoiceOver name.
        var label: String { "\(value) \(unit)" }
    }

    nonisolated static func statList(_ c: Counts) -> [Stat] {
        [
            Stat(value: c.drilled, unit: "drilled", icon: "lucide.target", to: DRILLED_URL),
            Stat(value: c.nailed, unit: "nailed", icon: "lucide.circle-check", to: NAILED_URL),
            Stat(value: c.sessions, unit: c.sessions == 1 ? "session" : "sessions", icon: "lucide.book-open", to: Routes.WebPage.coaching.path),
            Stat(value: c.passed, unit: c.passed == 1 ? "mock passed" : "mocks passed", icon: "lucide.users-round", to: Routes.WebPage.mockInterviews.path),
        ]
    }

    /// `value.toLocaleString()`: "1,852".
    nonisolated static func count(_ n: Int) -> String {
        // The format style caches its formatter; a NumberFormatter was built on every call.
        n.formatted(.number.locale(Locale(identifier: "en_US")))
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

    nonisolated static let WEAK_EMPTY = "None right now."
    nonisolated static let MOCKS_EMPTY = "None yet."

    /// The weak spot's topic, by its short name ("Accounting").
    nonisolated static func weakMeta(_ w: Focus.WeakConcept, in catalog: Catalog) -> String {
        Curriculum.short(w.concept.topic, in: catalog)
    }

    /// The row's VoiceOver name: "Learn: Deferred taxes, Accounting, 2 missed, Shaky in study".
    nonisolated static func weakLabel(_ w: Focus.WeakConcept, in catalog: Catalog) -> String {
        let n = w.missedIn.count
        return "\(weakLink(w).label): \(w.concept.title), \(weakMeta(w, in: catalog))"
            + (n > 0 ? ", \(n) missed" : "") + (w.shaky ? ", Shaky in study" : "")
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
        return (QuestionMeta.bandLabel(average), false, false)
    }

    /// The band a finished mock's result shows as its icon: Nailed It once passed, none if not, else
    /// its average's band.
    nonisolated static func mockBand(_ m: Progress.MockInterview, role: String, in catalog: Catalog) -> QuestionMeta.ScoreBand? {
        guard let r = mockResult(m, role: role, in: catalog) else { return nil }
        if r.counts { return r.passed ? .nailed : QuestionMeta.ScoreBand.none }
        let answers = m.rounds.flatMap(\.answers)
        return QuestionMeta.bandOf(answers.reduce(0) { $0 + $1.score } / Double(answers.count))
    }

    /// "Oct 12", when it was last worked on.
    nonisolated static func mockMeta(_ m: Progress.MockInterview) -> String {
        ScoreTrendRules.date(m.updatedAt, calendar: ScoreTrendRules.calendar)
    }

    // MARK: Quick actions

    /// A row of Quick actions: its icon, what it does, the one thing that changes (what you'd
    /// resume, how many starred), and where it opens.
    struct Quick: Hashable, Sendable {
        let icon: String
        let title: String
        let detail: String?
        let to: String
    }

    /// What the student started and hasn't finished, the most recent (Home.tsx `lastUnfinished`): a
    /// category's Core or Depth set once some but not all of it is drilled, or a study session in
    /// progress. Nothing started: none.
    nonisolated static func lastUnfinished(_ progress: Progress.State, role: String, in catalog: Catalog) -> Quick? {
        let drills = progress.drills
        var items: [(quick: Quick, at: Double)] = []
        for topic in Curriculum.chaptersFor(role, in: catalog) {
            for tier in DrillOrder.SET_TIERS {
                let xs = DrillOrder.setQuestions(role, topic, tier, in: catalog)
                let drilled = xs.filter { drills[$0.id] != nil }
                guard !drilled.isEmpty, drilled.count < xs.count, let start = DrillOrder.tierStart(xs, drills) else { continue }
                items.append((
                    Quick(
                        icon: "lucide.target", title: DrillOrder.setName(topic, tier, in: catalog),
                        detail: "\(drilled.count) of \(xs.count)",
                        to: DrillOrder.setUrl(topic, tier, start.number, from: ReadyPath.HOME)
                    ),
                    drilled.compactMap { drills[$0.id]?.at }.max() ?? 0
                ))
            }
            for lesson in Curriculum.sections(topic, in: catalog).flatMap(\.lessons)
            where SessionStatus.sessionStatus(lesson, progress, in: catalog) == .inProgress {
                let checks = (progress.sessions[lesson.id] ?? [:]).values.map(\.at)
                let talks = progress.conversations.values.filter { $0.lessonId == lesson.id }.map(\.updatedAt)
                // The book says it's a study session
                items.append((
                    Quick(icon: "lucide.book-open", title: lesson.title, detail: nil, to: "\(Routes.WebPage.coaching.path)/\(lesson.id)"),
                    max(0, (checks + talks).max() ?? 0)
                ))
            }
        }
        return items.stableSorted { $0.at > $1.at }.first?.quick
    }

    /// The titles of the two Quick rows that pick up what was started.
    nonisolated static let JUMP_BACK = "Jump back in"
    nonisolated static let RESUME_MOCK = "Resume your mock"

    /// Quick actions' first two rows (Home.tsx `QuickActions`): back into what's unfinished (or the
    /// starred questions, or a topic to drill, before anything's started), and a mock interview
    /// (the one in progress, if any). The resume row comes from the AI's pick (`resumeSteps`).
    nonisolated static func quickActions(_ progress: Progress.State, role: String, in catalog: Catalog) -> [Quick] {
        let starred = DrillOrder.drillSetQuestions(role, .starred, starred: progress.starred, in: catalog)
        let first: Quick
        if let recent = lastUnfinished(progress, role: role, in: catalog) {
            first = Quick(
                icon: recent.icon, title: JUMP_BACK,
                detail: recent.detail.map { "\(recent.title) · \($0)" } ?? recent.title, to: recent.to
            )
        } else if let top = starred.first {
            first = Quick(
                icon: "lucide.star", title: "Drill starred",
                detail: "\(starred.count) \(starred.count == 1 ? "question" : "questions")",
                to: DrillOrder.drillSetUrl(.starred, top.number, from: ReadyPath.HOME)
            )
        } else {
            first = Quick(icon: "lucide.target", title: "Drill a topic", detail: nil, to: Routes.WebPage.questionBank.path)
        }
        let mock: Quick
        if let ongoing = Progress.mocksByDate(progress).first(where: { !$0.done }) {
            mock = Quick(
                icon: "lucide.users-round", title: RESUME_MOCK, detail: Progress.mockTitle(ongoing),
                to: "\(Routes.WebPage.mockInterviews.path)/\(ongoing.id)"
            )
        } else {
            mock = Quick(icon: "lucide.users-round", title: "Start a mock", detail: nil, to: "\(Routes.WebPage.mockInterviews.path)/new")
        }
        return [first, mock]
    }

    /// Home's resume row (src/data/resumeSteps.ts): where the resume could go next, best first, for
    /// the AI to pick from (its own cache, `RESUME_LIST`). Jobs being applied to first (the soonest
    /// to close first), then banks followed, then the interview's bank, one per bank, and always,
    /// last, raising the resume's score.
    nonisolated static let RESUME_LIST = "resume"

    nonisolated static func resumeSteps(
        _ apps: [JobApplication], goals: GoalsStore.Goals, to: String = Routes.WebPage.resumeBuilder.path,
        today: String = Activity.dayKey(Progress.now())
    ) -> [NextStep.Step] {
        let applying: Set<ApplicationStage> = [.interested, .applied, .onlineTest, .caseStudy, .hirevue, .phone, .video, .interview, .superday]
        func short(_ date: String) -> String { UpcomingRules.day(date) }
        func closes(_ a: JobApplication) -> String {
            a.closes.flatMap { $0 >= today ? " · closes \(short($0))" : nil } ?? ""
        }
        func soonest(_ a: JobApplication, _ b: JobApplication) -> Bool {
            let x = a.closes.flatMap { $0 >= today ? $0 : nil } ?? "9999"
            let y = b.closes.flatMap { $0 >= today ? $0 : nil } ?? "9999"
            return x < y
        }
        func tailor(_ firm: String, _ detail: String) -> NextStep.Step {
            NextStep.Step(
                id: "resume:\(UpcomingRules.firmKey(firm))", title: "Tailor your resume for \(firm)", detail: detail,
                action: NextStep.Action(label: "Tailor", to: to)
            )
        }
        let program = { (a: JobApplication) in a.role.isEmpty ? a.program.label : a.role }
        let doing = apps.filter { applying.contains($0.stage) }.stableSorted(by: soonest)
            .map { tailor($0.firm, $0.stage.label + closes($0)) }
        let followed = apps.filter { $0.starred && !applying.contains($0.stage) }.stableSorted(by: soonest)
            .map { tailor($0.firm, program($0) + closes($0)) }
        let interview = goals.bank.isEmpty ? [] : [
            tailor(goals.bank, goals.interviewDate.map { "Your interview, \(short($0))" } ?? "Your interview"),
        ]
        var seen = Set<String>()
        let steps = (doing + followed + interview).filter { seen.insert($0.id).inserted }
        return Array(steps.prefix(8)) + [
            NextStep.Step(
                id: "resume:score", title: "Improve your resume score", detail: "Scored out of 100 in Resume Builder",
                action: NextStep.Action(label: "Improve", to: to)
            ),
        ]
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

    /// Achievements on Home (Achievements.tsx `AchievementsCard`): the latest three earned (before
    /// any, the first three to earn, greyed), the count badge nearest to earned once one is started,
    /// else the next first to earn.
    nonisolated static func achievementsCard(_ badges: [Badges.Status]) -> (shown: [Badges.Status], next: (badge: Badges.Status, part: Double)?, first: Badges.Status?) {
        let earned = badges.filter(\.earned)
        let latest = Array(earned.stableSorted { ($0.at ?? 0) > ($1.at ?? 0) }.prefix(3))
        let firsts = badges.filter { $0.kind == .first && !$0.earned }
        let next = badges
            .compactMap { b -> (badge: Badges.Status, part: Double)? in
                guard !b.earned, let have = b.have, have > 0, let need = b.need, need > 0 else { return nil }
                return (b, Double(have) / Double(need))
            }
            .stableSorted { $0.part > $1.part }
            .first
        return (latest.isEmpty ? Array(firsts.prefix(3)) : latest, next, next == nil ? firsts.first : nil)
    }

    /// "Earned Oct 17", "Earned", "3 of 10" or "Not yet".
    nonisolated static func badgeStatus(_ b: Badges.Status) -> String {
        if b.earned { return b.at.map { "Earned \(ScoreTrendRules.date($0, calendar: ScoreTrendRules.calendar))" } ?? "Earned" }
        if let need = b.need { return "\(min(b.have ?? 0, need)) of \(need)" }
        return "Not yet"
    }

    /// The toast: one badge by name, several by count (BadgeWatcher.tsx:23-29).
    nonisolated static func toast(_ won: [Badges.Status]) -> String {
        won.count == 1 ? "Achievement earned: \(won[0].name)" : "\(won.count) achievements earned"
    }
}
