import SwiftUI

// The web's placeholder page (src/components/home/PlaceholderPage.tsx) for a destination with
// nothing to show: Books, "No books loaded" (App.tsx:292-298, RB-13). The shell draws
// `PlaceholderPage(page: .books, message: "No books loaded")`.
//
// What moved and why, on every width: the system empty state (`EmptyState`, a
// `ContentUnavailableView`) with the page's icon and the web's message, centred under the system
// bar titled "Books" (the Mac's window title). The web's in-page heading is the bar title (native
// spec chrome rule 3, Appendix C N18), and its dashed card goes: system empty states have no frame
// (spec chrome rule 13). The web's blurb under the message, "Your book library is empty.", shows on
// iPad and Mac; on iPhone it is Explore's Books row one tap before, so it isn't said twice
// (clemente's recording, 2026-10-15; web-fixes row). On iPhone the page is pushed over Explore with Back to it and the tab bar; on
// iPad and Mac it is a sidebar destination. At large Dynamic Type sizes the state scrolls.

/// A destination with nothing to show: its icon and `message`, under the system bar titled with
/// the destination's name.
struct PlaceholderPage: View {
    let page: Page
    let message: String
    /// The redesign's empty-state glyph (Figma 86): 48 pt.
    @ScaledMetric(relativeTo: .title2) private var iconSize: CGFloat = 48
    @Environment(\.isRegularWidth) private var regular

    // Explicit: the private @ScaledMetric would make the memberwise init file-private.
    init(page: Page, message: String) {
        self.page = page
        self.message = message
    }

    var body: some View {
        EmptyState(message, message: regular ? page.blurb : nil, titleStyle: .list) {
            page.icon
                .font(.system(size: iconSize))
                .foregroundStyle(.iconMuted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.page)
        .navigationTitle(page.label)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

#Preview {
    NavigationStack {
        PlaceholderPage(page: .books, message: "No books loaded")
    }
}
