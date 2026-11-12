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
    /// A drop-down growing open or shut (`disclosure(open:)`): long enough to be seen as it opens
    /// (owner, 2026-10-23: at 220ms it read as a jump), never past its end.
    static let drop = Animation.smooth(duration: 0.34)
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

    /// A drop-down: grows from nothing to its height over `Motion.drop` when it appears
    /// and back to nothing when `open` turns false, then calls `onClosed` so the caller can remove
    /// it. The rows under it slide with it, and what grows is uncovered from its top down. It drives
    /// its own height frame by frame, so a List row eases to its new height instead of iOS drawing
    /// the grown row half its growth lower and sliding it back (`dropReveal`). With Reduce Motion
    /// on it only fades.
    func disclosure(open: Bool, onClosed: @escaping () -> Void) -> some View {
        modifier(Disclosure(open: open, onClosed: onClosed))
    }

    /// Animates changes of `value` with `animation`, crossfading instead when Reduce Motion is on.
    func motion(_ animation: Animation, value: some Equatable) -> some View {
        modifier(MotionModifier(animation: animation, value: value))
    }

    /// A number that changes in place: its digits roll to the new value, or it only fades with
    /// Reduce Motion on. Pair it with `.monospacedDigit()` so the width holds.
    func rollingNumber() -> some View {
        modifier(RollingNumber())
    }
}

private struct RollingNumber: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.contentTransition(reduceMotion ? .opacity : .numericText())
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

private struct Disclosure: ViewModifier {
    let open: Bool
    let onClosed: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var height: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { new in
                let first = height == 0
                height = new
                // Opens once its height is known, so it grows from nothing to all of it.
                if first, open { set(true) }
            }
            .modifier(ClipHeight(height: reduceMotion ? (shown || open ? height : 0) : shown ? height : 0))
            .opacity(shown ? 1 : 0)
            .onChange(of: open) { _, open in set(open) }
    }

    private func set(_ open: Bool) {
        withAnimation(Motion.resolved(Motion.drop, reduceMotion: reduceMotion)) {
            shown = open
        } completion: {
            if !open && !shown { onClosed() }
        }
    }
}

/// A height eased frame by frame; what doesn't fit is hidden below, sparing the sides for focus
/// rings.
private struct ClipHeight: ViewModifier, Animatable {
    var height: CGFloat
    var animatableData: CGFloat {
        get { height }
        set { height = newValue }
    }

    func body(content: Content) -> some View {
        content
            .frame(height: height, alignment: .top)
            .mask(alignment: .top) { Rectangle().padding(.horizontal, -8) }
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
