import SwiftUI

// src/components/questions/FilterControls.tsx: the Question Bank's and Study Sessions' filters.
// `FilterMenu` is the list pages' Filters button with its count badge, the removable chips of what's
// on and the inline Clear all (FEATURES Q-13, Q-19, Q-20, Q-21). `FilterButtons` is the same facets
// as segmented controls, then Starred, for the question page's Filters panel; `StarredToggle` is
// Starred alone. Either way one option per facet is on at a time: the caller's `onToggle` switches to
// the option picked, or turns the facet off when it was the one on (QuestionBank's `toggledIn`).
// The pure rules (button name, values, rows, keyboard) are `enum FilterControls`, which
// FilterControlsTests pins to the web's rendered menu (Apple/scripts/goldens/filter-controls.goldens.tsx).
//
// iPad and Mac (the web at Laptop L): the web's dropdown, in its look: the Filters button opens the
// menu (Frequency, Difficulty, Score with their current value under the name, then Starred where a
// list has it, Sort, a divider and Clear all, disabled with nothing on); a facet's options open to
// its side under "Filter by" / "Sort by" on hover, click or →, with a check on the one that's on.
// Picking keeps the menu open. The web's keys work: ↓/↑ on the button open it on the first/last row,
// ↓/↑ move and wrap, → opens a facet's options, ←/Escape step back, Escape closes and focus goes back
// to the button; disabled rows are skipped. The menu is a popover anchored to the button, so it
// closes on an outside press and opens upward when there's more room above, as the web's does; its
// rows and side panel are the web's, drawn on the popover's own Liquid Glass.
//
// iPhone (the web at 375 px): what moved. The web's phone menu drops from the toolbar and opens one
// facet's options at a time inside itself; here the Filters button opens a native sheet ("Filters",
// medium and large detents) that shows every group at once, so each option is one tap from the
// sheet: Frequency, Difficulty, Score, Starred where a list has it, Sort, then Clear all, in the web's
// order, rows, icons, checks and copy. Each group is headed by its facet's name in the style of the
// web's "Filter by" heading, since every group is open at once and that heading would repeat five
// times. Picking keeps the sheet open, as picking keeps the web's menu open; Close or a drag down
// dismisses it. The chips and the inline Clear all stay beside the button, unchanged; a whole chip
// is its remove target, 44 pt tall, as the web's is up to 900 px, and its × sits in the 44 pt wide
// box the web's touch rule gives it. `FilterButtons` keeps the web's phone layout: the segmented
// groups wrap onto lines, 44 pt tall, and stack their buttons at accessibility sizes.
//
// Native touches:
// - Liquid Glass chrome: the iPhone sheet is the system's (medium and large detents, a visible drag
//   indicator, its own glass background, Close in its toolbar); the iPad and Mac popover is the
//   system's with its own background (no painted Surface), holding the web's rows and the
//   options' side card.
// - A selection tap (`.sensoryFeedback(.selection)`) when a pick in the sheet changes the filters.
// - The badge's count rolls (`.contentTransition(.numericText())`); chips and the badge pop in with
//   a `Motion.reveal` spring, the rest of the row easing aside. Reduce Motion: no pop, no movement.
// - Hover on iPad and Mac: Row Tint on rows and the button, Ink Strong on a chip's ×.

// MARK: - Rules

/// What the menu shows and how its keys move, as plain values (no views), so they can be tested.
enum FilterControls {
    /// An option's id and label.
    struct Choice: Hashable, Sendable {
        let id: String
        let label: String
    }

    /// A facet, or the Sort, as the menu lists it: its options and the ids that are on. `heading`
    /// is its options' heading: "Filter by" for a facet, "Sort by" for Sort.
    struct MenuGroup: Hashable, Sendable {
        let key: String
        let label: String
        let heading: String
        let options: [Choice]
        let on: [String]
    }

    /// The whole menu: the facets, Starred (nil where the list can't be starred), the Sort (nil
    /// where the list has none) and how many chips are on.
    struct Spec: Hashable, Sendable {
        var facets: [MenuGroup]
        var starred: Bool?
        var sort: MenuGroup?
        var chips: Int
    }

    /// A row of the menu's first level: a facet or Sort (by key), Starred, or Clear all.
    enum Row: Hashable, Sendable {
        case facet(String)
        case starred
        case clear
    }

    /// Where keyboard focus is: the Filters button, a first-level row, or an option of a facet.
    enum Spot: Hashable, Sendable {
        case button
        case row(Row)
        case option(String, String)
    }

    /// The keys the menu answers; `activate` is Return or Space (the web's Enter click).
    enum Key: Hashable, Sendable {
        case up, down, left, right, escape, activate
    }

    /// What a key asks the list to do.
    enum Action: Hashable, Sendable {
        case toggle(String, String)
        case sort(String)
        case starred
        case clear
    }

    /// Whether the menu is open, whose options are open beside it, and where focus is.
    struct NavState: Hashable, Sendable {
        var open = false
        var sub: String? = nil
        var focus: Spot = .button
    }

    struct Outcome: Hashable, Sendable {
        var state: NavState
        var action: Action? = nil
    }

    static let sortKey = "sort"

    /// The button's accessible name: "Filters", or "Filters (2 on)".
    static func buttonLabel(on: Int) -> String {
        on > 0 ? "Filters (\(on) on)" : "Filters"
    }

    /// The inline Clear all shows after the chips when more than one is on.
    static func showsClearLink(chips: Int) -> Bool { chips > 1 }

