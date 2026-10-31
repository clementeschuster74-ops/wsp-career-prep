import SwiftUI

// src/components/home/CurriculumSections.tsx: the Study sessions library's "All sessions" list
// (FEATURES S-12, S-14) and its search results across topics (S-13, S-47), plus the card, the lesson
// icon and the status mark the rest of Study reuses (App.tsx's Status filter shows `StatusIcon`).
//
// iPhone layout (compact width), compared with the web at 375 px: nothing moved. At that width the
// web is already one column (the grid only splits once its container reaches 768 px): each section's
// title with "X of Y complete" beside it, wrapping under it when both don't fit (the web's
// flex-wrap), then one full-width card per session with its icon, title, two-line intro and status
// shape. That is already the phone's most-important-first order and every card is one tap from its
// session, so the cards stay the web's cards rather than becoming list rows. The parent screen
// (App.tsx's library, AppShell) owns the scroll view, the search field and the filters; these views
// are its content.
//
// iPad and Mac: the web at Laptop L. Two columns of cards of equal height per row once the content
// column is 768 pt wide (the web's `@3xl` container query), one below that. At accessibility text
// sizes the cards stay in one column so titles and intros keep room to read, and the lesson icon
// stops growing at AX1.
//
// Native touches: when nothing matches, the web's one plain line sits in the list's place under the
// filters on every width (polish P-27).
// Each card is the system's plain button: its press and focus effect, and on iPad its pointer
// highlight in place of the web's hover fill.

/// The sessions of `curriculum`, grouped by section, filtered by the search `query` and the Status
/// filter (`status`); a card opens its session through `onOpen`.
struct CurriculumSections: View {
    let curriculum: [CurriculumSection]
    var query: String = ""
    /// The Status filter: only sessions in this state, or all of them.
    var status: SessionStatus.LessonStatus? = nil
    var onOpen: ((String) -> Void)? = nil

    // Explicit: the private @State below would make the memberwise init file-private, and the
    // shell (AppShell) builds this view.
    init(
        curriculum: [CurriculumSection],
        query: String = "",
        status: SessionStatus.LessonStatus? = nil,
        onOpen: ((String) -> Void)? = nil
    ) {
        self.curriculum = curriculum
        self.query = query
        self.status = status
        self.onOpen = onOpen
    }

    @Environment(\.content) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var width: CGFloat = 0

    var body: some View {
        let state = progress.state
        let catalog = content
        let statusOf = { (lesson: Lesson) in SessionStatus.sessionStatus(lesson, state, in: catalog) }
        let topic = Utils.trim(query)
        let sections = Self.shown(curriculum, query, only: status, status: statusOf)

        if sections.isEmpty {
            // The web's plain line: 13.5 pt Card Body, centred, 48 below the filters.
            Text(topic.isEmpty ? "No sessions here match that filter." : "No session covers “\(topic)” yet.")
                .font(.inter(.regular, size: 13.5, relativeTo: .footnote))
                .foregroundStyle(.cardBody)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 48)
        } else {
            let columns = width >= 768 && !dynamicTypeSize.isAccessibilitySize ? 2 : 1
            VStack(alignment: .leading, spacing: 0) {
                ForEach(sections, id: \.section.id) { match in
                    SectionBlock(
                        match: match,
                        complete: match.section.lessons.filter { statusOf($0) == .complete }.count,
                        columns: columns,
                        statusOf: statusOf,
                        onOpen: onOpen
                    )
                    .padding(.top, 28)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        }
    }

    // MARK: Logic (pinned to the web by CurriculumSectionsTests)

    /// One section as the library shows it: its row (for the icon color) and the sessions to show.
    struct Match: Hashable, Sendable {
        let section: CurriculumSection
        /// The section's position in its topic, picked before filtering, so a section keeps its
        /// color while searching.
        let row: Int
        let lessons: [Lesson]

        var iconFill: Color { Curriculum.iconFill(row: row) }
    }

    /// The web's `matching`: the lessons whose title or intro match, or every lesson in a section
    /// whose name matches; sections with none left out.
    nonisolated static func matching(_ curriculum: [CurriculumSection], _ query: String) -> [Match] {
        let q = Utils.normalize(Utils.trim(query))
        // Bytes, as JavaScript's `includes` compares code units (see `Questions.matchesSearch`).
        func has(_ text: String) -> Bool { Utils.normalize(text).utf8.firstRange(of: q.utf8) != nil }
        return curriculum.enumerated()
            .map { row, section in
                Match(
                    section: section,
                    row: row,
                    lessons: q.isEmpty || has(section.title)
                        ? section.lessons
                        : section.lessons.filter { has("\($0.title) \($0.intro)") }
                )
            }
            .filter { !$0.lessons.isEmpty }
    }

    /// The sections the library shows: the search's matches, then only sessions in the Status
    /// filter's state (all when nil), sections left empty dropped.
    nonisolated static func shown(
        _ curriculum: [CurriculumSection],
        _ query: String,
        only: SessionStatus.LessonStatus?,
        status: (Lesson) -> SessionStatus.LessonStatus
    ) -> [Match] {
        matching(curriculum, query)
            .map { Match(section: $0.section, row: $0.row, lessons: $0.lessons.filter { only == nil || status($0) == only }) }
            .filter { !$0.lessons.isEmpty }
    }
}

/// A search looks in every topic (people often search because they don't know where something
/// lives): the current topic's matches first, then other topics that have any. The Status filter
/// applies to results too.
struct SessionSearchResults: View {
    /// The topic open in the library, or nil on All.
    let current: String?
    let query: String
    var status: SessionStatus.LessonStatus? = nil
    var onOpen: ((String) -> Void)? = nil

