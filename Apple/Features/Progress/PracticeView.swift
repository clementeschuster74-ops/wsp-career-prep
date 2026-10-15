import SwiftUI

/// src/components/report/Practice.tsx. Practice over time, in one card. Overview: the figures for a
/// range, and a grid of the past year, one square per day, shaded by how much was practiced
/// (narrower cards show the last 26 or 13 weeks, as `.practice-grid` in index.css does). Topics:
/// where that practice went. ReportCardView places it on Progress with the student's progress.
///
/// iPhone layout (compared with the web at 375 px): the web's phone layout is already one column
/// and nothing in it is secondary, so the order and hierarchy stay as they are: the "Practice"
/// heading, then the card with the Overview / Topics underline tabs full width over their rule, the
/// range pills on their own row below, the figures 2 × 2, then the grid at 13 weeks (26 in
/// landscape, by the card's width, the web's container rule). What adapts is the interaction: a
/// day's label shows on a tap (tap the same square again to hide it) in place of hover and focus,
/// which a touch screen doesn't have; VoiceOver reads the grid as one adjustable element ("Practice
/// by day", the selected day's description as its value, swipe up or down to move a week) instead
/// of 364 buttons. The range pills keep the web's 44 px touch height on iPhone and iPad (its
/// `pointer: coarse` rule). iPad and Mac follow Laptop L: tabs and ranges share one row over the
/// rule, the figures four across, the full 52-week grid, a topic's details inline beside its name;
/// the day label shows when the pointer rests on a day (350 ms) or at once on keyboard focus or a
/// click (Mac), and the arrow keys, Home and End move between days, as on the web.
/// At accessibility text sizes the range pills stack and the figures go one (iPhone) or two (iPad,
/// Mac) across, so nothing is cut off; the grid's 11pt axis labels stay fixed to the squares.
///
/// The range and view survive leaving the page and coming back (the web keeps them on the history
/// entry, so Back from a question returns to them) through `SceneStorage`; a first visit shows
/// 30 days and Overview.
struct PracticeView: View {
    let progress: Progress.State

    @Environment(\.content) private var content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // The web keeps these on the history entry (`historyState().practice`).
    @SceneStorage("practice.range") private var savedRange = 30
    @SceneStorage("practice.view") private var savedPanel = PracticeRules.Panel.overview.rawValue

    init(progress: Progress.State) {
        self.progress = progress
    }

    private var range: Int? { PracticeRules.restore(range: savedRange) }
    private var panel: PracticeRules.Panel { PracticeRules.restore(panel: savedPanel) }

    var body: some View {
        let days = Activity.activityByDay(progress, in: content)
        let empty = days.isEmpty
        VStack(alignment: .leading, spacing: 0) {
            Text("Practice")
                .textStyle(.title)
                .foregroundStyle(.inkStrong)
                .frame(minHeight: 32, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                if empty {
                    Text(PracticeRules.EMPTY)
                        .font(inter(.regular, 13, .footnote))
                        .foregroundStyle(.cardBody)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 12)
                } else {
                    PracticeHeader(panel: panel, range: range, onView: { select(panel: $0) }, onRange: { select(range: $0) })
                }
                panelContent(days: days, empty: empty)
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.cardBorder))
            .padding(.top, 12)
        }
        .padding(.top, 40)
    }

    @ViewBuilder
    private func panelContent(days: [String: Activity.Day], empty: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if panel == .topics && !empty {
                TopicShares(
                    topics: Activity.practiceByTopic(progress, range, in: content),
                    range: range
                )
            } else {
                if !empty {
                    // The figures fade to the new range's.
                    PracticeFigures(figures: PracticeRules.figures(Activity.practiceStats(progress, range, in: content)))
                        .id(range ?? 0)
                        .transition(.opacity)
                }
                ActivityGrid(days: days)
            }
        }
        .accessibilityElement(children: .contain)
    }

    // Overview and Topics differ in height: the card eases between them.
    private func select(panel next: PracticeRules.Panel) {
        withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) {
            savedPanel = next.rawValue
        }
    }

    private func select(range next: Int?) {
        withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) {
            savedRange = next ?? 0
        }
    }
}

