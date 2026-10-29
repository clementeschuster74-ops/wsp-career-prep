import SwiftUI

// Home, the landing page (src/components/home/Home.tsx `Overview`): where the student is on the way
// to ready and what to do next. The placement test (/home/test) and the achievements
// (/home/achievements) are screens of their own, routes the shell pushes; Path (/path) is its own
// place, also pushed from here.
//
// The hierarchy (owner, 2026-10-29, "Hero + sections": less bento, hierarchical boxes with some
// bento), every piece of the web's Home kept:
//   Your next step   the hero: the stage track, the step, "Start mock →", then what to do instead.
//   At a glance      the bento: the level beside the weekly goal, then the four counts.
//   Quick actions, Upcoming dates, Achievements, Your progress (Weak spots, Mock interviews, the
//                    Score trend, By topic): titled sections of full-width cards.
// iPhone: one column in that order, 16 pt margins; the first screen holds the hero and the glance
// (a compact weekly goal, fewer hero rows on a short screen, spare height spread into them). iPad
// and Mac: a main column (the hero, Quick actions, Achievements) beside a 340 pt rail (At a
// glance, Upcoming dates), Your progress under both, at most 1120 wide. At accessibility text sizes everything is one column. The practice streak is the top
// bar's flame. The greeting, with the interview countdown under it when there is one, is the bar's
// title on iPad and Mac; on iPhone it heads the page and wraps.
//
// The First Screen Rule (DESIGN.md): in each column, the first screen ends at the end of the last
// section that fits; what follows starts below the screen's edge and closes up as the page
// scrolls (it rises twice as fast until it sits in place), so no empty band shows once scrolling
// starts. Scrolling down also hides the iPhone tab bar (`hidesTabBarOnScroll`).
//
// Native touches: bar items with the system's glass, system sheets and popovers, Dynamic Type
// that stacks the bento.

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