    static func removeLabel(_ label: String) -> String { "Remove \(label)" }

    /// What a facet (or Sort) is set to, shown under its name: the first of its options that's on.
    static func value(_ group: MenuGroup) -> String? {
        group.options.first { group.on.contains($0.id) }?.label
    }

    /// The facet or Sort whose options open under `key` (a facet first, as the web's DOM order).
    static func group(_ key: String, in spec: Spec) -> MenuGroup? {
        spec.facets.first { $0.key == key } ?? (spec.sort?.key == key ? spec.sort : nil)
    }

    /// The first level in order: the facets, Starred, Sort, then Clear all.
    static func rows(_ spec: Spec) -> [Row] {
        spec.facets.map { .facet($0.key) }
            + (spec.starred == nil ? [] : [.starred])
            + (spec.sort.map { [.facet($0.key)] } ?? [])
            + [.clear]
    }

    /// Clear all is disabled with nothing on; every other row is always enabled.
    static func isEnabled(_ row: Row, in spec: Spec) -> Bool {
        row != .clear || spec.chips > 0
    }

    /// The web's `onKeyDown` (FilterControls.tsx:156-201) and the button's click: the state after
    /// `key` is pressed with focus at `state.focus`, and what to call; nil when the key does nothing.
    static func press(_ key: Key, _ state: NavState, in spec: Spec) -> Outcome? {
        var next = state
        let root = rows(spec).filter { isEnabled($0, in: spec) }.map(Spot.row)
        switch state.focus {
        case .button:
            switch key {
            case .up, .down:
                next.open = true
                if let target = key == .up ? root.last : root.first { next.focus = target }
                return Outcome(state: next)
            case .escape:
                return Outcome(state: NavState())
            case .activate:
                // A keyboard click opens the menu on its first row; a second one closes it.
                if state.open { return Outcome(state: NavState(open: false, sub: nil, focus: .button)) }
                next.open = true
                if let first = root.first { next.focus = first }
                return Outcome(state: next)
            case .left, .right:
                return nil
            }
        case .row(let row):
            guard state.open else { return nil }
            switch key {
            case .up, .down:
                if let target = step(root, from: state.focus, down: key == .down) { next.focus = target }
                return Outcome(state: next)
            case .right:
                guard case .facet(let k) = row else { return nil }
                // Focus moves into the options only when they open now (the web's effect on `sub`).
                if state.sub != k, let first = group(k, in: spec)?.options.first { next.focus = .option(k, first.id) }
                next.sub = k
                return Outcome(state: next)
            case .left:
                return nil
            case .escape:
                return Outcome(state: NavState())
            case .activate:
                switch row {
                case .facet(let k):
                    next.sub = state.sub == k ? nil : k
                    return Outcome(state: next)
                case .starred:
                    return Outcome(state: next, action: .starred)
                case .clear:
                    return Outcome(state: next, action: .clear)
                }
            }
        case .option(let k, let id):
            guard state.open else { return nil }
            switch key {
            case .up, .down:
                let items = (group(k, in: spec)?.options ?? []).map { Spot.option(k, $0.id) }
                if let target = step(items, from: state.focus, down: key == .down) { next.focus = target }
                return Outcome(state: next)
            case .right:
                return nil
            case .left, .escape:
                if state.sub == k {
                    next.focus = .row(.facet(k))
                    next.sub = nil
                    return Outcome(state: next)
                }
                return key == .escape ? Outcome(state: NavState()) : nil
            case .activate:
                let facet = spec.facets.contains { $0.key == k }
                return Outcome(state: next, action: facet ? .toggle(k, id) : .sort(id))
            }
        }
    }

    /// The next (or previous) item, wrapping: the web's `(i + 1) % n` and `(i + n - 1) % n`.
    private static func step(_ items: [Spot], from spot: Spot, down: Bool) -> Spot? {
        guard !items.isEmpty else { return nil }
        let i = items.firstIndex(of: spot) ?? -1
        let n = items.count
        return items[((i + (down ? 1 : n - 1)) % n + n) % n]
    }
}

// MARK: - Inputs

extension FilterControls {
    /// The web's `FacetOption`: an id, its label and an optional icon (TierIcon, DifficultyIcon…).
    struct FacetOption: Identifiable {
        let id: String
        let label: String
        var icon: AnyView? = nil

        init(id: String, label: String, icon: AnyView? = nil) {
            self.id = id
            self.label = label
            self.icon = icon
        }
    }

    /// The web's `Facet` (with the menu's `icon`): a set of options and the ids on.
    struct Facet: Identifiable {
        let key: String
        let label: String
        var icon: AnyView? = nil
        let options: [FacetOption]
        let selected: [String]
        var id: String { key }

        init(key: String, label: String, icon: AnyView? = nil, options: [FacetOption], selected: [String]) {
            self.key = key
            self.label = label
            self.icon = icon
            self.options = options
            self.selected = selected
        }
    }

    /// The web's `FilterChip`: what's on, shown beside the button; `remove` turns it off.
    struct FilterChip: Identifiable {
        let key: String
        let label: String
        var icon: AnyView? = nil
        var remove: (() -> Void)? = nil
        var id: String { key }

        init(key: String, label: String, icon: AnyView? = nil, remove: (() -> Void)? = nil) {
            self.key = key
            self.label = label
            self.icon = icon
            self.remove = remove
        }
    }

