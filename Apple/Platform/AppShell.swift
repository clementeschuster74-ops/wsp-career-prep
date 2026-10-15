import SwiftUI

// src/App.tsx: the shell around every page. One navigation and one workspace; the workspace shows
// the selected destination's root screen with the screens pushed over it (Router keeps each
// destination's stack, so every section reopens where it was left, SH-05; AI Coach always opens on
// its start screen, SH-06). A new destination fades in once; filters, searches, tabs and steps
// inside a page don't, and nothing fades under Reduce Motion (SH-01). New conversation opens the
// AI Coach start fresh, its composer focused (SH-13; Menu > New conversation, ⇧⌘O, publishes it
// with `.focusedSceneValue`). Links open the way the web reads its address (Routes, SH-36, SH-39,
// SH-40): RootView's `onOpenURL` holds one on the router (`pendingLink`) and the shell applies it
// once it shows; the welcome shows over a plain launch (W-01, main.tsx's `<Welcome>` wrapper), and
// a link that comes while it is up waits until the student enters. Paper LBO is the Question
// Bank's tab (`QuestionBankView(paperLbo:)`), pushed as the /paper-lbo link opens it. The Study library (the web's /sessions, App.tsx:299-388) is drawn here
// too, as on the web: "Study sessions" (the bar title), the role, the overview, then All sessions
// with its search, topic tabs with counts and Status filter (S-01, S-09, S-10, S-11).
//
// iPad and Mac (regular width, the web at Laptop L): Apple's sidebar (owner, 2026-10-15), a
// `NavigationSplitView` with Platform/Sidebar.swift in its sidebar column and the destination
// showing, or Search, in its detail column (`RegularShell`). The sidebar's selection is
// `router.page` (or Search); choosing a row goes through `Router.goToPage`. Search is a sidebar row
// in place of the web's palette: the detail column shows Search (Features/Search) with the system
// search field in the toolbar, focused as it opens; ⌘K, Home's "See all" and the sidebar row open
// it, and any navigation closes it (`Router.navigations`). On iPad every destination opened so far
// stays alive while hidden, so a mock, the Resume/Networking editor and the Chat keep their state
// and an unfinished setup keeps its draft (SH-33, M-09); a hidden one is inert (no hits, no
// shortcuts, hidden from VoiceOver). On the Mac only the destination showing is built
// (`mountedPages`), so its title and toolbar are the window's ("Search" while Search shows); that
// state is kept outside it. Every kept page's frame takes the detail column's size whatever the
// page asks for, so a hidden page wider than the window can't widen the one showing. The sidebar's
// shown or hidden state is the window's (`SceneStorage`), starts shown, and shows again when the
// window comes back to regular width (SH-18); the system's sidebar button, the iPad edge swipe and
// View › Hide Sidebar ⌃⌘S toggle it.
// Every width: the web's in-page breadcrumb on AI Coach pages, its back box and its crumb links,
// are the system navigation bar (`coachBreadcrumb`, Breadcrumb.swift): the system back button with
// its long-press history and edge swipe at every depth (Apple's guidelines), and the page's name as
// the bar title. The Study library's "Study sessions" heading is its bar title. No page carries the
// role ("Preparing for"): it is set in Profile and settings (clemente, 2026-10-15).
//
// iPhone (compact width), against the web at 375 px: what moved and why.
// - The web's 52 px top bar and its full-screen Menu become the system bottom tab bar (owner,
//   2026-10-15; clemente's mockup): Home, Questions, AI Coach, Explore, then Search at the
//   trailing end. The destinations are one tap away instead of two (Menu, then the item) and
//   always visible.
// - The menu's Search row and its Pinned and History lists (three rows each, only when not empty)
//   are the Search tab (`Tab(role: .search)`: SearchView in its own NavigationStack, with
//   Sidebar.swift's ChatHistorySections), where the search that finds the rest already is. Its
//   field is the tab view's (`searchable` with `.searchTabSelection`, Apple's recipe): selecting
//   the tab, or ⌘K on a hardware keyboard, opens it focused, and dismissing it returns to the tab
//   it came from as it was, as the web's palette closes. A result opens in its own tab (the
//   selection follows `router.page`; any navigation, `Router.navigations`, closes Search and
//   Explore).
// - The top bar's New conversation (shown on AI Coach pages) is a toolbar button in the navigation
//   bar of every AI Coach screen: the start screen's, and `coachBreadcrumb`'s on the others except
//   the Chat, whose New chat is its one pencil (spec, Chat bars).
// - The menu's Resume Builder, Networking and Books rows are the Explore tab (`ExploreView`,
//   clemente's mockup, 2026-10-15), a grouped list: "Career tools" (Resume Builder and Networking
//   with the web's blurbs) and "Learning resources" (Books). Its profile footer is the initials at
//   the trailing edge of every tab root's bar, opening Profile and settings in a sheet
//   (`ProfileButton`, clemente, 05:44Z), which also holds the gateway's settings. A link to one of
//   the three selects Explore with that page pushed over the list, so Back returns to Explore; the
//   editor moving between Resume Builder and Networking swaps that page in place, without leaving
//   Explore. Explore reopens on the page left open there after another tab; tapping its tab while
//   it shows returns to its list.
// - The Progress "…" menu is the Progress bar's item. The Demo flask is deferred (owner sign-off on
//   demo data).
// - Progress is Home (clemente's mockup, owner question H1), with the large title "Home": no
//   wordmark in its bar, since Apple's guidelines say not to title a screen with the app's name.
// - Focus screens (the question page, the Chat, a study session, mock setup and a mock interview)
//   hide the tab bar, as the web at 375 px shows no menu bar there; their own bottom bar is the
//   only one.
// Native touches: the tab bar minimizes while scrolling down (iOS 26) and comes back scrolling up;
// the Search tab's field sits in the bottom glass bar, focused as the tab opens.

