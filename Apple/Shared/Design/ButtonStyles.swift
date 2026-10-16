import SwiftUI

/// The web's four pill buttons (src/components/shared/buttons.ts) as the system's buttons, in the
/// web's colours and type: Ink Strong and Bankers' Green filled (`.borderedProminent`), the hairline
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
    /// Bankers' Green fill: the key action in a flow (start, send, reveal).
    case brand
    /// The quiet actions beside them: Ink on Surface inside a hairline.
    case secondary
    /// No fill at rest (Edit goals, Cancel, Stop for now).
    case quiet
}

extension View {
    /// One of the web's pill buttons on the system's button styles. See `PillKind`.
    func pillButton(_ kind: PillKind) -> some View {
        modifier(PillButtonModifier(kind: kind))
    }
}

private struct PillButtonModifier: ViewModifier {
    let kind: PillKind

    func body(content: Content) -> some View {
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
        }
    }
}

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
        Button("Check answer") {}.pillButton(.primary).disabled(true)
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.page)
}
