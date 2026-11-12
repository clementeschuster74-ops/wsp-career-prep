import SwiftUI

// src/components/questions/FilterControls.tsx: the Question Bank's and Study Sessions' filters,
// built from system controls (FEATURES Q-13, Q-19, Q-20, Q-21).
//
// `FilterMenu`: the Filters button (the shared outline's box with the web's sliders icon alone, a
// Prep Cyan dot while anything is on), then what's on as glyphs on Brand Soft squares, each taking
// its filter off. The button opens one presentation, a popover anchored to it whose
// content adapts to a sheet in compact width: a sheet with medium and large detents and a grabber on
// iPhone and in a compact iPad window, a popover on iPad and the Mac. Both show `FilterList`, a
// grouped list titled "Filters": each facet (Frequency, Difficulty, Score, or Status), Sort by,
// then Clear filters (destructive, disabled with nothing on). Options are Button rows with the
// web's icon, the chosen ones bold Prep Cyan on Brand Soft with no check; tapping one adds it to
// its facet, tapping one that's on takes it out (the caller's `onToggle`, QuestionBank's
// `toggleIn`), which a Picker can't do.
// Every facet is multi-select: options within a facet add up, facets narrow together. Picking keeps
// it open. `FilterButtons` is the same facets, then Starred, as button-style toggles for the
// question page's Filters sheet.
//
// What moved vs the web, and why: the web's menu opens one facet's options at a time in a flyout
// (or inline below 1100 px); here every group is shown at once, so each option is one tap and the
// list needs no flyouts or key engine. System focus, hover, press and arrow-key navigation replace
// the web's hand-rolled ones. Each group's header is its facet's name (the web's "Filter by" would
// repeat), Sort's is "Sort by".
//
// Native touches: the system's Liquid Glass popover and sheet, `.sensoryFeedback(.selection)` on a
// pick, the badge's count rolls (`.numericText()`); chips fade in and out, none of it with Reduce
// Motion. The wrapping lines are the shared `Flow`.

// MARK: - Inputs and copy

enum FilterControls {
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

    /// The button's accessible name: "Filters", or "Filters, 2 active".
    static func buttonLabel(on: Int) -> String {
        on > 0 ? "Filters, \(on) active" : "Filters"
    }

    static func removeLabel(_ label: String) -> String { "Remove \(label)" }
}

// MARK: - Filters menu

/// The list page's filters: the Filters button opening every facet (plus Sort where the list has
/// one), and what's on beside it as removable chips, so the list never hides that it's
/// narrowed. With a `lead` (the bank's count on iPhone, the design prototype's count bar), the
/// lead and Filters share a line at either end and the chips go on the lines under it.
struct FilterMenu: View {
    let facets: [FilterControls.Facet]
    /// nil where a list has no sort (Study Sessions).
    let sort: FilterControls.SortMenu?
    let chips: [FilterControls.FilterChip]
    let onToggle: (String, String) -> Void
    let onClear: () -> Void
    let lead: AnyView?
    /// iPhone's search field, beside the Filters button (Figma 10); `lead` and the chips follow.
    let beside: AnyView?

