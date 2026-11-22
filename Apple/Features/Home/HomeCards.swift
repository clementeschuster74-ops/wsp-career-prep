import SwiftUI

// Home's shared pieces (src/components/home/Home.tsx): the row every list card uses, the practice
// streak (the bar's flame and its details), the level's ladder and how it's worked out, Weak spots
// and Mock interviews. HomeView lays the page out; HomeHero, HomeGlance and HomeSections hold its
// parts. Nothing here decides a rule: HomeRules does.
//
// Native touches: whole-row buttons with one accessibility name, system sheets and popovers,
// system meters, Dynamic Type that stacks the rows.

extension Router {
    /// The web's `navigate(to)` for an in-app address a step, row or action carries. A screen opens
    /// on top of the page you tapped it on, so Back returns there (owner, 2026-11-08); an address
    /// that is a whole page (no screen on it) or the study plan still goes to that page.
    func openAddress(_ to: String, in catalog: Catalog) {
        let location = DeepLinks.Location(to)
        let target = Routes.target(of: location, in: catalog)
        guard !target.path.isEmpty, !target.plan, target.page != page else {
            openLink(location, in: catalog)
            return
        }
        if let view = target.questionView { questionView = view }
        if let view = target.applicationsView { applicationsView = view }
        paths[page, default: []] += target.path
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

/// A row of a tile (Figma "Row v2"): words only (owner, 2026-10-29: fewer icons), the title in
/// Title 2 over one Callout line, what sits at the end (a result, an action's name), then Home's
/// chevron. 12 pt above and below, at least 52 pt tall, 16 pt in from the tile's edges; the
/// row is the button. At accessibility sizes the words get the whole width (see `stacked`).
struct HomeRow<Meta: View, Trailing: View>: View {
    let title: String
    let meta: Meta
    let trailing: Trailing
    let action: () -> Void
    /// What leads the row, in a 32 pt column (This week's kind icons); most rows are words only.
    private var leading: AnyView?

    @Environment(\.dynamicTypeSize) private var typeSize

    init(title: String, action: @escaping () -> Void, @ViewBuilder meta: () -> Meta, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.action = action
        self.meta = meta()
        self.trailing = trailing()
    }

    var body: some View {
        Button(action: action) {
            Group {
                if typeSize.isAccessibilitySize { stacked } else { inline }
            }
            .padding(.horizontal, Space.base)
            .padding(.vertical, Space.snug)
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
    }

    /// The words, then what comes at the end and the chevron, in a line.
    private var inline: some View {
        HStack(spacing: Space.tight) {
            leading
            words.frame(maxWidth: .infinity, alignment: .leading)
            trailing
            HomeChevron()
        }
    }

    /// The row with `icon` before its words.
    func leading(_ icon: some View) -> Self {
        var row = self
        row.leading = AnyView(icon.frame(width: 32))
        return row
    }

    /// At accessibility sizes the words get the row's whole width, so no word breaks: the chevron
    /// ends a line under them (with the end's words, when it has any), and the row grows taller.
    private var stacked: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            leading
            words
            HStack(spacing: Space.tight) {
                trailing
                Spacer(minLength: 0)
                HomeChevron()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
                .textStyle(.title)
                .foregroundStyle(.inkStrong)
            meta
                .textStyle(.callout)
                .foregroundStyle(.muted)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }

}

extension HomeRow where Trailing == EmptyView {
    init(title: String, action: @escaping () -> Void, @ViewBuilder meta: () -> Meta) {
        self.init(title: title, action: action, meta: meta, trailing: { EmptyView() })
    }
}

/// Rows in one tile, an inset hairline between them from the text's leading edge (16 pt, or more
/// when the rows lead with something, as Upcoming's dates).
struct HomeRowGroup<Content: View>: View {
    var inset: CGFloat = Space.base
    /// By topic's hairlines stop at the words' end too, as the web's.
    var trailing: CGFloat = 0
    @ViewBuilder let content: Content

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    if row.id != rows.first?.id {
                        // At accessibility sizes the words start at 16.
                        Rectangle().fill(Color.cardBorder).frame(height: 1)
                            .padding(.leading, typeSize.isAccessibilitySize ? Space.base : inset)
                            .padding(.trailing, trailing)
                    }
                    row
                }
            }
        }
    }
}

