import SwiftUI

// Home's cards (src/components/home/Home.tsx), each a web section in the web's words: Up next, the
// practice streak, the four counts, your level, the path strip, Jump back in, Weak spots and Mock
// interviews. HomeView lays them out (the web's "Z" on iPad and Mac, one list on iPhone); Your path
// reuses Up next. The panels are DashboardView's `Panel`, so the same card reads as a list section
// on iPhone and as a card on iPad and Mac. Nothing here decides a rule: HomeRules does, pinned to
// the web's rendered page by HomeViewTests.
//
// Native touches: whole-card buttons with one accessibility name, system sheets and popovers,
// system meters, Dynamic Type that stacks the layouts, one polite announcement for the streak line.

extension Router {
    /// The web's `navigate(to)` for an in-app address a step, row or action carries.
    func openAddress(_ to: String, in catalog: Catalog) {
        openLink(DeepLinks.Location(to), in: catalog)
    }
}

/// A Phosphor glyph in the web's duotone (`.icon-duotone`): the ink outline over its `.fill` twin
/// in `fill`; without a fill, the outline alone. Decorative.
struct DuotoneIcon: View {
    /// The glyph's name without the prefix: `flame`, `user-check`.
    let name: String
    var fill: Color?
    var outline: Color = .inkStrong
    @ScaledMetric private var size: CGFloat

