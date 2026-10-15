import SwiftUI

// The Question Bank's small marks (src/components/questions/MetaIcons.tsx): tier, difficulty and
// score-band icons, the study marks (crown, star, triangle), the meta line under a question, the
// "N wordings" chip and its "Also asked as" panel. The web's `Tooltip` is `.help(_:)` here: the
// pointer's delayed, edge-aware bubble on iPad and the Mac, and the control's accessibility help;
// the control itself keeps the accessible name, as on the web. The web's `MetaPipe` is used nowhere,
// so it has no port.
//
// iPhone (the web at 375 px): nothing moved. The meta line wraps onto a second row when it doesn't
// fit, as the web's phone `.question-meta` does. A chip is 28 pt tall on the Mac and 44 pt on
// iPhone and iPad, as the web's touch rule (index.css `(max-width: 700px), (pointer: coarse)`)
// draws it. Sizes are the web's: the meta line 13 px regular, a chip 12 px medium, "Also asked as"
// 12 px medium in a row (13 px semibold on the question page) over 14 px wordings.
//
// Native touches: the chip's chevron turns and the wordings open with Motion's disclosure spring
// (at once, or a fade, with Reduce Motion on). The marks stay the web's own outlines (MarkIcon), so
// SF symbol effects don't apply to them; a pressed mark grows instead (`markGrow`).

/// What the views below show, as plain values, so the parity test can pin them to the web's.
enum MetaIcons {
    /// One item of a question's meta line, in the web's order.
    enum Item: Hashable, Sendable {
        case tier(QuestionMeta.ListTier)
        case yours
        case difficulty(Difficulty)
        case wordings(Int)
    }

    /// `QuestionMeta`: the tier when the question is on the role's list (nil and `.other` show
    /// none), "Yours" for the student's own, the difficulty, then "N wordings" unless `hideWays`.
    static func items(_ x: Question, tier: Relevance.Tier?, hideWays: Bool) -> [Item] {
        var items: [Item] = []
        if let tier, let listTier = QuestionMeta.ListTier(rawValue: tier.rawValue) { items.append(.tier(listTier)) }
        if Progress.isOwn(x) { items.append(.yours) }
        items.append(.difficulty(x.difficulty))
        if !hideWays, let count = wordingCount(x) { items.append(.wordings(count)) }
        return items
    }

    static func text(_ item: Item) -> String {
        switch item {
        case .tier(let tier): QuestionMeta.TIER_LABEL[tier]?.label ?? ""
        case .yours: "Yours"
        case .difficulty(let level): QuestionMeta.DIFFICULTIES.first { $0.id == level }?.label ?? ""
        case .wordings(let count): "\(count) wordings"
        }
    }

    /// How many ways the question is worded (its own plus its variants), or nil when it has only one.
    static func wordingCount(_ x: Question) -> Int? {
        guard let variants = x.variants, !variants.isEmpty else { return nil }
        return variants.count + 1
    }

    /// The "N wordings" chip's label for the question page and the rows, nil when it has one wording.
    static func wordingsLabel(_ x: Question) -> String? {
        wordingCount(x).map { text(.wordings($0)) }
    }

    /// `LEVEL`: how many of the three bars are filled, and their color.
    static func level(_ level: Difficulty) -> (bars: Int, color: Token) {
        switch level {
        case .easy: (1, .levelEasy)
        case .medium: (2, .levelMedium)
        case .hard: (3, .levelHard)
        }
    }

    /// A bar is solid when it's within the level, faint otherwise.
    static func barOpacity(_ level: Difficulty, _ bar: Int) -> Double {
        bar < self.level(level).bars ? 1 : 0.22
    }

    /// A red flame for always, a blue loop for usually, a muted dashed circle for sometimes.
    static func tierStyle(_ tier: QuestionMeta.ListTier) -> (symbol: String, color: Token) {
        switch tier {
        case .always: ("flame", .tierAlways)
        case .usually: ("repeat", .tierUsually)
        case .sometimes: ("circle.dashed", .iconMuted)
        }
    }