/// The navigation shell: the iPhone tab bar, or the iPad and Mac sidebar beside the workspace.
struct AppShell: View {
    @Environment(Router.self) private var router
    @Environment(\.content) private var content
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The iPad and Mac sidebar shown (true) or hidden, per window; it starts shown, as Apple's
    /// guidelines ask (SH-08, SH-18).
    @SceneStorage("sidebarShown") private var sidebarShown = true
    /// Remounts the AI Coach start screen: New conversation clears what was typed there (SH-13).
    @State private var startKey = 0
    /// The start screen remounted by New conversation takes the composer's focus as it appears;
    /// cleared once it leaves, so coming back later doesn't raise the keyboard.
    @State private var focusKey: Int?
    /// Remounts a study session opened again while it is the screen showing (App.tsx `sessionKey`).
    @State private var sessionKeys: [Route: Int] = [:]
    /// Destinations opened in this window; they stay alive while hidden (SH-33).
    @State private var visited: Set<Page> = []
    @State private var width: CGFloat = 0
    /// The welcome over the app: nil until this window's first place is known.
    @State private var welcome: Bool?

    var body: some View {
        ZStack {
            SwiftUI.Group {
                if isRegularWidth {
                    RegularShell(
                        stack: { AnyView(stack($0)) },
                        pages: mountedPages,
                        sidebarShown: $sidebarShown,
                        newConversation: newConversation,
                        openLesson: { openLesson($0) }
                    )
                } else {
                    CompactShell(
                        stack: { AnyView(stack($0)) },
                        root: { AnyView(root($0)) },
                        newConversation: newConversation,
                        openLesson: { openLesson($0) }
                    )
                }
            }
            // Behind the welcome the app is inert: no VoiceOver, no clicks, no keyboard shortcuts.
            .accessibilityHidden(welcome != false)
            .disabled(welcome != false)
            .environment(\.shellRevealed, welcome == false)

            if welcome == nil {
                // One frame while restoration and an opening link settle the first place.
                Color(Token.page).ignoresSafeArea()
            } else if welcome == true {
                WelcomeView(onEnter: enterApp)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: router.page, initial: true) { _, page in visited.insert(page) }
        .onChange(of: isRegularWidth) { _, regular in
            if regular { sidebarShown = true }
        }
        // A link while the app shows opens at once; one while the welcome is up waits for Enter.
        .onChange(of: router.pendingLink) {
            if welcome == false { applyPendingLink() }
        }
        .task {
            // Let RootView's restoration settle the first place.
            await Task.yield()
            guard welcome == nil else { return }
            // A link that opened the window skips the welcome, unless it is a plain / or /progress.
            let linked = router.pendingLink.map { !ShellRules.isLanding($0) } ?? false
            let due = ShellRules.welcomeDue(
                seen: WelcomeGate.shown, linked: linked, page: router.page, paths: router.paths,
                plan: router.showsPlan)
            if !due { applyPendingLink() }
            welcome = due
        }
        // Menu > New conversation (⇧⌘O) and ⌘K act on the app, not on the welcome over it (on the
        // web the app, and its ⌘K, isn't there until the student enters).
        .focusedSceneValue(\.newConversation, newConversationCommand)
        .onChange(of: router.searching) { _, on in
            if on, welcome != false { router.searching = false }
        }
        .animation(reduceMotion ? nil : Motion.reveal, value: welcome)
    }

    // MARK: iPad and Mac

    /// The destinations whose stacks are built. iPad: every one opened so far, kept alive while
    /// hidden (SH-33). Mac: only the one showing, since every mounted stack's navigation title and
    /// toolbar reach the window (the first one's title won, "Progress" everywhere). What survives
    /// there is kept outside the views: each stack's path as it shows (Router, `goToPage`), drafts
    /// (DraftStore), the Resume and Networking editor (ResumeEditor), mocks (MockRetention).
    private var mountedPages: [Page] {
        Router.rebuildsHiddenPages
            ? [router.page] : Page.allCases.filter { visited.contains($0) || $0 == router.page }
    }

    // MARK: Destinations

    /// A destination's stack: its root screen and every screen pushed over it.
    private func stack(_ page: Page) -> some View {
        DestinationStack(
            page: page,
            gutter: ShellRules.gutter(width: width),
            sessionKeys: sessionKeys,
            openLesson: { openLesson($0, from: $1) }
        ) {
            root(page)
        }
    }

    /// Each destination's root screen (App.tsx:232-298).
    @ViewBuilder private func root(_ page: Page) -> some View {
        switch page {
        case .progress: ReportCardView(onOpenLesson: { openLesson($0) })
        case .questions: QuestionBankView()
        case .coach:
            let key = startKey
            CoachStartView(onOpenLesson: { openLesson($0) }, focusComposer: focusKey == key)
                .id(key)
                .onDisappear { if focusKey == key { focusKey = nil } }
        case .resume: ResumeBuilderView(view: .resume)
        case .networking: ResumeBuilderView(view: .networking)
        case .books: PlaceholderPage(page: .books, message: "No books loaded")
        }
    }

    // MARK: Actions

    /// App.tsx `openLesson`: a study session, fresh; `from` is a question just drilled.
    private func openLesson(_ id: String, from: String? = nil) {
        let route = ShellRules.lessonRoute(id, from: from)
        sessionKeys = ShellRules.reopening(route, top: router.paths[.coach]?.last, keys: sessionKeys)
        router.open(route)
    }

    /// App.tsx `newConversation`: the AI Coach start on its last tab, remounted so an unsent
    /// message there is cleared (nothing saved is touched), with its composer focused.
    private func newConversation() {
        CoachMode.goToStart(router)
        startKey += 1
        focusKey = startKey
    }

    private func enterApp() {
        WelcomeGate.shown = true
        welcome = false
        applyPendingLink()
    }

    /// New conversation for the menu command, once the app shows.
    private var newConversationCommand: (@MainActor () -> Void)? {
        welcome == false ? newConversation : nil
    }

    /// Opens the link RootView held, once.
    private func applyPendingLink() {
        guard let link = router.pendingLink else { return }
        router.pendingLink = nil
        router.openLink(link, in: content)
    }
}

// MARK: - Rules

/// The shell's decisions as plain values, so they can be tested (AppShellTests).
enum ShellRules {
    /// The iPhone tab bar's tabs.
    enum CompactTab: Hashable, Sendable {
        case page(Page), search, explore
    }

