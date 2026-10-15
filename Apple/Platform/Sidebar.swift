import SwiftUI

// src/components/sidebar/Sidebar.tsx: the web's sidebar at Laptop L, as Apple's sidebar on iPad
// (regular width) and the Mac (owner, 2026-10-15): the leading column of the shell's
// `NavigationSplitView`, a system `List` in the sidebar style.
//
//     NavigationSplitView(columnVisibility: $columns) {
//         Sidebar(selection: $item, onNewConversation: newConversation, onOpenLesson: openLesson)
//     } detail: { … }
//
// Top to bottom: Home, Questions and AI Coach; "Explore" with Resume Builder, Networking and Books
// (the iPhone's Explore tab, the last destinations there too); "Chats" with Search, Pinned and
// History, each listing its latest under it (SH-11, SH-19, SH-20). New conversation is the
// sidebar's bar button (SH-13), and the student's initials beside it open Profile and settings
// (the web's footer button; on the Mac, the Settings window). Pinned and History open the web's
// flyout as a system popover beside the control (SH-26 to SH-30). Choosing a destination goes
// through the shell's selection binding to `Router.goToPage` (LastPlace.swift): another one
// reopens where the student left it, AI Coach always opens its start screen, and the one showing
// goes back to its top (SH-05, SH-06).
// The web's Demo progress button (DemoMenu.tsx) stays deferred (port-map: it loads made-up
// progress).
//
// What moved and why (web-fixes rows):
// - The web's own drawing (the 240 px wash, the sliding Bankers' Green Soft highlight, row tints,
//   the focus ring) is the system sidebar's: its selection tinted Bankers' Green, hover, focus and
//   width (240 pt to start, as on the web; the student can drag it). Only the unselected rows'
//   icons stay the web's Ink (clemente, 16:11Z); the selected row keeps the system's contrast.
// - The 56 px icon rail and its three-bar toggle are the system's hidden sidebar: its sidebar
//   button, the edge swipe on iPad and View › Hide Sidebar ⌃⌘S (SidebarCommands), kept per window
//   by the shell (SH-08, SH-46). The rail's tooltips go with it (SH-09, SH-10).
// - The logo row goes: Home is the first row, and Apple's guidelines don't title a window with the
//   app's name (SH-07). The logo stays on the welcome.
// - The profile footer is the initials in the sidebar's bar (on the Mac they open the Settings
//   window, as ⌘, does): Apple's guidelines keep critical actions out of a sidebar's foot.
// - Search is a sidebar row: the shell shows Search in the detail column with its field in the
//   toolbar, in place of the web's palette, and ⌘K selects it. Its ⌘K hint is the menu bar's
//   (Mac) and the ⌘ overlay's (iPad) (SH-12).
// - Pinned lists every pinned chat and History up to the web's 8 rows; the sidebar scrolls, in place
//   of the web's lists cut to the rows that fit (spec, Shell).
// A chat row's Pin and Unpin are its "…" button (on hover or keyboard focus on the Mac, always on
// touch screens), a swipe action and a context menu.
//
// iPhone (compact width) has no sidebar and no phone menu (SH-14 to SH-17 are replaced): the
// bottom tab bar holds the destinations, the profile is the initials on every tab root, New
// conversation is the AI Coach screens' bar button, and the Search tab shows what the phone menu
// listed under Search: up to three Pinned and three History rows under small labels, each list
// hidden when empty, with Search finding the rest (`ChatHistorySections`, list content for the
// Search tab's `List`). Moved compared with the web at 375 px: the menu's links went to the tab bar
// (one tap, always visible, instead of behind the Menu button), its short lists to the Search tab,
// where the search that finds the rest already is; a chat row's Pin and Unpin are also a swipe
// action and a context menu there, beside the row's visible "…" button.
//
// Native touches: the system sidebar, its selection and its hide button; the Pinned and History
// flyouts are system popovers; Pin and Unpin are also a swipe action and a context menu.

/// What the sidebar selects: a destination, or Search.
enum SidebarItem: Hashable, Sendable {
    case page(Page)
    case search
}

/// The sidebar column of the iPad and Mac shell. See the file's header.
struct Sidebar: View {
    /// The selected row. The shell's binding turns a choice into `Router.goToPage` or Search.
    @Binding var selection: SidebarItem?
    /// The AI Coach start on its last tab, fresh and ready to type (App.tsx `newConversation`,
    /// SH-13): the shell's, as on the web.
    let onNewConversation: () -> Void
    /// Opens a study session fresh (App.tsx `openLesson`, the web's `onOpen`, SH-22): the shell's,
    /// as CoachStartView's `onOpenLesson`.
    let onOpenLesson: (String) -> Void

