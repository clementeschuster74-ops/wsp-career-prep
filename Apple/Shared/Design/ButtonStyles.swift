import SwiftUI

/// The web's four pill buttons (src/components/shared/buttons.ts) as the system's buttons, in the
/// web's colours and type: Ink Strong and Prep Cyan filled (`.borderedProminent`), the hairline
/// one (`outlineButton()`) and the bare one (`.borderless`), all capsules. Disabled, hover, press
/// and focus are the system's. They take the large control size: on iPhone and iPad the web's 44 pt
/// touch target (the bare one, which has no sizes, gets a 44 pt minimum), on the Mac toward the
/// web's 36 pt pill (`h-9`) where the regular bezel sits under it (P-62). A caller can set another
/// size inside the modifier.
///
///     Button("Start a mock interview", action: start).pillButton(.brand)
enum PillKind: Sendable {
    /// Ink Strong fill: the main action.
    case primary
    /// Prep Cyan fill: the key action in a flow (start, send, reveal).
    case brand
    /// The quiet actions beside them: Ink on Surface inside a hairline.
    case secondary
    /// No fill at rest (Edit goals, Cancel, Stop for now).
    case quiet
    /// Prep Cyan text, no fill: a section's one trailing action (Add, View all, Practice, Skip).
    case tertiary
}

/// The redesign's two pill heights (Figma "Pill v2"): Large 52 for a screen's main action at the
/// bottom, Compact 44 everywhere else. iPhone and iPad only; the Mac keeps the system sizes.
enum PillSize: Sendable {
    case large, compact
}

extension View {
    /// One of the pill buttons. See `PillKind`. On iPhone and iPad they are the 2026-10-29
    /// redesign's pills (Ink, Prep Cyan or Row fill, 17 pt labels, 52 or 44 tall); on the Mac the
    /// system's button styles in the web's colours.
    func pillButton(_ kind: PillKind, size: PillSize = .compact) -> some View {
        modifier(PillButtonModifier(kind: kind, size: size))
    }
}

private struct PillButtonModifier: ViewModifier {
    let kind: PillKind
    let size: PillSize

    func body(content: Content) -> some View {
        #if os(iOS)
        content.buttonStyle(PillStyle(kind: kind, size: size))
        #else
        mac(content)
        #endif
    }

    private func mac(_ content: Content) -> some View {
        styled(content)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            // Medium for the filled kinds, regular for the others, at the label size, as on the web.
            .font(.inter(kind == .primary || kind == .brand ? .medium : .regular, size: TextStyle.label.size, relativeTo: .footnote))
    }

    @ViewBuilder private func styled(_ content: Content) -> some View {
        switch kind {
        case .primary: content.buttonStyle(Prominent(foreground: .onInk)).tint(.inkStrong)
        // Page, not white: white on the dark theme's lighter green fails contrast.
        case .brand: content.buttonStyle(Prominent(foreground: .page)).tint(.brand)
        case .secondary: content.outlineButton()
        case .quiet:
            #if os(iOS)
            content.buttonStyle(TouchTargetBorderless()).tint(.cardBody)
            #else
            content.buttonStyle(.borderless).tint(.cardBody)
            #endif
        case .tertiary: content.buttonStyle(.borderless).tint(.brand)
        }
    }
}

#if os(iOS)
/// The redesign's pill (Figma "Pill v2"): Ink Strong or Prep Cyan fill with a 17 pt semibold label,
/// Row fill with a 17 pt medium label, or text only (quiet in Card Body, tertiary in Prep Cyan).
/// Full capsule, 52 or 44 tall, 44 pt wide at least; pressed dims, disabled fades to 40%.
private struct PillStyle: ButtonStyle {
    let kind: PillKind
    let size: PillSize

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let filled = kind == .primary || kind == .brand || kind == .secondary
        configuration.label
            .textStyle(kind == .primary || kind == .brand ? .title : .bodyMedium)
            .multilineTextAlignment(.center)
            .foregroundStyle(foreground)
            .padding(.horizontal, filled ? (size == .large ? 24 : 18) : 8)
            .padding(.vertical, 8)
            .frame(minWidth: 44, minHeight: size == .large ? 52 : 44)
            .background(fill, in: Capsule())
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }

    private var foreground: Color {
        switch kind {
        case .primary: .onInk
        case .brand: .page
        case .secondary: .ink
        case .quiet: .cardBody
        case .tertiary: .brand
        }
    }

    private var fill: Color {
        switch kind {
        case .primary: .inkStrong
        case .brand: .brand
        case .secondary: .row
        case .quiet, .tertiary: .clear
        }
    }
}
#endif

/// The system's `.borderedProminent` with the label's color set inside the label: the Mac's
/// prominent bezel draws its own white text over a `foregroundStyle` from outside, which is 1.4:1
/// on the dark theme's light Brand (polish P-05).
private struct Prominent: PrimitiveButtonStyle {
    let foreground: Color

    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label.foregroundStyle(foreground)
        }
        .buttonStyle(.borderedProminent)
    }
}

/// The shape of `outlineButton`: the web's pill, its 8 pt box (`rounded-lg`: the bank's toggle
/// and Filters boxes, the drill's option rows), or the composer's 44 pt circle (AIComposer.css).
enum OutlineShape: Sendable {
    case capsule, box, circle
}