    /// The Study library's search, topic and Status filter: what the web keeps in its address.
    struct LibraryPlace: Equatable {
        let topic: String
        let status: SessionStatus.LessonStatus?
        let q: String
    }

    /// The selected tab: Search or Explore while chosen, Explore for a destination under it, else
    /// the destination's own tab.
    static func tab(page: Page, search: Bool, explore: Bool) -> CompactTab {
        if search { return .search }
        if explore || !page.isTab { return .explore }
        return .page(page)
    }

    /// Leaving Search for `next` is closing it: the tab it was opened from, which the system
    /// reselects when search is dismissed (`.searchTabSelection`). That tab shows as it was left,
    /// as the web's palette closes back where the student was.
    static func closesSearch(to next: CompactTab, page: Page, explore: Bool) -> Bool {
        next == tab(page: page, search: false, explore: explore)
    }

    /// Tapping the Explore tab (SH-05): back to its list while Explore shows; else the page left
    /// open under Explore, reopened; else Explore as it was.
    enum ExploreTap: Equatable {
        case list, reopen(Page), show
    }

    static func exploreTap(selected: CompactTab, left: Page?, page: Page) -> ExploreTap {
        if selected == .explore { return .list }
        if let left, left != page { return .reopen(left) }
        return .show
    }

    /// The library's topic (App.tsx:93-94): the link's, or Accounting for none or "all".
    static func libraryTopic(_ topic: String?) -> String {
        guard let topic, topic != "all" else { return "Accounting" }
        return topic
    }

    /// How many sessions a topic has: its tab's count (App.tsx:339).
    static func sessionCount(_ topic: String, in catalog: Catalog) -> Int {
        Curriculum.sections(topic, in: catalog).reduce(0) { $0 + $1.lessons.count }
    }

    /// The Status filter after picking `id`: off when it was the one on (App.tsx:368).
    static func toggled(_ status: SessionStatus.LessonStatus?, _ id: String) -> SessionStatus.LessonStatus? {
        status?.rawValue == id ? nil : SessionStatus.LessonStatus(rawValue: id)
    }

    /// The study session `openLesson` opens: an empty `from` is none, as the web's `from ? … : ''`.
    static func lessonRoute(_ id: String, from: String?) -> Route {
        .studySession(lesson: id, from: from?.isEmpty == false ? from : nil)
    }

    /// Opening the session already showing remounts it (a fresh start); any other opening pushes a
    /// new screen, which starts fresh anyway.
    static func reopening(_ route: Route, top: Route?, keys: [Route: Int]) -> [Route: Int] {
        guard top == route else { return keys }
        var next = keys
        next[route, default: 0] += 1
        return next
    }

