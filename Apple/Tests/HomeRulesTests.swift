import Foundation
import Testing
@testable import WSPPrep

/// The rules of Home's cards and screens that the page golden can't show: the countdown, the
/// streak's nudge, the Your level copy, the achievements' status and toast, the old addresses that
/// open Home, and the saved places that still decode (Home.test.tsx, Achievements.tsx,
/// BadgeWatcher.tsx, routes.ts `movedHome`).
struct HomeRulesTests {
    // MARK: Greeting and countdown

    @Test func greetingFollowsWhetherThereIsAnyHistory() {
        #expect(HomeRules.greeting(returning: false, first: "John") == "Welcome, John")
        #expect(HomeRules.greeting(returning: true, first: "Mary") == "Welcome back, Mary")
        #expect(HomeRules.firstName("Mary Ann Lee") == "Mary")
        #expect(HomeRules.firstName("Cher") == "Cher")
        #expect(HomeRules.firstName("") == "")
        var p = Progress.State()
        #expect(!HomeRules.returning(p))
        p.mocks["m"] = Progress.MockInterview(
            id: "m", role: "Investment Banking",
            setup: .init(mix: "full", topics: [], source: "list", difficulty: "adaptive", length: "quick"),
            startedAt: 0, updatedAt: 0, done: false, target: "standard", rounds: []
        )
        #expect(HomeRules.returning(p))
    }

    @Test func countdownSaysHowLongIsLeft() {
        #expect(HomeRules.countdown(days: nil) == nil)
        #expect(HomeRules.countdown(days: -1) == nil)
        #expect(HomeRules.countdown(days: 0) == "Interview today")
        #expect(HomeRules.countdown(days: 1) == "Interview tomorrow")
        #expect(HomeRules.countdown(days: 2) == "Interview in 2 days")
        #expect(HomeRules.countdown(days: 30) == "Interview in 30 days")
    }

    // MARK: Practice streak

    @Test func streakCopy() {
        #expect(HomeRules.nudge(current: 0) == "Answer a question to start one")
        #expect(HomeRules.nudge(current: 3) == "Practice today to keep your streak")
        #expect(HomeRules.streakUnit(1) == "day")
        #expect(HomeRules.streakUnit(0) == "days")
        #expect(HomeRules.streakUnit(14) == "days")
        #expect(HomeRules.best(0) == nil)
        #expect(HomeRules.best(14) == "Best: 14")
    }

    /// The flame grows on a log scale: 10 days is its own size, 100 days about double, within 0.85–2.
    @Test func theFlameGrowsTenfoldRunsTwice() {
        #expect(HomeRules.flameScale(10) == 1)
        #expect(abs(HomeRules.flameScale(100) / HomeRules.flameScale(10) - 1.92) < 0.01)
        #expect(HomeRules.flameScale(0) == 0.85)
        #expect(HomeRules.flameScale(5000) == 2)
    }

    /// The bar's flame: coral only once today is practiced; grey while the run is alive but today is
    /// not yet done, and at zero. VoiceOver reads the run and whether today is done.
    @Test func theBarFlameFollowsTheRunAndToday() {
        #expect(HomeRules.flame(current: 12, doneToday: true) == .lit)
        #expect(HomeRules.flame(current: 12, doneToday: false) == .grey)
        #expect(HomeRules.flame(current: 0, doneToday: false) == .grey)
        #expect(HomeRules.flame(current: 0, doneToday: true) == .grey)
        #expect(HomeRules.streakValue(current: 12, doneToday: false) == "12 days in a row, not practiced today")
        #expect(HomeRules.streakValue(current: 1, doneToday: true) == "1 day in a row, practiced today")
        #expect(HomeRules.streakValue(current: 0, doneToday: false) == "0 days in a row, not practiced today")
    }

    @Test func theWeekEndsOnTodayAndNamesEachDay() {
        // Noon UTC, so the local day is the same anywhere from UTC-11 to UTC+11.
        let now = Date(timeIntervalSince1970: 1_792_065_600).timeIntervalSince1970 * 1000
        let today = Activity.dayKey(now)
        let week = HomeRules.week([today], now: now)
        #expect(week.count == 7)
        #expect(week.last?.isToday == true && week.last?.practiced == true)
        #expect(week.last?.label == "Thursday, Oct 15: practiced")
        #expect(week.first?.label == "Friday, Oct 9: missed")
        #expect(week.dropLast().allSatisfy { !$0.isToday })
        #expect(HomeRules.week([], now: now).last?.label == "Thursday, Oct 15: not yet")
        #expect(week.map(\.weekday) == ["F", "S", "S", "M", "T", "W", "T"])
    }

    // MARK: Your level and the path