    /// Explicit, because the private state below would make the memberwise init file-private and
    /// AppShell builds the sidebar from another file.
    init(
        selection: Binding<SidebarItem?>,
        onNewConversation: @escaping () -> Void,
        onOpenLesson: @escaping (String) -> Void
    ) {
        _selection = selection
        self.onNewConversation = onNewConversation
        self.onOpenLesson = onOpenLesson
    }

    @Environment(Router.self) private var router
    @Environment(CoachBridge.self) private var bridge
    @Environment(ProgressStore.self) private var progress
    @Environment(ChatStore.self) private var chatStore
    @Environment(\.content) private var content

    /// The flyout open beside its control, one at a time.
    @State private var panel: Panel?
    /// A chat just pinned or unpinned stays listed in its new list until the page changes (SH-47).
    @State private var kept: Kept?
    /// The chat whose "…" button keyboard focus follows into its new list (SH-25).
    @State private var refocus: String?
    @FocusState private var focus: Focus?

    var body: some View {
        let lists = currentLists
        List(selection: $selection) {
            SwiftUI.Section {
                ForEach(Page.allCases.filter(\.isTab), id: \.self) { destination($0) }
            }
            SwiftUI.Section("Explore") {
                ForEach(Page.allCases.filter { !$0.isTab }, id: \.self) { destination($0) }
            }
            SwiftUI.Section("Chats") {
                NavigationLink(value: SidebarItem.search) {
                    Label { rowTitle("Search") } icon: {
                        rowIcon(Image(systemName: "magnifyingglass"), for: .search)
                    }
                }
                flyout(.pinned)
                rows(lists.pinned)
                flyout(.history)
                rows(lists.recents)
            }
        }
        .listStyle(.sidebar)
        // Outline icons, as the web's sidebar draws them.
        .environment(\.symbolVariants, .none)
        // The web's 240 px to start.
        .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 320)
        .toolbar {
            NewConversationItem(action: onNewConversation)
            ToolbarSpacer(.fixed, placement: .primaryAction)
            #if os(iOS)
            ProfileBarItem(inSidebar: true)
            #else
            ToolbarItem(placement: .primaryAction) { ProfileSettingsLink() }
                .sharedBackgroundVisibility(.hidden)
            #endif
        }
        .onChange(of: router.page) { kept = nil }
        .onChange(of: chatStore.chats) { followPinned() }
    }

    // MARK: Rows

    /// A destination: its name and icon (the Coach mark for AI Coach, SH-04).
    private func destination(_ page: Page) -> some View {
        NavigationLink(value: SidebarItem.page(page)) {
            Label { rowTitle(page.label) } icon: { rowIcon(page.icon, for: .page(page)) }
        }
    }

    /// A destination's icon in the web's Ink, except in the selected row, where the system colors
    /// it against its highlight.
    @ViewBuilder private func rowIcon(_ icon: Image, for item: SidebarItem) -> some View {
        if selection == item { icon } else { icon.foregroundStyle(.ink) }
    }

    /// A row's name in the web's 15 px Inter, scaled with Dynamic Type.
    private func rowTitle(_ text: String) -> some View {
        Text(text).font(.inter(.regular, size: 15, relativeTo: .body))
    }

    /// Pinned or History: its control opens the whole list in a popover beside it. Neither title
    /// is a heading, so the sidebar's lists never come before the page's own heading.
    private func flyout(_ p: Panel) -> some View {
        Button {
            panel = p
        } label: {
            Label {
                rowTitle(p.title).foregroundStyle(.ink)
            } icon: {
                Image(systemName: p.symbol).foregroundStyle(.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        // Its own hit area, not the whole row's, as the chat rows' "…" buttons need.
        .buttonStyle(.plain)
        .popover(
            isPresented: Binding(get: { panel == p }, set: { if !$0, panel == p { panel = nil } }),
            arrowEdge: .trailing
        ) {
            ChatPanelView(
                panel: p,
                groups: Self.groups(p, chats: Self.chatRows(chatStore.chats), study: studyRows, mocks: mockRows),
                isActive: { isActive($0) }
            ) { row in
                panel = nil
                Self.open(row, router: router, bridge: bridge, openLesson: onOpenLesson)
            }
        }
    }

    /// The rows under Pinned or History.
    private func rows(_ rows: [Row]) -> some View {
        ForEach(rows) { row in
            let pin: (() -> Void)? = row.kind == .chat ? { self.pin(row) } : nil
            ChatListRow(
                row: row,
                active: isActive(row),
                open: { Self.open(row, router: router, bridge: bridge, openLesson: onOpenLesson) },
                pin: pin,
                focus: $focus
            )
            .swipeActions(edge: .trailing) {
                if let pin {
                    PinItem(pinned: row.pinned, pin: pin).tint(.brand)
                }
            }
        }
    }

    // MARK: State

    private var studyRows: [Row] {
        HistorySearch.studyHistory(progress.state, in: content).map {
            Row(kind: .study, itemId: $0.id, title: $0.title, at: $0.at)
        }
    }

    private var mockRows: [Row] {
        HistorySearch.mockHistory(progress.state).map {
            Row(kind: .mock, itemId: $0.id, title: $0.title, at: $0.at)
        }
    }

    private var currentLists: (pinned: [Row], recents: [Row]) {
        Self.lists(
            chats: Self.chatRows(chatStore.chats), study: studyRows, mocks: mockRows,
            phone: false, kept: kept?.page == router.page ? kept?.id : nil
        )
    }

    private func isActive(_ row: Row) -> Bool {
        Self.isActive(row, page: router.page, top: router.paths[.coach]?.last)
    }

    /// Pins or unpins through the Coach, keeping the chat listed and focus on its "…" button.
    private func pin(_ row: Row) {
        refocus = row.id
        kept = Kept(id: row.id, page: router.page)
        bridge.pinCoachChat(row.itemId, !row.pinned)
    }

    /// Focus follows a pinned or unpinned chat to its new "…" button; gone from both lists (deleted
    /// in the Coach), it stays where it was.
    private func followPinned() {
        guard let id = refocus else { return }
        refocus = nil
        let lists = currentLists
        if (lists.pinned + lists.recents).contains(where: { $0.id == id }) { focus = .more(id) }
    }

    private struct Kept: Equatable {
        let id: String
        let page: Page
    }
}

// MARK: - Lists (pure, pinned by SidebarTests)

extension Sidebar {
    /// One chat, study session or mock in a list. `id` is the row's identity in its list: the web's
    /// "chat <id>" for chats, and the kind and id for the others.
    struct Row: Identifiable, Hashable, Sendable {
        enum Kind: String, Hashable, Sendable {
            case chat, study, mock
        }

        let kind: Kind
        /// The chat's, lesson's or mock's own id.
        let itemId: String
        let title: String
        /// Last activity, in milliseconds since 1970.
        let at: Double
        /// A chat's pin.
        var pinned = false

        var id: String { "\(kind.rawValue) \(itemId)" }
    }

    /// A flyout: the pinned chats, or the whole history.
    enum Panel: Hashable, Sendable {
        case pinned, history

        var title: String {
            switch self {
            case .pinned: "Pinned"
            case .history: "History"
            }
        }

        /// Lucide's Pin and Clock.
        var symbol: String {
            switch self {
            case .pinned: "pin"
            case .history: "clock"
            }
        }

        var empty: String {
            switch self {
            case .pinned: "No pinned chats yet."
            case .history: "No study sessions, mock interviews or chats yet."
            }
        }
    }

    /// One labelled group of a flyout, with its rows' icon.
    struct HistoryGroup: Identifiable, Hashable, Sendable {
        let label: String
        let symbol: String
        let rows: [Row]
        var id: String { label }
    }

    /// Where keyboard focus goes after a pin: the chat's "…" button in its new list.
    enum Focus: Hashable, Sendable {
        case more(String)
    }

    nonisolated static func chatRows(_ chats: [CoachChats.Chat]) -> [Row] {
        chats.map { Row(kind: .chat, itemId: $0.id, title: $0.title, at: $0.at, pinned: $0.pinned) }
    }

    /// Pinned, then History: everything unpinned (chats, study sessions, mocks), newest first. The
    /// sidebar lists every pinned chat and History eight at most; the phone's lists (the iPhone
    /// Search tab) keep three of each. A chat just pinned or unpinned (`kept`) stays listed even
    /// past them.
    nonisolated static func lists(
        chats: [Row], study: [Row], mocks: [Row], phone: Bool, kept: String?
    ) -> (pinned: [Row], recents: [Row]) {
        func short(_ rows: [Row], _ n: Int) -> [Row] {
            rows.enumerated().filter { $0.offset < n || $0.element.id == kept }.map(\.element)
        }
        let pinned = short(chats.filter(\.pinned), phone ? 3 : .max)
        let recent = (chats.filter { !$0.pinned } + study + mocks).stableSorted { $0.at > $1.at }
        return (pinned, short(recent, phone ? 3 : 8))
    }

    /// The flyout's groups: Pinned holds the pinned chats; History the study sessions, mock
    /// interviews and unpinned chats, each newest first.
    nonisolated static func groups(_ panel: Panel, chats: [Row], study: [Row], mocks: [Row]) -> [HistoryGroup] {
        switch panel {
        case .pinned:
            [HistoryGroup(label: "Chats", symbol: "lucide.message-square-text", rows: chats.filter(\.pinned))]
        case .history:
            [
                HistoryGroup(label: "Study sessions", symbol: "book", rows: study),
                HistoryGroup(label: "Mock interviews", symbol: "lucide.messages-square", rows: mocks),
                HistoryGroup(label: "Chats", symbol: "lucide.message-square-text", rows: chats.filter { !$0.pinned }),
            ]
        }
    }

    /// The open study session or mock is marked (the web's path check); chats never are.
    nonisolated static func isActive(_ row: Row, page: Page, top: Route?) -> Bool {
        guard page == .coach, let top else { return false }
        switch (row.kind, top) {
        case (.study, .studySession(let lesson, _, _, _, _)): return lesson == row.itemId
        case (.mock, .mock(let id)): return id == row.itemId
        default: return false
        }
    }

    /// Opens a row: a chat in the Chat, a study session (fresh, through the shell's `openLesson`), a
    /// mock.
    static func open(_ row: Row, router: Router, bridge: CoachBridge, openLesson: (String) -> Void) {
        switch row.kind {
        case .chat: bridge.openCoach(.thread(id: row.itemId))
        case .study: openLesson(row.itemId)
        case .mock: router.open(.mock(id: row.itemId))
        }
    }
}

#if os(macOS)
/// The Mac's profile entry, as the initials on iPad and iPhone: the student's initials in the
/// sidebar's bar, opening the Settings window, whose first tab is Profile and settings (⌘, too).
private struct ProfileSettingsLink: View {
    @Environment(RoleStore.self) private var roleStore
    @Environment(LearnerStore.self) private var learnerStore

    var body: some View {
        let name = Student.studentName(learnerStore.learner.name)
        SettingsLink {
            ProfileAvatar(name: name)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(roleStore.role): profile and settings")
        .help("Profile and settings")
    }
}
#endif

// MARK: - Rows

/// A chat, study session or mock in the sidebar (and the iPhone Search tab): its title,
/// left-aligned, in medium Ink Strong while it's open. A chat also has a "…" button that opens Pin
/// or Unpin (on hover or keyboard focus on the Mac, always on touch screens) and the same item in
/// its context menu, with a pin mark while pinned. The list draws the row; the button keeps its own
/// hit area so the "…" button beside it gets its taps.
struct ChatListRow: View {
    let row: Sidebar.Row
    let active: Bool
    let open: () -> Void
    /// Pins or unpins; nil for study sessions and mocks.
    let pin: (() -> Void)?
    var focus: FocusState<Sidebar.Focus?>.Binding

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            Text(row.title)
                .font(.inter(active ? .medium : .regular, size: 14, relativeTo: .body))
                .foregroundStyle(active ? Color.inkStrong : .ink)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .padding(.leading, 16)
                .padding(.trailing, pin == nil ? 16 : 44)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? [.isSelected] : [])
        .overlay(alignment: .trailing) {
            if let pin { more(pin) }
        }
        .onHover { hovering = $0 }
        .modifier(PinContextMenu(row: row, pin: pin))
    }

    private func more(_ pin: @escaping () -> Void) -> some View {
        #if os(macOS)
        let showsMore = hovering || focus.wrappedValue == .more(row.id)
        #else
        let showsMore = true
        #endif
        return ZStack {
            #if os(macOS)
            if row.pinned && !showsMore {
                Image(systemName: "pin")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            }
            #endif
            Menu {
                PinItem(pinned: row.pinned, pin: pin)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect(cornerRadius: 8))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .focused(focus, equals: .more(row.id))
            .opacity(showsMore ? 1 : 0)
            .accessibilityLabel("More for \(row.title)")
        }
        .frame(width: 44, height: 44)
        .motion(Motion.feedback, value: showsMore)
    }
}

/// Pin or Unpin, with Lucide's Pin and PinOff.
private struct PinItem: View {
    let pinned: Bool
    let pin: () -> Void

    var body: some View {
        Button(action: pin) {
            Label(pinned ? "Unpin" : "Pin", systemImage: pinned ? "pin.slash" : "pin")
        }
    }
}

/// The row's context menu: the same Pin or Unpin as its "…" button, for chats only.
private struct PinContextMenu: ViewModifier {
    let row: Sidebar.Row
    let pin: (() -> Void)?

    func body(content: Content) -> some View {
        if let pin {
            content.contextMenu { PinItem(pinned: row.pinned, pin: pin) }
        } else {
            content
        }
    }
}

/// Pinned or History beside the sidebar: the whole list, grouped (History: Study sessions, Mock
/// interviews, Chats, each counted), with each row's icon and when it last moved. A lone group needs
/// no label: the panel's title says what it holds. Empty, it says so.
struct ChatPanelView: View {
    let panel: Sidebar.Panel
    let groups: [Sidebar.HistoryGroup]
    var isActive: (Sidebar.Row) -> Bool = { _ in false }
    let onChoose: (Sidebar.Row) -> Void

    @State private var height: CGFloat = 0

    var body: some View {
        let shown = groups.filter { !$0.rows.isEmpty }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(panel.title)
                    .font(.inter(.semibold, size: 15, relativeTo: .headline))
                    .foregroundStyle(.inkStrong)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 36, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                if shown.isEmpty {
                    Text(panel.empty)
                        .font(.inter(.regular, size: 13, relativeTo: .footnote))
                        .lineSpacing(13 * (1.625 - 1.21))
                        .foregroundStyle(.cardBody)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 10)
                        .padding(.top, 4)
                        .padding(.bottom, 8)
                }
                ForEach(shown) { group in
                    VStack(alignment: .leading, spacing: 0) {
                        if groups.count > 1 {
                            HStack {
                                Text(group.label)
                                Spacer(minLength: 8)
                                Text("\(group.rows.count)")
                                    .foregroundStyle(.mutedFaint)
                                    .monospacedDigit()
                            }
                            .font(.inter(.medium, size: 12, relativeTo: .caption))
                            .foregroundStyle(.muted)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 32)
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(.isHeader)
                        }
                        ForEach(group.rows) { row in
                            HistoryRow(symbol: group.symbol, row: row, active: isActive(row)) { onChoose(row) }
                        }
                    }
                    .padding(.top, 4)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(group.label)
                }
            }
            .padding(8)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 320, height: min(max(height, 52), 520))
        .presentationCompactAdaptation(.popover)
    }
}