// MARK: - Rules

/// Practice.tsx's own rules, pure, so PracticeViewTests can pin them to the web's rendered output.
enum PracticeRules {
    static let WEEKS = 52
    /// How long the pointer rests on a day before its label shows (`HOVER_SETTLE`).
    static let HOVER_SETTLE: Duration = .milliseconds(350)
    static let EMPTY = "Every question you answer and concept you study shows up here, one square per day."

    /// The card's two views (`VIEWS`).
    enum Panel: String, CaseIterable, Sendable {
        case overview, topics
        var label: String { self == .overview ? "Overview" : "Topics" }
    }

    struct Range: Hashable, Sendable {
        /// Days, or nil for All time.
        let id: Int?
        let label: String
    }

    static let RANGES = [Range(id: 7, label: "7 days"), Range(id: 30, label: "30 days"), Range(id: nil, label: "All time")]

    /// The saved range (`SceneStorage` keeps an Int, 0 for All time); anything else is the default.
    static func restore(range saved: Int) -> Int? {
        if saved == 0 { return nil }
        return RANGES.contains { $0.id == saved } ? saved : 30
    }

    static func restore(panel saved: String) -> Panel { Panel(rawValue: saved) ?? .overview }

    static func plural(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

    /// The shade step of a day: none, 1–2, 3–5, 6–9, 10+.
    static func shade(_ n: Int) -> Int { n == 0 ? 0 : n < 3 ? 1 : n < 6 ? 2 : n < 10 ? 3 : 4 }

    struct Figure: Hashable, Sendable {
        let label: String
        let value: String
    }

    static func figures(_ stats: Activity.Stats) -> [Figure] {
        let last: Figure
        if let since = stats.sinceLast, stats.streak == 0 {
            let n = Int(since)
            last = Figure(label: "Last practice", value: n == 1 ? "Yesterday" : "\(plural(n, "day")) ago")
        } else {
            last = Figure(label: "Streak", value: plural(stats.streak, "day"))
        }
        return [
            Figure(label: "Questions answered", value: "\(stats.answered)"),
            Figure(label: "Concepts studied", value: "\(stats.concepts)"),
            Figure(label: "Active days", value: "\(stats.activeDays)"),
            last,
        ]
    }

    /// The Topics view with nothing in the range.
    static func topicsEmpty(_ range: Int?) -> String {
        let name = (RANGES.first { $0.id == range } ?? RANGES[1]).label.lowercased()
        return "No practice \(name == "all time" ? "yet" : "in the last \(name)")."
    }

    static func topicDetail(_ t: Activity.TopicPractice) -> String {
        [
            t.answered > 0 ? "\(plural(t.answered, "question")) answered" : nil,
            t.concepts > 0 ? "\(plural(t.concepts, "concept")) studied" : nil,
        ]
        .compactMap { $0 }
        .joined(separator: " · ")
    }

    /// `Math.round(share * 100)%`.
    static func percent(_ share: Double) -> String { "\(Int((share * 100 + 0.5).rounded(.down)))%" }

    // MARK: The year grid

    /// The grid's days: 52 weeks, Sunday on top, ending with this week; `lastIndex` is today, and
    /// the days after it stay blank.
    struct Grid: Sendable {
        let cells: [Date]
        let lastIndex: Int
    }

    static func grid(today: Date, calendar: Calendar) -> Grid {
        let start = calendar.startOfDay(for: today)
        let weekday = calendar.component(.weekday, from: start) - 1  // Sunday is 1 in Calendar.
        let first = calendar.date(byAdding: .day, value: -weekday - 7 * (WEEKS - 1), to: start) ?? start
        let cells = (0..<WEEKS * 7).map { calendar.date(byAdding: .day, value: $0, to: first) ?? first }
        return Grid(cells: cells, lastIndex: 7 * (WEEKS - 1) + weekday)
    }

    private static func parts(_ d: Date, _ calendar: Calendar) -> (weekday: String, month: String, day: Int) {
        var c = calendar
        c.locale = Locale(identifier: "en_US")
        let p = c.dateComponents([.weekday, .month, .day], from: d)
        return (c.shortWeekdaySymbols[(p.weekday ?? 1) - 1], c.shortMonthSymbols[(p.month ?? 1) - 1], p.day ?? 1)
    }

    /// `dayKey` of a grid day in `calendar`.
    static func dayKey(_ d: Date, calendar: Calendar) -> String {
        let p = calendar.dateComponents([.year, .month, .day], from: d)
        let pad = { (n: Int) in n < 10 ? "0\(n)" : "\(n)" }
        return "\(p.year ?? 0)-\(pad(p.month ?? 0))-\(pad(p.day ?? 0))"
    }

    /// A day's accessible name: "Thu, Oct 15: 3 questions answered, 1 concept studied".
    static func describe(_ d: Date, _ day: Activity.Day?, calendar: Calendar) -> String {
        let p = parts(d, calendar)
        let date = "\(p.weekday), \(p.month) \(p.day)"
        guard let day, Activity.total(day) > 0 else { return "\(date): no practice" }
        return "\(date): \(plural(day.answered, "question")) answered, \(plural(day.concepts, "concept")) studied"
    }

    /// The label over a day: "Oct 15 — 3".
    static func tip(_ d: Date, _ total: Int, calendar: Calendar) -> String {
        let p = parts(d, calendar)
        return "\(p.month) \(p.day) — \(total)"
    }

    /// A month's name sits over its first full week.
    static func month(weekStart: Date, calendar: Calendar) -> String {
        let p = parts(weekStart, calendar)
        return p.day <= 7 ? p.month : ""
    }

    /// Weeks shown for the card's inner width: the past year where it fits, then 26, then 13.
    static func weeksShown(width: CGFloat) -> Int { width > 820 ? 52 : width > 430 ? 26 : 13 }

    /// The square's side: grows with the space, from 10 to 22, so the weeks shown span the card.
    static func cellSize(width: CGFloat, weeks: Int) -> CGFloat {
        min(22, max(10, (width - 40) / CGFloat(weeks) - 3))
    }

    static let GAP: CGFloat = 3
    static let MONTH_ROW: CGFloat = 16

    /// The day under a point in the squares' own space (weeks shown from x = 0, months above), or
    /// nil over a gap, the month row or a day after today.
    static func index(at point: CGPoint, cell: CGFloat, weeks: Int, lastIndex: Int) -> Int? {
        let step = cell + GAP
        let y = point.y - MONTH_ROW - GAP
        guard point.x >= 0, y >= 0 else { return nil }
        let col = Int(point.x / step), row = Int(y / step)
        guard col < weeks, row < 7,
              point.x - CGFloat(col) * step <= cell, y - CGFloat(row) * step <= cell else { return nil }
        let i = (WEEKS - weeks + col) * 7 + row
        return i <= lastIndex ? i : nil
    }
}

// MARK: - Header: view tabs and ranges

private struct PracticeHeader: View {
    let panel: PracticeRules.Panel
    let range: Int?
    let onView: (PracticeRules.Panel) -> Void
    let onRange: (Int?) -> Void

    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize
    @Namespace private var indicator
    @FocusState private var focused: PracticeRules.Panel?

