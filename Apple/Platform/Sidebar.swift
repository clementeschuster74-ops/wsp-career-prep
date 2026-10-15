import SwiftUI

/// src/components/sidebar/Sidebar.tsx: the web's sidebar at Laptop L, drawn beside the workspace on
/// iPad (regular width) and the Mac. The shell (AppShell, wave 3) places it in an `HStack` before
/// the workspace, not in a `NavigationSplitView`, so it keeps the web's look, its 240 pt width and
/// its 56 pt icon rail (SH-08):
///
///     HStack(spacing: 0) {
///         Sidebar(collapsed: $collapsed, onNewConversation: newConversation, onOpenLesson: openLesson)
///         workspace
///     }
///
/// Top to bottom, as on the web: the brand row (the three-bar toggle, then the logo), the
/// destinations with the current page's sliding Bankers' Green Soft highlight (SH-03, SH-45), the
/// Chats group (New conversation, Search with its ⌘K hint, Pinned and History, each listing the
/// rows that fit under it, SH-11, SH-19, SH-20) and the profile footer. Collapsed, it is the icon
/// rail: every destination and the four chat controls as 44 pt icons named by tooltip (`.help`),
/// the logo and footer hidden and inert (SH-10). Pinned and History open the web's flyout as a
/// system popover beside the control (SH-26 to SH-30), drawn by iOS 26 and macOS 26 (its Liquid
/// Glass, no painted background; the rows inside keep the web look). On the Mac its wash runs the
/// window's full height, under the window controls (the shell hides the window toolbar's
/// background). Rows light up under the pointer (Mac, iPad) and take the web's 2 pt focus ring
/// from the keyboard.
///
/// All six destinations are listed, in the web's order. Choosing one goes through
/// `Router.goToPage` (LastPlace.swift, SH-05): the current one goes back to its top, another reopens
/// where the student left it, AI Coach always opens its start screen. The web's Demo progress
/// button (DemoMenu.tsx) is deferred (port-map: it loads made-up progress).
///
/// iPhone (compact width) has no sidebar and no phone menu (SH-14 to SH-17 are replaced): the
/// bottom tab bar holds the destinations, More holds the profile, New conversation is the AI Coach
/// tab's toolbar button, and the Search tab shows what the phone menu listed under Search: up to
/// three Pinned and three History rows under small labels, each list hidden when empty, with
/// Search finding the rest (`ChatHistorySections`, list content for the Search tab's `List`).
/// Moved compared with the web at 375 px: the menu's links went to the tab bar (one tap, always
/// visible, instead of behind the Menu button), its short lists to the Search tab, where the
/// search that finds the rest already is; a chat row's Pin and Unpin are also a swipe action and a
/// context menu there, beside the row's visible "…" button.
///
/// Native touches: the Pinned and History flyouts are system popovers; Pin and Unpin are also a
/// context menu (and a swipe action on iPhone's Search tab).
struct Sidebar: View {
    /// The rail (true) or the full sidebar. The shell owns it so it survives the sidebar's redraws.
    @Binding var collapsed: Bool
    /// The AI Coach start on its last tab, fresh and ready to type (App.tsx `newConversation`,
    /// SH-13): the shell's, as on the web.
    let onNewConversation: () -> Void
    /// Opens a study session fresh (App.tsx `openLesson`, the web's `onOpen`, SH-22): the shell's,
    /// as CoachStartView's `onOpenLesson`.
    let onOpenLesson: (String) -> Void

    /// Explicit, because the private state below would make the memberwise init file-private and
    /// AppShell builds the sidebar from another file.
    init(collapsed: Binding<Bool>, onNewConversation: @escaping () -> Void, onOpenLesson: @escaping (String) -> Void) {
        _collapsed = collapsed
        self.onNewConversation = onNewConversation
        self.onOpenLesson = onOpenLesson
    }

