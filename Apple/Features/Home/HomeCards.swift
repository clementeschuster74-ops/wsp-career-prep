import SwiftUI

// Home's cards (src/components/home/Home.tsx), each in the web's words: Up next, the practice
// streak, Statistics (the four counts and the Achievements row), Your level with Your path (one
// card, the five stages in a row), Jump back in, Weak spots and Mock interviews. HomeView lays them
// out (one column on iPhone, two on iPad and Mac); Your path reuses Up next. The lists are
// DashboardView's `Panel` over compact `HomeRow`s. Nothing here decides a rule: HomeRules does,
// pinned to the web's rendered page by HomeViewTests.
//
// Native touches: whole-card buttons with one accessibility name, system sheets and popovers,
// system meters, Dynamic Type that stacks the layouts, one polite announcement for the streak line.

extension Router {
    /// The web's `navigate(to)` for an in-app address a step, row or action carries.
    func openAddress(_ to: String, in catalog: Catalog) {
        openLink(DeepLinks.Location(to), in: catalog)
    }
}

/// A Phosphor line glyph in ink, as the web's icons are; the streak's flame alone keeps its `.fill`
/// twin in `fill`, which is how it shows it's lit. Decorative.
struct DuotoneIcon: View {
    /// The glyph's name without the prefix: `flame`, `user-check`.
    let name: String
    var fill: Color?
    var outline: Color = .inkStrong
    @ScaledMetric private var scaled: CGFloat
    /// Set when the glyph sits in a frame of a fixed size (a ring, a stop) and must not grow.
    private let fixed: CGFloat?

    init(_ name: String, fill: Color? = nil, outline: Color = .inkStrong, size: CGFloat = 36, scales: Bool = true) {
        self.name = name
        self.fill = fill
        self.outline = outline
        _scaled = ScaledMetric(wrappedValue: size, relativeTo: .body)
        fixed = scales ? nil : size
    }

