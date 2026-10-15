import SwiftUI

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

    let kind: Kind

    func makeBody(configuration: Configuration) -> some View {
        PillButton(kind: kind, configuration: configuration)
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
    let configuration: ButtonStyleConfiguration

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    var body: some View {
        // Pointer hover (Mac, iPad) and a finger's press both show the hover state.
        let lit = isEnabled && (hovering || configuration.isPressed)
        configuration.label
            .labelStyle(PillLabelStyle(spacing: kind == .quiet ? 4 : 6))
            .textStyle(.label)
            .multilineTextAlignment(.center)
            .foregroundStyle(textColor(lit))
            .padding(.horizontal, kind == .quiet ? 10 : 14)
            .padding(.vertical, 6)
            // At least as wide as tall, so a one-word label still gets the full target.
            .frame(minWidth: minHeight, minHeight: minHeight)
            .background { pill(lit) }
            .contentShape(.capsule)
            .opacity(isEnabled ? 1 : 0.5)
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

#Preview {
    VStack(spacing: 16) {
        Button("Start a mock interview") {}.buttonStyle(.brand)
        Button("Check answer") {}.buttonStyle(.primary)
        Button("Show solution") {}.buttonStyle(.secondary)
        Button("Edit goals") {}.buttonStyle(.quiet)
        Button("Stop for now") {}.buttonStyle(.quiet).disabled(true)
        Button("Check answer") {}.buttonStyle(.primary).disabled(true)
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.page)
}