    @Test func pathCopy() {
        func stage(_ id: ReadyPath.StageId, done: Bool) -> ReadyPath.Stage {
            ReadyPath.Stage(id: id, name: "Core Technicals", about: "", done: done, fill: 0, status: "3 of 58 drilled", have: 3, total: 58, shaky: 0)
        }
        let path = [stage(.story, done: true), stage(.core, done: false)]
        #expect(HomeRules.stagesDone(path) == "1 of 2 stages done.")
        #expect(HomeRules.pathCount(path) == "1 of 2 stages done")
    }

    @Test func theLadderFillsRungByRung() {
        #expect((0..<4).map { HomeRules.ladderFill($0, index: 1, progress: 0.86) } == [100, 86, 0, 0])
        // The rung the student is on shows at least a sliver.
        #expect(HomeRules.ladderFill(0, index: 0, progress: 0) == 4)
    }

    @Test func theLeftLineSaysWhatIsLeft() async throws {
        let catalog = try await ContentStore.shared.content()
        let fresh = Readiness.readiness("Investment Banking", Progress.State(), in: catalog)
        let line = HomeRules.goalLine(fresh.technical)
        #expect(line.hasPrefix("Goal: Managing Director. Left: practice "))
        #expect(line.hasSuffix(" more questions · bring your average close to Nailed It."))
        #expect(HomeRules.levelTitle(fresh) == "Intern")
    }

    // MARK: Counts and rows

    @Test func countsAreWrittenWithGrouping() {
        #expect(HomeRules.count(0) == "0")
        #expect(HomeRules.count(1852) == "1,852")
    }

    @Test func eachCountOpensWhatItCounts() {
        #expect(HomeRules.DRILLED_URL == "/questions?scores=shaky%2Calmost%2Cnailed" || HomeRules.DRILLED_URL.contains("score=shaky%2Calmost%2Cnailed"))
        #expect(HomeRules.NAILED_URL.contains("score=nailed"))
        #expect(!HomeRules.NAILED_URL.contains("list=yours"))
    }

    @Test func showAllLabels() {
        #expect(HomeRules.showAll(false, count: 8) == "Show all 8")
        #expect(HomeRules.showAll(true, count: 8) == "Show fewer")
    }

    // MARK: Achievements

    private func status(_ id: String = "x", earned: Bool, have: Int? = nil, need: Int? = nil, at: Double? = nil) -> Badges.Status {
        Badges.Status(id: id, name: "Badge \(id)", detail: "d", kind: .first, earned: earned, have: have, need: need, at: at)
    }

    @Test func tileStatus() {
        // Noon UTC, Oct 17 2026.
        #expect(HomeRules.badgeStatus(status(earned: true, at: 1_792_238_400_000)) == "Earned Oct 17")
        #expect(HomeRules.badgeStatus(status(earned: true)) == "Earned")
        #expect(HomeRules.badgeStatus(status(earned: false, have: 3, need: 10)) == "3 of 10")
        #expect(HomeRules.badgeStatus(status(earned: false, have: 14, need: 10)) == "10 of 10")
        #expect(HomeRules.badgeStatus(status(earned: false)) == "Not yet")
    }

    @Test func theToastNamesOneAndCountsMany() {
        #expect(HomeRules.toast([status("a", earned: true)]) == "Achievement earned: Badge a")
        #expect(HomeRules.toast([status("a", earned: true), status("b", earned: true)]) == "2 achievements earned")
    }

    @Test func theKindsAreInTheWebsOrder() {
        #expect(HomeRules.KINDS.map(\.title) == ["Firsts", "Readiness", "Categories", "Nailed It", "Learning", "Streaks", "Mock interviews", "Brain Teasers"])
        #expect(Set(HomeRules.KINDS.map(\.kind)) == Set(Badges.Kind.allCases))
    }

    // MARK: Old addresses and saved places

    @Test func oldAddressesOpenHomeKeepingTheRest() {
        #expect(Routes.movedHome("/progress") == "/home")
        #expect(Routes.movedHome("/report-card") == "/home")
        #expect(Routes.movedHome("/focus-areas") == "/home")
        #expect(Routes.movedHome("/progress/test") == "/home/test")
        #expect(Routes.movedHome("/report-card/path") == "/path")
        #expect(Routes.movedHome("/home/path") == "/path")
        // Only whole path segments move; Home's own and other pages' addresses are left.
        #expect(Routes.movedHome("/progressive") == nil)
        #expect(Routes.movedHome("/home/test") == nil)
        #expect(Routes.movedHome("/questions") == nil)
    }

