import SwiftUI

/// The app's named motion, from DESIGN.md and the `--motion-*` tokens in src/index.css. Every
/// spring is interruptible and never overshoots. With Reduce Motion on, `Motion.resolved` turns
/// any of them into a short crossfade, and views use `Motion.transition` so nothing travels.
enum Motion {
    /// Pushes, zooms and page changes.
    static let navigation = Animation.smooth(duration: 0.35)
    /// Toggles, marks and selection: snappy, with the bounce taken out.
    static let control = Animation.snappy(duration: 0.25, extraBounce: -0.15)
    /// Hover and press colors, exits (120ms).
    static let feedback = Animation.spring(duration: 0.12, bounce: 0)
    /// Sliding indicators, menus, small entrances (180ms).
    static let reveal = Animation.spring(duration: 0.18, bounce: 0)
    /// Height changes: an answer opening, a section expanding (220ms).
    static let disclosure = Animation.spring(duration: 0.22, bounce: 0)
    /// A data mark easing to a new value (320ms).
    static let morph = Animation.spring(duration: 0.32, bounce: 0)
    /// A data mark's first appearance (480ms).
    static let grow = Animation.spring(duration: 0.48, bounce: 0)

    static let crossfade = Animation.easeInOut(duration: 0.2)

    static func resolved(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? crossfade : animation
    }

    /// A change made with no animation of its own, inside any animation around it; a view's own
    /// `.animation(_:value:)` still runs (a chevron turning).
    @MainActor static func instantly(_ change: () -> Void) {
        withAnimation(nil, change)
    }

    /// An entrance that rises a little, or only fades with Reduce Motion on.
    static func transition(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 8))
    }
}

extension View {
    /// Content dropping into room that opened at once: uncovered from its top down as it settles a
    /// little lower, over the morph spring; only fading in with Reduce Motion on. For a List row,
    /// whose cell can't ease to a new height: animated, iOS draws the grown row half its growth
    /// lower with the rows under it gone, then slides it back.
    func dropReveal() -> some View {
        modifier(DropReveal())
    }

    /// Animates changes of `value` with `animation`, crossfading instead when Reduce Motion is on.
    func motion(_ animation: Animation, value: some Equatable) -> some View {
        modifier(MotionModifier(animation: animation, value: value))
    }
}

private struct DropReveal: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        let open = shown || reduceMotion
        content
            .offset(y: open ? 0 : -12)
            .opacity(shown ? 1 : 0)
            // Wider than the content, so focus rings at its sides aren't cut.
            .mask(alignment: .top) {
                Rectangle().scaleEffect(x: 1, y: open ? 1 : 0, anchor: .top).padding(.horizontal, -8)
            }
            .onAppear {
                withAnimation(Motion.resolved(Motion.morph, reduceMotion: reduceMotion)) { shown = true }
            }
    }
}

private struct MotionModifier<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: V

    func body(content: Content) -> some View {
        content.animation(Motion.resolved(animation, reduceMotion: reduceMotion), value: value)
    }
}
