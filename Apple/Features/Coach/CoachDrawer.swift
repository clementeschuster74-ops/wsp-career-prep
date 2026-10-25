#if os(iOS)
import SwiftUI
import UIKit

// The AI Coach's Chats drawer on iPhone, after ChatGPT's iOS app (owner, 2026-10-23: "as similar as
// possible to ChatGPT in terms of UX and icons, keep our color scheme"; Design canvas, "AI Coach,
// after ChatGPT"). The bar's leading sidebar button, or a swipe from the screen's left edge on the
// empty chat or a conversation, slides it in from the left over the app, under a scrim; the sidebar
// button, a tap on the scrim, a swipe back or VoiceOver's escape closes it. It
// replaces the Chats sheet. iPad and the Mac keep the system sidebar, which is ChatGPT's drawer
// there too.
//
// Top to bottom, mapped onto what the Coach has (ChatGPT's piece → here):
// - "ChatGPT ⌄", search, sidebar → "Coach" (no chevron: there is nothing to switch), Search (the
//   Search tab, which already finds chats, study sessions and mocks), the sidebar button closing it.
// - New chat, highlighted while the empty chat shows → New chat (the shell's New conversation).
// - Scheduled, Library, Plugins, Explore → Study sessions and Mock interviews, the Coach's two
//   libraries.
// - Projects and their folders → Pinned and History, the sidebar's lists (chats, drills, study
//   sessions and mocks, newest first): History shows eight, then Show more.
// - A chat row's "…" and pin → the web Coach's Share, Rename and Delete in "…", and a pin button
//   (Pin chat, or Unpin chat in Pinned); the row's long press has all four. The open chat and New
//   chat on the empty chat sit on Row Tint, ChatGPT's neutral highlight.
// - The profile at the foot → Profile and settings, as the iPad sidebar's foot.

extension EnvironmentValues {
    /// Opens the AI Coach's Chats drawer: set on iPhone's AI Coach tab; nil where the system sidebar
    /// is the drawer (iPad and Mac).
    @Entry var openCoachDrawer: OpenCoachDrawer? = nil
}

/// The drawer's open action. Always equal, so the screens reading it don't redraw while a drag
/// redraws the shell (a bare closure compares unequal every time).
struct OpenCoachDrawer: Equatable {
    let open: () -> Void

    func callAsFunction() { open() }

    static func == (_: Self, _: Self) -> Bool { true }
}

/// ChatGPT's sidebar button, leading in the AI Coach's bar.
struct CoachDrawerItem: ToolbarContent {
    let open: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(action: open) {
                // Ink, as ChatGPT's bar: Prep Cyan stays for where you are and the key action.
                Image(systemName: "sidebar.left").foregroundStyle(.inkStrong)
            }
            .accessibilityLabel("Show chats")
            .help("Show chats")
        }
    }
}

/// ChatGPT's top-right corner on the empty chat: Temporary chat, a dashed bubble that turns into
/// a checked one while on. A temporary chat isn't saved to the history.
struct TemporaryChatItem: ToolbarContent {
    let on: Bool
    let toggle: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button(action: toggle) {
                Image(icon: on ? "lucide.message-circle-check" : "lucide.message-circle-dashed")
                    .foregroundStyle(.inkStrong)
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel("Temporary chat")
            .accessibilityValue(on ? "On" : "Off")
            .help(on ? "Turn off temporary chat" : "Temporary chat: not saved to your history")
        }
    }
}

/// Wraps the iPhone shell: the drawer sliding over it under a scrim.
struct CoachDrawerHost<Content: View>: View {
    /// A swipe from the left edge opens it (the AI Coach's empty chat and conversation, where no
    /// system Back owns that edge).
    let edgeSwipe: Bool
    let onOpenLesson: (String) -> Void
    let newConversation: () -> Void
    @ViewBuilder let content: Content

    @State private var isOpen = false
    @State private var width: CGFloat = 0
    /// The finger's travel while dragging: positive opening, negative closing.
    @State private var drag: CGFloat = 0
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var panel: CGFloat { CoachDrawer.panelWidth(width) }
    private var progress: CGFloat { CoachDrawer.progress(open: isOpen, drag: drag, width: panel) }

