import SwiftUI

// The weekly goal and the level (src/components/home/Home.tsx `StatStrip`, report/Dashboard.tsx
// `WeeklyGoal`), each opening its sheet: the goal's ring with − and + (5 to 50, saved at once) and
// the week's days, and the level's ladder with how it's worked out. On iPhone they are two chips
// under the greeting (`StatChips`); on iPad and Mac, the rail's This week card, two cells split by a
// hairline with the days as dots, today ringed (`ThisWeekCard`). The four counts are Your
// progress's first card (`CountsGrid`, below). At accessibility text sizes the chips wrap and the
// cells stack.
//
// Native touches: the ring easing to a new goal, one haptic per step and one when the goal is
// reached, system sheets.

/// The weekly goal and the level as two chips (Figma "Stat chips"): Row fill, 36 pt tall, one
/// Callout line each, 8 apart, wrapping when they don't fit. Each opens its sheet.
struct StatChips: View {
    let progress: Progress.State
    let report: Readiness.Report

    var body: some View {
        Flow(spacing: Space.tight, rowSpacing: Space.tight) {
            GoalChip(progress: progress)
            LevelChip(report: report)
        }
    }
}

/// A chip: a lead (the goal's ring, or none) and one Callout line on Row, 36 pt tall, 44 to touch.
private struct StatChip<Lead: View>: View {
    let text: String
    let action: () -> Void
    @ViewBuilder let lead: Lead

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.tight) {
                lead
                Text(verbatim: text)
                    .textStyle(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.ink)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Space.snug)
            .frame(minHeight: 36)
            .background(Color.row, in: .rect(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
    }
}

/// "0 of 5 this week" with the goal's ring; it opens the goal's sheet.
private struct GoalChip: View {
    let progress: Progress.State

    @Environment(GoalsStore.self) private var goalsStore
    @State private var editing = false

    var body: some View {
        let goal = goalsStore.goals.weeklyGoal
        let done = Activity.practiceThisWeek(progress)
        StatChip(text: "\(done) of \(goal) this week") {
            editing = true
        } lead: {
            GoalGlyph(done: done, goal: goal)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weekly goal, \(GoalRing.sentence(done: done, goal: goal))")
        .accessibilityValue(WeekDots.summary(Activity.weekByDay(progress)))
        .accessibilityHint("Change weekly goal")
        .accessibilityAddTraits(.isButton)
        .sheet(isPresented: $editing) {
            WeeklyGoalSheet(progress: progress)
        }
    }
}

/// "Intern · 23 to Analyst"; it opens the level's sheet.
private struct LevelChip: View {
    let report: Readiness.Report

    @State private var open = false

    var body: some View {
        let line = HomeRules.levelLine(report)
        StatChip(text: "\(line.level) · \(line.toNext)") {
            open = true
        } lead: {
            EmptyView()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.label)
        .accessibilityHint("Shows how your level is worked out")
        .accessibilityAddTraits(.isButton)
        .sheet(isPresented: $open) {
            LevelSheet(report: report)
        }
    }
}

/// The goal as a 16 pt ring: a muted track and a Meter arc as far as the week has come (Progress
/// Green once reached); the track alone at 0.
private struct GoalGlyph: View {
    let done: Int
    let goal: Int

    var body: some View {
        let part = min(1, Double(done) / Double(max(1, goal)))
        let line: CGFloat = 2.5
        ZStack {
            Circle().stroke(Color.ink.opacity(0.15), lineWidth: line)
            Circle()
                .trim(from: 0, to: part)
                .stroke(done >= goal ? Color.progress : Color.meter, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(part > 0 ? 1 : 0)
        }
        .padding(line / 2)
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
    }
}

/// This week (iPad and Mac): the weekly goal beside the level in one card.
struct ThisWeekCard: View {
    let progress: Progress.State
    let report: Readiness.Report

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            WeeklyGoalCell(progress: progress)
            Rectangle()
                .fill(Color.cardBorder)
                .frame(width: stacked ? nil : 1, height: stacked ? 1 : nil)
            LevelCell(report: report)
        }
        .fixedSize(horizontal: false, vertical: true)
        .homeGroupCard()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("This week")
    }
}

