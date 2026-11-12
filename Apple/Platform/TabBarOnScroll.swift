import SwiftUI

// iPhone: scrolling down a long page hides the tab bar entirely, so the page has the whole screen;
// scrolling back up, or reaching the top, brings it back (owner, 2026-10-23: "remove the bottom
// bar" as the page scrolls; the system's minimized bar left a button floating over the page).
// Never under VoiceOver, whose swipes scroll the page without the student seeing the bar go.
// iPad and the Mac have a sidebar and no tab bar.

/// When the bar hides and shows, as plain values.
enum TabBarScroll {
    /// How far the page moves one way before the bar follows, so a wobble doesn't flip it.
    static let travel: CGFloat = 24

    /// The bar's next state for the page scrolled to `y`, and where the scroll last turned: hidden
    /// once the page has moved `travel` down from there, shown once it has moved `travel` back up,
    /// and always shown near the top.
    static func next(hidden: Bool, turn: CGFloat, y: CGFloat) -> (hidden: Bool, turn: CGFloat) {
        if y <= travel { return (false, y) }
        if hidden {
            let top = max(turn, y)
            return top - y > travel ? (false, y) : (true, top)
        }
        let bottom = min(turn, y)
        return y - bottom > travel ? (true, y) : (false, bottom)
    }
}

extension View {
    /// On a tab's scrolling page: the tab bar hides as the page scrolls down and comes back as it
    /// scrolls up (`TabBarScroll`). Put it on the scroll view itself.
    func hidesTabBarOnScroll() -> some View {
        #if os(iOS)
        modifier(TabBarOnScroll())
        #else
        self
        #endif
    }
}

#if os(iOS)
private struct TabBarOnScroll: ViewModifier {
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var hidden = false
    @State private var turn: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in
                let next = TabBarScroll.next(hidden: hidden, turn: turn, y: y)
                turn = next.turn
                guard next.hidden != hidden else { return }
                withAnimation(Motion.resolved(Motion.navigation, reduceMotion: reduceMotion)) { hidden = next.hidden }
            }
            // Under VoiceOver the bar stays: a scroll it can't see shouldn't take the tabs away.
            .tabBarHidden(!regular && hidden && !voiceOver)
    }
}
#endif
