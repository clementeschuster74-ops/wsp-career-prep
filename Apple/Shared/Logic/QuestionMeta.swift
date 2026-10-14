import Foundation

/// Question Bank types and labels (src/data/questionMeta.ts). `Question` and `Difficulty` live with
/// the catalog (Shared/Content/Content.swift). The web's `QuestionInfo` and `loadedQuestions` only
/// split its download into chunks, so they have no native counterpart.
enum QuestionMeta {
    /// How often a question comes up in interviews for the role, as screens show it (see
    /// Relevance): always and usually asked make up the role's list, and at Comprehensive depth
    /// sometimes asked joins them.
    enum ListTier: String, Codable, Hashable, Sendable, CaseIterable {
        case always, usually, sometimes
    }

    /// The Question Bank's sort orders. Raw values are the web's ids, as URLs and storage use them.
    enum SortId: String, Codable, Hashable, Sendable, CaseIterable {
        case number
        case numberDesc = "number-desc"
        case asked
        case askedAsc = "asked-asc"
        case difficultyDesc = "difficulty-desc"
        case difficultyAsc = "difficulty-asc"
        case scoreDesc = "score-desc"
        case scoreAsc = "score-asc"
    }

    /// Score bands for filtering by how a question's latest drill went. Raw values are the web's ids.
    enum ScoreBand: String, Codable, Hashable, Sendable, CaseIterable {
        case none
        case low = "0-4"
        case middle = "5-7"
        case high = "8-10"
    }

    /// The student's own tag for a question, set by hand, one at a time (Mastered or Weak; Starred
    /// is its own bookmark). Tags never change a score, which only drills set.
    enum Tag: String, Codable, Hashable, Sendable, CaseIterable {
        case mastered, weak
    }

    /// A choice and its visible label.
    struct Option<ID: Hashable & Sendable>: Hashable, Sendable {
        let id: ID
        let label: String
    }

    /// `word` is the label inside a sentence ("28 always-asked questions").
    struct TierLabel: Hashable, Sendable {
        let id: ListTier
        let label: String
        let word: String
    }

    /// A score range out of 10, both ends included. `none` spans -1…-1, so no score falls in it.
    struct Band: Hashable, Sendable {
        let id: ScoreBand
        let label: String
        let min: Int
        let max: Int
    }

    static let LIST_TIERS: [TierLabel] = [
        TierLabel(id: .always, label: "Always asked", word: "always-asked"),
        TierLabel(id: .usually, label: "Usually asked", word: "usually-asked"),
        TierLabel(id: .sometimes, label: "Sometimes asked", word: "sometimes-asked"),
    ]

    static let TIER_LABEL: [ListTier: TierLabel] = Dictionary(uniqueKeysWithValues: LIST_TIERS.map { ($0.id, $0) })

    /// By number, low to high, is the default. Frequency is how often it comes up for the role
    /// (always, then usually, then the rest). Ties go by number. Questions without a score go last
    /// in either score order (QuestionOrder).
    static let SORTS: [Option<SortId>] = [
        Option(id: .number, label: "#: low to high"),
        Option(id: .numberDesc, label: "#: high to low"),
        Option(id: .asked, label: "Frequency: most asked first"),
        Option(id: .askedAsc, label: "Frequency: least asked first"),
        Option(id: .difficultyDesc, label: "Difficulty: hardest first"),
        Option(id: .difficultyAsc, label: "Difficulty: easiest first"),
        Option(id: .scoreDesc, label: "Score: high to low"),
        Option(id: .scoreAsc, label: "Score: low to high"),
    ]

    static let DIFFICULTIES: [Option<Difficulty>] = [
        Option(id: .easy, label: "Easy"),
        Option(id: .medium, label: "Medium"),
        Option(id: .hard, label: "Hard"),
    ]

    /// "Not drilled" is any question without a score yet: never drilled, or drilled before scores were kept.
    static let SCORE_BANDS: [Band] = [
        Band(id: .none, label: "Not drilled", min: -1, max: -1),
        Band(id: .low, label: "<5", min: 0, max: 4),
        Band(id: .middle, label: "5–7", min: 5, max: 7),
        Band(id: .high, label: "8–10", min: 8, max: 10),
    ]

    static let TAGS: [Option<Tag>] = [
        Option(id: .mastered, label: "Mastered"),
        Option(id: .weak, label: "Weak"),
    ]
}
