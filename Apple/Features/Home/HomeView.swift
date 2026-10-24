import SwiftUI

// Home, the landing page (src/components/home/Home.tsx `Overview`), which replaced Progress, the
// Report Card and Focus Areas: where the student is on the way to ready and what to do next, on one
// screen, then what they left unfinished. The placement test (/home/test), Your path (/home/path)
// and the achievements (/home/achievements) are screens of their own, routes the shell pushes.
//
// Home v2 (owner, 2026-10-23): a dense bento in the web's colours and shapes (white tiles, 12 pt
// corners, line icons), in the web's order:
//   Today            Up next (a plain tile, "Up next" and its action in Prep Cyan), the week
//                    against the goal with the interview and the week's plan, the four counts.
//   Jump back in     what's unfinished, when there is something.
//   Your path        the road to the interview, the stage the student is on with its checklist
//                    (folds away, remembered).
//   Where you stand  Your level, Weak spots, By topic.
//   Your record      the Score trend, Achievements.
// The First Screen Rule (DESIGN.md): the first screen ends at the end of the last block that fits,
// what follows starting below the screen's edge. That start closes up as the page scrolls (what
// follows rises twice as fast until it sits in place), so no empty band shows once scrolling starts
// (owner, 2026-10-23: "make the page move up when you scroll"); scrolling down also hides the tab
// bar (`hidesTabBarOnScroll`).
// iPhone ("Today", owner, 2026-10-23, chosen on the design canvas): Up next, Your path at a glance
// and the week make the first screen, in the web's cards and colors; then Jump back in, Where you
// stand, and Your record with the counts two by two. One column of tiles, 16 pt margins, 12 pt gaps. iPad and Mac:
// Up next beside the week, the counts four across, Your level beside Weak spots, at most 1120
// wide. At accessibility text sizes everything is one column. The practice streak is the top
// bar's flame and run. The greeting, with the interview countdown under it when there is one, is
// the bar's title on iPad and Mac; on iPhone it heads the page and wraps, since the bar's large
// title shares its row with the flame and initials and a name ran under them.
//
// Native touches: large title, bar items with the system's glass, system sheets and popovers,
// Dynamic Type that stacks the grid.

/// What Home and Your path both read: readiness for the role, the path's stages and their
/// checklists, and the stage the student is on.
struct HomeData {
    let progress: Progress.State
    let role: String
    let report: Readiness.Report
    let path: [ReadyPath.Stage]
    let here: ReadyPath.Stage?
    /// The checklists of the stages asked for (Home reads only the one the student is on).
    let items: [ReadyPath.StageId: [ReadyPath.Item]]

    /// `from` is the page the drills return to: Home, or Your path.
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
    /// for a final round), opened at its setup (Home.tsx:360-380).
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

/// What Home's tiles read beyond `HomeData`, worked out with it once per change of progress, role
/// or content, never again while the page measures its layout.
struct HomeTilesData {
    let jump: [HomeRules.Jump]
    let counts: HomeRules.Counts
    let badges: [Badges.Status]
    let weak: [Focus.WeakConcept]

    init(_ data: HomeData, in catalog: Catalog) {
        let progress = data.progress
        jump = HomeRules.jumpBackIn(progress, role: data.role, in: catalog)
        counts = HomeRules.counts(progress, role: data.role, in: catalog)
        badges = Badges.badgeStatus(progress, data.role, in: catalog)
        weak = Focus.focusAreas(progress.drills, progress.focus, progress.sessions, in: catalog).concepts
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
        // The layout's own state lives in HomePhases, so measuring it never works the data out again.
        HomePhases(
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
                ToolbarItem(placement: .primaryAction) {
                    StreakBarItem(progress: progress, next: data.nextItem)
                }
                #if os(iOS)
                if !isRegularWidth {
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                    ProfileBarItem()
                }
                #endif
            }
    }
}

/// The phases in their scroll view, and the layout state the First Screen Rule needs.
private struct HomePhases: View {
    let data: HomeData
    let tiles: HomeTilesData
    /// iPhone: the greeting and the countdown, heading the page.
    let heading: (greeting: String, countdown: String?)?

    @Environment(GoalsStore.self) private var goalsStore
    @Environment(Router.self) private var router
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The First Screen Rule (DESIGN.md): the scroll view's visible height and what lies under its
    /// bottom edge (the tab bar, the home indicator), and where each block's tiles end in the page,
    /// so the first screen ends at the end of a block.
    @State private var fold = Fold()
    @State private var ends: [Int: CGFloat] = [:]
    /// How far the page has scrolled, up to `lift` (past it nothing here changes).
    @State private var scrolled: CGFloat = 0

