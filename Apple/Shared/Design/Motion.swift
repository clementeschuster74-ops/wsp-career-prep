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

    /// An entrance that rises a little, or only fades with Reduce Motion on.
    static func transition(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 8))
    }
}

extension View {
    /// Animates changes of `value` with `animation`, crossfading instead when Reduce Motion is on.
    func motion(_ animation: Animation, value: some Equatable) -> some View {
        modifier(MotionModifier(animation: animation, value: value))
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