    @Environment(\.content) private var content
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        let state = progress.state
        let catalog = content
        let found = Self.found(current: current, query: query, status: status, in: catalog) {
            SessionStatus.sessionStatus($0, state, in: catalog)
        }

        if !found.here && found.others.isEmpty {
            CurriculumSections(curriculum: [], query: query)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                if found.here, let current {
                    CurriculumSections(
                        curriculum: Curriculum.sections(current, in: catalog),
                        query: query,
                        status: status,
                        onOpen: onOpen
                    )
                } else if let current {
                    Text("No matches in \(current).")
                        .font(interFont(13, .regular, relativeTo: .footnote))
                        .foregroundStyle(.cardBody)
                        .padding(.top, 28)
                }
                if current != nil && !found.others.isEmpty {
                    Text("Also in other topics")
                        .font(interFont(12, .medium, relativeTo: .caption))
                        .foregroundStyle(.muted)
                        .padding(.top, 40)
                }
                ForEach(found.others, id: \.self) { topic in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(topic)
                            .font(interFont(18, .semibold, relativeTo: .title3))
                            .foregroundStyle(.inkStrong)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        CurriculumSections(
                            curriculum: Curriculum.sections(topic, in: catalog),
                            query: query,
                            status: status,
                            onOpen: onOpen
                        )
                    }
                    .padding(.top, 16)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text(topic))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Logic (pinned to the web by CurriculumSectionsTests)

    /// Whether the current topic has results (`here`) and which other topics do, in topic order.
    nonisolated static func found(
        current: String?,
        query: String,
        status: SessionStatus.LessonStatus?,
        in catalog: Catalog,
        statusOf: (Lesson) -> SessionStatus.LessonStatus
    ) -> (here: Bool, others: [String]) {
        func has(_ topic: String) -> Bool {
            CurriculumSections.matching(Curriculum.sections(topic, in: catalog), query).contains { match in
                match.lessons.contains { status == nil || statusOf($0) == status }
            }
        }
        let others = catalog.chapters.map(\.name).filter { $0 != current && has($0) }
        return (current.map(has) ?? false, others)
    }
}

/// One section: its title and "X of Y complete", then its session cards in one or two columns.
private struct SectionBlock: View {
    let match: CurriculumSections.Match
    let complete: Int
    let columns: Int
    let statusOf: (Lesson) -> SessionStatus.LessonStatus
    let onOpen: ((String) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(
                title: match.section.title,
                aside: "\(complete) of \(match.section.lessons.count) complete"
            )
            SwiftUI.Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                ForEach(rows, id: \.first?.id) { row in
                    GridRow {
                        ForEach(row) { lesson in
                            LessonCard(
                                title: lesson.title,
                                intro: lesson.intro,
                                status: statusOf(lesson),
                                onClick: { onOpen?(lesson.id) }
                            ) {
                                LessonIcon(icon: lesson.icon, fill: match.iconFill)
                            }
                        }
                        // A last odd card keeps its column's width, as the web's grid does.
                        if row.count < columns {
                            Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                        }
                    }
                }
            }
        }
        // The web's section is labelled by its title (aria-labelledby).
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(match.section.title))
    }

    private var rows: [[Lesson]] {
        stride(from: 0, to: match.lessons.count, by: columns).map {
            Array(match.lessons[$0..<min($0 + columns, match.lessons.count)])
        }
    }
}

