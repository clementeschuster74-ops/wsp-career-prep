import Foundation

/// src/lib/coachContext.ts (C-45). What the AI Coach knows about the student, sent with each Coach
/// chat request (the Chat reads it for every turn; `CoachAPI` sends it as `studentContext`) so
/// "quiz a weak area" or "build a prep plan" starts from their real data: Progress's facts
/// (`NextStep.learnerSummary`: goals, level, topics in the role's priority order, recent practice),
/// plus their name and bank, the study plan's current week, and the questions behind their weak
/// spots, each with its number and wording so the Coach can ask it. Only what is saved; empty lists
/// mean nothing yet. JSON, at most `MAX_CONTEXT` UTF-16 units (JavaScript's `length`).
///
/// No view: nothing here is laid out, on iPhone or elsewhere.
///
/// The text is the web's `JSON.stringify` output byte for byte: keys in the web's order, no spaces,
/// the web's string escapes and number forms. One difference the platform forces: the web walks
/// keyed records (marks, stars, drills) in the order their keys were first saved, which a Swift
/// dictionary doesn't keep, so they are walked in id order, as `Focus` walks drills.
enum CoachContext {
    static let MAX_CONTEXT = 3000

    /// `coachContext(now)`: the web reads its module stores; here the caller hands over the same
    /// values (ProgressStore, GoalsStore, LearnerStore, RoleStore).
    static func coachContext(
        progress: Progress.State,
        goals: GoalsStore.Goals,
        learner: LearnerStore.Learner,
        role: String,
        depth: String,
        now: Double = Progress.now(),
        in catalog: Catalog
    ) -> String {
        let drills = progress.drills
        let score = { (id: String) in Progress.lastScore(drills[id]) }
        let card = Readiness.reportCard(role, depth, drills, in: catalog)
        let concepts = Focus.focusAreas(drills, [:], progress.sessions, in: catalog).concepts
        // Weak concepts by the session that teaches them, as Progress passes them (WeakLessons),
        // keeping concepts no session teaches under "" as the web does here.
        var weakLessons: [WeakLessons.Entry] = []
        for c in concepts {
            let lesson = c.concept.lessons.first ?? ""
            if let i = weakLessons.firstIndex(where: { $0.lesson == lesson }) {
                weakLessons[i] = WeakLessons.Entry(lesson: lesson, concepts: weakLessons[i].concepts + [c.concept.title])
            } else {
                weakLessons.append(WeakLessons.Entry(lesson: lesson, concepts: [c.concept.title]))
            }
        }
        let tagged = { (tag: QuestionMeta.Tag) in progress.tags.keys.filter { progress.tags[$0] == tag }.sorted() }
        let weak = tagged(.weak)
        let weakSet = Set(weak)
        // `questionsByIds`: bank questions, else the student's own; ids that are neither drop out.
        let questions = { (ids: [String]) in
            ids.compactMap { catalog.question(id: $0) ?? progress.mine[$0].map(Progress.asQuestion) }
        }
        let plan = Plan.planApplies(progress.plan, role, goals.interviewDate, now: now) ? progress.plan : nil

        var studyPlan = JSON.null
        if let plan {
            let week = Plan.planWeek(plan, now: now)
            let items = Plan.weekItems(plan, week, progress, in: catalog).map { i -> JSON in
                let value = i.kind == .session ? (Sessions.findLesson(i.id, in: catalog)?.lesson.title ?? i.id) : i.id
                let item: [(String, JSON)] = [(i.kind.rawValue, .string(value)), ("done", .bool(i.done))]
                return .object(item)
            }
            let focus: JSON = plan.weeks.indices.contains(week) ? .string(plan.weeks[week].focus) : .null
            let planFields: [(String, JSON)] = [
                ("week", .string("\(week + 1) of \(plan.weeks.count)")), ("focus", focus), ("thisWeek", .array(items)),
            ]
            studyPlan = .object(planFields)
        }

        let summary = Progress.raw(
            NextStep.learnerSummary(card, progress, role, goals, weakLessons, now: now, in: catalog)
        )
        var fields: [(String, JSON)] = [
            ("name", learner.name.isEmpty ? .null : .string(learner.name)),
            ("bank", goals.bank.isEmpty ? .null : .string(goals.bank)),
        ]
        for key in SUMMARY_KEYS {
            let value = summary[key]
            switch key {
            case "last7Days": fields.append((key, pick(value, ["answered", "conceptsStudied", "activeDays"])))
            case "topics": fields.append((key, .array((value?.arrayValue ?? []).map { pick($0, ["topic", "level", "practiced", "average"]) })))
            case "recent": fields.append((key, .array((value?.arrayValue ?? []).map { pick($0, ["daysAgo", "did"]) })))
            default: fields.append((key, json(value)))
            }
        }
        let markedWeak: [JSON] = questions(weak).map { asked($0, score($0.id), in: catalog) }
        let weakConcepts: [JSON] = concepts.map { c -> JSON in
            let missedIn: [JSON] = c.missedIn.map { .string($0.number) }
            return .object([("concept", .string(c.concept.title)), ("topic", .string(c.concept.topic)), ("missedIn", .array(missedIn))])
        }
        let lowest: [Question] = questions(drills.keys.sorted())
            .filter { !weakSet.contains($0.id) && (score($0.id) ?? 10) < 8 }
            .stableSorted { (score($0.id) ?? 0) < (score($1.id) ?? 0) }
        // Always-asked questions for this role not practiced yet, two per topic, by priority.
        let notPracticed: [Question] = card.topics.flatMap { t in
            t.untested.filter { Relevance.askTierOf(role, $0, in: catalog) == .always }.prefix(2)
        }
        let starred: [JSON] = questions(progress.starred.keys.sorted()).map { .string($0.number) }
        let mastered: [JSON] = questions(tagged(.mastered)).map { .string($0.number) }
        fields.append(("studyPlan", studyPlan))
        fields.append(("markedWeak", .array(markedWeak)))
        fields.append(("weakConcepts", .array(weakConcepts)))
        fields.append(("lowestScores", .array(lowest.map { asked($0, score($0.id), in: catalog) })))
        fields.append(("notPracticedYet", .array(notPracticed.map { asked($0, nil, in: catalog) })))
        fields.append(("starred", .array(starred)))
        fields.append(("mastered", .array(mastered)))

        // Lists shrink together until it fits, so every fact keeps at least its first entries.
        for max in stride(from: 8, through: 1, by: -1) {
            let shrunk = fields.map { field -> (String, JSON) in
                guard LISTS.contains(field.0), case .array(let a) = field.1 else { return field }
                return (field.0, .array(Array(a.prefix(max))))
            }
            var text = ""
            write(.object(shrunk), into: &text)
            if text.utf16.count <= MAX_CONTEXT || max == 1 { return Progress.slice(text, MAX_CONTEXT) }
        }
        return ""
    }

