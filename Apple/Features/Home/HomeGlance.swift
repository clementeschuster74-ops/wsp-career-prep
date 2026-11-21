import SwiftUI

// Under the hero (the owner's Home mockup, 2026-11-01): Ask your coach beside Practice questions,
// each a picture over its name and a line, then the level across the page with its bar (Home.tsx
// `StatStrip`'s level cell), opening the level's sheet: the ladder and how it's worked out. The
// weekly goal sits in the bar beside the streak (`WeeklyGoalBarItem`), opening its sheet: the ring
// with − and + (5 to 50, saved at once) and the week's days.
//
// Native touches: whole-tile buttons with one accessibility name, the ring easing to a new goal,
// one haptic per step and one when the goal is reached, system sheets.

/// Ask your coach and Practice questions, `spacing` apart and as tall as each other (one over the
/// other at accessibility sizes), then the level.
struct HomeShortcuts: View {
    let report: Readiness.Report
    let spacing: CGFloat
    /// iPhone carries the level under its greeting (`HomeLevelRow`); the wide layout keeps the cell here.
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
                ShortcutTile(art: "home-coach", title: "Ask your coach", line: "Ask a question or rehearse an answer") {
                    router.goToPage(.coach)
                }
                ShortcutTile(art: "home-practice", title: "Practice questions", line: "Drill \(roles.role) questions") {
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

/// A picture, the tile's name in Title, and its line in Callout with the chevron beside it, on
/// Brand Soft like every Home tile.
private struct ShortcutTile: View {
    let art: String
    let title: String
    let line: String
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
            // 16 pt inside like every tile, so its words line up with the tiles above and below;
            // 10 at the ragged right, so "Practice questions" keeps one line beside its neighbour.
            .padding([.leading, .vertical], Space.base)
            .padding(.trailing, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .homeGroupCard()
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
            .font(.system(size: prominent ? 26 : 18, weight: .semibold))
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

/// "Your level", full height (owner, 2026-11-08: the half sheet felt weak): the level in Large Title
/// over its ladder and what's left to the goal, in a deep blue tile like Jump back in; under it,
/// "How your level is worked out" as an open Title 1 section with the web's copy (ReportCard.tsx
/// `HowItWorks`).
private struct LevelSheet: View {
    let report: Readiness.Report

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let technical = report.technical
        VStack(spacing: 0) {
            SheetHeader("Your level") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: Space.loose) {
                    VStack(alignment: .leading, spacing: Space.base) {
                        Text(verbatim: HomeRules.levelTitle(report))
                            .textStyle(.largeTitle)
                            .foregroundStyle(.inkStrong)
                            .fixedSize(horizontal: false, vertical: true)
                        Ladder(index: technical.levelIndex, progress: technical.progress)
                        Text("\(Text("Goal: \(HomeRules.goal).").font(TextStyle.bodyMedium.font).foregroundStyle(.inkStrong)) \(Text(verbatim: Readiness.goalText(technical)))")
                            .textStyle(.body)
                            .foregroundStyle(.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(Space.base)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .homeGroupCard(.deep)
                    VStack(alignment: .leading, spacing: Space.snug) {
                        Text("How your level is worked out")
                            .textStyle(.title1)
                            .foregroundStyle(.inkStrong)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        LevelExplanation(role: report.role)
                    }
                }
                .padding(.horizontal, Space.gutter)
                .padding(.vertical, Space.loose)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(.page)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

/// The weekly goal in the bar, beside the streak (owner, 2026-11-01): a small ring filling with
/// this week's count, the count over the goal beside it, and the goal's sheet on a tap. Reached, the
/// ring is Progress Green.
/// The level under iPhone Home's greeting (Home.tsx `Level`): the cap, the level's name, how it's
/// worked out behind the (i), and Wall Street Prep's gradient bar toward the next level.
struct HomeLevelRow: View {
    let report: Readiness.Report

    @State private var open = false
    @State private var data = false

    var body: some View {
        let line = HomeRules.levelLine(report)
        HStack(spacing: Space.tight) {
            Image("home-cap")
                .resizable()
                .scaledToFit()
                .frame(width: 64, height: 44)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.hair) {
                HStack(spacing: Space.hair) {
                    Text(verbatim: line.level)
                        .textStyle(.title)
                        .foregroundStyle(.inkStrong)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        open = true
                    } label: {
                        Image(icon: "lucide.info")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.iconMuted)
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    // 44 pt to touch around the 24 pt line.
                    .padding(.vertical, -10)
                    .accessibilityLabel("How your level is worked out")
                    Spacer(minLength: 0)
                    // The web's "⋯" beside the level: export, import and reset (ProgressMenu.tsx).
                    Button {
                        data = true
                    } label: {
                        Image(icon: "lucide.ellipsis")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(.iconMuted)
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, -10)
                    .accessibilityLabel("Your data")
                }
                GradientBar(value: report.technical.progress)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(line.label)
        .sheet(isPresented: $open) {
            LevelSheet(report: report)
        }
        .sheet(isPresented: $data) {
            VStack(spacing: 0) {
                SheetHeader("Your data") { data = false }
                ScrollView {
                    ProgressActions()
                        .padding(.horizontal, Space.gutter)
                        .padding(.vertical, Space.loose)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .background(.page)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }
}

/// Weekly goal on iPhone Home (Dashboard.tsx `WeeklyGoal`): the ring that fills with this week's
/// questions and concepts; the pencil opens the goal's sheet, where − and + step it.
struct WeeklyGoalTile: View {
    let progress: Progress.State

    @Environment(GoalsStore.self) private var goalsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The pencil turns the card into its own editor, as the web's: − and + either side of the ring.
    @State private var editing = false

    var body: some View {
        HomeTile("Weekly goal") {
            Button {
                withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { editing.toggle() }
            } label: {
                Image(icon: editing ? "lucide.check" : "lucide.pencil")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(editing ? Color.brand : .iconMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.trailing, -12)
            .accessibilityLabel(editing ? "Done changing weekly goal" : "Change weekly goal")
        } content: {
            HStack(spacing: Space.loose) {
                if editing { GoalStepper(by: -1).transition(.opacity) }
                GoalRing(done: Activity.practiceThisWeek(progress), goal: goalsStore.goals.weeklyGoal, size: 84)
                if editing { GoalStepper(by: 1).transition(.opacity) }
            }
            .frame(maxWidth: .infinity)
            .sensoryFeedback(.selection, trigger: goalsStore.goals.weeklyGoal)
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
    @Environment(\.dismiss) private var dismiss
    /// The header's and the content's heights, so the sheet is as tall as what it holds.
    @State private var header: CGFloat = 62
    @State private var fitted: CGFloat = 400

    var body: some View {
        let goal = goalsStore.goals.weeklyGoal
        let done = Activity.practiceThisWeek(progress)
        VStack(spacing: 0) {
            SheetHeader("Weekly goal") { dismiss() }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { header = $0 }
            ScrollView {
                VStack(spacing: Space.loose) {
                    HStack(spacing: Space.loose) {
                        GoalStepper(by: -1)
                        GoalRing(done: done, goal: goal)
                        GoalStepper(by: 1)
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
}

/// A round − or +: steps the weekly goal (5 to 50) and saves it at once. The goal's sheet and its
/// Home card share it.
struct GoalStepper: View {
    let by: Int

    @Environment(GoalsStore.self) private var goalsStore
    @Environment(RoleStore.self) private var roles
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?
    @Environment(\.content) private var catalog

    var body: some View {
        let at = GoalsStore.WEEKLY_GOALS.firstIndex(of: goalsStore.goals.weeklyGoal) ?? 0
        let disabled = !GoalsStore.WEEKLY_GOALS.indices.contains(at + by)
        Button {
            step()
        } label: {
            Image(icon: by < 0 ? "lucide.minus" : "lucide.plus")
                .font(.system(size: 18, weight: .semibold))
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

    private func step() {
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

    @ScaledMetric private var size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 128 pt in the goal's sheet, 84 in Home's tile (the web's ring).
    init(done: Int, goal: Int, size: CGFloat = 128) {
        self.done = done
        self.goal = goal
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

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
                    .font(.display(size > 100 ? .largeTitle : .title2))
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