    /// The menu's Sort: its options, the one on, and what picking one does.
    struct SortMenu {
        let options: [FacetOption]
        let value: String
        let onChange: (String) -> Void

        init(options: [FacetOption], value: String, onChange: @escaping (String) -> Void) {
            self.options = options
            self.value = value
            self.onChange = onChange
        }
    }

    static func spec(facets: [Facet], starred: Bool?, sort: SortMenu?, chips: Int) -> Spec {
        Spec(
            facets: facets.map {
                MenuGroup(key: $0.key, label: $0.label, heading: "Filter by",
                      options: $0.options.map { Choice(id: $0.id, label: $0.label) }, on: $0.selected)
            },
            starred: starred,
            sort: sort.map {
                MenuGroup(key: sortKey, label: "Sort", heading: "Sort by",
                      options: $0.options.map { Choice(id: $0.id, label: $0.label) }, on: [$0.value])
            },
            chips: chips)
    }
}

// MARK: - Segmented buttons

/// Starred on its own, as a one-button segmented control.
struct StarredToggle: View {
    let on: Bool
    let onChange: () -> Void

    var body: some View {
        SegmentGroup(count: 1) { _ in
            Button(action: onChange) {
                HStack(spacing: 6) {
                    // The web's `.star-fill`: Mark Star with its fill when pressed.
                    // Off, it takes the button's own Ink (Ink Strong under the pointer).
                    MarkIcon(.star, size: 14, filled: on, fillColor: .markStarFill, lineWidth: 2)
                        .foregroundStyle(on ? AnyShapeStyle(Color.markStar) : AnyShapeStyle(ForegroundStyle()))
                    Text(verbatim: "Starred")
                }
            }
            .buttonStyle(SegmentStyle(on: on))
            .accessibilityAddTraits(on ? [.isToggle, .isSelected] : .isToggle)
        }
    }
}

/// Every facet as a segmented control (its buttons joined in one thin border, with dividers), then
/// Starred. A button that is narrowing the list takes the light green Report tint.
struct FilterButtons: View {
    let facets: [FilterControls.Facet]
    let starred: Bool
    let onToggle: (String, String) -> Void
    let onStarred: () -> Void

    var body: some View {
        FilterFlow(spacing: 8) {
            ForEach(facets) { f in
                SegmentGroup(count: f.options.count) { i in
                    let o = f.options[i]
                    let on = f.selected.contains(o.id)
                    Button { onToggle(f.key, o.id) } label: {
                        HStack(spacing: 6) {
                            if let icon = o.icon { icon }
                            Text(verbatim: o.label)
                        }
                    }
                    .buttonStyle(SegmentStyle(on: on))
                    .accessibilityAddTraits(on ? [.isToggle, .isSelected] : .isToggle)
                }
                .accessibilityLabel(Text(verbatim: f.label))
            }
            StarredToggle(on: starred, onChange: onStarred)
        }
    }
}

/// `.filter-options`: buttons side by side inside a 30 pt, 6 pt-radius Control Border outline, with
/// dividers between them. 44 pt tall on iPhone and iPad (the web's touch sizes); stacked at
/// accessibility text sizes, where a row of them can't fit.
private struct SegmentGroup<Item: View>: View {
    let count: Int
    let item: (Int) -> Item

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(count: Int, @ViewBuilder item: @escaping (Int) -> Item) {
        self.count = count
        self.item = item
    }

    var body: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            ForEach(0..<count, id: \.self) { i in
                item(i)
                    .frame(maxWidth: stacked ? .infinity : nil, alignment: .leading)
                    .overlay(alignment: stacked ? .top : .leading) {
                        if i > 0 {
                            Rectangle().fill(.controlBorder)
                                .frame(width: stacked ? nil : 1, height: stacked ? 1 : nil)
                                .accessibilityHidden(true)
                        }
                    }
            }
        }
        .clipShape(.rect(cornerRadius: 6))
        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.controlBorder, lineWidth: 1) }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
    }
}

private struct SegmentStyle: ButtonStyle {
    let on: Bool

    func makeBody(configuration: Configuration) -> some View {
        Interactive(configuration: configuration) { label, lit, focused in
            label
                .font(webFont(11.5, on ? .medium : .regular))
                .lineLimit(1)
                .foregroundStyle(on || lit ? Color.inkStrong : .ink)
                .padding(.horizontal, 10)
                .frame(minHeight: segmentHeight)
                .background(on ? Color(.report) : lit ? Color.row : Color.clear)
                // The web's inset ring: inside the joined border, so a neighbor doesn't cover it.
                .overlay { if focused { Rectangle().strokeBorder(.focus, lineWidth: 2) } }
                .contentShape(Rectangle())
                .motion(Motion.feedback, value: lit)
        }
    }
}

// MARK: - Filters menu

/// The list page's filters, in the style of a search app's filter menu: one Filters button opens a
/// menu of facets (plus Starred and Sort where the list has them), each opening its options. What's
/// on shows beside the button as removable chips, so the list never hides that it's narrowed.
struct FilterMenu: View {
    let facets: [FilterControls.Facet]
    /// nil where a list can't be starred (Study Sessions); the row shows only with `onStarred`.
    let starred: Bool?
    /// nil where a list has no sort (Study Sessions).
    let sort: FilterControls.SortMenu?
    let chips: [FilterControls.FilterChip]
    let onToggle: (String, String) -> Void
    let onStarred: (() -> Void)?
    let onClear: () -> Void