/// The web's SectionHeader: the title, and the aside beside it, or under it when both don't fit.
private struct SectionHeader: View {
    let title: String
    let aside: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 8) {
                heading
                Spacer(minLength: 0)
                asideText
            }
            VStack(alignment: .leading, spacing: 8) {
                heading.fixedSize(horizontal: false, vertical: true)
                asideText
            }
        }
        .frame(minHeight: 24)
    }

    private var heading: some View {
        Text(title)
            .font(interFont(15, .semibold, relativeTo: .body))
            .foregroundStyle(.inkStrong)
            .accessibilityAddTraits(.isHeader)
    }

    private var asideText: some View {
        Text(aside)
            .font(interFont(11.5, .regular, relativeTo: .caption))
            .foregroundStyle(.cardBody)
            .monospacedDigit()
    }
}

/// A session card: its icon, title, two-line intro and status shape, the whole card one button.
struct LessonCard<Icon: View>: View {
    let title: String
    let intro: String
    var status: SessionStatus.LessonStatus? = nil
    var onClick: (() -> Void)? = nil
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        Button {
            onClick?()
        } label: {
            HStack(alignment: .top, spacing: 12) {
                // At accessibility sizes the icon stops growing at AX1 so the title and intro keep
                // room beside it on a phone.
                icon().dynamicTypeSize(...DynamicTypeSize.accessibility1)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(interFont(15, .medium, relativeTo: .body))
                        .lineSpacing(2.5)
                        .foregroundStyle(.inkStrong)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(intro)
                        .font(interFont(13, .regular, relativeTo: .footnote))
                        .lineSpacing(3.5)
                        .foregroundStyle(.cardBody)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The web always renders the status slot, so a not-started card keeps the empty
                // slot and its 12 pt gap too.
                if let status {
                    if StatusIcon.label(status) != nil {
                        StatusIcon(status: status).padding(.top, 1)
                    } else {
                        Color.clear.frame(width: 0, height: 0)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // The web's card: Card fill, Card Border, 12 pt corners.
            .background(Color.card, in: .rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.cardBorder, lineWidth: 1) }
            .contentShape(.rect(cornerRadius: 12))
        }
        // The system's press and focus effect, and (iPad) its pointer highlight for the web's hover.
        .buttonStyle(.borderless)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
    }
}

/// The web's LessonIcon: the session's Phosphor duotone glyph, ink outline over a solid fill in the
/// section row's color (`.icon-duotone`), in a 47 pt box: the outline in Ink Strong over its `.fill`
/// twin in the row color, a glyph without a fill twin outline only. Where no SF Symbol has the
/// Phosphor shape, the web's own glyph (`phosphor.…`) draws at the web's 36 pt; SF Symbols, which
/// draw larger, at 30.
struct LessonIcon: View {
    /// The web's Phosphor icon name (`Lesson.icon`).
    let icon: String
    let fill: Color

    /// `box` 47 is the curriculum row's; the glyphs scale with it.
    init(icon: String, fill: Color, box: CGFloat = 47) {
        self.icon = icon
        self.fill = fill
        _box = ScaledMetric(wrappedValue: box, relativeTo: .body)
        _glyph = ScaledMetric(wrappedValue: box * 30 / 47, relativeTo: .body)
        _webGlyph = ScaledMetric(wrappedValue: box * 36 / 47, relativeTo: .body)
    }