/// One item in a flyout: its type icon, title and relative day, marked when it's open.
private struct HistoryRow: View {
    let symbol: String
    let row: Sidebar.Row
    let active: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 10) {
                Image(icon: symbol)
                    .font(.system(size: 16))
                    .foregroundStyle(.iconMuted)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                Text(row.title)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(Utils.relativeDay(row.at))
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
                    .foregroundStyle(.muted)
                    .monospacedDigit()
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .buttonStyle(PanelRowStyle(active: active))
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }
}

/// The iPhone Search tab's Pinned and History, as the web's phone menu lists them under Search:
/// up to three of each under small labels, each list hidden when empty; Search finds the rest.
/// List content: put it inside the Search tab's `List`, so a chat's Pin and Unpin also work as a
/// swipe action.
struct ChatHistorySections: View {
    /// Opens a study session fresh: the shell's `openLesson`, as the sidebar's.
    let onOpenLesson: (String) -> Void

    /// Explicit, because the private state below would make the memberwise init file-private and
    /// SearchView builds these sections from another file.
    init(onOpenLesson: @escaping (String) -> Void) {
        self.onOpenLesson = onOpenLesson
    }

    @Environment(Router.self) private var router
    @Environment(CoachBridge.self) private var bridge
    @Environment(ProgressStore.self) private var progress
    @Environment(ChatStore.self) private var chatStore
    @Environment(\.content) private var content

