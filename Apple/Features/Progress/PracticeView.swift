import Accessibility
import Charts
import SwiftUI

/// src/components/report/Practice.tsx. Practice over time, in one card. Overview: the figures for a
/// range, and a Swift Charts heat map of the past year, one square per day, shaded by how much was
/// practiced (narrower cards show the last 26 or 13 weeks, as `.practice-grid` in index.css does).
/// Topics: where that practice went, each topic's share a system linear progress view. ReportCardView
/// places it on Progress with the student's progress.
///
/// iPhone layout (compared with the web at 375 px): the web's phone layout is already one column
/// and nothing in it is secondary, so the order and hierarchy stay as they are: the "Practice"
/// heading with the range menu ("7 days", "30 days", "All time") on its right, then the card with
/// the Overview / Topics segmented control, the figures 2 × 2, then the grid at 13 weeks (26 in
/// landscape, by the card's width, the web's container rule). What adapts is the interaction: a
/// day's label shows on a tap (tap the same square again to hide it) in place of hover and focus,
/// which a touch screen doesn't have; VoiceOver reads the grid as one adjustable element ("Practice
/// by day", the selected day's description as its value, swipe up or down to move a week) instead
/// of 364 squares. iPad and Mac follow Laptop L: the figures four across, the full 52-week grid, a
/// topic's details inline beside its name; the day label shows when the pointer rests on a day
/// (350 ms) or at once on keyboard focus or a click (Mac), and the arrow keys, Home and End move
/// between days, as on the web. At accessibility text sizes the figures go one (iPhone) or two
/// (iPad, Mac) across, so nothing is cut off; the grid's 11pt axis labels stay fixed to the squares.
/// The heading and card are DashboardView's shared Panel; the range and view controls hide while
/// there is no practice, as on the web.
///
/// The range and view survive leaving the page and coming back (the web keeps them on the history
/// entry, so Back from a question returns to them) through `SceneStorage`; a first visit shows
/// 30 days and Overview.
///
/// Native touches: the range is the system menu picker in the heading (it replaces the web's pill
/// row and saves a line), the view the system segmented control (its own arrow keys and selected
/// state), the topic meters the system linear progress view, the grid `RectangleMark`s with a chart
/// descriptor for Audio Graphs; the card eases between views and ranges, a crossfade with Reduce
/// Motion.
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
        Panel(title: "Practice") {
            if !empty {
                Picker("Range", selection: Binding(get: { range }, set: { select(range: $0) })) {
                    ForEach(PracticeRules.RANGES, id: \.self) { r in
                        Text(r.label).tag(r.id)
                    }
                }
                .systemSelect("Range", value: PracticeRules.RANGES.first { $0.id == range }?.label ?? "")
                .fixedSize()
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                if empty {
                    Text(PracticeRules.EMPTY)
                        .font(.inter(.regular, size: 13, relativeTo: .footnote))
                        .foregroundStyle(.cardBody)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Picker("Practice view", selection: Binding(get: { panel }, set: { select(panel: $0) })) {
                        ForEach(PracticeRules.Panel.allCases, id: \.self) { v in
                            Text(v.label).tag(v)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 320)
                    .padding(.bottom, 8)
                }
                panelContent(days: days, empty: empty)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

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
    /// "Mon, Oct 13": a day as the grid names it.
    static func dayName(_ d: Date, calendar: Calendar) -> String {
        let p = parts(d, calendar)
        return "\(p.weekday), \(p.month) \(p.day)"
    }

    static func describe(_ d: Date, _ day: Activity.Day?, calendar: Calendar) -> String {
        let date = dayName(d, calendar: calendar)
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
                        .font(.inter(.regular, size: 12, relativeTo: .caption))
                        .foregroundStyle(.cardBody)
                    Text(f.value)
                        .font(.inter(.semibold, size: 20, relativeTo: .title3))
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
                .font(.inter(.regular, size: 13, relativeTo: .footnote))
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
                    .font(.inter(.medium, size: 13.5, relativeTo: .subheadline))
                    .foregroundStyle(.inkStrong)
                    .fixedSize(horizontal: false, vertical: true)
                let details = Text(detail)
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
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
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .monospacedDigit()
                    .foregroundStyle(.ink)
            }
            Bar(value: share)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [topic.topic, detail, percent].filter { !$0.isEmpty }.joined(separator: ", ")))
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

        HStack(alignment: .top, spacing: 8) {
            dayNames(cell: cell)
            ZStack(alignment: .topLeading) {
                months(grid: grid, weeks: weeks, step: step, calendar: calendar)
                // Each shown week a column, Sunday on top; the scales count in squares plus their
                // gap, so a square lands exactly where `PracticeRules.index(at:)` looks for it.
                let side = Double(cell / step)
                let top = 7 - (1 - side)
                Chart {
                    ForEach(Array(firstShown...grid.lastIndex), id: \.self) { i in
                        let col = Double(i / 7 - (PracticeRules.WEEKS - weeks))
                        let row = Double(i % 7)
                        RectangleMark(
                            xStart: .value("Week", col),
                            xEnd: .value("Week", col + side),
                            yStart: .value("Day", top - row - side),
                            yEnd: .value("Day", top - row)
                        )
                        .foregroundStyle(shades[PracticeRules.shade(totals[i])])
                        .cornerRadius(3)
                    }
                }
                // The web shows no axes or grid lines: the day and month names sit outside.
                .chartXScale(domain: 0...(Double(weeks) - (1 - side)))
                .chartYScale(domain: 0...top)
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartLegend(.hidden)
                .frame(width: gridWidth, height: 7 * step - PracticeRules.GAP)
                .padding(.top, PracticeRules.MONTH_ROW + PracticeRules.GAP)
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
                // The system's focus ring around the grid; the label marks the day.
                .focusable()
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
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Practice by day")
                .accessibilityValue(PracticeRules.describe(grid.cells[current], days[PracticeRules.dayKey(grid.cells[current], calendar: calendar)], calendar: calendar))
                .accessibilityAdjustableAction { direction in
                    let name = direction == .increment ? "ArrowRight" : "ArrowLeft"
                    if let to = Activity.nextDay(name, current, firstShown, grid.lastIndex) { selected = to }
                }
                .accessibilityChartDescriptor(PracticeDescriptor(
                    cells: Array(grid.cells[firstShown...grid.lastIndex]), days: days, calendar: calendar))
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
                    .font(.inter(.medium, size: 13, relativeTo: .footnote))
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

/// The grid for Audio Graphs and VoiceOver's chart rotor: "Practice by day", one point per shown
/// day (questions and concepts together), each named as the grid's value names it.
private struct PracticeDescriptor: AXChartDescriptorRepresentable {
    let cells: [Date]
    let days: [String: Activity.Day]
    let calendar: Calendar

    func makeChartDescriptor() -> AXChartDescriptor {
        AXChartDescriptor(
            title: "Practice by day",
            summary: nil,
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: series
        )
    }

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {
        descriptor.xAxis = xAxis
        descriptor.yAxis = yAxis
        descriptor.series = series
    }

    private var names: [String] { cells.map { PracticeRules.dayName($0, calendar: calendar) } }

    private func day(_ d: Date) -> Activity.Day? { days[PracticeRules.dayKey(d, calendar: calendar)] }

    private var xAxis: AXCategoricalDataAxisDescriptor {
        AXCategoricalDataAxisDescriptor(title: "Day", categoryOrder: names)
    }

    private var yAxis: AXNumericDataAxisDescriptor {
        let most = cells.map { Activity.total(day($0)) }.max() ?? 0
        return AXNumericDataAxisDescriptor(
            title: "Questions and concepts",
            range: 0...Double(max(most, 1)),
            gridlinePositions: [],
            valueDescriptionProvider: { String(Int($0)) }
        )
    }

    private var series: [AXDataSeriesDescriptor] {
        let labels = names
        let points = cells.indices.map { i in
            AXDataPoint(
                x: labels[i],
                y: Double(Activity.total(day(cells[i]))),
                label: PracticeRules.describe(cells[i], day(cells[i]), calendar: calendar)
            )
        }
        return [AXDataSeriesDescriptor(name: "Questions and concepts", isContinuous: false, dataPoints: points)]
    }
}

#Preview {
    ScrollView {
        PracticeView(progress: Progress.State())
            .padding(16)
    }
    .background(.page)
    .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
}
