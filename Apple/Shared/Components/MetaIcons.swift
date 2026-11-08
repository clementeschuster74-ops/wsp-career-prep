import SwiftUI

// The Question Bank's small marks (src/components/questions/MetaIcons.tsx): tier, difficulty and
// score-band icons, the study marks (crown, star, triangle), the meta line under a question, the
// "N wordings" chip and its "Also asked as" panel. The web's `Tooltip` is `.help(_:)` here: the
// pointer's delayed, edge-aware bubble on iPad and the Mac, and the control's accessibility help;
// the control itself keeps the accessible name, as on the web. The web's `MetaPipe` is used nowhere,
// so it has no port.
//
// iPhone (the web at 375 px): nothing moved. The meta line wraps onto a second row when it doesn't
// fit, as the web's phone `.question-meta` does. A chip is the system's bordered capsule button:
// the large control size on iPhone and iPad, at least 44 pt as the web's touch rule (index.css
// `(max-width: 700px), (pointer: coarse)`) draws it, and the system size on the Mac. Sizes are the
// web's: the meta line 13 px regular, a chip 12 px medium, "Also asked as" 12 px medium in a row
// (13 px semibold on the question page) over 14 px wordings.
//
// Native touches: the chip is the system's button, with its press, hover and focus; its chevron
// turns and the wordings open with Motion's disclosure spring
// (at once, or a fade, with Reduce Motion on). The marks stay the web's own outlines (MarkIcon), so
// SF symbol effects don't apply to them; a pressed mark grows instead (`markGrow`).

/// What the views below show, as plain values, so the parity test can pin them to the web's.
enum MetaIcons {
    /// One item of a question's meta line, in the web's order.
    enum Item: Hashable, Sendable {
        case tier(QuestionMeta.ListTier)
        case notAsked(String)
        case yours
        case difficulty(Difficulty)
        case wordings(Int)
    }

    /// `QuestionMeta`: the tier when the question is on the role's list (nil and `.other` show
    /// none), "Not asked for {role}" for one never asked for the role (`notAsked`), "Yours" for the
    /// student's own, the difficulty, then "N wordings" unless `hideWays`.
    static func items(_ x: Question, tier: Relevance.Tier?, hideWays: Bool, notAsked: String? = nil) -> [Item] {
        var items: [Item] = []
        if let tier, let listTier = QuestionMeta.ListTier(rawValue: tier.rawValue) { items.append(.tier(listTier)) }
        if let notAsked { items.append(.notAsked(notAsked)) }
        if Progress.isOwn(x) { items.append(.yours) }
        items.append(.difficulty(x.difficulty))
        if !hideWays, let count = wordingCount(x) { items.append(.wordings(count)) }
        return items
    }

    static func text(_ item: Item) -> String {
        switch item {
        case .tier(let tier): QuestionMeta.TIER_LABEL[tier]?.label ?? ""
        case .notAsked(let text): text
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
        case .always: ("lucide.flame", .tierAlways)
        case .usually: ("lucide.repeat", .tierUsually)
        case .sometimes: ("lucide.circle-dashed", .iconMuted)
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
        case .shaky: (.levelHard, false)
        case .almost: (.levelMedium, false)
        case .nailed: (.levelEasy, false)
        }
    }
}

// MARK: - Study marks

/// The study marks as drawn on the student's original platform: outlines on a 24-unit grid with
/// round caps and joins. The crown and the star can fill in (their first path); the triangle can't.
enum StudyMark: Sendable, CaseIterable {
    case crown, star, weak

