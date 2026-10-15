import SwiftUI

// The web's placeholder page (src/components/home/PlaceholderPage.tsx) for a destination with
// nothing to show yet: the page title with its icon, then a dashed card with the icon, the message
// and the destination's blurb (RB-14). Books is the only destination that uses it today: the shell
// draws `PlaceholderPage(page: .books, message: "No books loaded")` (App.tsx:292-298, RB-13).
// Sizes come from the rendered web, where `.app-workspace h1` (index.css:192-202) overrides the
// component's own classes: the title is 28 px semibold at -0.035em (TextStyle.headline) with a
// 25 px brand-colored icon; the column is 1120 px wide (index.css:188).
//
// iPhone presentation, against the web at 375 px: nothing moves. The web's phone top bar and menu
// become the system navigation bar (with More's back button, as Books is a row under More) and the
// tab bar. The contract gives the navigation bar the web's breadcrumb, not the page heading, so the
// in-page heading stays, with its icon, exactly as at 375 px; the bar keeps `page.label` as the
// screen's title (back-button history, VoiceOver) without drawing it a second time. The web's
// 375 px spacing is kept: 12 pt gutter, 24 pt above the heading (index.css:2307-2312).
// iPad and Mac follow Laptop L: no navigation bar on iOS, the workspace gutter
// clamp(28, 3.5% of the width, 64) and 47 pt above the heading.
// At large Dynamic Type sizes the page scrolls; the card's text wraps inside its 384 pt measure.

/// A destination's placeholder: its title row, then the dashed card with `message` and the
/// destination's blurb.
struct PlaceholderPage: View {
    let page: Page
    var message: String = "Coming soon"

    @Environment(\.isRegularWidth) private var regular
    @State private var width: CGFloat = 0
    @ScaledMetric(relativeTo: .title) private var titleIcon: CGFloat = 25
    @ScaledMetric(relativeTo: .body) private var cardIcon: CGFloat = 28

    /// Explicit, because the private state above would make the memberwise init file-private and
    /// the shell builds this page from AppShell.swift.
    init(page: Page, message: String = "Coming soon") {
        self.page = page
        self.message = message
    }

    /// The web's workspace gutter: 12 pt on phones, clamp(28px, 3.5vw, 64px) wider.
    private var gutter: CGFloat { regular ? min(64, max(28, width * 0.035)) : 12 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                heading
                card
            }
            .frame(maxWidth: 1120, alignment: .leading)
            .padding(.top, regular ? 47 : 24)
            .padding(.bottom, 64)
            .padding(.horizontal, gutter)
            .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(.page)
        .navigationTitle(page.label)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar(regular ? .hidden : .automatic, for: .navigationBar)
        #endif
    }

    private var heading: some View {
        HStack(spacing: 12) {
            Image(systemName: page.symbol)
                .font(.system(size: titleIcon))
                .foregroundStyle(.brand)
                .accessibilityHidden(true)
            Text(page.label)
                .textStyle(.headline)
                .foregroundStyle(.inkStrong)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var card: some View {
        VStack(spacing: 0) {
            Image(systemName: page.symbol)
                .font(.system(size: cardIcon))
                .foregroundStyle(.iconMuted)
                .accessibilityHidden(true)
            Text(message)
                .font(.custom(TextStyle.Weight.medium.postScriptName, size: 14, relativeTo: .subheadline))
                .foregroundStyle(.inkStrong)
                .padding(.top, 12)
            Text(page.blurb)
                .font(.custom(TextStyle.Weight.regular.postScriptName, size: 12.5, relativeTo: .footnote))
                .foregroundStyle(.cardBody)
                .frame(maxWidth: 384)
                .padding(.top, 4)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 24)
        .padding(.vertical, 64)
        .frame(maxWidth: .infinity)
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.cardBorderHover, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        PlaceholderPage(page: .books, message: "No books loaded")
    }
}
