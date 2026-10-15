import SwiftUI

// src/components/questions/FilterControls.tsx: the Question Bank's and Study Sessions' filters,
// built from system controls (FEATURES Q-13, Q-19, Q-20, Q-21).
//
// `FilterMenu`: the Filters button (a bordered button with the web's icon, "Filters" and the count
// of what's on), then the chips of what's on (bordered buttons with an ×) and, with more than
// one on, the inline Clear all. The button opens one presentation, a popover anchored to it whose
// content adapts to a sheet in compact width: a sheet with medium and large detents and a grabber on
// iPhone and in a compact iPad window, a popover on iPad and the Mac. Both show `FilterList`, a
// grouped list titled "Filters": each facet (Frequency, Difficulty, Score, or Status), Starred where
// the list has it, Sort by, then Clear all (destructive, disabled with nothing on). Options are
// Button rows with the web's icon and a check; tapping the one that's on turns its facet off (the
// caller's `onToggle`, QuestionBank's `toggledIn`), which a Picker can't do. Picking keeps it open.
// `FilterButtons` is the same facets, then Starred, as button-style toggles for the question page's
// Filters sheet. Either way one option per facet is on at a time.
//
// What moved vs the web, and why: the web's menu opens one facet's options at a time in a flyout
// (or inline below 1100 px); here every group is shown at once, so each option is one tap and the
// list needs no flyouts or key engine. System focus, hover, press and arrow-key navigation replace
// the web's hand-rolled ones. Each group's header is its facet's name (the web's "Filter by" would
// repeat), Sort's is "Sort by".
//
// Native touches: the system's Liquid Glass popover and sheet, `.sensoryFeedback(.selection)` on a
// pick, the badge's count rolls (`.numericText()`); chips fade in and out, none of it with Reduce
// Motion. `FilterFlow` is the one custom piece: SwiftUI has no wrapping layout.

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

    /// The button's accessible name: "Filters", or "Filters (2 on)".
    static func buttonLabel(on: Int) -> String {
        on > 0 ? "Filters (\(on) on)" : "Filters"
    }

    /// The inline Clear all shows after the chips when more than one is on.
    static func showsClearLink(chips: Int) -> Bool { chips > 1 }

    static func removeLabel(_ label: String) -> String { "Remove \(label)" }
}

// MARK: - Filters menu

/// The list page's filters: the Filters button opening every facet (plus Starred and Sort where the
/// list has them), and what's on beside it as removable chips, so the list never hides that it's
/// narrowed.
struct FilterMenu: View {
    let facets: [FilterControls.Facet]
    /// nil where a list can't be starred (Study Sessions); the group shows only with `onStarred`.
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false

    var body: some View {
        FilterFlow(spacing: 8) {
            filtersButton
            ForEach(chips) { chip in
                FilterChipButton(chip: chip).transition(.opacity)
            }
            if FilterControls.showsClearLink(chips: chips.count) {
                Button(action: onClear) {
                    Text(verbatim: "Clear all")
                        // The target, 44 pt on touch screens, is the label's frame.
                        #if os(iOS)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                        #endif
                }
                .buttonStyle(.borderless)
                .font(.inter(.regular, size: 12, relativeTo: .footnote))
                .tint(Color.muted)
                .transition(.opacity)
            }
        }
        // With Reduce Motion the row takes its new layout at once, as the web's does.
        .animation(reduceMotion ? nil : Motion.reveal, value: chips.map(\.key))
    }

