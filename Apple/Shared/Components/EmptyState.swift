import SwiftUI

// The app's one empty, no-result and not-connected layout (senior review finding 10, "native
// chrome, web content"): the system's `ContentUnavailableView` filled with the web's icon, title,
// message and buttons, in the app's type and color tokens. Books, Resume Builder and Networking's
// opening and recovery state, the Coach's not-connected state and the no-result lists use it.

/// The app's one empty, no-result and not-connected layout: the system's `ContentUnavailableView`
/// with the web's icon (an SF Symbol or the Coach mark, colored by the caller with the web's
/// token), its exact title and message, any detail the web shows under the message, and the web's
/// buttons in their web styles. The title is a VoiceOver header, read before the message and then
/// the actions. It centers in the space it's given, and scrolls when its content is taller (AX5).
struct EmptyState<Icon: View, Detail: View, Actions: View>: View {
    let title: String
    let message: String?
    let titleStyle: EmptyStateTitle
    let icon: Icon
    let detail: Detail
    let actions: Actions

    init(
        _ title: String,
        message: String? = nil,
        titleStyle: EmptyStateTitle = .list,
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
                    .font(titleStyle.font)
                    .tracking(titleStyle.tracking)
                    .foregroundStyle(titleStyle.color)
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

/// The web's three empty-state titles.
enum EmptyStateTitle {
    /// A list with nothing in it: 22 pt semibold Ink.
    case list
    /// A page that can't open: the web's `text-2xl font-semibold` (24 pt) Ink, as the Coach and
    /// Resume Builder's not-connected and opening states (CoachWorkspace.tsx:115,
    /// ResumeBuilder.tsx:146).
    case page
    /// The placeholder page's line: `text-sm font-medium` (14 pt) Ink Strong, as Books
    /// (PlaceholderPage.tsx:23).
    case placeholder

    var font: Font {
        switch self {
        case .list: .inter(.semibold, size: 22, relativeTo: .title2)
        case .page: .inter(.semibold, size: 24, relativeTo: .title2)
        case .placeholder: .inter(.medium, size: 14, relativeTo: .body)
        }
    }

    var tracking: CGFloat { self == .list ? -0.015 * 22 : 0 }
    var color: Color { self == .placeholder ? .inkStrong : .ink }
}
