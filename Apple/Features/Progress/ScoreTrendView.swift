import Accessibility
import Charts
import SwiftUI

/// src/components/report/ScoreTrend.tsx. Whether the student is improving: their average drill
/// score for each of the last 12 weeks, one Swift Charts bar per week out of 10. Weeks without a
/// scored drill get no bar rather than reading as 0. Under the chart, one line describes the week
/// shown ("This week: average 8.2 across 66 answers"); a short Bankers' Green rule sits under that
/// week's bar. Until the first scored drill the card holds the web's empty copy instead.
/// ReportCardView places it on Progress (two thirds of the row beside Mock interviews on iPad and
/// Mac).
///
/// iPhone layout (compared with the web at 375 px): the web's phone layout is already one column
/// and the card is small, so nothing moves or hides: the "Score trend" heading with "Average drill
/// score by week" beside it, then the card with the 0 / 5 / 10 scale and its grid lines, the twelve
/// weeks' bars (24 pt at most), the axis labels (every fourth week's date, then "Now") and the week
/// line. What adapts is the interaction: a tap on a week selects it and shows it in the line, in
/// place of hover, which a touch screen doesn't have. iPad and Mac follow Laptop L: the same card,
/// wider; the pointer resting on a week shows it, a click selects it, and the arrow keys, Home and
/// End move the selection, as on the web. The heading and card are DashboardView's shared Panel.
/// At accessibility text sizes the heading, its note and the week line wrap; the scale and axis
/// labels stay 11 pt, tied to the plot's geometry. On the Mac a click focuses the chart so the
/// arrow keys carry on from it; the focus ring shows only for keyboard focus, as the web's
/// `:focus-visible` does.
///
/// Native touches: Swift Charts (`BarMark`, `RuleMark`, `chartXSelection`), so VoiceOver reads each
/// bar by the web's `aria-label` and offers Audio Graphs through the chart descriptor; one
/// `.selection` haptic when a tap picks a new week (not on hover or keys); the bars grow in once
/// and ease to new averages, both instant with Reduce Motion.
struct ScoreTrendView: View {
    let progress: Progress.State

    var body: some View {
        // Computed once per progress change; hovering and selecting only redraw the chart below.
        ScoreTrendCard(weeks: Activity.scoreByWeek(progress, ScoreTrendRules.WEEKS))
    }
}

// MARK: - Rules

/// ScoreTrend.tsx's own rules, pure, so ScoreTrendViewTests can pin them to the web's rendered card.
enum ScoreTrendRules {
    static let WEEKS = 12
    static let LAST = WEEKS - 1
    /// The plot's height (`h-[136px]`).
    static let PLOT: CGFloat = 136
    static let EMPTY = "Your weekly average shows up here after your first scored drill, so you can see whether you're improving."

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    private static let MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// `toLocaleDateString('en-US', { month: 'short', day: 'numeric' })`: "Oct 15".
    static func date(_ t: Double, calendar: Calendar) -> String {
        let p = calendar.dateComponents([.month, .day], from: Date(timeIntervalSince1970: t / 1000))
        return "\(MONTHS[(p.month ?? 1) - 1]) \(p.day ?? 1)"
    }

    static func plural(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

    /// Whether any week has a scored drill; otherwise the card shows `EMPTY`.
    static func hasScores(_ weeks: [Activity.Week]) -> Bool { weeks.contains { $0.average != nil } }

    /// A week's accessible name, and the line under the chart for the week shown.
    static func describe(_ weeks: [Activity.Week], _ i: Int, calendar: Calendar) -> String {
        let w = weeks[i]
        let label = i == LAST ? "This week" : "Week of \(date(w.start, calendar: calendar))"
        guard let average = w.average else { return "\(label): no scored drills" }
        return "\(label): average \(Mock.toFixed1(average)) across \(plural(w.answers, "answer"))"
    }

    /// The label under a column: "Now" for this week, the date every fourth week, else nothing.
    static func axisLabel(_ weeks: [Activity.Week], _ i: Int, calendar: Calendar) -> String {
        i == LAST ? "Now" : i % 4 == 0 ? date(weeks[i].start, calendar: calendar) : ""
    }

    /// A bar's height in percent of the plot; at least 2 so a low score still shows.
    static func barPercent(_ average: Double) -> Double { max(2, average * 10) }

    /// The web staggers its bars left to right, counting only weeks with a bar (`--i`). Swift Charts
    /// grows the bars together, so only the tests read this now.
    static func stagger(_ weeks: [Activity.Week], _ i: Int) -> Int {
        weeks[..<i].filter { $0.average != nil }.count
    }

    /// The week a key moves the selection to from week `i` (keys by the web's names), clamped to
    /// the chart; nil for other keys.
    static func target(_ key: String, from i: Int) -> Int? {
        let to: Int? = switch key {
        case "ArrowLeft": i - 1
        case "ArrowRight": i + 1
        case "Home": 0
        case "End": LAST
        default: nil
        }
        return to.map(clamp)
    }

    static func clamp(_ i: Int) -> Int { max(0, min(LAST, i)) }
}

// MARK: - The card (Dashboard.tsx's Panel)

private struct ScoreTrendCard: View {
    let weeks: [Activity.Week]