    var body: some View {
        content
            .environment(\.openCoachDrawer, OpenCoachDrawer { set(true) })
            .overlay {
                Color.black.opacity(Token.scrimOpacity * progress)
                    .ignoresSafeArea()
                    .allowsHitTesting(isOpen)
                    .onTapGesture { set(false) }
                    .gesture(closing)
                    .accessibilityHidden(true)
            }
            // The drawer slides over the screen, as ChatGPT's: the screen stays, its top-right
            // button showing beside the drawer (owner, 2026-10-24).
            .accessibilityHidden(isOpen)
            .overlay(alignment: .leading) {
                if edgeSwipe && !isOpen {
                    Color.clear
                        .frame(width: 20)
                        .contentShape(.rect)
                        .gesture(opening)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .leading) {
                if isOpen || drag > 0 {
                    CoachDrawer(close: { set(false) }, onOpenLesson: onOpenLesson, newConversation: newConversation)
                        .frame(width: panel)
                        .offset(x: reduceMotion ? 0 : -panel * (1 - progress))
                        .opacity(reduceMotion ? progress : 1)
                        .simultaneousGesture(closing)
                        .transition(.identity)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            // Any navigation (a row, a link, another tab) lands on its screen with the drawer gone.
            .onChange(of: router.navigations) { if isOpen { set(false) } }
            .sensoryFeedback(.impact(weight: .light), trigger: isOpen)
    }

    private func set(_ open: Bool) {
        // The keyboard goes as the drawer comes, as in ChatGPT; the draft stays.
        if open { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
        withAnimation(Motion.resolved(Motion.morph, reduceMotion: reduceMotion)) {
            isOpen = open
            drag = 0
        }
    }

    private var opening: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { drag = max(0, $0.translation.width) }
            .onEnded { settle($0) }
    }

    /// Mostly sideways drags only, so the drawer's list still scrolls.
    private var closing: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard isOpen, abs(value.translation.width) > abs(value.translation.height) else { return }
                drag = min(0, value.translation.width)
            }
            .onEnded { value in
                guard isOpen, drag != 0 else { return }
                settle(value)
            }
    }

    private func settle(_ value: DragGesture.Value) {
        set(CoachDrawer.settles(open: isOpen, predicted: value.predictedEndTranslation.width, width: panel))
    }
}

/// The drawer's content. See the file's header.
struct CoachDrawer: View {
    let close: () -> Void
    let onOpenLesson: (String) -> Void
    let newConversation: () -> Void

    @Environment(Router.self) private var router
    @Environment(CoachBridge.self) private var bridge
    @Environment(ChatModel.self) private var model
    @Environment(ProgressStore.self) private var progress
    @Environment(ChatStore.self) private var chatStore
    @Environment(RoleStore.self) private var roleStore
    @Environment(\.content) private var content

    @State private var showAll = false
    @State private var renaming: ChatTarget?
    @State private var deleting: ChatTarget?
    @AccessibilityFocusState private var titleFocused: Bool
    @ScaledMetric(relativeTo: .body) private var icon: CGFloat = 22

