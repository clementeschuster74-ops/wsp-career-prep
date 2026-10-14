import SwiftUI

/// The app's destinations (src/data/nav.ts `PAGES`): the iPhone tabs and the iPad and Mac sidebar.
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
    var page = 1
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

/// Where the student is: the selected destination and each destination's stack, so each one
/// reopens where it was left (src/lib/lastPlace.ts). Views read it with
/// `@Environment(Router.self)`.
@MainActor @Observable final class Router {
    static let shared = Router()

    var page: Page = .progress
    var paths: [Page: [Route]] = [:]
    /// The Question Bank's list state; filter changes replace it, they don't push.
    var questionView = QuestionView()
    /// History search (the web's ⌘K dialog) is showing.
    var searching = false

    /// Shows `route` in its destination, on top of what's there.
    func open(_ route: Route) {
        page = route.page
        paths[route.page, default: []].append(route)
    }

    /// Selects a destination. Selecting the current one again goes back to its root.
    func select(_ next: Page) {
        if next == page { paths[next] = [] }
        page = next
    }

    /// Replaces the top screen (the web's `navigate(…, { replace: true })`).
    func replace(with route: Route) {
        page = route.page
        var path = paths[route.page, default: []]
        if !path.isEmpty { path.removeLast() }
        path.append(route)
        paths[route.page] = path
    }

    func path(for page: Page) -> Binding<[Route]> {
        Binding { self.paths[page, default: []] } set: { self.paths[page] = $0 }
    }
}