    init(
        facets: [FilterControls.Facet],
        starred: Bool? = nil,
        sort: FilterControls.SortMenu? = nil,
        chips: [FilterControls.FilterChip],
        onToggle: @escaping (String, String) -> Void,
        onStarred: (() -> Void)? = nil,
        onClear: @escaping () -> Void
    ) {
        self.facets = facets
        self.starred = starred
        self.sort = sort
        self.chips = chips
        self.onToggle = onToggle
        self.onStarred = onStarred
        self.onClear = onClear
    }

    @Environment(\.isRegularWidth) private var regular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false
    /// Which facet's options are open beside the menu.
    @State private var sub: String?
    /// Where keyboard focus goes next inside the menu.
    @State private var request: FilterControls.Spot?
    @FocusState private var buttonFocused: Bool

    private var spec: FilterControls.Spec {
        FilterControls.spec(facets: facets, starred: onStarred == nil ? nil : (starred ?? false), sort: sort, chips: chips.count)
    }

    var body: some View {
        let on = chips.count
        // The web's `enter-pop`: in only (chips and the badge leave at once), and none with Reduce Motion.
        let pop: AnyTransition = reduceMotion
            ? .identity : .asymmetric(insertion: .scale(scale: 0.92).combined(with: .opacity), removal: .identity)
        FilterFlow(spacing: 8) {
            trigger(on: on, pop: pop)
            ForEach(chips) { chip in
                ChipView(chip: chip).transition(pop)
            }
            if FilterControls.showsClearLink(chips: on) {
                Button(action: onClear) { Text(verbatim: "Clear all") }
                    .buttonStyle(ClearLinkStyle())
                    .transition(pop)
            }
        }
        // With Reduce Motion nothing moves: the row takes its new layout at once, as the web's does.
        .animation(reduceMotion ? nil : Motion.reveal, value: chips.map(\.key))
    }

