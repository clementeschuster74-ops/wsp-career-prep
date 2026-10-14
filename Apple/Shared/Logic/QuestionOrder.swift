import Foundation

/// The Question Bank's sort orders (src/data/questionOrder.ts, Apple/docs/questions-spec.md §4.4).
enum QuestionOrder {
    private static let DIFFICULTY_RANK: [Difficulty: Int] = [.easy: 0, .medium: 1, .hard: 2]

    /// `xs` in the order `sort` asks for. Ties, and the whole of the number sorts, go by the role's
    /// topic order, then bank before own questions, then number (`ACC-2` before `ACC-12`); only
    /// "#: high to low" reverses that. Questions without a score go last in either score order.
    /// Depths are "focused" or "comprehensive", as on the web.
    static func orderQuestions(
        _ xs: [Question],
        _ sort: QuestionMeta.SortId,
        _ role: String,
        _ depth: String,
        _ drills: [String: Progress.DrillRecord],
        _ topicOf: (Question) -> String?,
        in catalog: Catalog
    ) -> [Question] {
        let byRole = Curriculum.chaptersFor(role, in: catalog)
        let parts = sort.rawValue.components(separatedBy: "-")
        let by = parts[0]
        let dir = parts.count > 1 ? parts[1] : ""
        let up = by == "asked" ? dir != "asc" : by == "number" ? dir != "desc" : dir == "asc"
        let flip = by == "number" && !up ? -1 : 1

        // nil is the web's `undefined`: an unscored question in a score sort.
        func key(_ x: Question) -> Double? {
            switch by {
            case "asked": Double(Relevance.TIER_RANK[Relevance.tierOf(role, depth, x, in: catalog)]!)
            case "difficulty": Double(DIFFICULTY_RANK[x.difficulty]!)
            case "score": Progress.lastScore(drills[x.id]).map { Double($0) }
            default: 0
            }
        }
        // Each question's key, topic rank and ownership once, not twice per comparison. A question
        // with no topic (or one off the list) ranks -1, first, as the web's `indexOf(undefined)`.
        typealias Item = (x: Question, key: Double?, rank: Int, own: Bool)
        let items: [Item] = xs.map { x in
            (x: x, key: key(x), rank: topicOf(x).flatMap { byRole.firstIndex(of: $0) } ?? -1, own: Progress.isOwn(x))
        }

        func byNumber(_ a: Item, _ b: Item) -> Int {
            let order = a.rank != b.rank ? a.rank - b.rank
                : a.own != b.own ? (a.own ? 1 : -1)
                : numberOrder(a.x.number, b.x.number)
            return order * flip
        }

        // The web's comparator; negative puts `a` first.
        func compare(_ a: Item, _ b: Item) -> Int {
            if a.key == b.key { return byNumber(a, b) }
            guard let ka = a.key else { return 1 }
            guard let kb = b.key else { return -1 }
            return (ka < kb) == up ? -1 : 1
        }

        return items.stableSorted { compare($0, $1) < 0 }.map { $0.x }
    }

    /// `Intl.Collator(undefined, { numeric: true }).compare` for question numbers: digit runs
    /// compare by value. Numbers are uppercase ASCII letters, a dash and digits ("ACC-12", "MY-3"),
    /// where this and the web's collation agree; the parity goldens cover every bank number.
    private static func numberOrder(_ a: String, _ b: String) -> Int {
        a.compare(b, options: .numeric).rawValue
    }
}