    @Environment(Router.self) private var router
    @Environment(CoachBridge.self) private var bridge
    @Environment(ProgressStore.self) private var progress
    @Environment(ChatStore.self) private var chatStore
    @Environment(\.content) private var content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The flyout open beside its control, one at a time.
    @State private var panel: Panel?
    /// A chat just pinned or unpinned stays listed in its new list until the page or the layout
    /// changes (SH-47).
    @State private var kept: Kept?
    /// The chat whose "…" button keyboard focus follows into its new list (SH-25).
    @State private var refocus: String?
    /// The search palette was opened from Search here, so focus comes back to it when it closes
    /// (Modal.tsx restores focus to its opener).
    @State private var searchOpener = false
    @State private var bodyHeight: CGFloat = 0
    @State private var measured = Measured()
    @State private var rowHeight: CGFloat = 44
    @FocusState private var focus: Focus?
    @Namespace private var indicator

    var body: some View {
        let lists = currentLists
        let shown = lists.pinned.count + lists.recents.count
        VStack(alignment: .leading, spacing: 0) {
            brand
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    nav
                    chats(lists)
                }
                .frame(width: 224, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.bottom, 16)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    measured = Measured(content: height, shown: shown)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bodyHeight = $0 }
            footer
        }
        .padding(.top, 20)
        .frame(width: Self.width, alignment: .leading)
        .frame(width: collapsed ? Self.railWidth : Self.width, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .clipped()
        .background(.sidebar)
        .overlay(alignment: .trailing) {
            Rectangle().fill(.sidebarBorder).frame(width: 1).ignoresSafeArea()
        }
        .onChange(of: viewKey) { kept = nil }
        .onChange(of: chatStore.chats) { followPinned() }
        .onChange(of: router.searching) { _, on in
            guard !on, searchOpener else { return }
            searchOpener = false
            focus = .search
        }
    }

    // MARK: Brand row

    /// The toggle lines up with the nav icons below, and the logo with their labels.
    private var brand: some View {
        HStack(spacing: 8) {
            toggle
            logo
        }
        .frame(width: 216, height: 32, alignment: .leading)
        .padding(.leading, 6)
    }

    private var toggle: some View {
        let label = collapsed ? "Expand sidebar" : "Collapse sidebar"
        return Button {
            withAnimation(reduceMotion ? nil : Motion.reveal) { collapsed.toggle() }
        } label: {
            // Lucide's Menu, drawn so its bars can turn a quarter while the sidebar is the rail.
            MenuBars()
                .stroke(style: StrokeStyle(lineWidth: 1.75, lineCap: .round))
                .frame(width: 24, height: 24)
                .rotationEffect(.degrees(collapsed ? 90 : 0))
        }
        .buttonStyle(SidebarToggleStyle())
        .accessibilityLabel(label)
        .help(label)
        .keyboardShortcut("s", modifiers: [.control, .command])
    }

    private var logo: some View {
        Button {
            navigate(.progress)
        } label: {
            Logo()
                .frame(minHeight: 44)
                .contentShape(.rect(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Wall Street Prep, go to Progress")
        .opacity(collapsed ? 0 : 1)
        .allowsHitTesting(!collapsed)
        .disabled(collapsed)
        .accessibilityHidden(collapsed)
    }

    // MARK: Destinations

    private var nav: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Page.allCases, id: \.self) { page in
                let current = router.page == page
                Button {
                    navigate(page)
                } label: {
                    ItemLabel(title: page.label, rail: collapsed) {
                        if page == .coach {
                            CoachMark().grayscale(current ? 0 : 1)
                        } else {
                            Image(systemName: page.symbol).font(.system(size: 17))
                        }
                    }
                }
                .buttonStyle(SidebarRowStyle(current: current))
                .background {
                    if current {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(.brandSoft)
                            .matchedGeometryEffect(id: "current", in: indicator)
                    }
                }
                .padding(.leading, collapsed ? -2 : 0)
                .accessibilityLabel(page.label)
                .accessibilityAddTraits(current ? [.isSelected] : [])
                .help(collapsed ? page.label : "")
            }
        }
        .padding(.top, 24)
        .animation(reduceMotion ? nil : Motion.reveal, value: router.page)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main")
    }

    /// App.tsx's `onNavigate`: AI Coach always opens its start screen (SH-06); the others reopen
    /// where they were left, and the current one goes back to its top (SH-05). `goToPage` does both.
    private func navigate(_ page: Page) {
        router.goToPage(page)
    }

    // MARK: Chats

    /// New conversation, Search (⌘K), Pinned and History: the same four in the rail, as icons named
    /// by tooltip; expanded, Pinned and History each list their latest under them.
    private func chats(_ lists: (pinned: [Row], recents: [Row])) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                control("New conversation", symbol: "square.and.pencil", action: onNewConversation)
                control("Search", symbol: "magnifyingglass", hint: collapsed ? nil : "⌘K") {
                    searchOpener = true
                    router.searching = true
                }
                .focused($focus, equals: .search)
                if collapsed {
                    flyout(.pinned)
                    flyout(.history)
                }
            }
            if !collapsed {
                rowSection(.pinned, rows: lists.pinned)
                rowSection(.history, rows: lists.recents)
            }
        }
        .padding(.top, 20)
        .overlay(alignment: .top) { Rectangle().fill(.sidebarBorder).frame(height: 1) }
        .padding(.top, 24)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Chats")
    }

    /// One chat control, a row like the nav links (an icon square in the rail).
    private func control(
        _ title: String, symbol: String, hint: String? = nil, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ItemLabel(title: title, rail: collapsed, hint: hint) {
                Image(systemName: symbol).font(.system(size: 17))
            }
        }
        .buttonStyle(SidebarRowStyle())
        .padding(.leading, collapsed ? -2 : 0)
        .accessibilityLabel(title)
        .help(collapsed ? title : "")
    }

    /// Pinned or History: its control opens the whole list in a popover beside it.
    private func flyout(_ p: Panel) -> some View {
        control(p.title, symbol: p.symbol) { panel = p }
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

    /// A list under its control. Neither title is a heading, so the sidebar's lists never come
    /// before the page's own heading.
    private func rowSection(_ p: Panel, rows: [Row]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            flyout(p)
            ForEach(rows) { row in
                ChatListRow(
                    row: row,
                    active: isActive(row),
                    open: { Self.open(row, router: router, bridge: bridge, openLesson: onOpenLesson) },
                    pin: row.kind == .chat ? { pin(row) } : nil,
                    focus: $focus
                )
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = $0 }
            }
        }
        .padding(.top, 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(p.title)
    }

    // MARK: Footer

    /// The student's profile (with the appearance inside it), pinned below the sidebar.
    private var footer: some View {
        HStack(spacing: 8) {
            ProfileMenu()
        }
        .padding(.leading, 8)
        .padding(.trailing, 20)
        .frame(width: 240, alignment: .leading)
        .frame(minHeight: 64)
        .overlay(alignment: .top) { Rectangle().fill(.sidebarBorder).frame(height: 1) }
        .opacity(collapsed ? 0 : 1)
        .allowsHitTesting(!collapsed)
        .disabled(collapsed)
        .accessibilityHidden(collapsed)
    }

    // MARK: State

    /// The page and the layout: a kept chat is let go when either changes.
    private var viewKey: String { "\(router.page.rawValue) \(collapsed)" }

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
        let room = Self.room(available: bodyHeight, content: measured.content, shown: measured.shown, row: rowHeight)
        return Self.lists(
            chats: Self.chatRows(chatStore.chats), study: studyRows, mocks: mockRows,
            phone: false, room: room, kept: kept?.view == viewKey ? kept?.id : nil
        )
    }

    private func isActive(_ row: Row) -> Bool {
        Self.isActive(row, page: router.page, top: router.paths[.coach]?.last)
    }

    /// Pins or unpins through the Coach, keeping the chat listed and focus on its "…" button.
    private func pin(_ row: Row) {
        refocus = row.id
        kept = Kept(id: row.id, view: viewKey)
        bridge.pinCoachChat(row.itemId, !row.pinned)
    }

    /// Focus follows a pinned or unpinned chat to its new "…" button; gone from both lists (deleted
    /// in the Coach), it stays in the sidebar, on Search.
    private func followPinned() {
        guard let id = refocus else { return }
        refocus = nil
        let lists = currentLists
        focus = (lists.pinned + lists.recents).contains(where: { $0.id == id }) ? .more(id) : .search
    }

    private struct Kept: Equatable {
        let id: String
        let view: String
    }

    /// The sidebar body's content height, and how many rows it held when measured.
    private struct Measured: Equatable {
        var content: CGFloat = 0
        var shown = 0
    }
}

