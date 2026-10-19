import Foundation

/// Question Bank types and labels (src/data/questionMeta.ts). `Question` and `Difficulty` live with
/// the catalog (Shared/Content/Content.swift). The web's `QuestionInfo` and `loadedQuestions` only
/// split its download into chunks, so they have no native counterpart.
enum QuestionMeta {
    /// How often a question comes up in interviews for the role, as screens show it (see
    /// Relevance): always and often asked (stored as `usually`) make up the role's list; rarely asked
    /// (`sometimes`) is extra practice.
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

    /// How a question's latest drill went, as students see it: a band, never a number. Raw values
    /// are the web's ids.
    enum ScoreBand: String, Codable, Hashable, Sendable, CaseIterable {
        case none, shaky, almost, nailed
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

    /// `word` is the label inside a sentence ("63 always-asked questions").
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
        TierLabel(id: .usually, label: "Often asked", word: "often-asked"),
        TierLabel(id: .sometimes, label: "Rarely asked", word: "rarely-asked"),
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

    /// "Not Drilled" is any question without a score yet: never drilled, or drilled before scores were kept.
    static let SCORE_BANDS: [Band] = [
        Band(id: .none, label: "Not Drilled", min: -1, max: -1),
        Band(id: .shaky, label: "Shaky", min: 0, max: 6),
        Band(id: .almost, label: "Almost There", min: 7, max: 9),
        Band(id: .nailed, label: "Nailed It", min: 10, max: 10),
    ]

    /// The band a 0–10 score falls in, or `none` without one. Goes by each band's lower bound, so
    /// an average between whole numbers (6.5) lands in the band below the next one (Shaky).
    static func bandOf(_ score: Double?) -> ScoreBand {
        guard let score else { return .none }
        return SCORE_BANDS.last { $0.id != .none && score >= Double($0.min) }?.id ?? .shaky
    }

    static func bandLabel(_ score: Double?) -> String {
        SCORE_BANDS.first { $0.id == bandOf(score) }!.label
    }

    static let TAGS: [Option<Tag>] = [
        Option(id: .mastered, label: "Mastered"),
        Option(id: .weak, label: "Weak"),
    ]
}
