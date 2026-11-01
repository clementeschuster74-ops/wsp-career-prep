import SwiftUI

// Home, the landing page (src/components/home/Home.tsx `Overview`): where the student is on the way
// to ready and what to do next. The placement test (/home/test) and the achievements
// (/home/achievements) are screens of their own, routes the shell pushes; Path (/path) is its own
// place, also pushed from here.
//
// A compact bento (owner, 2026-10-29, "make it bento style", after the redesign's Figma "Redesign ·
// Home"), every piece of the web's Home kept, each tile naming itself inside:
//   Greeting         Large Title, with the interview countdown under it when there is one.
//   Your next step   the hero tile: the step's name, the five stages, the stage's picture, "Start mock".
//   Today            the question of the day and the level, two half tiles (the weekly goal is in the bar).
//   Up next          the plan's other steps (the hero's "Or instead"); the first screen ends here.
//   Pick up where you left off (Quick actions), Upcoming dates, the four counts, Score trend, Weak
//   spots, Mock interviews, By topic, Achievements: full-width tiles.
// Tiles sit 12 pt apart on iPhone, 16 on iPad and Mac. iPhone: one column in that order, 20 pt
// margins. iPad and Mac, where the main column keeps at least 380 pt: it (the hero, Up next, Pick up
// where you left off, the progress tiles, By topic) runs beside a 340 pt rail (This week, Upcoming
// dates, Achievements), at most 1120 wide; narrower (iPad portrait beside the sidebar) and at
// accessibility text sizes, one column. The practice streak is the top bar's flame. The greeting is
// the bar's title on iPad and Mac; on iPhone it heads the page at Large Title and wraps.
//
// The First Screen Rule (DESIGN.md): in each column, the first screen ends at the end of the last
// tile that fits (Up next on a 390 x 844 phone); what follows starts below the screen's edge
// and closes up as the page scrolls (it rises twice as fast until it sits in place), so no empty
// band shows once scrolling starts. Scrolling down also hides the iPhone tab bar
// (`hidesTabBarOnScroll`).
//
// Native touches: bar items with the system's glass, system sheets and popovers, Dynamic Type
// that wraps the chips and the rows.

/// What Home and Path both read: readiness for the role, the path's stages and their
/// checklists, and the stage the student is on.
struct HomeData {
    let progress: Progress.State
    let role: String
    let report: Readiness.Report
    let path: [ReadyPath.Stage]
    let here: ReadyPath.Stage?
    /// The checklists of the stages asked for (Home reads only the one the student is on).
    let items: [ReadyPath.StageId: [ReadyPath.Item]]

    /// `from` is the page the drills return to: Home, or Path.
    init(_ progress: Progress.State, role: String, from: String = ReadyPath.HOME, allStages: Bool = false, in catalog: Catalog) {
        let report = Readiness.readiness(role, progress, in: catalog)
        let path = ReadyPath.stages(report, progress.drills)
        let here = ReadyPath.currentStage(path)
        let wanted = allStages ? ReadyPath.STAGE_IDS : here.map { [$0.id] } ?? []
        let mockStart = Self.mockLinks(role, progress, in: catalog)
        self.progress = progress
        self.role = role
        self.report = report
        self.path = path
        self.here = here
        items = Dictionary(uniqueKeysWithValues: wanted.map {
            ($0, ReadyPath.stageItems($0, report, progress.drills, mockStart: mockStart, home: from, in: catalog))
        })
    }

    /// The items of the stage the student is on.
    var hereItems: [ReadyPath.Item] { here.flatMap { items[$0.id] } ?? [] }

    /// The first unfinished one: what the streak's nudge opens.
    var nextItem: ReadyPath.Item? { hereItems.first { !$0.done } }