// MARK: - Lists (pure, pinned by SidebarTests)

extension Sidebar {
    /// The open sidebar's width and the rail's (the shell publishes the one showing as
    /// `\.sidebarWidth`).
    nonisolated static let width: CGFloat = 240
    nonisolated static let railWidth: CGFloat = 56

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

    /// Where keyboard focus goes after a pin.
    enum Focus: Hashable, Sendable {
        case search
        case more(String)
    }

    nonisolated static func chatRows(_ chats: [CoachChats.Chat]) -> [Row] {
        chats.map { Row(kind: .chat, itemId: $0.id, title: $0.title, at: $0.at, pinned: $0.pinned) }
    }

    /// Pinned, then History: everything unpinned (chats, study sessions, mocks), newest first. The
    /// sidebar lists as many rows as fit (`room`), History eight at most; the phone's lists (the
    /// iPhone Search tab) keep three of each. A chat just pinned or unpinned (`kept`) stays listed
    /// even past them.
    nonisolated static func lists(
        chats: [Row], study: [Row], mocks: [Row], phone: Bool, room: Int, kept: String?
    ) -> (pinned: [Row], recents: [Row]) {
        func short(_ rows: [Row], _ n: Int) -> [Row] {
            rows.enumerated().filter { $0.offset < n || $0.element.id == kept }.map(\.element)
        }
        let pinned = short(chats.filter(\.pinned), phone ? 3 : room)
        let recent = (chats.filter { !$0.pinned } + study + mocks).stableSorted { $0.at > $1.at }
        return (pinned, short(recent, phone ? 3 : min(8, max(0, room - pinned.count))))
    }

