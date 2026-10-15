import Foundation

/// The destinations' names, icons and blurbs (src/data/nav.ts `PAGES`). `Page.allCases` is the
/// web's order: the sidebar lists them in it, and the iPhone shows the tabs in it. One name differs:
/// the web's Progress is "Home" (clemente's mockup, owner question H1); its case and raw value stay
/// `progress`, which links and saved places use, and the web's sentences that say "Progress" keep
/// it.
///
/// The web's `isAIPage` (the AI Coach item stays current on the start screen, Chat, Study and
/// mock interviews) and the Question Bank owning Paper LBO are `Route.page`: those screens are
/// routes inside `.coach` and `.questions`, so the selected tab or sidebar row already follows.
extension Page {
    /// The tab, sidebar row and page title.
    var label: String {
        switch self {
        case .progress: "Home"
        case .questions: "Questions"
        case .coach: "AI Coach"
        case .resume: "Resume Builder"
        case .networking: "Networking"
        case .books: "Books"
        }
    }

    /// SF Symbols for the web's Lucide icons. AI Coach shows the Coach mark on the web: the iPhone
    /// tab draws it (`CoachMark.image()`); the symbol stands in where only a symbol fits.
    var symbol: String {
        switch self {
        case .progress: "house"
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

    /// On the iPhone tab bar; the rest sit under Explore.
    var isTab: Bool {
        switch self {
        case .progress, .questions, .coach: true
        case .resume, .networking, .books: false
        }
    }
}
