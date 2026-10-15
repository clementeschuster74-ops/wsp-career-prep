import SwiftUI

// The one breadcrumb for AI Coach pages (src/components/shared/Breadcrumb.tsx; SH-42, SH-43,
// M-32): a back chevron, then AI Coach / Chat, or AI Coach / Study / Mock (mock interviews only) /
// where you are (a study session, a mock's setup, run or results, a library), always on one line
// (the current page truncates, its full text in a tooltip). Back opens the start screen on the same
// place and type (`CoachMode.openStart`); "AI Coach" opens the start screen as it was left. Anything
// else in the bar (the screen's own controls) goes after.
//
// API, picked by `@Environment(\.isRegularWidth)`:
//
//     SessionScreen()
//         .coachBreadcrumb(.study, current: title, maxWidth: .infinity, gutter: gutter) {
//             SessionSheetButton(…)
//         }
//
// - `.coachBreadcrumb(_:current:pinned:maxWidth:gutter:trailing:)` on the screen's root. Regular
//   width (iPad, Mac): hides the system navigation bar (iOS) and the system back button, and with
//   `pinned` (the default; the web's `.mock-stage > .wsp-breadcrumb` sticky bar and the study
//   session's fixed column) draws `Breadcrumb` above the content in a `.page` top inset, 12 pt
//   below the top (the stages' `pt-3`), `maxWidth` wide and centered (820 for mock stages, the
//   web's `max-w-[820px]`), `gutter` in from each side. Compact width (iPhone): the system
//   navigation bar instead, see below; `trailing` goes in the bar's primary-action slot.
// - `Breadcrumb(_:current:trailing:)` alone, for a screen whose breadcrumb scrolls with the page
//   on the web (MockHome, the mock results): place it at the top of the scrolling column and call
//   `.coachBreadcrumb(…, pinned: false)` on the root for the navigation bar. It draws nothing at
//   compact width, so it can be placed unconditionally.
//
// iPhone presentation, against the web at 375 px: the web's in-page breadcrumb row becomes the
// system navigation bar, the contract's shell rule (section 4). At 375 px the web already drops
// "AI Coach /" (the chevron stands for it) and shows the Mock type as its icon only; natively:
// - Back: the system back button at every depth, so the edge swipe always works (Apple's
//   guidelines: "let people swipe to navigate back"). It pops one level, which is one of the web's
//   crumbs (a study session back to the Study library, a mock back to Mock interviews), and its
//   long-press menu lists the stack back to the start screen. A pop that reaches the start screen
//   sets the remembered place and type, as the web's Back (`openStart`) does. Changed from the web,
//   whose Back always jumps to the start screen (owner question 15's default, changed for Apple's
//   guidelines); iPad and Mac keep the web's bar and its Back.
// - Title: where you are (`current`), or the place ("Chat") on Ask's chat, inline. The middle
//   "Study" crumb, a second link to the same start screen as Back, folds into Back.
// - Mock interviews: the Mock chip (icon only, as at 430 px and below on the web) sits before the
//   title in the bar's principal slot.
// - The screen's own bar controls (`trailing`) go to the bar's trailing (primary-action) slot.
// - New conversation (the web's phone top bar on every AI Coach page) follows them there, from
//   the shell's `shellNewConversation`, as its own glass button (`NewConversationItem`'s fixed
//   spacer keeps it out of the screen controls' group).
// - The title stays inline on these pushed screens; the tab roots carry the large titles.
// Native touches: New conversation separated from the screen's own bar items (iOS 26 toolbar
// grouping, `ToolbarSpacer`).
// Nothing is dropped: every crumb's destination is the back button, and the title is the page.
//
// Back box: 40 pt on the Mac (the web's desktop `size-10`), 44 pt on iPad (its `pointer-coarse`
// `size-11`). The crumb links get a 44 pt hit area on iPad (the web's `.touch-target`, coarse
// pointer); on the Mac they keep the web's text-sized desktop links.

/// The web's breadcrumb bar (regular width only; it draws nothing at compact width, where
/// `.coachBreadcrumb` puts the same content in the navigation bar).
struct Breadcrumb<Trailing: View>: View {
    let mode: CoachMode
    /// Left out on Ask's chat, where Chat is the page.
    var current: String?
    let trailing: Trailing

    init(_ mode: CoachMode, current: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.mode = mode
        self.current = current
        self.trailing = trailing()
    }

    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(Router.self) private var router

    var body: some View {
        if isRegularWidth {
            bar
        }
    }

