import Foundation
import Testing
@testable import WSPPrep

/// Every label, id and band matches src/data/questionMeta.ts, as the web code exported them.
struct QuestionMetaParityTests {
    struct Golden: Decodable {
        struct Option: Decodable, Equatable {
            let id: String
            let label: String
        }
        struct Tier: Decodable, Equatable {
            let id: String
            let label: String
            let word: String
        }
        struct Band: Decodable, Equatable {
            let id: String
            let label: String
            let min: Int
            let max: Int
        }
        let LIST_TIERS: [Tier]
        let TIER_LABEL: [String: Tier]
        let SORTS: [Option]
        let DIFFICULTIES: [Option]
        let SCORE_BANDS: [Band]
        let TAGS: [Option]
    }

    static func options<ID: RawRepresentable & Hashable & Sendable>(_ xs: [QuestionMeta.Option<ID>]) -> [Golden.Option] where ID.RawValue == String {
        xs.map { Golden.Option(id: $0.id.rawValue, label: $0.label) }
    }

    static func tier(_ t: QuestionMeta.TierLabel) -> Golden.Tier {
        Golden.Tier(id: t.id.rawValue, label: t.label, word: t.word)
    }

    @Test func labelsAndIdsMatchTheWeb() throws {
        let golden = try MetaOrderGoldens.load(Golden.self, "questionMeta")
        #expect(QuestionMeta.LIST_TIERS.map(Self.tier) == golden.LIST_TIERS)
        #expect(Dictionary(uniqueKeysWithValues: QuestionMeta.TIER_LABEL.map { ($0.key.rawValue, Self.tier($0.value)) }) == golden.TIER_LABEL)
        #expect(Self.options(QuestionMeta.SORTS) == golden.SORTS)
        #expect(Self.options(QuestionMeta.DIFFICULTIES) == golden.DIFFICULTIES)
        #expect(Self.options(QuestionMeta.TAGS) == golden.TAGS)
        #expect(QuestionMeta.SCORE_BANDS.map { Golden.Band(id: $0.id.rawValue, label: $0.label, min: $0.min, max: $0.max) } == golden.SCORE_BANDS)
    }

    @Test func everyCaseHasItsLabel() {
        #expect(QuestionMeta.ListTier.allCases == QuestionMeta.LIST_TIERS.map(\.id))
        #expect(QuestionMeta.SortId.allCases == QuestionMeta.SORTS.map(\.id))
        #expect(Difficulty.allCases == QuestionMeta.DIFFICULTIES.map(\.id))
        #expect(QuestionMeta.ScoreBand.allCases == QuestionMeta.SCORE_BANDS.map(\.id))
        #expect(QuestionMeta.Tag.allCases == QuestionMeta.TAGS.map(\.id))
    }
}