    var body: some View {
        if isRegularWidth && !typeSize.isAccessibilitySize {
            // One row over the rule (the ranges wrap below on the web only when they don't fit,
            // which at accessibility sizes they don't: then the phone layout below).
            HStack(alignment: .bottom, spacing: 16) {
                tabs
                Spacer(minLength: 0)
                ranges.padding(.bottom, 8)
            }
            .background(alignment: .bottom) { rule }
        } else {
            // On phones the range sits on its own row, so the tabs keep the dividing line.
            VStack(alignment: .leading, spacing: 0) {
                tabs
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(alignment: .bottom) { rule }
                ranges.padding(.top, 12).padding(.bottom, 8)
            }
        }
    }

    private var rule: some View {
        Rectangle().fill(.cardBorder).frame(height: 1).accessibilityHidden(true)
    }

    private var tabs: some View {
        HStack(spacing: 20) {
            ForEach(PracticeRules.Panel.allCases, id: \.self) { v in
                PracticeTab(label: v.label, selected: v == panel, indicator: indicator) { onView(v) }
                    .focused($focused, equals: v)
            }
        }
        .motion(Motion.reveal, value: panel)
        .onKeyPress(keys: [.leftArrow, .rightArrow, .home, .end]) { press in
            guard focused != nil else { return .ignored }
            let other: PracticeRules.Panel = panel == .overview ? .topics : .overview
            let to: PracticeRules.Panel = press.key == .home ? .overview : press.key == .end ? .topics : other
            onView(to)
            focused = to
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Practice view")
    }

    private var ranges: some View {
        // At accessibility sizes the three pills stack, so none is cut off on a phone.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            ForEach(PracticeRules.RANGES, id: \.self) { r in
                RangeButton(label: r.label, pressed: r.id == range, indicator: indicator) { onRange(r.id) }
            }
        }
        .padding(2)
        .background(.tab, in: RoundedRectangle(cornerRadius: 8))
        .motion(Motion.reveal, value: range)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Range")
    }
}

