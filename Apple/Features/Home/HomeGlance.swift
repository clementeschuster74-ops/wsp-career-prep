import SwiftUI

// At a glance, Home's bento (src/components/home/Home.tsx `StatStrip`, report/Dashboard.tsx
// `WeeklyGoal`): the level and the weekly goal side by side, then the four counts on quality and
// habit in one hairline grid. On iPad and Mac they stack in the side rail. The level opens a sheet
// with how it's worked out, the native ladder and what's left to the goal.
//
// Native touches: counts that roll (`numericText`), the ring easing to a new goal, one haptic per
// step and one when the goal is reached, a system sheet for the level.

/// The level and what the next one takes (Home.tsx `StatStrip`'s level cell). The tile opens a
/// sheet: the ladder, the goal line, and how the level is worked out.
struct LevelTile: View {
    let report: Readiness.Report

    @State private var open = false

    var body: some View {
        let line = HomeRules.levelLine(report)
        Button {
            open = true
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(icon: "lucide.chart-no-axes-column-increasing")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(.iconMuted)
                    .frame(minHeight: 24, alignment: .leading)
                    .accessibilityHidden(true)
                Text(verbatim: line.level)
                    .font(.inter(.semibold, size: 20, relativeTo: .title3))
                    .tracking(-0.3)
                    .foregroundStyle(.inkStrong)
                Text(verbatim: line.toNext)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .monospacedDigit()
                    .foregroundStyle(.cardBody)
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .homeTile()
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
                .presentationDetents([.medium, .large])
        }
    }
}

/// "Your level": the level on its ladder, what's left to the goal, and how it's worked out (the
/// web's (i) popover, ReportCard.tsx `HowItWorks`).
private struct LevelSheet: View {
    let report: Readiness.Report

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let technical = report.technical
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: HomeRules.levelTitle(report))
                        .textStyle(.headline)
                        .foregroundStyle(.inkStrong)
                    Ladder(index: technical.levelIndex, progress: technical.progress)
                        .padding(.top, 14)
                    Text("\(Text("Goal: \(HomeRules.goal).").font(.inter(.semibold, size: 15, relativeTo: .subheadline)).foregroundStyle(.inkStrong)) \(Text(verbatim: Readiness.goalText(technical)))")
                        .font(.inter(.regular, size: 15, relativeTo: .subheadline))
                        .foregroundStyle(.cardBody)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 14)
                    Text("How your level is worked out")
                        .textStyle(.title)
                        .foregroundStyle(.inkStrong)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 28)
                    LevelExplanation(role: report.role)
                        .padding(.top, 10)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .navigationTitle("Your level")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
    }
}

/// The weekly goal (Dashboard.tsx `WeeklyGoal`): a ring that fills with this week's questions and
/// concepts, the count in its middle, and the days practiced under it. The pencil turns into a
/// check and puts − and + either side of the ring: each steps the goal (5 to 50) and saves it at
/// once, the ring easing to it, so nothing on the tile moves. Reached, the ring turns Progress Green
/// with a check. Compact (iPhone, beside the level, so the first screen holds the hero and the
/// glance): a 56 pt ring beside the count, the days under it, and − and + in the days' place.
struct WeeklyGoalTile: View {
    let progress: Progress.State
    var compact = false

    @Environment(GoalsStore.self) private var goalsStore
    @Environment(RoleStore.self) private var roles
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?
    @Environment(\.content) private var catalog
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var editing = false

    init(progress: Progress.State, compact: Bool = false) {
        self.progress = progress
        self.compact = compact
    }