    /// The blocks in order: Today (Up next; on iPhone Your path at a glance, then the week), Jump
    /// back in, then the phases (wide only: Your path in full).
    private enum Block: Int, CaseIterable {
        case today, week, jump, path, stand, record
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let heading {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(heading.greeting)
                            .textStyle(.display)
                            .foregroundStyle(.ink)
                            .accessibilityAddTraits(.isHeader)
                        if let countdown = heading.countdown {
                            Text(countdown).textStyle(.label).foregroundStyle(.muted)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, gutter)
                    .padding(.bottom, 16)
                }
                block(.today) { today }
                if !wide {
                    // iPhone (owner, 2026-10-23, "Today"): the week ends the first screen; the
                    // counts move to Your record.
                    block(.week) { ThisWeek(progress: data.progress) }
                    if !tiles.jump.isEmpty {
                        block(.jump) { HomeJumpBackIn(items: tiles.jump) }
                    }
                } else {
                    block(.path, heading: PhaseHeader("Your path") {
                        PhaseLink(title: HomeRules.pathCount(data.path)) { router.open(.yourPath()) }
                    }) {
                        PathTiles(
                            path: data.path, here: data.here, items: data.hereItems,
                            interview: goalsStore.goals.interviewDate.map(GoalsStore.interviewDay)
                        )
                    }
                }
                block(.stand, heading: PhaseHeader("Where you stand")) { stand }
                block(.record, heading: PhaseHeader("Your record")) { record }
            }
            .environment(\.bentoTiles, true)
            .padding(.top, 8)
            .padding(.bottom, 40)
            .coordinateSpace(.named(Self.page))
        }
        .onScrollGeometryChange(for: CGFloat.self) { max(0, $0.contentOffset.y + $0.contentInsets.top) } action: { _, y in
            let next = min(y, lift)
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

    private struct Fold: Equatable {
        var width: CGFloat = 0
        var visible: CGFloat = 0
        var under: CGFloat = 0
    }

    /// Two columns on a regular width; one at accessibility text sizes.
    private var wide: Bool { isRegularWidth && !typeSize.isAccessibilitySize }
    private var gutter: CGFloat { isRegularWidth ? 24 : 16 }

    /// The last block that shows whole on the first screen, before the last block (which needs no
    /// room after it); nil when not even Today fits, as at large text sizes.
    private var lastOnFirstScreen: Block? {
        guard fold.visible > 0 else { return nil }
        let fits = ends.filter { $0.key < Block.record.rawValue && $0.value <= fold.visible }.map(\.key)
        return fits.max().flatMap(Block.init(rawValue:))
    }

    /// How much lower what follows the first screen starts at first: down past the screen's bottom
    /// edge, so the screen ends at the last block that fits, never cut off by the edge or the tab bar.
    private var lift: CGFloat {
        guard let last = lastOnFirstScreen, let end = ends[last.rawValue] else { return 0 }
        return max(0, fold.visible + fold.under - end - Self.gap(last))
    }

    private static func gap(_ block: Block) -> CGFloat { block == .today ? 12 : 28 }

    /// A block: its heading, if it has one, then its tiles in the page's column. A block after the
    /// first screen is drawn `lift` lower, less what has been scrolled: as the page moves up, it
    /// rises into place, closing the gap (drawn lower only, so its place in the page, and what
    /// `ends` measures to decide the first screen, never moves).
    private func block(
        _ which: Block, heading: (some View)? = Optional<EmptyView>.none, @ViewBuilder tiles: () -> some View
    ) -> some View {
        let gap = Self.gap(which)
        let after = lastOnFirstScreen.map { which.rawValue > $0.rawValue } ?? false
        return VStack(alignment: .leading, spacing: 12) {
            if let heading { heading }
            tiles()
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.page)).maxY } action: {
                    ends[which.rawValue] = $0
                }
        }
        // Both bounds on each frame: the column takes the width offered (at most 1120) even if a
        // child asks for more, so no child can widen the scroll content past the window.
        .frame(minWidth: 0, maxWidth: 1120, alignment: .leading)
        .padding(.horizontal, gutter)
        .frame(minWidth: 0, maxWidth: .infinity)
        .padding(.bottom, gap)
        .offset(y: after ? max(0, lift - scrolled) : 0)
    }

    /// iPhone: Up next, then Your path at a glance (the week follows as a block of its own). Wide, a
    /// bento: Up next beside the week, then Jump back in beside the counts two by two (the counts
    /// four across when there is nothing to jump back to), so Your path still fits the first screen.
    @ViewBuilder private var today: some View {
        let progress = data.progress
        let upNext = UpNextCard(stage: data.here, items: data.hereItems, progress: progress, role: data.role)
        let week = ThisWeek(progress: progress)
        VStack(spacing: 12) {
            if wide {
                HomeGrid(columns: 2, spacing: 12) {
                    upNext
                    week
                }
                if tiles.jump.isEmpty {
                    StatisticsCard(counts: tiles.counts, across: 4)
                } else {
                    HomeGrid(columns: 2, spacing: 12) {
                        HomeJumpBackIn(items: tiles.jump)
                        StatisticsCard(counts: tiles.counts, across: 2)
                    }
                }
            } else {
                upNext
                PathGlance(path: data.path, here: data.here)
            }
        }
    }

    @ViewBuilder private var stand: some View {
        let level = LevelCard(report: data.report)
        let weak = WeakSpots(weak: tiles.weak)
        let topics = ByTopic(topics: data.report.card.topics, progress: data.progress)
        if wide {
            VStack(spacing: 12) {
                HomeGrid(columns: 2, spacing: 12) {
                    level
                    weak
                }
                topics
            }
        } else {
            VStack(spacing: 12) {
                level
                weak
                topics
            }
        }
    }

    @ViewBuilder private var record: some View {
        let trend = ScoreTrendView(progress: data.progress)
        let achievements = AchievementsTile(badges: tiles.badges)
        VStack(spacing: 12) {
            if !wide { StatisticsCard(counts: tiles.counts, across: 2) }
            trend
            achievements
        }
    }
}