    @State private var kept: String?
    @State private var refocus: String?
    /// Rows on screen. A modifier on the sections would reach each one, and a section leaves when
    /// its list empties, so the tab counts as left only once no row is showing.
    @State private var showing = 0
    @FocusState private var focus: Sidebar.Focus?

    var body: some View {
        let lists = currentLists
        SwiftUI.Group {
            if !lists.pinned.isEmpty {
                SwiftUI.Section { rows(lists.pinned) } header: { header("Pinned") }
            }
            if !lists.recents.isEmpty {
                SwiftUI.Section { rows(lists.recents) } header: { header("History") }
            }
        }
        .onChange(of: chatStore.chats) {
            guard let id = refocus else { return }
            refocus = nil
            let now = currentLists
            if (now.pinned + now.recents).contains(where: { $0.id == id }) { focus = .more(id) }
        }
    }

    private var currentLists: (pinned: [Sidebar.Row], recents: [Sidebar.Row]) {
        let study = HistorySearch.studyHistory(progress.state, in: content).map {
            Sidebar.Row(kind: .study, itemId: $0.id, title: $0.title, at: $0.at)
        }
        let mocks = HistorySearch.mockHistory(progress.state).map {
            Sidebar.Row(kind: .mock, itemId: $0.id, title: $0.title, at: $0.at)
        }
        return Sidebar.lists(
            chats: Sidebar.chatRows(chatStore.chats), study: study, mocks: mocks,
            phone: true, kept: kept
        )
    }