    /// Welcome.tsx `welcomeDue`, natively: once per launch, only when the window opens on Progress's
    /// own page (the web's `/progress` with no query: nothing pushed on Progress, no plan) and no
    /// link (a deep link, a link with a query or a restored place mid-task goes straight in). Like
    /// the web, which reads only the current address, the other destinations' stacks don't count.
    static func welcomeDue(
        seen: Bool, linked: Bool, page: Page, paths: [Page: [Route]], plan: Bool = false
    ) -> Bool {
        !seen && !linked && page == .progress && paths[.progress, default: []].isEmpty && !plan
    }

    /// A link the welcome still shows over (Welcome.tsx: `/` or `/progress` with no query).
    static func isLanding(_ link: DeepLinks.Location) -> Bool {
        (link.path == "/" || link.path == Routes.WebPage.reportCard.path) && link.params.isEmpty
    }

    /// The screens that hide the iPhone tab bar: the question page, the Chat, a study session (an
    /// unknown one shows the library, which keeps it), mock setup and a mock interview.
    static func isFocusScreen(_ route: Route, in catalog: Catalog) -> Bool {
        switch route {
        case .question, .chat, .mockSetup, .mock: true
        case .studySession(let lesson, _, _, _, _): Sessions.findLesson(lesson, in: catalog) != nil
        case .paperLbo, .placementTest, .studyLibrary, .mockHome: false
        }
    }

    /// The workspace's side gutter, `clamp(28px, 3.5vw, 64px)` (index.css:183-186).
    static func gutter(width: CGFloat) -> CGFloat {
        min(64, max(28, width * 0.035))
    }
}

/// The welcome shows once per launch (the web's once per tab, `sessionStorage`).
@MainActor private enum WelcomeGate {
    static var shown = false
}

// MARK: - A destination's stack

/// One destination's `NavigationStack` with the shared `navigationDestination` for every route, and
/// the namespace its question rows zoom from (iOS).
private struct DestinationStack<Root: View>: View {
    let page: Page
    let gutter: CGFloat
    let sessionKeys: [Route: Int]
    let openLesson: (String, String?) -> Void
    @ViewBuilder let root: Root

    @Environment(Router.self) private var router
    @Namespace private var zoom

    var body: some View {
        NavigationStack(path: router.path(for: page)) {
            root
                .scrollsToTop(page)
                .navigationDestination(for: Route.self) { route in
                    RouteDestination(
                        route: route,
                        zoom: zoom,
                        sessionKey: sessionKeys[route] ?? 0,
                        gutter: gutter,
                        openLesson: openLesson
                    )
                }
        }
        #if os(iOS)
        .environment(\.questionZoom, zoom)
        #endif
    }
}

/// The screen for each `Route` (App.tsx:226-291, 299-389).
private struct RouteDestination: View {
    let route: Route
    let zoom: Namespace.ID
    let sessionKey: Int
    let gutter: CGFloat
    let openLesson: (String, String?) -> Void

    @Environment(\.content) private var content

    var body: some View {
        screen
            #if os(iOS)
            // Focus screens hide the iPhone tab bar (no bar at regular width anyway).
            .toolbarVisibility(ShellRules.isFocusScreen(route, in: content) ? .hidden : .automatic, for: .tabBar)
            #endif
    }

    @ViewBuilder private var screen: some View {
        switch route {
        case .question(let number, let list, let drill):
            // `drill` is the web's ?drill=1: the question opens with its drill started.
            QuestionDetailView(number: number, list: list, drill: drill)
                #if os(iOS)
                .navigationTransition(.zoom(sourceID: number, in: zoom))
                #endif
        case .paperLbo:
            // The Question Bank on its Paper LBO tab (App.tsx: /paper-lbo is the bank's tab).
            QuestionBankView(paperLbo: true)
        case .placementTest(let new):
            PlacementTestView(new: new)
        case .chat:
            // The web's Ask breadcrumb is the Chat's navigation bar (SH-44, `.ask-crumb`).
            ChatView()
        case .studyLibrary(let topic, let status, let q):
            StudyLibraryView(route: route, topic: topic, status: status, q: q, gutter: gutter) { openLesson($0, nil) }
        case .studySession(let lesson, let from, let conversation, let focus, let at):
            if Sessions.findLesson(lesson, in: content) != nil {
                SessionView(
                    session: .lesson(lessonId: lesson),
                    focus: focus, from: from, conversation: conversation, at: at
                )
                .id(sessionKey)
            } else {
                // An unknown session shows the library (SH-39).
                StudyLibraryView(route: route, topic: nil, status: nil, q: "", gutter: gutter) { openLesson($0, nil) }
            }
        case .mockHome:
            MockHomeView()
        case .mockSetup, .mock:
            MockInterviewsView(route: route)
        }
    }
}

// MARK: - iPad and Mac

/// The iPad and Mac shell: Apple's sidebar beside the detail column, which shows the destination
/// (with every stack opened so far kept on iPad) or Search (header comment).
private struct RegularShell: View {
    let stack: (Page) -> AnyView
    /// The destinations whose stacks are built (`AppShell.mountedPages`).
    let pages: [Page]
    @Binding var sidebarShown: Bool
    let newConversation: () -> Void
    /// The shell's `openLesson`, so a session opened from the sidebar or Search starts fresh.
    let openLesson: (String) -> Void

