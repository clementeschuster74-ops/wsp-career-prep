import SwiftUI

// Under the hero (the owner's Home mockup, 2026-11-01): Ask your coach beside Practice questions,
// each a picture over its name and a line, then the level across the page with its bar (Home.tsx
// `StatStrip`'s level cell), opening the level's sheet: the ladder and how it's worked out. The
// weekly goal sits in the bar beside the streak (`WeeklyGoalBarItem`), opening its sheet: the ring
// with − and + (5 to 50, saved at once) and the week's days. The four counts are Your progress's
// first tile (`CountsGrid`, below).
//
// Native touches: whole-tile buttons with one accessibility name, the ring easing to a new goal,
// one haptic per step and one when the goal is reached, system sheets.

/// Ask your coach and Practice questions, `spacing` apart and as tall as each other (one over the
/// other at accessibility sizes), then the level.
struct HomeShortcuts: View {
    let report: Readiness.Report
    let spacing: CGFloat
    /// iPhone carries the level in the bar (`LevelBarItem`); the wide layout keeps the cell here.
    var showsLevel = true

    @Environment(Router.self) private var router
    @Environment(RoleStore.self) private var roles
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let pair = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: spacing))
            // 8 pt between the two, as the mockup: "Practice questions" keeps one line on a 390 pt phone.
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.tight))
        VStack(spacing: spacing) {
            pair {
                ShortcutTile(art: "home-coach", title: "Ask your coach", line: "Ask a question or rehearse an answer", tinted: true) {
                    router.goToPage(.coach)
                }
                ShortcutTile(art: "home-practice", title: "Practice questions", line: "Drill \(roles.role) questions", tinted: false) {
                    router.goToPage(.questions)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            if showsLevel {
                LevelCell(report: report).homeGroupCard()
            }
        }
    }
}

/// A picture, the tile's name in Title, and its line in Callout with the chevron beside it. The
/// coach's tile is a lighter Brand Soft than the hero's, as the mockup draws it.
private struct ShortcutTile: View {
    let art: String
    let title: String
    let line: String
    let tinted: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Image(art)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 75)
                    .accessibilityHidden(true)
                Spacer(minLength: Space.snug)
                Text(title)
                    .textStyle(.title)
                    .foregroundStyle(.inkStrong)
                    .fixedSize(horizontal: false, vertical: true)
                Text(line)
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Space.hair)
            }
            .multilineTextAlignment(.leading)
            // 12 pt at the sides, so "Practice questions" keeps one line beside its neighbour.
            .padding(.horizontal, Space.snug)
            .padding(.vertical, Space.base)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(tinted ? Color.brandSoft.opacity(0.55) : Color.surface, in: .rect(cornerRadius: Corner.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(Color.cardBorder))
            .contentShape(.rect(cornerRadius: Corner.card, style: .continuous))
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(line)")
        .accessibilityAddTraits(.isButton)
    }
}

/// The chevron at the end of a Home tile that opens something.
struct HomeChevron: View {
    /// Up next's: bigger and in Prep Cyan, the tile's call to action.
    var prominent = false

    var body: some View {
        Image(icon: "lucide.chevron-right")
            .font(.system(size: prominent ? 26 : 18, weight: prominent ? .semibold : .medium))
            .foregroundStyle(prominent ? Color.brand : .iconMuted)
            .accessibilityHidden(true)
    }
}

/// The level and what the next one takes (Home.tsx `StatStrip`'s level cell). It opens a sheet: the
/// ladder, the goal line, and how the level is worked out.
private struct LevelCell: View {
    let report: Readiness.Report

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var open = false

    /// Practiced over what the next level takes; full at the top, or when only the average is left.
    static func share(_ m: Readiness.Measure) -> Double {
        let more = Readiness.questionsToNext(m)
        guard !m.done, more > 0 else { return 1 }
        return Double(m.practiced) / Double(m.practiced + more)
    }

