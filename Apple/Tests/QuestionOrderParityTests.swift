import Foundation
import Testing
@testable import WSPPrep

/// `orderQuestions` sorts exactly as src/data/questionOrder.ts does. The corpus, own questions,
/// drills, queries and filters are those of src/data/questionOrder.test.ts; the web code wrote the
/// goldens (Apple/scripts/goldens/meta-order.goldens.ts).
struct QuestionOrderParityTests {
    struct Golden: Decodable {
        struct Case: Decodable {
            let role: String
            let depth: String
            let sort: QuestionMeta.SortId
            /// Position in `orders`.
            let order: Int
        }
        struct Search: Decodable {
            let queries: [String]
            /// Role → query → filter → the corpus positions it leaves, in corpus order.
            let subsets: [[[[Int]]]]
        }
        /// Every bank question topic by topic, then the two own questions, by id.
        let corpus: [String]
        let own: [Question]
        let drills: [String: WSPPrep.Progress.DrillRecord]
        let search: Search
        let cases: [Case]
        /// Each distinct web order, as corpus positions.
        let orders: [[Int]]
    }

    struct Fixture {
        let catalog: Catalog
        let golden: Golden
        let all: [Question]
        /// The web test's topics: the first own question is in Accounting, the second has none.
        let topicOf: (Question) -> String?
    }

    static func fixture() async throws -> Fixture {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "questionOrder")
        let all = catalog.all + golden.own
        try #require(all.map(\.id) == golden.corpus)
        let first = golden.own[0].id
        return Fixture(catalog: catalog, golden: golden, all: all) { x in
            x.id == first ? "Accounting" : catalog.topic(of: x)
        }
    }

    @Test func everyRoleDepthAndSortMatchesTheWeb() async throws {
        let f = try await Self.fixture()
        #expect(f.golden.cases.count == f.catalog.roles.count * 2 * QuestionMeta.SortId.allCases.count)
        for c in f.golden.cases {
            let actual = QuestionOrder.orderQuestions(f.all, c.sort, c.role, c.depth, f.golden.drills, f.topicOf, in: f.catalog)
            let expected = f.golden.orders[c.order].map { f.all[$0].id }
            #expect(actual.map(\.id) == expected, "\(c.role), \(c.depth), \(c.sort.rawValue)")
        }
    }

    /// No questions in, none out, for every sort (the web's `[...[]].sort(…)`).
    @Test func emptyInputStaysEmpty() async throws {
        let f = try await Self.fixture()
        for sort in QuestionMeta.SortId.allCases {
            #expect(QuestionOrder.orderQuestions([], sort, f.catalog.roles[0], "focused", [:], f.topicOf, in: f.catalog).isEmpty)
        }
    }

    /// questionOrder.test.ts: every role, query, filter and sort keeps the frozen comparator's order,
    /// ties, own questions and unscored placement, and the web's own order of the same results.
    @Test func searchAndFilterResultsKeepTheirOrder() async throws {
        let f = try await Self.fixture()
        let roles = f.catalog.roles
        try #require(f.golden.search.subsets.count == roles.count)
        let web = Dictionary(uniqueKeysWithValues: f.golden.cases.map { ("\($0.role)|\($0.depth)|\($0.sort.rawValue)", f.golden.orders[$0.order]) })
        for (r, role) in roles.enumerated() {
            for (q, filters) in f.golden.search.subsets[r].enumerated() {
                for (i, subset) in filters.enumerated() {
                    let xs = subset.map { f.all[$0] }
                    let kept = Set(subset)
                    for sort in QuestionMeta.SortId.allCases {
                        let label: Comment = "\(role), query \(q) “\(f.golden.search.queries[q])”, filter \(i), \(sort.rawValue)"
                        let actual = QuestionOrder.orderQuestions(xs, sort, role, "focused", f.golden.drills, f.topicOf, in: f.catalog).map(\.id)
                        let frozen = Self.before(xs, sort, role, f.golden.drills, f.topicOf, f.catalog).map(\.id)
                        let order = try #require(web["\(role)|focused|\(sort.rawValue)"])
                        #expect(actual == frozen, label)
                        #expect(actual == order.filter { kept.contains($0) }.map { f.all[$0].id }, label)
                    }
                }
            }
        }
    }

    /// The test's frozen Wave 1 comparator, a separate oracle for the locale, ties and unscored-last
    /// contract (depth Focused). Keys are worked out once per question; they're pure.
    static func before(
        _ xs: [Question],
        _ sort: QuestionMeta.SortId,
        _ role: String,
        _ drills: [String: WSPPrep.Progress.DrillRecord],
        _ topicOf: (Question) -> String?,
        _ catalog: Catalog
    ) -> [Question] {
        let priority: [Priority: Int] = [.high: 0, .medium: 1, .low: 2, .varies: 3]
        let topicRank = { (topic: String) in catalog.priorities[role]?[topic].flatMap { priority[$0] } ?? 0 }
        let byRole = catalog.chapters.map(\.name).stableSorted { topicRank($0) < topicRank($1) }
        let parts = sort.rawValue.components(separatedBy: "-")
        let by = parts[0]
        let dir = parts.count > 1 ? parts[1] : ""
        let tiers: [Relevance.Tier: Double] = [.always: 0, .usually: 1, .sometimes: 2, .other: 3]
        let difficulties: [Difficulty: Double] = [.easy: 0, .medium: 1, .hard: 2]
        func key(_ x: Question) -> Double? {
            switch by {
            case "asked": tiers[Relevance.tierOf(role, "focused", x, in: catalog)]
            case "difficulty": difficulties[x.difficulty]
            case "score": WSPPrep.Progress.lastScore(drills[x.id]).map { Double($0) }
            default: 0
            }
        }
        // A question without a key (unscored) has no entry, as `undefined`.
        var keys: [String: Double] = [:]
        var ranks: [String: Int] = [:]
        for x in xs {
            keys[x.id] = key(x)
            ranks[x.id] = topicOf(x).flatMap { byRole.firstIndex(of: $0) } ?? -1
        }
        let up = by == "asked" ? dir != "asc" : by == "number" ? dir != "desc" : dir == "asc"
        func byNumber(_ a: Question, _ b: Question) -> Int {
            let own = { (x: Question) in x.id.hasPrefix("my-") ? 1 : 0 }
            var order = ranks[a.id]! - ranks[b.id]!
            if order == 0 { order = own(a) - own(b) }
            if order == 0 { order = a.number.compare(b.number, options: .numeric).rawValue }
            return order * (by == "number" && !up ? -1 : 1)
        }
        func compare(_ a: Question, _ b: Question) -> Int {
            if keys[a.id] == keys[b.id] { return byNumber(a, b) }
            guard let ka = keys[a.id] else { return 1 }
            guard let kb = keys[b.id] else { return -1 }
            let d = up ? ka - kb : kb - ka
            return d < 0 ? -1 : 1
        }
        return xs.stableSorted { compare($0, $1) < 0 }
    }
}
