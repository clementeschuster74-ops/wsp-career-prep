import SwiftUI

// Home, the landing page (src/components/home/Home.tsx `Overview`), which replaced Progress, the
// Report Card and Focus Areas: where the student is on the way to ready and what to do next, on one
// screen, then what they left unfinished. The placement test (/home/test), Your path (/home/path)
// and the achievements (/home/achievements) are screens of their own, routes the shell pushes.
//
// Home v2 (owner, 2026-10-23): a dense bento in four phases, each a grid of tiles with one job,
// its heading pinned while it scrolls by.
//   Today            Up next (a plain tile, "Up next" and its action in Prep Cyan), the week
//                    against the goal with the interview and the week's plan, Jump back in.
//   Your path        the road to the interview (each stage on one line, ending at the interview's
//                    day), the stage the student is on open with its checklist.
//   Where you stand  Your level, Weak spots, By topic.
//   Your record      Statistics (mock interviews last, with Start one), the Score trend,
//                    Achievements.
// The First Screen Rule (DESIGN.md): the first screen ends at the end of the last phase that fits,
// the next starting below the screen's edge; Statistics close it as one row when they fit there.
// iPhone: one column of tiles, 16 pt margins, 12 pt gaps (the streak stays in the top bar).
// iPad and Mac: Up next beside the week, Your level beside Weak spots, the trend beside the
// counts, at most 1120 wide. At accessibility text sizes everything is one column. A card the web
// hides (Jump back in with nothing to show) is not there and leaves no gap. The practice streak is
// also the top bar's flame and run. The greeting is the bar's title (large on iPhone) with its
// subtitle: the role and the interview countdown on iPhone, the countdown alone on iPad and Mac,
// whose sidebar shows the role.
//
// Native touches: large title, pinned section headers, bar items with the system's glass, system
// sheets and popovers, Dynamic Type that stacks the grid.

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

struct HomeView: View {
    @Environment(ProgressStore.self) private var progressStore
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goalsStore
    @Environment(LearnerStore.self) private var learnerStore
    @Environment(Router.self) private var router
    @Environment(\.content) private var content
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The fade at a pinned heading's foot, grown with the text so a large line still fades out.
    @ScaledMetric(relativeTo: .body) private var fade: CGFloat = 12
    /// The First Screen Rule (DESIGN.md): the scroll view's visible height and what lies under the
    /// bottom edge (the tab bar, the home indicator), and where each phase's tiles end in the page,
    /// so the first screen can end at a phase's end.
    @State private var fold = Fold()
    @State private var ends: [Int: CGFloat] = [:]
    /// The counts' height as a row at the page's width: when they fit under the first screen's last
    /// phase they close the first screen there instead of sitting in Your record.
    @State private var countsHeight: CGFloat = 0

    // Explicit: the environment values are private.
    init() {}