    @Test func homeAddressesLandOnHomeScreens() async throws {
        let catalog = try await ContentStore.shared.content()
        func target(_ href: String) -> Routes.Target { Routes.target(of: DeepLinks.Location(href), in: catalog) }
        #expect(target("/home") == Routes.Target(page: .progress))
        #expect(target("/progress") == Routes.Target(page: .progress))
        #expect(target("/report-card") == Routes.Target(page: .progress))
        #expect(target("/focus-areas") == Routes.Target(page: .progress))
        #expect(target("/home?plan") == Routes.Target(page: .progress, plan: true))
        #expect(target("/progress?plan") == Routes.Target(page: .progress, plan: true))
        #expect(target("/home/test") == Routes.Target(page: .progress, path: [.placementTest()]))
        #expect(target("/progress/test?new") == Routes.Target(page: .progress, path: [.placementTest(new: true)]))
        #expect(target("/home/path") == Routes.Target(page: .path))
        #expect(target("/path") == Routes.Target(page: .path))
        #expect(target("/home/achievements") == Routes.Target(page: .progress, path: [.achievements]))
        #expect(target("/") == Routes.Target(page: .progress))
        #expect(Routes.pageOf("/progress/test") == .reportCard)
        #expect(Routes.TEST_PATH == "/home/test" && Routes.PATH_PATH == "/path" && Routes.ACHIEVEMENTS_PATH == "/home/achievements")
    }

    @Test func theLandingPageIsHomeOrAnOldAddressOfIt() {
        #expect(ShellRules.isLanding(DeepLinks.Location("/")))
        #expect(ShellRules.isLanding(DeepLinks.Location("/home")))
        #expect(ShellRules.isLanding(DeepLinks.Location("/progress")))
        #expect(!ShellRules.isLanding(DeepLinks.Location("/home/path")))
        #expect(!ShellRules.isLanding(DeepLinks.Location("/home?plan")))
    }

    /// A place saved before Home still decodes: Progress was the page `report-card` and its
    /// placement test a route; both land on Home and its test. The new screens round-trip too.
    @MainActor @Test func savedPlacesFromBeforeHomeStillDecode() throws {
        #expect(Page(rawValue: "report-card") == .progress)
        let (defaults, suite) = makeSuite()
        defer { removeSuite(suite) }
        let router = Router(defaults: defaults)
        router.page = .progress
        router.paths[.progress] = [.placementTest(new: true), .yourPath(stage: "core"), .achievements]
        let place = DeepLinks.Place(router)
        let again = try #require(DeepLinks.Place(place.data))
        #expect(again == place)
        #expect(again.paths[.progress]?.first == .placementTest(new: true))
        #expect(DeepLinks.Place(Data("not json".utf8)) == nil)
    }

    @Test func homeIsOnTheTabBarWithTheWebsBlurb() {
        #expect(Page.progress.label == "Home")
        #expect(Page.progress.blurb == "Your path to ready: what to do next, your level and your practice streak.")
        #expect(Route.yourPath().page == .progress && Route.achievements.page == .progress)
    }

    @Test func readableReasonNamesQuestionsByTheirWords() {
        let titles = ["BEH-2": "Tell me about yourself.", "BEH-3": "Why investment banking?"]
        #expect(HomeRules.readable("You answered BEH-2 Shaky 4 days ago.", title: { titles[$0] })
            == "You answered “Tell me about yourself” Shaky 4 days ago.")
        #expect(HomeRules.readable("Then BEH-3.", title: { titles[$0] }) == "Then “Why investment banking?”.")
        #expect(HomeRules.readable("Retry ACC-99 next.", title: { titles[$0] }) == "Retry ACC-99 next.")
        #expect(HomeRules.readable("No numbers here.", title: { titles[$0] }) == "No numbers here.")
    }

    // MARK: By topic

    /// Every topic in the bundled catalog (every role's list is drawn from it) has a glyph of its
    /// own, none shared, and none falls back to the open book.
    @Test func everyTopicHasItsOwnIcon() async throws {
        let catalog = try await ContentStore.shared.content()
        let topics = catalog.chapters.map(\.name)
        #expect(!topics.isEmpty)
        for topic in topics {
            #expect(TopicIcon.byTopic[topic] != nil, "no icon for \(topic)")
        }
        let roleTopics = Set(Curriculum.ROLES.flatMap { Curriculum.technicalChaptersFor($0, in: catalog) })
        #expect(roleTopics.isSubset(of: Set(topics)))
        #expect(Set(TopicIcon.byTopic.values).count == TopicIcon.byTopic.count)
        #expect(!TopicIcon.byTopic.values.contains("book-open"))
        #expect(TopicIcon.name("Accounting") == "lucide.receipt-text")
        #expect(TopicIcon.name("Not a topic") == "lucide.book-open")
    }
}
