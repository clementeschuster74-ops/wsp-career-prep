import Foundation

/// The named sets a drill can walk (src/lib/routes.ts `DrillSet`), in the web's address as
/// `set=<kind>[:<topic slug>[:<lesson id>]]`:
///   core:accounting    a category's always-asked questions    depth:ma   its often-asked ones
///   redo:valuation     its Shaky questions in the prep        starred    every starred question
///   lesson:lbo:lbo-1   one topic's (study session's) prep questions     extra:lbo:lbo-1  its rarely asked
///   story, stories     Home's Your Story and Behavioral Stories
/// A topic is a `Chapter.name`; a lesson is a study session's id.
enum DrillSet: Hashable, Sendable {
    case core(topic: String)
    case depth(topic: String)
    case redo(topic: String)
    case lesson(topic: String, lesson: String)
    case extra(topic: String, lesson: String)
    case starred
    case story
    case stories

    /// The kind's name in the address.
    var kind: String {
        switch self {
        case .core: "core"
        case .depth: "depth"
        case .redo: "redo"
        case .lesson: "lesson"
        case .extra: "extra"
        case .starred: "starred"
        case .story: "story"
        case .stories: "stories"
        }
    }

    /// The set's category, when it names one.
    var topic: String? {
        switch self {
        case .core(let t), .depth(let t), .redo(let t), .lesson(let t, _), .extra(let t, _): t
        case .starred, .story, .stories: nil
        }
    }

    /// `drillSetParam`: the `set=` value.
    var param: String {
        switch self {
        case .core(let t), .depth(let t), .redo(let t): "\(kind):\(Routes.topicSlug(t) ?? t)"
        case .lesson(let t, let l), .extra(let t, let l): "\(kind):\(Routes.topicSlug(t) ?? t):\(l)"
        case .starred, .story, .stories: kind
        }
    }

    /// `parseDrillSet`: nil for anything that isn't a set.
    static func parse(_ raw: String?) -> DrillSet? {
        let parts = (raw ?? "").components(separatedBy: ":")
        let kind = parts[0]
        let slug = parts.count > 1 ? parts[1] : nil
        let lesson = parts.count > 2 && !parts[2].isEmpty ? parts[2] : nil
        switch kind {
        case "starred", "story", "stories":
            guard slug == nil || slug == "" else { return nil }
            return kind == "starred" ? .starred : kind == "story" ? .story : .stories
        case "core", "depth", "redo", "lesson", "extra":
            guard let topic = Routes.topicFromSlug(slug), topic != "all" else { return nil }
            if kind == "lesson" || kind == "extra" {
                guard let lesson else { return nil }
                return kind == "lesson" ? .lesson(topic: topic, lesson: lesson) : .extra(topic: topic, lesson: lesson)
            }
            guard lesson == nil else { return nil }
            return kind == "core" ? .core(topic: topic) : kind == "depth" ? .depth(topic: topic) : .redo(topic: topic)
        default:
            return nil
        }
    }
}

/// Where a sealed drill opens: its set, the question it starts at, and the page it was opened from
/// (`from`, a web path), where Back and the end of the set return.
struct DrillLink: Hashable, Sendable {
    var set: DrillSet
    var number: String
    var from: String

    /// The web's address for it (`drillSetUrl`).
    var url: String { DrillOrder.drillSetUrl(set, number, from: from) }
}

/// What drills drill (src/data/drillOrder.ts). A category's main drills are its two sets, Core (its
/// always-asked questions) and Depth (its often-asked), the same as Home's path stages: a topic is
/// the size of a study session, mostly a question or two, too few to drill on its own, so a topic's
/// drill is second to its study session. Shared by the Drills tab, Home, Jump Back In and the
/// sidebar's History, so they all agree on what's next. Every drill is a sealed set (`DrillSet`)
/// opened from `from`, where Back and the end of the set return.
enum DrillOrder {
    /// The Drills tab, where a drill started without a `from` returns.
    static let DRILLS_URL = "\(Routes.WebPage.questionBank.path)?list=drills"

    /// A set's drill, at `number`, opened from `from` (`drillSetUrl`).
    static func drillSetUrl(_ set: DrillSet, _ number: String, from: String = DRILLS_URL) -> String {
        "\(Routes.WebPage.questionBank.path)/\(number)?"
            + Routes.encode([("set", set.param), ("from", from), ("drill", "1")])
    }

    private static func byNumber(_ a: Question, _ b: Question) -> Bool {
        a.number.compare(b.number, options: .numeric) == .orderedAscending
    }