    /// The web's outlined Filters button (FilterControls.tsx:303-311): 13 pt regular Ink inside a
    /// Control Border rule, no fill; Ink Strong with On Ink text while its list is open, the count's
    /// colours swapped. Only its colours change.
    private var filtersButton: some View {
        let on = chips.count
        return Button { open.toggle() } label: {
            Label {
                HStack(spacing: 6) {
                    Text(verbatim: "Filters")
                    if on > 0 {
                        Text(verbatim: "\(on)")
                            .font(.inter(.semibold, size: 10.5, relativeTo: .caption2))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(open ? Color.inkStrong : .onInk)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(open ? Color.onInk : .inkStrong, in: .capsule)
                            .transition(.opacity)
                    }
                }
            } icon: {
                // SlidersHorizontal, 14 px at a 2 stroke.
                MetaSymbol("lucide.sliders-horizontal", size: 14, weight: .medium)
            }
            .labelStyle(.chip)
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
        }
        .outlinedBox(fill: open ? .inkStrong : .page, rule: open ? .inkStrong : .controlBorder)
        .foregroundStyle(open ? Color.onInk : .ink)
        // Never squeezed: with too little room left beside the bank's toggles, the menu starts the
        // next line (ToolbarFlow), as the web's Filters button wraps.
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(Text(verbatim: FilterControls.buttonLabel(on: on)))
        .popover(isPresented: $open) {
            FilterList(
                facets: facets,
                starred: onStarred == nil ? nil : (starred ?? false),
                sort: sort,
                anyOn: !chips.isEmpty,
                onToggle: onToggle,
                onStarred: { onStarred?() },
                onClear: onClear)
                .presentationCompactAdaptation(.sheet)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }
}

/// A chip of what's on (here and in the question page's Browsing line), the web's Tab capsule.
/// Removable: the system's prominent capsule button in Tab, the whole chip its target ("Remove
/// Hard"); otherwise read only.
struct FilterChipButton: View {
    let chip: FilterControls.FilterChip

    var body: some View {
        if let remove = chip.remove {
            Button(action: remove) {
                HStack(spacing: 6) {
                    face
                    // X, 12 px at a 2.25 stroke.
                    MetaSymbol("xmark", size: 12, weight: .semibold)
                        .foregroundStyle(Color.iconMuted)
                }
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            // 44 pt on touch screens, as the web's chips there; the Mac keeps them small.
            #if os(iOS)
            .controlSize(.large)
            #else
            .controlSize(.small)
            #endif
            .tint(Color.tab)
            .foregroundStyle(Color.ink)
            .accessibilityLabel(Text(verbatim: FilterControls.removeLabel(chip.label)))
        } else {
            face
                .padding(.horizontal, 10)
                .frame(minHeight: 24)
                .background(Color.tab, in: .capsule)
        }
    }

    private var face: some View {
        HStack(spacing: 6) {
            if let icon = chip.icon { icon.accessibilityHidden(true) }
            Text(verbatim: chip.label)
        }
        .font(.inter(.regular, size: 12, relativeTo: .footnote))
        .foregroundStyle(Color.ink)
    }
}

/// The Filters list, the same in the iPhone sheet and the iPad and Mac popover.
private struct FilterList: View {
    let facets: [FilterControls.Facet]
    let starred: Bool?
    let sort: FilterControls.SortMenu?
    let anyOn: Bool
    let onToggle: (String, String) -> Void
    let onStarred: () -> Void
    let onClear: () -> Void

    @Environment(\.dismiss) private var dismiss
    /// The web's `size-4` header icons at a 1.75 stroke (QuestionBank.tsx:302-325), as MetaSymbol
    /// maps a web box to a symbol size.
    @ScaledMetric(relativeTo: .footnote) private var headerIcon: CGFloat = 14