    @ScaledMetric(relativeTo: .body) private var box: CGFloat = 47
    @ScaledMetric(relativeTo: .body) private var glyph: CGFloat = 30
    @ScaledMetric(relativeTo: .body) private var webGlyph: CGFloat = 36

    var body: some View {
        let symbol = Self.symbol(icon)
        ZStack {
            if symbol.fills {
                Image(icon: symbol.name + ".fill").foregroundStyle(fill)
            }
            Image(icon: symbol.name).foregroundStyle(.inkStrong)
        }
        .font(.system(size: Image.isWebGlyph(symbol.name) ? webGlyph : glyph, weight: .regular))
        .frame(width: box, height: box)
        .accessibilityHidden(true)
    }

    /// The `Image(icon:)` name for each Phosphor icon the bundled lessons use (the web's own glyph),
    /// and whether it has a `.fill` twin to color; the web draws every one duotone.
    nonisolated static func symbol(_ phosphor: String) -> (name: String, fills: Bool) {
        switch phosphor {
        case "ArrowFatDown": ("phosphor.arrow-fat-down", true)
        case "ArrowsClockwise": ("phosphor.arrows-clockwise", true)
        case "ArrowsCounterClockwise": ("phosphor.arrows-counter-clockwise", true)
        case "ArrowsLeftRight": ("phosphor.arrows-left-right", true)
        case "ArrowsMerge": ("phosphor.arrows-merge", true)
        case "ArrowsSplit": ("phosphor.arrows-split", true)
        case "Bank": ("phosphor.bank", true)
        case "Barbell": ("phosphor.barbell", true)
        case "Bell": ("phosphor.bell", true)
        case "Bridge": ("phosphor.bridge", true)
        case "Briefcase": ("phosphor.briefcase", true)
        case "Broadcast": ("phosphor.broadcast", true)
        case "Bug": ("phosphor.bug", true)
        case "BuildingOffice": ("phosphor.building-office", true)
        case "Buildings": ("phosphor.buildings", true)
        case "Calculator": ("phosphor.calculator", true)
        case "CalendarDots": ("phosphor.calendar-dots", true)
        case "ChartBar": ("phosphor.chart-bar", true)
        case "ChartLine": ("phosphor.chart-line", true)
        case "ChartLineUp": ("phosphor.chart-line-up", true)
        case "ChartPie": ("phosphor.chart-pie", true)
        case "ChartPieSlice": ("phosphor.chart-pie-slice", true)
        case "CheckSquare": ("phosphor.check-square", true)
        case "Clock": ("phosphor.clock", true)
        case "Cloud": ("phosphor.cloud", true)
        case "CoinVertical": ("phosphor.coin-vertical", true)
        case "Coins": ("phosphor.coins", true)
        case "Compass": ("phosphor.compass", true)
        case "Crosshair": ("phosphor.crosshair", true)
        case "CurrencyDollar": ("phosphor.currency-dollar", true)
        case "Diamond": ("phosphor.diamond", true)
        case "DiceFive": ("phosphor.dice-five", true)
        case "Drop": ("phosphor.drop", true)
        case "Equals": ("phosphor.equals", true)
        case "Factory": ("phosphor.factory", true)
        case "FastForward": ("phosphor.fast-forward", true)
        case "FileText": ("phosphor.file-text", true)
        case "Files": ("phosphor.files", true)
        case "FirstAidKit": ("phosphor.first-aid-kit", true)
        case "FlowArrow": ("phosphor.flow-arrow", true)
        case "Function": ("phosphor.function", true)
        case "GasPump": ("phosphor.gas-pump", true)
        case "Gauge": ("phosphor.gauge", true)
        case "Gavel": ("phosphor.gavel", true)
        case "Gear": ("phosphor.gear", true)
        case "GridFour": ("phosphor.grid-four", true)
        case "Handshake": ("phosphor.handshake", true)
        case "Hourglass": ("phosphor.hourglass", true)
        case "HourglassMedium": ("phosphor.hourglass-medium", true)
        case "HouseLine": ("phosphor.house-line", true)
        case "Infinity": ("phosphor.infinity", true)
        case "Lightbulb": ("phosphor.lightbulb", true)
        case "Link": ("phosphor.link", true)
        case "ListBullets": ("phosphor.list-bullets", true)
        case "MagnifyingGlass": ("phosphor.magnifying-glass", true)
        case "MapTrifold": ("phosphor.map-trifold", true)
        case "Megaphone": ("phosphor.megaphone", true)
        case "Money": ("phosphor.money", true)
        case "Notebook": ("phosphor.notebook", true)
        case "Package": ("phosphor.package", true)
        case "PaintBrush": ("phosphor.paint-brush", true)
        case "Percent": ("phosphor.percent", true)
        case "Receipt": ("phosphor.receipt", true)
        case "RocketLaunch": ("phosphor.rocket-launch", true)
        case "Ruler": ("phosphor.ruler", true)
        case "Scales": ("phosphor.scales", true)
        case "Shapes": ("phosphor.shapes", true)
        case "ShieldCheck": ("phosphor.shield-check", true)
        case "ShieldWarning": ("phosphor.shield-warning", true)
        case "ShoppingCart": ("phosphor.shopping-cart", true)
        case "SignOut": ("phosphor.sign-out", true)
        case "Signature": ("phosphor.signature", true)
        case "SlidersHorizontal": ("phosphor.sliders-horizontal", true)
        case "Stack": ("phosphor.stack", true)
        case "Storefront": ("phosphor.storefront", true)
        case "Strategy": ("phosphor.strategy", true)
        case "Target": ("phosphor.target", true)
        case "TreeStructure": ("phosphor.tree-structure", true)
        case "TrendDown": ("phosphor.trend-down", true)
        case "Trophy": ("phosphor.trophy", true)
        case "User": ("phosphor.user", true)
        case "UsersThree": ("phosphor.users-three", true)
        case "Warning": ("phosphor.warning", true)
        case "WarningCircle": ("phosphor.warning-circle", true)
        case "Waveform": ("phosphor.waveform", true)
        case "Wrench": ("phosphor.wrench", true)
        default: ("phosphor.notebook", true)
        }
    }
}

/// Status is shown by shape, not color, so it never competes with the colored section icons. Not
/// started shows nothing; in progress is a circle with its right half filled (Phosphor's CircleHalf).
struct StatusIcon: View {
    let status: SessionStatus.LessonStatus
    @ScaledMetric private var size: CGFloat