    @Environment(Router.self) private var router
    @Environment(\.shellRevealed) private var revealed
    @Environment(ProgressStore.self) private var progress
    @Environment(ChatStore.self) private var chatStore
    @Environment(CoachBridge.self) private var bridge
    @Environment(\.content) private var content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Search shows in the detail column, over the destination.
    @State private var searchOn = false
    @State private var searchQuery = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        NavigationSplitView(columnVisibility: columns) {
            Sidebar(selection: selection, onNewConversation: newConversation, onOpenLesson: openLesson)
        } detail: {
            ZStack {
                ForEach(shownPages, id: \.self) { page in
                    let current = !searchOn && page == router.page
                    stack(page)
                        // The page coming in fades in, on its first visit too; the one leaving goes
                        // at once (App.tsx's `play`).
                        .opacity(current ? 1 : 0)
                        .animation(current && !reduceMotion ? Motion.reveal : nil, value: current)
                        .transition(reduceMotion ? AnyTransition.identity : AnyTransition.opacity.animation(Motion.reveal))
                        .allowsHitTesting(current)
                        .disabled(!current)
                        .accessibilityHidden(!current)
                        .zIndex(current ? 1 : 0)
                        // A hidden page can't size the one showing: with both bounds, each frame
                        // takes the column's size whatever its page asks for (Apple's frame docs),
                        // so nothing needs clipping and pages still scroll under the home indicator.
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                }
                if searchOn {
                    searchStack
                        .transition(reduceMotion ? AnyTransition.identity : AnyTransition.opacity.animation(Motion.reveal))
                        .zIndex(2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.page)
        }
        // Side by side on iPad in portrait too, as the web's sidebar always is beside the page.
        .navigationSplitViewStyle(.balanced)
        // Any navigation (a search result, a link, a sidebar row) shows its destination.
        .onChange(of: router.navigations) { searchOn = false }
        // ⌘K and Home's "See all": Search, its field focused and empty, as the web's palette opens.
        .onChange(of: router.searching, initial: true) { _, on in
            // Not behind the welcome: there AppShell turns ⌘K off, and Enter must land on Home.
            guard on, revealed else { return }
            searchQuery = ""
            searchOn = true
            searchFocused = true
            router.searching = false
        }
        // The window narrowed with Search showing: the iPhone layout's Search tab takes over.
        .onDisappear { if searchOn { router.searching = true } }
    }

    /// The pages built under Search: on the Mac none, so the window's title and toolbar are
    /// Search's; on iPad the kept ones stay alive under it.
    private var shownPages: [Page] {
        searchOn && Router.rebuildsHiddenPages ? [] : pages
    }

    /// Search in the detail column: the results under the system search field in the toolbar
    /// (the iPad bar's trailing end, the Mac window toolbar's), focused as it opens.
    private var searchStack: some View {
        NavigationStack {
            SearchView(query: $searchQuery, onOpenLesson: openLesson)
                .searchable(text: $searchQuery, placement: .toolbar, prompt: Text("Search your history"))
                .searchFocused($searchFocused)
                // Return opens the first row, as Enter does on the web.
                .onSubmit(of: .search) {
                    openFirstResult(
                        searchQuery, progress: progress, chats: chatStore, in: content,
                        router: router, bridge: bridge, openLesson: openLesson)
                }
        }
        .task { searchFocused = true }
    }

    /// The sidebar's row: Search while it shows, else the destination showing. Choosing a
    /// destination closes Search; AI Coach always opens its start (SH-06), another destination
    /// reopens where it was left, and choosing the one showing goes to its top (SH-05).
    private var selection: Binding<SidebarItem?> {
        Binding {
            searchOn ? .search : .page(router.page)
        } set: { item in
            switch item {
            case .search?:
                if !searchOn {
                    // Empty as it opens, as the web's palette does.
                    searchQuery = ""
                    searchOn = true
                }
                searchFocused = true
            case .page(let page)?:
                let again = !searchOn && page == router.page
                searchOn = false
                if page == .coach || page != router.page || again { router.goToPage(page) }
            case nil:
                break
            }
        }
    }

    /// Shown or hidden: the system sidebar button, the iPad edge swipe and ⌃⌘S set it.
    private var columns: Binding<NavigationSplitViewVisibility> {
        Binding {
            sidebarShown ? .all : .detailOnly
        } set: { visibility in
            sidebarShown = visibility != .detailOnly
        }
    }
}

/// The Search key (Return on the Mac) opens the first result, as Enter does on the web's palette.
@MainActor private func openFirstResult(
    _ query: String, progress: ProgressStore, chats: ChatStore, in catalog: Catalog,
    router: Router, bridge: CoachBridge, openLesson: (String) -> Void
) {
    let rows = SearchResults.groups(query, progress.state, chats.chats, in: catalog).flatMap(\.rows)
    if let first = rows.first {
        SearchResults.open(first.target, router: router, bridge: bridge, openLesson: openLesson)
    }
}

// MARK: - iPhone

/// The iPhone shell: the bottom tab bar (header comment). The selected tab follows `router.page`;
/// Search and Explore are chosen on top of it.
private struct CompactShell: View {
    let stack: (Page) -> AnyView
    let root: (Page) -> AnyView
    let newConversation: () -> Void
    /// The shell's `openLesson`, so a session opened from Search starts fresh as on the web.
    let openLesson: (String) -> Void