extension View {
    /// The web's outlined control (buttons.ts `secondaryButton`, the bank's boxes, the drill's
    /// option rows) around the label of the system's borderless button, so press, hover and
    /// keyboard focus stay the system's; disabled is the web's half opacity. Ink on Surface inside
    /// a 1 pt `border` hairline, or `fill` instead of Surface while it's on (a pressed toggle, an
    /// open menu); text the label colors itself keeps its color. At least 44 pt on iPhone and iPad,
    /// the web's touch rule; on the Mac the web's 36 pt pill, or its 28 pt chip at
    /// `.controlSize(.small)`. The circle is 44 pt everywhere with no fill unless given, and
    /// disabled it is the web's Muted icon with no fill (AIComposer.css:109), not half opacity.
    ///
    ///     Toggle(isOn: $weak) { Label("Weak", systemImage: "triangle") }
    ///         .toggleStyle(.button)
    ///         .outlineButton(.box, fill: weak ? .weak.opacity(0.1) : nil, border: .controlBorder)
    func outlineButton(
        _ shape: OutlineShape = .capsule, fill: Color? = nil, border: Color = .cardBorderHover,
        foreground: Color = .ink
    ) -> some View {
        buttonStyle(OutlineButtonStyle(shape: shape, fill: fill, border: border, foreground: foreground))
    }
}

private struct OutlineButtonStyle: PrimitiveButtonStyle {
    let shape: OutlineShape
    let fill: Color?
    let border: Color
    let foreground: Color

    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            OutlineLabel(
                label: configuration.label, shape: shape, fill: fill, border: border, foreground: foreground
            )
        }
        .buttonStyle(.borderless)
    }
}

private struct OutlineLabel<L: View>: View {
    let label: L
    let shape: OutlineShape
    let fill: Color?
    let border: Color
    let foreground: Color

    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        switch shape {
        case .capsule: outlined(Capsule(), sides: 14)
        case .box: outlined(RoundedRectangle(cornerRadius: 8), sides: 12)
        case .circle: round
        }
    }

    private var round: some View {
        label
            .foregroundStyle(isEnabled ? foreground : .muted)
            .frame(width: 44, height: 44)
            .background(isEnabled ? fill ?? .clear : .clear, in: Circle())
            .overlay { Circle().strokeBorder(border) }
            .contentShape(Circle())
    }

    private func outlined(_ outline: some InsettableShape, sides: CGFloat) -> some View {
        let small = controlSize == .small || controlSize == .mini
        return label
            .foregroundStyle(foreground)
            // `px-3.5` for the pill, `px-3` for the box, `px-2.5` for a chip.
            .padding(.horizontal, small ? 10 : sides)
            #if os(iOS)
            .frame(minWidth: 44, minHeight: 44)
            #else
            .frame(minHeight: small ? 28 : 36)
            #endif
            .background(fill ?? .surface, in: outline)
            .overlay { outline.strokeBorder(border) }
            .contentShape(outline)
            // The web's `disabled:opacity-50`.
            .opacity(isEnabled ? 1 : 0.5)
    }
}

#if os(iOS)
/// The system's `.borderless` button with the 44 pt touch target: that style ignores
/// `controlSize`, so the label inside the system button gets the minimum size and a full-rect hit
/// shape (senior review on 4292150). Look, press and pointer hover stay the system's.
private struct TouchTargetBorderless: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
    }
}
#endif

#Preview("System pills") {
    VStack(spacing: 16) {
        Button("Start a mock interview") {}.pillButton(.brand)
        Button("Check answer") {}.pillButton(.primary)
        Button("Show solution") {}.pillButton(.secondary)
        Button("Edit goals") {}.pillButton(.quiet)
        Button("View all") {}.pillButton(.tertiary)
        Button("Get started") {}.pillButton(.primary, size: .large)
        Button("Check answer") {}.pillButton(.primary).disabled(true)
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.page)
}

/// A Duolingo button (owner 2026-10-31): the Brand pill on a darker lip of its own color, sinking
/// onto it while pressed, with a light tap. The label is Title in Page on Brand, as the Brand
/// pill's. Disabled, it goes flat Tab with Muted words on a Card Border lip. Home's Start mock is
/// one, at 44 pt; the welcome's main action another, at the large pill's 52.
struct ChunkyButtonStyle: ButtonStyle {
    var height: CGFloat = 44
    /// The second action beside a Brand one: a Prep Cyan tint face, Prep Cyan words and lip, and a
    /// card's corners instead of a capsule (it stands among Home's cards).
    var secondary = false

    func makeBody(configuration: Configuration) -> some View {
        ChunkyButton(configuration: configuration, height: height, secondary: secondary)
    }

    private struct ChunkyButton: View {
        let configuration: ButtonStyleConfiguration
        let height: CGFloat
        let secondary: Bool

        private var shape: AnyShape {
            secondary ? AnyShape(RoundedRectangle(cornerRadius: Corner.card, style: .continuous)) : AnyShape(Capsule())
        }

        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        private let lip: CGFloat = 4

        var body: some View {
            let pressed = configuration.isPressed && enabled
            configuration.label
                .textStyle(.title)
                .foregroundStyle(!enabled ? Color.muted : secondary ? .brand : .page)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .frame(minHeight: height)
                .background(!enabled ? Color.tab : secondary ? Color.brand.opacity(0.16) : .brand, in: shape)
                .background(secondary ? Color.surface : .clear, in: shape)
                .contentShape(shape)
                .offset(y: pressed ? lip : 0)
                .padding(.bottom, lip)
                .background(alignment: .bottom) {
                    // The lip: the face's height, a lip lower; Brand a quarter darker.
                    shape
                        .fill(!enabled ? Color.cardBorder : secondary ? Color.brand.opacity(0.5) : .brand)
                        .overlay(shape.fill(.black.opacity(enabled && !secondary ? 0.25 : 0)))
                        .padding(.top, lip)
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: pressed)
                .sensoryFeedback(.impact(weight: .light), trigger: pressed) { _, now in now }
        }
    }
}
