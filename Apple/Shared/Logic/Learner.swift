import Foundation

/// JSON whose keys stay in the order they were written, as `JSON.stringify` keeps a JavaScript
/// object's. The student model is built, trimmed and hashed (the Next step cache keys on its text)
/// in the web's exact order, which a `[String: Any]` or `Encodable` struct would not keep.
indirect enum OrderedJSON: Hashable, Sendable, Encodable {
    struct Entry: Hashable, Sendable {
        var key: String
        var value: OrderedJSON
    }

    case null
    case bool(Bool)
    case int(Int)
    case string(String)
    case array([OrderedJSON])
    case object([Entry])

    /// An object from pairs in order.
    static func obj(_ pairs: KeyValuePairs<String, OrderedJSON>) -> OrderedJSON {
        .object(pairs.map { Entry(key: $0.key, value: $0.value) })
    }

    /// A string, or null.
    static func optional(_ s: String?) -> OrderedJSON { s.map { .string($0) } ?? .null }
    /// A number, or null.
    static func optional(_ n: Int?) -> OrderedJSON { n.map { .int($0) } ?? .null }

    /// An object's value for a key; assigning replaces it in place (a spread then a later key of the
    /// same name keeps the first position) or appends, and nil removes it (`delete`).
    subscript(key: String) -> OrderedJSON? {
        get {
            guard case .object(let entries) = self else { return nil }
            return entries.first { $0.key == key }?.value
        }
        set {
            guard case .object(var entries) = self else { return }
            if let i = entries.firstIndex(where: { $0.key == key }) {
                if let newValue { entries[i].value = newValue } else { entries.remove(at: i) }
            } else if let newValue {
                entries.append(Entry(key: key, value: newValue))
            }
            self = .object(entries)
        }
    }

    /// The array's items, when it is one.
    var items: [OrderedJSON]? {
        if case .array(let items) = self { items } else { nil }
    }

    /// `JSON.stringify(self)`.
    var text: String {
        var out = ""
        write(to: &out)
        return out
    }

    /// `JSON.stringify(self).length`: UTF-16 code units, as JavaScript counts.
    var length: Int { text.utf16.count }

    private func write(to out: inout String) {
        switch self {
        case .null: out += "null"
        case .bool(let b): out += b ? "true" : "false"
        case .int(let n): out += String(n)
        case .string(let s): Self.quote(s, to: &out)
        case .array(let items):
            out += "["
            for (i, item) in items.enumerated() {
                if i > 0 { out += "," }
                item.write(to: &out)
            }
            out += "]"
        case .object(let entries):
            out += "{"
            for (i, entry) in entries.enumerated() {
                if i > 0 { out += "," }
                Self.quote(entry.key, to: &out)
                out += ":"
                entry.value.write(to: &out)
            }
            out += "}"
        }
    }

    /// A JSON string as JavaScript writes it: only `"`, `\` and control characters are escaped.
    private static func quote(_ s: String, to out: inout String) {
        out += "\""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case _ where scalar.value < 0x20:
                out += "\\u" + String(repeating: "0", count: 4 - String(scalar.value, radix: 16).count) + String(scalar.value, radix: 16)
            default: out.unicodeScalars.append(scalar)
            }
        }
        out += "\""
    }

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ key: String) { stringValue = key }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    func encode(to encoder: any Encoder) throws {
        switch self {
        case .null:
            var c = encoder.singleValueContainer()
            try c.encodeNil()
        case .bool(let b):
            var c = encoder.singleValueContainer()
            try c.encode(b)
        case .int(let n):
            var c = encoder.singleValueContainer()
            try c.encode(n)
        case .string(let s):
            var c = encoder.singleValueContainer()
            try c.encode(s)
        case .array(let items):
            var c = encoder.unkeyedContainer()
            for item in items { try c.encode(item) }
        case .object(let entries):
            var c = encoder.container(keyedBy: Key.self)
            for entry in entries { try c.encode(entry.value, forKey: Key(entry.key)) }
        }
    }
}

/// The student model (src/data/learner.ts): the one compact picture of the student that every AI
/// turn gets, so replies are tailored to them (the next step, the study tutor, the drill coach, the
/// mock interviewer and the week planner; server/learner.ts puts it in their prompts). Built from
/// saved progress at send time and never stored: there are no accounts, and the device is the only
/// copy. It carries bands (Shaky, Almost There, Nailed It), counts and dates, never 0-10 scores, and
/// nothing that names the student.
///
/// A pure function of its inputs, with the web's JSON shape and key order (`OrderedJSON`). The
/// web's `withLearner` reads the saved role, progress and goals; callers here pass them in.
enum Learner {
    /// The JSON stays under this many characters for any student: the lists shrink to fit.
    static let MAX_MODEL = 6000
    private static let DAY: Double = 86_400_000