    /// The web's own drawing of the mark (MetaIcons.tsx `mark(...)`) as a custom symbol, with a
    /// `.fill` twin for the marks that fill.
    var symbol: String {
        switch self {
        case .crown: "web.crown"
        case .star: "web.star"
        case .weak: "web.weak"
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

/// The student's tags as drawn everywhere (the toolbar, the filters and each row): `mark` the
/// icon's color when on, `filled` whether the icon fills in when on, and `hint` what the toolbar's
/// filter shows. The web's `TAG_UI[tag]` is `TagUI.of(tag)`.
struct TagUI: Sendable {
    let icon: StudyMark
    let mark: Token
    let filled: Bool
    let hint: String

    static func of(_ tag: QuestionMeta.Tag) -> TagUI {
        switch tag {
        case .mastered:
            TagUI(icon: .crown, mark: .markMastered, filled: true, hint: "Questions you marked mastered")
        case .weak:
            TagUI(icon: .weak, mark: .markWeak, filled: false, hint: "Questions you marked weak")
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
    /// The web's `strokeWidth`: Regular is its 1.75, Medium its 2 (make-symbols.py).
    let weight: Font.Weight
    @ScaledMetric private var size: CGFloat

    init(
        _ mark: StudyMark, size: CGFloat = 14, filled: Bool = false, fillColor: Color? = nil,
        weight: Font.Weight = .regular
    ) {
        self.mark = mark
        self.filled = filled
        self.fillColor = fillColor
        self.weight = weight
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        ZStack {
            if filled && mark.fills {
                let fill = Image(icon: mark.symbol + ".fill")
                // Without its own colour, a light tint of the outline's: two-tone, like the star.
                if let fillColor { fill.foregroundStyle(fillColor) } else { fill.opacity(0.3) }
            }
            Image(icon: mark.symbol)
        }
        .font(.system(size: size, weight: weight))
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

extension ShapeStyle where Self == LinearGradient {
    /// A mark that isn't set, on the study card (index.css `.mark-silver-*`, SilverDefs): a cool silver
    /// running top-left to bottom-right, brightest a fifth of the way along. The web's glint on hover
    /// has no native counterpart; the pressed grow (`markGrow`) answers a touch instead.
    static var markSilver: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .markSilverMid, location: 0), .init(color: .markSilverHi, location: 0.22),
                .init(color: .markSilverMid, location: 0.58), .init(color: .markSilverLo, location: 1),
            ],
            startPoint: .topLeading, endPoint: .bottomTrailing)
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
        MarkIcon(ui.icon, size: size, filled: on && ui.filled, weight: .semibold)
            .foregroundStyle(Color(ui.mark))
    }
}

// MARK: - Meta icons

/// An icon (`Image(icon:)`) in the web's icon box (14 px unless `size` says otherwise), growing
/// with Dynamic Type: an SF Symbol a little smaller than the box, so lucide's 2 px strokes and its
/// weight read alike; the web's own glyph fills the box, as on the web. Medium is lucide's stroke 2.
/// Shared with the rows (QuestionRow) and the question page.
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
        Image(icon: name)
            .font(.system(size: Image.isWebGlyph(name) ? box : box * 0.86, weight: weight))
            .frame(width: box, height: box)
            .accessibilityHidden(true)
    }
}

/// Three rising bars; how many are filled is the difficulty.
struct DifficultyIcon: View {
    let level: Difficulty
    @ScaledMetric private var size: CGFloat
    private static let heights: [CGFloat] = [5, 8.5, 12]

    init(level: Difficulty, size: CGFloat = 14) {
        self.level = level
        _size = ScaledMetric(wrappedValue: size, relativeTo: .footnote)
    }

    var body: some View {
        // The web's 14-unit grid: bars 3 wide and 1.5 apart, rounded 0.75, 5, 8.5 and 12 tall,
        // standing 1 above the bottom.
        let unit = size / 14
        HStack(alignment: .bottom, spacing: 1.5 * unit) {
            ForEach(0..<3, id: \.self) { bar in
                RoundedRectangle(cornerRadius: 0.75 * unit)
                    .opacity(MetaIcons.barOpacity(level, bar))
                    .frame(width: 3 * unit, height: Self.heights[bar] * unit)
            }
        }
        .padding(.bottom, unit)
        .frame(width: size, height: size, alignment: .bottom)
        .foregroundStyle(Color(MetaIcons.level(level).color))
        .accessibilityHidden(true)
    }
}

/// How often a question is asked for the role: a red flame for always, a blue loop for usually, a
/// muted dashed circle for sometimes.
struct TierIcon: View {
    let tier: QuestionMeta.ListTier
    var size: CGFloat = 14

    var body: some View {
        let style = MetaIcons.tierStyle(tier)
        MetaSymbol(style.symbol, size: size, weight: .semibold).foregroundStyle(Color(style.color))
    }
}

/// A score band as a progress ring, like the difficulty bars beside it (MetaIcons.tsx `ScoreDot`):
/// dashed while not drilled, a third and two thirds filled for Shaky and Almost There, a solid
/// check for Nailed It. In the difficulty colors, on the web's 16-unit grid.
struct ScoreDot: View {
    let band: QuestionMeta.ScoreBand
    @ScaledMetric private var size: CGFloat

    init(band: QuestionMeta.ScoreBand, size: CGFloat = 16) {
        self.band = band
        _size = ScaledMetric(wrappedValue: size, relativeTo: .footnote)
    }

    /// How much of the inner pie a band fills.
    nonisolated static func fill(_ band: QuestionMeta.ScoreBand) -> Double {
        switch band {
        case .none: 0
        case .shaky: 1 / 3
        case .almost: 2 / 3
        case .nailed: 1
        }
    }

