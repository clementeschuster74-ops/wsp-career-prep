import SwiftUI

// src/components/mock/MockInterviews.tsx (FEATURES M-08, M-09): a mock interview's pages, started
// from the AI Coach start screen in Mock interview. `.mockSetup(start:)` is the interview
// coordinator (the web's /mock-interviews/new, `?start=<suggestion>` for a suggestion, or the
// student's first message and a request for voice riding on the pushed screen,
// `CoachMode.MockEntry`); `.mock(id:)` is the full-screen chat that runs the interview and then
// shows its results (/mock-interviews/<id>). Old links (?source=needs-work) open the coordinator on
// that list: Routes.target turns them into `.mockSetup(start: source)`, as the web passes the
// source as `start`. A bare /mock-interviews is Mock interview's home (`.mockHome`), not this view.
//
// Kept while elsewhere (M-09): the web keeps this page mounted in a hidden div and remembers its
// own address, first message and voice request while the student is on another page, so an
// unfinished setup keeps its draft and open card. Natively the route is this view's own value and
// the handed-over message is taken once into `@State`, so both hold while the Coach stack, the
// tab or the iPad/Mac workspace keeps the view alive (AppShell, SH-33). Back and the AI Coach tab
// do destroy the view, so the setup and interview models live in the window's `MockRetention`
// under the web's keys, and the same setup or interview comes back when it reopens. `active` is the web's
// prop: false while the screen isn't the one showing (another destination, another tab, a screen
// pushed over it), so the coordinator and runner turn their shortcuts off and pause the mic.
//
// Layout: none of its own. The coordinator (MockCoordinator.swift) and the runner
// (InterviewRunnerView.swift) draw everything, each with its own iPhone header comment.
// iPhone, against the web at 375 px: nothing moves here; the route picks the same screen it does on
// the web, inside the AI Coach tab's navigation stack (the system bar and back button in place of
// the web's breadcrumb, which those screens set).

struct MockInterviewsView: View {
    let route: Route

    /// Explicit: the private `@State` would make the memberwise init file-private, and AppShell
    /// builds this view.
    init(route: Route) { self.route = route }

    @Environment(Router.self) private var router
    /// The first message and voice request this setup was opened with, taken from the router once.
    @State private var entry: CoachMode.MockEntry?
    /// The hand-over has been taken (even when there was none), so a payload later pushed with an
    /// equal route can't re-key this setup and wipe its draft.
    @State private var taken = false
    /// On screen (appeared and not disappeared): a tab switch or a screen pushed over it hides it.
    @State private var onScreen = false

    /// Which page a route shows (MockInterviews.tsx:35-54); nil for routes that aren't a mock's.
    enum Screen: Hashable, Sendable {
        case setup(start: String?, list: Mock.List? = nil)
        case interview(id: String)
    }

    nonisolated static func screen(for route: Route) -> Screen? {
        switch route {
        case .mockSetup(let start, let list): .setup(start: start, list: list)
        case .mock(let id): .interview(id: id)
        default: nil
        }
    }

    /// The route is the top screen of the destination showing (the web's `active`, as App.tsx sets
    /// it from the current address).
    nonisolated static func isCurrent(_ route: Route, page: Page, paths: [Page: [Route]]) -> Bool {
        page == route.page && paths[route.page]?.last == route
    }

    var body: some View {
        // Before onAppear takes it, read the payload in place, so the first frame already has it.
        let handed = taken ? entry : (router.entryStates[route] as? CoachMode.MockEntry)
        let active = onScreen && Self.isCurrent(route, page: router.page, paths: router.paths)
        Group {
            switch Self.screen(for: route) {
            case .setup(let start, let list):
                MockCoordinator(start: start, list: list, message: handed?.message, voice: handed?.voice ?? false, active: active)
                    // The web's key `${start}:${q}:${name}:${message}`: a new suggestion, list or
                    // message starts over.
                    .id([start, list?.name, list?.numbers.joined(separator: ","), handed?.message])
            case .interview(let id):
                InterviewRunnerView(id: id, active: active, onNew: { CoachMode.openMockSetup(router: router) })
            case nil:
                EmptyView()
            }
        }
        .onAppear {
            onScreen = true
            // Used up once, so a later visit can't reopen the mic or resend the message.
            if !taken {
                entry = router.takeState(CoachMode.MockEntry.self, for: route)
                taken = true
            }
        }
        .onDisappear { onScreen = false }
    }
}

#Preview {
    let router = Router()
    let chats = ChatStore(fileURL: nil)
    NavigationStack {
        MockInterviewsView(route: .mockSetup())
    }
    .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
    .environment(router)
    .environment(MockRetention())
    .environment(CoachBridge(router: router, chats: chats))
    .environment(chats)
    .environment(ProgressStore(fileURL: nil))
    .environment(RoleStore(defaults: nil))
    .environment(DraftStore(defaults: nil))
}