    var body: some View {
        Panel(title: "Score trend") {
            Text("Average drill score by week")
                .font(.inter(.regular, size: 12, relativeTo: .caption))
                .foregroundStyle(.cardBody)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        } content: {
            if ScoreTrendRules.hasScores(weeks) {
                ScoreTrendChart(weeks: weeks)
            } else {
                Text(ScoreTrendRules.EMPTY)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.cardBody)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - The chart

private struct ScoreTrendChart: View {
    let weeks: [Activity.Week]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The week the arrow keys move from (the web's roving tab stop).
    @State private var selected = ScoreTrendRules.LAST
    /// The week the line under the chart describes, and the rule sits under.
    @State private var shown = ScoreTrendRules.LAST
    @State private var hovered: Int?
    /// What a tap or click picks (`chartXSelection`); it may clear when the touch ends, so only a
    /// new week is acted on.
    @State private var picked: Double?
    /// The week a tap last picked: the haptic's trigger.
    @State private var tapped: Int?
    @State private var grown = false
    /// The plot's frame in the chart's own space, for hover and the focus ring.
    @State private var plot: CGRect = .zero
    @FocusState private var focused: Bool
    /// The web's `:focus-visible`: the ring shows for keyboard focus, not after a click.
    @State private var keyboardFocus = false
    @State private var clickFocus = false

    private static let gap: CGFloat = 4
    nonisolated private static let space = "scoreTrend"
    /// The scale and axis labels stay 11pt: they're tied to the plot, and VoiceOver reads each week
    /// in full.
    private static let axisFont = Font.custom(TextStyle.Weight.regular.postScriptName, fixedSize: 11)

    /// One week's slot across the plot (the x scale runs -0.5…11.5).
    private var step: CGFloat { plot.width / CGFloat(ScoreTrendRules.WEEKS) }
    /// The web's column (its slot less the 4pt gap) and the bar in it, 24 at most.
    private var columnWidth: CGFloat { max(1, step - Self.gap) }

    var body: some View {
        let calendar = ScoreTrendRules.calendar
        let line = ScoreTrendRules.describe(weeks, shown, calendar: calendar)
        VStack(alignment: .leading, spacing: 0) {
            chart(calendar)
                .padding(.top, 8)
            Text(line)
                .font(.inter(.regular, size: 12, relativeTo: .caption))
                .monospacedDigit()
                .foregroundStyle(.cardBody)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
        }
        // The web's `aria-live="polite"` line.
        .onChange(of: line) { _, text in AccessibilityNotification.Announcement(text).post() }
        .onAppear {
            withAnimation(reduceMotion ? nil : Motion.grow) { grown = true }
        }
    }

    private func chart(_ calendar: Calendar) -> some View {
        let half = Double(columnWidth / max(step, 1)) / 2
        let labelled = weeks.indices.filter { !ScoreTrendRules.axisLabel(weeks, $0, calendar: calendar).isEmpty }
        return Chart {
            ForEach(weeks.indices, id: \.self) { i in
                if let average = weeks[i].average {
                    BarMark(
                        x: .value("Week", Double(i)),
                        y: .value("Average", grown || reduceMotion ? ScoreTrendRules.barPercent(average) / 10 : 0),
                        width: .fixed(min(24, columnWidth))
                    )
                    .foregroundStyle(Color.chart)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
                    .opacity(hovered == i ? 0.8 : 1)
                    .accessibilityLabel(ScoreTrendRules.describe(weeks, i, calendar: calendar))
                }
            }
            // A short mark under the week the line below describes.
            RuleMark(
                xStart: .value("Week", Double(shown) - half),
                xEnd: .value("Week", Double(shown) + half),
                y: .value("Average", 0)
            )
            .lineStyle(StrokeStyle(lineWidth: 2))
            .foregroundStyle(Color.brand)
            .offset(y: 2)
            .accessibilityHidden(true)
        }
        .chartXScale(domain: -0.5...(Double(ScoreTrendRules.LAST) + 0.5))
        .chartYScale(domain: 0...10)
        .chartYAxis {
            // 0, 5 and 10 beside the plot, the hairlines across it, the baseline stronger.
            AxisMarks(position: .leading, values: [0.0, 5, 10]) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1))
                    .foregroundStyle(value.index == 0 ? Color.cardBorderHover : Color.cardBorder)
                AxisValueLabel {
                    Text(verbatim: "\(Int(value.as(Double.self) ?? 0))")
                        .font(Self.axisFont)
                        .monospacedDigit()
                        .foregroundStyle(.muted)
                }
            }
        }
        .chartXAxis {
            // Every fourth week's date, then "Now"; a date overflows its narrow column.
            AxisMarks(values: labelled.map(Double.init)) { value in
                AxisValueLabel(collisionResolution: .disabled) {
                    Text(ScoreTrendRules.axisLabel(weeks, labelled[value.index], calendar: calendar))
                        .font(Self.axisFont)
                        .foregroundStyle(.muted)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
        }
        .chartLegend(.hidden)
        .chartPlotStyle { area in
            area
                .frame(height: ScoreTrendRules.PLOT)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { plot = $0 }
                .overlay(alignment: .topLeading) {
                    if focused && keyboardFocus && plot.width > 0 {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(.focus, lineWidth: 2)
                            .frame(width: columnWidth + 8, height: ScoreTrendRules.PLOT + 8)
                            .offset(x: CGFloat(selected) * step + Self.gap / 2 - 4, y: -4)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
        }
        .animation(Motion.resolved(Motion.morph, reduceMotion: reduceMotion), value: weeks)
        .animation(reduceMotion ? nil : Motion.reveal, value: shown)
        .animation(reduceMotion ? nil : Motion.feedback, value: hovered)
        .coordinateSpace(.named(Self.space))
        .chartXSelection(value: $picked)
        .onChange(of: picked) { _, value in
            guard let value else { return }
            click(ScoreTrendRules.clamp(Int(value.rounded())))
        }
        .sensoryFeedback(.selection, trigger: tapped)
        .onContinuousHover { phase in
            switch phase {
            case .active(let point):
                guard plot.width > 0, point.x >= plot.minX, point.x < plot.maxX else { return }
                let i = ScoreTrendRules.clamp(Int((point.x - plot.minX) / step))
                hovered = i
                shown = i
            case .ended:
                hovered = nil
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(keys: [.leftArrow, .rightArrow, .home, .end]) { press in
            let name: String = switch press.key {
            case .leftArrow: "ArrowLeft"
            case .rightArrow: "ArrowRight"
            case .home: "Home"
            default: "End"
            }
            guard let to = ScoreTrendRules.target(name, from: selected) else { return .ignored }
            keyboardFocus = true
            move(to)
            return .handled
        }
        // Focus arriving shows the selected week, as the web's button focus does.
        .onChange(of: focused) { _, now in
            if now { shown = selected }
            keyboardFocus = now && !clickFocus
            clickFocus = false
        }
        .accessibilityChartDescriptor(ScoreTrendDescriptor(weeks: weeks))
    }

    private func move(_ i: Int) {
        let next = ScoreTrendRules.clamp(i)
        selected = next
        shown = next
    }

    private func click(_ i: Int) {
        move(i)
        tapped = i
        #if os(macOS)
        // A click focuses the chart, so the arrow keys carry on from it (the web's click), without
        // the keyboard ring.
        keyboardFocus = false
        if !focused {
            clickFocus = true
            focused = true
        }
        #endif
    }
}

/// The chart for Audio Graphs and VoiceOver's chart rotor: "Average score by week", one point per
/// week with a scored drill, each named as its bar is.
private struct ScoreTrendDescriptor: AXChartDescriptorRepresentable {
    let weeks: [Activity.Week]

    func makeChartDescriptor() -> AXChartDescriptor {
        AXChartDescriptor(
            title: "Average score by week",
            summary: nil,
            xAxis: xAxis,
            yAxis: AXNumericDataAxisDescriptor(
                title: "Average score",
                range: 0...10,
                gridlinePositions: [0, 5, 10],
                valueDescriptionProvider: Mock.toFixed1
            ),
            additionalAxes: [],
            series: series
        )
    }

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {
        descriptor.xAxis = xAxis
        descriptor.series = series
    }

    private var names: [String] {
        let calendar = ScoreTrendRules.calendar
        return weeks.indices.map { i in
            i == ScoreTrendRules.LAST ? "This week" : "Week of \(ScoreTrendRules.date(weeks[i].start, calendar: calendar))"
        }
    }

    private var xAxis: AXCategoricalDataAxisDescriptor {
        AXCategoricalDataAxisDescriptor(title: "Week", categoryOrder: names)
    }

    private var series: [AXDataSeriesDescriptor] {
        let calendar = ScoreTrendRules.calendar
        let labels = names
        let points = weeks.indices.compactMap { i in
            weeks[i].average.map {
                AXDataPoint(x: labels[i], y: $0, label: ScoreTrendRules.describe(weeks, i, calendar: calendar))
            }
        }
        return [AXDataSeriesDescriptor(name: "Average score", isContinuous: false, dataPoints: points)]
    }
}

#Preview {
    ScrollView {
        ScoreTrendView(progress: Progress.State())
            .padding(16)
    }
    .background(.page)
}
