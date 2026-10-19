import SwiftUI

// Home, the landing page (src/components/home/Home.tsx `Overview`), which replaced Progress, the
// Report Card and Focus Areas: where the student is on the way to ready and what to do next, on one
// screen, then what they left unfinished. The placement test (/home/test), Your path (/home/path)
// and the achievements (/home/achievements) are screens of their own, routes the shell pushes.
//
// A bento grid (owner, 2026-10-19), replacing the web's "Z" and its Practice streak card. Tiles are
// cards (Surface, a hairline, 20 pt continuous corners, 16 pt padding) 12 pt apart, 2 columns on
// iPhone and 4 on iPad and Mac, one column at accessibility text sizes. Up next is the hero: full
// width on iPhone; on iPad 2 columns by 2 rows at the left with This week and Your level stacked to
// its right. Then the four counts (2 by 2, or 4 across), the path strip, Achievements, Jump back in,
// Weak spots, Mock interviews, the Score trend and By topic; a tile the web hides (Jump back in with
// nothing to show) is not there and leaves no gap. The practice streak is the top bar's trailing
// flame and run, as Duolingo's: coral once today is practiced, grey otherwise; it opens the web
// card's content in a sheet (iPhone) or popover (iPad). The greeting is the bar's title (large on
// iPhone) with the interview countdown as its subtitle.
//
// iPhone: the role (the web's role picker beside the greeting) is a line above the grid that opens
// the role choice in a sheet; the "…" actions and the profile's initials are bar items. iPad and
// Mac: the role is set in Profile and settings.
//
// Native touches: large title, bar items with the system's glass, system sheets and popovers,
// system meters.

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

    /// The column's own width, as proposed inside the margins and the 1120 cap: what the By topic
    /// table divides. Measured from the proposal, never from the content.
    @State private var column: CGFloat = 0

    // Explicit: the private state would make the memberwise init file-private.
    init() {}

    var body: some View {
        let progress = progressStore.state
        let role = roles.role
        let data = HomeData(progress, role: role, in: content)
        let first = HomeRules.firstName(Student.studentName(learnerStore.learner.name))
        let greeting = HomeRules.greeting(returning: HomeRules.returning(progress), first: first)
        let countdown = HomeRules.countdown(days: goalsStore.goals.interviewDate.map { GoalsStore.daysUntil($0) })
        grid(data)
            .background(.page)
            // Leaving Home leaves /home?plan on the web: a plan dialog asked for and not shown yet
            // (no plan, or no date) doesn't open later by surprise.
            .onDisappear { router.showsPlan = false }
            .navigationTitle(greeting)
            .navigationSubtitle(countdown ?? "")
            #if os(iOS)
            .toolbarTitleDisplayMode(isRegularWidth ? .inline : .large)
            #endif
            // The streak, then the "…" actions; on iPhone the profile's initials follow, a fixed
            // space apart, without glass of their own.
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    StreakBarItem(progress: progress, next: data.nextItem)
                }
                ScreenControls { ProgressMenu() }
                #if os(iOS)
                if !isRegularWidth {
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                    ProfileBarItem()
                }
                #endif
            }
    }

    // MARK: The bento grid

    /// The tiles, in one order for both widths; spans are in columns (2 on iPhone, 4 on iPad).
    private func grid(_ data: HomeData) -> some View {
        let progress = data.progress
        let role = data.role
        let weak = Focus.focusAreas(progress.drills, progress.focus, progress.sessions, in: content).concepts
        let jump = HomeRules.jumpBackIn(progress, role: role, in: content)
        let counts = HomeRules.counts(progress, role: role, in: content)
        let badges = Badges.badgeStatus(progress, role, in: content)
        let stacked = typeSize.isAccessibilitySize
        let wide = isRegularWidth && !stacked
        let margin: CGFloat = isRegularWidth ? 24 : 16
        let upNext = UpNextCard(stage: data.here, items: data.hereItems, progress: progress, role: role)
        let week = ThisWeek(progress: progress)
        let level = LevelCard(report: data.report, path: data.path)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Color.clear
                    .frame(height: 0)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { column = $0 }
                #if os(iOS)
                if !isRegularWidth { RoleLine(level: HomeRules.levelTitle(data.report)) }
                #endif
                HomeGrid(columns: stacked ? 1 : wide ? 4 : 2) {
                    if wide {
                        // The hero 2 by 2, with This week and Your level stacked at its right.
                        HomeGrid(columns: 2) {
                            upNext
                            VStack(spacing: 12) {
                                week
                                level
                            }
                        }
                        .gridSpan(4)
                    } else {
                        // The web's order: Up next, This week, the counts, Your level.
                        upNext.gridSpan(2)
                        week.gridSpan(2)
                    }
                    ForEach(HomeRules.statList(counts), id: \.label) { stat in
                        StatTile(value: stat.value, label: stat.label, to: stat.to).gridSpan(1)
                    }
                    if !wide { level.gridSpan(2) }
                    PathStrip(path: data.path, here: data.here).gridSpan(4)
                    AchievementsCard(badges: badges).gridSpan(2)
                    if !jump.isEmpty { HomeJumpBackIn(items: jump).gridSpan(2) }
                    WeakSpots(weak: weak).gridSpan(2)
                    MockHistory(role: role, progress: progress).gridSpan(2)
                    ScoreTrendView(progress: progress).gridSpan(2)
                    ByTopic(topics: data.report.card.topics, progress: progress, width: column - 32).gridSpan(4)
                }
            }
            .environment(\.bentoTiles, true)
            // Both bounds on each frame: the column takes the width offered (at most 1120) even if
            // a child asks for more, so no child can widen the scroll content past the window.
            .frame(minWidth: 0, maxWidth: 1120, alignment: .leading)
            .padding(.horizontal, margin)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .frame(minWidth: 0, maxWidth: .infinity)
        }
    }
}
