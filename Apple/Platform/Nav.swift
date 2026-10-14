import Foundation

/// The destinations' names, icons and blurbs (src/data/nav.ts `PAGES`). `Page.allCases` is the
/// web's order: the sidebar lists them in it, and the iPhone shows the tabs in it.
///
/// The web's `isAIPage` (the AI Coach item stays current on the start screen, Chat, Study and
/// mock interviews) and the Question Bank owning Paper LBO are `Route.page`: those screens are
/// routes inside `.coach` and `.questions`, so the selected tab or sidebar row already follows.
extension Page {
    /// The tab, sidebar row and page title.
    var label: String {
        switch self {
        case .progress: "Progress"
        case .questions: "Questions"
        case .coach: "AI Coach"
        case .resume: "Resume Builder"
        case .networking: "Networking"
        case .books: "Books"
        }
    }

    /// SF Symbols for the web's Lucide icons. The AI Coach's sidebar row shows the Coach mark on
    /// the web; the symbol stands in where a system tab needs a symbol.
    var symbol: String {
        switch self {
        case .progress: "chart.bar.xaxis.ascending"
        case .questions: "books.vertical"
        case .coach: "questionmark.bubble"
        case .resume: "doc.text"
        case .networking: "person.2"
        case .books: "book"
        }
    }

    var blurb: String {
        switch self {
        case .progress: "What to do next, how much you practice, and how ready you are for your role."
        case .questions: "Browse and study technical interview questions and answers by topic."
        case .coach: "Work through a topic with a coach who asks questions, pushes on weak spots, and explains when you're stuck."
        case .resume: "Create, refine, and export your recruiting resume."
        case .networking: "Manage contacts, firms, and follow-ups."
        case .books: "Your book library is empty."
        }
    }

    /// On the iPhone tab bar; the rest sit under More.
    var isTab: Bool {
        switch self {
        case .progress, .questions, .coach: true
        case .resume, .networking, .books: false
        }
    }

    /// The destinations shown this round, in order. Resume Builder, Networking and Books are
    /// deferred (Apple/HANDOFF.md), so no tab, More row or sidebar row leads to them yet.
    static let available: [Page] = [.progress, .questions, .coach]
}