    var body: some View {
        let line = HomeRules.levelLine(report)
        // The words, then the bar across the rest (under them at accessibility sizes), and the chevron.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.snug))
            : AnyLayout(HStackLayout(spacing: Space.base))
        Button {
            open = true
        } label: {
            HStack(spacing: Space.snug) {
                layout {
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
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // How far to the next level (Duolingo's bar, owner 2026-10-31), in Progress
                    // Green: the questions practiced of those the next level takes.
                    ProgressView(value: Self.share(report.technical))
                        .progressViewStyle(MeterStyle(track: .progressSoft, height: 10, fill: .progress))
                        .frame(maxWidth: .infinity)
                }
                HomeChevron()
            }
            .multilineTextAlignment(.leading)
            // The chevron 12 pt from the edge, as the shortcut tiles'.
            .padding([.vertical, .leading], Space.base)
            .padding(.trailing, Space.snug)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect(cornerRadius: Corner.card, style: .continuous))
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

/// The weekly goal in the bar, beside the streak (owner, 2026-11-01): a small ring filling with
/// this week's count, the count over the goal beside it, and the goal's sheet on a tap. Reached, the
/// ring is Progress Green.
/// The level at the top of iPhone Home (owner, 2026-11-07): its name over a thin Progress Green bar
/// to the next level, opening the same sheet as the cell.
struct LevelBarItem: View {
    let report: Readiness.Report

    @State private var open = false

    var body: some View {
        let line = HomeRules.levelLine(report)
        Button {
            open = true
        } label: {
            // The level as a race to a crown: its name, the bar to the next level, and the crown
            // waiting at the end (gold once the top level is reached).
            let share = LevelCell.share(report.technical)
            HStack(spacing: Space.hair) {
                Text(verbatim: line.level)
                    .font(.inter(.bold, size: 17, relativeTo: .headline))
                    .foregroundStyle(.inkStrong)
                    .fixedSize()
                // The bar leads straight to the crown, the finish line.
                ProgressView(value: share)
                    .progressViewStyle(MeterStyle(track: Color.progress.opacity(0.18), height: 12, fill: .progress))
                    .frame(width: 48)
                // The crown in the app's duotone: Prep Cyan over a cyan tint, gold once it's won.
                DuotoneIcon("crown", fill: report.technical.done ? Color.tierAlways : Color.brand.opacity(0.28),
                            outline: report.technical.done ? .inkStrong : .brand, size: 26, scales: false)
            }
            .fixedSize()
            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // Its whole width: the bar would otherwise squeeze it and cut the name.
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.label)
        .accessibilityHint("Shows how your level is worked out")
        .accessibilityAddTraits(.isButton)
        .sheet(isPresented: $open) {
            LevelSheet(report: report)
        }
    }
}

struct WeeklyGoalBarItem: View {
    let progress: Progress.State

    @Environment(GoalsStore.self) private var goalsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var editing = false

    var body: some View {
        let goal = goalsStore.goals.weeklyGoal
        let done = Activity.practiceThisWeek(progress)
        let reached = done >= goal
        let part = min(1, Double(done) / Double(max(1, goal)))
        Button {
            editing = true
        } label: {
            HStack(spacing: 6) {
                ZStack {
                    Circle().stroke(Color.ink.opacity(0.12), lineWidth: 4)
                    Circle()
                        .trim(from: 0, to: part)
                        .stroke(reached ? Color.progress : Color.meter, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .opacity(part > 0 ? 1 : 0)
                }
                .frame(width: 24, height: 24)
                .animation(reduceMotion ? nil : Motion.control, value: part)
                Text(verbatim: "\(done)/\(goal)")
                    .font(.inter(.bold, size: 17, relativeTo: .headline))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(reached ? Color.progress : Color.inkStrong)
                    // One short line: the bar would otherwise break "0/5" in two.
                    .fixedSize()
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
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
