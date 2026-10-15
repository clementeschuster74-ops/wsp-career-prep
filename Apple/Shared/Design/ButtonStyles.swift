import SwiftUI

/// The web's four pill buttons (src/components/shared/buttons.ts) as the system's buttons, in the
/// web's colours and type: Ink Strong and Bankers' Green filled (`.borderedProminent`), the hairline
/// one (Surface filled, inside the web's Card Border Hover hairline) and the bare one
/// (`.borderless`), all capsules. Disabled, hover, press and focus are the system's. On iPhone and
/// iPad they are the large control size, the web's 44 pt touch target (the bare one, which has no
/// sizes, gets a 44 pt minimum); the Mac keeps the system size. A caller can set another size
/// inside the modifier.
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
        case .secondary:
            content.buttonStyle(.borderedProminent).tint(.surface).foregroundStyle(.ink)
                .overlay { Capsule().strokeBorder(.cardBorderHover).allowsHitTesting(false) }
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