    @Environment(Router.self) private var router
    @Environment(\.shellRevealed) private var revealed
    @Environment(ProgressStore.self) private var progress
    @Environment(ChatStore.self) private var chatStore
    @Environment(CoachBridge.self) private var bridge
    @Environment(\.content) private var content
    @State private var searchOn = false
    /// The Search tab's query, and whether its field is active (the system's search activation,
    /// and ⌘K).
    @State private var searchQuery = ""
    @State private var searchPresented = false
    @State private var exploreOn = false
    /// The tab destination shown last, where Back from a page under Explore leaves the router.
    @State private var lastTab: Page = .progress
    /// The page open under Explore, so Explore reopens on it after another tab (SH-05); nil on its list.
    @State private var explorePage: Page?
    /// That Back's own navigation, which must not leave Explore.
    @State private var holding = false

    var body: some View {
        TabView(selection: selection) {
            ForEach(Page.allCases.filter(\.isTab), id: \.self) { page in
                Tab(value: ShellRules.CompactTab.page(page)) {
                    if page == .coach {
                        coachStack
                    } else {
                        stack(page)
                    }
                } label: {
                    Label { Text(page.label) } icon: { tabIcon(page) }
                }
            }
            Tab("Explore", systemImage: "safari", value: ShellRules.CompactTab.explore) {
                exploreStack
            }
            // Declared last, so it sits at the trailing end whatever iOS pins.
            Tab(value: ShellRules.CompactTab.search, role: .search) {
                NavigationStack {
                    SearchView(query: $searchQuery, onOpenLesson: openLesson)
                }
            }
        }
        // The search tab's field, on the tab view as Apple's recipe has it: selecting Search
        // activates it (the cursor in the field, as the web's palette always opens), and dismissing
        // it reselects the tab it came from (`ShellRules.closesSearch`). It keeps the system search
        // field's own input traits: turning autocorrection off here would reach every tab's fields.
        .searchable(text: $searchQuery, isPresented: $searchPresented, prompt: Text("Search your history"))
        .tabViewSearchActivation(.searchTabSelection)
        // The keyboard's Search key opens the first row, as Enter does on the web.
        .onSubmit(of: .search) {
            openFirstResult(
                searchQuery, progress: progress, chats: chatStore, in: content,
                router: router, bridge: bridge, openLesson: openLesson)
        }
        #if os(iOS)
        // `.onScrollDown` is iOS only.
        .tabBarMinimizeBehavior(.onScrollDown)
        #endif
        .tint(.brand)
        .onChange(of: router.navigations) {
            if holding {
                holding = false
                return
            }
            // Any navigation (a search result, a link, a row, even to the screen showing): its own
            // tab shows, as the web's search dialog always closes onto its target.
            searchOn = false
            exploreOn = false
        }
        .onChange(of: router.page, initial: true) { _, page in
            if page.isTab {
                lastTab = page
            } else {
                explorePage = page
            }
        }
        // ⌘K on a hardware keyboard: the Search tab, which puts the cursor in its field. Also when
        // the window narrows with the sidebar's Search showing.
        .onChange(of: router.searching, initial: true) { _, on in
            // Not behind the welcome: there AppShell turns ⌘K off, and Enter must land on Progress.
            guard on, revealed else { return }
            // The web's palette always opens empty (Home's "See all" too).
            searchQuery = ""
            searchOn = true
            searchPresented = true
            router.searching = false
        }
    }

    private var selection: Binding<ShellRules.CompactTab> {
        Binding {
            ShellRules.tab(page: router.page, search: searchOn, explore: exploreOn)
        } set: { next in
            let now = ShellRules.tab(page: router.page, search: searchOn, explore: exploreOn)
            if now == .search, ShellRules.closesSearch(to: next, page: router.page, explore: exploreOn) {
                searchOn = false
                return
            }
            switch next {
            case .search:
                searchOn = true
            case .explore:
                searchOn = false
                switch ShellRules.exploreTap(selected: now, left: explorePage, page: router.page) {
                case .list: backToExploreList()
                case .reopen(let page): router.goToPage(page)
                case .show: exploreOn = true
                }
            case .page(let page):
                searchOn = false
                exploreOn = false
                // AI Coach always opens its start (SH-06); another destination reopens where it was
                // left; the tab already showing goes to its top (SH-05).
                if page == .coach || page != router.page || now == next { router.goToPage(page) }
            }
        }
    }

    /// The Explore list, leaving the router on the last tab destination without leaving Explore.
    private func backToExploreList() {
        explorePage = nil
        exploreOn = true
        if !router.page.isTab {
            holding = true
            router.page = lastTab
        }
    }