    private var place: String { BreadcrumbCopy.place(mode) }

    private var bar: some View {
        HStack(spacing: 8) {
            BreadcrumbBackBox(label: "Back to \(place)") {
                CoachMode.openStart(mode, router: router)
            }
            crumbs
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        // `min-h-[52px] py-1` with border-box sizing: 52 pt in all, the padding inside it.
        .padding(.vertical, 4)
        .frame(minHeight: 52)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Breadcrumb")
    }

    private var crumbs: some View {
        HStack(spacing: 8) {
            Button("AI Coach") { CoachMode.goToStart(router) }
                .buttonStyle(CrumbLinkStyle())
                .fixedSize()
            slash
            if current != nil {
                Button(place) { CoachMode.openStart(mode, router: router) }
                    .buttonStyle(CrumbLinkStyle())
                    .fixedSize()
            } else {
                Text(place)
                    .font(BreadcrumbCopy.font(.medium))
                    .foregroundStyle(.inkStrong)
                    .lineLimit(1)
                    .accessibilityValue("Current page")
            }
            if mode == .mock {
                slash
                BreadcrumbModeChip(mode: mode, showsWord: true)
                    .fixedSize()
            }
            if let current {
                Text(current)
                    .font(BreadcrumbCopy.font(.medium))
                    .foregroundStyle(.inkStrong)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(-1)
                    .help(current)
                    .accessibilityValue("Current page")
            }
        }
    }

    private var slash: some View {
        Text(verbatim: "/")
            .font(BreadcrumbCopy.font(.regular))
            .foregroundStyle(.iconFaint)
            .accessibilityHidden(true)
    }
}

extension Breadcrumb where Trailing == EmptyView {
    init(_ mode: CoachMode, current: String? = nil) {
        self.init(mode, current: current) { EmptyView() }
    }
}

extension View {
    /// The AI Coach breadcrumb for this screen: the web's bar at regular width, the system
    /// navigation bar at compact width. See the file's header for the parameters.
    func coachBreadcrumb<Trailing: View>(
        _ mode: CoachMode,
        current: String? = nil,
        pinned: Bool = true,
        maxWidth: CGFloat = .infinity,
        gutter: CGFloat = 0,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        modifier(
            CoachBreadcrumbModifier(
                mode: mode, current: current, pinned: pinned, maxWidth: maxWidth, gutter: gutter,
                trailing: trailing()))
    }

    func coachBreadcrumb(
        _ mode: CoachMode,
        current: String? = nil,
        pinned: Bool = true,
        maxWidth: CGFloat = .infinity,
        gutter: CGFloat = 0
    ) -> some View {
        coachBreadcrumb(mode, current: current, pinned: pinned, maxWidth: maxWidth, gutter: gutter) {
            EmptyView()
        }
    }
}

/// The copy both presentations share.
enum BreadcrumbCopy {
    /// The place Back returns to: Chat for Ask, Study for study and mock.
    static func place(_ mode: CoachMode) -> String { mode == .ask ? "Chat" : "Study" }

    /// The Mock chip's word: the first word of the mode's name ("Mock interview" → "Mock").
    static func chipWord(_ mode: CoachMode) -> String {
        mode.name.split(separator: " ").first.map(String.init) ?? mode.name
    }

    /// The crumbs' text: 13.5 px, line 20 px (`text-[13.5px] leading-5`), scaling with Dynamic Type.
    static func font(_ weight: TextStyle.Weight) -> Font {
        .custom(weight.postScriptName, size: 13.5, relativeTo: .footnote)
    }
}

private struct CoachBreadcrumbModifier<Trailing: View>: ViewModifier {
    let mode: CoachMode
    let current: String?
    let pinned: Bool
    let maxWidth: CGFloat
    let gutter: CGFloat
    let trailing: Trailing

    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(Router.self) private var router
    /// iPhone: the top bar's New conversation, on every AI Coach screen (nil elsewhere).
    @Environment(\.shellNewConversation) private var newConversation
    /// This screen's depth in the AI Coach stack, read when it shows.
    @State private var depth = 0
    /// `Router.backPops` when it showed: a system Back since then is what took it away.
    @State private var pops = 0

    private var place: String { BreadcrumbCopy.place(mode) }
    private var stackDepth: Int { router.paths[.coach]?.count ?? 0 }
    /// The system back button pops to the start screen only from directly above it; deeper, it
    /// pops to the screen below, which remembers nothing.
    private var systemBackReachesStart: Bool { depth <= 1 }

