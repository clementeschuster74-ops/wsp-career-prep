import SwiftUI

/// src/lib/lastPlace.ts: each destination remembers the last screen open in it (a question, a study
/// session, a filtered list), so leaving through the tab bar or the sidebar and coming back picks
/// up where the student was (SH-05). Choosing the destination they're already in goes to its top
/// level instead, scrolled to the top (SH-41).
///
/// The web keeps one address per section in tab-session storage. Natively `Router` already keeps
/// each destination's whole stack and the Question Bank's list state for the window, and
/// DeepLinks' `restoresNavigation()` keeps them in scene storage across launches (SD-41), without
/// the running drill as here. So this file only adds the web's sidebar click, `goToPage`, and the
/// scroll back to the top it does.
///
/// iPhone layout: nothing is drawn here. The web's sidebar items become the bottom tab bar (and
/// Explore's rows); a tab tap is `goToPage`, so tapping the selected tab again pops to its root and
/// scrolls it to the top, as the system tab bar does elsewhere on iOS and as the web's re-click
/// does. iPad and Mac: the web's sidebar rows call the same function.
///
/// What differs from the web on purpose: coming back to a destination keeps the scroll its screen
/// was left at (the screen was never closed, as in any tab bar app); the web reopens the page and
/// scrolls to 0. Only going to a destination's top level scrolls to the top.
extension Router {
    /// lastPlace.ts `goToPage(page, from)` as App.tsx's sidebar calls it: the tab bar's and the
    /// sidebar's action for a destination. Call this, not `select(_:)`.
    /// - AI Coach always opens on its start screen (SH-06, `CoachMode.goToStart`).
    /// - The destination already showing goes to its top level: its stack emptied, the plan's
    ///   dialog closed and, for Questions, the list the bare /questions shows (your list, no
    ///   filters, off the Sets tab).
    /// - Another destination reopens on its last screen, but a drill that was running there isn't
    ///   restarted: the question shows with its drill closed (the draft stays in `DraftStore`).
    ///   Paper LBO is a screen inside Questions (`Route.page`), so it is where Questions was left.
    func goToPage(_ next: Page) {
        if next == .coach {
            CoachMode.goToStart(self)
            ScrollToTop.shared.request(.coach, in: self)
            return
        }
        if next == page {
            paths[next] = []
            // The bare address closes the plan's dialog (lastPlace.ts:40-44).
            showsPlan = false
            if next == .questions { questionView = QuestionView() }
            ScrollToTop.shared.request(next, in: self)
        } else if let path = paths[next], Self.rebuildsHiddenPages || path.map(\.reopened) != path {
            // Only a running drill rewrites the stack, to the screens as they show now. On the Mac,
            // which rebuilds the destination, so does a screen that moved on in place (the question
            // page's Next): it comes back on the question it showed, not the one first opened.
            let shown = shownPaths[next, default: path].map(\.reopened)
            if shown != path { paths[next] = shown }
        }
        page = next
    }

    /// iPad and the Mac build only the destination showing (AppShell's `RegularShell`), so one they
    /// come back to is rebuilt from its stack; iPhone's tabs keep every visited one alive while hidden.
    static var rebuildsHiddenPages: Bool {
        #if os(macOS)
        true
        #else
        UIDevice.current.userInterfaceIdiom == .pad
        #endif
    }
}

private extension Route {
    /// lastPlace.ts drops `drill` from the address it remembers.
    var reopened: Route {
        if case .question(let number, let list, true) = self { return .question(number: number, list: list) }
        return self
    }
}

// MARK: - Back to the top (SH-41)

/// Requests to bring a destination's root screen back to its top, the web's `window.scrollTo(0, 0)`
/// after a sidebar click. Kept by window (its `Router`) and destination, so a request in one Mac or
/// iPad window never scrolls another. Memory only.
@MainActor @Observable final class ScrollToTop {
    static let shared = ScrollToTop()

    /// Requests so far, by window and destination; a screen scrolls up when its count changes.
    private var counts: [ObjectIdentifier: [Page: Int]] = [:]

    func request(_ page: Page, in router: Router) {
        counts[ObjectIdentifier(router), default: [:]][page, default: 0] += 1
    }

    func count(_ page: Page, in router: Router) -> Int {
        counts[ObjectIdentifier(router)]?[page] ?? 0
    }
}

extension View {
    /// Scrolls this destination's root screen to the top when `goToPage` takes the student to its
    /// top level. The shell applies it to each destination's root screen, inside its
    /// `NavigationStack`, below `.environment(router)`. A screen that binds its own
    /// `ScrollPosition` reads `ScrollToTop.shared.count(_:in:)` itself instead.
    func scrollsToTop(_ page: Page) -> some View {
        modifier(ScrollToTopOnRequest(page: page))
    }
}

private struct ScrollToTopOnRequest: ViewModifier {
    let page: Page
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = ScrollPosition(edge: .top)

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onChange(of: ScrollToTop.shared.count(page, in: router)) {
                // With Reduce Motion the screen jumps to the top instead of scrolling there.
                if reduceMotion {
                    position.scrollTo(edge: .top)
                } else {
                    withAnimation(Motion.navigation) { position.scrollTo(edge: .top) }
                }
            }
    }
}
