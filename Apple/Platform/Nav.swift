import SwiftUI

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
        case .path: "Path"
        case .questions: "Questions"
        case .coach: "Coach"
        case .resume: "Resume Builder"
        case .networking: "Networking"
        case .applications: "Applications"
        case .books: "Books"
        }
    }

    /// The web's icon (nav.ts): an SF Symbol where one has the Lucide glyph's shape, the web's own
    /// glyph otherwise (Assets.xcassets/Lucide, from Apple/scripts/make-symbols.py), and the Coach
    /// mark for AI Coach (its symbol, web.coach-mark, so it scales as the others do), as the web's
    /// menu shows it (SH-04). Home is a house, its own name's glyph (clemente, 2026-10-16).
    /// Outline, as `symbolVariants(.none)` on the tab bar and sidebar keeps every icon.
    @MainActor var icon: Image {
        switch self {
        case .progress: Image(systemName: "house")
        case .path: Image(icon: "lucide.route")
        case .questions: Image(icon: "lucide.library-big")
        case .coach: Image(icon: "web.coach-mark")
        case .resume: Image(icon: "lucide.file-text")
        case .networking: Image(icon: "lucide.users-round")
        case .applications: Image(icon: "lucide.briefcase-business")
        case .books: Image(icon: "lucide.book-marked")
        }
    }

    var blurb: String {
        switch self {
        case .progress: "Your path to ready: what to do next, your level and your practice streak."
        case .path: "The five stages to ready, as a map."
        case .questions: "Browse and study technical interview questions and answers by topic."
        case .coach: "Work through a topic with a coach who asks questions, pushes on weak spots, and explains when you're stuck."
        case .resume: "Create, refine, and export your recruiting resume."
        case .networking: "Manage contacts, firms, and follow-ups."
        case .applications: "Track every application: each bank’s status, dates, posting and notes."
        case .books: "Your book library is empty."
        }
    }

    /// On the iPhone tab bar; the rest sit under Explore.
    var isTab: Bool {
        switch self {
        case .progress, .questions, .coach: true
        case .path, .resume, .networking, .applications, .books: false
        }
    }

    /// The iPhone tab bar's order, before Explore and Search: Home in the centre as the key action
    /// (clemente, 2026-10-16). The iPad and Mac sidebar keep the web's order, Home first.
    static let phoneTabs: [Page] = [.coach, .questions, .progress]
}