    private func rows(_ rows: [Sidebar.Row]) -> some View {
        ForEach(rows) { row in
            let pin: (() -> Void)? = row.kind == .chat ? { self.pin(row) } : nil
            ChatListRow(
                row: row,
                active: Sidebar.isActive(row, page: router.page, top: router.paths[.coach]?.last),
                open: { Sidebar.open(row, router: router, bridge: bridge, openLesson: onOpenLesson) },
                pin: pin,
                focus: $focus
            )
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .swipeActions(edge: .trailing) {
                if let pin {
                    PinItem(pinned: row.pinned, pin: pin).tint(.brand)
                }
            }
            .onAppear { showing += 1 }
            .onDisappear {
                showing -= 1
                // The tab left: back on it, the lists are three rows again and the kept chat doesn't
                // return.
                if showing <= 0 { kept = nil }
            }
        }
    }

    private func header(_ text: String) -> some View {
        Text(text)
            .font(.inter(.medium, size: 12, relativeTo: .caption))
            .foregroundStyle(.muted)
            .textCase(nil)
            .padding(.horizontal, 16)
    }

    private func pin(_ row: Sidebar.Row) {
        refocus = row.id
        kept = row.id
        bridge.pinCoachChat(row.itemId, !row.pinned)
    }
}


// MARK: - Pieces