    /// The flyout's groups: Pinned holds the pinned chats; History the study sessions, mock
    /// interviews and unpinned chats, each newest first.
    nonisolated static func groups(_ panel: Panel, chats: [Row], study: [Row], mocks: [Row]) -> [HistoryGroup] {
        switch panel {
        case .pinned:
            [HistoryGroup(label: "Chats", symbol: "text.bubble", rows: chats.filter(\.pinned))]
        case .history:
            [
                HistoryGroup(label: "Study sessions", symbol: "book", rows: study),
                HistoryGroup(label: "Mock interviews", symbol: "bubble.left.and.bubble.right", rows: mocks),
                HistoryGroup(label: "Chats", symbol: "text.bubble", rows: chats.filter { !$0.pinned }),
            ]
        }
    }

    /// How many rows fit, so the sidebar never scrolls unless even its links don't fit (a short
    /// window, large text). `content` is the body's height measured while it held `shown` rows of
    /// height `row`; unmeasured, there is no limit (the web's `Infinity`).
    nonisolated static func room(available: CGFloat, content: CGFloat, shown: Int, row: CGFloat) -> Int {
        guard available > 0, content > 0, row > 0 else { return .max }
        let fixed = content - CGFloat(shown) * row
        return max(0, Int(((available - fixed) / row).rounded(.down)))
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

    /// Inter at the web's exact pixel size, scaled with Dynamic Type.
    nonisolated static func inter(
        _ weight: TextStyle.Weight, _ size: CGFloat, relativeTo style: Font.TextStyle = .body
    ) -> Font {
        .custom(weight.postScriptName, size: size, relativeTo: style)
    }
}

// MARK: - Rows

/// A chat, study session or mock in the expanded sidebar (and the iPhone Search tab): its title,
/// left-aligned, marked when open. A chat also has a "…" button that opens Pin or Unpin (on hover
/// or keyboard focus on the Mac, always on touch screens) and the same item in its context menu,
/// with a pin mark while pinned.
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
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .padding(.leading, 16)
                .padding(.trailing, pin == nil ? 16 : 44)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .buttonStyle(SidebarRowStyle(size: 14, active: active))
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
                    .font(.system(size: 12))
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            }
            #endif
            Menu {
                PinItem(pinned: row.pinned, pin: pin)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .semibold))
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
                    .font(Sidebar.inter(.semibold, 15, relativeTo: .headline))
                    .foregroundStyle(.inkStrong)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 36, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                if shown.isEmpty {
                    Text(panel.empty)
                        .font(Sidebar.inter(.regular, 13, relativeTo: .footnote))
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
                            .font(Sidebar.inter(.medium, 12, relativeTo: .caption))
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
                Image(systemName: symbol)
                    .font(.system(size: 14))
                    .foregroundStyle(.iconMuted)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                Text(row.title)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(Utils.relativeDay(row.at))
                    .font(Sidebar.inter(.regular, 12, relativeTo: .caption))
                    .foregroundStyle(.muted)
                    .monospacedDigit()
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .buttonStyle(SidebarRowStyle(size: 14, active: active))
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
            phone: true, room: .max, kept: kept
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
            .font(Sidebar.inter(.medium, 12, relativeTo: .caption))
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

/// An item's icon square and label; in the rail, the icon alone in a 44 pt square (its name is the
/// button's label and tooltip).
private struct ItemLabel<Icon: View>: View {
    let title: String
    let rail: Bool
    var hint: String?
    @ViewBuilder let icon: Icon

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 12) {
            icon
                .frame(minWidth: 24, minHeight: 24)
                .accessibilityHidden(true)
            if !rail {
                Text(title)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                Spacer(minLength: 0)
                if let hint {
                    Text(hint)
                        .font(Sidebar.inter(.regular, 12, relativeTo: .caption))
                        .foregroundStyle(.muted)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(.horizontal, rail ? 0 : 16)
        .frame(width: rail ? 44 : nil)
        .frame(maxWidth: rail ? 44 : .infinity, minHeight: 44, alignment: rail ? .center : .leading)
    }
}

/// A sidebar row's look: Row Tint on hover (and while open, `active`, in medium Ink Strong); the
/// current page in semibold Bankers' Green over its sliding highlight, drawn by the nav. The focus
/// ring is DESIGN.md's 2 pt Progress Green.
private struct SidebarRowStyle: ButtonStyle {
    var size: CGFloat = 15
    var current = false
    var active = false

    func makeBody(configuration: Configuration) -> some View {
        RowBody(style: self, configuration: configuration)
    }
}

private struct RowBody: View {
    let style: SidebarRowStyle
    let configuration: ButtonStyleConfiguration

    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    var body: some View {
        let lit = hovering || configuration.isPressed
        let weight: TextStyle.Weight = style.current ? .semibold : style.active ? .medium : .regular
        configuration.label
            .font(Sidebar.inter(weight, style.size))
            .foregroundStyle(style.current ? Color.brand : lit || style.active ? Color.inkStrong : Color.ink)
            .background {
                if !style.current && (lit || style.active) {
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

/// The toggle: a bare three-bar icon in a 44 pt square, Muted, Tab-filled and Ink on hover.
private struct SidebarToggleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ToggleBody(configuration: configuration)
    }
}

private struct ToggleBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    var body: some View {
        let lit = hovering || configuration.isPressed
        configuration.label
            .foregroundStyle(lit ? Color.ink : Color.muted)
            .frame(width: 44, height: 44)
            .background {
                if lit { RoundedRectangle(cornerRadius: 6).fill(.tab) }
            }
            .contentShape(.rect(cornerRadius: 6))
            .overlay {
                if isFocused {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(.focus, lineWidth: 2)
                }
            }
            .focusEffectDisabled()
            .onHover { hovering = $0 }
            .motion(Motion.feedback, value: lit)
    }
}

/// Lucide's Menu: three bars across a 24-unit square.
private struct MenuBars: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / 24
        var path = Path()
        for y: CGFloat in [5, 12, 19] {
            path.move(to: CGPoint(x: rect.minX + 4 * unit, y: rect.minY + y * unit))
            path.addLine(to: CGPoint(x: rect.minX + 20 * unit, y: rect.minY + y * unit))
        }
        return path
    }
}

#Preview {
    @Previewable @State var collapsed = false
    @Previewable @State var router = Router()
    let chats = ChatStore(fileURL: nil)
    HStack(spacing: 0) {
        Sidebar(collapsed: $collapsed, onNewConversation: {}, onOpenLesson: { router.open(.studySession(lesson: $0)) })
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