    // One modifier chain for both widths, values picked by `isRegularWidth`, so a size-class
    // change (iPad Split View, Slide Over) keeps the screen's own state instead of rebuilding it.
    func body(content: Content) -> some View {
        content
            // iPad and Mac: the web's bar, pinned above the content.
            .safeAreaInset(edge: .top, spacing: 0) {
                if isRegularWidth && pinned {
                    Breadcrumb(mode, current: current) { trailing }
                        .frame(maxWidth: maxWidth)
                        .padding(.horizontal, gutter)
                        .padding(.top, 12)
                        .frame(maxWidth: .infinity)
                        .background(.page)
                }
            }
            .navigationTitle(current ?? place)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(isRegularWidth ? .hidden : .automatic, for: .navigationBar)
            #endif
            // Regular width: the web's bar is the only back control. iPhone: the system back
            // button at every depth, with its edge swipe.
            .navigationBarBackButtonHidden(isRegularWidth)
            .toolbar {
                if !isRegularWidth {
                    compactItems
                }
            }
            .onAppear {
                depth = stackDepth
                pops = router.backPops
            }
            .onDisappear {
                // Popped off the stack by the system back button: the start screen opens on this
                // mode's place and type, as the web's Back (`openStart`) leaves it. Not when the
                // stack was emptied otherwise (the AI Coach tab's `goToStart`, a link).
                if !isRegularWidth, systemBackReachesStart, stackDepth < depth, router.backPops != pops {
                    remember()
                }
            }
    }

    // MARK: iPhone: the system navigation bar

    @ToolbarContentBuilder private var compactItems: some ToolbarContent {
        if mode == .mock {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 8) {
                    BreadcrumbModeChip(mode: mode, showsWord: false)
                        .fixedSize()
                    Text(current ?? place)
                        .textStyle(.title)
                        .foregroundStyle(.inkStrong)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
        }
        ToolbarItemGroup(placement: .primaryAction) { trailing }
        if let newConversation {
            NewConversationItem(action: newConversation)
        }
    }

    /// `openStart`'s remembered choices without its navigation (the pop already went there).
    private func remember() {
        CoachMode.coachTab.set(mode == .ask ? .chat : .sessions)
        if let type = CoachMode.SessionType(rawValue: mode.rawValue) { CoachMode.sessionType.set(type) }
    }
}

/// The web's back box: a chevron in a 1 pt Control Border box, 8 pt corners, Row on hover.
private struct BreadcrumbBackBox: View {
    let label: String
    let action: () -> Void

    @State private var hovering = false

    #if os(macOS)
    private let side: CGFloat = 40
    #else
    private let side: CGFloat = 44
    #endif

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.inkStrong)
                .frame(width: side, height: side)
                .background(hovering ? Color.row : .clear, in: .rect(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(.controlBorder, lineWidth: 1)
                }
                .contentShape(.rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(label)
    }
}

/// A crumb link: Muted text, Ink Strong and underlined on hover.
private struct CrumbLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CrumbLink(configuration: configuration)
    }
}

private struct CrumbLink: View {
    let configuration: ButtonStyleConfiguration
    @State private var hovering = false

    var body: some View {
        let lit = hovering || configuration.isPressed
        configuration.label
            .font(BreadcrumbCopy.font(.regular))
            .underline(lit)
            .foregroundStyle(lit ? Color.inkStrong : .muted)
            .lineLimit(1)
            #if os(iOS)
            // The web's `.touch-target` on a coarse pointer: a 44 pt hit area centered on the link
            // "without changing how it looks", so the hit area grows and the layout doesn't (the
            // links are 20 pt tall and at least 30 pt wide).
            .padding(.vertical, 12)
            .padding(.horizontal, 7)
            .contentShape(.rect)
            .padding(.vertical, -12)
            .padding(.horizontal, -7)
            #else
            .contentShape(.rect)
            #endif
            .onHover { hovering = $0 }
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

#Preview("Regular") {
    @Previewable @State var router = Router()
    NavigationStack {
        ScrollView {
            Text(verbatim: "")
        }
        .coachBreadcrumb(.mock, current: "Technical · Valuation · 8 questions", maxWidth: 820, gutter: 28)
    }
    .environment(router)
}

#Preview("Ask") {
    @Previewable @State var router = Router()
    NavigationStack {
        ScrollView {
            Breadcrumb(.ask)
        }
        .coachBreadcrumb(.ask, pinned: false)
    }
    .environment(router)
}
