import SwiftUI

/// The app's destinations (src/data/nav.ts `PAGES`): the iPhone tabs and the iPad and Mac sidebar.
/// Raw values are the web's page ids. `progress` is Home (the web's `report-card` id, which saved
/// places and links still carry, so it keeps its name and raw value). The web's other pages live inside these: AI Coach holds the
/// start screen, Chat, Study sessions and mock interviews; Questions holds Paper LBO as a tab.
enum Page: String, Codable, Hashable, CaseIterable, Sendable {
    case progress = "report-card"
    /// Path (the web's /path): the five stages as a winding map, a place of its own after Home.
    case path
    case questions = "question-bank"
    case coach = "coaching"
    case resume = "resume-builder"
    case networking
    case applications
    case books
}

/// What the Question Bank list is showing (src/lib/routes.ts `QuestionView`). Topics, tiers,
/// difficulties and the rest use the web's ids, so links and the URL mapping stay the same. A view
/// with nothing set is All questions, as a bare /questions is on the web; every field after
/// `paperLbo` is optional so a place saved before it decodes (nil is off).
struct QuestionView: Codable, Hashable, Sendable {
    /// Legacy: the web has no Your list now (list=yours reads as All questions on Always and Often
    /// asked), so nothing reads this and nothing sets it. Kept so older callers still compile.
    var yours = false
    /// My questions: the student's own, with no topic or filters.
    var mine = false
    /// A topic's name (`Chapter.name`) or "all"; nil when the link doesn't say.
    var topic: String?
    /// How often it's asked for the role; any when empty. Options within a filter add up.
    var tiers: [QuestionMeta.ListTier] = []
    var q = ""
    var difficulties: [Difficulty] = []
    var scores: [QuestionMeta.ScoreBand] = []
    var tags: [QuestionMeta.Tag] = []
    var starred = false
    /// A concept drill: only the questions that test this concept.
    var concept: String?
    var sort: QuestionMeta.SortId = .number
    /// The Sets tab: "" for the list of sets, else the set shown; nil off the Sets tab.
    var set: String?
    /// The Paper LBO tab (the web's /paper-lbo page, the bank's tab in place): true on it.
    var paperLbo: Bool?
    /// The Brain Teasers tab (list=teasers) and where it is.
    var teasers: TeasersView?
    /// All questions also shows the questions never asked for the role (outside=1).
    var outside: Bool?
    /// A sealed drill: the named set (Core, Depth, Starred…) the question page is
    /// limited to, in its frozen order (`Run`). Apart from `set`, the student's own study sets.
    var drillSet: DrillSet?
    /// Where the drill was opened (an app path): Back and Finish return there. Setting it seals
    /// the drill.
    var from: String?
}

/// Where Brain Teasers is: a week of games, or one game on one day (the web's `TeasersView`).
struct TeasersView: Codable, Hashable, Sendable {
    var game: String?
    var day: String?
    var week: String?
}

/// A drill set travels in a saved place as its address value (`core:accounting`).
extension DrillSet: Codable {
    init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let set = DrillSet.parse(raw) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "not a drill set: \(raw)"))
        }
        self = set
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(param)
    }
}

/// Every screen pushed inside a destination. A destination's root screen is not a route.
enum Route: Codable, Hashable, Sendable {
    // Questions
    /// One question, stepping through `list`; `drill` opens it with the drill started.
    case question(number: String, list: QuestionView, drill: Bool = false)
    /// One study set (the web's `?list=set&set=<id>`), pushed from the Sets tab.
    case studySet(id: String)
    // Home
    /// The placement test (/home/test); `new` is the web's `?new`: its start page, even over a
    /// test already taken (Retake the test, Start again). Build it as `.placementTest()`.
    case placementTest(new: Bool = false)
    /// Path (/path) opened from Home: the five stages as a map; `stage` is the web's `#fragment` (a
    /// `ReadyPath.StageId` raw value), the stage to scroll to.
    case yourPath(stage: String? = nil)
    /// Every achievement (/home/achievements).
    case achievements
    // AI Coach
    /// The Chat (the web's /ask), on the conversation the Chat has open.
    case chat
    /// The Study library (the web's /sessions), on a topic tab, with a status filter and search.
    case studyLibrary(topic: String?, status: String?, q: String)
    /// One study session (/sessions/<lesson>): `from` is a question just drilled, `conversation`
    /// reopens a saved one at message `at`, `focus` a concept to start on.
    case studySession(lesson: String, from: String? = nil, conversation: String? = nil, focus: String? = nil, at: Int? = nil)
    /// Mock interview's home (a bare /mock-interviews).
    case mockHome
    /// A new mock's setup; `start` is a suggested interview's id, `list` a fixed list of questions to
    /// ask (the web's /mock-interviews/new?name=…&q=…), which opens on "Ready to begin?".
    case mockSetup(start: String? = nil, list: Mock.List? = nil)
    /// One mock: its run or its results.
    case mock(id: String)