/// One underline tab: 44 tall, the selected one ink-strong with the 2pt Bankers' Green bar sliding
/// under it, over the rule.
private struct PracticeTab: View {
    let label: String
    let selected: Bool
    let indicator: Namespace.ID
    let action: () -> Void
    @State private var hovering = false

    // Touch gets the web's `pointer: coarse` 44px minimum width; the Mac keeps the text's width.
    #if os(macOS)
    private let minWidth: CGFloat? = nil
    #else
    private let minWidth: CGFloat? = 44
    #endif

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(inter(.medium, 13, .footnote))
                .foregroundStyle(selected || hovering ? Color.inkStrong : Color.cardBody)
                .frame(minWidth: minWidth, minHeight: 44)
                .overlay(alignment: .bottom) {
                    if selected {
                        Rectangle()
                            .fill(.brand)
                            .frame(height: 2)
                            .matchedGeometryEffect(id: "tab", in: indicator)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .motion(Motion.feedback, value: hovering)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

/// One range pill: the selected one sits on the sliding surface pill. 44 tall on touch (the web's
/// `pointer: coarse` minimum), 32 with a 44pt hit area on the Mac.
private struct RangeButton: View {
    let label: String
    let pressed: Bool
    let indicator: Namespace.ID
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme

    #if os(macOS)
    private let height: CGFloat = 32
    #else
    private let height: CGFloat = 44
    #endif

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(inter(.medium, 12.5, .footnote))
                .foregroundStyle(pressed || hovering ? Color.inkStrong : Color.cardBody)
                .padding(.horizontal, 12)
                .frame(minHeight: height)
                .background {
                    if pressed {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(.surface)
                            .shadow(color: shadowInk(scheme).opacity(0.05), radius: 1, y: 1)
                            .matchedGeometryEffect(id: "range", in: indicator)
                    }
                }
                .padding(.vertical, (44 - height) / 2)
                .contentShape(.rect)
                .padding(.vertical, -(44 - height) / 2)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .motion(Motion.feedback, value: hovering)
        .accessibilityAddTraits(pressed ? [.isSelected] : [])
    }
}

// MARK: - Figures

private struct PracticeFigures: View {
    let figures: [PracticeRules.Figure]
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize

    private var columns: Int {
        if typeSize.isAccessibilitySize { return isRegularWidth ? 2 : 1 }
        return isRegularWidth ? 4 : 2
    }

    var body: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 24, alignment: .topLeading), count: columns),
            alignment: .leading,
            spacing: 0
        ) {
            ForEach(figures, id: \.label) { f in
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.label)
                        .font(inter(.regular, 12, .caption))
                        .foregroundStyle(.cardBody)
                    Text(f.value)
                        .font(inter(.semibold, 20, .title3))
                        .monospacedDigit()
                        .foregroundStyle(.inkStrong)
                        .contentTransition(.numericText())
                        .frame(minHeight: 28, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 16)
    }
}

// MARK: - Topics

/// Each topic's share of the practice in the range.
private struct TopicShares: View {
    let topics: [Activity.TopicPractice]
    let range: Int?
    @State private var width: CGFloat = 0