    private static func rank(_ role: String, _ x: Question, in catalog: Catalog) -> Int {
        Relevance.TIER_RANK[Relevance.tierOf(role, x, in: catalog)] ?? 3
    }

    /// A drill's questions go always asked first, then often, each by number.
    private static func drillOrder(_ role: String, in catalog: Catalog) -> (Question, Question) -> Bool {
        { a, b in
            let (ra, rb) = (rank(role, a, in: catalog), rank(role, b, in: catalog))
            return ra != rb ? ra < rb : byNumber(a, b)
        }
    }

    /// A topic's drill: its questions in the student's prep (always and often asked).
    static func drillQuestions(_ role: String, _ topic: String, _ lessonId: String, in catalog: Catalog) -> [Question] {
        (catalog.topicQuestions[topic] ?? [])
            .filter { $0.lesson == lessonId && Relevance.inPrep(role, $0, in: catalog) }
            .stableSorted(by: drillOrder(role, in: catalog))
    }

    static func drillUrl(_ topic: String, _ lessonId: String, _ number: String, from: String = DRILLS_URL) -> String {
        drillSetUrl(.lesson(topic: topic, lesson: lessonId), number, from: from)
    }

    /// A topic's extra practice: its rarely asked questions, by number. Never part of the prep,
    /// readiness or Up next.
    static func extraQuestions(_ role: String, _ topic: String, _ lessonId: String, in catalog: Catalog) -> [Question] {
        (catalog.topicQuestions[topic] ?? [])
            .filter { $0.lesson == lessonId && Relevance.askTierOf(role, $0, in: catalog) == .sometimes }
            .stableSorted(by: byNumber)
    }

    static func extraUrl(_ topic: String, _ lessonId: String, _ number: String, from: String = DRILLS_URL) -> String {
        drillSetUrl(.extra(topic: topic, lesson: lessonId), number, from: from)
    }

    /// How much a topic matters for the student: its questions weighted by how often they're asked.
    static func topicWeight(_ role: String, _ questions: [Question], in catalog: Catalog) -> Int {
        questions.reduce(0) { n, x in
            n + (Relevance.askTierOf(role, x, in: catalog) == .always ? 3 : Relevance.askTierOf(role, x, in: catalog) == .usually ? 1 : 0)
        }
    }

    /// A study session of a category and the row of its section (for the icon color).
    struct TopicSession: Hashable, Sendable {
        var lesson: Lesson
        var row: Int
    }

    struct OrderedTopic: Hashable, Sendable {
        var lesson: Lesson
        var row: Int
        var questions: [Question]
    }

    private static func topicsOf(_ topic: String, in catalog: Catalog) -> [TopicSession] {
        Curriculum.sections(topic, in: catalog).enumerated().flatMap { row, section in
            section.lessons.map { TopicSession(lesson: $0, row: row) }
        }
    }

    /// A category's topics with questions in the prep, most asked first (otherwise in curriculum
    /// order), each with its section's row (for the icon color) and its questions.
    static func orderedTopics(_ role: String, _ topic: String, in catalog: Catalog) -> [OrderedTopic] {
        topicsOf(topic, in: catalog)
            .map { OrderedTopic(lesson: $0.lesson, row: $0.row, questions: drillQuestions(role, topic, $0.lesson.id, in: catalog)) }
            .filter { !$0.questions.isEmpty }
            .stableSorted { topicWeight(role, $0.questions, in: catalog) > topicWeight(role, $1.questions, in: catalog) }
    }

    /// A category's topics with no questions in the prep, only extra practice ("Less common for the
    /// role"): shown after the others, in curriculum order.
    static func rareTopics(_ role: String, _ topic: String, in catalog: Catalog) -> [TopicSession] {
        topicsOf(topic, in: catalog).filter {
            drillQuestions(role, topic, $0.lesson.id, in: catalog).isEmpty
                && !extraQuestions(role, topic, $0.lesson.id, in: catalog).isEmpty
        }
    }

    /// A category's two sets: Core, its always-asked questions, and Depth, its often-asked.
    enum SetTier: String, CaseIterable, Hashable, Sendable {
        case always, usually

        /// Its set's address kind, and the word in its name.
        var word: String { self == .always ? "Core" : "Depth" }

        func set(_ topic: String) -> DrillSet { self == .always ? .core(topic: topic) : .depth(topic: topic) }
    }

    static let SET_TIERS = SetTier.allCases