    /// The lists that shrink, as the web names them.
    static let LISTS: Set<String> = [
        "recent", "notPracticedYet", "lowestScores", "markedWeak", "weakConcepts", "starred", "mastered",
    ]

    /// `learnerSummary`'s keys, in the order the web writes them.
    static let SUMMARY_KEYS = [
        "role", "today", "interviewDate", "daysToInterview", "weeklyGoal", "practicedThisWeek", "last7Days",
        "streakDays", "daysSinceLastPractice", "level", "listPracticed", "averageScore", "topics",
        "weakSpots", "placementTest", "recent",
    ]

    /// A question as the Coach can ask it: number, topic, wording (cut to 90 characters) and, when
    /// it has one, its latest score.
    private static func asked(_ x: Question, _ score: Int?, in catalog: Catalog) -> JSON {
        var f: [(String, JSON)] = [
            ("number", .string(x.number)),
            ("topic", .string(catalog.topic(of: x) ?? "own question")),
            ("question", .string(x.q.utf16.count > 90 ? Progress.slice(x.q, 89) + "…" : x.q)),
        ]
        if let score { f.append(("lastScore", .number(Double(score)))) }
        return .object(f)
    }

    // MARK: JSON in the web's key order

    /// A JSON value whose objects keep their keys' order, as JavaScript objects do.
    private indirect enum JSON: Sendable {
        case null
        case bool(Bool)
        case number(Double)
        case string(String)
        case array([JSON])
        case object([(String, JSON)])
    }

    /// An object with these keys in this order; a key the value doesn't hold is `null` (Swift's
    /// encoder leaves out nil, where the web writes `null`).
    private static func pick(_ raw: Progress.Raw?, _ keys: [String]) -> JSON {
        .object(keys.map { ($0, json(raw?[$0])) })
    }

    private static func json(_ raw: Progress.Raw?) -> JSON {
        switch raw {
        case nil, .null?: .null
        case .bool(let b)?: .bool(b)
        case .number(let n)?: .number(n)
        case .string(let s)?: .string(s)
        case .array(let a)?: .array(a.map { json($0) })
        case .object(let o)?: .object(o.keys.sorted().map { ($0, json(o[$0])) })
        }
    }

    /// `JSON.stringify`: no spaces; `"`, `\` and control characters escaped as the web does.
    private static func write(_ value: JSON, into s: inout String) {
        switch value {
        case .null: s += "null"
        case .bool(let b): s += b ? "true" : "false"
        case .number(let n): s += number(n)
        case .string(let text): string(text, into: &s)
        case .array(let a):
            s += "["
            for (i, x) in a.enumerated() {
                if i > 0 { s += "," }
                write(x, into: &s)
            }
            s += "]"
        case .object(let fields):
            s += "{"
            for (i, (key, x)) in fields.enumerated() {
                if i > 0 { s += "," }
                string(key, into: &s)
                s += ":"
                write(x, into: &s)
            }
            s += "}"
        }
    }

    /// A number as JavaScript prints it: whole numbers without a fraction, non-finite as `null`.
    private static func number(_ n: Double) -> String {
        guard n.isFinite else { return "null" }
        if n == n.rounded(.towardZero) && abs(n) < 1e15 { return String(Int64(n)) }
        return "\(n)"
    }

    private static func string(_ text: String, into s: inout String) {
        s += "\""
        for u in text.unicodeScalars {
            switch u {
            case "\"": s += "\\\""
            case "\\": s += "\\\\"
            case "\u{8}": s += "\\b"
            case "\u{C}": s += "\\f"
            case "\n": s += "\\n"
            case "\r": s += "\\r"
            case "\t": s += "\\t"
            case _ where u.value < 0x20:
                let hex = String(u.value, radix: 16)
                s += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
            default: s.unicodeScalars.append(u)
            }
        }
        s += "\""
    }
}