    /// `.mark-icon`'s scale: the web's hover rule (1.12) outranks the pressed one (1.18) on
    /// specificity, so a pressed mark under the pointer shows 1.12; none with Reduce Motion on.
    static func markScale(pressed: Bool, lit: Bool, reduceMotion: Bool) -> CGFloat {
        reduceMotion ? 1 : lit ? 1.12 : pressed ? 1.18 : 1
    }

    /// A score band's dot: hollow for not drilled, then the difficulty colors from hard to easy.
    static func dot(_ band: QuestionMeta.ScoreBand) -> (color: Token, hollow: Bool) {
        switch band {
        case .none: (.iconMuted, true)
        case .low: (.levelHard, false)
        case .middle: (.levelMedium, false)
        case .high: (.levelEasy, false)
        }
    }
}

// MARK: - Study marks

/// The study marks as drawn on the student's original platform: outlines on a 24-unit grid with
/// round caps and joins. The crown and the star can fill in (their first path); the triangle can't.
enum StudyMark: Sendable, CaseIterable {
    case crown, star, weak

    /// The web's SVG paths, as points. A two-point path is a stroke (the crown's base, the
    /// triangle's line and dot).
    var paths: [(points: [CGPoint], closed: Bool)] {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        switch self {
        case .crown:
            return [
                ([p(4, 19), p(3, 6), p(8, 11), p(12, 4), p(16, 11), p(21, 6), p(20, 19)], true),
                ([p(5, 19), p(19, 19)], false),
            ]
        case .star:
            return [
                ([p(12, 3), p(14.75, 8.57), p(20.9, 9.47), p(16.45, 13.8), p(17.5, 19.92), p(12, 17.03),
                  p(6.5, 19.92), p(7.55, 13.8), p(3.1, 9.47), p(9.25, 8.57)], true),
            ]
        case .weak:
            return [
                ([p(12, 3), p(2.8, 20), p(21.2, 20)], true),
                ([p(12, 9), p(12, 14)], false),
                ([p(12, 17.25), p(12.01, 17.25)], false),
            ]
        }
    }

    /// Whether the mark fills in when on: the crown and the star do, the triangle stays an outline.
    var fills: Bool { self != .weak }

    /// The tag a mark sets; the star is its own bookmark.
    var tag: QuestionMeta.Tag? {
        switch self {
        case .crown: .mastered
        case .weak: .weak
        case .star: nil
        }
    }

    /// The accessible name of a mark's toggle (QuestionRow, QuestionDetail): "Mark as mastered" and
    /// "Mark as weak" whether on or not (the pressed state says which), "Star question" or
    /// "Unstar question".
    func accessibilityLabel(on: Bool) -> String {
        guard let name = tagName else { return on ? "Unstar question" : "Star question" }
        return "Mark as \(name)"
    }

    /// The toggle's tooltip: "Mark as mastered" or "Unmark mastered", "Star" or "Unstar".
    func tooltip(on: Bool) -> String {
        guard let name = tagName else { return on ? "Unstar" : "Star" }
        return on ? "Unmark \(name)" : "Mark as \(name)"
    }

    /// The tag's label in lower case, as the web's `label.toLowerCase()`.
    private var tagName: String? {
        tag.flatMap { tag in QuestionMeta.TAGS.first { $0.id == tag }?.label.lowercased() }
    }
}

/// The student's tags as drawn everywhere (the toolbar, the filters, their chips and each row):
/// `color` for the label, `mark` the brighter icon color, `tint` the on-state background (at
/// `tintOpacity`), `filled` whether the icon fills in when on, and `hint` what the toolbar's filter
/// shows. The web's `TAG_UI[tag]` is `TagUI.of(tag)`.
struct TagUI: Sendable {
    let icon: StudyMark
    let color: Token
    let mark: Token
    let tint: Token
    let tintOpacity: Double
    let filled: Bool
    let hint: String

