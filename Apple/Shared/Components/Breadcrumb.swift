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
//             SessionSheetButton(…)
//         }
//
// What moved and why:
// - Back: the system back button. It pops one level, which is one of the web's crumbs (a study
//   session back to the Study library, a mock back to Mock interviews), and its long-press menu
//   lists the stack back to the start screen. A system Back that reaches the start screen sets the
//   remembered place and type, as the web's Back (`openStart`) does. Changed from the web, whose
//   Back always jumps to the start screen (owner question 15's default, changed for Apple's
//   guidelines).
// - "AI Coach": the AI Coach tab (iPhone) or sidebar item (iPad, Mac), which opens the start
//   screen as it was left. The middle "Study" crumb, a second link to the start screen, folds into
//   Back and its long-press list.
// - Title: where you are (`current`), or the place ("Chat") on Ask's chat; inline on iOS (these are
//   pushed screens), the window title on the Mac. `subtitle` (the mock's round counter) is the
//   window subtitle on the Mac and the principal item's second line on iOS.
// - Mock interviews: the Mock chip sits in the bar's principal slot. On iOS it carries the title
//   (and subtitle) after it, since a principal item takes the title's place; the chip is icon only
//   on iPhone, as at 430 px and below on the web, and shows "Mock" on iPad. On the Mac the window
//   title already names the page, so the chip stands alone, with its word.
// - The screen's own bar controls (`trailing`) go to the primary-action slot (trailing on iOS, the
//   toolbar's leading edge after Back on the Mac).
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
    func coachBreadcrumb<Trailing: View>(
        _ mode: CoachMode,
        current: String? = nil,
        subtitle: String? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        modifier(CoachBreadcrumbModifier(mode: mode, current: current, subtitle: subtitle, trailing: trailing()))
    }

    func coachBreadcrumb(_ mode: CoachMode, current: String? = nil) -> some View {
        coachBreadcrumb(mode, current: current) { EmptyView() }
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
    let trailing: Trailing

    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(Router.self) private var router
    /// iPhone: the top bar's New conversation, on every AI Coach screen (nil elsewhere).
    @Environment(\.shellNewConversation) private var newConversation
    /// This screen's depth in the AI Coach stack, read when it shows.
    @State private var depth = 0
    /// `Router.backPops` when it showed: a system Back since then is what took it away.
    @State private var pops = 0

    private var title: String { current ?? BreadcrumbCopy.place(mode) }
    private var stackDepth: Int { router.paths[.coach]?.count ?? 0 }

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #else
            // iOS draws the subtitle in the principal item, which takes the title's place.
            .navigationSubtitle(subtitle ?? "")
            #endif
            .toolbar { items }
            .onAppear {
                depth = stackDepth
                pops = router.backPops
            }
            .onDisappear {
                // Popped off the stack by the system back button from directly above the start
                // screen (deeper, Back pops to a screen that remembers nothing): the start screen
                // opens on this mode's place and type, as the web's Back (`openStart`) leaves it.
                // Not when the stack was emptied otherwise (the AI Coach tab's `goToStart`, a
                // link), nor when the Mac shell unbuilds a hidden destination (the path is kept).
                if CoachBreadcrumbRules.backReachedStart(
                    depth: depth, nowDepth: stackDepth, popsThen: pops, popsNow: router.backPops)
                {
                    remember()
                }
            }
    }

    @ToolbarContentBuilder private var items: some ToolbarContent {
        if mode == .mock {
            ToolbarItem(placement: .principal) { principal }
        }
        ToolbarItemGroup(placement: .primaryAction) { trailing }
        if let newConversation, mode != .ask {
            NewConversationItem(action: newConversation)
        }
    }

    @ViewBuilder private var principal: some View {
        #if os(iOS)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                BreadcrumbModeChip(mode: mode, showsWord: isRegularWidth)
                    .fixedSize()
                Text(title)
                    .textStyle(.title)
                    .foregroundStyle(.inkStrong)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            if let subtitle {
                Text(verbatim: subtitle)
                    .font(.custom(TextStyle.Weight.regular.postScriptName, size: 12.5, relativeTo: .caption))
                    .foregroundStyle(.muted)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        #else
        BreadcrumbModeChip(mode: mode, showsWord: true)
            .fixedSize()
        #endif
    }

    /// `openStart`'s remembered choices without its navigation (the pop already went there).
    private func remember() {
        CoachMode.coachTab.set(mode == .ask ? .chat : .sessions)
        if let type = CoachMode.SessionType(rawValue: mode.rawValue) { CoachMode.sessionType.set(type) }
    }
}

/// When a screen leaving the AI Coach stack was popped by the system Back onto the start screen.
enum CoachBreadcrumbRules {
    /// `depth` and `popsThen` are the stack's depth and `Router.backPops` when the screen showed;
    /// `nowDepth` and `popsNow` are read as it goes. True only for a Back pop (the count moved and
    /// the stack shrank) from directly above the start screen.
    static func backReachedStart(depth: Int, nowDepth: Int, popsThen: Int, popsNow: Int) -> Bool {
        depth <= 1 && nowDepth < depth && popsNow != popsThen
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
            Image(systemName: mode.symbol)
                .font(.system(size: icon, weight: .medium))
                .accessibilityHidden(true)
            if showsWord {
                Text(BreadcrumbCopy.chipWord(mode))
                    .font(.custom(TextStyle.Weight.medium.postScriptName, size: 12.5, relativeTo: .footnote))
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
    @Previewable @State var router = Router()
    NavigationStack {
        ScrollView {
            Text(verbatim: "")
        }
        .coachBreadcrumb(.mock, current: "Technical · Valuation · 8 questions", subtitle: "Round 1 of 4 · 1 of 12")
    }
    .environment(router)
}