    var body: some View {
        let color = Color(MetaIcons.dot(band).color)
        let unit = size / 16
        ZStack {
            if band == .nailed {
                Circle().fill(color).padding(0.75 * unit)
                Path { p in
                    p.move(to: CGPoint(x: 5 * unit, y: 8.25 * unit))
                    p.addLine(to: CGPoint(x: 7 * unit, y: 10.25 * unit))
                    p.addLine(to: CGPoint(x: 11 * unit, y: 6 * unit))
                }
                .stroke(Color.surface, style: StrokeStyle(lineWidth: 1.75 * unit, lineCap: .round, lineJoin: .round))
            } else {
                Circle()
                    .stroke(color, style: StrokeStyle(lineWidth: 1.5 * unit, dash: band == .none ? [2.2 * unit, 2.2 * unit] : []))
                    .padding(1.5 * unit)
                if band != .none {
                    Circle()
                        .trim(from: 0, to: Self.fill(band))
                        .stroke(color, lineWidth: 4 * unit)
                        .rotationEffect(.degrees(-90))
                        .frame(width: 4 * unit, height: 4 * unit)
                }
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
/// phone or large Dynamic Type adds a row, not a line per item; VoiceOver reads their words as one.
/// (The web's `QuestionMeta`; that name is the labels' namespace here.)
struct QuestionMetaLine: View {
    let question: Question
    var tier: Relevance.Tier? = nil
    /// "Not asked for Private Equity", for a question never asked for the role.
    var notAsked: String? = nil
    var hideWays = false

    var body: some View {
        let items = MetaIcons.items(question, tier: tier, hideWays: hideWays, notAsked: notAsked)
        Flow(spacing: 12, rowSpacing: 4) { content(items) }
            .font(Self.font)
            .foregroundStyle(.muted)
            // One element with the visible words only: combining would keep the icons as unlabeled
            // children (the audits' 14 pt hit area and the faint bars' contrast at AX5).
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: items.map(MetaIcons.text).joined(separator: ", ")))
    }

    /// The web's `text-[13px] text-muted`: 13 pt Inter regular, growing with Dynamic Type.
    static let font = Font.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote)

    /// Each item as its icon alone (16 pt), its words the tooltip; the line's VoiceOver label
    /// reads them all (MetaIcons.tsx `MetaIcon`). "N wordings" keeps its words: it's a count.
    private func content(_ items: [MetaIcons.Item]) -> some View {
        ForEach(items, id: \.self) { item in
            if case .wordings = item {
                HStack(spacing: 6) {
                    MetaItemIcon(item: item)
                    Text(verbatim: MetaIcons.text(item)).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                MetaItemIcon(item: item, size: 16)
                    .frame(minHeight: 28)
                    .help(MetaIcons.text(item))
            }
        }
    }
}

/// A meta item's icon: the tier's, the difficulty's bars, or a muted symbol.
struct MetaItemIcon: View {
    let item: MetaIcons.Item
    var size: CGFloat = 14

    var body: some View {
        switch item {
        case .tier(let tier): TierIcon(tier: tier, size: size)
        case .notAsked: MetaSymbol("lucide.circle-off", size: size).foregroundStyle(.iconMuted)
        case .yours: MetaSymbol("lucide.pen-line", size: size).foregroundStyle(.iconMuted)
        case .difficulty(let level): DifficultyIcon(level: level, size: size)
        case .wordings: MetaSymbol("lucide.messages-square", size: size).foregroundStyle(.iconMuted)
        }
    }
}

// MARK: - Toggle chip and wordings

/// A part of a question that opens in place (a row's Details): its words and a chevron that turns
/// while it's open, as plain Brand text on the meta line, no pill around it (owner, 2026-10-23:
/// "remove that weird orb around the details"). A 44 pt tap area on iPhone and iPad; `onToggle`
/// runs in the disclosure motion. `icon` is an `Image(icon:)` name, or nil for none.
struct ToggleChip: View {
    var icon: String? = nil
    let label: String
    let open: Bool
    let onToggle: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { onToggle() }
        } label: {
            HStack(spacing: 4) {
                if let icon { MetaSymbol(icon) }
                Text(verbatim: label)
                    .font(QuestionMetaLine.font)
                MetaSymbol("lucide.chevron-down")
                    .rotationEffect(.degrees(open ? 180 : 0))
                    // Its own turn, also when what it opens appears at once (a list row).
                    .animation(reduceMotion ? nil : Motion.disclosure, value: open)
                    .foregroundStyle(.iconMuted)
            }
            // The meta line's own colors, as the web's chip has its icons in Icon Muted (owner,
            // 2026-10-23: "fix the color").
            .foregroundStyle(.muted)
            #if os(iOS)
            .frame(minHeight: 44)
            #endif
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(verbatim: open ? "Expanded" : "Collapsed"))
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

    var body: some View {
        if open {
            VStack(alignment: .leading, spacing: 8) {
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
            .padding(.top, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: "Also asked as"))
            .transition(Motion.transition(reduceMotion: reduceMotion))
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
                    QuestionMetaLine(question: x, tier: Relevance.tierOf(role, x, in: catalog), hideWays: true)
                    if let label = MetaIcons.wordingsLabel(x) {
                        ToggleChip(icon: "lucide.messages-square", label: label, open: open == x.id) {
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