    /// The suggested interview of each kind the Mock Interviews stage counts (the Superday first,
    /// for a final round), opened at its setup (Home.tsx `useMockLinks`).
    static func mockLinks(_ role: String, _ progress: Progress.State, in catalog: Catalog) -> [Behavioral.MockKind: String] {
        let lists = Mock.Lists(drills: progress.drills, starred: progress.starred)
        let all = MockSuggestions.suggestionsFor(
            role, { Mock.sourceQuestions($0, role, lists, in: catalog).count }, progress.drills, in: catalog
        )
        let sorted = all.filter { $0.id == "superday" } + all.filter { $0.id != "superday" }
        return Dictionary(uniqueKeysWithValues: Behavioral.MOCKS.compactMap { kind in
            sorted.first {
                Behavioral.mockKindOfSetup(
                    mix: $0.setup.mix.rawValue, topics: $0.setup.topics, difficulty: $0.setup.difficulty.rawValue,
                    length: $0.setup.length.rawValue, format: $0.setup.format != nil
                ) == kind
            }.map { (kind, $0.id) }
        })
    }
}

/// What Home's sections read beyond `HomeData`, worked out with it once per change of progress,
/// role or content, never again while the page measures its layout.
struct HomeTilesData {
    let counts: HomeRules.Counts
    let badges: [Badges.Status]
    let weak: [Focus.WeakConcept]
    let quick: [HomeRules.Quick]
    let others: [HomeRules.Other]
    /// The finished mock interviews, latest first.
    let mocks: [Progress.MockInterview]

    init(_ data: HomeData, in catalog: Catalog) {
        let progress = data.progress
        counts = HomeRules.counts(progress, role: data.role, in: catalog)
        badges = Badges.badgeStatus(progress, data.role, in: catalog)
        weak = Focus.focusAreas(progress.drills, progress.focus, progress.sessions, in: catalog).concepts
        quick = HomeRules.quickActions(progress, role: data.role, in: catalog)
        others = HomeRules.others(data.role, progress, in: catalog)
        mocks = Progress.mocksByDate(progress).filter(\.done)
    }
}

struct HomeView: View {
    @Environment(ProgressStore.self) private var progressStore
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goalsStore
    @Environment(LearnerStore.self) private var learnerStore
    @Environment(Router.self) private var router
    @Environment(\.content) private var content
    @Environment(\.isRegularWidth) private var isRegularWidth

    // Explicit: the environment values are private.
    init() {}

    var body: some View {
        let progress = progressStore.state
        let role = roles.role
        let data = HomeData(progress, role: role, in: content)
        let first = HomeRules.firstName(Student.studentName(learnerStore.learner.name))
        let greeting = HomeRules.greeting(returning: HomeRules.returning(progress), first: first)
        let countdown = HomeRules.countdown(days: goalsStore.goals.interviewDate.map { GoalsStore.daysUntil($0) })
        // The layout's own state lives in HomePage, so measuring it never works the data out again.
        HomePage(
            data: data, tiles: HomeTilesData(data, in: content),
            heading: isRegularWidth ? nil : (greeting, countdown))
            .background(.page)
            // Leaving Home leaves /home?plan on the web: a plan dialog asked for and not shown yet
            // (no plan, or no date) doesn't open later by surprise.
            .onDisappear { router.showsPlan = false }
            .navigationTitle(greeting)
            // Under the greeting, only the interview countdown (owner, 2026-10-23: no role line).
            .navigationSubtitle(isRegularWidth ? countdown ?? "" : "")
            #if os(iOS)
            .toolbarTitleDisplayMode(.inline)
            // iPhone: the page heads itself; the title stays for VoiceOver and back buttons.
            .toolbar(removing: isRegularWidth ? nil : .title)
            #endif
            // The streak; on iPhone the profile's initials follow, a fixed space apart, without
            // glass of their own.
            .toolbar {
                // The weekly goal, then the streak (owner, 2026-11-01: the goal beside the flame).
                ToolbarItem(placement: .primaryAction) {
                    WeeklyGoalBarItem(progress: progress)
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .primaryAction) {
                    StreakBarItem(progress: progress, next: data.nextItem)
                }
                .sharedBackgroundVisibility(.hidden)
                #if os(iOS)
                if !isRegularWidth {
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                    ProfileBarItem()
                }
                #endif
            }
    }
}

