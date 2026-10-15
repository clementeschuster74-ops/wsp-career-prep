import SwiftUI

/// The app's destinations (src/data/nav.ts `PAGES`): the web's nav items, in the iPhone menu and
/// the iPad and Mac sidebar.
/// Raw values are the web's page ids. The web's other pages live inside these: AI Coach holds the
/// start screen, Chat, Study sessions and mock interviews; Questions holds Paper LBO.
enum Page: String, Codable, Hashable, CaseIterable, Sendable {
    case progress = "report-card"
    case questions = "question-bank"
    case coach = "coaching"
    case resume = "resume-builder"
    case networking
    case books
}

/// What the Question Bank list is showing (src/lib/routes.ts `QuestionView`). Topics, tiers,
/// difficulties and the rest use the web's ids, so links and the URL mapping stay the same.
struct QuestionView: Codable, Hashable, Sendable {
    /// The role's list ("Your list"); otherwise All questions.
    var yours = true
    /// My questions: the student's own, with no topic or filters.
    var mine = false
    /// A topic's name (`Chapter.name`) or "all"; nil when the link doesn't say.
    var topic: String?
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
}

/// Every screen pushed inside a destination. A destination's root screen is not a route.
enum Route: Codable, Hashable, Sendable {
    // Questions
    /// One question, stepping through `list`; `drill` opens it with the drill started.
    case question(number: String, list: QuestionView, drill: Bool = false)
    case paperLbo
    // Progress
    case placementTest
    // AI Coach
    /// The Chat (the web's /ask); nil starts a new conversation.
    case chat(thread: String?)
    /// The Study library (the web's /sessions), on a topic tab, with a status filter and search.
    case studyLibrary(topic: String?, status: String?, q: String)
    /// One study session (/sessions/<lesson>): `from` is a question just drilled, `conversation`
    /// reopens a saved one at message `at`, `focus` a concept to start on.
    case studySession(lesson: String, from: String? = nil, conversation: String? = nil, focus: String? = nil, at: Int? = nil)
    /// Mock interview's home (a bare /mock-interviews).
    case mockHome
    /// A new mock's setup; `start` is a suggested interview's id.
    case mockSetup(start: String? = nil)
    /// One mock: its run or its results.
    case mock(id: String)

    /// The destination this screen belongs to.
    var page: Page {
        switch self {
        case .question, .paperLbo: .questions
        case .placementTest: .progress
        case .chat, .studyLibrary, .studySession, .mockHome, .mockSetup, .mock: .coach
        }
    }
}

/// Where the student is in one window: the selected destination and each destination's stack, so
/// each one reopens where it was left (src/lib/lastPlace.ts). One per window, never shared: each
/// window (Mac ⌘N, iPad Stage Manager) navigates on its own. RootView owns it as `@State` and
/// injects it with `.environment(router)` and `.focusedSceneValue(router)`; views read it with
/// `@Environment(Router.self)`, menu commands with `@FocusedValue(Router.self)`.
@MainActor @Observable final class Router {
    var page: Page = .progress
    var paths: [Page: [Route]] = [:]
    /// The Question Bank's list state; filter changes replace it, they don't push.
    var questionView = QuestionView()
    /// History search (the web's ⌘K dialog) is showing.
    var searching = false
    /// Regular width (iPad, Mac): the open question shows beside the list instead of covering it
    /// (FEATURES Q-27, Q-28). The shell sets it from `isRegularWidth`. The stacks don't
    /// change with it, so a size change, a link and a restored place all land the same way.
    var questionBesideList = false
    /// Payloads waiting for the screen they were pushed with (DeepLinks.swift, SH-38): the web's
    /// history-entry `state`. This window's only, memory only, and not observed.
    @ObservationIgnored var entryStates: [Route: any Sendable] = [:]

    /// The question shown beside the list: the Questions stack's first screen, in regular width.
    var besideQuestion: Route? {
        guard let first = paths[.questions]?.first, showsBeside(.questions, [first]) else { return nil }
        return first
    }

    /// Shows `route` in its destination, on top of what's there. A question opened while one is
    /// beside the list takes its place. Already the destination's top screen, it is only selected,
    /// as the web's `navigate` does nothing for the address already showing.
    func open(_ route: Route) {
        guard paths[route.page]?.last != route else {
            page = route.page
            return
        }
        push(route)
    }

    /// `open` without the check for the screen already showing: `open(_:state:)` uses it, since the
    /// web always navigates when there is state.
    func push(_ route: Route) {
        page = route.page
        if case .question = route, besideQuestion != nil, paths[.questions]?.count == 1 {
            paths[.questions] = [route]
        } else {
            paths[route.page, default: []].append(route)
        }
    }

    /// Selects a destination. Selecting the current one again goes back to its root.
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

    /// `replace(with:)` without that check, for `replace(with:state:)`.
    func replaceTop(with route: Route) {
        page = route.page
        var path = paths[route.page, default: []]
        if !path.isEmpty { path.removeLast() }
        path.append(route)
        paths[route.page] = path
    }

    /// The stack a destination's `NavigationStack` shows. Beside the list, the first question isn't
    /// pushed: the Question Bank shows it in its detail pane.
    func path(for page: Page) -> Binding<[Route]> {
        Binding {
            let path = self.paths[page, default: []]
            return self.showsBeside(page, path) ? Array(path.dropFirst()) : path
        } set: { pushed in
            let path = self.paths[page, default: []]
            self.paths[page] = self.showsBeside(page, path) ? [path[0]] + pushed : pushed
        }
    }

    private func showsBeside(_ page: Page, _ path: [Route]) -> Bool {
        guard questionBesideList, page == .questions, case .question? = path.first else { return false }
        return true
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
