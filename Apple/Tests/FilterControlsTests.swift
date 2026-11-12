import Foundation
import Testing
@testable import WSPPrep

/// FilterControls matches src/components/questions/FilterControls.tsx: the Filters button's name
/// and dot, the chips' remove names, and no inline Clear all, for the Question Bank's real facets
/// and sorts and Study Sessions' statuses. The web's rendered FilterMenu wrote the goldens
/// (Apple/scripts/goldens/filter-controls.goldens.tsx). The menu's rows and keys are system
/// controls now (a grouped list in a popover or sheet), so their goldens are not read here.
struct FilterControlsTests {
    struct Golden: Decodable {
        let cases: [Case]
    }

    struct Case: Decodable {
        struct ChipIn: Decodable {
            let key: String
            let label: String
            let removable: Bool
        }
        struct ButtonOut: Decodable {
            let name: String
            let badge: String?
        }
        struct ChipOut: Decodable {
            let label: String
            let remove: String?
        }

        let name: String
        let chips: [ChipIn]
        let button: ButtonOut
        let chipsShown: [ChipOut]
        let inlineClear: Bool
    }

    static func golden() throws -> Golden {
        try MetaOrderGoldens.load(Golden.self, "filter-controls")
    }

    @Test func goldensCoverNoneOneAndManyChips() throws {
        let cases = try Self.golden().cases
        #expect(cases.count == 9)
        #expect(cases.contains { $0.chips.isEmpty } && cases.contains { $0.chips.count == 1 } && cases.contains { $0.chips.count > 1 })
    }

    /// The Frequency and Score options are the bank's tiers and bands, in the web's words. (The
    /// golden's `multi` facets, several values picked at once, are the Questions rebuild's.)
    @Test func facetOptionsAreTheBanksTiersAndBands() throws {
        struct Facets: Decodable {
            struct Option: Decodable, Equatable {
                let id: String
                let label: String
            }
            struct Facet: Decodable {
                let key: String
                let options: [Option]
            }
            struct Case: Decodable { let facets: [Facet]? }
            let cases: [Case]
        }
        let facets = try MetaOrderGoldens.load(Facets.self, "filter-controls").cases.flatMap { $0.facets ?? [] }
        let tiers = QuestionMeta.LIST_TIERS.map { Facets.Option(id: $0.id.rawValue, label: $0.label) }
        let scores = QuestionMeta.SCORE_BANDS.map { Facets.Option(id: $0.id.rawValue, label: $0.label) }
        #expect(facets.contains { $0.key == "tiers" } && facets.contains { $0.key == "scores" })
        for f in facets where f.key == "tiers" { #expect(f.options == tiers) }
        for f in facets where f.key == "scores" { #expect(f.options == scores) }
    }

    @Test func buttonAndChips() throws {
        for c in try Self.golden().cases {
            let on = c.chips.count
            // The web's "Filters, 2 on" reads "Filters, 2 active" here (2026-11-11).
            #expect(FilterControls.buttonLabel(on: on) == c.button.name.replacingOccurrences(of: " on", with: " active"), "\(c.name)")
            // The badge is a dot with no number; there is no inline Clear all.
            #expect((on > 0 ? "" : nil) == c.button.badge, "\(c.name)")
            #expect(!c.inlineClear, "\(c.name)")
            #expect(c.chips.map { $0.removable ? FilterControls.removeLabel($0.label) : nil } == c.chipsShown.map(\.remove), "\(c.name)")
        }
    }
}