    var body: some View {
        let progress = progressStore.state
        let role = roles.role
        let data = HomeData(progress, role: role, in: content)
        let first = HomeRules.firstName(Student.studentName(learnerStore.learner.name))
        let greeting = HomeRules.greeting(returning: HomeRules.returning(progress), first: first)
        let countdown = HomeRules.countdown(days: goalsStore.goals.interviewDate.map { GoalsStore.daysUntil($0) })
        phases(data)
            .background(.page)
            // Leaving Home leaves /home?plan on the web: a plan dialog asked for and not shown yet
            // (no plan, or no date) doesn't open later by surprise.
            .onDisappear { router.showsPlan = false }
            .navigationTitle(greeting)
            .navigationSubtitle(isRegularWidth ? countdown ?? "" : HomeRules.subtitle(role: role, countdown: countdown))
            #if os(iOS)
            .toolbarTitleDisplayMode(isRegularWidth ? .inline : .large)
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

    // MARK: The phases

    /// Two columns on a regular width; one at accessibility text sizes.
    private var wide: Bool { isRegularWidth && !typeSize.isAccessibilitySize }
    private var gutter: CGFloat { isRegularWidth ? 24 : 16 }

    private func phases(_ data: HomeData) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    phase(today(data), 0, data)
                }
                Section {
                    phase(path(data), 1, data)
                } header: {
                    header(PhaseHeader("Your path") {
                        PhaseLink(title: HomeRules.pathCount(data.path)) { router.open(.yourPath()) }
                    })
                }
                Section {
                    phase(stand(data), 2, data)
                } header: {
                    header(PhaseHeader("Where you stand"))
                }
                Section {
                    phase(record(data), 3, data)
                } header: {
                    header(PhaseHeader("Your record"))
                }
            }
            .environment(\.bentoTiles, true)
            .padding(.top, 8)
            .padding(.bottom, 40)
            .coordinateSpace(.named(Self.page))
        }
        // Laid out inside the safe area: the first screen's height, then what the page runs on under.
        .onGeometryChange(for: Fold.self) {
            Fold(width: $0.size.width, visible: $0.size.height, under: $0.safeAreaInsets.bottom)
        } action: { fold = $0 }
    }

    private static let page = "home.page"

    private struct Fold: Equatable {
        var width: CGFloat = 0
        var visible: CGFloat = 0
        var under: CGFloat = 0
    }

    /// The last phase whose tiles all show on the first screen, before the last phase (which needs
    /// no room after it); nil when not even Today fits, as at large text sizes.
    private var lastOnFirstScreen: Int? {
        guard fold.visible > 0 else { return nil }
        return ends.filter { $0.key < 3 && $0.value <= fold.visible }.map(\.key).max()
    }

    /// Whether the counts fit as a row under the first screen's last phase.
    private var countsUp: Bool {
        guard let last = lastOnFirstScreen, let end = ends[last], countsHeight > 0 else { return false }
        return end + 12 + countsHeight <= fold.visible
    }

    /// A phase's tiles, in the page's column. The last phase that fits on the first screen closes it:
    /// the counts under it when they fit, then the room down past the screen's bottom edge, so the
    /// screen ends at its end and the next phase starts below, not behind the tab bar.
    private func phase(_ tiles: some View, _ index: Int, _ data: HomeData) -> some View {
        let last = index == lastOnFirstScreen
        let counts = last && countsUp
        let room = last
            ? max(0, fold.visible + fold.under - (ends[index] ?? fold.visible) - (counts ? 12 + countsHeight : 0) - 24)
            : 0
        return VStack(alignment: .leading, spacing: 12) {
            tiles
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.page)).maxY } action: {
                    ends[index] = $0
                }
            if counts { countsRow(data) }
        }
        // Both bounds on each frame: the column takes the width offered (at most 1120) even if a
        // child asks for more, so no child can widen the scroll content past the window.
        .frame(minWidth: 0, maxWidth: 1120, alignment: .leading)
        .background(alignment: .top) {
            // The counts measured out of sight at this width, to know whether they fit up here.
            if index == 0 {
                countsRow(data)
                    .fixedSize(horizontal: false, vertical: true)
                    .hidden()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { countsHeight = $0 }
            }
        }
        .padding(.horizontal, gutter)
        .frame(minWidth: 0, maxWidth: .infinity)
        // The room above the next heading, so a pinned heading stays slim.
        .padding(.bottom, 24 + room)
    }

    /// Statistics as one row (two on iPhone): questions drilled and nailed, study sessions, mock
    /// interviews passed.
    private func countsRow(_ data: HomeData) -> some View {
        StatisticsCard(
            counts: HomeRules.counts(data.progress, role: data.role, in: content), progress: data.progress,
            across: wide ? 4 : 2
        )
    }

    /// A phase's heading on the page's colour, so the tiles pass under it once it's pinned; its foot
    /// fades, so a tile going under ends in a fade, never cut mid-line at an edge (DESIGN.md, The
    /// Whole Words Rule).
    private func header(_ heading: some View) -> some View {
        heading
            .frame(minWidth: 0, maxWidth: 1120, alignment: .leading)
            .padding(.horizontal, gutter)
            .padding(.bottom, fade / 2)
            .frame(minWidth: 0, maxWidth: .infinity)
            .background {
                VStack(spacing: 0) {
                    Color.page
                    LinearGradient(colors: [.page, .page.opacity(0)], startPoint: .top, endPoint: .bottom)
                        .frame(height: fade)
                }
            }
    }

    @ViewBuilder private func today(_ data: HomeData) -> some View {
        let progress = data.progress
        let upNext = UpNextCard(stage: data.here, items: data.hereItems, progress: progress, role: data.role)
        let week = ThisWeek(progress: progress)
        let jump = HomeRules.jumpBackIn(progress, role: data.role, in: content)
        if wide && fold.visible > 0 && fold.visible < fold.width && fold.width - 2 * gutter >= 900 && !jump.isEmpty {
            // Landscape: the three side by side, so Today and Your path both fit the first screen
            // (DESIGN.md, The First Screen Rule).
            HomeGrid(columns: 3, spacing: 12) {
                upNext
                week
                jumpBackIn(jump)
            }
        } else if wide {
            // A Z: Up next, then the week beside it; what's unfinished under both.
            VStack(spacing: 12) {
                HomeGrid(columns: 2, spacing: 12) {
                    upNext
                    week
                }
                jumpBackIn(jump)
            }
        } else {
            VStack(spacing: 12) {
                upNext
                week
                jumpBackIn(jump)
            }
        }
    }

    @ViewBuilder private func path(_ data: HomeData) -> some View {
        PathTiles(path: data.path, here: data.here, items: data.hereItems, interview: goalsStore.goals.interviewDate.map(GoalsStore.interviewDay))
    }

    @ViewBuilder private func stand(_ data: HomeData) -> some View {
        let progress = data.progress
        let level = LevelCard(report: data.report)
        let weak = WeakSpots(weak: Focus.focusAreas(progress.drills, progress.focus, progress.sessions, in: content).concepts)
        let topics = ByTopic(topics: data.report.card.topics, progress: progress)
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

    @ViewBuilder private func record(_ data: HomeData) -> some View {
        let progress = data.progress
        let stats = StatisticsCard(counts: HomeRules.counts(progress, role: data.role, in: content), progress: progress)
        let trend = ScoreTrendView(progress: progress)
        let achievements = AchievementsTile(badges: Badges.badgeStatus(progress, data.role, in: content))
        if countsUp {
            // The counts close the first screen instead.
            VStack(spacing: 12) {
                trend
                achievements
            }
        } else if wide {
            HomeGrid(columns: 2, spacing: 12) {
                trend
                VStack(spacing: 12) {
                    stats
                    achievements
                }
            }
        } else {
            VStack(spacing: 12) {
                stats
                trend
                achievements
            }
        }
    }

    /// The web shows Jump back in only with something to jump back to.
    @ViewBuilder private func jumpBackIn(_ items: [HomeRules.Jump]) -> some View {
        if !items.isEmpty { HomeJumpBackIn(items: items) }
    }
}