/// The tiles in their scroll view, and the layout state the First Screen Rule needs.
private struct HomePage: View {
    let data: HomeData
    let tiles: HomeTilesData
    /// iPhone: the greeting and the countdown, heading the page.
    let heading: (greeting: String, countdown: String?)?

    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The First Screen Rule: the scroll view's visible height and what lies under its bottom edge
    /// (the tab bar, the home indicator), and where each section sits in the page.
    @State private var fold = Fold()
    @State private var frames: [Slot: Span] = [:]
    /// How far the page has scrolled, up to the largest lift (past it nothing here changes).
    @State private var scrolled: CGFloat = 0
    /// How many plan steps Up next shows on iPhone: three, fewer when a long title would push its card
    /// past the tab bar, so the first screen still ends at the end of Up next. `upNextEnd` is where
    /// the card ended with that many rows showing.
    @State private var upNextRows = 3
    @State private var upNextEnd: UpNextEnd?

    private struct UpNextEnd: Equatable {
        var rows: Int
        var maxY: CGFloat
    }

    /// The tiles in reading order. Wide, the hero, Up next, Pick up where you left off, the progress
    /// tiles and By topic make the main column; This week, Upcoming dates and Achievements the rail.
    private enum Slot: Int, CaseIterable {
        case hero, glance, upNext, pickUp, upcoming, progress, topics, achievements
    }

    private struct Span: Equatable {
        var minY: CGFloat
        var maxY: CGFloat
    }

    private struct Fold: Equatable {
        var width: CGFloat = 0
        var visible: CGFloat = 0
        var under: CGFloat = 0
    }

    /// Two columns on a regular width where the main column keeps at least 380 pt beside the 340 pt
    /// rail; one at accessibility text sizes, and before the width is known.
    private var wide: Bool {
        isRegularWidth && !typeSize.isAccessibilitySize && fold.width - 2 * gutter >= 380 + tileGap + 340
    }
    private var gutter: CGFloat { isRegularWidth ? 24 : Space.gutter }
    /// Between tiles, and between the columns.
    private var tileGap: CGFloat { isRegularWidth ? Space.base : Space.snug }

    private func column(_ slot: Slot) -> Int {
        guard wide else { return 0 }
        switch slot {
        case .hero, .upNext, .pickUp, .progress, .topics: return 0
        case .glance, .upcoming, .achievements: return 1
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let heading {
                    VStack(alignment: .leading, spacing: Space.hair) {
                        Text(heading.greeting)
                            .textStyle(.largeTitle)
                            .foregroundStyle(.inkStrong)
                            .accessibilityAddTraits(.isHeader)
                        if let countdown = heading.countdown {
                            Text(countdown).textStyle(.callout).foregroundStyle(.muted)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, Space.base)
                }
                if wide {
                    HStack(alignment: .top, spacing: tileGap) {
                        VStack(alignment: .leading, spacing: 0) {
                            slot(.hero) { hero }
                            if !tiles.others.isEmpty { slot(.upNext) { upNext } }
                            slot(.pickUp) { pickUp }
                            slot(.progress) { progress }
                            slot(.topics) { topics }
                        }
                        .frame(minWidth: 0, maxWidth: .infinity)
                        VStack(alignment: .leading, spacing: 0) {
                            slot(.glance) { glance }
                            slot(.upcoming) { UpcomingSection(progress: data.progress) }
                            slot(.achievements) { AchievementsSection(badges: tiles.badges) }
                        }
                        .frame(width: 340)
                    }
                } else {
                    slot(.hero) { hero }
                    slot(.glance) { glance }
                    if !tiles.others.isEmpty { slot(.upNext) { upNext } }
                    slot(.pickUp) { pickUp }
                    slot(.upcoming) { UpcomingSection(progress: data.progress) }
                    slot(.progress) { progress }
                    slot(.topics) { topics }
                    slot(.achievements) { AchievementsSection(badges: tiles.badges) }
                }
            }
            // Both bounds on each frame: the column takes the width offered (at most 1120) even if
            // a child asks for more, so no child can widen the scroll content past the window.
            .frame(minWidth: 0, maxWidth: 1120, alignment: .leading)
            .padding(.horizontal, gutter)
            .frame(minWidth: 0, maxWidth: .infinity)
            .padding(.top, isRegularWidth ? 8 : 0)
            .coordinateSpace(.named(Self.page))
        }
        .onScrollGeometryChange(for: CGFloat.self) { max(0, $0.contentOffset.y + $0.contentInsets.top) } action: { _, y in
            let next = min(y, maxLift)
            if next != scrolled { scrolled = next }
        }
        .hidesTabBarOnScroll()
        // Laid out inside the safe area: the first screen's height, then what the page runs on under.
        // Measured at the top only: the tab bar hiding as the page scrolls changes what lies under.
        .onGeometryChange(for: Fold.self) {
            Fold(width: $0.size.width, visible: $0.size.height, under: $0.safeAreaInsets.bottom)
        } action: { next in
            if scrolled == 0 || next.width != fold.width { fold = next }
        }
        // A new first screen starts again from three rows.
        .onChange(of: fold) {
            if upNextRows == 3 { fitUpNext() } else { upNextRows = 3 }
        }
    }