/// The level and what the next one takes (Home.tsx `StatStrip`'s level cell). It opens a sheet: the
/// ladder, the goal line, and how the level is worked out.
private struct LevelCell: View {
    let report: Readiness.Report

    @State private var open = false

    var body: some View {
        let line = HomeRules.levelLine(report)
        Button {
            open = true
        } label: {
            VStack(alignment: .leading, spacing: Space.hair) {
                Text("Level")
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                Text(verbatim: line.level)
                    .textStyle(.title1)
                    .foregroundStyle(.inkStrong)
                Text(verbatim: line.toNext)
                    .textStyle(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.muted)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(Space.base)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.label)
        .accessibilityHint("Shows how your level is worked out")
        .accessibilityAddTraits(.isButton)
        .sheet(isPresented: $open) {
            LevelSheet(report: report)
        }
    }
}

/// "Your level" (Figma 03): the level in Large Title over its ladder, what's left to the goal in
/// Body, and "How your level is worked out" as a disclosure row that, opened, becomes a Title 1
/// section with the web's copy under it (the web's (i) popover, ReportCard.tsx `HowItWorks`). The
/// sheet is as tall as the closed page and opens to the large detent with the explanation.
private struct LevelSheet: View {
    let report: Readiness.Report

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false
    @State private var detent = PresentationDetent.height(520)
    /// The header's and the closed page's heights.
    @State private var header: CGFloat = 62
    @State private var closed: CGFloat = 460

