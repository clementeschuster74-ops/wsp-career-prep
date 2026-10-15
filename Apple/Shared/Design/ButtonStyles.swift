import SwiftUI

/// The web's four pill buttons (src/components/shared/buttons.ts) as the system's buttons, in the
/// web's colours and type: Ink Strong and Bankers' Green filled (`.borderedProminent`), the hairline
/// one (`.bordered`) and the bare one (`.borderless`), all capsules. Disabled, hover, press and focus
/// are the system's. On iPhone and iPad they are the large control size, the web's 44 pt touch
/// target (the bare one, which has no sizes, gets a 44 pt minimum); the Mac keeps the system size.
/// A caller can set another size inside the modifier.
///
///     Button("Start a mock interview", action: start).pillButton(.brand)
enum PillKind: Sendable {
    /// Ink Strong fill: the main action.
    case primary
    /// Bankers' Green fill: the key action in a flow (start, send, reveal).
    case brand
    /// The quiet actions beside them.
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
            #if os(iOS)
            .controlSize(.large)
            #endif
            // Medium for the filled kinds, regular for the others, at the label size, as on the web.
            .font(.inter(kind == .primary || kind == .brand ? .medium : .regular, size: TextStyle.label.size, relativeTo: .footnote))
    }

    @ViewBuilder private func styled(_ content: Content) -> some View {
        switch kind {
        case .primary: content.buttonStyle(.borderedProminent).tint(.inkStrong).foregroundStyle(.onInk)
        // Page, not white: white on the dark theme's lighter green fails contrast.
        case .brand: content.buttonStyle(.borderedProminent).tint(.brand).foregroundStyle(.page)
        case .secondary: content.buttonStyle(.bordered).tint(.ink)
        case .quiet:
            #if os(iOS)
            content.buttonStyle(TouchTargetBorderless()).tint(.cardBody)
            #else
            content.buttonStyle(.borderless).tint(.cardBody)
            #endif
        }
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

/// The app's text buttons (src/components/shared/buttons.ts): one pill shape, sized to its label,
/// 36 pt tall on the Mac and 44 pt on iPhone and iPad (the web's touch size). A call site that
/// needs another width passes it on the label (`Text(…).frame(maxWidth: .infinity)`). The focus
/// ring follows the pill. Icon-only buttons, tabs, chips and rows are not these.
///
///     Button("Cancel", action: cancel).buttonStyle(.quiet)
struct PillButtonStyle: ButtonStyle {
    enum Kind: Sendable {
        /// Ink Strong fill: the main action.
        case primary
        /// Bankers' Green fill: the key action in a flow (start, send, reveal).
        case brand
        /// Hairline outline: the quiet actions beside them.
        case secondary
        /// No fill or outline at rest (Edit goals, Cancel, Stop for now): the same pill on hover.
        case quiet
    }

    /// How a disabled pill looks: dimmed to half (the web's `disabled:opacity-50`), or, for an
    /// action that waits on a choice (the mock card's Done), a Tab-filled pill with a Card Border
    /// outline and Muted text at full opacity.
    enum Disabled: Sendable {
        case faded, waiting
    }

    let kind: Kind
    var disabled: Disabled = .faded

    func makeBody(configuration: Configuration) -> some View {
        PillButton(kind: kind, disabledLook: disabled, configuration: configuration)
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var primary: PillButtonStyle { PillButtonStyle(kind: .primary) }
    static var brand: PillButtonStyle { PillButtonStyle(kind: .brand) }
    static var secondary: PillButtonStyle { PillButtonStyle(kind: .secondary) }
    static var quiet: PillButtonStyle { PillButtonStyle(kind: .quiet) }
}

private struct PillButton: View {
    let kind: PillButtonStyle.Kind
    let disabledLook: PillButtonStyle.Disabled
    let configuration: ButtonStyleConfiguration

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    var body: some View {
        // Pointer hover (Mac, iPad) and a finger's press both show the hover state.
        let lit = isEnabled && (hovering || configuration.isPressed)
        let waiting = !isEnabled && disabledLook == .waiting
        configuration.label
            .labelStyle(PillLabelStyle(spacing: kind == .quiet ? 4 : 6))
            .font(font)
            .multilineTextAlignment(.center)
            .foregroundStyle(waiting ? Color.muted : textColor(lit))
            .padding(.horizontal, kind == .quiet ? 10 : 14)
            .padding(.vertical, 6)
            // At least as wide as tall, so a one-word label still gets the full target.
            .frame(minWidth: minHeight, minHeight: minHeight)
            .background {
                if waiting {
                    Capsule().fill(.tab).overlay { Capsule().strokeBorder(.cardBorder, lineWidth: 1) }
                } else {
                    pill(lit)
                }
            }
            .contentShape(.capsule)
            .opacity(isEnabled || waiting ? 1 : 0.5)
            .motion(Motion.feedback, value: lit)
            // DESIGN.md's ring: 2 pt Progress Green, 3 pt outside the pill, never animated.
            .overlay {
                if isFocused {
                    Capsule().strokeBorder(.focus, lineWidth: 2).padding(-5)
                }
            }
            .focusEffectDisabled()
            .onHover { hovering = $0 }
    }

    /// The label style's size: medium for the filled kinds, regular for secondary and quiet, as on
    /// the web. The label style has no tracking, so the font is all of it.
    private var font: Font {
        switch kind {
        case .primary, .brand: TextStyle.label.font
        case .secondary, .quiet: .custom(TextStyle.Weight.regular.postScriptName, size: TextStyle.label.size, relativeTo: .footnote)
        }
    }

    private var minHeight: CGFloat {
        #if os(macOS)
        kind == .quiet ? 32 : 36
        #else
        44
        #endif
    }

    private func textColor(_ lit: Bool) -> Color {
        switch kind {
        case .primary: .onInk
        case .brand: .page
        case .secondary: .ink
        case .quiet: lit ? .inkStrong : .cardBody
        }
    }

    @ViewBuilder private func pill(_ lit: Bool) -> some View {
        switch kind {
        case .primary:
            Capsule().fill(lit ? Color.ink : Color.inkStrong)
        case .brand:
            // The web's hover:brightness-95.
            Capsule().fill(.brand).brightness(lit ? -0.05 : 0)
        case .secondary:
            Capsule().fill(lit ? Color.row : Color.surface)
                .overlay { Capsule().strokeBorder(.cardBorderHover, lineWidth: 1) }
        case .quiet:
            if lit { Capsule().fill(.row) }
        }
    }
}

/// The web's `gap-1.5` (`gap-1` for quiet) between a label's icon and its text.
private struct PillLabelStyle: LabelStyle {
    let spacing: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: spacing) {
            configuration.icon
            configuration.title
        }
    }
}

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

#Preview {
    VStack(spacing: 16) {
        Button("Start a mock interview") {}.buttonStyle(.brand)
        Button("Check answer") {}.buttonStyle(.primary)
        Button("Show solution") {}.buttonStyle(.secondary)
        Button("Edit goals") {}.buttonStyle(.quiet)
        Button("Stop for now") {}.buttonStyle(.quiet).disabled(true)
        Button("Check answer") {}.buttonStyle(.primary).disabled(true)
        Button("Done") {}.buttonStyle(PillButtonStyle(kind: .brand, disabled: .waiting)).disabled(true)
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.page)
}
