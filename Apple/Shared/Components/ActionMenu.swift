import SwiftUI

/// One of an `ActionMenu`'s rows.
struct ActionMenuItem: Identifiable {
    let label: String
    /// An `Image(icon:)` name, the web's own Lucide glyph.
    let icon: String
    let action: () -> Void

    var id: String { label }
}

/// A button's menu of tertiary actions, drawn as the website's (ActionMenu.tsx), not as the
/// system's Liquid Glass menu or popover (owner, 2026-10-31: no glass, the same look as the web
/// platform): a Surface panel with a Card Border hairline, 12 pt corners and the web's
/// `shadow-lg`, 6 pt in, each row 44 pt with a 16 pt Icon Muted glyph and its words in Ink,
/// pressed on Row. It opens downward from its button, as every menu does, unless `opensUp`: a
/// button at the window's foot, as a composer pinned there, has no room under it.
///
/// It shows over the whole window with nothing behind it, so a tap anywhere outside closes it, and
/// it is modal for VoiceOver (its escape closes it, as Escape does). A chosen row acts once the
/// panel has gone, so a sheet it opens can show.
struct ActionMenu<Label: View>: View {
    let title: String
    let items: [ActionMenuItem]
    var opensUp = false
    @ViewBuilder let label: () -> Label

    @State private var open = false
    @State private var anchor: CGRect = .zero
    @State private var chosen: (() -> Void)?

    var body: some View {
        // Read here, so the cover is built with where the button is now, not where it first was.
        let at = anchor
        let button = Button(action: { toggle(true) }, label: label)
            .accessibilityLabel(Text(verbatim: title))
        #if os(iOS)
        button
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { anchor = $0 }
            .fullScreenCover(isPresented: $open, onDismiss: run) {
                ActionMenuPanel(title: title, items: items, anchor: at, opensUp: opensUp, close: choose)
                    .presentationBackground(.clear)
            }
        #else
        // The Mac's popover is a plain panel already.
        button.popover(isPresented: $open, arrowEdge: opensUp ? .bottom : .top) {
            ActionMenuRows(items: items, close: choose).padding(6).frame(minWidth: 220)
        }
        .onChange(of: open) { if !open { run() } }
        #endif
    }

    private func choose(_ action: (() -> Void)?) {
        chosen = action
        toggle(false)
    }

    private func run() {
        guard let action = chosen else { return }
        chosen = nil
        action()
    }

    /// Shows or hides the panel at once: the cover's slide would carry it up from the bottom.
    private func toggle(_ shown: Bool) {
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { open = shown }
    }
}

private struct ActionMenuPanel: View {
    let title: String
    let items: [ActionMenuItem]
    /// The button's frame in the window.
    let anchor: CGRect
    let opensUp: Bool
    /// A row's action, or nil for a tap outside.
    let close: ((() -> Void)?) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var size: CGSize = .zero
    @State private var shown = false

    var body: some View {
        // `shadow-lg`: ink at 10%, 15 pt blur, 10 pt down (black at 40% in the dark).
        let shadow = colorScheme == .dark ? Color.black.opacity(0.4) : Color.inkStrong.opacity(0.1)
        ZStack(alignment: .topLeading) {
            Color.clear
                .contentShape(.rect)
                .onTapGesture { close(nil) }
                .accessibilityHidden(true)
            ActionMenuRows(items: items, close: close)
                .padding(6)
                .frame(minWidth: 220, alignment: .leading)
                .fixedSize()
                .background(Color.surface, in: .rect(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.cardBorder))
                .shadow(color: shadow, radius: 15, y: 10)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                .offset(origin)
                .opacity(shown ? 1 : 0)
                .scaleEffect(shown || reduceMotion ? 1 : 0.96, anchor: opensUp ? .bottomTrailing : .topTrailing)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: title))
                .accessibilityAddTraits(.isModal)
        }
        .ignoresSafeArea()
        .accessibilityAction(.escape) { close(nil) }
        .onKeyPress(.escape) { close(nil); return .handled }
        .onAppear { withAnimation(.easeOut(duration: 0.15)) { shown = true } }
    }

    /// Right-aligned to the button (the web's `right-0`), 4 pt below it, or above it when it opens
    /// up; kept 8 pt inside the window's left edge.
    private var origin: CGSize {
        let x = max(8, anchor.maxX - size.width)
        let y = opensUp ? anchor.minY - 4 - size.height : anchor.maxY + 4
        return CGSize(width: x, height: y)
    }
}

/// The rows: each a 16 pt Icon Muted glyph and its words in Ink, 44 pt tall.
private struct ActionMenuRows: View {
    let items: [ActionMenuItem]
    let close: ((() -> Void)?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items) { item in
                Button { close(item.action) } label: {
                    HStack(spacing: 10) {
                        Image(icon: item.icon)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(.iconMuted)
                            .frame(width: 18)
                        Text(verbatim: item.label)
                            .font(.inter(.regular, size: 16, relativeTo: .body))
                            .foregroundStyle(.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, 12)
                    .padding(.trailing, 16)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(ActionMenuRow())
            }
        }
    }
}

/// A row pressed shows Row behind it, at 8 pt corners (the web's `hover:bg-row`).
private struct ActionMenuRow: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Color.row : .clear, in: .rect(cornerRadius: 8, style: .continuous))
    }
}