    private func trigger(on: Int, pop: AnyTransition) -> some View {
        Button(action: tap) {
            HStack(spacing: 6) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
                Text(verbatim: "Filters")
                if on > 0 {
                    Text(verbatim: "\(on)")
                        .font(webFont(10.5, .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(open ? Color.inkStrong : .onInk)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(Capsule().fill(open ? Color.onInk : .inkStrong))
                        .transition(pop)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(TriggerStyle(open: open))
        // Focusable from the keyboard on iPad and the Mac too, as the web's button is.
        .focusable(interactions: .activate)
        .focusEffectDisabled()
        .focused($buttonFocused)
        .accessibilityLabel(Text(verbatim: FilterControls.buttonLabel(on: on)))
        .accessibilityValue(Text(verbatim: open ? "Expanded" : "Collapsed"))
        .onKeyPress(keys: [.downArrow, .upArrow, .escape, .return, .space]) { press in
            guard let key = Self.key(press.key) else { return .ignored }
            return handle(key, from: .button)
        }
        .popover(isPresented: popoverShown, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
            FilterMenuPanel(
                facets: facets, starred: spec.starred, sort: sort, spec: spec,
                sub: $sub, request: $request,
                onKey: { key, spot in handle(key, from: spot) },
                perform: perform)
                .presentationCompactAdaptation(.popover)
        }
        .sheet(isPresented: sheetShown) {
            FilterSheet(facets: facets, starred: spec.starred, sort: sort, spec: spec, perform: perform, close: close)
        }
    }

    private var popoverShown: Binding<Bool> {
        Binding { open && regular } set: { if !$0 { close() } }
    }

    private var sheetShown: Binding<Bool> {
        Binding { open && !regular } set: { if !$0 { close() } }
    }

    private func tap() {
        if open { close() } else { open = true }
    }

    private func close() {
        open = false
        sub = nil
        request = nil
    }

    private static func key(_ key: KeyEquivalent) -> FilterControls.Key? {
        switch key {
        case .downArrow: .down
        case .upArrow: .up
        case .leftArrow: .left
        case .rightArrow: .right
        case .escape: .escape
        case .return, .space: .activate
        default: nil
        }
    }

    /// Applies a key pressed at `spot` (FilterControls.press) to the menu and the list.
    private func handle(_ key: FilterControls.Key, from spot: FilterControls.Spot) -> KeyPress.Result {
        let state = FilterControls.NavState(open: open, sub: sub, focus: spot)
        guard let next = FilterControls.press(key, state, in: spec) else { return .ignored }
        if let action = next.action { perform(action) }
        if next.state.open {
            open = true
            sub = next.state.sub
        } else {
            close()
        }
        if next.state.focus == .button {
            buttonFocused = true
        } else if next.state.focus != spot {
            request = next.state.focus
        }
        return .handled
    }

    private func perform(_ action: FilterControls.Action) {
        switch action {
        case .toggle(let key, let id): onToggle(key, id)
        case .sort(let id): sort?.onChange(id)
        case .starred: onStarred?()
        case .clear: onClear()
        }
    }

    fileprivate static func key(for press: KeyPress) -> FilterControls.Key? { key(press.key) }
}

/// The menu on iPad and the Mac: the first level, and the open facet's options beside its row.
private struct FilterMenuPanel: View {
    let facets: [FilterControls.Facet]
    let starred: Bool?
    let sort: FilterControls.SortMenu?
    let spec: FilterControls.Spec
    @Binding var sub: String?
    @Binding var request: FilterControls.Spot?
    let onKey: (FilterControls.Key, FilterControls.Spot) -> KeyPress.Result
    let perform: (FilterControls.Action) -> Void

    @FocusState private var focus: FilterControls.Spot?
    @ScaledMetric(relativeTo: .footnote) private var rootWidth: CGFloat = 250
    @ScaledMetric(relativeTo: .footnote) private var subWidth: CGFloat = 220

    init(
        facets: [FilterControls.Facet], starred: Bool?, sort: FilterControls.SortMenu?, spec: FilterControls.Spec,
        sub: Binding<String?>, request: Binding<FilterControls.Spot?>,
        onKey: @escaping (FilterControls.Key, FilterControls.Spot) -> KeyPress.Result,
        perform: @escaping (FilterControls.Action) -> Void
    ) {
        self.facets = facets
        self.starred = starred
        self.sort = sort
        self.spec = spec
        _sub = sub
        _request = request
        self.onKey = onKey
        self.perform = perform
    }

    var body: some View {
        HStack(alignment: .subMenuTop, spacing: 4) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(facets) { f in
                    facetRow(key: f.key, label: f.label, icon: f.icon)
                }
                if let starred {
                    Button { perform(.starred) } label: {
                        RowLabel(title: "Starred", trailing: .check(starred), hasIcon: true) {
                            MarkIcon(.star, size: 16, filled: starred)
                                .foregroundStyle(starred ? Color.markStar : .iconMuted)
                        }
                    }
                    .buttonStyle(RowStyle())
                    .modifier(MenuItem(spot: .row(.starred), focus: $focus))
                    .onHover { if $0 { sub = nil } }
                    .accessibilityAddTraits(starred ? [.isToggle, .isSelected] : .isToggle)
                }
                if sort != nil {
                    facetRow(key: FilterControls.sortKey, label: "Sort", icon: AnyView(sortIcon))
                }
                Rectangle().fill(.cardBorder).frame(height: 1).padding(.vertical, 6).accessibilityHidden(true)
                Button { perform(.clear) } label: {
                    RowLabel(title: "Clear all", trailing: .empty, titleColor: spec.chips > 0 ? .levelHard : .iconFaint, hasIcon: false) { EmptyView() }
                }
                .buttonStyle(RowStyle())
                .disabled(spec.chips == 0)
                .modifier(MenuItem(spot: .row(.clear), focus: $focus))
                .onHover { if $0 { sub = nil } }
            }
            .padding(.vertical, 6)
            .frame(width: min(rootWidth, 400))

            if let sub, let group = FilterControls.group(sub, in: spec) {
                options(group)
                    .frame(width: min(subWidth, 360))
                    .alignmentGuide(.subMenuTop) { $0[.top] }
                    .transition(.opacity)
            }
        }
        .padding(.trailing, sub == nil ? 0 : 6)
        .motion(Motion.reveal, value: sub)
        .onKeyPress(keys: [.downArrow, .upArrow, .leftArrow, .rightArrow, .escape, .return, .space]) { press in
            guard let key = FilterMenu.key(for: press) else { return .ignored }
            // Opened by a click, focus is still the web's button: ↓/↑ go to the first/last row.
            return onKey(key, focus ?? .button)
        }
        .onChange(of: request, initial: true) { _, spot in
            guard let spot else { return }
            request = nil
            // On the next turn, once the popover's rows can take focus.
            Task { focus = spot }
        }
    }

    /// Lucide ArrowDownUp: the down arrow on the left, the up arrow on the right (SF's mirrored).
    private var sortIcon: some View {
        Image(systemName: "arrow.up.arrow.down")
            .font(.system(size: 13, weight: .medium))
            .scaleEffect(x: -1, y: 1)
    }

    /// A facet (or Sort) with what it's set to under its name, opening its options beside it.
    @ViewBuilder private func facetRow(key: String, label: String, icon: AnyView?) -> some View {
        let value = FilterControls.group(key, in: spec).flatMap { FilterControls.value($0) }
        let isOpen = sub == key
        let row = Button { sub = isOpen ? nil : key } label: {
            RowLabel(title: label, value: value, trailing: .chevron, hasIcon: true) {
                if let icon { icon.foregroundStyle(.iconMuted) }
            }
        }
        .buttonStyle(RowStyle(current: isOpen))
        .modifier(MenuItem(spot: .row(.facet(key)), focus: $focus))
        .onHover { if $0 { sub = key } }
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityValue(Text(verbatim: value ?? ""))
        // Only the open row sets where its options line up.
        if isOpen {
            row.alignmentGuide(.subMenuTop) { $0[.top] }
        } else {
            row
        }
    }

    /// A facet's options under "Filter by" (Sort's under "Sort by"), a check on the one on.
    private func options(_ group: FilterControls.MenuGroup) -> some View {
        let facet = facets.first { $0.key == group.key }
        let icons = facet?.options ?? sort?.options ?? []
        return VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: group.heading)
                .font(webFont(11.5, .medium))
                .foregroundStyle(.muted)
                .padding(.horizontal, 12)
                .padding(.top, 4)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            ForEach(group.options, id: \.id) { o in
                let on = group.on.contains(o.id)
                let icon = icons.first { $0.id == o.id }?.icon
                Button { perform(facet == nil ? .sort(o.id) : .toggle(group.key, o.id)) } label: {
                    RowLabel(title: o.label, trailing: .check(on), hasIcon: icon != nil) {
                        if let icon { icon }
                    }
                }
                .buttonStyle(RowStyle())
                .modifier(MenuItem(spot: .option(group.key, o.id), focus: $focus))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 12).fill(.surface))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.cardBorder, lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: group.label))
    }
}