    var body: some View {
        if topics.isEmpty {
            Text(PracticeRules.topicsEmpty(range))
                .font(inter(.regular, 13, .footnote))
                .foregroundStyle(.cardBody)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
        } else {
            let sum = topics.reduce(0) { $0 + $1.total }
            // Name, detail and percent share a line where the list is at least 560 wide, enough for
            // the longest topic; narrower, every detail sits under its name. Names never truncate.
            VStack(spacing: 0) {
                ForEach(Array(topics.enumerated()), id: \.element.topic) { i, t in
                    if i > 0 { Rectangle().fill(.cardBorder).frame(height: 1).accessibilityHidden(true) }
                    TopicRow(topic: t, share: Double(t.total) / Double(max(sum, 1)), inline: width >= 560)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Practice by topic")
        }
    }
}

private struct TopicRow: View {
    let topic: Activity.TopicPractice
    let share: Double
    let inline: Bool

    var body: some View {
        let detail = PracticeRules.topicDetail(topic)
        let percent = PracticeRules.percent(share)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                let name = Text(topic.topic)
                    .font(inter(.medium, 13.5, .subheadline))
                    .foregroundStyle(.inkStrong)
                    .fixedSize(horizontal: false, vertical: true)
                let details = Text(detail)
                    .font(inter(.regular, 12, .caption))
                    .monospacedDigit()
                    .foregroundStyle(.cardBody)
                    .fixedSize(horizontal: false, vertical: true)
                if inline {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        name.layoutPriority(1)
                        details
                    }
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        name
                        details
                    }
                }
                Spacer(minLength: 0)
                Text(percent)
                    .font(inter(.regular, 13, .footnote))
                    .monospacedDigit()
                    .foregroundStyle(.ink)
            }
            TopicMeter(share: share)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [topic.topic, detail, percent].filter { !$0.isEmpty }.joined(separator: ", ")))
    }
}

/// The share as a meter: grows in from zero when first shown, then eases to new values; neither
/// moves with Reduce Motion on.
private struct TopicMeter: View {
    let share: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

    var body: some View {
        Capsule()
            .fill(.ink.opacity(0.1))
            .frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule()
                        .fill(.meter)
                        .frame(width: geo.size.width * (grown || reduceMotion ? share : 0))
                        .animation(reduceMotion ? nil : Motion.morph, value: share)
                }
            }
            .clipShape(.capsule)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion, !grown else { return }
                withAnimation(Motion.grow) { grown = true }
            }
    }
}

// MARK: - The year grid

/// The day the label is over: shown at once for a tap or keyboard focus, and only once the pointer
/// settles for hover, so sweeping across the grid flashes nothing.
@MainActor @Observable final class PracticeTip {
    private(set) var shown: Int?
    /// The hover wait in flight, if any (tests await it).
    @ObservationIgnored private(set) var pending: Task<Void, Never>?
    let settle: Duration

    nonisolated init(settle: Duration = PracticeRules.HOVER_SETTLE) {
        self.settle = settle
    }

    /// Shows the label over day `i` (nil hides it); `wait` makes it wait for the pointer to settle.
    func show(_ i: Int?, wait: Bool = false) {
        pending?.cancel()
        pending = nil
        guard wait else {
            shown = i
            return
        }
        shown = nil
        let settle = settle
        pending = Task { [weak self] in
            try? await Task.sleep(for: settle)
            guard !Task.isCancelled else { return }
            self?.shown = i
        }
    }
}

