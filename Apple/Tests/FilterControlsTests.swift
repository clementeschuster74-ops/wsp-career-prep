import Foundation
import Testing
@testable import WSPPrep

/// FilterControls matches src/components/questions/FilterControls.tsx: the Filters button's name
/// and badge, the chips' remove names and the inline Clear all, for the Question Bank's real facets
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
        #expect(cases.count == 8)
        #expect(cases.contains { $0.chips.isEmpty } && cases.contains { $0.chips.count == 1 } && cases.contains { $0.chips.count > 1 })
    }

    @Test func buttonChipsAndClearLink() throws {
        for c in try Self.golden().cases {
            let on = c.chips.count
            #expect(FilterControls.buttonLabel(on: on) == c.button.name, "\(c.name)")
            #expect((on > 0 ? "\(on)" : nil) == c.button.badge, "\(c.name)")
            #expect(FilterControls.showsClearLink(chips: on) == c.inlineClear, "\(c.name)")
            #expect(c.chips.map { $0.removable ? FilterControls.removeLabel($0.label) : nil } == c.chipsShown.map(\.remove), "\(c.name)")
        }
    }
}