/// A menu row that keyboard focus can land on (the web's `[data-item]`).
private struct MenuItem: ViewModifier {
    let spot: FilterControls.Spot
    var focus: FocusState<FilterControls.Spot?>.Binding

    func body(content: Content) -> some View {
        content
            .focusable(interactions: .activate)
            .focusEffectDisabled()
            .focused(focus, equals: spot)
    }
}

private extension VerticalAlignment {
    /// Lines a facet's options up with the top of its row, as the web's `top-0` beside it.
    enum SubMenuTop: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.top] }
    }
    static var subMenuTop: VerticalAlignment { VerticalAlignment(SubMenuTop.self) }
}

/// The filters on iPhone: every group's options at once, in the web's order, rows and copy.
private struct FilterSheet: View {
    let facets: [FilterControls.Facet]
    let starred: Bool?
    let sort: FilterControls.SortMenu?
    let spec: FilterControls.Spec
    let perform: (FilterControls.Action) -> Void
    let close: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(facets) { f in
                        if let group = FilterControls.group(f.key, in: spec) {
                            section(group, options: f.options)
                        }
                    }
                    if let starred {
                        Button { perform(.starred) } label: {
                            RowLabel(title: "Starred", trailing: .check(starred), hasIcon: true) {
                                MarkIcon(.star, size: 16, filled: starred)
                                    .foregroundStyle(starred ? Color.markStar : .iconMuted)
                            }
                        }
                        .buttonStyle(RowStyle())
                        .padding(.top, 6)
                        .accessibilityAddTraits(starred ? [.isToggle, .isSelected] : .isToggle)
                    }
                    if let sort, let group = spec.sort {
                        section(group, options: sort.options)
                    }
                    Rectangle().fill(.cardBorder).frame(height: 1).padding(.vertical, 6).accessibilityHidden(true)
                    Button { perform(.clear) } label: {
                        RowLabel(title: "Clear all", trailing: .empty, titleColor: spec.chips > 0 ? .levelHard : .iconFaint, hasIcon: false) { EmptyView() }
                    }
                    .buttonStyle(RowStyle())
                    .disabled(spec.chips == 0)
                }
                .padding(.vertical, 6)
            }
            .navigationTitle(Text(verbatim: "Filters"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark", action: close)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: spec)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// One facet (or Sort): its name in the style of the web's "Filter by" heading, then its options.
    private func section(_ group: FilterControls.MenuGroup, options: [FilterControls.FacetOption]) -> some View {
        let facet = spec.facets.contains { $0.key == group.key }
        return VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: group.label)
                .font(webFont(11.5, .medium))
                .foregroundStyle(.muted)
                .padding(.horizontal, 12)
                .padding(.top, 12)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            ForEach(options) { o in
                let on = group.on.contains(o.id)
                Button { perform(facet ? .toggle(group.key, o.id) : .sort(o.id)) } label: {
                    RowLabel(title: o.label, trailing: .check(on), hasIcon: o.icon != nil) {
                        if let icon = o.icon { icon }
                    }
                }
                .buttonStyle(RowStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Rows

/// A menu row: a 16 pt icon box, the label (13 pt Ink Strong) with its value under it (11.5 pt
/// Muted), then the facet's chevron or the option's check (kept in place, hidden, when off).
private struct RowLabel<Icon: View>: View {
    enum Trailing { case chevron, check(Bool), empty }

    let title: String
    let value: String?
    let trailing: Trailing
    let titleColor: Color
    /// The web draws the icon box on facet rows and Starred always, on options only with an icon.
    let hasIcon: Bool
    let icon: () -> Icon

    @ScaledMetric(relativeTo: .footnote) private var box: CGFloat = 16

    init(title: String, value: String? = nil, trailing: Trailing, titleColor: Color = .inkStrong, hasIcon: Bool,
         @ViewBuilder icon: @escaping () -> Icon) {
        self.title = title
        self.value = value
        self.trailing = trailing
        self.titleColor = titleColor
        self.hasIcon = hasIcon
        self.icon = icon
    }

    var body: some View {
        HStack(spacing: 10) {
            if hasIcon {
                icon()
                    .frame(width: box, height: box)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title)
                    .foregroundStyle(titleColor)
                if let value {
                    Text(verbatim: value)
                        .font(webFont(11.5))
                        .foregroundStyle(.muted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            switch trailing {
            case .chevron:
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            case .check(let on):
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.inkStrong)
                    .opacity(on ? 1 : 0)
                    .accessibilityHidden(true)
            case .empty:
                EmptyView()
            }
        }
        .font(webFont(13))
        .multilineTextAlignment(.leading)
    }
}

/// `row`: full width, 12 × 8 pt padding, Row Tint under the pointer, with keyboard focus, or while
/// its options are open (`current`). None on a disabled row. 44 pt tall on iPhone and iPad.
private struct RowStyle: ButtonStyle {
    var current = false

    func makeBody(configuration: Configuration) -> some View {
        Interactive(configuration: configuration) { label, lit, focused in
            label
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .leading)
                .background(Color.row.opacity(current || lit || focused ? 1 : 0))
                .contentShape(Rectangle())
                .motion(Motion.feedback, value: lit)
        }
    }
}

/// The Filters button: a 38 pt, 8 pt-radius Control Border outline with Ink text (Row Tint and Ink
/// Strong under the pointer), filled Ink Strong while open. 44 pt tall on iPhone and iPad.
private struct TriggerStyle: ButtonStyle {
    let open: Bool

    func makeBody(configuration: Configuration) -> some View {
        Interactive(configuration: configuration) { label, lit, focused in
            label
                .font(webFont(13))
                .foregroundStyle(open ? Color.onInk : lit ? .inkStrong : .ink)
                .padding(.horizontal, 12)
                .frame(minHeight: triggerHeight)
                .background {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(open ? Color.inkStrong : lit ? Color.row : Color.clear)
                        .overlay {
                            RoundedRectangle(cornerRadius: 8).strokeBorder(open ? Color.inkStrong : .controlBorder, lineWidth: 1)
                        }
                }
                // DESIGN.md's ring: 2 pt Progress Green, 3 pt outside, never animated.
                .overlay { if focused { RoundedRectangle(cornerRadius: 11).strokeBorder(.focus, lineWidth: 2).padding(-5) } }
                .contentShape(.rect(cornerRadius: 8))
                .motion(Motion.feedback, value: lit)
                .motion(Motion.feedback, value: open)
        }
    }
}

/// The inline Clear all: 12 pt Muted text, Ink Strong and underlined under the pointer, with a 44 pt
/// target on iPhone and iPad that doesn't change its look.
private struct ClearLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Interactive(configuration: configuration) { label, lit, focused in
            label
                .font(webFont(12))
                .underline(lit)
                .foregroundStyle(lit ? Color.inkStrong : .muted)
                .overlay { if focused { RoundedRectangle(cornerRadius: 4).strokeBorder(.focus, lineWidth: 2).padding(-5) } }
                .frame(minWidth: touchTarget, minHeight: touchTarget)
                .contentShape(Rectangle())
        }
    }
}

/// A chip of what's on: Tab fill, 26 pt capsule (10 pt in, 4 pt after the ×), 12 pt Ink label and
/// its × (Icon Muted, Ink Strong under the pointer). On iPhone and iPad the whole chip, 44 pt tall,
/// is the remove target.
private struct ChipView: View {
    let chip: FilterControls.FilterChip

    @State private var hovering = false
    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 26
    @ScaledMetric(relativeTo: .caption) private var xBox: CGFloat = 16

    init(chip: FilterControls.FilterChip) { self.chip = chip }

    var body: some View {
        if let remove = chip.remove {
            #if os(iOS)
            Button(action: remove) {
                face(x: true)
                    .modifier(CapsuleFocusRing())
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .onHover { hovering = $0 }
                .accessibilityLabel(Text(verbatim: FilterControls.removeLabel(chip.label)))
            #else
            face(x: false)
            #endif
        } else {
            face(x: false)
        }
    }

    private func face(x: Bool) -> some View {
        HStack(spacing: 6) {
            if let icon = chip.icon { icon.accessibilityHidden(true) }
            Text(verbatim: chip.label)
            if x {
                xmark
            } else if let remove = chip.remove {
                Button(action: remove) { xmark.modifier(CapsuleFocusRing()) }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .onHover { hovering = $0 }
                    .accessibilityLabel(Text(verbatim: FilterControls.removeLabel(chip.label)))
            }
        }
        .font(webFont(12))
        .foregroundStyle(.ink)
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .frame(minHeight: height)
        .background(Capsule().fill(.tab))
    }

    private var xmark: some View {
        Image(systemName: "xmark")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(hovering ? Color.inkStrong : .iconMuted)
            // The web's × is a 16 px circle, 44 px wide where its touch rule applies (iPhone, iPad).
            .frame(width: max(xBox, touchTarget), height: xBox)
            .contentShape(Capsule())
            .motion(Motion.feedback, value: hovering)
    }
}

// MARK: - Shared pieces

/// DESIGN.md's focus ring (the web's global `:focus-visible`): 2 pt Focus, 3 pt outside, following the
/// capsule or circle it rings. Reads the focus of the button whose label it's in.
private struct CapsuleFocusRing: ViewModifier {
    @Environment(\.isFocused) private var focused

    func body(content: Content) -> some View {
        content.overlay { if focused { Capsule().strokeBorder(.focus, lineWidth: 2).padding(-5) } }
    }
}

/// A button style's body with what the web's `hover:` and `focus-visible:` read: lit under the
/// pointer or a finger (when enabled), and whether it has keyboard focus.
private struct Interactive<Content: View>: View {
    let configuration: ButtonStyleConfiguration
    let content: (ButtonStyleConfiguration.Label, Bool, Bool) -> Content

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    init(configuration: ButtonStyleConfiguration,
         @ViewBuilder content: @escaping (ButtonStyleConfiguration.Label, Bool, Bool) -> Content) {
        self.configuration = configuration
        self.content = content
    }

    var body: some View {
        content(configuration.label, isEnabled && (hovering || configuration.isPressed), isFocused)
            .focusEffectDisabled()
            .onHover { hovering = $0 }
    }
}

/// Inter at one of the web's exact sizes, scaling with Dynamic Type.
private func webFont(_ size: CGFloat, _ weight: TextStyle.Weight = .regular) -> Font {
    .custom(weight.postScriptName, size: size, relativeTo: .footnote)
}

#if os(macOS)
private let touchTarget: CGFloat = 0
private let triggerHeight: CGFloat = 38
private let rowHeight: CGFloat = 0
private let segmentHeight: CGFloat = 30
#else
private let touchTarget: CGFloat = 44
private let triggerHeight: CGFloat = 44
private let rowHeight: CGFloat = 44
private let segmentHeight: CGFloat = 44
#endif

/// Lays the controls out left to right, centered on each line, and wraps them (the web's
/// `flex flex-wrap items-center`). One wider than the line gets the line's width.
private struct FilterFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, arrange(bounds.width, subviews).frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var lines: [[(index: Int, size: CGSize)]] = [[]]
        var lineWidth: CGFloat = 0
        for (index, view) in subviews.enumerated() {
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if lineWidth > 0 && lineWidth + size.width > width {
                lines.append([])
                lineWidth = 0
            }
            lines[lines.count - 1].append((index: index, size: size))
            lineWidth += size.width + spacing
        }
        var frames = Array(repeating: CGRect.zero, count: subviews.count)
        var y: CGFloat = 0, widest: CGFloat = 0
        for line in lines where !line.isEmpty {
            let height = line.map { $0.size.height }.max() ?? 0
            var cursor: CGFloat = 0
            for item in line {
                frames[item.index] = CGRect(x: cursor, y: y + (height - item.size.height) / 2, width: item.size.width, height: item.size.height)
                cursor += item.size.width + spacing
            }
            widest = max(widest, cursor - spacing)
            y += height + spacing
        }
        return (frames, CGSize(width: max(widest, 0), height: max(y - spacing, 0)))
    }
}

// MARK: - Preview

/// The Question Bank's Filters with its real facets, sorts and labels, driving a QuestionView.
private struct FilterControlsPreview: View {
    @State private var view = QuestionView()

    private typealias Option = FilterControls.FacetOption

    private var facets: [FilterControls.Facet] {
        [
            FilterControls.Facet(
                key: "tiers", label: "Frequency", icon: AnyView(Image(systemName: "flame")),
                options: QuestionMeta.LIST_TIERS.map { t in Option(id: t.id.rawValue, label: t.label, icon: AnyView(TierIcon(tier: t.id))) },
                selected: view.tiers.map { $0.rawValue }),
            FilterControls.Facet(
                key: "difficulties", label: "Difficulty", icon: AnyView(Image(systemName: "chart.bar")),
                options: QuestionMeta.DIFFICULTIES.map { d in Option(id: d.id.rawValue, label: d.label, icon: AnyView(DifficultyIcon(level: d.id))) },
                selected: view.difficulties.map { $0.rawValue }),
            FilterControls.Facet(
                key: "scores", label: "Score", icon: AnyView(Image(systemName: "gauge.with.dots.needle.33percent")),
                options: QuestionMeta.SCORE_BANDS.map { b in Option(id: b.id.rawValue, label: b.label, icon: AnyView(ScoreDot(band: b.id))) },
                selected: view.scores.map { $0.rawValue }),
        ]
    }

    private var chips: [FilterControls.FilterChip] {
        var chips: [FilterControls.FilterChip] = []
        for t in view.tiers {
            if let label = QuestionMeta.TIER_LABEL[t]?.label {
                chips.append(FilterControls.FilterChip(key: "tier", label: label, remove: { view.tiers = [] }))
            }
        }
        for d in view.difficulties {
            if let label = QuestionMeta.DIFFICULTIES.first(where: { $0.id == d })?.label {
                chips.append(FilterControls.FilterChip(key: "difficulty", label: label, remove: { view.difficulties = [] }))
            }
        }
        for b in view.scores {
            if let band = QuestionMeta.SCORE_BANDS.first(where: { $0.id == b }) {
                let label = band.id == .none ? band.label : "Score \(band.label)"
                chips.append(FilterControls.FilterChip(key: "score", label: label, remove: { view.scores = [] }))
            }
        }
        if view.sort != .number, let label = QuestionMeta.SORTS.first(where: { $0.id == view.sort })?.label {
            chips.append(FilterControls.FilterChip(key: "sort", label: label, remove: { view.sort = .number }))
        }
        return chips
    }

    /// QuestionBank's `toggledIn`: the option alone, or nothing if it was already on.
    private func toggle(_ key: String, _ id: String) {
        switch key {
        case "tiers": view.tiers = view.tiers.map { $0.rawValue } == [id] ? [] : [QuestionMeta.ListTier(rawValue: id)].compactMap { $0 }
        case "difficulties": view.difficulties = view.difficulties.map { $0.rawValue } == [id] ? [] : [Difficulty(rawValue: id)].compactMap { $0 }
        default: view.scores = view.scores.map { $0.rawValue } == [id] ? [] : [QuestionMeta.ScoreBand(rawValue: id)].compactMap { $0 }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            FilterMenu(
                facets: facets,
                sort: FilterControls.SortMenu(
                    options: QuestionMeta.SORTS.map { Option(id: $0.id.rawValue, label: $0.label) },
                    value: view.sort.rawValue,
                    onChange: { view.sort = QuestionMeta.SortId(rawValue: $0) ?? .number }),
                chips: chips,
                onToggle: toggle,
                onClear: {
                    view.tiers = []
                    view.difficulties = []
                    view.scores = []
                    view.tags = []
                    view.starred = false
                    view.concept = nil
                    view.sort = .number
                })
            FilterButtons(facets: facets, starred: view.starred, onToggle: toggle, onStarred: { view.starred.toggle() })
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.page)
    }
}

#Preview {
    FilterControlsPreview()
}
