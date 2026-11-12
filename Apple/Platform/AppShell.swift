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
// Bank's fifth tab in place (`QuestionView.paperLbo`), as the /paper-lbo link opens it. The Study
// library (the web's /sessions, App.tsx:299-388) is Features/Study/StudyLibraryView.swift.
//
// iPad and Mac (regular width, the web at Laptop L): Apple's sidebar (owner, 2026-10-15), a
// `NavigationSplitView` with Platform/Sidebar.swift in its sidebar column and the destination
// showing, or Search, in its detail column (`RegularShell`). The sidebar's selection is
// `router.page` (or Search); choosing a row goes through `Router.goToPage`. Search is a sidebar row
// in place of the web's palette: the detail column shows Search (Features/Search) with the system
// search field in the toolbar, focused as it opens; ⌘K, Home's "See all" and the sidebar row open
// it, and any navigation closes it (`Router.navigations`). The detail column's root is the stack
// of the destination showing, the only one built: the split view drives only a stack at its
// detail root (inside a ZStack no question page ever showed on iPad), and it gathers every built
// stack's title and toolbar into its one bar (Home's greeting over Questions). What a destination
// keeps while hidden lives outside its views: its stack's path (Router), drafts, the
// Resume/Networking editor, mocks and the Chat (SH-33, M-09). The sidebar's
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
// - The web's 52 px top bar and its full-screen Menu become the bottom tab bar (owner,
//   2026-10-15; clemente's mockup; drawn by the app since 2026-11-01, solid, PhoneTabBar.swift): AI Coach, Questions, Home in the centre as the key action
//   (clemente, 2026-10-16), Explore, then Search at the trailing end. The destinations are one
//   tap away instead of two (Menu, then the item) and always visible.
// - The menu's Search row and its Pinned and History lists (three rows each, only when not empty)
//   are the Search tab (SearchView in its own NavigationStack, with Sidebar.swift's
//   ChatHistorySections), where the search that finds the rest already is. It is the fifth of five
//   equal tabs, one tab bar with no separate search button (clemente, 2026-10-16, design 77b469c),
//   so its field sits at the top of the page (`searchable` on its stack, so no other tab root
//   carries it), under a bar holding only the profile, with no title: selecting the tab, or ⌘K on
//   a hardware keyboard, opens it focused, and the tab it came from shows as it was left, as the
//   web's palette closes. A result opens in its own tab (the selection follows `router.page`; any
//   navigation, `Router.navigations`, closes Search and Explore).
// - The top bar's New conversation (shown on AI Coach pages) is a toolbar button in the navigation
//   bar of every AI Coach screen: the start screen's, and `coachBreadcrumb`'s on the others except
//   the Chat, whose New chat is its one pencil (spec, Chat bars).
// - The menu's Resume Builder, Networking, Applications and Books rows are the Explore tab
//   (`ExploreView`, clemente's mockup, 2026-10-15), a grouped list: "Career tools" (Resume Builder,
//   Networking and Applications with the web's blurbs) and "Learning resources" (Books). Its profile footer is the initials at
//   the trailing edge of every tab root's bar, opening Profile and settings in a sheet
//   (`ProfileButton`, clemente, 05:44Z), which also holds the gateway's settings. A link to one of
//   the four selects Explore with that page pushed over the list, so Back returns to Explore; the
//   editor moving between Resume Builder and Networking swaps that page in place, without leaving
//   Explore. Explore reopens on the page left open there after another tab; tapping its tab while
//   it shows returns to its list.
// - The Home "…" menu is Home's bar item. The Demo flask is deferred (owner sign-off on
//   demo data).
// - Home (HomeView, clemente's mockup, owner question H1) has its title "Home" hidden: no wordmark
//   in its bar, since Apple's guidelines say not to title a screen with the app's name.
// - Focus screens (the question page, the Chat, a study session, mock setup, and a mock interview
//   or the placement test while it runs) hide the tab bar, as the web at 375 px shows no menu bar
//   there; their own bottom bar is the only one. A mock's Results and the placement results keep
//   it.
// Native touches: the tab bar hides while scrolling down and comes back scrolling up, and slides
// across its tabs as the system's does (PhoneTabBar.swift).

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
    @State private var width: CGFloat = 0
    /// The welcome over the app: nil until this window's first place is known.
    @State private var welcome: Bool?
    @AppStorage(SignIn.signedInKey) private var signedIn = false
    @State private var showingSplash = true
    /// Holds New conversation for the menu command (EnvAction).
    @State private var newConversationBox = ActionBox<Void>()

    private var revealed: Bool { !showingSplash && signedIn && welcome == false }

    var body: some View {
        ZStack {
            SwiftUI.Group {
                if isRegularWidth {
                    RegularShell(
                        stack: { AnyView(stack($0)) },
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
            .accessibilityHidden(!revealed)
            .disabled(!revealed)
            .environment(\.shellRevealed, revealed)

            if showingSplash {
                BrandSplash()
                    .transition(.opacity)
                    .zIndex(1)
            } else if !signedIn {
                SignInView()
                    .transition(.opacity)
                    .zIndex(1)
            } else if welcome == nil {
                // One frame while restoration and an opening link settle the first place.
                Color(Token.page).ignoresSafeArea()
            } else if welcome == true {
                WelcomeView(onEnter: enterApp)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        // The achievements earned while the app shows: one toast for any batch (BadgeWatcher.swift).
        .badgeToasts(active: revealed)
        .streakMoments(active: revealed)
        .progressMoments(active: revealed)
        .onChange(of: isRegularWidth) { _, regular in
            if regular { sidebarShown = true }
        }
        // A link while the app shows opens at once; one while the welcome is up waits for Enter.
        .onChange(of: router.pendingLink) {
            if revealed { applyPendingLink() }
        }
        .onChange(of: revealed) { _, visible in
            if visible { applyPendingLink() }
        }
        .task {
            do { try await Task.sleep(for: .milliseconds(1200)) } catch { return }
            withAnimation(Motion.crossfade) { showingSplash = false }
        }
        .task {
            // Let RootView's restoration settle the first place.
            await Task.yield()
            guard welcome == nil else { return }
            // A link that opened the window skips the welcome, unless it is a plain / or /home.
            let linked = router.pendingLink.map { !ShellRules.isLanding($0) } ?? false
            let due = ShellRules.welcomeDue(
                seen: WelcomeGate.shown, linked: linked, page: router.page, paths: router.paths,
                plan: router.showsPlan)
            welcome = due
        }
        // Menu > New conversation (⇧⌘O) and ⌘K act on the app, not on the welcome over it (on the
        // web the app, and its ⌘K, isn't there until the student enters).
        .focusedSceneValue(\.newConversation, newConversationCommand)
        .focusedSceneValue(\.shellRevealed, revealed)
        .onChange(of: router.searching) { _, on in
            if on, !revealed { router.searching = false }
        }
        .animation(reduceMotion ? nil : Motion.reveal, value: welcome)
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

    /// Each destination's root screen (App.tsx:232-298), with room for the iPhone tab bar.
    private func root(_ page: Page) -> some View {
        rootScreen(page).tabBarSpace().systemTabBarHidden()
    }

    @ViewBuilder private func rootScreen(_ page: Page) -> some View {
        switch page {
        case .progress: HomeView()
        case .path: YourPathView(stage: nil)
        case .questions: QuestionBankView()
        case .coach:
            let key = startKey
            CoachStartView(onOpenLesson: { openLesson($0) }, focusComposer: focusKey == key)
                .id(key)
                .onDisappear { if focusKey == key { focusKey = nil } }
        case .resume: ResumeBuilderView()
        case .networking: NetworkingView()
        case .applications: ApplicationsView()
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
    /// message there is cleared (nothing saved is touched), with its composer focused on the Mac.
    private func newConversation() {
        Self.startConversation(router, $startKey, $focusKey)
    }

    /// New conversation from its parts, so the menu command's box holds no view (a closure over
    /// `self` would keep this view's state alive through its own box).
    private static func startConversation(_ router: Router, _ startKey: Binding<Int>, _ focusKey: Binding<Int?>) {
        CoachMode.goToStart(router)
        startKey.wrappedValue += 1
        focusKey.wrappedValue = startKey.wrappedValue
    }

    private func enterApp() {
        WelcomeGate.shown = true
        welcome = false
        applyPendingLink()
    }

    /// New conversation for the menu command, once the app shows; puts this body's action in the box.
    private var newConversationCommand: EnvAction<Void>? {
        let (coach, start, focus) = (self.router, $startKey, $focusKey)
        newConversationBox.run = { _ in Self.startConversation(coach, start, focus) }
        return revealed ? EnvAction(newConversationBox) : nil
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
        /// The topic, or nil for All.
        let topic: String?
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

    /// Leaving Search for `next` is closing it: the tab it was opened from shows as it was left
    /// (AI Coach too, which otherwise opens on its start), as the web's palette closes back where
    /// the student was.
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
    /// The study library's topic, or nil for every topic (All, where it opens, like Questions).
    static func libraryTopic(_ topic: String?) -> String? {
        topic == "all" ? nil : topic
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

    /// Welcome.tsx `welcomeDue`, natively: once per launch, only when the window opens on Home's
    /// own page (the web's `/home` with no query: nothing pushed on Progress, no plan) and no
    /// link (a deep link, a link with a query or a restored place mid-task goes straight in). Like
    /// the web, which reads only the current address, the other destinations' stacks don't count.
    static func welcomeDue(
        seen: Bool, linked: Bool, page: Page, paths: [Page: [Route]], plan: Bool = false
    ) -> Bool {
        !seen && !linked && page == .progress && paths[.progress, default: []].isEmpty && !plan
    }

    /// A link the welcome still shows over (Welcome.tsx: `/` or `/home`, or an old `/progress`, with no query).
    static func isLanding(_ link: DeepLinks.Location) -> Bool {
        (link.path == "/" || (Routes.movedHome(link.path) ?? link.path) == Routes.WebPage.reportCard.path) && link.params.isEmpty
    }

    /// The screens the shell hides the iPhone tab bar on: the question page, the Chat, a study
    /// session (an unknown one shows the library, which keeps it) and mock setup. A mock interview
    /// and the placement test aren't: each hides the bar while it runs and keeps it for its results
    /// (InterviewRunnerView, PlacementTestView), so the shell leaves their bar alone.
    static func isFocusScreen(_ route: Route, in catalog: Catalog) -> Bool {
        switch route {
        case .question, .chat, .mockSetup: true
        case .studySession(let lesson, _, _, _, _): Sessions.findLesson(lesson, in: catalog) != nil
        case .studySet, .placementTest, .yourPath, .achievements, .studyLibrary, .mockHome, .mock: false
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
    @Environment(Router.self) private var router
    @Environment(\.isRegularWidth) private var regular

    var body: some View {
        // A link to the route this screen was pushed with, after it moved on in place, rebuilds it.
        // The system's glass bar stays hidden on pushed screens too; the app's bar keeps its room.
        withBack.tabBarSpace().systemTabBarHidden().id(router.rebuilds[route, default: 0])
    }

    /// The app's plain Back (`plainBack`). The question page and the Chat place their own: theirs can
    /// lead somewhere other than one screen back. A route never changes, so neither does the branch.
    @ViewBuilder private var withBack: some View {
        switch route {
        case .question, .chat: withTabBarRule
        default: withTabBarRule.plainBack()
        }
    }

    @ViewBuilder private var withTabBarRule: some View {
        #if os(iOS)
        // Focus screens hide the iPhone tab bar (no bar at regular width anyway). Elsewhere the
        // shell sets nothing, so a screen that hides it while it runs is the only rule; a route
        // never changes, so neither does the branch.
        if ShellRules.isFocusScreen(route, in: content) {
            screen.tabBarHidden()
        } else {
            screen
        }
        #else
        screen
        #endif
    }

    @ViewBuilder private var screen: some View {
        switch route {
        case .question(let number, let list, let drill):
            // `drill` is the web's ?drill=1: the question opens with its drill started.
            let page = QuestionDetailView(number: number, list: list, drill: drill)
            #if os(iOS)
            // The zoom's own back gestures stop while the system's Back is hidden, which the
            // iPhone's `plainBack` does: there the page pushes plainly and the edge swipe pops it.
            if regular {
                page.navigationTransition(.zoom(sourceID: number, in: zoom))
            } else {
                page
            }
            #else
            page
            #endif
        case .studySet(let id):
            StudySetScreen(id: id)
        case .placementTest(let new):
            PlacementTestView(new: new)
        case .yourPath(let stage):
            YourPathView(stage: stage)
        case .achievements:
            AchievementsView()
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
/// or Search (header comment).
private struct RegularShell: View {
    let stack: (Page) -> AnyView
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
    /// Search shows in the detail column, in place of the destination (`Router.searchShown`).
    private var searchOn: Bool {
        get { router.searchShown }
        nonmutating set { router.searchShown = newValue }
    }
    @State private var searchQuery = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        NavigationSplitView(columnVisibility: columns) {
            Sidebar(selection: selection, onNewConversation: newConversation, onOpenLesson: openLesson)
        } detail: {
            // The stack itself is the column's root (header comment); the page coming in fades in
            // (App.tsx's `play`).
            SwiftUI.Group {
                if searchOn {
                    searchStack
                } else {
                    stack(router.page).id(router.page)
                }
            }
            .transition(reduceMotion ? AnyTransition.identity : AnyTransition.opacity.animation(Motion.reveal))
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
        .onDisappear {
            if searchOn { router.searching = true }
            searchOn = false
        }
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
    if let target = SearchResults.firstTarget(query, progress.state, chats.chats, in: catalog) {
        SearchResults.open(target, router: router, bridge: bridge, openLesson: openLesson)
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
    /// What hides the app's tab bar (PhoneTabBar.swift).
    @State private var tabBar = TabBarState()
    /// The tab destination shown last, where Back from a page under Explore leaves the router.
    @State private var lastTab: Page = .progress
    /// The page open under Explore, so Explore reopens on it after another tab (SH-05); nil on its list.
    @State private var explorePage: Page?
    /// That Back's own navigation, which must not leave Explore.
    @State private var holding = false
    /// Holds New conversation for the AI Coach toolbar (EnvAction).
    @State private var newConversationBox = ActionBox<Void>()

    var body: some View {
        // The AI Coach's Chats drawer (CoachDrawer.swift) over the whole shell, the tab bar too, as
        // ChatGPT's covers its screen; the left edge opens it on the Coach's empty chat and
        // top-level conversation. (The Mac never shows this shell.)
        #if os(iOS)
        CoachDrawerHost(
            edgeSwipe: router.page == .coach && !searchOn && !exploreOn
                && CoachDrawer.edgeSwipes(router.paths[.coach] ?? []),
            onOpenLesson: openLesson,
            newConversation: newConversation
        ) {
            tabs
        }
        #else
        tabs
        #endif
    }

    private var tabs: some View {
        TabView(selection: selection) {
            ForEach(Page.phoneTabs, id: \.self) { page in
                Tab(value: ShellRules.CompactTab.page(page)) {
                    Group {
                        if page == .coach {
                            coachStack
                        } else {
                            stack(page)
                        }
                    }
                    .systemTabBarHidden()
                } label: {
                    // Outline, as the web's menu draws every icon: iOS fills tab symbols otherwise.
                    Label { Text(page.label) } icon: { page.icon }
                        .environment(\.symbolVariants, .none)
                }
            }
            Tab(value: ShellRules.CompactTab.explore) {
                exploreStack
                    .systemTabBarHidden()
            } label: {
                // The web's phone menu button (Lucide Menu), where Explore's pages live on the web
                // (clemente, 2026-10-15).
                Label { Text("Explore") } icon: { Image(icon: "lucide.menu") }
                    .environment(\.symbolVariants, .none)
            }
            // A plain tab, the fifth of five equal ones (clemente: one single tab bar, 77b469c),
            // not `role: .search`, which iOS draws as a separate circle with its field at the bottom.
            Tab(value: ShellRules.CompactTab.search) {
                NavigationStack {
                    SearchView(query: $searchQuery, onOpenLesson: openLesson)
                        .tabBarSpace()
                        // No big "Search" title: the tab already says where you are, so the chats
                        // start right under the field (clemente, 2026-10-16). The title stays for
                        // VoiceOver and the app switcher.
                        .toolbar(removing: .title)
                        // The bar's row, which iPhone always keeps above a search field at rest,
                        // holds the profile, as every other tab root's does (Mac shots,
                        // search-81534ae/: hiding the bar hides the field with it).
                        .toolbar { ProfileBarItem() }
                        #if os(iOS)
                        .navigationBarTitleDisplayMode(.inline)
                        #endif
                }
                // The search tab's field, on this tab's stack only: on the tab view, iOS also drew
                // it under every other tab root's large title, pushing Home's first screen down
                // (clemente, 2026-10-16). It keeps the system search field's own input traits:
                // turning autocorrection off here would reach the Search tab's other fields. iOS
                // only: the Mac never shows this shell (it is always regular width); its
                // `searchable` is RegularShell's `searchStack`, in the window toolbar. (The bar's
                // principal slot, tried in 2703862, still drew the field under the row on iPhone.)
                #if os(iOS)
                .searchable(
                    text: $searchQuery, isPresented: $searchPresented,
                    placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search your history"))
                #endif
                // The keyboard's Search key opens the first row, as Enter does on the web.
                .onSubmit(of: .search) {
                    openFirstResult(
                        searchQuery, progress: progress, chats: chatStore, in: content,
                        router: router, bridge: bridge, openLesson: openLesson)
                }
                .systemTabBarHidden()
            } label: {
                Label { Text("Search") } icon: { Image(icon: "lucide.search") }
                    .environment(\.symbolVariants, .none)
            }
        }
        .phoneTabBar(phoneTabs, selection: selection)
        .environment(tabBar)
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

    /// The app's tab bar's tabs, in the order and with the icons the system's had.
    private var phoneTabs: [PhoneTab] {
        Page.phoneTabs.map { PhoneTab(id: .page($0), label: $0.label, icon: $0.icon) } + [
            PhoneTab(id: .explore, label: "Explore", icon: Image(icon: "lucide.menu")),
            PhoneTab(id: .search, label: "Search", icon: Image(icon: "lucide.search")),
        ]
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
                // The field takes focus every time: after Cancel the system's tab activation
                // alone leaves it unfocused on the next visit (break-it run 3).
                searchPresented = true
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

    /// AI Coach with New conversation in its toolbar (the web's phone top bar, SH-13).
    private var coachStack: some View {
        // The passed-in action only, not `self` (no cycle through the box).
        let start = newConversation
        newConversationBox.run = { _ in start() }
        return stack(.coach)
            .environment(\.shellNewConversation, EnvAction(newConversationBox))
    }

    // MARK: Explore

    /// Explore's stack: the page open under it, if any. Its rows are `NavigationLink(value: page)`.
    /// While another tab shows, the hidden stack keeps the page left open there: popping it then
    /// and pushing it again on the way back, mid tab switch, left a titled but empty page (Mac,
    /// iPhone SE: Networking and the resume library after Home → Explore).
    private var explorePath: Binding<[Page]> {
        Binding {
            if !router.page.isTab { return [router.page] }
            return explorePage.map { [$0] } ?? []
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
                .tabBarSpace()
                .navigationDestination(for: Page.self) { page in root(page).plainBack() }
        }
    }
}

extension EnvironmentValues {
    /// The shell's New conversation, for the AI Coach tab's toolbar on iPhone; nil elsewhere.
    @Entry var shellNewConversation: EnvAction<Void>? = nil
    /// The app is showing, not behind the welcome: a screen that moves VoiceOver focus as it first
    /// opens (Progress's greeting, P-03) waits for this.
    @Entry var shellRevealed: Bool = true
}

// MARK: - AI Coach toolbar (iPhone)

/// New conversation in the AI Coach tab's navigation bar, on every AI Coach screen: the start
/// screen's toolbar and `coachBreadcrumb`'s, except the Chat's, which has New chat (iPhone: the
/// compact shell sets `shellNewConversation`; at regular width it is nil and the sidebar has it).
/// `spaced` puts a fixed spacer before it where a screen's own controls come first, so it keeps its
/// own glass button instead of sharing theirs (iOS 26 groups adjacent bar items); with nothing
/// before it there is no spacer, so no stray gap.
struct NewConversationItem: ToolbarContent {
    let action: () -> Void
    var spaced = false

    @ToolbarContentBuilder var body: some ToolbarContent {
        if spaced {
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }
        ToolbarItem(placement: .primaryAction) {
            Button(action: action) {
                // Ink, as ChatGPT's bar (owner, 2026-10-23).
                Image(icon: "lucide.square-pen").foregroundStyle(.inkStrong)
            }
            .accessibilityLabel("New conversation")
            .help("New conversation")
        }
        .sharedBackgroundVisibility(.hidden)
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
        .environment(MockRetention())
        .environment(progress)
        .environment(chats)
        .environment(RoleStore(defaults: nil))
        .environment(goals)
        .environment(ApplicationsStore(defaults: nil))
        .environment(LearnerStore(defaults: nil))
        .environment(AppearanceStore(defaults: nil))
        .environment(DraftStore(defaults: nil))
        .environment(Plan.Builder(progress: progress, goals: goals, client: .shared))
}