    var body: some View {
        let goal = goalsStore.goals.weeklyGoal
        let done = Activity.practiceThisWeek(progress)
        let at = GoalsStore.WEEKLY_GOALS.firstIndex(of: goal) ?? 0
        Group {
            if compact {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        GoalRing(done: done, goal: goal, small: true)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("\(Text(String(done)).font(.inter(.bold, size: 22, relativeTo: .title2)).foregroundStyle(.inkStrong)) \(Text("of \(goal)").font(.inter(.regular, size: 13, relativeTo: .footnote)).foregroundStyle(.cardBody))")
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .accessibilityHidden(true)
                            title(size: 13)
                        }
                    }
                    // The days, or − and + in their place while editing; the pencil at the end.
                    HStack(spacing: 0) {
                        ZStack {
                            WeekDots(week: Activity.weekByDay(progress))
                                .opacity(editing ? 0 : 1)
                                .accessibilityHidden(editing)
                            if editing {
                                HStack(spacing: 0) {
                                    stepper(-1, disabled: at <= 0)
                                    stepper(1, disabled: at >= GoalsStore.WEEKLY_GOALS.count - 1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        pencil.padding(.trailing, -10)
                    }
                    .frame(minHeight: 44)
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 8)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        title(size: 15)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        pencil.padding(.trailing, -12)
                    }
                    .frame(minHeight: 32)
                    HStack(spacing: 12) {
                        if editing { stepper(-1, disabled: at <= 0) }
                        GoalRing(done: done, goal: goal)
                        if editing { stepper(1, disabled: at >= GoalsStore.WEEKLY_GOALS.count - 1) }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                    WeekDots(week: Activity.weekByDay(progress))
                        .padding(.top, 12)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 14)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .homeCardSurface()
        .sensoryFeedback(.selection, trigger: goal)
        .sensoryFeedback(.success, trigger: done >= goal) { was, now in !was && now }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Weekly goal")
    }

    private func title(size: CGFloat) -> some View {
        Text("Weekly goal")
            .font(.inter(size > 13 ? .semibold : .regular, size: size, relativeTo: size > 13 ? .subheadline : .footnote))
            .foregroundStyle(size > 13 ? Color.inkStrong : Color.cardBody)
            .accessibilityAddTraits(.isHeader)
    }

    /// The pencil, a check while editing.
    private var pencil: some View {
        Button {
            withAnimation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion)) { editing.toggle() }
        } label: {
            Image(icon: editing ? "lucide.check" : "lucide.pencil")
                .font(.system(size: 17, weight: editing ? .semibold : .regular))
                .foregroundStyle(editing ? Color.brand : Color.iconMuted)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Change weekly goal")
        .accessibilityAddTraits(editing ? .isSelected : [])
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
        .transition(.opacity)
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
    /// 56 pt with nothing in its middle but the check: the count sits beside it.
    var small = false

    @ScaledMetric(relativeTo: .body) private var large: CGFloat = 96
    @ScaledMetric(relativeTo: .body) private var compact: CGFloat = 56
    private var size: CGFloat { small ? compact : large }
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
                if !small {
                    Text(String(done))
                        .font(.inter(.bold, size: 26, relativeTo: .title2))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(.inkStrong)
                    Text("of \(goal)")
                        .font(.inter(.regular, size: 13, relativeTo: .footnote))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(.cardBody)
                }
            }
        }
        .padding(size * 0.04)
        .frame(width: size, height: size)
        .animation(Motion.resolved(Motion.morph, reduceMotion: reduceMotion), value: goal)
        .animation(Motion.resolved(Motion.morph, reduceMotion: reduceMotion), value: done)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reached ? "Goal reached: \(done) of \(goal) questions and concepts this week" : "\(done) of \(goal) questions and concepts this week")
    }
}

/// This week day by day, Sunday to Saturday: a dot for each day with practice, today's letter in
/// bold.
private struct WeekDots: View {
    let week: [Int]

    private static let NAMES = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    var body: some View {
        let today = Calendar.current.component(.weekday, from: Date(timeIntervalSince1970: Progress.now() / 1000)) - 1
        HStack(spacing: 0) {
            ForEach(Array(week.enumerated()), id: \.offset) { i, n in
                VStack(spacing: 6) {
                    Circle()
                        .fill(n > 0 ? Color.meter : Color.ink.opacity(0.15))
                        .frame(width: 8, height: 8)
                    Text(verbatim: String(Self.NAMES[i].prefix(1)))
                        .font(.inter(i == today ? .semibold : .regular, size: 13, relativeTo: .footnote))
                        .foregroundStyle(i == today ? Color.inkStrong : Color.muted)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Self.NAMES[i]): \(n)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("This week, day by day")
    }
}

/// The four counts on quality and habit, not volume (Home.tsx `StatCell`), in one hairline grid:
/// each an icon over its number and a quiet unit, opening where it's worked on. At 0 the icon and
/// number go faint. `across` four or two; one at accessibility sizes.
struct CountsGrid: View {
    let counts: HomeRules.Counts
    var across = 4

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0
    @ScaledMetric(relativeTo: .body) private var cell: CGFloat = 80

    var body: some View {
        // Four across where each has room, else two by two.
        let columns = typeSize.isAccessibilitySize ? 1 : across == 4 && width >= cell * 4 ? 4 : 2
        HomeGrid(columns: columns, spacing: 1) {
            ForEach(HomeRules.statList(counts), id: \.unit) { count($0) }
        }
        .background(Color.cardBorder)
        .clipShape(.rect(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.cardBorder))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Your stats at a glance")
    }

    private func count(_ stat: HomeRules.Stat) -> some View {
        let zero = stat.value == 0
        return Button {
            router.openAddress(stat.to, in: catalog)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Image(icon: stat.icon)
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(zero ? Color.iconFaint : Color.iconMuted)
                    .accessibilityHidden(true)
                Text("\(Text(HomeRules.count(stat.value)).font(.inter(.semibold, size: 22, relativeTo: .title2)).foregroundStyle(zero ? Color.muted : Color.inkStrong)) \(Text(verbatim: stat.unit).font(.inter(.regular, size: 13, relativeTo: .footnote)).foregroundStyle(.cardBody))")
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.surface)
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