/// "Show all 8" / "Show fewer" under a tile's rows, after a hairline, its words in line with the
/// rows' (the quiet pill's own 8 pt side and these 8).
struct ShowAllButton: View {
    let all: Bool
    let count: Int
    let toggle: () -> Void

    var body: some View {
        Button(HomeRules.showAll(all, count: count), action: toggle)
            .pillButton(.quiet)
            .tint(.inkStrong)
            .padding(.horizontal, Space.tight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) {
                Rectangle().fill(Color.cardBorder).frame(height: 1).padding(.leading, Space.base)
            }
    }
}

/// An AI pick's request, kept while the role, progress, goals and content it was built from stay the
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

/// "Practice streak" (Home.tsx `PracticeStreak`, Figma 02): the run so far with the flame in Large
/// Title and the best, the last seven days as dated cells (filled with a Progress Green dot once
/// practiced, a snowflake where a streak freeze kept the run, today ringed in Prep Cyan), the
/// freezes held with when the next is earned and the native daily reminder in one grouped card, and,
/// unless today is done, one Primary pill to the next thing on the path ("Answer a question to
/// start one" at zero). It opens from the bar's streak item.
struct StreakDetail: View {
    let progress: Progress.State
    /// The first unfinished item of the stage the student is on.
    let next: ReadyPath.Item?
    var onOpen: () -> Void = {}

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let days = Activity.practiceDays(progress)
        let streak = Activity.streakState(days)
        let week = HomeRules.week(days, frozen: streak.frozen)
        let doneToday = week.last?.practiced ?? false
        VStack(alignment: .leading, spacing: Space.loose) {
            hero(streak: streak, doneToday: doneToday)
            weekStrip(week)
            VStack(spacing: 0) {
                freezes(streak)
                Rectangle().fill(Color.cardBorder).frame(height: 1).padding(.leading, Space.base)
                ReminderControls()
            }
            .homeGroupCard()
            if !doneToday, let next {
                Button {
                    onOpen()
                    router.openAddress(next.to, in: catalog)
                } label: {
                    Text(HomeRules.nudge(current: streak.current)).frame(maxWidth: .infinity)
                }
                .pillButton(.primary, size: .large)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The flame, the count in Large Title and "days in a row" on one line; Best at the end (under
    /// them at accessibility sizes).
    private func hero(streak: Activity.Streak, doneToday: Bool) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.tight))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.snug))
        return layout {
            HStack(alignment: .firstTextBaseline, spacing: Space.snug) {
                DuotoneIcon(
                    "flame", fill: HomeRules.flame(current: streak.current, doneToday: doneToday) == .lit ? .tierAlways : nil,
                    outline: doneToday ? .inkStrong : .muted, size: 28
                )
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 4 }
                Text(String(streak.current))
                    .textStyle(.largeTitle)
                    .monospacedDigit()
                    .foregroundStyle(.inkStrong)
                    .contentTransition(.numericText())
                Text("\(HomeRules.streakUnit(streak.current)) in a row")
                    .textStyle(.body)
                    .foregroundStyle(.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(streak.current) \(HomeRules.streakUnit(streak.current)) in a row")
            if let best = HomeRules.best(streak.longest) {
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Text(best)
                    .textStyle(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.muted)
            }
        }
    }

    /// Seven cells, 40 by 48 at least: the weekday's initial over the day of the month. They wrap
    /// into rows at accessibility sizes, where the words outgrow a seventh of the width.
    private func weekStrip(_ week: [HomeRules.Tile]) -> some View {
        let columns = typeSize.isAccessibilitySize
            ? [GridItem(.adaptive(minimum: 84), spacing: Space.tight)]
            : Array(repeating: GridItem(.flexible(minimum: 40), spacing: Space.tight), count: 7)
        return LazyVGrid(columns: columns, spacing: Space.tight) {
            ForEach(week) { dayCell($0) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("The last seven days")
    }

    /// A day: Prep Cyan ring for today, Progress Soft with a Progress Green dot once practiced,
    /// Brand Soft with a snowflake where a freeze kept the run, a hairline otherwise.
    private func dayCell(_ tile: HomeRules.Tile) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(spacing: 2) {
            Text(tile.weekday)
                .textStyle(.label)
                .foregroundStyle(tile.isToday ? Color.inkStrong : Color.muted)
            if tile.state == .frozen {
                Image(icon: "lucide.snowflake")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.brand)
            } else {
                Text(String(tile.day))
                    .textStyle(.calloutMedium)
                    .monospacedDigit()
                    .foregroundStyle(tile.isToday || tile.state == .practiced ? Color.inkStrong : Color.muted)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .background {
            switch tile.state {
            case .practiced: shape.fill(Color.progressSoft)
            case .frozen: shape.fill(Color.brandSoft)
            case .today, .missed: shape.fill(Color.card)
            }
        }
        .overlay(alignment: .top) {
            if tile.state == .practiced {
                Circle().fill(Color.progress).frame(width: 6, height: 6).padding(.top, 3)
            }
        }
        .overlay {
            shape.strokeBorder(tile.isToday ? Color.brand : Color.cardBorder, lineWidth: tile.isToday ? 2 : 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tile.label)
    }

    /// The freezes held, and how many more days in a row earn the next.
    private func freezes(_ streak: Activity.Streak) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.hair))
            : AnyLayout(HStackLayout(spacing: Space.tight))
        return layout {
            HStack(spacing: 14) {
                Image(icon: "lucide.snowflake")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(streak.freezes > 0 ? Color.brand : Color.muted)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                Text("\(streak.freezes) \(streak.freezes == 1 ? "streak freeze" : "streak freezes")")
                    .textStyle(.title)
                    .monospacedDigit()
                    .foregroundStyle(.inkStrong)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("\(HomeRules.freezeCount(streak.freezes)): each one keeps your streak when you miss a day")
            }
            if streak.toNext > 0 {
                if !typeSize.isAccessibilitySize { Spacer(minLength: Space.tight) }
                Text("+1 in \(streak.toNext) \(streak.toNext == 1 ? "day" : "days")")
                    .textStyle(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.muted)
            }
        }
        .padding(.horizontal, Space.base)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
    }
}

