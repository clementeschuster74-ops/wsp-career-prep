import Foundation

/// The named sets a drill can walk (src/lib/routes.ts `DrillSet`), in the web's address as
/// `set=<kind>[:<topic slug>[:<lesson id>]]`:
///   core:accounting    a category's always-asked questions    depth:ma   its often-asked ones
///   starred            every starred question
///   lesson:lbo:lbo-1   one topic's (study session's) prep questions
///   story, stories     Home's Your Story and Behavioral Stories
/// A topic is a `Chapter.name`; a lesson is a study session's id.
enum DrillSet: Hashable, Sendable {
    case core(topic: String)
    case depth(topic: String)
    case lesson(topic: String, lesson: String)
    case starred
    case story
    case stories

    /// The kind's name in the address.
    var kind: String {
        switch self {
        case .core: "core"
        case .depth: "depth"
        case .lesson: "lesson"
        case .starred: "starred"
        case .story: "story"
        case .stories: "stories"
        }
    }

    /// The set's category, when it names one.
    var topic: String? {
        switch self {
        case .core(let t), .depth(let t), .lesson(let t, _): t
        case .starred, .story, .stories: nil
        }
    }

    /// `drillSetParam`: the `set=` value.
    var param: String {
        switch self {
        case .core(let t), .depth(let t): "\(kind):\(Routes.topicSlug(t) ?? t)"
        case .lesson(let t, let l): "\(kind):\(Routes.topicSlug(t) ?? t):\(l)"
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
        case "core", "depth", "lesson":
            guard let topic = Routes.topicFromSlug(slug), topic != "all" else { return nil }
            if kind == "lesson" {
                guard let lesson else { return nil }
                return .lesson(topic: topic, lesson: lesson)
            }
            guard lesson == nil else { return nil }
            return kind == "core" ? .core(topic: topic) : .depth(topic: topic)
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
/// drill is second to its study session. Shared by Home, Jump Back In and the sidebar's History, so
/// they all agree on what's next. Every drill is a sealed set (`DrillSet`) opened from `from`,
/// where Back and the end of the set return.
enum DrillOrder {
    /// All questions, where a drill started without a `from` returns.
    static let QUESTIONS_URL = Routes.WebPage.questionBank.path

    /// A set's drill, at `number`, opened from `from` (All questions unless told where from; `drillSetUrl`).
    static func drillSetUrl(_ set: DrillSet, _ number: String, from: String = QUESTIONS_URL) -> String {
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

    static func drillUrl(_ topic: String, _ lessonId: String, _ number: String, from: String = QUESTIONS_URL) -> String {
        drillSetUrl(.lesson(topic: topic, lesson: lessonId), number, from: from)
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

    static func setUrl(_ topic: String, _ tier: SetTier, _ number: String, from: String = QUESTIONS_URL) -> String {
        drillSetUrl(tier.set(topic), number, from: from)
    }

    /// A drill set's questions in the order it goes in, for the sealed drill (frozen at its start,
    /// see `Run`). `starred` is the student's starred question ids; `mine` their own questions,
    /// which come last.
    static func drillSetQuestions(
        _ role: String, _ set: DrillSet, starred: [String: Bool],
        mine: [String: Progress.MyQuestion] = [:], in catalog: Catalog
    ) -> [Question] {
        switch set {
        case .core(let topic): return setQuestions(role, topic, .always, in: catalog)
        case .depth(let topic): return setQuestions(role, topic, .usually, in: catalog)
        case .lesson(let topic, let lesson): return drillQuestions(role, topic, lesson, in: catalog)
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
                            link: DrillLink(set: tier.set(topic), number: start.number, from: QUESTIONS_URL)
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
        let pathname = Routes.movedHome(String(split[0])) ?? String(split[0])
        let query = split.count > 1 ? String(split[1]) : ""
        switch Routes.pageOf(pathname) {
        case .reportCard:
            return "Home"
        case .path:
            return "Path"
        case .coaching:
            return pathname.count > Routes.WebPage.coaching.path.count + 1 ? "Study session" : "Study sessions"
        case .mockInterviews:
            return "Mock interviews"
        case .questionBank:
            // Old Drills and Your list links are All questions now
            var list: String?
            for pair in query.split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                if kv[0] == "list" {
                    list = kv.count > 1 ? (String(kv[1]).removingPercentEncoding ?? String(kv[1])) : ""
                    break
                }
            }
            let named: [String: String] = ["mine": "My questions", "sets": "Sets", "set": "Sets", "teasers": "Brain Teasers"]
            return named[list ?? ""] ?? "All questions"
        default:
            return "Questions"
        }
    }
}
