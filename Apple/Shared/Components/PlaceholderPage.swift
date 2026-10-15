import SwiftUI

// The web's placeholder page (src/components/home/PlaceholderPage.tsx) for a destination with
// nothing to show yet: the page title with its icon, then a dashed card with the icon, the message
// and the destination's blurb (RB-14). Books is the only destination that uses it today: the shell
// draws `PlaceholderPage(page: .books, message: "No books loaded")` (App.tsx:292-298, RB-13).
// Sizes come from the rendered web, where `.app-workspace h1` (index.css:192-202) overrides the
// component's own classes: the title is 28 px semibold at -0.035em (TextStyle.headline) with a
// 25 px brand-colored icon; the column is 1120 px wide (index.css:188).
//
// This file also holds `EmptyState`, the app's one empty and not-connected layout (senior review
// finding 10, "native chrome, web content"): the system's `ContentUnavailableView` filled with the
// web's icon, title, message and buttons, in the app's type and color tokens. Books' card,
// Resume Builder and Networking's opening and recovery state, and the Coach's not-connected state
// all use it.
//
// iPhone presentation, against the web at 375 px: the web's phone top bar and menu become the
// system navigation bar (with More's back button, as Books is a row under More) and the tab bar.
// The contract gives the navigation bar the web's breadcrumb, not the page heading, so the in-page
// heading stays, with its icon, exactly as at 375 px; the bar keeps `page.label` as the screen's
// title (back-button history, VoiceOver) without drawing it a second time. The web's 375 px
// spacing is kept: 12 pt gutter, 24 pt above the heading (index.css:2307-2312). The dashed card
// fills the rest of the screen so the empty state centers in the space below the heading.
// iPad and Mac follow Laptop L: no navigation bar on iOS, the workspace gutter
// clamp(28, 3.5% of the width, 64), 47 pt above the heading, and the card at its own height under
// the heading in the page column, where the web's sits.
// At large Dynamic Type sizes the page scrolls; the card's text wraps inside its 384 pt measure.
//
// Native touches: the card's contents are the system empty-state layout (`ContentUnavailableView`)
// inside the web's own dashed outline; VoiceOver reads the title as a header, then the message.

/// A destination's placeholder: its title row, then the dashed card with `message` and the
/// destination's blurb.
struct PlaceholderPage: View {
    let page: Page
    var message: String = "Coming soon"

    @Environment(\.isRegularWidth) private var regular
    @State private var size: CGSize = .zero
    @ScaledMetric(relativeTo: .title) private var titleIcon: CGFloat = 25

    /// Explicit, because the private state above would make the memberwise init file-private and
    /// the shell builds this page from AppShell.swift.
    init(page: Page, message: String = "Coming soon") {
        self.page = page
        self.message = message
    }

    /// The web's workspace gutter: 12 pt on phones, clamp(28px, 3.5vw, 64px) wider.
    private var gutter: CGFloat { regular ? min(64, max(28, size.width * 0.035)) : 12 }
    private var top: CGFloat { regular ? 47 : 24 }
    private let bottom: CGFloat = 64

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                heading
                card
            }
            .frame(maxWidth: 1120, alignment: .leading)
            // On iPhone at least the visible height, so the card can fill it; taller content
            // (AX5) still scrolls.
            .frame(minHeight: regular ? nil : max(0, size.height - top - bottom), alignment: .top)
            .padding(.top, top)
            .padding(.bottom, bottom)
            .padding(.horizontal, gutter)
            .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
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

    /// The system empty state inside the web's dashed outline (`rounded-xl border-dashed
    /// border-card-border-hover px-6 py-16`).
    private var card: some View {
        EmptyState(message, message: page.blurb) {
            Image(systemName: page.symbol).foregroundStyle(.iconMuted)
        }
        .frame(maxWidth: 384 + 48)
        .padding(.horizontal, 24)
        .padding(.vertical, 64)
        .frame(maxWidth: .infinity, maxHeight: regular ? nil : .infinity)
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.cardBorderHover, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
    }
}

// MARK: - The empty-state layout

/// The app's one empty, no-result and not-connected layout: the system's `ContentUnavailableView`
/// with the web's icon (an SF Symbol or the Coach mark, colored by the caller with the web's
/// token), its exact title and message, any detail the web shows under the message, and the web's
/// buttons in their web styles. The title is a
/// VoiceOver header, read before the message and then the actions. It centers in the space it's
/// given, and scrolls when its content is taller (AX5).
struct EmptyState<Icon: View, Detail: View, Actions: View>: View {
    let title: String
    let message: String?
    let icon: Icon
    let detail: Detail
    let actions: Actions

    init(
        _ title: String,
        message: String? = nil,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder detail: () -> Detail = { EmptyView() },
        @ViewBuilder actions: () -> Actions = { EmptyView() }
    ) {
        self.title = title
        self.message = message
        self.icon = icon()
        self.detail = detail()
        self.actions = actions()
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            content.frame(maxHeight: .infinity)
            ScrollView { content }
        }
    }

    private var content: some View {
        ContentUnavailableView {
            Label {
                Text(title)
                    .font(.custom(TextStyle.Weight.semibold.postScriptName, size: 22, relativeTo: .title2))
                    .tracking(-0.015 * 22)
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
            } icon: {
                icon.accessibilityHidden(true)
            }
        } description: {
            VStack(spacing: 16) {
                if let message {
                    // The web's `max-w-md text-sm leading-6 text-muted`.
                    Text(message)
                        .font(.custom(TextStyle.Weight.regular.postScriptName, size: 14, relativeTo: .body))
                        .lineSpacing(7)
                        .foregroundStyle(.muted)
                        .frame(maxWidth: 448)
                }
                detail
            }
        } actions: {
            VStack(spacing: 4) { actions }
        }
        .multilineTextAlignment(.center)
    }
}

#Preview {
    NavigationStack {
        PlaceholderPage(page: .books, message: "No books loaded")
    }
}