    init(_ name: String, fill: Color? = nil, outline: Color = .inkStrong, size: CGFloat = 36) {
        self.name = name
        self.fill = fill
        self.outline = outline
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        ZStack {
            if let fill { Image(icon: "phosphor.\(name).fill").foregroundStyle(fill) }
            Image(icon: "phosphor.\(name)").foregroundStyle(outline)
        }
        .font(.system(size: size))
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The text of a row that opens something: a title over its meta, then the arrow. A real 44 pt
/// target; the row is the button.
struct HomeRow<Meta: View>: View {
    let title: String
    let meta: Meta
    let action: () -> Void

    init(title: String, action: @escaping () -> Void, @ViewBuilder meta: () -> Meta) {
        self.title = title
        self.action = action
        self.meta = meta()
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(.inter(.medium, size: 13.5, relativeTo: .subheadline))
                        .foregroundStyle(.inkStrong)
                    meta
                        .font(.inter(.regular, size: 12, relativeTo: .caption))
                        .foregroundStyle(.cardBody)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(icon: "lucide.arrow-right")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
    }
}

/// "Show all 8" / "Show fewer" under a panel's rows.
struct ShowAllButton: View {
    let all: Bool
    let count: Int
    let toggle: () -> Void

    var body: some View {
        Button(HomeRules.showAll(all, count: count), action: toggle)
            .pillButton(.quiet)
            .tint(.inkStrong)
    }
}

// MARK: - Up next

/// The one thing to do next, the largest card: the AI's pick among the unfinished items of the
/// stage the student is on (a second after what it would be asked settles, once per request, the
/// pick cached in NextStep), else the first of them; with every stage done, a mock interview to
/// keep it fresh. The whole card is the button (Home.tsx:410-474).
struct UpNextCard: View {
    let stage: ReadyPath.Stage?
    let items: [ReadyPath.Item]
    let progress: Progress.State
    let role: String

    @Environment(GoalsStore.self) private var goals
    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(\.panelsInList) private var inList

    private struct Asked: Equatable {
        let body: String
        let pickId: String?
        let reason: String?
    }
    @State private var asked: Asked?

    // Explicit: the private state would make the memberwise init file-private.
    init(stage: ReadyPath.Stage?, items: [ReadyPath.Item], progress: Progress.State, role: String) {
        self.stage = stage
        self.items = items
        self.progress = progress
        self.role = role
    }

    var body: some View {
        let steps = NextStep.candidates(stage, items, in: catalog)
        let learner = Learner.learnerModel(role: role, progress: progress, goals: goals.goals, in: catalog)
        let request = NextStep.requestBody(steps, learner)
        let cached = NextStep.cachedPick(request)?.pick
        let pick: (id: String?, reason: String?) =
            asked?.body == request ? (asked?.pickId, asked?.reason) : (cached?.id, cached?.reason)
        let chosen = HomeRules.recommended(steps, pickId: pick.id, reason: pick.reason)
        let step = chosen?.step ?? HomeRules.DONE_STEP
        Group {
            if inList {
                SwiftUI.Section {
                    button(step, reason: chosen?.reason, kicker: HomeRules.kicker(step: chosen?.step, stage: stage))
                        .listRowInsets(.homeCard)
                }
                .listRowBackground(Color.brandSoft)
            } else {
                button(step, reason: chosen?.reason, kicker: HomeRules.kicker(step: chosen?.step, stage: stage))
                    .padding(20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Color.brandSoft, in: .rect(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.brand.opacity(0.4)))
            }
        }
        .task(id: request) {
            guard !steps.isEmpty, NextStep.cachedPick(request) == nil else { return }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let reply = await NextStep.askNextStep(request)
            guard !Task.isCancelled else { return }
            asked = Asked(body: request, pickId: reply?.id, reason: reply?.reason)
        }
    }

    private func button(_ step: NextStep.Step, reason: String?, kicker: String) -> some View {
        Button {
            router.openAddress(step.action.to, in: catalog)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: kicker)
                    .font(.inter(.semibold, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.brand)
                Text(verbatim: step.title)
                    .font(.inter(.semibold, size: 24, relativeTo: .title2))
                    .tracking(-0.3)
                    .foregroundStyle(.inkStrong)
                    .padding(.top, 8)
                Text(verbatim: step.detail)
                    .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                    .foregroundStyle(.cardBody)
                    .padding(.top, 6)
                if let reason {
                    Text("\(Text(verbatim: reason)) \(Text("· Picked by AI").foregroundStyle(.muted))")
                        .font(.inter(.regular, size: 13, relativeTo: .footnote))
                        .foregroundStyle(.cardBody)
                        .padding(.top, 12)
                }
                Spacer(minLength: 20)
                // The web's pill, drawn here because the whole card is the one button.
                HStack(spacing: 8) {
                    Text(verbatim: step.action.label)
                    Image(icon: "lucide.arrow-right")
                        .accessibilityHidden(true)
                }
                .font(.inter(.medium, size: 14, relativeTo: .subheadline))
                .foregroundStyle(.page)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(Color.brand, in: .capsule)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeRules.upNextLabel(step))
        .accessibilityValue(reason.map { "\($0) Picked by AI" } ?? "")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Practice streak

/// The run so far with the flame, the best, and the last seven days as dated tiles (filled when
/// practiced, today outlined until it is); unless today is done, a nudge to the next thing on the
/// path (Home.tsx:650-757). It opens from the bar's streak item.
struct StreakDetail: View {
    let progress: Progress.State
    /// The first unfinished item of the stage the student is on.
    let next: ReadyPath.Item?
    var onOpen: () -> Void = {}

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog

    var body: some View {
        let days = Activity.practiceDays(progress)
        let streak = Activity.streaks(days)
        let week = HomeRules.week(days)
        let doneToday = week.last?.practiced ?? false
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                DuotoneIcon(
                    "flame", fill: HomeRules.flame(current: streak.current, doneToday: doneToday) == .lit ? .tierAlways : nil,
                    outline: streak.current > 0 ? .inkStrong : .iconFaint, size: 44
                )
                .opacity(streak.current > 0 ? 1 : 0.6)
                Text("\(Text(String(streak.current)).font(.inter(.bold, size: 32, relativeTo: .largeTitle)).foregroundStyle(.inkStrong).monospacedDigit()) \(Text("\(HomeRules.streakUnit(streak.current)) in a row").font(.inter(.regular, size: 13, relativeTo: .footnote)).foregroundStyle(.cardBody))")
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(streak.current) \(HomeRules.streakUnit(streak.current)) in a row")
                Spacer(minLength: 0)
                if let best = HomeRules.best(streak.longest) {
                    Text(best)
                        .font(.inter(.regular, size: 12, relativeTo: .caption))
                        .foregroundStyle(.cardBody)
                        .monospacedDigit()
                }
            }
            HStack(alignment: .top, spacing: 6) {
                ForEach(week) { tile in
                    VStack(spacing: 6) {
                        Text(tile.weekday)
                            .font(.inter(tile.isToday ? .semibold : .regular, size: 10, relativeTo: .caption2))
                            .foregroundStyle(tile.isToday ? Color.inkStrong : Color.muted)
                        dayTile(tile)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(tile.label)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("The last seven days")
            .padding(.top, 16)
            if !doneToday, let next {
                Button {
                    onOpen()
                    router.openAddress(next.to, in: catalog)
                } label: {
                    HStack(spacing: 4) {
                        Text(HomeRules.nudge(current: streak.current))
                            .multilineTextAlignment(.leading)
                        Image(icon: "lucide.arrow-right")
                            .font(.system(size: 13, weight: .medium))
                            .accessibilityHidden(true)
                    }
                    .font(.inter(.medium, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.brand)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            ReminderControls()
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A dated tile: filled in progress green once practiced, today outlined until it is, the
    /// other days hairlined.
    private func dayTile(_ tile: HomeRules.Tile) -> some View {
        Text(String(tile.day))
            .font(.inter(.medium, size: 11, relativeTo: .caption2))
            .monospacedDigit()
            .minimumScaleFactor(0.6)
            .foregroundStyle(tile.state == .practiced ? Color.onInk : tile.state == .today ? Color.inkStrong : Color.muted)
            .frame(maxWidth: 36, maxHeight: 36)
            .aspectRatio(1, contentMode: .fit)
            .background {
                switch tile.state {
                case .practiced: RoundedRectangle(cornerRadius: 8).fill(Color.progress)
                case .today: RoundedRectangle(cornerRadius: 8).strokeBorder(Color.inkStrong, lineWidth: 2)
                case .missed:
                    RoundedRectangle(cornerRadius: 8).fill(Color.page)
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.cardBorder))
                }
            }
            .frame(maxWidth: .infinity)
    }
}

/// The streak in the top bar, Duolingo-style: Scott's flame and the run, no chip. Coral once today
/// is practiced, grey otherwise; it lights with a small pop and the fill coming in when practice
/// newly counts while the bar shows (none under Reduce Motion). Opens "Practice streak" in a sheet
/// (iPhone) or popover (iPad).
struct StreakBarItem: View {
    let progress: Progress.State
    let next: ReadyPath.Item?

    @State private var open = false
    /// Counts the times the flame has lit while showing, to play the pop.
    @State private var lights = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The sheet's content height, so the sheet is as tall as what it holds.
    @State private var fitted: CGFloat = 320

    var body: some View {
        let days = Activity.practiceDays(progress)
        let streak = Activity.streaks(days)
        let doneToday = days.contains(Activity.dayKey(Progress.now()))
        let lit = HomeRules.flame(current: streak.current, doneToday: doneToday) == .lit
        Button {
            open = true
        } label: {
            HStack(spacing: 4) {
                // The fill is always there, clear until lit, so it can come in.
                DuotoneIcon("flame", fill: Color.tierAlways.opacity(lit ? 1 : 0), outline: lit ? .inkStrong : .iconFaint, size: 22)
                    .keyframeAnimator(initialValue: 1.0, trigger: lights) { icon, scale in
                        icon.scaleEffect(scale)
                    } keyframes: { _ in
                        CubicKeyframe(reduceMotion ? 1 : 1.3, duration: 0.15)
                        SpringKeyframe(1, duration: 0.3)
                    }
                Text(String(streak.current))
                    .font(.inter(.bold, size: 15, relativeTo: .subheadline))
                    .monospacedDigit()
                    .foregroundStyle(lit ? Color.inkStrong : Color.muted)
            }
            .animation(reduceMotion ? nil : Motion.control, value: lit)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
        }
        .onChange(of: lit) { _, nowLit in
            if nowLit { lights += 1 }
        }
        .accessibilityLabel("Practice streak")
        .accessibilityValue(HomeRules.streakValue(current: streak.current, doneToday: doneToday))
        .accessibilityAddTraits(.isButton)
        .popover(isPresented: $open, arrowEdge: .top) {
            NavigationStack {
                ScrollView {
                    StreakDetail(progress: progress, next: next, onOpen: { open = false })
                        .padding(16)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fitted = $0 }
                }
                .navigationTitle("Practice streak")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { open = false }
                    }
                }
            }
            .frame(minWidth: 320, idealWidth: 360, minHeight: 280)
            // Bar and drag indicator are about 60 pt; a larger text size grows it, and it scrolls
            // from the large detent rather than clipping.
            .presentationDetents([.height(fitted + 60), .large])
            .presentationDragIndicator(.visible)
            .presentationCompactAdaptation(.sheet)
        }
    }
}

// MARK: - The four counts

/// One of the four numbers on quality and habit, not volume, as a small tile: the number over its
/// label; it opens what it counts where a page shows it (Home.tsx:838-895).
struct StatTile: View {
    let value: Int
    let label: String
    let to: String

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog

    var body: some View {
        Button {
            router.openAddress(to, in: catalog)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    Text(HomeRules.count(value))
                        .font(.inter(.bold, size: 26, relativeTo: .title))
                        .monospacedDigit()
                        .foregroundStyle(.inkStrong)
                    Spacer(minLength: 4)
                    Image(icon: "lucide.arrow-right")
                        .font(.system(size: 14))
                        .foregroundStyle(.iconMuted)
                        .padding(.top, 8)
                        .accessibilityHidden(true)
                }
                Text(label)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.cardBody)
                    .multilineTextAlignment(.leading)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.surface, in: .rect(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.cardBorder))
            .contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(HomeRules.count(value))
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Your level

/// Where the student stands for the role: the level on its ladder, the path's stages done and what
/// is left to the goal. How it is worked out is behind the info button (Home.tsx:611-645).
struct LevelCard: View {
    let report: Readiness.Report
    let path: [ReadyPath.Stage]

    @Environment(\.panelsInList) private var inList

    var body: some View {
        let technical = report.technical
        Panel(title: "Your level", action: { HowItWorks(role: report.role) }, content: {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: HomeRules.levelTitle(report))
                    .font(.inter(.semibold, size: 22, relativeTo: .title2))
                    .foregroundStyle(.inkStrong)
                Ladder(index: technical.levelIndex, progress: technical.progress)
                    .padding(.top, 12)
                Text(HomeRules.stagesDone(path))
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
                    .monospacedDigit()
                    .foregroundStyle(.muted)
                    .padding(.top, 12)
                // The goal is the top level; the others are milestones on the way.
                Text("\(Text("Goal: \(HomeRules.goal).").font(.inter(.medium, size: 12.5, relativeTo: .caption)).foregroundStyle(.inkStrong)) \(Text(verbatim: Readiness.goalText(technical)))")
                    .font(.inter(.regular, size: 12.5, relativeTo: .caption))
                    .foregroundStyle(.cardBody)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowInsets(inList ? .homeCard : nil)
        })
    }
}

/// The four levels in a row, the current one marked and filled as far as they've come toward the
/// next. Each rung is the system meter (`Bar`).
struct Ladder: View {
    let index: Int
    let progress: Double

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Four columns where every name fits whole (two lines for "Managing Director"); otherwise,
        // and at accessibility sizes, the levels stack, each a full-width bar over its name. A name
        // never breaks inside a word.
        ViewThatFits(in: .horizontal) {
            if !typeSize.isAccessibilitySize {
                HStack(alignment: .top, spacing: 6) { rungs(stacked: false) }
            }
            VStack(alignment: .leading, spacing: 12) { rungs(stacked: true) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Levels")
    }

    private func rungs(stacked: Bool) -> some View {
        ForEach(Array(Readiness.LEVELS.enumerated()), id: \.element) { i, level in
            VStack(alignment: .leading, spacing: 6) {
                Bar(value: Double(HomeRules.ladderFill(i, index: index, progress: progress)) / 100, tint: .progress)
                Text(verbatim: stacked ? level.rawValue : level.rawValue.replacingOccurrences(of: " ", with: "\n"))
                    .font(.inter(i == index ? .medium : .regular, size: 11.5, relativeTo: .caption))
                    .foregroundStyle(i == index ? Color.inkStrong : Color.muted)
                    .fixedSize(horizontal: true, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(level.rawValue)
            .accessibilityAddTraits(i == index ? .isSelected : [])
        }
    }
}

/// How the level is worked out: the info button at the top right of Your level. A popover on iPad
/// and Mac, as on the web; a sheet on iPhone.
struct HowItWorks: View {
    let role: String
    @Environment(\.isRegularWidth) private var isRegularWidth
    @State private var open = false

    var body: some View {
        // The quiet pill as an icon: 44 pt on iPhone and iPad (index.css's touch rule), the Mac's
        // own size there.
        Button {
            open.toggle()
        } label: {
            Label {
                Text("How your level is worked out")
            } icon: {
                // The web's Info at 16 px, stroke 2, in Icon Muted.
                Image(icon: "lucide.info")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.iconMuted)
            }
        }
        .labelStyle(.iconOnly)
        .pillButton(.quiet)
        .popover(isPresented: Binding(get: { open && isRegularWidth }, set: { open = $0 }), arrowEdge: .bottom) {
            ScrollView {
                LevelExplanation(role: role).padding(16)
            }
            .frame(width: 340)
            .frame(maxHeight: 520)
        }
        .sheet(isPresented: Binding(get: { open && !isRegularWidth }, set: { open = $0 })) {
            NavigationStack {
                ScrollView {
                    LevelExplanation(role: role)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                }
                .navigationTitle("How your level is worked out")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    // The system's close button, as the plan sheet has (Esc presses it).
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { open = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }
}

/// The popover's text, the web's copy exactly (ReportCard.tsx `HowItWorks`).
private struct LevelExplanation: View {
    let role: String

    private func strong(_ s: String) -> Text {
        Text(s).font(.inter(.medium, size: 12.5, relativeTo: .caption)).foregroundStyle(.inkStrong)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your level rests on the \(strong("always- and often-asked questions")) for \(Text(verbatim: role)), the same list Questions opens on.")
            Text("\(strong("Coverage")) is how many of them you’ve practiced. \(strong("Strength")) is how your latest drills on those went, on average.")
            Text("The levels:")
            VStack(alignment: .leading, spacing: 4) {
                Text("Analyst: a quarter covered, at the top of Shaky on average")
                Text("Associate: 60% covered, Almost There on average")
                Text("Managing Director: every always-asked question practiced with none Shaky, 90% of the often-asked ones, and close to Nailed It on average")
            }
            Text("Managing Director is the goal; the others are milestones on the way. Each topic’s next step gets you closer to it: practice its questions, then raise your average.")
            Text("Each topic gets its level the same way, from its own questions.")
        }
        .font(.inter(.regular, size: 12.5, relativeTo: .caption))
        .foregroundStyle(.cardBody)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - The path strip

/// A stage's circle: a check once done, else its number, filled in for the stage the student is on.
struct StageMark: View {
    let stage: ReadyPath.Stage
    let n: Int
    let here: Bool

    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 32

    var body: some View {
        ZStack {
            if stage.done {
                Circle().fill(Color.progress)
                Image(icon: "lucide.check")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.onInk)
            } else if here {
                Circle().fill(Color.inkStrong)
                Text(String(n)).foregroundStyle(.onInk)
            } else {
                Circle().fill(Color.page)
                Circle().strokeBorder(Color.cardBorder, lineWidth: 2)
                Text(String(n)).foregroundStyle(.cardBody)
            }
        }
        .font(.inter(.semibold, size: 13, relativeTo: .footnote))
        .monospacedDigit()
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The path on Home as one strip: the five stages left to right on a line (stacked on phones and
/// at large text), each with where it stands, the one the student is on marked. A stage opens Your
/// path on it; the header action opens it whole (Home.tsx:226-300).
struct PathStrip: View {
    let path: [ReadyPath.Stage]
    let here: ReadyPath.Stage?

    @Environment(Router.self) private var router
    @Environment(\.panelsInList) private var inList
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0

    var body: some View {
        // Where the card is narrow, "n of 5 stages done" goes under the title and the action is
        // just "Open"; otherwise it is one line in the action.
        let narrow = width < 420
        Panel(title: "Your path", action: {
            Button {
                router.open(.yourPath())
            } label: {
                HStack(spacing: 4) {
                    Text(narrow ? "Open" : HomeRules.pathAction(path))
                        .lineLimit(1)
                    Image(icon: "lucide.arrow-right")
                        .font(.system(size: 13, weight: .medium))
                        .accessibilityHidden(true)
                }
                .font(.inter(.medium, size: 12.5, relativeTo: .caption))
                .foregroundStyle(.brand)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(HomeRules.pathAction(path))
        }, content: {
            VStack(alignment: .leading, spacing: 12) {
                if narrow {
                    Text("\(path.filter(\.done).count) of \(path.count) stages done")
                        .font(.inter(.regular, size: 12, relativeTo: .caption))
                        .monospacedDigit()
                        .foregroundStyle(.muted)
                }
                strip
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .listRowInsets(inList ? .homeCard : nil)
        })
    }

    @ViewBuilder private var strip: some View {
        if width >= 560 && !typeSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: 12) {
                ForEach(Array(path.enumerated()), id: \.element.id) { i, stage in
                    column(stage, i)
                        // The line to the next stage, behind the circles.
                        .background(alignment: .topLeading) {
                            if i < path.count - 1 {
                                Rectangle().fill(Color.cardBorder).frame(height: 2)
                                    .padding(.leading, 40).padding(.trailing, -12)
                                    .offset(y: 17)
                            }
                        }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(path.enumerated()), id: \.element.id) { i, stage in
                    row(stage, i)
                }
            }
        }
    }

    private func open(_ stage: ReadyPath.Stage) {
        router.open(.yourPath(stage: stage.id.rawValue))
    }

    private func column(_ stage: ReadyPath.Stage, _ i: Int) -> some View {
        let on = stage.id == here?.id
        return Button { open(stage) } label: {
            VStack(alignment: .leading, spacing: 8) {
                StageMark(stage: stage, n: i + 1, here: on)
                stageText(stage, on: on)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeRules.stageLabel(stage, here: on))
        .accessibilityAddTraits(.isButton)
    }

    private func row(_ stage: ReadyPath.Stage, _ i: Int) -> some View {
        let on = stage.id == here?.id
        return Button { open(stage) } label: {
            HStack(spacing: 12) {
                StageMark(stage: stage, n: i + 1, here: on)
                stageText(stage, on: on)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeRules.stageLabel(stage, here: on))
        .accessibilityAddTraits(.isButton)
    }

    /// The name, where it stands and a thin meter of how far along, the same length in every stage.
    private func stageText(_ stage: ReadyPath.Stage, on: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: stage.name)
                .font(.inter(.semibold, size: 13, relativeTo: .footnote))
                .foregroundStyle(on || stage.done ? Color.inkStrong : Color.cardBody)
            Text(verbatim: stage.done ? "Done" : stage.status)
                .font(.inter(.regular, size: 11.5, relativeTo: .caption))
                .monospacedDigit()
                .foregroundStyle(.muted)
            Bar(value: stage.fill, height: 4)
                .padding(.top, 4)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Jump back in

/// What the student started and hasn't finished, most recent first (Home.tsx:762-835).
struct HomeJumpBackIn: View {
    let items: [HomeRules.Jump]

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(\.panelsInList) private var inList

    var body: some View {
        Panel(title: "Jump back in") {
            PanelRows(items, id: \.key) { item in
                HomeRow(title: item.title, action: { router.openAddress(item.to, in: catalog) }) {
                    Text(verbatim: item.meta)
                }
                .listRowInsets(inList ? .homeCard : nil)
            }
        }
    }
}

// MARK: - Weak spots

/// The concepts the student keeps missing, worst first, each with one way to fix it: Learn (its
/// study session, opened on it) or, once learned there, Test yourself (a short drill on its
/// questions). Five, then Show all (Home.tsx:895-975).
struct WeakSpots: View {
    let weak: [Focus.WeakConcept]

    @Environment(\.panelsInList) private var inList
    @State private var all = false

    // Explicit: the private state would make the memberwise init file-private.
    init(weak: [Focus.WeakConcept]) {
        self.weak = weak
    }

    var body: some View {
        Panel(title: "Weak spots", action: {
            if !weak.isEmpty {
                Text(String(weak.count))
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
                    .monospacedDigit()
                    .foregroundStyle(.cardBody)
            }
        }, content: {
            if weak.isEmpty {
                Text(HomeRules.WEAK_EMPTY)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.cardBody)
                    .fixedSize(horizontal: false, vertical: true)
                    .listRowInsets(inList ? .homeCard : nil)
            } else {
                PanelRows(all ? weak : Array(weak.prefix(HomeRules.SHOWN)), id: \.concept.id) { WeakRow(weak: $0) }
                if weak.count > HomeRules.SHOWN {
                    ShowAllButton(all: all, count: weak.count) { all.toggle() }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, inList ? 0 : 4)
                }
            }
        })
    }
}

private struct WeakRow: View {
    let weak: Focus.WeakConcept

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(\.panelsInList) private var inList

    var body: some View {
        let link = HomeRules.weakLink(weak)
        let text = VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: weak.concept.title)
                .font(.inter(.medium, size: 13.5, relativeTo: .subheadline))
                .foregroundStyle(.inkStrong)
            Text(verbatim: HomeRules.weakMeta(weak, in: catalog))
                .font(.inter(.regular, size: 12, relativeTo: .caption))
                .foregroundStyle(.cardBody)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        let action = Button {
            router.openAddress(link.to, in: catalog)
        } label: {
            HStack(spacing: 6) {
                Text(link.label)
                Image(icon: "lucide.arrow-right")
                    .font(.system(size: 12, weight: .medium))
                    .accessibilityHidden(true)
            }
        }
        .pillButton(.secondary)
        .accessibilityLabel("\(link.label): \(weak.concept.title)")
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                text.frame(maxWidth: .infinity, alignment: .leading)
                action
            }
            VStack(alignment: .leading, spacing: 8) {
                text
                action
            }
        }
        .padding(.vertical, inList ? 0 : 6)
    }
}

// MARK: - Mock interviews

/// The finished mock interviews, latest first: the three kinds the path counts say Passed or Not
/// passed, the rest how the answers went on average (a band, never a number). Each opens its
/// results (Home.tsx:975-1060).
struct MockHistory: View {
    let role: String
    let progress: Progress.State

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(\.panelsInList) private var inList
    @State private var all = false

    // Explicit: the private state would make the memberwise init file-private.
    init(role: String, progress: Progress.State) {
        self.role = role
        self.progress = progress
    }

    var body: some View {
        let mocks = Progress.mocksByDate(progress)
        let finished = mocks.filter(\.done)
        let ongoing = mocks.first { !$0.done }
        Panel(title: "Mock interviews", action: {
            Button {
                router.open(ongoing.map { Route.mock(id: $0.id) } ?? .mockSetup())
            } label: {
                Text(ongoing == nil ? "Start one" : "Resume")
                    .font(.inter(.medium, size: 12.5, relativeTo: .caption))
                    .foregroundStyle(.brand)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }, content: {
            if finished.isEmpty {
                Text(HomeRules.MOCKS_EMPTY)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.cardBody)
                    .fixedSize(horizontal: false, vertical: true)
                    .listRowInsets(inList ? .homeCard : nil)
            } else {
                PanelRows(all ? finished : Array(finished.prefix(HomeRules.SHOWN)), id: \.id) { mock in
                    MockRow(mock: mock, role: role)
                }
                if finished.count > HomeRules.SHOWN {
                    ShowAllButton(all: all, count: finished.count) { all.toggle() }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, inList ? 0 : 4)
                }
            }
        })
    }
}

private struct MockRow: View {
    let mock: Progress.MockInterview
    let role: String

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(\.panelsInList) private var inList

    var body: some View {
        let result = HomeRules.mockResult(mock, role: role, in: catalog)
        Button {
            router.open(.mock(id: mock.id))
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: Progress.mockTitle(mock))
                        .font(.inter(.medium, size: 13.5, relativeTo: .subheadline))
                        .foregroundStyle(.inkStrong)
                    Text(verbatim: HomeRules.mockMeta(mock))
                        .font(.inter(.regular, size: 12, relativeTo: .caption))
                        .foregroundStyle(.cardBody)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let result {
                    HStack(spacing: 6) {
                        if result.counts {
                            Image(systemName: result.passed ? "checkmark.circle.fill" : "checkmark.circle")
                                .font(.system(size: 15))
                                .foregroundStyle(result.passed ? Color.progress : Color.iconFaint)
                                .accessibilityHidden(true)
                        }
                        Text(verbatim: result.text)
                            .multilineTextAlignment(.trailing)
                    }
                    .font(.inter(.medium, size: 12.5, relativeTo: .caption))
                    .foregroundStyle(result.counts && result.passed ? Color.inkStrong : Color.cardBody)
                }
                Image(icon: "lucide.arrow-right")
                    .font(.system(size: 14))
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .listRowInsets(inList ? .homeCard : nil)
    }
}