    var body: some View {
        let technical = report.technical
        let fitted = PresentationDetent.height(header + closed)
        VStack(spacing: 0) {
            SheetHeader("Your level") { dismiss() }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { header = $0 }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: HomeRules.levelTitle(report))
                            .textStyle(.largeTitle)
                            .foregroundStyle(.inkStrong)
                            .fixedSize(horizontal: false, vertical: true)
                        Ladder(index: technical.levelIndex, progress: technical.progress)
                            .padding(.top, Space.base)
                        Text("\(Text("Goal: \(HomeRules.goal).").font(TextStyle.bodyMedium.font).foregroundStyle(.inkStrong)) \(Text(verbatim: Readiness.goalText(technical)))")
                            .textStyle(.body)
                            .foregroundStyle(.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, Space.base)
                        disclosure
                            .padding(.top, Space.loose)
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if !expanded { closed = $0 + Space.loose * 2 } }
                    if expanded {
                        LevelExplanation(role: report.role)
                            .padding(.top, Space.snug)
                    }
                }
                .padding(.horizontal, Space.gutter)
                .padding(.vertical, Space.loose)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(.page)
        .presentationDetents([fitted, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .onChange(of: fitted) { _, now in if !expanded { detent = now } }
        .onAppear { detent = fitted }
    }

    /// Closed, a card row (Title 2, a chevron); opened, the section's Title 1 heading, which closes it.
    private var disclosure: some View {
        Button {
            withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { expanded.toggle() }
            detent = expanded ? .large : .height(header + closed)
        } label: {
            HStack(spacing: Space.tight) {
                Text("How your level is worked out")
                    .textStyle(expanded ? .title1 : .title)
                    .foregroundStyle(.inkStrong)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !expanded {
                    Image(icon: "lucide.chevron-down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.muted)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, expanded ? 0 : Space.base)
            .frame(maxWidth: .infinity, minHeight: expanded ? 44 : 60, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background {
            if !expanded { Color.clear.homeGroupCard() }
        }
        .accessibilityValue(expanded ? "Expanded" : "Collapsed")
        .accessibilityHint(expanded ? "Hides how your level is worked out" : "Shows how your level is worked out")
    }
}

/// The weekly goal (Dashboard.tsx `WeeklyGoal`): the count this week against the goal, and the days
/// practiced as dots under it, today ringed. It opens the goal's sheet. Reached, the count turns
/// Progress Green with a check.
private struct WeeklyGoalCell: View {
    let progress: Progress.State

    @Environment(GoalsStore.self) private var goalsStore
    @State private var editing = false

    var body: some View {
        let goal = goalsStore.goals.weeklyGoal
        let done = Activity.practiceThisWeek(progress)
        let reached = done >= goal
        let week = Activity.weekByDay(progress)
        Button {
            editing = true
        } label: {
            VStack(alignment: .leading, spacing: Space.hair) {
                Text("Weekly goal")
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                HStack(spacing: 6) {
                    Text("\(done) of \(goal)")
                        .textStyle(.title1)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(reached ? Color.progress : Color.inkStrong)
                    if reached {
                        Image(icon: "lucide.check")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.progress)
                            .accessibilityHidden(true)
                    }
                }
                WeekDots(week: week)
                    .padding(.top, 10)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(Space.base)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weekly goal, \(GoalRing.sentence(done: done, goal: goal))")
        .accessibilityValue(WeekDots.summary(week))
        .accessibilityHint("Change weekly goal")
        .accessibilityAddTraits(.isButton)
        .sheet(isPresented: $editing) {
            WeeklyGoalSheet(progress: progress)
        }
    }
}

/// The goal's sheet (Figma 04): the ring that fills with this week's questions and concepts, and a
/// − and a + either side of it, the week day by day under it. Each button steps the goal (5 to 50)
/// and saves it at once, the ring easing to it.
private struct WeeklyGoalSheet: View {
    let progress: Progress.State

    @Environment(GoalsStore.self) private var goalsStore
    @Environment(RoleStore.self) private var roles
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?
    @Environment(\.content) private var catalog
    @Environment(\.dismiss) private var dismiss
    /// The header's and the content's heights, so the sheet is as tall as what it holds.
    @State private var header: CGFloat = 62
    @State private var fitted: CGFloat = 400

    var body: some View {
        let goal = goalsStore.goals.weeklyGoal
        let done = Activity.practiceThisWeek(progress)
        let at = GoalsStore.WEEKLY_GOALS.firstIndex(of: goal) ?? 0
        VStack(spacing: 0) {
            SheetHeader("Weekly goal") { dismiss() }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { header = $0 }
            ScrollView {
                VStack(spacing: Space.loose) {
                    HStack(spacing: Space.loose) {
                        stepper(-1, disabled: at <= 0)
                        GoalRing(done: done, goal: goal)
                        stepper(1, disabled: at >= GoalsStore.WEEKLY_GOALS.count - 1)
                    }
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    // The week, day by day, under the ring.
                    WeekDots(week: Activity.weekByDay(progress), letters: true)
                }
                .padding(.horizontal, Space.gutter)
                .padding(.vertical, Space.loose)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fitted = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(.page)
        .presentationDetents([.height(header + fitted), .large])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.selection, trigger: goal)
        .sensoryFeedback(.success, trigger: done >= goal) { was, now in !was && now }
    }

    /// A round − or +: steps the goal and saves it at once.
    private func stepper(_ by: Int, disabled: Bool) -> some View {
        Button {
            step(by)
        } label: {
            Image(icon: by < 0 ? "lucide.minus" : "lucide.plus")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.inkStrong)
                .frame(width: 44, height: 44)
                .overlay(Circle().strokeBorder(Color.controlBorder))
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
        .accessibilityLabel(by < 0 ? "Lower weekly goal" : "Raise weekly goal")
    }

    private func step(_ by: Int) {
        let was = goalsStore.goals
        guard let at = GoalsStore.WEEKLY_GOALS.firstIndex(of: was.weeklyGoal),
              GoalsStore.WEEKLY_GOALS.indices.contains(at + by) else { return }
        var next = was
        next.weeklyGoal = GoalsStore.WEEKLY_GOALS[at + by]
        (injectedPlanner ?? Plan.Builder.shared).saveGoals(was, next, roles.role, in: catalog)
    }
}

/// The goal as a ring that fills as the week adds up, the count in its middle. Reached, it turns
/// Progress Green and a check sits over the count.
private struct GoalRing: View {
    let done: Int
    let goal: Int

    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 128
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let part = min(1, Double(done) / Double(max(1, goal)))
        let reached = done >= goal
        ZStack {
            Circle().stroke(Color.ink.opacity(0.1), lineWidth: size * 0.08)
            Circle()
                .trim(from: 0, to: part)
                .stroke(reached ? Color.progress : Color.meter, style: StrokeStyle(lineWidth: size * 0.08, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(part > 0 ? 1 : 0)
            VStack(spacing: 0) {
                if reached {
                    Image(icon: "lucide.check")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.onInk)
                        .frame(width: 20, height: 20)
                        .background(Color.progress, in: .circle)
                }
                Text(String(done))
                    .textStyle(.largeTitle)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(.inkStrong)
                Text("of \(goal)")
                    .textStyle(.callout)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(.muted)
            }
        }
        .padding(size * 0.04)
        .frame(width: size, height: size)
        .animation(Motion.resolved(Motion.morph, reduceMotion: reduceMotion), value: goal)
        .animation(Motion.resolved(Motion.morph, reduceMotion: reduceMotion), value: done)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reached ? "Goal reached: \(Self.sentence(done: done, goal: goal))" : Self.sentence(done: done, goal: goal))
    }

    /// "3 of 5 questions and concepts this week".
    static func sentence(done: Int, goal: Int) -> String {
        "\(done) of \(goal) questions and concepts this week"
    }
}

/// This week day by day, Sunday to Saturday: a dot for each day with practice, today's ringed; with
/// `letters`, spread across the width with each day's initial under it (today's in bold).
private struct WeekDots: View {
    let week: [Int]
    var letters = false

    private static let NAMES = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    /// "Sunday: 0, Monday: 2, …", for VoiceOver.
    static func summary(_ week: [Int]) -> String {
        week.enumerated().map { "\(NAMES[$0.offset]): \($0.element)" }.joined(separator: ", ")
    }

    var body: some View {
        let today = Calendar.current.component(.weekday, from: Date(timeIntervalSince1970: Progress.now() / 1000)) - 1
        HStack(spacing: letters ? 0 : 5) {
            ForEach(Array(week.enumerated()), id: \.offset) { i, n in
                VStack(spacing: 6) {
                    Circle()
                        .fill(n > 0 ? Color.meter : i == today ? Color.card : Color.ink.opacity(0.15))
                        .frame(width: 9, height: 9)
                        .overlay {
                            if i == today { Circle().strokeBorder(Color.inkStrong, lineWidth: 1.5) }
                        }
                    if letters {
                        Text(verbatim: String(Self.NAMES[i].prefix(1)))
                            .textStyle(.label)
                            .foregroundStyle(i == today ? Color.inkStrong : Color.muted)
                    }
                }
                .frame(maxWidth: letters ? .infinity : nil)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(letters ? "This week, day by day: \(Self.summary(week))" : "")
        .accessibilityHidden(!letters)
    }
}

/// The four counts on quality and habit, not volume (Home.tsx `StatCell`), Your progress's first
/// card: four cells split by hairlines, each its number over a quiet unit, opening where it's worked
/// on. A zero number goes muted. Four across when each has room, else two by two; one at
/// accessibility sizes.
struct CountsGrid: View {
    let counts: HomeRules.Counts

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0
    @ScaledMetric(relativeTo: .body) private var cell: CGFloat = 80

    var body: some View {
        let columns = typeSize.isAccessibilitySize ? 1 : width >= cell * 4 ? 4 : 2
        HomeGrid(columns: columns, spacing: 1) {
            ForEach(HomeRules.statList(counts), id: \.unit) { count($0) }
        }
        .background(Color.cardBorder)
        .clipShape(.rect(cornerRadius: Corner.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(Color.cardBorder))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Your stats at a glance")
    }

    private func count(_ stat: HomeRules.Stat) -> some View {
        Button {
            router.openAddress(stat.to, in: catalog)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(HomeRules.count(stat.value))
                    .textStyle(.title1)
                    .foregroundStyle(stat.value == 0 ? Color.muted : Color.inkStrong)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(verbatim: stat.unit)
                    .textStyle(.label)
                    .foregroundStyle(.muted)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Space.snug)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.card)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stat.label)
        .accessibilityAddTraits(.isButton)
    }
}