    static func of(_ tag: QuestionMeta.Tag) -> TagUI {
        switch tag {
        case .mastered:
            TagUI(icon: .crown, color: .brand, mark: .markMastered, tint: .brandSoft, tintOpacity: 1, filled: true,
                  hint: "Questions you marked mastered")
        case .weak:
            TagUI(icon: .weak, color: .weak, mark: .markWeak, tint: .weak, tintOpacity: 0.1, filled: false,
                  hint: "Questions you marked weak")
        }
    }
}

/// One mark's outline in the current foreground style, its first path filled in when `filled` (and
/// the mark fills), with `fillColor` or the foreground. The star when on, as `.star-fill` on the web:
///
///     MarkIcon(.star, size: 26, filled: starred, fillColor: .markStarFill)
///         .foregroundStyle(starred ? Color.markStar : .ink)
///         .markGrow(pressed: starred)
struct MarkIcon: View {
    let mark: StudyMark
    let filled: Bool
    let fillColor: Color?
    /// On the 24-unit grid, as the SVG's `strokeWidth`.
    let lineWidth: CGFloat
    @ScaledMetric private var size: CGFloat

    init(_ mark: StudyMark, size: CGFloat = 14, filled: Bool = false, fillColor: Color? = nil, lineWidth: CGFloat = 1.75) {
        self.mark = mark
        self.filled = filled
        self.fillColor = fillColor
        self.lineWidth = lineWidth
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        ZStack {
            if filled && mark.fills {
                if let fillColor {
                    MarkShape(mark: mark, firstPathOnly: true).fill(fillColor)
                } else {
                    MarkShape(mark: mark, firstPathOnly: true).fill()
                }
            }
            MarkShape(mark: mark, firstPathOnly: false)
                .stroke(style: StrokeStyle(lineWidth: lineWidth * size / 24, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct MarkShape: Shape {
    let mark: StudyMark
    let firstPathOnly: Bool

    nonisolated func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        var path = Path()
        for (index, part) in mark.paths.enumerated() where !firstPathOnly || index == 0 {
            path.addLines(part.points.map { CGPoint(x: rect.minX + $0.x * scale, y: rect.minY + $0.y * scale) })
            if part.closed { path.closeSubpath() }
        }
        return path
    }
}

extension View {
    /// `.mark-icon`: a pressed mark grows a little (1.18), a pointed-at or open one less (1.12),
    /// easing with the feedback motion. As on the web, where the hover rule wins on specificity, a
    /// pressed mark under the pointer shows 1.12. Nothing grows with Reduce Motion on.
    func markGrow(pressed: Bool, lit: Bool = false) -> some View {
        modifier(MarkGrow(pressed: pressed, lit: lit))
    }
}

private struct MarkGrow: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let pressed: Bool
    let lit: Bool

    func body(content: Content) -> some View {
        let scale = MetaIcons.markScale(pressed: pressed, lit: lit, reduceMotion: reduceMotion)
        content
            .scaleEffect(scale)
            .motion(Motion.feedback, value: scale)
    }
}

/// A tag's icon in its mark color, filled in when on if the tag fills (the crown does).
struct TagIcon: View {
    let tag: QuestionMeta.Tag
    let on: Bool
    var size: CGFloat = 14

    var body: some View {
        let ui = TagUI.of(tag)
        MarkIcon(ui.icon, size: size, filled: on && ui.filled, lineWidth: 2)
            .foregroundStyle(Color(ui.mark))
    }
}

// MARK: - Meta icons

/// An SF Symbol in the web's icon box (14 px unless `size` says otherwise): the glyph a little
/// smaller than the box, so lucide's 2 px strokes and the symbol's weight read alike, both growing
/// with Dynamic Type. Shared with the rows (QuestionRow) and the question page.
struct MetaSymbol: View {
    let name: String
    let weight: Font.Weight
    @ScaledMetric private var box: CGFloat

    init(_ name: String, size: CGFloat = 14, weight: Font.Weight = .semibold) {
        self.name = name
        self.weight = weight
        _box = ScaledMetric(wrappedValue: size, relativeTo: .footnote)
    }

    var body: some View {
        Image(systemName: name)
            .font(.system(size: box * 0.86, weight: weight))
            .frame(width: box, height: box)
            .accessibilityHidden(true)
    }
}

/// Three rising bars; how many are filled is the difficulty.
struct DifficultyIcon: View {
    let level: Difficulty
    @ScaledMetric private var size: CGFloat

    init(level: Difficulty, size: CGFloat = 14) {
        self.level = level
        _size = ScaledMetric(wrappedValue: size, relativeTo: .footnote)
    }

    var body: some View {
        let color = Color(MetaIcons.level(level).color)
        ZStack {
            ForEach(0..<3, id: \.self) { bar in
                DifficultyBar(bar: bar).fill(color).opacity(MetaIcons.barOpacity(level, bar))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// One bar on the web's 14-unit grid: 3 wide, rounded 0.75, standing on y = 13.
private struct DifficultyBar: Shape {
    let bar: Int

    nonisolated func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 14
        let bars: [(x: CGFloat, height: CGFloat)] = [(1, 5), (5.5, 8.5), (10, 12)]
        let (x, height) = bars[bar]
        let frame = CGRect(x: rect.minX + x * scale, y: rect.minY + (13 - height) * scale, width: 3 * scale, height: height * scale)
        return Path(roundedRect: frame, cornerRadius: 0.75 * scale)
    }
}

/// How often a question is asked for the role: a red flame for always, a blue loop for usually, a
/// muted dashed circle for sometimes.
struct TierIcon: View {
    let tier: QuestionMeta.ListTier
    var size: CGFloat = 14

    var body: some View {
        let style = MetaIcons.tierStyle(tier)
        MetaSymbol(style.symbol, size: size).foregroundStyle(Color(style.color))
    }
}

/// A colored dot for a score band (hollow for not drilled), matching the difficulty colors.
struct ScoreDot: View {
    let band: QuestionMeta.ScoreBand
    @ScaledMetric(relativeTo: .footnote) private var size: CGFloat = 8

    init(band: QuestionMeta.ScoreBand) { self.band = band }

    var body: some View {
        let dot = MetaIcons.dot(band)
        Group {
            if dot.hollow {
                Circle().strokeBorder(Color(dot.color), lineWidth: 1)
            } else {
                Circle().fill(Color(dot.color))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Meta line

/// How often it's asked for the role (when it's on the role's list), whether it's the student's
/// own, how hard it is, and how many wordings it has. Sits under the question. `hideWays` leaves
/// out "N wordings", for pages that show it as a control of their own. The items run in a line and
/// wrap when they don't fit (the web's narrow-screen `flex-wrap` with a 4 pt row gap), so a narrow
/// phone or large Dynamic Type adds a row, not a line per item; VoiceOver reads them as one.
/// (The web's `QuestionMeta`; that name is the labels' namespace here.)
struct QuestionMetaLine: View {
    let question: Question
    var tier: Relevance.Tier? = nil
    var hideWays = false

    var body: some View {
        let items = MetaIcons.items(question, tier: tier, hideWays: hideWays)
        MetaFlow { content(items) }
            .font(Self.font)
            .foregroundStyle(.muted)
            .accessibilityElement(children: .combine)
    }

    /// The web's `text-[13px] text-muted`: 13 pt Inter regular, growing with Dynamic Type.
    static let font = Font.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote)

    private func content(_ items: [MetaIcons.Item]) -> some View {
        ForEach(items, id: \.self) { item in
            HStack(spacing: 6) {
                icon(item)
                Text(verbatim: MetaIcons.text(item))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func icon(_ item: MetaIcons.Item) -> some View {
        switch item {
        case .tier(let tier): TierIcon(tier: tier)
        case .yours: MetaSymbol("pencil.line").foregroundStyle(.iconMuted)
        case .difficulty(let level): DifficultyIcon(level: level)
        case .wordings: MetaSymbol("bubble.left.and.bubble.right").foregroundStyle(.iconMuted)
        }
    }
}

/// Lays items out left to right, 12 pt apart (the web's `gap-x-3`), wrapping onto rows
/// `rowSpacing` apart, each row's items centered on one another (`items-center`). An item wider
/// than the row (a long label at accessibility sizes) gets the row's width and wraps its text.
/// The meta line uses it with 4 pt rows, a list row's meta line (QuestionRow) with 6 pt.
struct MetaFlow: Layout {
    var rowSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, arrange(bounds.width, subviews).frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + rowSpacing
                rowHeight = 0
            }
            frames.append(CGRect(x: x, y: y, width: size.width, height: size.height))
            widest = max(widest, x + size.width)
            x += size.width + 12
            rowHeight = max(rowHeight, size.height)
        }
        var start = 0
        while start < frames.count {
            var end = start
            while end + 1 < frames.count && frames[end + 1].minY == frames[start].minY { end += 1 }
            let height = frames[start...end].map(\.height).max() ?? 0
            for i in start...end { frames[i].origin.y += (height - frames[i].height) / 2 }
            start = end + 1
        }
        return (frames, CGSize(width: widest, height: y + rowHeight))
    }
}

// MARK: - Toggle chip and wordings

/// A part of a question that opens in place ("N wordings", "Full answer"): an outlined chip whose
/// chevron turns while it's open (at once with Reduce Motion on). The question page and each list
/// row use it; `onToggle` runs in the disclosure motion, so what it opens eases in with it.
/// `icon` is an SF Symbol name.
struct ToggleChip: View {
    let icon: String
    let label: String
    let open: Bool
    let onToggle: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { onToggle() }
        } label: {
            HStack(spacing: 6) {
                MetaSymbol(icon).foregroundStyle(.iconMuted)
                Text(verbatim: label)
                MetaSymbol("chevron.down")
                    .foregroundStyle(.iconMuted)
                    .rotationEffect(.degrees(open ? 180 : 0))
                    .transaction { if reduceMotion { $0.animation = nil } }
            }
        }
        .buttonStyle(ChipStyle())
        #if os(iOS)
        // The chip's own Row Tint is its pointer effect on iPad, as on the web.
        .hoverEffectDisabled()
        #endif
        .accessibilityValue(Text(verbatim: open ? "Expanded" : "Collapsed"))
    }
}

/// The web's `secondaryButton` cut down to a 28 pt chip (`h-7 min-h-7`): Surface with a Hairline
/// Hover outline and Ink text, Row Tint and Ink Strong under the pointer or a finger. On iPhone and
/// iPad it is 44 pt tall, the chip itself and not only its target, as index.css's touch rule
/// (`min-height: 44px` on every workspace button) draws it at 375 px and on any touch screen.
private struct ChipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ChipLabel(configuration: configuration)
    }
}

private struct ChipLabel: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false
    @ScaledMetric(relativeTo: .caption) private var chipHeight: CGFloat = 28
    /// 28 pt on the Mac; at least 44 on touch, growing as the 28 pt chip does with Dynamic Type.
    private var height: CGFloat {
        #if os(iOS)
        return max(44, chipHeight)
        #else
        return chipHeight
        #endif
    }

    var body: some View {
        let lit = hovering || configuration.isPressed
        configuration.label
            // `text-[12px] font-medium`.
            .font(.custom(TextStyle.Weight.medium.postScriptName, size: 12, relativeTo: .caption))
            .foregroundStyle(lit ? Color.inkStrong : .ink)
            .padding(.horizontal, 10)
            .frame(minHeight: height)
            .background {
                Capsule().fill(lit ? Color.row : .surface)
                    .overlay { Capsule().strokeBorder(.cardBorderHover, lineWidth: 1) }
            }
            // DESIGN.md's ring: 2 pt Progress Green, 3 pt outside the chip, never animated.
            .overlay {
                if isFocused { Capsule().strokeBorder(.focus, lineWidth: 2).padding(-5) }
            }
            .motion(Motion.feedback, value: lit)
            .contentShape(Capsule())
            .focusEffectDisabled()
            .onHover { hovering = $0 }
    }
}

/// The other ways interviewers ask a question, revealed in place under it while `open`. In a list
/// row "Also asked as" is 12 pt medium 12 pt below the chip (`.row`); the question page sets it
/// 13 pt semibold 20 pt below (`.page`, QuestionDetail.tsx's `[&_section>p]:pt-5 text-[13px]
/// font-semibold`). Each wording is 14 pt Ink, `leading-snug`.
struct Wordings: View {
    enum Style: Sendable { case row, page }

    let variants: [String]
    let open: Bool
    var style: Style = .row

    // Explicit: the private @ScaledMetrics below would make the memberwise init file-private.
    init(variants: [String], open: Bool, style: Style = .row) {
        self.variants = variants
        self.open = open
        self.style = style
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var dot: CGFloat = 6
    /// Lifts the dot to the middle of the x-height, as the web's `mt-[7px]`.
    @ScaledMetric(relativeTo: .body) private var dotLift: CGFloat = 2.5

    /// The web's `text-[14px] leading-snug`.
    static let variantFont = Font.custom(TextStyle.Weight.regular.postScriptName, size: 14, relativeTo: .subheadline)
    private static let pageHeadingFont = Font.custom(TextStyle.Weight.semibold.postScriptName, size: 13, relativeTo: .footnote)

    var body: some View {
        if open {
            VStack(alignment: .leading, spacing: 8) {
                heading
                    .foregroundStyle(.muted)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(variants.enumerated()), id: \.offset) { _, variant in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Circle()
                                .fill(.iconMuted)
                                .frame(width: dot, height: dot)
                                .alignmentGuide(.firstTextBaseline) { $0[.bottom] + dotLift }
                                .accessibilityHidden(true)
                            Text(verbatim: variant)
                                .font(Self.variantFont)
                                .lineSpacing(2)
                                .foregroundStyle(.ink)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            .padding(.top, style == .page ? 20 : 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: "Also asked as"))
            .transition(Motion.transition(reduceMotion: reduceMotion))
        }
    }

    @ViewBuilder private var heading: some View {
        switch style {
        case .row: Text(verbatim: "Also asked as").font(.custom(TextStyle.Weight.medium.postScriptName, size: 12, relativeTo: .caption))
        case .page: Text(verbatim: "Also asked as").font(Self.pageHeadingFont)
        }
    }
}

#Preview {
    @Previewable @State var open: String? = nil
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    let role = catalog.roles[0]
    ScrollView {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 16) {
                ForEach(QuestionMeta.ListTier.allCases, id: \.self) { TierIcon(tier: $0) }
                ForEach(Difficulty.allCases, id: \.self) { DifficultyIcon(level: $0) }
                ForEach(QuestionMeta.ScoreBand.allCases, id: \.self) { ScoreDot(band: $0) }
            }
            HStack(spacing: 16) {
                ForEach(QuestionMeta.Tag.allCases, id: \.self) { tag in
                    TagIcon(tag: tag, on: false)
                    TagIcon(tag: tag, on: true)
                }
                MarkIcon(.star, size: 26, filled: true, fillColor: .markStarFill)
                    .foregroundStyle(.markStar)
                    .markGrow(pressed: true)
            }
            ForEach(catalog.all.filter { $0.variants?.isEmpty == false }.prefix(4)) { x in
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: x.q).textStyle(.title).foregroundStyle(.inkStrong)
                    QuestionMetaLine(question: x, tier: Relevance.tierOf(role, "comprehensive", x, in: catalog), hideWays: true)
                    if let label = MetaIcons.wordingsLabel(x) {
                        ToggleChip(icon: "bubble.left.and.bubble.right", label: label, open: open == x.id) {
                            open = open == x.id ? nil : x.id
                        }
                    }
                    Wordings(variants: x.variants ?? [], open: open == x.id)
                }
            }
        }
        .padding(16)
    }
    .background(.page)
    .environment(\.content, catalog)
}