    var body: some View {
        let lists = currentLists
        let recents = Self.shown(lists.recents, all: showAll)
        VStack(spacing: 0) {
            header
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    place("New chat", icon: "lucide.square-pen", selected: router.paths[.coach, default: []].isEmpty) {
                        CoachMode.inPlace { newConversation() }
                    }
                    place("Study sessions", icon: "lucide.book-open", selected: router.paths[.coach]?.last == SessionLists.library) {
                        router.open(SessionLists.library)
                    }
                    place("Mock interviews", icon: "lucide.users-round", selected: router.paths[.coach]?.last == .mockHome) {
                        router.open(.mockHome)
                    }
                    if !lists.pinned.isEmpty {
                        sectionTitle("Pinned")
                        rows(lists.pinned)
                    }
                    if !recents.isEmpty {
                        sectionTitle("History")
                        rows(recents)
                        if recents.count < lists.recents.count {
                            Button { showAll = true } label: {
                                Text("Show more")
                                    .font(.inter(.regular, size: 16, relativeTo: .body))
                                    .foregroundStyle(.muted)
                                    .padding(.horizontal, 12)
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    if lists.pinned.isEmpty && lists.recents.isEmpty {
                        Text(Sidebar.Panel.history.empty)
                            .font(.inter(.regular, size: 15, relativeTo: .subheadline))
                            .foregroundStyle(.cardBody)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 12)
                            .padding(.top, 20)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 4)
                .padding(.bottom, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
            // The profile at the foot in the system's bottom bar, so the list fades under it
            // instead of being cut at a line (the Whole Words Rule).
            .safeAreaBar(edge: .bottom, spacing: 0) {
                ProfileButton(inSidebar: true, asSheet: true)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 6)
            }
        }
        // The keyboard (Rename's field) slides over the drawer rather than squeezing it.
        .ignoresSafeArea(.keyboard)
        .background(.sidebar, ignoresSafeAreaEdges: .all)
        .overlay(alignment: .trailing) {
            Rectangle().fill(.sidebarBorder).frame(width: 1).ignoresSafeArea()
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close() }
        .chatActionDialogs(renaming: $renaming, deleting: $deleting)
        .onAppear { titleFocused = true }
        .motion(Motion.disclosure, value: showAll)
    }

    // MARK: Pieces

    /// ChatGPT's header: the title, then Search and the sidebar button (closing it) as plain 44 pt
    /// icons. The drawer covers the screen's own sidebar button, so only one shows.
    private var header: some View {
        HStack(spacing: 0) {
            Text("Coach")
                .font(.inter(.semibold, size: 22, relativeTo: .title2))
                .tracking(-0.3)
                .foregroundStyle(.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
                .frame(maxWidth: .infinity, alignment: .leading)
            headerButton("lucide.search", label: "Search chats") {
                close()
                router.searching = true
            }
            headerButton("sidebar.left", label: "Close chats", action: close)
        }
        .padding(.leading, 22)
        .padding(.trailing, 8)
        .frame(minHeight: 52)
    }

    private func headerButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(icon: symbol)
                .font(.system(size: icon, weight: .regular))
                .foregroundStyle(.inkStrong)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .hoverEffect(.highlight)
        .accessibilityLabel(label)
        .help(label)
    }

    /// New chat and the libraries: a 22 pt icon and the name in 17 pt, the current one on Row Tint,
    /// as ChatGPT's neutral highlight (owner, 2026-10-23: no blue blocks).
    private func place(_ title: String, icon symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            close()
            action()
        } label: {
            HStack(spacing: 14) {
                Image(icon: symbol)
                    .font(.system(size: icon, weight: .regular))
                    .foregroundStyle(.inkStrong)
                    .frame(width: icon)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.inter(.regular, size: 17, relativeTo: .body))
                    .foregroundStyle(.inkStrong)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(selected ? Color.row : .clear, in: .rect(cornerRadius: 14, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .hoverEffect(.highlight)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.inter(.medium, size: 14, relativeTo: .footnote))
            .foregroundStyle(.muted)
            .padding(.horizontal, 12)
            .padding(.top, 20)
            .frame(minHeight: 32, alignment: .bottomLeading)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func rows(_ rows: [Sidebar.Row]) -> some View {
        ForEach(rows) { row in
            let active = isActive(row)
            let chat = ChatTarget(id: row.itemId, title: row.title)
            HStack(spacing: 0) {
                Button {
                    close()
                    open(row)
                } label: {
                    Text(row.title)
                        .font(.inter(.regular, size: 16, relativeTo: .body))
                        .foregroundStyle(active ? Color.inkStrong : .ink)
                        // Whole titles, wrapped (DESIGN.md's Whole Words Rule), where ChatGPT cuts
                        // them with "…".
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 10)
                        .padding(.leading, 12)
                        .padding(.trailing, row.kind == .chat ? 0 : 12)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityAddTraits(active ? [.isSelected] : [])
                if row.kind == .chat {
                    Menu {
                        ChatActionItems(chat: chat, renaming: $renaming, deleting: $deleting)
                    } label: {
                        rowIcon("lucide.ellipsis", color: .muted)
                    }
                    .menuStyle(.button)
                    .buttonStyle(.borderless)
                    .menuIndicator(.hidden)
                    // Ink menu icons, as ChatGPT's; Delete keeps the system's destructive red.
                    .tint(.inkStrong)
                    .accessibilityLabel("More actions for \(row.title)")
                    Button { pin(row) } label: {
                        rowIcon(row.pinned ? "lucide.pin-off" : "lucide.pin", color: row.pinned ? .inkStrong : .iconFaint)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(row.pinned ? "Unpin \(row.title)" : "Pin \(row.title)")
                }
            }
            .background(active ? Color.row : .clear, in: .rect(cornerRadius: 12, style: .continuous))
            .tint(.inkStrong)
            .contextMenu {
                if row.kind == .chat {
                    ChatActionItems(chat: chat, pin: (row.pinned, { pin(row) }), renaming: $renaming, deleting: $deleting)
                }
            }
        }
    }

    private func rowIcon(_ symbol: String, color: Color) -> some View {
        Image(icon: symbol)
            .font(.system(size: 18, weight: .regular))
            .foregroundStyle(color)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
    }

    // MARK: State

    private var currentLists: (pinned: [Sidebar.Row], recents: [Sidebar.Row]) {
        let study = HistorySearch.studyHistory(progress.state, in: content).map {
            Sidebar.Row(kind: .study, itemId: $0.id, title: $0.title, at: $0.at)
        }
        let mocks = HistorySearch.mockHistory(progress.state).map {
            Sidebar.Row(kind: .mock, itemId: $0.id, title: $0.title, at: $0.at)
        }
        return Sidebar.lists(
            chats: Sidebar.chatRows(chatStore.chats), study: study, mocks: mocks,
            drills: Sidebar.drillRows(roleStore.role, progress.state.drills, in: content),
            phone: false, kept: nil, limit: .max
        )
    }

    /// The open conversation, study session or mock.
    private func isActive(_ row: Sidebar.Row) -> Bool {
        let top = router.paths[.coach]?.last
        if row.kind == .chat { return top == .chat && model.threadId == row.itemId }
        return Sidebar.isActive(row, page: router.page, top: top)
    }

    /// A chat opens in place of what the AI Coach shows, as ChatGPT's do; the others open as the
    /// sidebar opens them.
    private func open(_ row: Sidebar.Row) {
        guard row.kind == .chat else {
            Sidebar.open(row, router: router, bridge: bridge, openLesson: onOpenLesson, catalog: content)
            return
        }
        CoachMode.inPlace {
            router.paths[.coach] = []
            bridge.openCoach(.thread(id: row.itemId))
        }
    }

    private func pin(_ row: Sidebar.Row) {
        bridge.pinCoachChat(row.itemId, !row.pinned)
    }

    // MARK: Rules (pinned by CoachDrawerTests)

    /// ChatGPT's drawer leaves a strip of the chat showing: 82% of the window, at most 340 pt.
    nonisolated static func panelWidth(_ window: CGFloat) -> CGFloat {
        min(340, (window * 0.82).rounded())
    }

    /// How far open it is, 0 to 1, following a drag.
    nonisolated static func progress(open: Bool, drag: CGFloat, width: CGFloat) -> CGFloat {
        guard width > 0 else { return open ? 1 : 0 }
        return min(1, max(0, (open ? 1 : 0) + drag / width))
    }

    /// Whether a drag that ends leaves it open: where the flick would carry it, past halfway.
    nonisolated static func settles(open: Bool, predicted: CGFloat, width: CGFloat) -> Bool {
        (open ? width : 0) + predicted > width / 2
    }

    /// The edge opens it on the AI Coach's empty chat and its top-level conversation only; deeper
    /// screens keep the system Back swipe.
    nonisolated static func edgeSwipes(_ path: [Route]) -> Bool {
        path.isEmpty || CoachMode.isTopLevelChat(path)
    }

    /// History's first eight, or all of them after Show more.
    nonisolated static func shown(_ recents: [Sidebar.Row], all: Bool) -> [Sidebar.Row] {
        all ? recents : Array(recents.prefix(8))
    }
}
#endif