/// The streak in the top bar, Duolingo-style: Scott's flame and the run, no chip. Coral once today
/// is practiced, grey otherwise; it lights with a small pop when practice newly counts while the
/// bar shows (none under Reduce Motion). Opens "Practice streak" in a sheet (iPhone) or popover.
struct StreakBarItem: View {
    let progress: Progress.State
    let next: ReadyPath.Item?

    @State private var open = false
    /// Counts the times the flame has lit while showing, to play the pop.
    @State private var lights = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let days = Activity.practiceDays(progress)
        let streak = Activity.streakState(days)
        let doneToday = days.contains(Activity.dayKey(Progress.now()))
        let lit = HomeRules.flame(current: streak.current, doneToday: doneToday) == .lit
        let scale = HomeRules.flameScale(streak.current)
        Button {
            open = true
        } label: {
            HStack(spacing: 4) {
                // The fill is always there (Tab until lit), so the coral can come in. It keeps its
                // 28 pt in the bar and draws bigger over it as the run grows; lit, it glows and flickers.
                StreakFlame(run: lit ? streak.current : 0, size: 28)
                    .phaseAnimator(lit && !reduceMotion ? [0.0, 1.0] : [0.0]) { icon, phase in
                        icon
                            .scaleEffect(x: 1 - phase * 0.03, y: 1 + phase * 0.05, anchor: .bottom)
                            .rotationEffect(.degrees(phase * 2 - 1), anchor: .bottom)
                    } animation: { _ in .easeInOut(duration: 0.9) }
                    .shadow(color: lit ? Color.tierAlways.opacity(0.45) : .clear, radius: 4 + 4 * scale)
                    .scaleEffect(scale)
                    .keyframeAnimator(initialValue: 1.0, trigger: lights) { icon, pop in
                        icon.scaleEffect(pop)
                    } keyframes: { _ in
                        CubicKeyframe(reduceMotion ? 1 : 1.3, duration: 0.15)
                        SpringKeyframe(1, duration: 0.3)
                    }
                    .padding(.horizontal, max(0, scale - 1) * 14)
                Text(String(streak.current))
                    .font(.inter(.bold, size: 17, relativeTo: .headline))
                    .monospacedDigit()
                    .contentTransition(.numericText())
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
        .accessibilityValue(HomeRules.streakValue(current: streak.current, doneToday: doneToday, freezes: streak.freezes))
        .accessibilityAddTraits(.isButton)
        .streakSheet(isPresented: $open, progress: progress, next: next)
    }
}

extension View {
    /// "Practice streak": the run, the week, the freezes and the reminder, in a sheet on iPhone and a
    /// popover on iPad and Mac, as tall as what it holds.
    func streakSheet(isPresented: Binding<Bool>, progress: Progress.State, next: ReadyPath.Item?) -> some View {
        modifier(StreakSheet(open: isPresented, progress: progress, next: next))
    }
}

private struct StreakSheet: ViewModifier {
    @Binding var open: Bool
    let progress: Progress.State
    let next: ReadyPath.Item?
    /// The header's and the content's heights, so the sheet is as tall as what it holds.
    @State private var header: CGFloat = 62
    @State private var body_: CGFloat = 420