    init(
        facets: [FilterControls.Facet],
        sort: FilterControls.SortMenu? = nil,
        chips: [FilterControls.FilterChip],
        onToggle: @escaping (String, String) -> Void,
        onClear: @escaping () -> Void,
        lead: AnyView? = nil,
        beside: AnyView? = nil
    ) {
        self.facets = facets
        self.sort = sort
        self.chips = chips
        self.onToggle = onToggle
        self.onClear = onClear
        self.lead = lead
        self.beside = beside
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false

    var body: some View {
        Group {
            if let beside {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        beside
                        filtersButton
                    }
                    if let lead { lead }
                    if !chips.isEmpty {
                        Flow(spacing: 8) { chipItems }
                    }
                }
            } else if let lead {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        lead
                        Spacer(minLength: 0)
                        filtersButton
                    }
                    if !chips.isEmpty {
                        Flow(spacing: 8) { chipItems }
                    }
                }
            } else {
                Flow(spacing: 8) {
                    filtersButton
                    chipItems
                }
            }
        }
        // With Reduce Motion the row takes its new layout at once, as the web's does.
        .animation(reduceMotion ? nil : Motion.reveal, value: chips.map(\.key))
    }

    /// What's on, each as its glyph (or its words, with no glyph); the menu's Clear filters takes
    /// them all off.
    @ViewBuilder private var chipItems: some View {
        ForEach(chips) { chip in
            FilterChipButton(chip: chip).transition(.opacity)
        }
    }

    /// The Filters button: SlidersHorizontal alone, a plain glyph in a 44 pt target (no box: the
    /// owner bans boxed icons, 2026-11-11), Ink; with filters on, Prep Cyan with how many beside it.
    /// It looks the same while its list is open. The words are its tooltip and name.
    private var filtersButton: some View {
        let on = chips.count
        return Button { open.toggle() } label: {
            filtersGlyph(on: on)
        }
        #if os(iOS)
        .buttonStyle(.borderless)
        #else
        // The Mac's toolbar keeps the web's Control Border box, page at rest.
        .outlineButton(.box, fill: .page, border: .controlBorder)
        #endif
        .help("Filters")
        // Never squeezed: with too little room left beside the bank's toggles, the menu starts the
        // next line (ToolbarFlow), as the web's Filters button wraps.
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(Text(verbatim: FilterControls.buttonLabel(on: on)))
        .popover(isPresented: $open) {
            FilterList(
                facets: facets,
                sort: sort,
                anyOn: !chips.isEmpty,
                onToggle: onToggle,
                onClear: onClear)
                .presentationCompactAdaptation(.sheet)
                .presentationDragIndicator(.visible)
        }
    }

    /// The Filters glyph, and with filters on how many, in Prep Cyan medium; the count rolls to
    /// its new number (a fade with Reduce Motion). Both scale with the text, the glyph square.
    private func filtersGlyph(on: Int) -> some View {
        HStack(spacing: Space.hair) {
            MetaSymbol("lucide.sliders-horizontal", size: 20, weight: .regular)
            if on > 0 {
                Text(verbatim: on.formatted())
                    .font(.inter(.medium, size: 15, relativeTo: .callout))
                    .monospacedDigit()
                    .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(on)))
                    .transition(.opacity)
            }
        }
        .foregroundStyle(on > 0 ? Color.brand : .ink)
        .motion(Motion.control, value: on)
        #if os(iOS)
        .padding(.horizontal, on > 0 ? Space.tight : 0)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(.rect)
        #endif
    }
}

/// A filter that's on (here and in the question page's Browsing line), the web's `FilterItem`: its
/// glyph alone on a 30 pt Brand Soft square, its words the tooltip and name; a filter with no glyph
/// (a search) keeps its words. Removable: the whole item takes it off ("Remove Hard"), 44 pt on
/// touch screens; otherwise it only reports.
struct FilterChipButton: View {
    let chip: FilterControls.FilterChip

    var body: some View {
        if let remove = chip.remove {
            Button(action: remove) {
                face(removable: true)
                    #if os(iOS)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
                    #endif
            }
            .buttonStyle(.borderless)
            .help(FilterControls.removeLabel(chip.label))
            .accessibilityLabel(Text(verbatim: FilterControls.removeLabel(chip.label)))
        } else {
            face(removable: false)
                .help(chip.label)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: chip.label))
        }
    }

    @ViewBuilder private func face(removable: Bool) -> some View {
        Group {
            if let icon = chip.icon {
                icon
                    .accessibilityHidden(true)
                    .frame(width: 30, height: 30)
            } else {
                HStack(spacing: 6) {
                    Text(verbatim: chip.label)
                    if removable {
                        // X, 12 px at a 2.25 stroke.
                        MetaSymbol("lucide.x", size: 12, weight: .semibold).foregroundStyle(Color.iconMuted)
                    }
                }
                .padding(.horizontal, 10)
                .frame(minHeight: 30)
            }
        }
        .font(.inter(.regular, size: 13, relativeTo: .footnote))
        .foregroundStyle(Color.inkStrong)
        .background(Color.brandSoft, in: RoundedRectangle(cornerRadius: 6))
    }
}

/// The Filters list, the same in the iPhone sheet and the iPad and Mac popover: a title row with the
/// close circle, then each facet (Frequency, Difficulty, Score) and Sort by under its heading,
/// set apart by space alone (no card inside the sheet), then Clear filters once anything is on.
/// An option that's on is bold Prep Cyan on Brand Soft, with no check (the Chosen Option Rule);
/// its glyph is drawn at the row text's size. The sheet opens as tall as it all is when that fits
/// in half the screen, else down to the end of the last group that does, never through a row.
private struct FilterList: View {
    let facets: [FilterControls.Facet]
    let sort: FilterControls.SortMenu?
    let anyOn: Bool
    let onToggle: (String, String) -> Void
    let onClear: () -> Void

    @Environment(\.dismiss) private var dismiss
    /// The glyph column, as wide as the row text's glyphs, so every label starts at one edge.
    @ScaledMetric(relativeTo: .footnote) private var glyphColumn: CGFloat = 22