    /// Takes a row off Up next when its tile, as just laid out, runs past the first screen's bottom
    /// edge (until one is left), but only when the tiles above it end on the first screen: otherwise
    /// Up next starts below it anyway (large text sizes) and keeps every row. Looks only at the page
    /// at the top, and only ever takes rows off.
    private func fitUpNext() {
        let above = [Slot.hero, .glance].compactMap { frames[$0]?.maxY }.max() ?? 0
        guard !wide, scrolled == 0, fold.visible > 0, upNextRows > 1, above <= fold.visible,
              let end = upNextEnd, end.rows == upNextRows, end.maxY > fold.visible else { return }
        upNextRows -= 1
    }

    private static let page = "home.page"

    private var hero: some View {
        HomeHero(data: data)
    }

    /// The weekly goal and the level, two half tiles.
    private var glance: some View {
        ThisWeekTiles(progress: data.progress, report: data.report, spacing: tileGap)
    }

    private var upNext: some View {
        UpNextSection(data: data, others: tiles.others, limit: wide ? 5 : upNextRows)
    }

    private var pickUp: some View {
        PickUpSection(data: data, quick: tiles.quick, others: tiles.others)
    }

    private var progress: some View {
        YourProgressSection(data: data, counts: tiles.counts, weak: tiles.weak, mocks: tiles.mocks, spacing: tileGap)
    }

    private var topics: some View {
        ByTopic(topics: data.report.card.topics, progress: data.progress)
    }

    // MARK: The First Screen Rule

    /// Where each column's first cut section starts, and how much lower it (and what follows it in
    /// the column) is drawn: down past the screen's bottom edge, so the first screen ends at the
    /// last section that fits. None when the column's first section doesn't fit either (large
    /// text sizes) or nothing is cut.
    private func lift(_ col: Int) -> (from: Slot, by: CGFloat)? {
        guard fold.visible > 0 else { return nil }
        let slots = Slot.allCases.filter { column($0) == col && frames[$0] != nil }
        guard let cut = slots.first(where: { frames[$0]!.maxY > fold.visible }), cut != slots.first,
              let start = frames[cut]?.minY, start < fold.visible + fold.under
        else { return nil }
        return (cut, fold.visible + fold.under - start)
    }

    private var maxLift: CGFloat { max(lift(0)?.by ?? 0, lift(1)?.by ?? 0) }

    /// A section in its column: measured where it sits in the page, then drawn `lift` lower (less
    /// what has been scrolled) when it starts after the first screen. The measured frame includes
    /// that offset, so it is taken back out: `frames` keeps the section's place in the page, which
    /// never moves (measuring the drawn place fed the lift back into itself and never settled).
    private func slot(_ which: Slot, @ViewBuilder content: () -> some View) -> some View {
        let shift = lift(column(which)).flatMap { which.rawValue >= $0.from.rawValue ? $0.by : nil } ?? 0
        let drawn = max(0, shift - scrolled)
        // The rows Up next showed when this was laid out.
        let rows = upNextRows
        return content()
            .onGeometryChange(for: Span.self) {
                let f = $0.frame(in: .named(Self.page))
                return Span(minY: f.minY - drawn, maxY: f.maxY - drawn)
            } action: {
                frames[which] = $0
                if which == .upNext {
                    upNextEnd = UpNextEnd(rows: rows, maxY: $0.maxY)
                    fitUpNext()
                }
            }
            .padding(.bottom, tileGap)
            .offset(y: drawn)
    }
}