    /// The tab's icon: the Coach mark for AI Coach (SH-04), the destination's symbol otherwise.
    private func tabIcon(_ page: Page) -> Image {
        page == .coach ? CoachMark.image() : Image(systemName: page.symbol)
    }

    /// AI Coach with New conversation in its toolbar (the web's phone top bar, SH-13).
    private var coachStack: some View {
        stack(.coach)
            .environment(\.shellNewConversation, newConversation)
    }

    // MARK: Explore

    /// Explore's stack: the page open under it, if any. Its rows are `NavigationLink(value: page)`.
    private var explorePath: Binding<[Page]> {
        Binding {
            router.page.isTab ? [] : [router.page]
        } set: { path in
            if let page = path.last {
                if page != router.page { router.goToPage(page) }
            } else if ShellRules.tab(page: router.page, search: searchOn, explore: exploreOn) == .explore {
                // Only while Explore shows: a hidden stack's write leaves its place for next time.
                backToExploreList()
            }
        }
    }

    /// Explore's list (ExploreView) and the pages it pushes.
    private var exploreStack: some View {
        NavigationStack(path: explorePath) {
            ExploreView()
                .navigationDestination(for: Page.self) { page in root(page) }
        }
    }
}

extension EnvironmentValues {
    /// The shell's New conversation, for the AI Coach tab's toolbar on iPhone; nil elsewhere.
    @Entry var shellNewConversation: (() -> Void)? = nil
    /// The app is showing, not behind the welcome: a screen that moves VoiceOver focus as it first
    /// opens (Progress's greeting, P-03) waits for this.
    @Entry var shellRevealed: Bool = true
}

// MARK: - Study library

/// The Study sessions library (App.tsx:299-388): "Study sessions" as the bar title with the role
/// picker in the toolbar at regular width, the overview (only with no search and no Status filter), then All sessions: the
/// search, the topic tabs with counts, the Status filter and the sessions. The search, topic and
/// filter start from the route and then live on this screen (S-09, S-10, S-11); the window keeps
/// them as its saved place, so a relaunch reopens the library as it was left.
private struct StudyLibraryView: View {
    /// The route this screen was pushed with: its search, topic and filter are remembered on it in
    /// place (`Router.replaceInPlace`), as the web keeps them in the address, without a rebuild.
    let route: Route
    let gutter: CGFloat
    let onOpenLesson: (String) -> Void

    @State private var topic: String
    @State private var status: SessionStatus.LessonStatus?
    @State private var query: String
    @FocusState private var searchFocused: Bool

    @Environment(\.content) private var content
    @Environment(Router.self) private var router
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(route: Route, topic: String?, status: String?, q: String, gutter: CGFloat, onOpenLesson: @escaping (String) -> Void) {
        self.route = route
        _topic = State(initialValue: ShellRules.libraryTopic(topic))
        _status = State(initialValue: status.flatMap(SessionStatus.LessonStatus.init(rawValue:)))
        _query = State(initialValue: q)
        self.gutter = gutter
        self.onOpenLesson = onOpenLesson
    }

    var body: some View {
        let searching = !Utils.trim(query).isEmpty
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !searching && status == nil {
                    SessionsOverview(onOpenLesson: onOpenLesson)
                }
                // 40 pt below the overview; at the top when it is hidden (the h1 is the bar's now).
                toolbar
                    .padding(.top, !searching && status == nil ? 40 : 0)
                ChapterTabs(
                    value: topic,
                    onChange: { topic = $0 },
                    count: { ShellRules.sessionCount($0, in: content) }
                )
                .padding(.top, 20)
                FilterMenu(
                    facets: [statusFacet],
                    chips: SessionStatus.SESSION_STATUSES.filter { $0.id == status }.map { f in
                        FilterControls.FilterChip(key: f.id.rawValue, label: f.label) { status = nil }
                    },
                    onToggle: { _, id in status = ShellRules.toggled(status, id) },
                    onClear: { status = nil }
                )
                .padding(.top, 16)
                SwiftUI.Group {
                    if searching {
                        SessionSearchResults(current: topic, query: query, status: status, onOpen: onOpenLesson)
                    } else {
                        CurriculumSections(
                            curriculum: Curriculum.sections(topic, in: content), status: status, onOpen: onOpenLesson)
                    }
                }
                .padding(.top, 12)
            }
            .frame(maxWidth: 1120, alignment: .leading)
            .padding(.horizontal, regular ? gutter : 12)
            .padding(.top, regular ? 24 : 8)
            .padding(.bottom, 64)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.page)
        // The web's breadcrumb and h1 as the bar ("Study sessions").
        .coachBreadcrumb(.study, current: "Study sessions")
        .onChange(of: ShellRules.LibraryPlace(topic: topic, status: status, q: query)) { _, place in
            router.replaceInPlace(route, with: .studyLibrary(topic: place.topic, status: place.status?.rawValue, q: place.q))
        }
    }