/// A flyout row's look: Row Tint on hover (and while open, `active`, in medium Ink Strong). The
/// focus ring is DESIGN.md's 2 pt Progress Green.
private struct PanelRowStyle: ButtonStyle {
    var size: CGFloat = 14
    var active = false

    func makeBody(configuration: Configuration) -> some View {
        PanelRowBody(style: self, configuration: configuration)
    }
}

private struct PanelRowBody: View {
    let style: PanelRowStyle
    let configuration: ButtonStyleConfiguration

    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    var body: some View {
        let lit = hovering || configuration.isPressed
        configuration.label
            .font(.inter(style.active ? .medium : .regular, size: style.size, relativeTo: .body))
            .foregroundStyle(lit || style.active ? Color.inkStrong : Color.ink)
            .background {
                if lit || style.active {
                    RoundedRectangle(cornerRadius: 8).fill(.row)
                }
            }
            .contentShape(.rect(cornerRadius: 8))
            .overlay {
                if isFocused {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(.focus, lineWidth: 2)
                }
            }
            .focusEffectDisabled()
            .onHover { hovering = $0 }
            .motion(Motion.feedback, value: lit)
    }
}

#Preview {
    @Previewable @State var selection: SidebarItem? = .page(.progress)
    @Previewable @State var router = Router()
    let chats = ChatStore(fileURL: nil)
    NavigationSplitView {
        Sidebar(selection: $selection, onNewConversation: {}, onOpenLesson: { router.open(.studySession(lesson: $0)) })
    } detail: {
        Color(Token.page)
    }
    .frame(width: 900, height: 700)
    .environment(router)
    .environment(CoachBridge(router: router, chats: chats))
    .environment(ProgressStore(fileURL: nil))
    .environment(chats)
    .environment(RoleStore(defaults: nil))
    .environment(GoalsStore(defaults: nil))
    .environment(LearnerStore(defaults: nil))
    .environment(AppearanceStore(defaults: nil))
}
