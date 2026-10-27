import Foundation
import Testing
@testable import WSPPrep

// Break-it, area 1 (Shell and navigation). Router-level breaks that need no UI.

@MainActor struct BreakItShellRouterTests {
    private let list = QuestionView(topic: "Accounting")

    /// BREAKS: opening a question that is already the Questions stack's top screen only selects the
    /// tab, even when that screen has moved on in place (the question page's Next), so the student
    /// who taps ACC-1 (Home's Recent, Search, a coach link) lands on ACC-2.
    /// STEPS: open ACC-1; press Next (`replaceInPlace` to ACC-2); `open` ACC-1 again.
    /// EXPECTED: the screen showing is ACC-1. The web's `navigate` only does nothing for the address
    /// already showing (src/lib/router.ts:27, `to === current()`), and the address showing is ACC-2
    /// after Next (a replace), so /questions/ACC-1 is a real navigation.
    /// SUSPECT: Apple/Platform/Navigation.swift:143-149 (`open`: compares the pushed route with
    /// `paths.last`, ignoring `inPlace`).
    @Test func openingTheQuestionPushedBeforeNextShowsThatQuestion() {
        let router = Router()
        let pushed = Route.question(number: "ACC-1", list: list)
        router.open(pushed)
        router.replaceInPlace(pushed, with: .question(number: "ACC-2", list: list))
        #expect(router.shownPaths[.questions]?.last == .question(number: "ACC-2", list: list))

        router.open(pushed)
        #expect(router.shownPaths[.questions]?.last == pushed, "open(ACC-1) left the screen showing ACC-2")
    }

    /// BREAKS: a link to the question that was pushed (and has since moved on with Next) leaves the
    /// screen on the later question: `openLink` sets `paths` to an equal array, so nothing is
    /// rebuilt and `inPlace` still maps ACC-1 to ACC-2.
    /// STEPS: openLink /questions/ACC-1; Next (`replaceInPlace`); openLink the same address again.
    /// EXPECTED: the window shows ACC-1: on the web the address after Next is /questions/ACC-2, so the
    /// link's address is a real navigation (src/lib/router.ts:27; FEATURES SH-36).
    /// SUSPECT: Apple/Platform/Routes.swift:331-338 (`openLink`) with Navigation.swift:107-113
    /// (`paths` didSet keeps `inPlace` while the top route is equal).
    @Test func aLinkToTheQuestionPushedBeforeNextShowsThatQuestion() throws {
        let router = Router()
        let link = DeepLinks.Location("/questions/ACC-1?list=yours&topic=accounting")
        router.openLink(link, in: .empty)
        let pushed = try #require(router.paths[.questions]?.last)
        guard case .question(_, let view, _) = pushed else {
            Issue.record("the link did not open a question")
            return
        }
        router.replaceInPlace(pushed, with: .question(number: "ACC-2", list: view))

        router.openLink(link, in: .empty)
        #expect(router.shownPaths[.questions] == [pushed], "the link left the window on the question Next moved to")
    }

    /// BREAKS: the Home destination's own shortcut (⌘1, or the sidebar row) pressed while the study
    /// plan's dialog is open leaves the dialog open. `goToPage(.progress)` from Progress empties the
    /// stack but never touches `showsPlan`, and the page assignment is to the same value so
    /// `page.didSet` doesn't close it either.
    /// STEPS: open /progress?plan; goToPage(.progress).
    /// EXPECTED: the plan is closed. The web's goToPage navigates to the bare /progress, and the plan
    /// is the address's `?plan` (src/lib/lastPlace.ts:40-44: `page === from` navigates to
    /// `PAGE_PATH[page]`; Routes.swift:328-329 "any other address closes it").
    /// SUSPECT: Apple/Platform/LastPlace.swift:37-40 (`goToPage`, the `next == page` branch).
    @Test func goingToHomeFromHomeClosesThePlan() {
        let router = Router()
        router.openLink(DeepLinks.Location("/progress?plan"), in: .empty)
        #expect(router.page == .progress)
        #expect(router.showsPlan)

        router.goToPage(.progress)
        #expect(!router.showsPlan, "⌘1 behind the plan dialog left it open")
    }
}