    init(status: SessionStatus.LessonStatus, size: CGFloat = 18) {
        self.status = status
        _size = ScaledMetric(wrappedValue: size, relativeTo: .footnote)
    }

    var body: some View {
        if let label = Self.label(status) {
            Image(icon: status == .complete ? "phosphor.check-circle" : "phosphor.circle-half")
                .font(.system(size: size))
                .frame(width: size, height: size)
                .foregroundStyle(.status)
                .accessibilityLabel(Text(label))
                .help(label)
        }
    }

    /// The web's `STATUS_LABEL`, nil for not started (which shows nothing).
    nonisolated static func label(_ status: SessionStatus.LessonStatus) -> String? {
        switch status {
        case .notStarted: nil
        case .inProgress: "In progress"
        case .complete: "Complete"
        }
    }
}

/// Inter at the web's exact pixel size and weight, scaling with Dynamic Type.
private func interFont(_ size: CGFloat, _ weight: TextStyle.Weight, relativeTo: Font.TextStyle) -> Font {
    .custom(weight.postScriptName, size: size, relativeTo: relativeTo)
}

#Preview("Library") {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    ScrollView {
        CurriculumSections(curriculum: Curriculum.sections("Accounting", in: catalog))
            .padding(16)
    }
    .background(.page)
    .environment(\.content, catalog)
    .environment(ProgressStore(fileURL: nil))
}

#Preview("Search") {
    ScrollView {
        SessionSearchResults(current: "Accounting", query: "debt")
            .padding(16)
    }
    .background(.page)
    .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
    .environment(ProgressStore(fileURL: nil))
}