/// The sections in their scroll view, and the layout state the First Screen Rule needs.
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
    /// How far the page can scroll at all. The lift is drawn (an offset), so it adds no height: a
    /// lift larger than this would leave the page's end out of reach.
    @State private var range: CGFloat = 0
    /// iPhone: the hero's rows, three unless fewer let the glance fit the first screen too; and
    /// whether the glance doesn't fit even with none (large text), when it keeps three and the
    /// glance moves on.
    @State private var rows = Self.ROWS
    @State private var gaveUp = false

    private static let ROWS = 3

    /// The sections in reading order. Wide, the hero, Quick actions and Achievements make the main
    /// column, At a glance and Upcoming dates the rail (the web's middle and right columns), and
    /// Your progress runs under both.
    private enum Slot: Int, CaseIterable {
        case hero, glance, quick, upcoming, achievements, progress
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

    /// Two columns on a regular width; one at accessibility text sizes.
    private var wide: Bool { isRegularWidth && !typeSize.isAccessibilitySize }
    private var gutter: CGFloat { isRegularWidth ? 24 : 16 }

    private func column(_ slot: Slot) -> Int {
        guard wide else { return 0 }
        switch slot {
        case .hero, .quick, .achievements, .progress: return 0
        case .glance, .upcoming: return 1
        }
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
                    .padding(.bottom, 16)
                }
                if wide {
                    HStack(alignment: .top, spacing: 24) {
                        VStack(alignment: .leading, spacing: 0) {
                            slot(.hero) { hero }
                            slot(.quick) { QuickActionsSection(data: data, quick: tiles.quick) }
                            slot(.achievements) { AchievementsSection(badges: tiles.badges) }
                        }
                        // Each column at its own height: offered the row's, the tiles grew to fill it.
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minWidth: 0, maxWidth: .infinity)
                        VStack(alignment: .leading, spacing: 0) {
                            slot(.glance) { glance }
                            slot(.upcoming) { UpcomingSection(progress: data.progress) }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: 340)
                    }
                    slot(.progress) { YourProgressSection(data: data, weak: tiles.weak, mocks: tiles.mocks) }
                } else {
                    slot(.hero) { hero }
                    slot(.glance) { glance }
                    slot(.quick) { QuickActionsSection(data: data, quick: tiles.quick) }
                    slot(.upcoming) { UpcomingSection(progress: data.progress) }
                    slot(.achievements) { AchievementsSection(badges: tiles.badges) }
                    slot(.progress) { YourProgressSection(data: data, weak: tiles.weak, mocks: tiles.mocks) }
                }
            }
            // Both bounds on each frame: the column takes the width offered (at most 1120) even if
            // a child asks for more, so no child can widen the scroll content past the window.
            .frame(minWidth: 0, maxWidth: 1120, alignment: .leading)
            .padding(.horizontal, gutter)
            .frame(minWidth: 0, maxWidth: .infinity)
            .padding(.top, 8)
            .padding(.bottom, 40)
            .coordinateSpace(.named(Self.page))
        }
        .onScrollGeometryChange(for: CGFloat.self) { max(0, $0.contentOffset.y + $0.contentInsets.top) } action: { _, y in
            let next = min(y, maxLift)
            if next != scrolled { scrolled = next }
        }
        .onScrollGeometryChange(for: CGFloat.self) {
            max(0, $0.contentSize.height + $0.contentInsets.top + $0.contentInsets.bottom - $0.containerSize.height)
        } action: { _, next in
            range = next
        }
        .hidesTabBarOnScroll()
        // Laid out inside the safe area: the first screen's height, then what the page runs on under.
        // Measured at the top only: the tab bar hiding as the page scrolls changes what lies under.
        .onGeometryChange(for: Fold.self) {
            Fold(width: $0.size.width, visible: $0.size.height, under: $0.safeAreaInsets.bottom)
        } action: { next in
            if scrolled == 0 || next.width != fold.width { fold = next }
        }
        // A new screen or text size: try three rows again.
        .onChange(of: fold) { rows = Self.ROWS; gaveUp = false }
        .onChange(of: typeSize) { rows = Self.ROWS; gaveUp = false }
        // iPhone: one row fewer while the glance runs past the first screen, down to none (the
        // smallest iPhones); if even that's too tall (large text), three rows and the glance moves on.
        .onChange(of: frames) {
            guard !wide, !gaveUp, fold.visible > 0, let g = frames[.glance], g.maxY > fold.visible else { return }
            if shownRows > 0 { rows = shownRows - 1 } else { rows = Self.ROWS; gaveUp = true }
        }
    }

    private static let page = "home.page"

    private var hero: some View {
        HomeHero(data: data, others: tiles.others, limit: wide ? 5 : rows, extra: spread)
    }

    private var shownRows: Int { min(rows, tiles.others.count) }

    /// iPhone: what's left under the glance on the first screen goes to the hero's rows, at most
    /// 12 pt each (the web's rows spread out), so the screen ends at the glance with no gap.
    private var spread: CGFloat {
        guard !wide, !gaveUp, shownRows > 0, fold.visible > 0,
              let g = frames[.glance], g.maxY <= fold.visible else { return 0 }
        return min(fold.visible - g.maxY, CGFloat(shownRows) * 12)
    }

    /// At a glance: on iPhone the level beside the compact weekly goal over the counts in a row; in
    /// the rail the level, the counts two by two, then the weekly goal.
    @ViewBuilder private var glance: some View {
        let level = LevelTile(report: data.report)
        let goal = WeeklyGoalTile(progress: data.progress, compact: !wide && !typeSize.isAccessibilitySize)
        VStack(spacing: 12) {
            if wide {
                level
                CountsGrid(counts: tiles.counts, across: 2)
                goal
            } else {
                HomeGrid(columns: typeSize.isAccessibilitySize ? 1 : 2, spacing: 12) {
                    level
                    goal
                }
                CountsGrid(counts: tiles.counts)
            }
        }
    }

    // MARK: The First Screen Rule

    /// Where each column's first cut section starts, and how much lower it (and what follows it in
    /// the column) is drawn: down past the screen's bottom edge, so the first screen ends at the
    /// last section that fits. None when the column's first section doesn't fit either (large
    /// text sizes), nothing is cut, or the page is too short to scroll the lift away.
    private func lift(_ col: Int) -> (from: Slot, by: CGFloat)? {
        guard fold.visible > 0 else { return nil }
        let slots = Slot.allCases.filter { column($0) == col && frames[$0] != nil }
        guard let cut = slots.first(where: { placed($0)!.maxY > fold.visible }), cut != slots.first,
              let start = placed(cut)?.minY, start < fold.visible + fold.under
        else { return nil }
        let by = fold.visible + fold.under - start
        // Only as far as the page scrolls, or what follows could never be scrolled fully into view.
        return by <= range ? (cut, by) : nil
    }

    private var maxLift: CGFloat { max(lift(0)?.by ?? 0, lift(1)?.by ?? 0) }

    /// Where a section sits with the spread rows above it (`frames` is kept without them).
    private func placed(_ which: Slot) -> Span? {
        frames[which].map { Span(minY: $0.minY + (which == .hero ? 0 : spread), maxY: $0.maxY + spread) }
    }

    /// A section in its column: measured where it sits in the page, then drawn `lift` lower (less
    /// what has been scrolled) when it starts after the first screen. The measured frame includes
    /// that offset, so it is taken back out: `frames` keeps the section's place in the page, which
    /// never moves (measuring the drawn place fed the lift back into itself and never settled). The
    /// spread rows come out too, so the spread, worked out from `frames`, can't feed itself either.
    private func slot(_ which: Slot, @ViewBuilder content: () -> some View) -> some View {
        let shift = lift(column(which)).flatMap { which.rawValue >= $0.from.rawValue ? $0.by : nil } ?? 0
        let drawn = max(0, shift - scrolled)
        let above = which == .hero ? 0 : spread
        let within = spread
        return content()
            .onGeometryChange(for: Span.self) {
                let f = $0.frame(in: .named(Self.page))
                return Span(minY: f.minY - drawn - above, maxY: f.maxY - drawn - within)
            } action: {
                frames[which] = $0
            }
            .padding(.bottom, which == .hero && !wide ? 16 : 28)
            .offset(y: drawn)
    }
}
