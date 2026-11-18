import SwiftUI

// Home, the landing page (src/components/home/Home.tsx `Overview`): where the student is on the way
// to ready and what to do next. The placement test (/home/test) and the achievements
// (/home/achievements) are screens of their own, routes the shell pushes; Path (/path) is its own
// place, also pushed from here.
//
// A compact bento (owner, 2026-10-29, "make it bento style", after the redesign's Figma "Redesign ·
// Home"), every piece of the web's Home kept, each tile naming itself inside:
//   Greeting         Large Title, with the interview countdown under it when there is one.
//   Your next step   the hero tile: the step's name, the stage's picture, "Start mock".
//   Shortcuts        Ask your coach beside Practice questions, then the level with its bar (the
//                    owner's mockup, 2026-11-01).
//   Up next          one card, the plan's next other step with a picture; the first screen ends here.
//   Pick up where you left off (Quick actions), Upcoming dates, the four counts, Score trend, Weak
//   spots, Mock interviews, By topic, Achievements: full-width tiles.
// Tiles sit 12 pt apart on iPhone, 16 on iPad and Mac. iPhone: one column in that order, 20 pt
// margins. iPad and Mac, where the main column keeps at least 380 pt: it (the hero, Up next, Pick up
// where you left off, the progress tiles, By topic) runs beside a 340 pt rail (the shortcuts and
// the level, Upcoming dates, Achievements), at most 1120 wide; narrower (iPad portrait beside the sidebar) and at
// accessibility text sizes, one column. The practice streak is the top bar's flame. The greeting is
// the bar's title on iPad and Mac; on iPhone it heads the page at Large Title and wraps.
//
// The First Screen Rule (DESIGN.md): in each column, the first screen ends at the end of the last
// tile that fits (Up next on a 390 x 844 phone); what follows starts below the screen's edge
// and closes up as the page scrolls (it rises twice as fast until it sits in place), so no empty
// band shows once scrolling starts. Scrolling down also hides the iPhone tab bar
// (`hidesTabBarOnScroll`).
//
// Native touches: plain bar items (no glass), system sheets and popovers, Dynamic Type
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

    /// `nextItem`'s title alone, for the daily reminder on every save: titles don't need the mock
    /// links, most of the cost.
    static func nextTitle(_ progress: Progress.State, role: String, in catalog: Catalog) -> String? {
        let report = Readiness.readiness(role, progress, in: catalog)
        guard let here = ReadyPath.currentStage(ReadyPath.stages(report, progress.drills)) else { return nil }
        return ReadyPath.stageItems(here.id, report, progress.drills, in: catalog).first { !$0.done }?.title
    }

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
        badges = Badges.badgeStatus(progress, data.role, ready: data.report, in: catalog)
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

    /// Home's data and what it was worked out from. After the first time it's worked out off the main
    /// thread: with every question drilled it took 200 ms (Debug) per saved answer, and Home stays
    /// live under a drill. The page shows the last data until the new one lands.
    @State private var shown: (key: Key, data: HomeData, tiles: HomeTilesData)?

    private struct Key: Equatable, Sendable {
        let state: Progress.State
        let role: String
        let catalog: ObjectIdentifier
    }

    // Explicit: the environment values are private.
    init() {}

    var body: some View {
        let progress = progressStore.state
        let role = roles.role
        let key = Key(state: progress, role: role, catalog: ObjectIdentifier(content))
        let (data, tiles) = shown.map { ($0.data, $0.tiles) } ?? Self.work(progress, role, content)
        let first = HomeRules.firstName(Student.studentName(learnerStore.learner.name))
        let greeting = HomeRules.greeting(returning: HomeRules.returning(progress), first: first)
        let countdown = HomeRules.countdown(days: goalsStore.goals.interviewDate.map { GoalsStore.daysUntil($0) })
        // The layout's own state lives in HomePage, so measuring it never works the data out again.
        HomePage(
            data: data, tiles: tiles,
            heading: isRegularWidth ? nil : (greeting, countdown))
            .task(id: key) {
                guard shown?.key != key else { return }
                let catalog = content
                let fresh = await Task.detached(priority: .userInitiated) { Self.work(progress, role, catalog) }.value
                guard !Task.isCancelled else { return }
                shown = (key, fresh.data, fresh.tiles)
            }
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
                #if os(iOS)
                if !isRegularWidth {
                    ToolbarItem(placement: .topBarLeading) {
                        LevelBarItem(report: data.report)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
                #endif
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

    private nonisolated static func work(_ progress: Progress.State, _ role: String, _ catalog: Catalog) -> (data: HomeData, tiles: HomeTilesData) {
        let data = HomeData(progress, role: role, in: catalog)
        return (data, HomeTilesData(data, in: catalog))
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

    /// The tiles in reading order. Wide, the hero, Up next, Pick up where you left off, the progress
    /// tiles and By topic make the main column; the shortcuts and the level, Upcoming dates and
    /// Achievements the rail.
    private enum Slot: Int, CaseIterable {
        case hero, jump, glance, upNext, pickUp, upcoming, progress, topics, achievements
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
        case .hero, .upNext, .jump, .pickUp, .progress, .topics: return 0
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
                    .padding(.bottom, Space.snug)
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
                    // iPhone (owner, 2026-11-07): the next step, Jump back in under it, the two
                    // shortcuts, then Up next.
                    slot(.hero) { hero }
                    if let jump { slot(.jump) { JumpBackButton(quick: jump) } }
                    slot(.glance) { glance }
                    // Every tile 12 pt apart (owner, 2026-11-08: "make the spacing consistent").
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
    }

    private static let page = "home.page"

    private var hero: some View {
        HomeHero(data: data)
    }

    /// Ask your coach and Practice questions, then the level.
    private var glance: some View {
        HomeShortcuts(report: data.report, spacing: tileGap, showsLevel: isRegularWidth)
    }

    private var upNext: some View {
        UpNextSection(data: data, others: tiles.others)
    }

    /// iPhone: Jump back in as a thick button under Up next (owner, 2026-11-07), ending the first
    /// screen; Pick up then leaves that row out. The wide layout keeps it a row.
    private var jump: HomeRules.Quick? {
        wide ? nil : tiles.quick.first { $0.title == HomeRules.JUMP_BACK }
    }

    private var pickUp: some View {
        PickUpSection(data: data, quick: tiles.quick.filter { $0 != jump }, others: tiles.others)
    }

    private var progress: some View {
        YourProgressSection(data: data, weak: tiles.weak, mocks: tiles.mocks, spacing: tileGap)
    }

    private var topics: some View {
        ByTopic(topics: data.report.card.topics, progress: data.progress)
    }

    // MARK: The First Screen Rule

    /// Where each column's first cut section starts, and how much lower it (and what follows it in
    /// the column) is drawn: down past the screen's bottom edge, so the first screen ends at the
    /// last section that fits. None when the column's first section doesn't fit either (large
    /// text sizes) or nothing is cut. On iPhone the height left over above the fold goes to the
    /// first screen's tiles (`grow`, each one's share), so no empty band sits under them (owner,
    /// 2026-11-17: "too much empty space").
    private func lift(_ col: Int) -> (from: Slot, by: CGFloat, grow: CGFloat)? {
        guard fold.visible > 0 else { return nil }
        let slots = Slot.allCases.filter { column($0) == col && frames[$0] != nil }
        guard let cut = slots.first(where: { frames[$0]!.maxY > fold.visible }), cut != slots.first,
              let start = frames[cut]?.minY, start < fold.visible + fold.under
        else { return nil }
        // Each tile's share is a whole number of points above and below its content, so the height
        // it takes on is exactly what `slot` takes back out of its measured frame; a fraction
        // would round to the pixel and feed the difference back in, and the page never settles.
        let growing = CGFloat(slots.count { $0.rawValue < cut.rawValue && grows($0) })
        let grow = growing > 0 ? 2 * floor((max(0, fold.visible - start) + 0.01) / (2 * growing)) : 0
        return (cut, fold.visible + fold.under - start - growing * grow, grow)
    }

    /// The first screen's tiles that take on its spare height: one card (or one row of cards) each.
    /// iPhone at the usual text sizes only; the wide layout and the stacked one keep their heights.
    private func grows(_ slot: Slot) -> Bool {
        guard !isRegularWidth, !typeSize.isAccessibilitySize else { return false }
        switch slot {
        case .hero, .glance, .upNext: return true
        case .jump, .pickUp, .upcoming, .progress, .topics, .achievements: return false
        }
    }

    private var maxLift: CGFloat { max(lift(0)?.by ?? 0, lift(1)?.by ?? 0) }

    /// A section in its column: measured where it sits in the page, then drawn `lift` lower (less
    /// what has been scrolled) when it starts after the first screen. The measured frame includes
    /// that offset and the height the tiles above it (and itself) took on, so both are taken back
    /// out: `frames` keeps the section's own place in the page, which never moves (measuring the
    /// drawn place fed the lift back into itself and never settled).
    private func slot(_ which: Slot, @ViewBuilder content: () -> some View) -> some View {
        let plan = lift(column(which))
        let lifted = plan.map { which.rawValue >= $0.from.rawValue } ?? false
        let drawn = max(0, (lifted ? plan?.by ?? 0 : 0) - scrolled)
        let share = plan?.grow ?? 0
        let grow = !lifted && grows(which) ? share : 0
        let above = share * CGFloat(Slot.allCases.count {
            column($0) == column(which) && frames[$0] != nil && grows($0)
                && $0.rawValue < min(which.rawValue, plan?.from.rawValue ?? 0)
        })
        return content()
            .environment(\.homeGrow, grow)
            .onGeometryChange(for: Span.self) {
                let f = $0.frame(in: .named(Self.page))
                return Span(minY: f.minY - drawn - above, maxY: f.maxY - drawn - above - grow)
            } action: {
                frames[which] = $0
            }
            .padding(.bottom, tileGap)
            .offset(y: drawn)
    }
}
