import SwiftUI

// The AI Coach breadcrumb (src/components/shared/Breadcrumb.tsx; SH-42, SH-43, M-32) as the system
// navigation bar, on every width. The web draws a back box, then AI Coach / Chat, or AI Coach /
// Study / Mock (mock interviews only) / where you are, with the screen's own controls after it.
// Natively, per Apple's guidelines ("let people swipe to navigate back"; spec chrome rule 3), the
// system bar and back button replace that row on iPhone, iPad and Mac: the bar is never hidden, the
// back button never removed, so the edge swipe works at every depth.
//
//     SessionScreen()
//         .coachBreadcrumb(.study, current: title) {
//             SessionRailButton(props) { … }
//         }
//
// What moved and why:
// - Back: the system back button. It pops one level, which is one of the web's crumbs (a study
//   session back to the Study library, a mock back to Mock interviews), and its long-press menu
//   lists the stack back to the start screen. A system Back that reaches the start screen, from any
//   depth, sets the remembered place and type, as the web's Back (`openStart`) does
//   (`Router.path(for:)`). Changed from the web, whose Back always jumps to the start screen (owner
//   question 15's default, changed for Apple's guidelines).
// - "AI Coach": the AI Coach tab (iPhone) or sidebar item (iPad, Mac), which opens the start
//   screen as it was left. The middle "Study" crumb, a second link to the start screen, folds into
//   Back and its long-press list.
// - Title: where you are (`current`), or the place ("Chat") on Ask's chat; inline on iOS (these are
//   pushed screens), the window title on the Mac. `subtitle` (the mock's round counter) is the
//   system subtitle under it on iOS and the window subtitle on the Mac.
// - Mock interviews: the Mock chip. On iOS it is a bar item after Back, so the system title and
//   subtitle keep the bar's middle (with the large content viewer at accessibility sizes); it is
//   icon only on iPhone, as at 430 px and below on the web, and shows "Mock" on iPad. On the Mac
//   the window title already names the page, so the chip sits in the principal slot, with its word.
// - The screen's own bar controls (`trailing`) sit at the bar's trailing end on every platform
//   (`ScreenControls`), where the web's top row has them.
// - New conversation (the web's phone top bar on every AI Coach page) follows them on iPhone, from
//   the shell's `shellNewConversation`, as its own glass button (`NewConversationItem`'s fixed
//   spacer keeps it out of the screen controls' group). Not on Ask's Chat, whose New chat is the
//   bar's one pencil (spec, Chat bars); New conversation is a re-tap of the AI Coach tab or ⇧⌘O.
// Nothing is dropped: every crumb's destination is the back button, its long-press list, or the
// AI Coach tab or sidebar item.
// Native touches: the system back button and edge swipe at every depth, its long-press history,
// New conversation separated from the screen's own bar items (iOS 26 toolbar grouping,
// `ToolbarSpacer`).

extension View {
    /// The AI Coach breadcrumb for this screen, as the system navigation bar. See the file's header.
    /// `trailing` is the screen's own bar controls; `showsTrailing` false leaves their slot out
    /// (no empty group) while they have nothing to show.
    func coachBreadcrumb<Trailing: View>(
        _ mode: CoachMode,
        current: String? = nil,
        subtitle: String? = nil,
        showsTrailing: Bool = true,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) -> some View {
        modifier(CoachBreadcrumbModifier(
            mode: mode, current: current, subtitle: subtitle,
            hasTrailing: showsTrailing && Trailing.self != EmptyView.self, trailing: trailing()))
    }
}

/// The copy the bar uses.
enum BreadcrumbCopy {
    /// The place Back returns to: Chat for Ask, Study for study and mock.
    static func place(_ mode: CoachMode) -> String { mode == .ask ? "Chat" : "Study" }

    /// The Mock chip's word: the first word of the mode's name ("Mock interview" → "Mock").
    static func chipWord(_ mode: CoachMode) -> String {
        mode.name.split(separator: " ").first.map(String.init) ?? mode.name
    }
}

private struct CoachBreadcrumbModifier<Trailing: View>: ViewModifier {
    let mode: CoachMode
    let current: String?
    let subtitle: String?
    let hasTrailing: Bool
    let trailing: Trailing

    @Environment(\.isRegularWidth) private var isRegularWidth
    /// iPhone: the top bar's New conversation, on every AI Coach screen (nil elsewhere).
    @Environment(\.shellNewConversation) private var newConversation

    private var title: String { current ?? BreadcrumbCopy.place(mode) }

    func body(content: Content) -> some View {
        subtitled(content.navigationTitle(title))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { items }
    }

    /// The subtitle where the screen has one. A screen passes one always or never, so the branch
    /// never flips under it.
    @ViewBuilder private func subtitled(_ view: some View) -> some View {
        if let subtitle { view.navigationSubtitle(subtitle) } else { view }
    }

    @ToolbarContentBuilder private var items: some ToolbarContent {
        if mode == .mock {
            #if os(iOS)
            ToolbarItem(placement: .topBarLeading) {
                BreadcrumbModeChip(mode: mode, showsWord: isRegularWidth)
                    .fixedSize()
            }
            // The chip is its own Brand Soft capsule, not a glass button.
            .sharedBackgroundVisibility(.hidden)
            #else
            ToolbarItem(placement: .principal) {
                BreadcrumbModeChip(mode: mode, showsWord: true)
                    .fixedSize()
            }
            #endif
        }
        if hasTrailing {
            ScreenControls { trailing }
        }
        if let newConversation, mode != .ask {
            NewConversationItem(action: newConversation, spaced: hasTrailing)
        }
    }
}

/// The Mock chip (`.wsp-crumb-mode`): the mode's icon and first word on Brand Soft, Brand text,
/// 26 pt tall, fully rounded. `showsWord` false is the web at 430 px and below: the icon alone,
/// with the word still read by VoiceOver.
private struct BreadcrumbModeChip: View {
    let mode: CoachMode
    let showsWord: Bool

    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 26
    @ScaledMetric(relativeTo: .footnote) private var icon: CGFloat = 14

    var body: some View {
        HStack(spacing: 6) {
            Image(icon: mode.symbol)
                .font(.system(size: icon, weight: .medium))
                .accessibilityHidden(true)
            if showsWord {
                Text(BreadcrumbCopy.chipWord(mode))
                    .font(.inter(.medium, size: 12.5, relativeTo: .footnote))
                    .lineLimit(1)
            }
        }
        .foregroundStyle(.brand)
        .padding(.horizontal, 10)
        .frame(minHeight: height)
        .background(.brandSoft, in: .capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(BreadcrumbCopy.chipWord(mode))
    }
}

#Preview("Mock") {
    NavigationStack {
        ScrollView {
            Text(verbatim: "")
        }
        .coachBreadcrumb(.mock, current: "Technical · Valuation · 8 questions", subtitle: "Round 1 of 4 · 1 of 12")
    }
}