    /// The screen's height (the sheet's bottom edge, whatever its detent), the sheet's height and
    /// the list's, whose difference is the header over the list.
    @State private var screen: CGFloat = 0
    @State private var sheet: CGFloat = 0
    /// The sheet's bottom safe area: a height detent leaves it out, and the list shows through it.
    @State private var bottom: CGFloat = 0
    @State private var viewport: CGFloat = 0
    /// Where each group ends in the list, and the list's whole height.
    @State private var ends: [Int: CGFloat] = [:]
    @State private var content: CGFloat = 0
    @State private var detent: PresentationDetent = .medium

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.loose) {
                    ForEach(Array(facets.enumerated()), id: \.element.id) { i, f in
                        group(f.label, index: i) {
                            ForEach(f.options) { o in
                                row(o.label, icon: o.icon, on: f.selected.contains(o.id)) { onToggle(f.key, o.id) }
                            }
                        }
                    }
                    if let sort {
                        group("Sort by", index: facets.count) {
                            ForEach(sort.options) { o in
                                row(o.label, icon: o.icon, on: o.id == sort.value) { sort.onChange(o.id) }
                            }
                        }
                    }
                    if anyOn {
                        Button(role: .destructive, action: onClear) {
                            Text(verbatim: "Clear filters").foregroundStyle(Color.weak)
                        }
                        .pillButton(.quiet)
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, Space.tight)
                .padding(.bottom, Space.loose)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { content = $0 }
                .coordinateSpace(.named(Self.space))
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewport = $0 }
            .background(.page)
            .sheetHeader("Filters") { dismiss() }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sheet = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { screen = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottom = $0 }
        // The popover's size on iPad and the Mac; the sheet ignores it.
        .frame(idealWidth: 340, idealHeight: 560)
        .presentationDetents(detents, selection: $detent)
        .onChange(of: fitted) { detent = fitted }
        // A pick re-renders the list in the button row's chip animation; rows change in place.
        .transaction { $0.animation = nil }
        .sensoryFeedback(.selection, trigger: picks)
    }

    nonisolated private static let space = "filter-list"

    /// The first detent: everything when it fits in half the screen; else down to the end of the
    /// last group that does, a little space under it. Medium until the sheet has been measured.
    private var fitted: PresentationDetent {
        let room = screen / 2, chrome = sheet - viewport
        guard room > 0, viewport > 0, content > 0 else { return .medium }
        let all = chrome + content - bottom
        if all <= room { return .height(all) }
        return ends.values.filter { chrome + $0 + Space.base <= room }.max().map { .height(chrome + $0 + Space.base - bottom) } ?? .medium
    }

    /// The first detent and the full height, or the first alone when it holds everything.
    private var detents: Set<PresentationDetent> {
        fitted == .height(sheet - viewport + content - bottom) ? [fitted] : [fitted, .large]
    }

    /// What's picked, so a change taps.
    private var picks: [String] {
        facets.flatMap(\.selected) + [sort?.value ?? ""]
    }

    /// A facet's heading over its options, its end measured for the first detent.
    private func group<Rows: View>(_ title: String, index: Int, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: Space.hair) {
            Text(verbatim: title)
                .textStyle(.title1)
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, Space.gutter)
            VStack(spacing: 0) { rows() }
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).maxY } action: { ends[index] = $0 }
    }

    /// An option: its glyph and label across the sheet; when it's on, bold Prep Cyan on a Brand Soft
    /// band, no check (the app's chosen-option style, as `ChoiceRow`).
    private func row(_ title: String, icon: AnyView?, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Space.snug) {
                Group {
                    if let icon { icon } else { Color.clear }
                }
                .frame(width: glyphColumn)
                .accessibilityHidden(true)
                Text(verbatim: title)
                    .textStyle(on ? .title : .bodyMedium)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(on ? Color.brand : .inkStrong)
            .padding(.horizontal, Space.gutter)
            .padding(.vertical, Space.tight)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(on ? Color.brandSoft : .clear, in: Rectangle())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Filter buttons

/// The question page's filters: every facet's options as button-style toggles, then Starred. Those
/// on take the brand fill; tapping one adds or removes it.
struct FilterButtons: View {
    let facets: [FilterControls.Facet]
    let starred: Bool
    let onToggle: (String, String) -> Void
    let onStarred: () -> Void

    var body: some View {
        Flow(spacing: 8) {
            ForEach(facets) { f in
                // Its options wrap as they need to, so a facet never flips between a row and a column.
                Flow(spacing: 6) { options(f) }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: f.label))
            }
            toggle(on: starred, color: .star, action: onStarred) {
                Label { Text(verbatim: "Starred") } icon: { StarMark(on: starred) }
            }
        }
    }

    @ViewBuilder private func options(_ f: FilterControls.Facet) -> some View {
        ForEach(f.options) { o in
            toggle(on: f.selected.contains(o.id), color: .brand, action: { onToggle(f.key, o.id) }) {
                if let icon = o.icon {
                    Label { Text(verbatim: o.label) } icon: { icon }
                } else {
                    Text(verbatim: o.label)
                }
            }
        }
    }

    private func toggle<L: View>(on: Bool, color: Color, action: @escaping () -> Void, @ViewBuilder label: () -> L) -> some View {
        Toggle(isOn: Binding(get: { on }, set: { _ in action() }), label: label)
            .toggleStyle(.button)
            .buttonStyle(.bordered)
            #if os(iOS)
            .controlSize(.large)
            #endif
            // One weight on and off: the fill shows the change, and the label never widens.
            .font(.inter(.medium, size: 13, relativeTo: .footnote))
            .tint(on ? color : Color.ink)
    }
}

