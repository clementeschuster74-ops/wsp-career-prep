import SwiftUI

// src/components/applications/Applications.tsx's table, on iPad and the Mac: the web's spreadsheet,
// as the website at Laptop L. Ten columns under a navy heading row that stays at the top while the
// rows scroll (PinnedHeader.tsx), the tiers as black bands that fold, rows striped Surface and Row
// with hairlines between cells, the status column pinned at the left while the table scrolls
// sideways. A firm with several postings folds the rest under its row.
//
// Custom view, and why: SwiftUI's `Table` can't color its heading row or band its sections, fold a
// section, or pin a column, and on iPad it drops to one column when the window narrows; the
// tracker's look (Trackr's) is the website's content, so it is drawn with stacks in one scroll view
// that scrolls both ways, the heading row a pinned section header. What changed from the web: cell
// text wraps rather than widening its column (the Whole Words Rule), and the status column's menu
// is the system's.

struct ApplicationsTable: View {
    let groups: [ApplicationsLogic.Group]
    let program: ApplicationProgram
    @Binding var folds: [Firms.GroupID: Bool]

    @Environment(ApplicationsStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How far the table has scrolled sideways, so the status column can stay at the left.
    @State private var scrollX: CGFloat = 0
    @State private var viewport: CGFloat = 0
    @State private var expanded: Set<String> = []
    /// Column widths grow with the reading size.
    @ScaledMetric(relativeTo: .subheadline) private var unit: CGFloat = 1

    static let columns = [
        "My status", "Company name", "Program name", "Opens", "Closes", "Latest stage", "Locations",
        "Last year", "Materials", "Notes",
    ]

    /// The web's widths: the status 224 px; the rest as wide as their content needs at the web's
    /// size; Notes takes what is left of a wide window.
    private var widths: [CGFloat] {
        let fixed: [CGFloat] = [224, 190, 230, 96, 96, 140, 140, 96, 92].map { $0 * unit }
        return fixed + [max(220 * unit, viewport - fixed.reduce(0, +) - 2)]
    }

    var body: some View {
        let widths = widths
        ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    ForEach(groups) { group in
                        let open = !(folds[group.id] ?? false)
                        band(group, open: open, width: widths.reduce(0, +))
                        if open {
                            ForEach(Array(group.rows.enumerated()), id: \.element.id) { index, row in
                                tableRow(row, striped: index % 2 == 1, widths: widths)
                                    .transition(.opacity)
                            }
                        }
                    }
                } header: {
                    heading(widths)
                }
            }
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.cardBorder) }
            .clipShape(.rect(cornerRadius: 8))
            .padding(.bottom, 32)
        }
        .scrollIndicators(.automatic)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x + $0.contentInsets.leading } action: { _, x in
            scrollX = max(0, x)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewport = $0 }
    }

    // MARK: Heading and bands

    private func heading(_ widths: [CGFloat]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(Self.columns.enumerated()), id: \.offset) { i, title in
                Text(title)
                    .font(.inter(.bold, size: 14, relativeTo: .subheadline))
                    .foregroundStyle(.onGrid)
                    .multilineTextAlignment(i <= 1 ? .leading : .center)
                    .padding(.horizontal, 10)
                    .frame(width: widths[i], alignment: i <= 1 ? .leading : .center)
                    .frame(minHeight: 32)
                    .background(Color.gridHead)
                    .offset(x: i == 0 ? scrollX : 0)
                    .zIndex(i == 0 ? 1 : 0)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .background(Color.gridHead)
    }

    /// A tier's band: its fold mark and name, pinned at the left as the table scrolls sideways.
    private func band(_ group: ApplicationsLogic.Group, open: Bool, width: CGFloat) -> some View {
        Button {
            withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { folds[group.id] = open }
        } label: {
            HStack(spacing: 8) {
                ApplicationFoldIcon(open: open)
                Text(group.label).font(ApplicationMetrics.text)
            }
            .foregroundStyle(.onGrid)
            .padding(.leading, 12)
            .offset(x: scrollX)
            .frame(width: width, alignment: .leading)
            .frame(minHeight: ApplicationMetrics.target)
            .background(Color.gridBand)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(group.label)
        .accessibilityValue(open ? "Expanded" : "Collapsed")
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Rows

    @ViewBuilder private func tableRow(_ row: ApplicationsLogic.Row, striped: Bool, widths: [CGFloat]) -> some View {
        let shown = ApplicationsLogic.shown(row)
        let isExpanded = expanded.contains(row.key)
        let tint: Color = isExpanded ? .brandSoft : striped ? .row : .surface
        HStack(alignment: .center, spacing: 0) {
            cell(widths[0], tint: tint, leading: true) {
                HStack(spacing: 0) {
                    ApplicationStar(firm: row.firm, starred: row.app?.starred == true) {
                        store.toggleStar(row.firm, in: program, app: row.app)
                    }
                    ApplicationStatusMenu(stage: row.stage, name: row.name, fills: true) {
                        store.setStage($0, firm: row.firm, in: program, app: row.app)
                    }
                    .padding(.trailing, 8)
                }
            }
            .offset(x: scrollX)
            .zIndex(1)
            cell(widths[1], alignment: .leading) {
                Text(verbatim: row.firm).font(ApplicationMetrics.text).foregroundStyle(.inkStrong)
                    .accessibilityAddTraits(.isHeader)
            }
            cell(widths[2]) { programCell(row, shown, isExpanded: isExpanded) }
            dateCell(widths[3], shown.opens, style: .opens(shown.opens, closes: shown.closes))
            dateCell(widths[4], shown.closes, style: .closes(shown.closes, opens: shown.opens))
            cell(widths[5]) { plain(row.app?.latest ?? "") }
            cell(widths[6]) { places(shown.locations) }
            cell(widths[7]) { plain(row.app?.lastYear.map(ApplicationsStore.dayLabel) ?? "").monospacedDigit() }
            cell(widths[8]) {
                if row.app?.coverLetter == .required {
                    plain("CL").accessibilityLabel("Cover letter required").help("Cover letter required")
                }
            }
            cell(widths[9], alignment: .leading) {
                // The notes' first line.
                plain(row.app?.notes.split(separator: "\n", omittingEmptySubsequences: false).first.map(String.init) ?? "")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(tint)
        .overlay(alignment: .top) { Rectangle().fill(Color.cardBorder).frame(height: 1) }
        .accessibilityElement(children: .contain)
        if isExpanded {
            ForEach(row.postings.dropFirst(), id: \.id) { posting in
                postingRow(posting, firm: row.firm, widths: widths)
            }
        }
    }

    /// One of a firm's other postings: its name, dates and places.
    private func postingRow(_ p: FeedPosting, firm: String, widths: [CGFloat]) -> some View {
        HStack(spacing: 0) {
            cell(widths[0], tint: .brandSoft, leading: true) { Color.clear }
                .offset(x: scrollX)
                .zIndex(1)
            cell(widths[1]) { Color.clear.accessibilityElement().accessibilityLabel(firm) }
            cell(widths[2]) { ApplicationProgramName(name: p.role, link: p.closed ? "" : ApplicationsStore.cleanLink(p.url) ?? "") }
            dateCell(widths[3], p.opened, style: .opens(p.opened, closes: p.closes))
            dateCell(widths[4], p.closes, style: p.closed ? ApplicationDateStyle(fill: nil, ink: .muted, bold: false, note: "") : .closes(p.closes, opens: p.opened))
            cell(widths[5]) { Color.clear }
            cell(widths[6]) { places(p.location) }
            cell(widths[7]) { Color.clear }
            cell(widths[8]) { Color.clear }
            cell(widths[9]) { Color.clear }
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(Color.brandSoft)
        .overlay(alignment: .top) { Rectangle().fill(Color.cardBorder).frame(height: 1) }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func programCell(_ row: ApplicationsLogic.Row, _ shown: ApplicationsLogic.Shown, isExpanded: Bool) -> some View {
        HStack(spacing: 6) {
            if row.postings.count > 1 {
                Button {
                    withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) {
                        if isExpanded { expanded.remove(row.key) } else { expanded.insert(row.key) }
                    }
                } label: {
                    Image(icon: "lucide.play.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.inkStrong)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: ApplicationMetrics.target, height: ApplicationMetrics.target)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("All \(row.postings.count) postings at \(row.firm)")
                .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            }
            ApplicationProgramName(
                name: shown.role.isEmpty && !shown.link.isEmpty ? "Posting" : shown.role,
                link: shown.link,
                notOpen: shown.role.isEmpty && shown.link.isEmpty && row.live
            )
            if row.postings.count > 1 {
                Text("\(row.postings.count)")
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .monospacedDigit()
                    .foregroundStyle(.muted)
                    .padding(.horizontal, 6)
                    .overlay { Capsule().strokeBorder(Color.controlBorder) }
                    .accessibilityHidden(true)
            }
        }
    }

    // MARK: Cells

    /// A cell: hairline on its left, text centered unless said otherwise.
    private func cell(_ width: CGFloat, alignment: Alignment = .center, tint: Color? = nil, leading: Bool = false,
                      @ViewBuilder _ content: () -> some View) -> some View {
        // A ZStack, so an empty cell (no cover letter) still takes its column.
        ZStack(alignment: leading ? .leading : alignment) {
            Color.clear.frame(height: 0)
            content()
        }
            .padding(.horizontal, leading ? 0 : 10)
            .padding(.vertical, 2)
            .frame(width: width, alignment: leading ? .leading : alignment)
            .frame(minHeight: ApplicationMetrics.target)
            .frame(maxHeight: .infinity)
            .background(tint ?? .clear)
            .overlay(alignment: leading ? .trailing : .leading) { Rectangle().fill(Color.cardBorder).frame(width: 1) }
    }

    private func dateCell(_ width: CGFloat, _ date: String?, style: ApplicationDateStyle) -> some View {
        cell(width, tint: style.fill) {
            plain(date.map(ApplicationsStore.dayLabel) ?? "")
                .fontWeight(style.bold ? .semibold : .regular)
                .monospacedDigit()
                .foregroundStyle(style.ink)
                .accessibilityValue(style.note)
        }
    }

    private func plain(_ text: String) -> Text {
        Text(verbatim: text).font(ApplicationMetrics.text).foregroundStyle(.inkStrong)
    }

    /// One place by name; several as a count, listed for VoiceOver and on hover.
    private func places(_ locations: String) -> some View {
        let places = ApplicationsStore.placesOf(locations)
        return plain(places.count > 1 ? "\(places.count) locations" : places.first ?? "")
            .accessibilityLabel(places.joined(separator: ", "))
            .help(places.joined(separator: ", "))
    }
}
