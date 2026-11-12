import SwiftUI

extension View {
    /// A root page's bar that scrolled content never shows through (owner, 2026-11-11: no blur, no
    /// ghost text under the status bar): from the top of the screen to the bar's bottom edge the
    /// page's own colour, opaque, with a hairline under it once the page has scrolled. Put it on
    /// the page's scroll view. iPhone and iPad; the Mac's window toolbar keeps its own.
    func solidBar() -> some View {
        #if os(iOS)
        modifier(SolidBar())
        #else
        self
        #endif
    }
}

#if os(iOS)
/// The system's scroll edge effect, even its hard style, still shows blurred content under the
/// bar, so it is hidden and the bar given the page colour instead (a large title stays part of
/// the bar). The system draws no hairline under a coloured bar, so one is laid at the top of the
/// safe area, which is the bar's bottom edge as a large title collapses too.
private struct SolidBar: ViewModifier {
    @State private var scrolled = false

    func body(content: Content) -> some View {
        content
            .scrollEdgeEffectHidden(true, for: .top)
            .toolbarBackground(Color.page, for: .navigationBar)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 0.5 } action: { _, now in
                scrolled = now
            }
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Color.cardBorder)
                    .frame(height: 1)
                    .opacity(scrolled ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}
#endif