// MARK: - Chip label

/// A Label as the web's chips and buttons lay theirs out: the icon, then the title `gap-1.5`
/// (6 pt) after it. In a List row `.titleAndIcon` keeps the row's icon column, a wide gap, and the
/// automatic style draws only the icon.
struct ChipLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon
            configuration.title
        }
    }
}

extension LabelStyle where Self == ChipLabelStyle {
    static var chip: ChipLabelStyle { ChipLabelStyle() }
}

// MARK: - Preview

/// The Question Bank's Filters with its real facets, sorts and labels, driving a QuestionView.
private struct FilterControlsPreview: View {
    @State private var view = QuestionView()

    private typealias Option = FilterControls.FacetOption

    private var facets: [FilterControls.Facet] {
        [
            FilterControls.Facet(
                key: "tiers", label: "Frequency", icon: AnyView(MetaSymbol("lucide.flame", size: 16, weight: .semibold)),
                options: QuestionMeta.LIST_TIERS.map { t in Option(id: t.id.rawValue, label: t.label, icon: AnyView(TierIcon(tier: t.id))) },
                selected: view.tiers.map { $0.rawValue }),
            FilterControls.Facet(
                key: "difficulties", label: "Difficulty", icon: AnyView(MetaSymbol("lucide.chart-no-axes-column-increasing", size: 16, weight: .semibold)),
                options: QuestionMeta.DIFFICULTIES.map { d in Option(id: d.id.rawValue, label: d.label, icon: AnyView(DifficultyIcon(level: d.id))) },
                selected: view.difficulties.map { $0.rawValue }),
            FilterControls.Facet(
                key: "scores", label: "Score", icon: AnyView(MetaSymbol("lucide.gauge", size: 16, weight: .semibold)),
                options: QuestionMeta.SCORE_BANDS.map { b in Option(id: b.id.rawValue, label: b.label, icon: AnyView(ScoreDot(band: b.id))) },
                selected: view.scores.map { $0.rawValue }),
        ]
    }

    private var chips: [FilterControls.FilterChip] {
        var chips: [FilterControls.FilterChip] = []
        for t in view.tiers {
            if let label = QuestionMeta.TIER_LABEL[t]?.label {
                chips.append(FilterControls.FilterChip(key: "tier-\(t.rawValue)", label: label, remove: { view.tiers.removeAll { $0 == t } }))
            }
        }
        for d in view.difficulties {
            if let label = QuestionMeta.DIFFICULTIES.first(where: { $0.id == d })?.label {
                chips.append(FilterControls.FilterChip(key: d.rawValue, label: label, remove: { view.difficulties.removeAll { $0 == d } }))
            }
        }
        for b in view.scores {
            if let band = QuestionMeta.SCORE_BANDS.first(where: { $0.id == b }) {
                let label = band.id == .none ? band.label : "Score \(band.label)"
                chips.append(FilterControls.FilterChip(key: "score-\(b.rawValue)", label: label, remove: { view.scores.removeAll { $0 == b } }))
            }
        }
        if view.sort != .number, let label = QuestionMeta.SORTS.first(where: { $0.id == view.sort })?.label {
            chips.append(FilterControls.FilterChip(key: "sort", label: label, remove: { view.sort = .number }))
        }
        return chips
    }

    /// QuestionBank's `toggleIn`: the option added, or taken out if it was already on.
    private func toggle(_ key: String, _ id: String) {
        QuestionBank.toggling(key, id, in: &view)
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