    var body: some View {
        NavigationStack {
            Form {
                ForEach(facets) { f in
                    SwiftUI.Section {
                        ForEach(f.options) { o in
                            row(o.label, icon: o.icon, on: f.selected.contains(o.id)) { onToggle(f.key, o.id) }
                        }
                    } header: {
                        header(f.label, icon: f.icon)
                    }
                }
                if let starred {
                    SwiftUI.Section {
                        row("Starred", icon: AnyView(
                            Image(systemName: StudyMark.star.symbol(filled: starred))
                                .foregroundStyle(starred ? Color.markStar : .iconMuted)), on: starred, action: onStarred)
                    }
                }
                if let sort {
                    SwiftUI.Section {
                        ForEach(sort.options) { o in
                            row(o.label, icon: o.icon, on: o.id == sort.value) { sort.onChange(o.id) }
                        }
                    } header: {
                        // ArrowDownUp, mirrored as the bank's Sort chip draws it.
                        header("Sort by", icon: AnyView(Image(systemName: "arrow.up.arrow.down").scaleEffect(x: -1, y: 1)))
                    }
                }
                SwiftUI.Section {
                    Button(role: .destructive, action: onClear) {
                        Text(verbatim: "Clear all")
                            // The web's Level Hard, Icon Faint while nothing is on, not the system red.
                            .foregroundStyle(anyOn ? Color.levelHard : .iconFaint)
                    }
                    .disabled(!anyOn)
                }
            }
            .formStyle(.grouped)
            .textStyle(.body)
            .navigationTitle(Text(verbatim: "Filters"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
            }
        }
        // The popover's size on iPad and the Mac; the sheet ignores it.
        .frame(idealWidth: 340, idealHeight: 560)
        // A pick re-renders the list in the button row's chip animation; rows change in place.
        .transaction { $0.animation = nil }
        .sensoryFeedback(.selection, trigger: picks)
    }

    /// What's picked, so a change taps.
    private var picks: [String] {
        facets.flatMap(\.selected) + [sort?.value ?? "", starred == true ? "starred" : ""]
    }

    private func header(_ title: String, icon: AnyView?) -> some View {
        HStack(spacing: 6) {
            if let icon {
                icon
                    .font(.system(size: headerIcon, weight: .regular))
                    .foregroundStyle(Color.iconMuted)
                    .accessibilityHidden(true)
            }
            Text(verbatim: title)
        }
        .font(.inter(.medium, size: 11.5, relativeTo: .footnote))
        .foregroundStyle(Color.muted)
        .textCase(nil)
    }

    /// An option: its icon and label, a check when it's on.
    private func row(_ title: String, icon: AnyView?, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let icon {
                    Label { Text(verbatim: title) } icon: { icon }
                } else {
                    Text(verbatim: title)
                }
                Spacer(minLength: 0)
                Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .opacity(on ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Color.inkStrong)
            .contentShape(Rectangle())
        }
        #if os(macOS)
        // A Form draws a push button otherwise; the row is the target.
        .buttonStyle(.plain)
        #endif
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Filter buttons

/// The question page's filters: every facet's options as button-style toggles, then Starred. The
/// one on takes the brand fill; tapping it turns its facet off.
struct FilterButtons: View {
    let facets: [FilterControls.Facet]
    let starred: Bool
    let onToggle: (String, String) -> Void
    let onStarred: () -> Void

    var body: some View {
        FilterFlow(spacing: 8) {
            ForEach(facets) { f in
                // Its options wrap as they need to, so a facet never flips between a row and a column.
                FilterFlow(spacing: 6) { options(f) }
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
            .font(.inter(.medium, size: 12.5, relativeTo: .footnote))
            .tint(on ? color : Color.ink)
    }
}

// MARK: - Outlined box and chip label

extension View {
    /// The web's outlined box (`rounded-lg border`) on the system's prominent button, as
    /// `.pillButton(.secondary)` draws its pill: `fill` inside a 1 pt `rule`, with the system's
    /// press, hover and focus, the large control size on iPhone and iPad (the web's 44 pt touch
    /// rule). The caller colours the label. The bank's study toggles and Filters, and the drill's
    /// next-step rows.
    func outlinedBox(fill: Color, rule: Color) -> some View {
        buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: 8))
            #if os(iOS)
            .controlSize(.large)
            #endif
            .tint(fill)
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(rule)
                    .allowsHitTesting(false)
            }
    }
}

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

// MARK: - Layout

/// Lays the controls out left to right, centered on each line, and wraps them (the web's
/// `flex flex-wrap items-center`), here and in the question page's Browsing line. One wider than
/// the line gets the line's width.
struct FilterFlow: Layout {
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