    /// The destination this screen belongs to.
    var page: Page {
        switch self {
        case .question, .studySet: .questions
        case .placementTest, .yourPath, .achievements: .progress
        case .chat, .studyLibrary, .studySession, .mockHome, .mockSetup, .mock: .coach
        }
    }

    /// The AI Coach mode this screen belongs to; nil outside the AI Coach.
    var coachMode: CoachMode? {
        switch self {
        case .chat: .ask
        case .studyLibrary, .studySession: .study
        case .mockHome, .mockSetup, .mock: .mock
        case .question, .studySet, .placementTest, .yourPath, .achievements: nil
        }
    }
}

/// Where the student is in one window: the selected destination and each destination's stack, so
/// each one reopens where it was left (src/lib/lastPlace.ts). One per window, never shared: each
/// window (Mac ⌘N, iPad Stage Manager) navigates on its own. RootView owns it as `@State` and
/// injects it with `.environment(router)` and `.focusedSceneValue(router)`; views read it with
/// `@Environment(Router.self)`, menu commands with `@FocusedValue(Router.self)`.
@MainActor @Observable final class Router {
    var page: Page = .progress {
        didSet {
            // Every navigation sets the destination, the one showing too (`open` of the top
            // screen, `goToStart`, `openLink`, `CoachBridge.openCoach`), so each one counts here.
            navigations &+= 1
            // The plan's dialog belongs to Home: going anywhere else closes it, as leaving
            // /home?plan does on the web.
            if page != .progress, showsPlan { showsPlan = false }
        }
    }
    /// How many times this window has navigated, counted on every assignment of `page`, even to the
    /// destination already showing. The iPhone shell closes Search and More when it changes, as the
    /// web's search dialog always closes and shows its target (App.tsx:173-193), even when the
    /// target is the page already showing. A system Back (the stack's binding) doesn't count.
    private(set) var navigations = 0
    var paths: [Page: [Route]] = [:] {
        // A screen moved on in place only while it is still its destination's top screen.
        didSet {
            let kept = inPlace.filter { paths[$0.key]?.last == $0.value.pushed }
            if kept.count != inPlace.count { inPlace = kept }
        }
    }
    /// The Question Bank's list state; filter changes replace it, they don't push.
    var questionView = QuestionView()
    /// The Applications tracker's program, search and filters (the web's /applications?program=…).
    var applicationsView = ApplicationsLogic.Query()
    /// Counts the links opened (`openLink`), so a screen a link pops can tell that from Back.
    var links = 0
    /// History search (the web's ⌘K dialog) is showing.
    var searching = false
    /// Search fills the iPad and Mac detail column in place of the destination's stack.
    var searchShown = false
    /// The study plan's dialog is open on Home (the web's /home?plan). Links set it
    /// (`openLink`); Home's PlanLine binds its sheet to it.
    var showsPlan = false
    /// A link that opened or reached this window before its shell could show it (the content still
    /// loading, the welcome up). RootView holds it here; AppShell applies it once it shows.
    var pendingLink: DeepLinks.Location?
    /// Top screens that moved on without a push (the question page's Back and Next, the Study
    /// library's filters): what each shows now, for saving the window's place. The stack itself is
    /// left alone, so the screen showing is not rebuilt.
    private(set) var inPlace: [Page: InPlace] = [:]
    /// Bumped when a link names the route a top screen was pushed with after that screen moved on
    /// in place: the screen's identity (`RouteDestination`), so it is rebuilt on its pushed route.
    private(set) var rebuilds: [Route: Int] = [:]

    struct InPlace: Hashable, Sendable {
        /// The route the screen was pushed with, still on the stack.
        var pushed: Route
        /// What the screen shows now.
        var shown: Route
    }

    /// Payloads waiting for the screen they were pushed with (DeepLinks.swift, SH-38): the web's
    /// history-entry `state`. This window's only, memory only, and not observed.
    @ObservationIgnored var entryStates: [Route: any Sendable] = [:]

    /// Shows `route` in its destination, on top of what's there. Already the destination's top
    /// screen as it shows now, it is only selected, as the web's `navigate` does nothing for the
    /// address already showing; a top screen that moved on in place (Next) shows another address.
    func open(_ route: Route) {
        guard shownPaths[route.page]?.last != route else {
            page = route.page
            return
        }
        push(route)
    }

