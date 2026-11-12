import SwiftUI

// The AI Coach breadcrumb (src/components/shared/Breadcrumb.tsx; SH-42, SH-43, M-32) as the system
// navigation bar, on every width. The web draws a back box, then AI Coach / Chat, or AI Coach /
// Study / where you are, with the screen's own controls after it.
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

}

private struct CoachBreadcrumbModifier<Trailing: View>: ViewModifier {
    let mode: CoachMode
    let current: String?
    let subtitle: String?
    let hasTrailing: Bool
    let trailing: Trailing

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
        if hasTrailing {
            ScreenControls { trailing }
        }
        if let newConversation, mode != .ask {
            NewConversationItem(action: { newConversation() }, spaced: hasTrailing)
        }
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
