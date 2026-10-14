import Foundation

/// What matters for a role (src/data/relevance.ts). Every question is rated per role by how often
/// it's asked: always, usually, sometimes or never. The role's list is its always- and
/// usually-asked questions; at Comprehensive depth the sometimes-asked ones join them. Roles are
/// plain strings (`Catalog.roles`) and depths are "focused" or "comprehensive", as on the web.
enum Relevance {
    /// How a list shows a question at a depth: its tier, or other when it's off the list.
    enum Tier: String, Codable, Hashable, Sendable {
        case always, usually, sometimes, other
    }

    struct ListTopic: Hashable, Sendable {
        var topic: String
        var always: [Question]
        var usually: [Question]
        /// Empty at Focused depth.
        var sometimes: [Question]
    }

    /// How much of the role's list a study session teaches (`sessionCoverage`).
    struct Coverage: Hashable, Sendable {
        var always: Int
        var usually: Int
        var total: Int
    }

    static let TIER_RANK: [Tier: Int] = [.always: 0, .usually: 1, .sometimes: 2, .other: 3]

    /// A question's rating for the role. The student's own questions aren't rated.
    static func askTierOf(_ role: String, _ x: Question, in catalog: Catalog) -> AskTier {
        catalog.tiers[x.number]?[role] ?? .never
    }

    static func tierOf(_ role: String, _ depth: String, _ x: Question, in catalog: Catalog) -> Tier {
        switch askTierOf(role, x, in: catalog) {
        case .always: .always
        case .usually: .usually
        case .sometimes: depth == "focused" ? .other : .sometimes
        case .never: .other
        }
    }

    /// A topic's questions for the role: always, usually, (sometimes,) then the rest, each by number.
    static func topicQuestionsFor(_ role: String, _ depth: String, _ topic: String, in catalog: Catalog) -> [Question] {
        func rank(_ x: Question) -> Int { TIER_RANK[tierOf(role, depth, x, in: catalog)] ?? 3 }
        return (catalog.topicQuestions[topic] ?? []).stableSorted { rank($0) < rank($1) }
    }

    /// Your list: each topic with questions on it, in order of how much the topic matters for the role.
    static func yourList(_ role: String, _ depth: String, in catalog: Catalog) -> [ListTopic] {
        func of(_ topic: String, _ t: Tier) -> [Question] {
            (catalog.topicQuestions[topic] ?? []).filter { tierOf(role, depth, $0, in: catalog) == t }
        }
        return chaptersFor(role, in: catalog)
            .map { ListTopic(topic: $0, always: of($0, .always), usually: of($0, .usually), sometimes: of($0, .sometimes)) }
            .filter { !listQuestions($0).isEmpty }
    }

    /// A list topic's questions in the order they're shown.
    static func listQuestions(_ t: ListTopic) -> [Question] {
        t.always + t.usually + t.sometimes
    }

    /// The list in the order it's shown, for stepping through it question by question.
    static func yourListFlat(_ role: String, _ depth: String, in catalog: Catalog) -> [Question] {
        yourList(role, depth, in: catalog).flatMap { listQuestions($0) }
    }

    /// Concepts take their tier from the questions: always-asked if an always-asked question tests
    /// it (in one of its scored key points), otherwise usually-asked if a usually-asked one does.
    /// Concepts no list question tests are left out.
    static func conceptTiers(_ role: String, in catalog: Catalog) -> [String: Tier] {
        var out: [String: Tier] = [:]
        for x in yourListFlat(role, "focused", in: catalog) {
            let tier = tierOf(role, "focused", x, in: catalog)
            for id in catalog.tags[x.number] ?? [] where tier == .always || out[id] == nil {
                out[id] = tier
            }
        }
        return out
    }

    /// How much of the role's list each study session teaches: of the concepts in its syllabus, how
    /// many are always- and usually-asked for the role, and how many there are in all. Sessions
    /// that teach none of the list are left out.
    static func sessionCoverage(_ role: String, in catalog: Catalog) -> [String: Coverage] {
        let tiers = conceptTiers(role, in: catalog)
        // syllabus.ts `syllabusFor`: files in name order, so a later file's syllabus for a session wins.
        var syllabi: [String: [String]] = [:]
        for file in catalog.concepts.keys.sorted() {
            for (lesson, items) in catalog.concepts[file]?.syllabus ?? [:] {
                syllabi[lesson] = items.map(\.concept)
            }
        }
        var out: [String: Coverage] = [:]
        for lesson in Set(catalog.all.flatMap { $0.lessons ?? [$0.lesson] }) {
            let items = syllabi[lesson] ?? []
            let always = items.filter { tiers[$0] == .always }.count
            let usually = items.filter { tiers[$0] == .usually }.count
            if always + usually > 0 {
                out[lesson] = Coverage(always: always, usually: usually, total: items.count)
            }
        }
        return out
    }

    /// curriculum.ts `chaptersFor`: topics in order of how much they matter for the role (core
    /// first), otherwise in their usual order.
    private static func chaptersFor(_ role: String, in catalog: Catalog) -> [String] {
        func rank(_ topic: String) -> Int {
            switch catalog.priorities[role]?[topic] {
            case .high, nil: 0
            case .medium: 1
            case .low: 2
            case .varies: 3
            }
        }
        return catalog.chapters.map(\.name).stableSorted { rank($0) < rank($1) }
    }
}