    /// "Core Accounting", "Depth M&A"
    static func setName(_ topic: String, _ tier: SetTier, in catalog: Catalog) -> String {
        "\(tier.word) \(Curriculum.short(topic, in: catalog))"
    }

    /// The set's questions, by number (the order a drill goes in).
    static func setQuestions(_ role: String, _ topic: String, _ tier: SetTier, in catalog: Catalog) -> [Question] {
        let want: AskTier = tier == .always ? .always : .usually
        return (catalog.topicQuestions[topic] ?? [])
            .filter { Relevance.askTierOf(role, $0, in: catalog) == want }
            .stableSorted(by: byNumber)
    }

    /// Where a set's drill picks up: the first question not drilled, else the lowest scoring (so a
    /// shaky one first). nil for an empty set.
    static func tierStart(_ xs: [Question], _ drills: [String: Progress.DrillRecord]) -> Question? {
        xs.first { Progress.lastScore(drills[$0.id]) == nil }
            ?? xs.stableSorted { (Progress.lastScore(drills[$0.id]) ?? 0) < (Progress.lastScore(drills[$1.id]) ?? 0) }.first
    }

    static func setUrl(_ topic: String, _ tier: SetTier, _ number: String, from: String = DRILLS_URL) -> String {
        drillSetUrl(tier.set(topic), number, from: from)
    }

    /// A set's drill where it picks up; nil for an empty set (`setStartUrl`).
    static func setStart(
        _ role: String, _ topic: String, _ tier: SetTier, _ drills: [String: Progress.DrillRecord],
        from: String = DRILLS_URL, in catalog: Catalog
    ) -> DrillLink? {
        tierStart(setQuestions(role, topic, tier, in: catalog), drills).map {
            DrillLink(set: tier.set(topic), number: $0.number, from: from)
        }
    }

    static func setStartUrl(
        _ role: String, _ topic: String, _ tier: SetTier, _ drills: [String: Progress.DrillRecord],
        from: String = DRILLS_URL, in catalog: Catalog
    ) -> String? {
        setStart(role, topic, tier, drills, from: from, in: catalog)?.url
    }

    /// Redo Shaky: a category's prep questions whose latest score is Shaky, always asked first.
    static func redoQuestions(_ role: String, _ topic: String, _ drills: [String: Progress.DrillRecord], in catalog: Catalog) -> [Question] {
        (catalog.topicQuestions[topic] ?? [])
            .filter { Relevance.inPrep(role, $0, in: catalog) && Progress.scoreBandOf(drills[$0.id]) == .shaky }
            .stableSorted(by: drillOrder(role, in: catalog))
    }

    static func redoUrl(_ topic: String, _ number: String, from: String = DRILLS_URL) -> String {
        drillSetUrl(.redo(topic: topic), number, from: from)
    }

    /// From its first question; nil when none is Shaky.
    static func redoStart(
        _ role: String, _ topic: String, _ drills: [String: Progress.DrillRecord], from: String = DRILLS_URL, in catalog: Catalog
    ) -> DrillLink? {
        redoQuestions(role, topic, drills, in: catalog).first.map { DrillLink(set: .redo(topic: topic), number: $0.number, from: from) }
    }

    static func redoStartUrl(
        _ role: String, _ topic: String, _ drills: [String: Progress.DrillRecord], from: String = DRILLS_URL, in catalog: Catalog
    ) -> String? {
        redoStart(role, topic, drills, from: from, in: catalog)?.url
    }

    /// What's next in a category: Core until every question in it is drilled, then Depth, then a
    /// redo of the Shaky ones. Nothing when all are drilled and none is Shaky.
    struct UpNext: Hashable, Sendable {
        enum Kind: String, Hashable, Sendable {
            case start, `continue`, redo
        }

        var kind: Kind
        var name: String
        var link: DrillLink
        var url: String { link.url }
    }

    static func upNext(
        _ role: String, _ topic: String, _ drills: [String: Progress.DrillRecord], from: String = DRILLS_URL, in catalog: Catalog
    ) -> UpNext? {
        for tier in SET_TIERS {
            let xs = setQuestions(role, topic, tier, in: catalog)
            if let fresh = xs.first(where: { Progress.scoreBandOf(drills[$0.id]) == .none }) {
                return UpNext(
                    kind: xs.contains { drills[$0.id] != nil } ? .continue : .start,
                    name: setName(topic, tier, in: catalog),
                    link: DrillLink(set: tier.set(topic), number: fresh.number, from: from)
                )
            }
        }
        return redoStart(role, topic, drills, from: from, in: catalog).map {
            UpNext(kind: .redo, name: "Redo Shaky", link: $0)
        }
    }