    func body(content: Content) -> some View {
        content.popover(isPresented: $open, arrowEdge: .top) {
            // Sheet header v2: the title and the close circle on one row, the grabber above.
            VStack(spacing: 0) {
                SheetHeader("Practice streak") { open = false }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { header = $0 }
                ScrollView {
                    StreakDetail(progress: progress, next: next, onOpen: { open = false })
                        .padding(.horizontal, Space.gutter)
                        .padding(.vertical, Space.loose)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { body_ = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .background(.page)
            .frame(minWidth: 320, idealWidth: 360, minHeight: 300)
            // A larger text size grows the sheet, and it scrolls from the large detent rather than
            // clipping.
            .presentationDetents([.height(header + body_), .large])
            .presentationDragIndicator(.visible)
            .presentationCompactAdaptation(.sheet)
        }
    }
}

// MARK: - Your level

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
                Bar(value: Double(HomeRules.ladderFill(i, index: index, progress: progress)) / 100, height: 6, tint: .progress)
                Text(verbatim: stacked ? level.rawValue : level.rawValue.replacingOccurrences(of: " ", with: "\n"))
                    .textStyle(i == index ? .calloutMedium : .callout)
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

/// How the level is worked out, the web's copy exactly (ReportCard.tsx `HowItWorks`).
struct LevelExplanation: View {
    let role: String

    private func strong(_ s: String) -> Text {
        Text(s).font(TextStyle.bodyMedium.font).foregroundStyle(.inkStrong)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.snug) {
            Text("Your level rests on the \(strong("always- and often-asked questions")) for \(Text(verbatim: role)), the same list Questions opens on.")
            Text("\(strong("Coverage")) is how many of them you’ve practiced. \(strong("Strength")) is how your latest drills on those went, on average.")
            Text("The levels:")
            VStack(alignment: .leading, spacing: Space.tight) {
                Text("\(strong("Analyst:")) a quarter covered, at the top of Shaky on average")
                Text("\(strong("Associate:")) 60% covered, Almost There on average")
                Text("\(strong("Managing Director:")) every always-asked question practiced with none Shaky, 90% of the often-asked ones, and close to Nailed It on average")
            }
            Text("Managing Director is the goal; the others are milestones on the way. Each topic’s next step gets you closer to it: practice its questions, then raise your average.")
            Text("Each topic gets its level the same way, from its own questions.")
        }
        .textStyle(.body)
        .foregroundStyle(.muted)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Weak spots

/// The concepts the student keeps missing, worst first, each a row that opens one way to fix it:
/// Learn (its study session, opened on it) or, once learned there, Test yourself (a short drill on
/// its questions). Five, then Show all (Home.tsx `WeakSpots`): a tile of rows.
struct WeakSpots: View {
    let weak: [Focus.WeakConcept]
    /// How many show before Show all: five, three on iPhone (the web's `WEAK_SHOWN`).
    let shown: Int

    @State private var all = false

    // Explicit: the private state would make the memberwise init file-private.
    init(weak: [Focus.WeakConcept], shown: Int = HomeRules.SHOWN) {
        self.weak = weak
        self.shown = shown
    }

    // With none it says so, as the web's card does.
    var body: some View {
        if weak.isEmpty {
            HomeTile("Weak spots") {
                Text("None right now.").textStyle(.callout).foregroundStyle(.cardBody)
            }
        } else {
            HomeTile("Weak spots", rows: true) {
                HomeRowGroup {
                    ForEach(all ? weak : Array(weak.prefix(shown)), id: \.concept.id) { WeakRow(weak: $0) }
                }
                if weak.count > shown {
                    ShowAllButton(all: all, count: weak.count) { all.toggle() }
                }
            }
        }
    }
}

private struct WeakRow: View {
    let weak: Focus.WeakConcept

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog

    var body: some View {
        let link = HomeRules.weakLink(weak)
        HomeRow(title: weak.concept.title, action: { router.openAddress(link.to, in: catalog) }) {
            Text(verbatim: HomeRules.weakMeta(weak, in: catalog))
        } trailing: {
            // The one action, in Prep Cyan words: what to do next.
            Text(link.label)
                .textStyle(.calloutMedium)
                .foregroundStyle(.brand)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeRules.weakLabel(weak, in: catalog))
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Mock interviews

/// The finished mock interviews, latest first (Home.tsx `MockHistory`): the three kinds the path
/// counts say Passed or Not passed, the rest how the answers went on average, as a band, after the
/// date. Each opens its results. Five, then Show all.
struct MockHistory: View {
    let mocks: [Progress.MockInterview]
    let role: String

    @State private var all = false
    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog

    init(mocks: [Progress.MockInterview], role: String) {
        self.mocks = mocks
        self.role = role
    }

    // Before the first mock it says so, as the web's card does.
    var body: some View {
        if mocks.isEmpty {
            HomeTile("Mock interviews") {
                Text("None yet.").textStyle(.callout).foregroundStyle(.cardBody)
            }
        } else {
            HomeTile("Mock interviews", rows: true) {
                HomeRowGroup {
                    ForEach(all ? mocks : Array(mocks.prefix(HomeRules.SHOWN)), id: \.id) { row($0) }
                }
                if mocks.count > HomeRules.SHOWN {
                    ShowAllButton(all: all, count: mocks.count) { all.toggle() }
                }
            }
        }
    }

    private func row(_ m: Progress.MockInterview) -> some View {
        let result = HomeRules.mockResult(m, role: role, in: catalog)
        let when = HomeRules.mockMeta(m)
        let line = result.map { "\(when) · \($0.text)" } ?? when
        return HomeRow(title: Progress.mockTitle(m), action: {
            router.openAddress("\(Routes.WebPage.mockInterviews.path)/\(m.id)", in: catalog)
        }) {
            Text(verbatim: line)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Progress.mockTitle(m)), \(line)")
        .accessibilityAddTraits(.isButton)
    }
}

/// The web's fire (StreakFlame.tsx): an unlit outline at no run, then a fire that gains a colour
/// every ten days in a row (`Activity.flameStage`, the web's rule). The art is flame-0…flame-11,
/// made from the web's paths by scripts/make-flames.py.
struct StreakFlame: View {
    let run: Int
    var size: CGFloat = 28

    /// activity.ts `flameStage`: 0 with no run, 1 for days 1–9, one more each ten days, 11 at most.
    nonisolated static func stage(_ run: Int) -> Int { run < 1 ? 0 : min(1 + run / 10, 11) }

    var body: some View {
        Image("flame-\(Self.stage(run))")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(.iconFaint)
            .accessibilityHidden(true)
    }
}