    private static let LOGGED: [Progress.ActivityType: String] = [
        .star: "starred",
        .unstar: "unstarred",
        .mastered: "marked Mastered",
        .weak: "marked Weak",
        .untag: "cleared the tag on",
        .note: "wrote a note on",
        .reveal: "read the answer to",
        .setAdd: "added to a set",
        .setRemove: "removed from a set",
        .setDelete: "deleted a set",
        .mineDelete: "deleted their own question",
    ]

    /// Whole days back, never negative (a clock change can date something slightly ahead).
    private static func ago(_ at: Double, _ now: Double) -> Int {
        Int(max(0, ((now - at) / DAY).rounded(.down)))
    }

    /// The mean of scores as a band label, or nil without any (`average`).
    private static func average(_ scores: [Double]) -> String? {
        scores.isEmpty ? nil : QuestionMeta.bandLabel(scores.reduce(0, +) / Double(scores.count))
    }

    /// `chapterOf({ id })`: the topic of the section an id (minus its trailing `-<digits>`) names.
    private static func topicOf(_ id: String, _ sectionTopic: [String: String]) -> String? {
        var section = Substring(id)
        if let dash = id.lastIndex(of: "-") {
            let tail = id[id.index(after: dash)...]
            if !tail.isEmpty && tail.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }) { section = id[..<dash] }
        }
        return sectionTopic[String(section)]
    }

    /// The things done, newest first: drills with how they went, study, mocks and the logged actions.
    /// The web reads its keyed records in insertion order; here they are read in id order, the order
    /// the parity goldens write them in.
    private static func recent(_ progress: Progress.State, _ now: Double, in catalog: Catalog) -> OrderedJSON {
        let sectionTopic = Dictionary(
            catalog.chapters.flatMap { c in c.sections.map { ($0.id, c.name) } },
            uniquingKeysWith: { first, _ in first }
        )
        func number(_ id: String) -> String {
            (catalog.question(id: id) ?? progress.mine[id].map(Progress.asQuestion))?.number ?? id
        }
        var events: [(at: Double, did: String)] = []
        for (id, r) in progress.drills.sorted(by: { $0.key < $1.key }) {
            for a in r.attempts ?? [] {
                var one = r
                one.attempts = [a]
                let went = a.points.isEmpty ? "" : ", went \(QuestionMeta.bandLabel(Progress.lastScore(one).map(Double.init)))"
                events.append((a.at, "answered \(number(id)) (\(topicOf(id, sectionTopic) ?? "own question"))\(went)"))
            }
        }
        for (lessonId, concepts) in progress.sessions.sorted(by: { $0.key < $1.key }) {
            let title = Sessions.findLesson(lessonId, in: catalog)?.lesson.title ?? lessonId
            for (_, c) in concepts.sorted(by: { $0.key < $1.key }) {
                events.append((c.at, "studied \(title): \(c.status.rawValue)"))
            }
        }
        for m in progress.mocks.values.sorted(by: { $0.id < $1.id }) {
            events.append((m.updatedAt, "\(m.done ? "finished" : "left unfinished") a mock interview (\(Progress.mockTitle(m)))"))
        }
        for e in progress.log {
            events.append((e.at, Utils.trim("\(LOGGED[e.type] ?? "") \(e.type == .setDelete ? "" : number(e.id))")))
        }
        return .array(
            events.stableSorted { $0.at > $1.at }.prefix(15).map {
                .obj(["daysAgo": .int(ago($0.at, now)), "did": .string($0.did)])
            }
        )
    }

    /// Study sessions worked on, from the saved marks and conversations: done once every concept is
    /// understood, otherwise in progress; the latest first.
    private static func study(_ progress: Progress.State, in catalog: Catalog) -> (completed: Int, inProgress: [String]) {
        var touched = progress.sessions.keys.sorted()
        for c in progress.conversations.values.sorted(by: { $0.id < $1.id }) where !touched.contains(c.lessonId) {
            touched.append(c.lessonId)
        }
        let sessions = touched.compactMap { id -> (title: String, done: Bool, last: Double)? in
            guard let lesson = Sessions.findLesson(id, in: catalog)?.lesson else { return nil }
            let marks = progress.sessions[id] ?? [:]
            let items = Syllabus.syllabusFor(id, in: catalog)
            let done = !items.isEmpty && items.allSatisfy { marks[$0.id]?.status == .understood }
            let last = max(
                0, marks.values.map(\.at).max() ?? 0,
                Progress.conversationsFor(progress, id).map(\.updatedAt).max() ?? 0
            )
            return (lesson.title, done, last)
        }
        return (
            sessions.filter(\.done).count,
            sessions.filter { !$0.done }.stableSorted { $0.last > $1.last }.map(\.title)
        )
    }

    /// `learnerModel(role, progress, goals, now)`.
    static func learnerModel(
        role: String,
        progress: Progress.State,
        goals: GoalsStore.Goals,
        now: Double = Progress.now(),
        in catalog: Catalog
    ) -> OrderedJSON {
        let drills = progress.drills
        let r = Readiness.readiness(role, progress, in: catalog)
        let path = ReadyPath.stages(r, drills)
        let bands = drills.values.map { Progress.scoreBandOf($0) }
        let week = Activity.practiceStats(progress, 7, now: now)
        let run = Activity.streaks(Activity.practiceDays(progress), now: now)
        let sessions = study(progress, in: catalog)
        let lessons = Set(Focus.CONCEPTS(in: catalog).values.flatMap(\.lessons))
        let understood = Focus.conceptsUnderstood(Array(lessons), drills, progress.sessions, in: catalog)
        let plan = Plan.planApplies(progress.plan, role, goals.interviewDate, now: now) ? progress.plan : nil
        let at = plan.map { Plan.planWeek($0, now: now) } ?? 0
        let items = plan.map { Plan.weekItems($0, at, progress, in: catalog) } ?? []
        let test = progress.placement?.role == role ? progress.placement : nil
        let finished = Progress.mocksByDate(progress).filter(\.done)
        let weak = Focus.focusAreas(drills, [:], progress.sessions, in: catalog).concepts.prefix(10)

        var model: OrderedJSON = .object([])
        func put(_ key: String, _ value: OrderedJSON) { model[key] = value }
        put("role", .string(role))
        put("today", .string(Activity.dayKey(now)))
        put("interviewDate", .optional(goals.interviewDate))
        put("daysToInterview", .optional(goals.interviewDate.flatMap { $0.isEmpty ? nil : GoalsStore.daysUntil($0, now) }))
        if !goals.bank.isEmpty { put("bank", .string(goals.bank)) }
        put("weeklyGoal", .int(goals.weeklyGoal))
        put("practicedThisWeek", .int(Activity.practiceThisWeek(progress, now: now)))
        put("questions", .obj([
            "drilled": .int(bands.filter { $0 != .none }.count),
            "attempts": .int(drills.values.reduce(0) { $0 + ($1.attempts?.count ?? 0) }),
            "shaky": .int(bands.filter { $0 == .shaky }.count),
            "almostThere": .int(bands.filter { $0 == .almost }.count),
            "nailedIt": .int(bands.filter { $0 == .nailed }.count),
            // The role's always- and often-asked technical questions: how many are drilled.
            "prepDrilled": .int(r.technical.practiced),
            "prepTotal": .int(r.technical.total),
        ]))
        put("level", .string(r.technical.level.rawValue))
        put("average", .optional(r.technical.strength.map { QuestionMeta.bandLabel($0) }))
        put("ready", .bool(r.ready))
        put("path", .obj([
            "current": .optional(ReadyPath.currentStage(path)?.name),
            "stages": .array(path.map { .obj(["name": .string($0.name), "done": .bool($0.done), "status": .string($0.status)]) }),
        ]))
        put("topics", .array(r.card.topics.map { t in
            var entry: [OrderedJSON.Entry] = [
                .init(key: "topic", value: .string(t.topic)),
                .init(key: "level", value: .string(t.practiced > 0 ? t.level.rawValue : "not tested")),
                .init(key: "drilled", value: .int(t.practiced)),
                .init(key: "of", value: .int(t.total)),
            ]
            // Only the bands that have questions, to keep it short.
            for (key, n) in [("shaky", t.low.count), ("almostThere", t.mid.count), ("nailedIt", t.practiced - t.low.count - t.mid.count)] where n > 0 {
                entry.append(.init(key: key, value: .int(n)))
            }
            return .object(entry)
        }))
        put("weakConcepts", .array(weak.map { .obj(["concept": .string($0.concept.title), "missedIn": .int($0.missedIn.count)]) }))
        put("conceptsUnderstood", .string("\(understood.understood) of \(understood.total)"))
        put("study", .obj(["completed": .int(sessions.completed), "inProgress": .array(sessions.inProgress.prefix(5).map { .string($0) })]))
        put("mocks", .obj([
            "finished": .int(finished.count),
            "passed": .object(Behavioral.MOCKS.map { .init(key: $0.rawValue, value: .bool(r.mocks[$0]?.passed ?? false)) }),
            "latest": .array(finished.prefix(3).map { m in
                .obj([
                    "title": .string(Progress.mockTitle(m)),
                    "average": .optional(average(m.rounds.flatMap { $0.answers.map(\.score) })),
                    "daysAgo": .int(ago(m.updatedAt, now)),
                ])
            }),
        ]))
        put("streak", .obj(["current": .int(run.current), "longest": .int(run.longest)]))
        put("daysSinceLastPractice", .optional(week.sinceLast.map { Int(max(0, $0)) }))
        put("last7Days", .obj([
            "answered": .int(week.answered), "conceptsStudied": .int(week.concepts), "activeDays": .int(week.activeDays),
        ]))
        put("studyPlan", plan.map { plan in
            .obj([
                "week": .string("\(at + 1) of \(plan.weeks.count)"),
                "focus": .string(plan.weeks[at].focus),
                "thisWeek": .string("\(items.filter(\.done).count) of \(items.count) done"),
            ])
        } ?? .null)
        put("placementTest", .string(test == nil ? "not taken" : (test?.finishedAt ?? 0) != 0 ? "finished" : "in progress"))
        if let test, (test.finishedAt ?? 0) != 0 {
            put("placementTopics", .array(Placement.testTopics(Placement.testItems(test, drills, in: catalog)).map {
                .obj(["topic": .string($0.topic), "right": .int($0.right), "partly": .int($0.partly), "wrong": .int($0.wrong)])
            }))
        }
        put("recent", recent(progress, now, in: catalog))

        // Lists shrink together until it fits, so every fact keeps at least its first entries.
        var keep = 15
        while keep > 0 && model.length > MAX_MODEL {
            trim(&model, "recent", keep)
            trim(&model, "weakConcepts", keep)
            if var mocks = model["mocks"] { trim(&mocks, "latest", keep); model["mocks"] = mocks }
            if var study = model["study"] { trim(&study, "inProgress", keep); model["study"] = study }
            trim(&model, "placementTopics", keep)
            keep -= 1
        }
        return model
    }

    /// The model of the student as they are now, for an AI call to carry (the web's `withLearner`,
    /// which reads the saved role, progress and goals when the request leaves). nil when the
    /// catalog can't load: the request goes without it.
    @MainActor static func current(
        progress: ProgressStore = .shared, roles: RoleStore = .shared, goals: GoalsStore = .shared
    ) async -> OrderedJSON? {
        guard let catalog = try? await ContentStore.shared.content() else { return nil }
        return learnerModel(role: roles.role, progress: progress.state, goals: goals.goals, in: catalog)
    }

    /// `object[key] = object[key].slice(0, count)`, for a list that is there.
    static func trim(_ object: inout OrderedJSON, _ key: String, _ count: Int) {
        if let items = object[key]?.items { object[key] = .array(Array(items.prefix(count))) }
    }

    // MARK: The contract as the server accepts it (src/data/learnerSchema.ts)

    static let MAX_LEARNER_CHARS = 8000
    private static let MAX_DEPTH = 5

    /// JSON data only within the depth limit: nothing that could carry a function, a cycle or a
    /// prototype trick.
    private static func plain(_ x: OrderedJSON, _ depth: Int) -> Bool {
        switch x {
        case .null, .bool, .int, .string: true
        case .array(let items): depth <= MAX_DEPTH && items.allSatisfy { plain($0, depth + 1) }
        case .object(let entries): depth <= MAX_DEPTH && entries.allSatisfy { plain($0.value, depth + 1) }
        }
    }

    /// `checkLearner`: the student model, if it is a plain JSON object of at most 8,000 characters,
    /// nested at most 5 deep; otherwise nil.
    static func check(_ x: OrderedJSON) -> OrderedJSON? {
        guard case .object = x, plain(x, 1) else { return nil }
        return x.length <= MAX_LEARNER_CHARS ? x : nil
    }
}