    /// "All sessions" with the search beside it (under it at phone width, and when both don't fit).
    private var toolbar: some View {
        SwiftUI.Group {
            if regular {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        heading
                        Spacer(minLength: 12)
                        search.frame(width: 340)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        heading
                        search
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    heading
                    search
                }
            }
        }
        .padding(.bottom, 8)
        .overlay(alignment: .bottom) {
            Rectangle().fill(.cardBorder).frame(height: 1)
        }
    }

    private var heading: some View {
        Text("All sessions")
            .font(.custom(TextStyle.Weight.semibold.postScriptName, size: 18, relativeTo: .title3))
            .tracking(-0.015 * 18)
            .foregroundStyle(.inkStrong)
            .accessibilityAddTraits(.isHeader)
    }

    /// The web's ListSearch: a magnifier, the field and, with text in it, Clear search. Escape
    /// clears it.
    private var search: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.searchIcon)
                .accessibilityHidden(true)
            TextField(
                "Search all sessions", text: $query,
                prompt: Text("Search all sessions").foregroundStyle(Color.searchPlaceholder)
            )
            .textFieldStyle(.plain)
            .font(.custom(TextStyle.Weight.regular.postScriptName, size: regular ? 13 : 16, relativeTo: .body))
            .foregroundStyle(.ink)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .submitLabel(.search)
            .focused($searchFocused)
            .accessibilityLabel("Search all sessions")
            .onKeyPress(.escape) {
                guard !query.isEmpty else { return .ignored }
                query = ""
                return .handled
            }
            .frame(maxWidth: .infinity, minHeight: Self.fieldHeight)
            if !query.isEmpty {
                Button {
                    query = ""
                    searchFocused = true
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.searchIcon)
                        .frame(width: 28, height: 28)
                        .frame(width: Self.clearSize, height: Self.clearSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, 4)
                .accessibilityLabel("Clear search")
                // The web's `enter-pop`; only a fade under Reduce Motion.
                .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : Motion.reveal, value: query.isEmpty)
        .padding(.leading, 10)
        .frame(maxWidth: .infinity, minHeight: Self.fieldHeight)
        .background(.surface, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.controlBorder))
        .overlay {
            // The web's focus ring on the field's box: a 2 pt Focus outline 3 pt out.
            if searchFocused {
                RoundedRectangle(cornerRadius: 13).strokeBorder(.focus, lineWidth: 2).padding(-5)
            }
        }
    }

    /// 38 px on the desktop web, with its 28 px Clear search; the 44 pt touch height (the web's
    /// coarse-pointer rule) on iPhone and iPad.
    #if os(macOS)
    private static let fieldHeight: CGFloat = 38
    private static let clearSize: CGFloat = 28
    #else
    private static let fieldHeight: CGFloat = 44
    private static let clearSize: CGFloat = 44
    #endif

    /// The Status facet (App.tsx:345-361): In progress, Not started (an empty ring), Done.
    private var statusFacet: FilterControls.Facet {
        FilterControls.Facet(
            key: "status",
            label: "Status",
            icon: AnyView(StatusIcon(status: .inProgress, size: 16)),
            options: SessionStatus.SESSION_STATUSES.map { f in
                FilterControls.FacetOption(
                    id: f.id.rawValue,
                    label: f.label,
                    icon: f.id == .notStarted
                        ? AnyView(Circle().strokeBorder(.status, lineWidth: 1.5).frame(width: 12, height: 12))
                        : AnyView(StatusIcon(status: f.id, size: 14))
                )
            },
            selected: status.map { [$0.rawValue] } ?? []
        )
    }
}

// MARK: - AI Coach toolbar (iPhone)

/// New conversation in the AI Coach tab's navigation bar, on every AI Coach screen: the start
/// screen's toolbar and `coachBreadcrumb`'s, except the Chat's, which has New chat (iPhone: the
/// compact shell sets `shellNewConversation`; at regular width it is nil and the sidebar has it). A fixed spacer before it keeps it its own
/// glass button instead of sharing one with the items before it (a screen's own controls), as
/// iOS 26 groups adjacent bar items.
struct NewConversationItem: ToolbarContent {
    let action: () -> Void

    @ToolbarContentBuilder var body: some ToolbarContent {
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItem(placement: .primaryAction) {
            Button(action: action) {
                Image(systemName: "square.and.pencil")
            }
            .accessibilityLabel("New conversation")
            .help("New conversation")
        }
    }
}

#Preview {
    @Previewable @State var router = Router()
    let chats = ChatStore(fileURL: nil)
    let progress = ProgressStore(fileURL: nil)
    let goals = GoalsStore(defaults: nil)
    AppShell()
        .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
        .environment(router)
        .environment(CoachBridge(router: router, chats: chats))
        .environment(ChatModel(chats: chats, drafts: DraftStore(defaults: nil)))
        .environment(ResumeEditor(router: router, base: { nil }))
        .environment(MockRetention())
        .environment(progress)
        .environment(chats)
        .environment(RoleStore(defaults: nil))
        .environment(goals)
        .environment(LearnerStore(defaults: nil))
        .environment(AppearanceStore(defaults: nil))
        .environment(DraftStore(defaults: nil))
        .environment(Plan.Builder(progress: progress, goals: goals, client: .shared))
}