    /// `open` without the check for the screen already showing: `open(_:state:)` uses it, since the
    /// web always navigates when there is state.
    func push(_ route: Route) {
        page = route.page
        // The screen under the new one keeps showing what it moved on to; only top screens are
        // remembered, and an equal route pushed over its own pushed route would inherit the move.
        if inPlace[route.page] != nil { inPlace[route.page] = nil }
        paths[route.page, default: []].append(route)
    }

    /// Selects a destination. Selecting the current one again goes back to its root. The tab bar and
    /// the sidebar use `goToPage(_:)` (LastPlace.swift), which adds the web's sidebar rules.
    func select(_ next: Page) {
        if next == page { paths[next] = [] }
        page = next
    }

    /// Replaces the top screen (the web's `navigate(…, { replace: true })`); nothing changes when it
    /// is already the top screen.
    func replace(with route: Route) {
        guard paths[route.page]?.last != route else {
            page = route.page
            return
        }
        replaceTop(with: route)
    }

    /// `replace(with:)` without that check, for `replace(with:state:)`. Only the top entry changes,
    /// so the screens under it stay as they are; the top screen itself is a new screen. A screen
    /// that moves on by itself and must not be rebuilt uses `replaceInPlace(_:with:)`.
    func replaceTop(with route: Route) {
        page = route.page
        var path = paths[route.page, default: []]
        if path.isEmpty { path.append(route) } else { path[path.count - 1] = route }
        paths[route.page] = path
    }

    /// The web's `navigate(…, { replace: true })` for a screen that moves on by itself (the question
    /// page's Back and Next, the Study library's filters): the window remembers `shown` as that
    /// screen's place, so a relaunch reopens it, without rebuilding the screen. Only while `pushed`
    /// is still the top screen of its destination; `shown` equal to `pushed` forgets the move.
    func replaceInPlace(_ pushed: Route, with shown: Route) {
        guard pushed.page == shown.page, paths[pushed.page]?.last == pushed else { return }
        let next = shown == pushed ? nil : InPlace(pushed: pushed, shown: shown)
        if inPlace[pushed.page] != next { inPlace[pushed.page] = next }
    }

    /// Forgets `page`'s in-place move, as a link that replaces its stack does. When the stack stays
    /// equal (the link names the route the top screen was pushed with), that screen is rebuilt.
    func forgetMove(on page: Page, keeping path: [Route]) {
        guard let move = inPlace[page] else { return }
        inPlace[page] = nil
        if paths[page] == path { rebuilds[move.pushed, default: 0] &+= 1 }
    }

    /// Each destination's stack as it shows now: the in-place moves applied to the top screens.
    var shownPaths: [Page: [Route]] {
        var shown = paths
        for (page, move) in inPlace {
            guard var path = shown[page], path.last == move.pushed else { continue }
            path[path.count - 1] = move.shown
            shown[page] = path
        }
        return shown
    }

    /// Where the AI Coach start screen's remembered place and type are saved.
    private let defaults: UserDefaults

    init(defaults: UserDefaults = StoreFiles.defaults) {
        self.defaults = defaults
    }

    /// The stack a destination's `NavigationStack` shows; the system back button, its swipe and its
    /// long-press list pop it through here.
    func path(for page: Page) -> Binding<[Route]> {
        Binding { self.paths[page, default: []] } set: { next in
            // Only the destination showing can go back. On iPad and the Mac the stack of one being
            // left, for another destination or Search, writes an empty path as it goes, which
            // forgot where that destination was left.
            guard page == self.page, !self.searchShown else { return }
            // A Back onto the AI Coach start screen, from any depth, opens it on the place and type
            // of the screen above it, as the web's Back (`openStart`) does. The AI Coach tab
            // (`goToStart`) and links empty the stack without this binding, so they leave them.
            if page == .coach, next.isEmpty, let mode = self.paths[page]?.first?.coachMode {
                CoachMode.remember(mode, defaults: self.defaults)
            }
            self.paths[page] = next
        }
    }
}

extension EnvironmentValues {
    /// The namespace a destination's stack zooms a pushed question from (plan §2). The shell's
    /// destination root declares it with `@Namespace` and sets it; question rows add
    /// `.matchedTransitionSource(id: number, in:)` and the `.question` destination adds
    /// `.navigationTransition(.zoom(sourceID: number, in:))`, both iOS only. nil where nothing zooms.
    @Entry var questionZoom: Namespace.ID? = nil

    /// Room for lists and detail side by side: iPad at regular width and the Mac. Use this, not
    /// `horizontalSizeClass`, which macOS doesn't have.
    var isRegularWidth: Bool {
        #if os(iOS)
        horizontalSizeClass == .regular
        #else
        true
        #endif
    }
}