    /// A drill set's questions in the order it goes in, for the sealed drill (frozen at its start,
    /// see `Run`). `starred` is the student's starred question ids; `mine` their own questions,
    /// which come last.
    static func drillSetQuestions(
        _ role: String, _ set: DrillSet, _ drills: [String: Progress.DrillRecord], starred: [String: Bool],
        mine: [String: Progress.MyQuestion] = [:], in catalog: Catalog
    ) -> [Question] {
        switch set {
        case .core(let topic): return setQuestions(role, topic, .always, in: catalog)
        case .depth(let topic): return setQuestions(role, topic, .usually, in: catalog)
        case .redo(let topic): return redoQuestions(role, topic, drills, in: catalog)
        case .lesson(let topic, let lesson): return drillQuestions(role, topic, lesson, in: catalog)
        case .extra(let topic, let lesson): return extraQuestions(role, topic, lesson, in: catalog)
        case .starred:
            // Topics in the role's order, then by number; the student's own questions last.
            let order = Curriculum.chaptersFor(role, in: catalog)
            func rank(_ x: Question) -> Int { catalog.topic(of: x).flatMap { order.firstIndex(of: $0) } ?? 99 }
            return starred.keys.sorted()
                .compactMap { catalog.question(id: $0) ?? mine[$0].map(Progress.asQuestion) }
                .stableSorted { rank($0) != rank($1) ? rank($0) < rank($1) : byNumber($0, $1) }
        case .story:
            return Behavioral.setQuestions(role, .story, in: catalog).compactMap { catalog.question(number: $0) }
        case .stories:
            return Behavioral.setQuestions(role, .stories, in: catalog).compactMap { catalog.question(number: $0) }
        }
    }

    /// A Core or Depth set the student has drilled in, for the sidebar's History.
    struct HistoryEntry: Hashable, Sendable {
        var id: String
        var title: String
        var at: Double
        var link: DrillLink
        var to: String { link.url }
    }

    /// The Core and Depth sets the student has drilled in, newest first by their last drill, for the
    /// sidebar's History: each reopens where it picks up.
    static func drillHistory(_ role: String, _ drills: [String: Progress.DrillRecord], in catalog: Catalog) -> [HistoryEntry] {
        Curriculum.chaptersFor(role, in: catalog)
            .flatMap { topic in
                SET_TIERS.flatMap { tier -> [HistoryEntry] in
                    let xs = setQuestions(role, topic, tier, in: catalog)
                    let drilled = xs.filter { drills[$0.id] != nil }
                    guard !drilled.isEmpty, let start = tierStart(xs, drills) else { return [] }
                    return [
                        HistoryEntry(
                            id: "drill \(tier.set(topic).kind):\(topic)",
                            title: setName(topic, tier, in: catalog),
                            at: drilled.map { drills[$0.id]!.at }.max()!,
                            link: DrillLink(set: tier.set(topic), number: start.number, from: DRILLS_URL)
                        )
                    ]
                }
            }
            .stableSorted { $0.at > $1.at }
    }

    // MARK: Places

    /// What a drill's `from` path is called, for "Back to …" (`placeLabel`, src/lib/routes.ts).
    static func placeLabel(_ path: String?) -> String {
        guard let path, !path.isEmpty else { return "Questions" }
        let split = path.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let pathname = String(split[0])
        let query = split.count > 1 ? String(split[1]) : ""
        switch Routes.pageOf(pathname) {
        case .reportCard:
            return pathname == "/home/path" ? "Your path" : "Home"
        case .coaching:
            return pathname.count > Routes.WebPage.coaching.path.count + 1 ? "Study session" : "Study sessions"
        case .mockInterviews:
            return "Mock interviews"
        case .questionBank:
            // Questions opens on Drills; an old Your list link is All questions now
            var list: String?
            for pair in query.split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                if kv[0] == "list" {
                    list = kv.count > 1 ? (String(kv[1]).removingPercentEncoding ?? String(kv[1])) : ""
                    break
                }
            }
            if list == "drills" || (list == nil && query.isEmpty) { return "Drills" }
            let named: [String: String] = ["mine": "My questions", "sets": "Sets", "set": "Sets", "teasers": "Brain Teasers"]
            return named[list ?? ""] ?? "All questions"
        default:
            return "Questions"
        }
    }
}
