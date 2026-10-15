import Foundation
import Testing
@testable import WSPPrep

/// FilterControls matches src/components/questions/FilterControls.tsx: the Filters button's name
/// and badge, the menu's rows, values and options, the chips' remove names, the inline Clear all,
/// and where focus goes and what is called for key sequences, for the Question Bank's real facets
/// and sorts and Study Sessions' statuses. The web's rendered FilterMenu wrote the goldens
/// (Apple/scripts/goldens/filter-controls.goldens.tsx); FilterControls.test.tsx is ported below.
struct FilterControlsTests {
    struct Golden: Decodable {
        let cases: [Case]
    }

    struct Case: Decodable {
        struct Option: Decodable {
            let id: String
            let label: String
        }
        struct FacetIn: Decodable {
            let key: String
            let label: String
            let selected: [String]
            let options: [Option]
        }
        struct SortIn: Decodable {
            let options: [Option]
            let value: String
        }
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
        struct RowOut: Decodable {
            let spot: String
            let label: String
            let value: String?
            let disabled: Bool
            let checked: Bool?
        }
        struct SubOut: Decodable {
            struct Item: Decodable {
                let label: String
                let checked: Bool
            }
            let name: String
            let heading: String
            let options: [Item]
        }
        struct Step: Decodable {
            let key: String
            let open: Bool
            let sub: String?
            let focus: String
            let calls: [String]
        }

        let name: String
        let facets: [FacetIn]
        let starred: Bool?
        let sort: SortIn?
        let chips: [ChipIn]
        let button: ButtonOut
        let chipsShown: [ChipOut]
        let inlineClear: Bool
        let rows: [RowOut]
        let subs: [String: SubOut]
        let keys: [[Step]]

        /// The menu as FilterMenu builds it from these props.
        var spec: FilterControls.Spec {
            FilterControls.spec(
                facets: facets.map { f in
                    FilterControls.Facet(
                        key: f.key, label: f.label,
                        options: f.options.map { FilterControls.FacetOption(id: $0.id, label: $0.label) },
                        selected: f.selected)
                },
                starred: starred,
                sort: sort.map { s in
                    FilterControls.SortMenu(
                        options: s.options.map { FilterControls.FacetOption(id: $0.id, label: $0.label) },
                        value: s.value, onChange: { _ in })
                },
                chips: chips.count)
        }
    }

    static func golden() throws -> Golden {
        try MetaOrderGoldens.load(Golden.self, "filter-controls")
    }

    static func name(_ spot: FilterControls.Spot) -> String {
        switch spot {
        case .button: "button"
        case .row(.facet(let key)): "facet:\(key)"
        case .row(.starred): "starred"
        case .row(.clear): "clear"
        case .option(let key, let id): "option:\(key):\(id)"
        }
    }

    static func name(_ action: FilterControls.Action) -> String {
        switch action {
        case .toggle(let key, let id): "toggle:\(key):\(id)"
        case .sort(let id): "sort:\(id)"
        case .starred: "starred"
        case .clear: "clear"
        }
    }

    static func key(_ name: String) -> FilterControls.Key? {
        switch name {
        case "up": .up
        case "down": .down
        case "left": .left
        case "right": .right
        case "escape": .escape
        case "activate": .activate
        default: nil
        }
    }

    @Test func goldensCoverEveryKindOfMenu() throws {
        let cases = try Self.golden().cases
        #expect(cases.count == 8)
        #expect(cases.contains { $0.chips.isEmpty } && cases.contains { $0.chips.count > 1 })
        #expect(cases.contains { $0.starred == true } && cases.contains { $0.starred == false } && cases.contains { $0.starred == nil })
        #expect(cases.contains { $0.sort == nil } && cases.contains { $0.sort != nil })
        // Keys the web ignores, and keys it answers.
        let steps = cases.flatMap { $0.keys.flatMap { $0 } }
        #expect(steps.contains { !$0.calls.isEmpty } && steps.contains { !$0.open })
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

    @Test func menuRowsAndOptions() throws {
        for c in try Self.golden().cases {
            let spec = c.spec
            let rows = FilterControls.rows(spec)
            #expect(rows.map { Self.name(.row($0)) } == c.rows.map(\.spot), "\(c.name)")
            for (row, web) in zip(rows, c.rows) {
                #expect(FilterControls.isEnabled(row, in: spec) == !web.disabled, "\(c.name) \(web.spot)")
                switch row {
                case .facet(let key):
                    let group = try #require(FilterControls.group(key, in: spec))
                    #expect(group.label == web.label, "\(c.name) \(key)")
                    #expect(FilterControls.value(group) == web.value, "\(c.name) \(key)")
                    #expect(web.checked == nil)
                case .starred:
                    #expect(web.label == "Starred" && web.value == nil)
                    #expect(spec.starred == web.checked, "\(c.name)")
                case .clear:
                    #expect(web.label == "Clear all" && web.value == nil && web.checked == nil)
                }
            }
            let facetKeys = rows.compactMap { row -> String? in
                if case .facet(let key) = row { return key }
                return nil
            }
            #expect(Set(c.subs.keys) == Set(facetKeys), "\(c.name)")
            for (key, web) in c.subs {
                let group = try #require(FilterControls.group(key, in: spec))
                #expect(group.label == web.name && group.heading == web.heading, "\(c.name) \(key)")
                #expect(group.options.map(\.label) == web.options.map(\.label), "\(c.name) \(key)")
                #expect(group.options.map { group.on.contains($0.id) } == web.options.map(\.checked), "\(c.name) \(key)")
            }
        }
    }

    @Test func keySequences() throws {
        for c in try Self.golden().cases {
            let spec = c.spec
            for (n, steps) in c.keys.enumerated() {
                var state = FilterControls.NavState()
                for (i, step) in steps.enumerated() {
                    let key = try #require(Self.key(step.key))
                    let outcome = FilterControls.press(key, state, in: spec)
                    if let outcome { state = outcome.state }
                    let label = "\(c.name), sequence \(n), step \(i) (\(step.key))"
                    #expect(state.open == step.open, "\(label)")
                    #expect(state.sub == step.sub, "\(label)")
                    #expect(Self.name(state.focus) == step.focus, "\(label)")
                    let calls = outcome?.action.map { [Self.name($0)] } ?? []
                    #expect(calls == step.calls, "\(label)")
                }
            }
        }
    }

    /// FilterControls.test.tsx: keyboard entry, nested navigation and disabled-item skipping.
    @Test func webKeyboardTest() {
        let spec = FilterControls.Spec(
            facets: [
                .init(key: "status", label: "Status", heading: "Filter by", options: [.init(id: "complete", label: "Complete")], on: []),
                .init(key: "difficulty", label: "Difficulty", heading: "Filter by", options: [.init(id: "easy", label: "Easy")], on: []),
            ],
            starred: nil, sort: nil, chips: 0)
        var state = FilterControls.NavState()
        func press(_ key: FilterControls.Key) -> FilterControls.Action? {
            let outcome = FilterControls.press(key, state, in: spec)
            if let outcome { state = outcome.state }
            return outcome?.action
        }
        _ = press(.down)
        #expect(state.focus == .row(.facet("status")))
        _ = press(.up)
        // Clear all is disabled (nothing on), so ↑ wraps past it to the last facet.
        #expect(state.focus == .row(.facet("difficulty")))
        _ = press(.right)
        #expect(press(.activate) == .toggle("difficulty", "easy"))
        _ = press(.escape)
        #expect(state.focus == .row(.facet("difficulty")))
        _ = press(.escape)
        #expect(state.focus == .button)
        #expect(!state.open)
    }
}
