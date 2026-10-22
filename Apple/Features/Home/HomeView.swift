import SwiftUI

// Home, the landing page (src/components/home/Home.tsx `Overview`), which replaced Progress, the
// Report Card and Focus Areas: where the student is on the way to ready and what to do next, on one
// screen, then what they left unfinished. The placement test (/home/test), Your path (/home/path)
// and the achievements (/home/achievements) are screens of their own, routes the shell pushes.
//
// Cards (Surface, a hairline, 20 pt continuous corners) in the web's words, laid out to leave no
// space unused (owner, 2026-10-21). iPhone: one column, 16 pt margins and 12 pt gaps: Up next, This
// week, Your level with Your path (one card, the five stages in a row), Statistics (the four counts
// in a row, and the Achievements row), Jump back in, Weak spots, Mock interviews, the Score trend
// and By topic. iPad and Mac: two columns of about 3 to 2 and 16 pt apart, each top-aligned and
// independent: Up next, Your level, the Score trend and By topic at the left; This week, Statistics
// (counts 2 by 2), Jump back in, Weak spots and Mock interviews at the right. At accessibility text
// sizes everything is one column in the iPhone order. A card the web hides (Jump back in with
// nothing to show) is not there and leaves no gap. The practice streak is the top bar's trailing
// flame and run, as Duolingo's: coral once today is practiced, grey otherwise; it opens the web
// card's content in a sheet (iPhone) or popover (iPad). The greeting is the bar's title (large on
// iPhone) with its subtitle: the role and the interview countdown on iPhone, the countdown alone
// on iPad and Mac, whose sidebar shows the role. The role is set in Profile and settings.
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

    // Explicit: the environment values are private.
    init() {}

    var body: some View {
        let progress = progressStore.state
        let role = roles.role
        let data = HomeData(progress, role: role, in: content)
        let first = HomeRules.firstName(Student.studentName(learnerStore.learner.name))
        let greeting = HomeRules.greeting(returning: HomeRules.returning(progress), first: first)
        let countdown = HomeRules.countdown(days: goalsStore.goals.interviewDate.map { GoalsStore.daysUntil($0) })
        cards(data)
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

    // MARK: The cards

    private func cards(_ data: HomeData) -> some View {
        let progress = data.progress
        let role = data.role
        let weak = Focus.focusAreas(progress.drills, progress.focus, progress.sessions, in: content).concepts
        let jump = HomeRules.jumpBackIn(progress, role: role, in: content)
        let wide = isRegularWidth && !typeSize.isAccessibilitySize
        let upNext = UpNextCard(stage: data.here, items: data.hereItems, progress: progress, role: role)
        let week = ThisWeek(progress: progress)
        let level = LevelPathCard(report: data.report, path: data.path, here: data.here)
        let stats = StatisticsCard(
            counts: HomeRules.counts(progress, role: role, in: content),
            badges: Badges.badgeStatus(progress, role, in: content),
            across: wide ? 2 : 4
        )
        let weakSpots = WeakSpots(weak: weak)
        let mocks = MockHistory(role: role, progress: progress)
        let trend = ScoreTrendView(progress: progress)
        let topics = ByTopic(topics: data.report.card.topics, progress: progress)
        return ScrollView {
            Group {
                if wide {
                    // Two independent columns: nothing stretches to its neighbour's height.
                    HomeGrid(columns: 5, spacing: 16, stretch: false) {
                        VStack(spacing: 16) {
                            upNext
                            level
                            trend
                            topics
                        }
                        .gridSpan(3)
                        VStack(spacing: 16) {
                            week
                            stats
                            jumpBackIn(jump)
                            weakSpots
                            mocks
                        }
                        .gridSpan(2)
                    }
                } else {
                    VStack(spacing: 12) {
                        upNext
                        week
                        level
                        stats
                        jumpBackIn(jump)
                        weakSpots
                        mocks
                        trend
                        topics
                    }
                }
            }
            .environment(\.bentoTiles, true)
            // Both bounds on each frame: the column takes the width offered (at most 1120) even if
            // a child asks for more, so no child can widen the scroll content past the window.
            .frame(minWidth: 0, maxWidth: 1120, alignment: .leading)
            .padding(.horizontal, isRegularWidth ? 24 : 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .frame(minWidth: 0, maxWidth: .infinity)
        }
    }

    /// The web shows Jump back in only with something to jump back to.
    @ViewBuilder private func jumpBackIn(_ items: [HomeRules.Jump]) -> some View {
        if !items.isEmpty { HomeJumpBackIn(items: items) }
    }
}
