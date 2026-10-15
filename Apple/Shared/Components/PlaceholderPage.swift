import SwiftUI

// The web's placeholder page (src/components/home/PlaceholderPage.tsx) for a destination with
// nothing to show yet: the page title with its icon, then a dashed card with the icon, the message
// and the destination's blurb (RB-14). Books is the only destination that uses it today: the shell
// draws `PlaceholderPage(page: .books, message: "No books loaded")` (App.tsx:292-298, RB-13).
// The web's in-page title row (28 px semibold with a 25 px brand icon) is not drawn: the page's
// name is the system navigation bar's title instead (below). The column is 1120 px wide
// (index.css:188).
//
// This file also holds `EmptyState`, the app's one empty and not-connected layout (senior review
// finding 10, "native chrome, web content"): the system's `ContentUnavailableView` filled with the
// web's icon, title, message and buttons, in the app's type and color tokens. Books' card,
// Resume Builder and Networking's opening and recovery state, and the Coach's not-connected state
// all use it.
//
// What moved and why: the web's phone top bar and its in-page heading become the system
// navigation bar on every width, titled `page.label` ("Books"), because Apple's guidelines keep the
// system bar, its back button and its title on every screen (native spec chrome rule 3, "Back
// works everywhere", and Appendix C N18: an in-page heading that only repeats the page's name
// becomes the bar title). The bar used to be hidden at regular width and its title removed on
// iPhone so the heading could stay; now the bar shows the title and the duplicate heading is gone.
//
// iPhone presentation, against the web at 375 px: Books is pushed over More with the inline title
// "Books", the system back button (and edge swipe) to More, and the tab bar. The web's 375 px
// spacing is kept: 12 pt gutter, 24 pt top (index.css:2307-2312). The dashed card fills the rest
// of the screen so the empty state centers under the bar.
// iPad and Mac: a sidebar destination with the system bar and the inline title "Books" (the Mac's
// window title), the workspace gutter clamp(28, 3.5% of the width, 64), 47 pt top, and the card at
// its own height in the page column, where the web's sits.
// At large Dynamic Type sizes the page scrolls; the card's text wraps inside its 384 pt measure.
//
// Native touches: the system navigation bar with the page's title on every width; the card's
// contents are the system empty-state layout (`ContentUnavailableView`) inside the web's own dashed
// outline; VoiceOver reads the card's title as a header, then the message.

/// A destination's placeholder: the dashed card with `message` and the destination's blurb, under
/// the system bar titled with the destination's name.
struct PlaceholderPage: View {
    let page: Page
    var message: String = "Coming soon"

    @Environment(\.isRegularWidth) private var regular
    @State private var size: CGSize = .zero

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
            card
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
        #endif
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
    /// The title's style where the web uses a page heading (`.headline`, the not-connected pages'
    /// 28 pt); nil is the web's 22 pt empty-state title.
    let titleStyle: TextStyle?
    let icon: Icon
    let detail: Detail
    let actions: Actions

    init(
        _ title: String,
        message: String? = nil,
        titleStyle: TextStyle? = nil,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder detail: () -> Detail = { EmptyView() },
        @ViewBuilder actions: () -> Actions = { EmptyView() }
    ) {
        self.title = title
        self.message = message
        self.titleStyle = titleStyle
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
                    .font(titleStyle?.font ?? .inter(.semibold, size: 22, relativeTo: .title2))
                    .tracking(titleStyle?.tracking ?? -0.015 * 22)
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
                        .font(.inter(.regular, size: 14, relativeTo: .body))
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
