import Foundation
import Testing
@testable import WSPPrep

/// The shell's rules (Platform/AppShell.swift) against src/App.tsx and the web's own values
/// (app-shell.json, written from src/data/curriculum.ts, nav.ts and sessionStatus.ts by
/// Apple/scripts/goldens/app-shell.goldens.ts). App.test.tsx's rendered checks (headings, focus,
/// the URL bar) are DOM-only; what they pin that is logic is here.
struct AppShellTests {
    struct Golden: Decodable {
        struct Topic: Decodable {
            let name: String
            let count: Int
        }
        struct Option: Decodable {
            let id: String
            let label: String
        }
        let topics: [Topic]
        let statuses: [Option]
        let pages: [Option]
    }

    /// "chapter tabs switch the curriculum": every topic tab, in order, with App.tsx's count.
    @Test func topicTabsCountTheWebsSessions() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "app-shell")
        #expect(catalog.chapters.map(\.name) == golden.topics.map(\.name))
        for topic in golden.topics {
            #expect(ShellRules.sessionCount(topic.name, in: catalog) == topic.count, "\(topic.name)")
        }
        #expect(golden.topics.first?.count == 12)
    }

    /// The Status filter's options and the destinations, in the web's order.
    @Test func statusesAndPagesMatchTheWeb() throws {
        let golden = try MetaOrderGoldens.load(Golden.self, "app-shell")
        #expect(SessionStatus.SESSION_STATUSES.map(\.id.rawValue) == golden.statuses.map(\.id))
        #expect(SessionStatus.SESSION_STATUSES.map(\.label) == golden.statuses.map(\.label))
        #expect(Page.allCases.map(\.rawValue) == golden.pages.map(\.id))
        // The app says "Coach" where the web says "AI Coach" (owner, 2026-10-23).
        #expect(Page.allCases.map(\.label) == golden.pages.map { $0.label == "AI Coach" ? "Coach" : $0.label })
    }

    /// /sessions with no topic, or topic=all, opens on Accounting (App.tsx:93-94).
    @Test func libraryOpensOnAccounting() {
        #expect(ShellRules.libraryTopic(nil) == "Accounting")
        #expect(ShellRules.libraryTopic("all") == "Accounting")
        #expect(ShellRules.libraryTopic("Valuation") == "Valuation")
    }

    /// "Status is in the Filters menu": picking Done turns it on, picking it again (or its chip)
    /// turns it off, and another status replaces it.
    @Test func statusFilterToggles() {
        #expect(ShellRules.toggled(nil, "complete") == .complete)
        #expect(ShellRules.toggled(.complete, "complete") == nil)
        #expect(ShellRules.toggled(.complete, "in-progress") == .inProgress)
        #expect(ShellRules.toggled(nil, "unknown") == nil)
    }

    /// openLesson: `from` only when given; opening the session showing remounts it, anything else
    /// leaves the keys alone.
    @Test func openLessonStartsFresh() {
        #expect(ShellRules.lessonRoute("acc-fs-1", from: nil) == .studySession(lesson: "acc-fs-1"))
        #expect(ShellRules.lessonRoute("acc-fs-1", from: "") == .studySession(lesson: "acc-fs-1"))
        #expect(ShellRules.lessonRoute("acc-fs-1", from: "q1") == .studySession(lesson: "acc-fs-1", from: "q1"))

        let route = Route.studySession(lesson: "acc-fs-4")
        let once = ShellRules.reopening(route, top: route, keys: [:])
        #expect(once[route] == 1)
        #expect(ShellRules.reopening(route, top: route, keys: once)[route] == 2)
        #expect(ShellRules.reopening(route, top: .chat, keys: once) == once)
        #expect(ShellRules.reopening(route, top: nil, keys: [:]).isEmpty)
    }

    /// The iPhone tab bar follows the destination; Resume Builder, Networking, Applications and Books
    /// sit under Explore.
    @Test func compactTabs() {
        #expect(ShellRules.tab(page: .progress, search: false, explore: false) == .page(.progress))
        #expect(ShellRules.tab(page: .coach, search: false, explore: false) == .page(.coach))
        #expect(ShellRules.tab(page: .books, search: false, explore: false) == .explore)
        #expect(ShellRules.tab(page: .resume, search: false, explore: false) == .explore)
        #expect(ShellRules.tab(page: .applications, search: false, explore: false) == .explore)
        #expect(ShellRules.tab(page: .questions, search: true, explore: false) == .search)
        #expect(ShellRules.tab(page: .books, search: true, explore: false) == .search)
        #expect(ShellRules.tab(page: .questions, search: false, explore: true) == .explore)
    }

    /// Dismissing search reselects the tab it came from, which shows as it was left (AI Coach
    /// included, not its start); any other tab is a tab tap.
    @Test func closingSearchReturnsToItsTab() {
        #expect(ShellRules.closesSearch(to: .page(.coach), page: .coach, explore: false))
        #expect(ShellRules.closesSearch(to: .explore, page: .resume, explore: false))
        #expect(ShellRules.closesSearch(to: .explore, page: .progress, explore: true))
        #expect(!ShellRules.closesSearch(to: .page(.questions), page: .coach, explore: false))
        #expect(!ShellRules.closesSearch(to: .page(.progress), page: .progress, explore: true))
    }

    /// Explore reopens where the student left it after another tab; its tab again goes to its list.
    @Test func exploreReopensWhereItWasLeft() {
        #expect(ShellRules.exploreTap(selected: .page(.progress), left: .resume, page: .progress) == .reopen(.resume))
        #expect(ShellRules.exploreTap(selected: .search, left: .books, page: .questions) == .reopen(.books))
        #expect(ShellRules.exploreTap(selected: .search, left: .resume, page: .resume) == .show)
        #expect(ShellRules.exploreTap(selected: .page(.coach), left: nil, page: .coach) == .show)
        #expect(ShellRules.exploreTap(selected: .explore, left: .networking, page: .networking) == .list)
        #expect(ShellRules.exploreTap(selected: .explore, left: nil, page: .progress) == .list)
    }

    /// Welcome.tsx: only on a plain landing on Progress, once. Like the web, which reads only the
    /// current address, screens left open in the other destinations don't count.
    @Test func welcomeOnlyOnAPlainLanding() {
        #expect(ShellRules.welcomeDue(seen: false, linked: false, page: .progress, paths: [:]))
        #expect(ShellRules.welcomeDue(seen: false, linked: false, page: .progress, paths: [.questions: []]))
        #expect(ShellRules.welcomeDue(
            seen: false, linked: false, page: .progress,
            paths: [.progress: [], .questions: [.question(number: "ACC-1", list: QuestionView())], .coach: [.chat, .mockHome]]))
        #expect(!ShellRules.welcomeDue(seen: false, linked: false, page: .progress, paths: [:], plan: true))
        #expect(!ShellRules.welcomeDue(seen: true, linked: false, page: .progress, paths: [:]))
        #expect(!ShellRules.welcomeDue(seen: false, linked: true, page: .progress, paths: [:]))
        #expect(!ShellRules.welcomeDue(seen: false, linked: false, page: .questions, paths: [:]))
        #expect(!ShellRules.welcomeDue(seen: false, linked: false, page: .progress, paths: [.progress: [.placementTest()]]))
    }

    /// Welcome.tsx `welcomeDue`: a link to `/` or `/progress` with no query still lands on the
    /// welcome; any other link (a page, a query) goes straight in.
    @Test func plainLandingLinksKeepTheWelcome() {
        #expect(ShellRules.isLanding(DeepLinks.Location("/")))
        #expect(ShellRules.isLanding(DeepLinks.Location("/progress")))
        #expect(ShellRules.isLanding(DeepLinks.Location("/progress?")))
        #expect(!ShellRules.isLanding(DeepLinks.Location("/progress?plan")))
        #expect(!ShellRules.isLanding(DeepLinks.Location("/progress/test")))
        #expect(!ShellRules.isLanding(DeepLinks.Location("/questions")))
    }

    /// The shell hides the iPhone tab bar on focus screens only (the web at 375 px has no menu bar there).
    @Test func focusScreensHideTheTabBar() async throws {
        let catalog = try await ContentStore.shared.content()
        #expect(ShellRules.isFocusScreen(.question(number: "ACC-1", list: QuestionView()), in: catalog))
        #expect(ShellRules.isFocusScreen(.chat, in: catalog))
        #expect(ShellRules.isFocusScreen(.studySession(lesson: "acc-fs-1"), in: catalog))
        #expect(ShellRules.isFocusScreen(.mockSetup(), in: catalog))
        // A mock interview and the placement test hide the bar themselves while they run.
        #expect(!ShellRules.isFocusScreen(.mock(id: "m1"), in: catalog))
        // An unknown session shows the library, which keeps the tab bar.
        #expect(!ShellRules.isFocusScreen(.studySession(lesson: "no-such-session"), in: catalog))
        #expect(!ShellRules.isFocusScreen(.studyLibrary(topic: nil, status: nil, q: ""), in: catalog))
        #expect(!ShellRules.isFocusScreen(.mockHome, in: catalog))
        #expect(!ShellRules.isFocusScreen(.placementTest(), in: catalog))
    }

    /// clamp(28px, 3.5vw, 64px).
    @Test func workspaceGutter() {
        #expect(ShellRules.gutter(width: 375) == 28)
        #expect(abs(ShellRules.gutter(width: 1440) - 50.4) < 0.0001)
        #expect(ShellRules.gutter(width: 2560) == 64)
    }

    @Test func tabBarHidesAfterScrollingDownAndReturnsOnTheWayUp() {
        var bar = (hidden: false, turn: CGFloat(0))
        func scroll(to y: CGFloat) { bar = TabBarScroll.next(hidden: bar.hidden, turn: bar.turn, y: y) }
        scroll(to: 20)
        #expect(!bar.hidden) // near the top
        scroll(to: 100)
        #expect(bar.hidden) // well down
        scroll(to: 90)
        #expect(bar.hidden) // a wobble back up
        scroll(to: 70)
        #expect(!bar.hidden) // 30 pt up from the lowest point
        scroll(to: 85)
        #expect(!bar.hidden) // 15 pt down again isn't enough
        scroll(to: 200)
        #expect(bar.hidden)
        scroll(to: 10)
        #expect(!bar.hidden)
    }
}