private struct ActivityGrid: View {
    let days: [String: Activity.Day]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var today = Date()
    @State private var width: CGFloat = 0
    @State private var selected: Int?
    @State private var hovered: Int?
    @State private var tip = PracticeTip()
    @State private var labelsWidth: CGFloat = 0
    @State private var tipSize: CGSize = .zero
    @FocusState private var focused: Bool

    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    var body: some View {
        let calendar = calendar
        let grid = PracticeRules.grid(today: today, calendar: calendar)
        let weeks = PracticeRules.weeksShown(width: width)
        let cell = PracticeRules.cellSize(width: width, weeks: weeks)
        let firstShown = (PracticeRules.WEEKS - weeks) * 7
        let current = max(selected ?? grid.lastIndex, firstShown)
        let step = cell + PracticeRules.GAP
        let gridWidth = CGFloat(weeks) * step - PracticeRules.GAP
        let gridHeight = PracticeRules.MONTH_ROW + 7 * step
        let totals = grid.cells.map { Activity.total(days[PracticeRules.dayKey($0, calendar: calendar)]) }
        let shades = (0...4).map { Self.shade($0) }
        let isFocused = focused

        HStack(alignment: .top, spacing: 8) {
            dayNames(cell: cell)
            ZStack(alignment: .topLeading) {
                months(grid: grid, weeks: weeks, step: step, calendar: calendar)
                Canvas { context, _ in
                    for col in 0..<weeks {
                        for row in 0..<7 {
                            let i = (PracticeRules.WEEKS - weeks + col) * 7 + row
                            guard i <= grid.lastIndex else { continue }
                            let rect = CGRect(
                                x: CGFloat(col) * step,
                                y: PracticeRules.MONTH_ROW + PracticeRules.GAP + CGFloat(row) * step,
                                width: cell, height: cell
                            )
                            context.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(shades[PracticeRules.shade(totals[i])]))
                            if isFocused && i == current {
                                context.stroke(
                                    Path(roundedRect: rect.insetBy(dx: -2, dy: -2), cornerRadius: 4),
                                    with: .color(Color(Token.focus)), lineWidth: 2
                                )
                            }
                        }
                    }
                }
                .frame(width: gridWidth, height: gridHeight)
                .contentShape(.rect)
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let point):
                        let i = PracticeRules.index(at: point, cell: cell, weeks: weeks, lastIndex: grid.lastIndex)
                        // Moving between days keeps the label up; a new square restarts the wait.
                        guard let i, i != hovered else { return }
                        hovered = i
                        tip.show(i, wait: true)
                    case .ended:
                        hovered = nil
                        tip.show(nil)
                    }
                }
                .gesture(SpatialTapGesture().onEnded { value in
                    guard let i = PracticeRules.index(at: value.location, cell: cell, weeks: weeks, lastIndex: grid.lastIndex) else { return }
                    selected = i
                    #if os(macOS)
                    // A click focuses the day, which shows its label at once (the web's click).
                    focused = true
                    tip.show(i)
                    #else
                    // Touch has no hover or focus: a tap shows the label, a second tap hides it.
                    tip.show(tip.shown == i ? nil : i)
                    #endif
                })
                .focusable()
                .focusEffectDisabled()
                .focused($focused)
                .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow, .home, .end]) { press in
                    let name: String = switch press.key {
                    case .upArrow: "ArrowUp"
                    case .downArrow: "ArrowDown"
                    case .leftArrow: "ArrowLeft"
                    case .rightArrow: "ArrowRight"
                    case .home: "Home"
                    default: "End"
                    }
                    // Narrow cards hide the oldest weeks, so keys stop at the oldest shown.
                    guard let to = Activity.nextDay(name, current, firstShown, grid.lastIndex) else { return .ignored }
                    selected = to
                    tip.show(to)
                    return .handled
                }
                .onChange(of: focused) { _, now in
                    // Focus shows the label at once; leaving the grid hides it and returns the
                    // stop to today, which every width shows.
                    if now {
                        tip.show(current)
                    } else {
                        tip.show(nil)
                        selected = nil
                    }
                }
                .onChange(of: weeks) { _, _ in
                    // A label whose day is no longer shown goes.
                    if let shown = tip.shown, shown < firstShown { tip.show(nil) }
                }
                .accessibilityElement()
                .accessibilityLabel("Practice by day")
                .accessibilityValue(PracticeRules.describe(grid.cells[current], days[PracticeRules.dayKey(grid.cells[current], calendar: calendar)], calendar: calendar))
                .accessibilityAdjustableAction { direction in
                    let name = direction == .increment ? "ArrowRight" : "ArrowLeft"
                    if let to = Activity.nextDay(name, current, firstShown, grid.lastIndex) { selected = to }
                }
            }
            .frame(width: gridWidth, height: gridHeight, alignment: .topLeading)
        }
        .overlay(alignment: .topLeading) {
            if let i = tip.shown, i >= firstShown, i <= grid.lastIndex {
                let col = CGFloat(i / 7 - (PracticeRules.WEEKS - weeks))
                let row = CGFloat(i % 7)
                let boxWidth = labelsWidth + 8 + gridWidth
                let center = labelsWidth + 8 + col * step + cell / 2
                let x = max(0, min(boxWidth - tipSize.width, center - tipSize.width / 2))
                let y = PracticeRules.MONTH_ROW + PracticeRules.GAP + row * step - tipSize.height - 6
                Text(PracticeRules.tip(grid.cells[i], totals[i], calendar: calendar))
                    .font(inter(.medium, 13, .footnote))
                    .monospacedDigit()
                    .foregroundStyle(.onInk)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.inkStrong, in: RoundedRectangle(cornerRadius: 6))
                    .shadow(color: shadowInk(scheme).opacity(0.1), radius: 8, y: 6)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { tipSize = $0 }
                    .opacity(tipSize == .zero ? 0 : 1)
                    .offset(x: x, y: y)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : Motion.feedback, value: tip.shown)
        // Both bounds: the frame takes the card's width even while the squares are still sized
        // for a wider one, so the grid follows the card down instead of holding it open.
        .frame(minWidth: 0, maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// Mon, Wed and Fri beside their rows.
    private func dayNames(cell: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: PracticeRules.GAP) {
            Color.clear.frame(height: PracticeRules.MONTH_ROW)
            ForEach(Array(["", "Mon", "", "Wed", "", "Fri", ""].enumerated()), id: \.offset) { _, name in
                Text(name)
                    .font(Self.axisFont)
                    .foregroundStyle(.muted)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(height: cell)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { labelsWidth = $0 }
        .accessibilityHidden(true)
    }

    /// A month's name over its first full week; it overflows instead of widening its week.
    private func months(grid: PracticeRules.Grid, weeks: Int, step: CGFloat, calendar: Calendar) -> some View {
        ForEach(0..<weeks, id: \.self) { col in
            let w = PracticeRules.WEEKS - weeks + col
            let name = PracticeRules.month(weekStart: grid.cells[w * 7], calendar: calendar)
            if !name.isEmpty {
                Text(name)
                    .font(Self.axisFont)
                    .foregroundStyle(.muted)
                    .lineLimit(1)
                    .fixedSize()
                    .offset(x: CGFloat(col) * step)
                    .accessibilityHidden(true)
            }
        }
    }

    /// The grid's axis labels stay 11pt: they're tied to the squares' size, and VoiceOver reads each
    /// day in full.
    private static let axisFont = Font.custom(TextStyle.Weight.regular.postScriptName, fixedSize: 11)

    /// Squares darken in Bankers' Green: none, 1–2, 3–5, 6–9, 10+ in a day. An empty day is a faint
    /// ink tint so the grid's shape still reads; the first green step stays clearly apart from it.
    static func shade(_ step: Int) -> Color {
        switch step {
        case 0: Color.ink.mix(with: .surface, by: 0.92, in: .perceptual)
        case 1: Color.brand.mix(with: .surface, by: 0.45, in: .perceptual)
        case 2: Color.brand.mix(with: .surface, by: 0.30, in: .perceptual)
        case 3: Color.brand.mix(with: .surface, by: 0.15, in: .perceptual)
        default: .brand
        }
    }
}

/// The web's shadows are black in both themes: the darkest ink token of each.
private func shadowInk(_ scheme: ColorScheme) -> Color { scheme == .dark ? .onInk : .inkStrong }

/// Inter at one of the web's exact sizes, scaling with Dynamic Type.
private func inter(_ weight: TextStyle.Weight, _ size: CGFloat, _ relativeTo: Font.TextStyle) -> Font {
    .custom(weight.postScriptName, size: size, relativeTo: relativeTo)
}

#Preview {
    ScrollView {
        PracticeView(progress: Progress.State())
            .padding(16)
    }
    .background(.page)
    .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
}