    var body: some View {
        let size = fixed ?? scaled
        ZStack {
            if let fill { Image(icon: "phosphor.\(name).fill").foregroundStyle(fill) }
            Image(icon: "phosphor.\(name)").foregroundStyle(outline)
        }
        .font(.system(size: size))
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A row of a Home card that opens something: a title over its meta, what sits at the end (a
/// result, an action's name), then the chevron. At least 52 pt tall; the row is the button. At
/// accessibility sizes the end goes under the text.
struct HomeRow<Meta: View, Trailing: View>: View {
    let title: String
    /// A line glyph at the row's start, as the web's rows have.
    let icon: String?
    let meta: Meta
    let trailing: Trailing
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    init(title: String, icon: String? = nil, action: @escaping () -> Void, @ViewBuilder meta: () -> Meta, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.icon = icon
        self.action = action
        self.meta = meta()
        self.trailing = trailing()
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
        Button(action: action) {
            layout {
                HStack(spacing: 12) {
                    if let icon {
                        DuotoneIcon(icon, size: 28)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: title)
                            .font(.inter(.semibold, size: 15, relativeTo: .subheadline))
                            .foregroundStyle(.inkStrong)
                        meta
                            .font(.inter(.regular, size: 13, relativeTo: .footnote))
                            .foregroundStyle(.muted)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(spacing: 6) {
                    trailing
                    Image(icon: "lucide.chevron-right")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.iconFaint)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 8)
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
    }
}

extension HomeRow where Trailing == EmptyView {
    init(title: String, icon: String? = nil, action: @escaping () -> Void, @ViewBuilder meta: () -> Meta) {
        self.init(title: title, icon: icon, action: action, meta: meta, trailing: { EmptyView() })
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
/// keep it fresh (Home.tsx:410-474).
///
/// Home's v2 (owner, 2026-10-23): a tile like the others, no cyan fill and no pill ("I do not like
/// that giant blue button"); Prep Cyan marks only "Up next" and the action. At its top, the stage
/// the step belongs to, in its ring with where it stands; under it the step, its reason and the
/// action in words are one button, as the web's whole card is. The road to the interview has its
/// own tiles (`PathTiles`).
struct UpNextCard: View {
    let stage: ReadyPath.Stage?
    let items: [ReadyPath.Item]
    let progress: Progress.State
    let role: String

    @Environment(GoalsStore.self) private var goals
    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(\.panelsInList) private var inList
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize

    private struct Asked: Equatable {
        let body: String
        let pickId: String?
        let reason: String?
    }
    @State private var asked: Asked?
    @State private var requests = RequestMemo()

    // Explicit: the private state would make the memberwise init file-private.
    init(stage: ReadyPath.Stage?, items: [ReadyPath.Item], progress: Progress.State, role: String) {
        self.stage = stage
        self.items = items
        self.progress = progress
        self.role = role
    }

    var body: some View {
        let steps = NextStep.candidates(stage, items, in: catalog)
        let request = requests.body(role: role, progress: progress, goals: goals.goals, catalog: catalog) {
            NextStep.requestBody(steps, Learner.learnerModel(role: role, progress: progress, goals: goals.goals, in: catalog))
        }
        let cached = NextStep.cachedPick(request)?.pick
        let pick: (id: String?, reason: String?) =
            asked?.body == request ? (asked?.pickId, asked?.reason) : (cached?.id, cached?.reason)
        let chosen = HomeRules.recommended(steps, pickId: pick.id, reason: pick.reason)
        let step = chosen?.step ?? HomeRules.DONE_STEP
        let kicker = HomeRules.kicker(step: chosen?.step, stage: stage)
        Group {
            if inList {
                SwiftUI.Section {
                    face(step, reason: chosen?.reason, kicker: kicker)
                        .listRowInsets(.homeCard)
                }
                .listRowBackground(Color.surface)
            } else {
                face(step, reason: chosen?.reason, kicker: kicker)
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .homeCardSurface()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Up next")
        .task(id: request) {
            guard !steps.isEmpty, NextStep.cachedPick(request) == nil else { return }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let reply = await NextStep.askNextStep(request)
            guard !Task.isCancelled else { return }
            asked = Asked(body: request, pickId: reply?.id, reason: reply?.reason)
        }
    }

    /// The stage the step belongs to (its ring, "Up next", its name and where it stands), then the
    /// step as one button. Compact (owner, 2026-10-23: the card took too much room).
    private func face(_ step: NextStep.Step, reason: String?, kicker: String) -> some View {
        let title = Text(verbatim: kicker)
            .font(.inter(.semibold, size: 14, relativeTo: .subheadline))
        let status = stage.map {
            Text(verbatim: $0.status)
                .font(.inter(.regular, size: 13, relativeTo: .footnote))
                .monospacedDigit()
                .foregroundStyle(.muted)
        }
        return VStack(alignment: .leading, spacing: 10) {
            // The Z's first stroke: what it is at the top left, where the stage stands at the top
            // right; stacked when they don't fit on one line.
            HStack(spacing: 10) {
                if let stage {
                    StageRing(stage: stage, size: 36)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        title
                        Spacer(minLength: 8)
                        status
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        title
                        status
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(.brand)
            }
            .accessibilityElement(children: .combine)
            button(step, reason: reason)
        }
    }

    private func button(_ step: NextStep.Step, reason: String?) -> some View {
        Button {
            router.openAddress(step.action.to, in: catalog)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: step.title)
                    .font(.inter(.bold, size: 22, relativeTo: .title2))
                    .tracking(-0.3)
                Text(verbatim: step.detail)
                    .font(.inter(.medium, size: 15, relativeTo: .subheadline))
                    .padding(.top, 2)
                Spacer(minLength: 12)
                // The Z's last stroke: why, at the bottom left; the action at the bottom right.
                let bottom = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                    : AnyLayout(HStackLayout(alignment: .bottom, spacing: 12))
                bottom {
                    Group {
                        if let reason {
                            // "Picked by AI" kept on one line with its sparkle, never "AI" alone.
                            Text("\(Text(verbatim: readable(reason))) \(Text("\(Image(icon: "phosphor.sparkle"))\u{00A0}Picked\u{00A0}by\u{00A0}AI"))")
                                .font(.inter(.regular, size: 13, relativeTo: .footnote))
                                .foregroundStyle(.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // The action as words, not a pill: the whole card is the button (owner, 2026-10-23:
                    // no giant button).
                    HStack(spacing: 4) {
                        Text(verbatim: step.action.label)
                        Image(icon: "lucide.arrow-right")
                            .accessibilityHidden(true)
                    }
                    .font(.inter(.semibold, size: 15, relativeTo: .subheadline))
                    .foregroundStyle(.brand)
                    .fixedSize()
                }
            }
            .foregroundStyle(.inkStrong)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeRules.upNextLabel(step))
        .accessibilityValue(reason.map { "\(readable($0)) Picked by AI" } ?? "")
        .accessibilityAddTraits(.isButton)
    }

    private func readable(_ reason: String) -> String {
        HomeRules.readable(reason) { catalog.question(number: $0)?.q }
    }
}

/// Up next's request, kept while the role, progress, goals and content it was built from stay the
/// same: building it (the student model, serialised to JSON, more than once when it's long) ran on
/// every redraw of the card. The candidates come from the same inputs.
@MainActor final class RequestMemo {
    private var key: (role: String, progress: Progress.State, goals: GoalsStore.Goals, catalog: ObjectIdentifier)?
    private var made = ""

    func body(
        role: String, progress: Progress.State, goals: GoalsStore.Goals, catalog: Catalog, make: () -> String
    ) -> String {
        let content = ObjectIdentifier(catalog)
        if let key, key.role == role, key.catalog == content, key.goals == goals, key.progress == progress {
            return made
        }
        made = make()
        key = (role, progress, goals, content)
        return made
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
                DuotoneIcon("flame", fill: Color.tierAlways.opacity(lit ? 1 : 0), outline: lit ? .inkStrong : .iconFaint, size: 28)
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
        .streakSheet(isPresented: $open, progress: progress, next: next)
    }
}

// MARK: - Statistics

/// The four counts on quality and habit, not volume (Home.tsx:838-895), as the web lays them: four
/// small tiles, each the count with an arrow, what it counts under it, opening that. `across` a row
/// (four, or two by two where the words wouldn't fit whole), one a row at accessibility sizes.
struct StatisticsCard: View {
    let counts: HomeRules.Counts
    var across = 2

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HomeGrid(columns: typeSize.isAccessibilitySize ? 1 : across, spacing: 12) {
            ForEach(Array(HomeRules.statList(counts).enumerated()), id: \.offset) { _, stat in
                count(stat)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Statistics")
    }

    private func count(_ stat: (value: Int, label: String, to: String)) -> some View {
        Button {
            router.openAddress(stat.to, in: catalog)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(HomeRules.count(stat.value))
                        .font(.inter(.bold, size: 24, relativeTo: .title2))
                        .monospacedDigit()
                        .foregroundStyle(.inkStrong)
                    Spacer(minLength: 0)
                    Image(icon: "lucide.arrow-right")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(.iconMuted)
                }
                Text(stat.label)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.muted)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .homeCardSurface()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stat.label)
        .accessibilityValue(HomeRules.count(stat.value))
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Your level

/// Where the student stands for the role (Home.tsx:611-645): the level on its ladder and what is
/// left to the goal, with how it is worked out behind the info button. Your path has a phase of its
/// own now (`RoadTile`, `StageHereTile`).
struct LevelCard: View {
    let report: Readiness.Report

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let technical = report.technical
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("Your level")
                    .font(.inter(.semibold, size: 15, relativeTo: .subheadline))
                    .foregroundStyle(.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                // The glyph sits on the card's 16 pt margin, its 44 pt target running past it.
                HowItWorks(role: report.role)
                    .padding(.trailing, -14)
            }
            .padding(.vertical, typeSize.isAccessibilitySize ? 8 : 0)
            .frame(minHeight: 44)
            Text(verbatim: HomeRules.levelTitle(report))
                .font(.inter(.bold, size: 28, relativeTo: .title))
                .tracking(-0.5)
                .foregroundStyle(.inkStrong)
            Ladder(index: technical.levelIndex, progress: technical.progress)
                .padding(.top, 12)
            // The goal is the top level; the others are milestones on the way.
            Text("\(Text("Goal: \(HomeRules.goal).").font(.inter(.semibold, size: 14, relativeTo: .subheadline)).foregroundStyle(.inkStrong)) \(Text(verbatim: Readiness.goalText(technical)))")
                .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                .foregroundStyle(.cardBody)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .homeCardSurface()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Your level")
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
                Bar(value: Double(HomeRules.ladderFill(i, index: index, progress: progress)) / 100, height: 8, tint: .progress)
                Text(verbatim: stacked ? level.rawValue : level.rawValue.replacingOccurrences(of: " ", with: "\n"))
                    .font(.inter(i == index ? .semibold : .regular, size: 12, relativeTo: .caption))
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

/// A stage's circle: a check once done, else its number, filled in for the stage the student is on.
struct StageMark: View {
    let stage: ReadyPath.Stage
    let n: Int
    let here: Bool

    @ScaledMetric private var size: CGFloat

    init(stage: ReadyPath.Stage, n: Int, here: Bool, size: CGFloat = 32) {
        self.stage = stage
        self.n = n
        self.here = here
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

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

// MARK: - Jump back in

/// What the student started and hasn't finished, most recent first (Home.tsx:762-835).
struct HomeJumpBackIn: View {
    let items: [HomeRules.Jump]

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog

    var body: some View {
        Panel(title: "Jump back in", rows: true) {
            PanelRows(items, id: \.key) { item in
                HomeRow(title: item.title, icon: Self.icon(item), action: { router.openAddress(item.to, in: catalog) }) {
                    Text(verbatim: item.meta)
                }
            }
        }
    }

    /// A study session's light bulb, a drill set's arrows back round, the starred questions' list.
    private static func icon(_ item: HomeRules.Jump) -> String {
        if item.key.hasPrefix("study-") { return "lightbulb" }
        if item.key == "starred" { return "list-bullets" }
        return "arrows-counter-clockwise"
    }
}

// MARK: - Weak spots

/// The concepts the student keeps missing, worst first, each with one way to fix it: Learn (its
/// study session, opened on it) or, once learned there, Test yourself (a short drill on its
/// questions). Five, then Show all (Home.tsx:895-975). The whole row is that one action.
struct WeakSpots: View {
    let weak: [Focus.WeakConcept]

    @State private var all = false

    // Explicit: the private state would make the memberwise init file-private.
    init(weak: [Focus.WeakConcept]) {
        self.weak = weak
    }

    var body: some View {
        Panel(title: "Weak spots", rows: true, action: {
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
                    .foregroundStyle(.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 12)
            } else {
                PanelRows(all ? weak : Array(weak.prefix(HomeRules.SHOWN)), id: \.concept.id) { WeakRow(weak: $0) }
                if weak.count > HomeRules.SHOWN {
                    ShowAllButton(all: all, count: weak.count) { all.toggle() }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        })
    }
}

private struct WeakRow: View {
    let weak: Focus.WeakConcept

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog

    var body: some View {
        let link = HomeRules.weakLink(weak)
        HomeRow(title: weak.concept.title, icon: "warning", action: { router.openAddress(link.to, in: catalog) }) {
            Text(verbatim: HomeRules.weakMeta(weak, in: catalog))
        } trailing: {
            // The one action as a Prep Cyan pill: what to do next.
            Text(link.label)
                .font(.inter(.semibold, size: 14, relativeTo: .subheadline))
                .foregroundStyle(.brand)
                .padding(.horizontal, 14)
                .frame(minHeight: 34)
                .background(Color.brandSoft, in: .capsule)
        }
        .accessibilityLabel("\(link.label): \(weak.concept.title)")
    }
}
