import SwiftUI

/// src/components/report/ScoreTrend.tsx. Whether the student is improving: their average drill
/// score for each of the last 12 weeks, one column per week out of 10. Weeks without a scored drill
/// stay empty rather than reading as 0. Under the chart, one line describes the week shown ("This
/// week: average 8.2 across 66 answers"); a short Bankers' Green mark sits under that week's column.
/// Until the first scored drill the card holds the web's empty copy instead. ReportCardView places
/// it on Progress (two thirds of the row beside Mock interviews on iPad and Mac).
///
/// iPhone layout (compared with the web at 375 px): the web's phone layout is already one column
/// and the card is small, so nothing moves or hides: the "Score trend" heading with "Average drill
/// score by week" beside it, then the card with the 0 / 5 / 10 scale, the twelve columns over their
/// hairlines, the axis labels (every fourth week's date, then "Now") and the week line. What adapts
/// is the interaction: a tap on a column selects that week and shows it in the line, in place of
/// hover, which a touch screen doesn't have; VoiceOver reads each column as a button named the way
/// the web's `aria-label` names it. A column stays a column, not a 44 pt control (twelve of those
/// would not fit the card, as the web's own comment says); VoiceOver and the keyboard reach every
/// week. iPad and Mac follow Laptop L: the same card, wider; the pointer resting on a column shows
/// its week, a click selects it, and the arrow keys, Home and End move the selection, as on the web.
/// The heading and card are DashboardView's shared Panel. At accessibility text sizes the heading,
/// its note and the week line wrap; the scale and axis labels stay 11 pt, tied to the plot's
/// geometry. On the Mac a click focuses the plot so the arrow keys carry on from it; the focus ring
/// shows only for keyboard focus, as the web's `:focus-visible` does.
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

    /// Bars grow left to right, counting only weeks with a bar (`--i`).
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
                .font(inter(.regular, 12, .caption))
                .foregroundStyle(.cardBody)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        } content: {
            if ScoreTrendRules.hasScores(weeks) {
                ScoreTrendChart(weeks: weeks)
            } else {
                Text(ScoreTrendRules.EMPTY)
                    .font(inter(.regular, 13, .footnote))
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
    /// The week the line under the chart describes, and the mark sits under.
    @State private var shown = ScoreTrendRules.LAST
    @State private var hovered: Int?
    @State private var grown = false
    @State private var plotWidth: CGFloat = 0
    @FocusState private var focused: Bool
    /// The web's `:focus-visible`: the ring shows for keyboard focus, not after a click.
    @State private var keyboardFocus = false
    @State private var clickFocus = false

    private static let gap: CGFloat = 4
    /// The scale and axis labels stay 11pt: they're tied to the plot, and VoiceOver reads each week
    /// in full.
    private static let axisFont = Font.custom(TextStyle.Weight.regular.postScriptName, fixedSize: 11)

    private var columnWidth: CGFloat {
        max(0, (plotWidth - Self.gap * CGFloat(ScoreTrendRules.LAST)) / CGFloat(ScoreTrendRules.WEEKS))
    }

    var body: some View {
        let calendar = ScoreTrendRules.calendar
        let line = ScoreTrendRules.describe(weeks, shown, calendar: calendar)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                scale
                VStack(alignment: .leading, spacing: 0) {
                    plot(calendar)
                    axis(calendar)
                        .padding(.top, 8)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.top, 8)
            Text(line)
                .font(inter(.regular, 12, .caption))
                .monospacedDigit()
                .foregroundStyle(.cardBody)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
        }
        // The web's `aria-live="polite"` line.
        .onChange(of: line) { _, text in AccessibilityNotification.Announcement(text).post() }
        .onAppear { grown = true }
    }

    /// 10, 5 and 0 beside the plot, each centered on its hairline.
    private var scale: some View {
        Color.clear
            .frame(width: 20, height: ScoreTrendRules.PLOT)
            .overlay(alignment: .topTrailing) {
                scaleLabel("10").alignmentGuide(.top) { $0[VerticalAlignment.center] }
            }
            .overlay(alignment: .trailing) { scaleLabel("5") }
            .overlay(alignment: .bottomTrailing) {
                scaleLabel("0").alignmentGuide(.bottom) { $0[VerticalAlignment.center] }
            }
            .accessibilityHidden(true)
    }

    private func scaleLabel(_ text: String) -> some View {
        Text(text)
            .font(Self.axisFont)
            .monospacedDigit()
            .foregroundStyle(.muted)
            .fixedSize()
    }

    private func plot(_ calendar: Calendar) -> some View {
        let width = columnWidth
        let step = width + Self.gap
        return HStack(spacing: Self.gap) {
            ForEach(weeks.indices, id: \.self) { i in
                column(i, calendar)
            }
        }
        .frame(height: ScoreTrendRules.PLOT)
        .background { hairlines }
        .overlay(alignment: .topLeading) {
            if width > 0 {
                // A short mark under the week the line below describes.
                Rectangle()
                    .fill(.brand)
                    .frame(width: width, height: 2)
                    .offset(x: CGFloat(shown) * step, y: ScoreTrendRules.PLOT + 2)
                    .animation(reduceMotion ? nil : Motion.reveal, value: shown)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topLeading) {
            if focused && keyboardFocus && width > 0 {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(.focus, lineWidth: 2)
                    .frame(width: width + 8, height: ScoreTrendRules.PLOT + 8)
                    .offset(x: CGFloat(selected) * step - 4, y: -4)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { plotWidth = $0 }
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
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Average score by week")
    }

    /// Top and middle hairlines, and the stronger baseline.
    private var hairlines: some View {
        Color.clear
            .overlay(alignment: .top) { Rectangle().fill(.cardBorder).frame(height: 1) }
            .overlay(alignment: .center) { Rectangle().fill(.cardBorder).frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().fill(.cardBorderHover).frame(height: 1) }
            .accessibilityHidden(true)
    }

    private func column(_ i: Int, _ calendar: Calendar) -> some View {
        let average = weeks[i].average
        return ZStack(alignment: .bottom) {
            Color.clear
            if let average {
                let full = ScoreTrendRules.PLOT * ScoreTrendRules.barPercent(average) / 100
                UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
                    .fill(.chart)
                    .frame(maxWidth: 24)
                    .frame(height: grown || reduceMotion ? full : 0)
                    .opacity(hovered == i ? 0.8 : 1)
                    // Grows in once, staggered left to right; a new average eases to its height.
                    .animation(
                        reduceMotion ? nil : Motion.grow.delay(Double(ScoreTrendRules.stagger(weeks, i)) * 0.02),
                        value: grown
                    )
                    .animation(Motion.resolved(Motion.morph, reduceMotion: reduceMotion), value: average)
                    .animation(Motion.feedback, value: hovered == i)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
        .onHover { inside in
            if inside {
                hovered = i
                shown = i
            } else if hovered == i {
                hovered = nil
            }
        }
        .onTapGesture { click(i) }
        .accessibilityElement()
        .accessibilityLabel(ScoreTrendRules.describe(weeks, i, calendar: calendar))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { move(i) }
    }

    /// The labels under the columns; a date overflows its narrow column rather than widening it.
    private func axis(_ calendar: Calendar) -> some View {
        HStack(spacing: Self.gap) {
            ForEach(weeks.indices, id: \.self) { i in
                Text(ScoreTrendRules.axisLabel(weeks, i, calendar: calendar))
                    .font(Self.axisFont)
                    .foregroundStyle(.muted)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(width: columnWidth)
            }
        }
        .accessibilityHidden(true)
    }

    private func move(_ i: Int) {
        let next = ScoreTrendRules.clamp(i)
        selected = next
        shown = next
    }

    private func click(_ i: Int) {
        move(i)
        #if os(macOS)
        // A click focuses the plot, so the arrow keys carry on from it (the web's click), without
        // the keyboard ring.
        keyboardFocus = false
        if !focused {
            clickFocus = true
            focused = true
        }
        #endif
    }
}

/// Inter at one of the web's exact sizes, scaling with Dynamic Type.
private func inter(_ weight: TextStyle.Weight, _ size: CGFloat, _ relativeTo: Font.TextStyle) -> Font {
    .custom(weight.postScriptName, size: size, relativeTo: relativeTo)
}

#Preview {
    ScrollView {
        ScoreTrendView(progress: Progress.State())
            .padding(16)
    }
    .background(.page)
}
