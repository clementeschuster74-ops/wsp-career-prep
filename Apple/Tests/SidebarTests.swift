import Testing
@testable import WSPPrep

/// src/components/sidebar/Sidebar.test.tsx's list rules, with the same inputs and outputs: what the
/// expanded sidebar lists under Pinned and History, what the phone's short lists keep (the iPhone
/// Search tab), a chat kept after a pin, the flyout's groups, the open row and the rows that fit.
/// The DOM-only assertions (focus order, inert, aria attributes, scroll lock) are in the report.
struct SidebarTests {
    private typealias Row = Sidebar.Row

    private func chat(_ id: String, _ title: String, _ at: Double, pinned: Bool) -> Row {
        Row(kind: .chat, itemId: id, title: title, at: at, pinned: pinned)
    }

    /// Ten chats, the first four pinned, each older than the last.
    private var ten: [Row] {
        (0..<10).map { chat("c\($0)", "Chat \($0)", Double(100 - $0), pinned: $0 < 4) }
    }

    // MARK: Expanded sidebar

    @Test func expandedListsPinnedThenUnpinnedChatsAndSessionsNewestFirstEightAtMost() {
        let chats = [chat("t3", "LBO returns", 3_000, pinned: true), chat("t2", "DCF basics", 2_000, pinned: false)]
            + (0..<8).map { chat("old\($0)", "Old chat \($0)", Double(100 - $0), pinned: false) }
        let study = [Row(kind: .study, itemId: "acc-fs-4", title: "Started lesson", at: 1_500)]
        let lists = Sidebar.lists(chats: chats, study: study, mocks: [], phone: false, room: .max, kept: nil)
        #expect(lists.pinned.map(\.title) == ["LBO returns"])
        #expect(lists.recents.map(\.title) == ["DCF basics", "Started lesson"] + (0..<6).map { "Old chat \($0)" })

        // Once the Coach moves the chat to Pinned it lists there, newest first.
        let pinned = chats.map { $0.itemId == "t2" ? chat("t2", "DCF basics", 2_000, pinned: true) : $0 }
        let after = Sidebar.lists(chats: pinned, study: study, mocks: [], phone: false, room: .max, kept: "chat t2")
        #expect(after.pinned.map(\.title) == ["LBO returns", "DCF basics"])
        #expect(after.recents.first?.title == "Started lesson")
    }

    @Test func expandedListsOnlyTheRowsThatFitPinnedFirst() {
        let lists = Sidebar.lists(chats: ten, study: [], mocks: [], phone: false, room: 5, kept: nil)
        #expect(lists.pinned.map(\.itemId) == ["c0", "c1", "c2", "c3"])
        #expect(lists.recents.map(\.itemId) == ["c4"])
        let none = Sidebar.lists(chats: ten, study: [], mocks: [], phone: false, room: 0, kept: nil)
        #expect(none.pinned.isEmpty && none.recents.isEmpty)
    }

    // MARK: The phone's short lists (iPhone Search tab)

    @Test func phoneKeepsThreePinnedAndThreeRecent() {
        let lists = Sidebar.lists(chats: ten, study: [], mocks: [], phone: true, room: .max, kept: nil)
        #expect(lists.pinned.map(\.title) == ["Chat 0", "Chat 1", "Chat 2"])
        #expect(lists.recents.map(\.title) == ["Chat 4", "Chat 5", "Chat 6"])
    }

    @Test func aChatPinnedStaysListedPastTheThreeShownUntilLetGo() {
        // The Coach pins it without touching its time: it's older than the three pinned rows shown.
        let chats = ten.map { $0.itemId == "c6" ? chat("c6", "Chat 6", 94, pinned: true) : $0 }
        let kept = Sidebar.lists(chats: chats, study: [], mocks: [], phone: true, room: .max, kept: "chat c6")
        #expect(kept.pinned.map(\.title) == ["Chat 0", "Chat 1", "Chat 2", "Chat 6"])
        // Let go (the menu closed, the page or layout changed), the list is back to three rows.
        let back = Sidebar.lists(chats: chats, study: [], mocks: [], phone: true, room: .max, kept: nil)
        #expect(back.pinned.map(\.title) == ["Chat 0", "Chat 1", "Chat 2"])
    }

    // MARK: Flyouts

    @Test func historyFlyoutGroupsSessionsMocksAndUnpinnedChats() {
        let chats = [chat("t2", "LBO returns", 2, pinned: true), chat("t1", "DCF basics", 1, pinned: false)]
        let study = [
            Row(kind: .study, itemId: "acc-fs-4", title: "Started", at: 2_000),
            Row(kind: .study, itemId: "acc-fs-1", title: "Done", at: 1_000),
        ]
        let groups = Sidebar.groups(.history, chats: chats, study: study, mocks: [])
        #expect(groups.map(\.label) == ["Study sessions", "Mock interviews", "Chats"])
        #expect(groups[0].rows.map(\.title) == ["Started", "Done"])
        #expect(groups[2].rows.map(\.title) == ["DCF basics"])
        // An empty group isn't shown.
        #expect(groups.filter { !$0.rows.isEmpty }.map(\.label) == ["Study sessions", "Chats"])

        let mock = Row(kind: .mock, itemId: "m1", title: "Technical · Quick round", at: 4_000)
        let withMock = Sidebar.groups(.history, chats: chats, study: study, mocks: [mock])
        #expect(withMock[1].rows.map(\.title) == ["Technical · Quick round"])
    }

    @Test func pinnedFlyoutListsThePinnedChatsOrSaysThereAreNone() {
        #expect(Sidebar.groups(.pinned, chats: [], study: [], mocks: []).allSatisfy { $0.rows.isEmpty })
        #expect(Sidebar.Panel.pinned.empty == "No pinned chats yet.")
        #expect(Sidebar.Panel.history.empty == "No study sessions, mock interviews or chats yet.")
        let chats = [chat("t2", "LBO returns", 2, pinned: true), chat("t1", "DCF basics", 1, pinned: false)]
        let groups = Sidebar.groups(.pinned, chats: chats, study: [], mocks: [])
        #expect(groups.count == 1)
        #expect(groups[0].rows.map(\.title) == ["LBO returns"])
    }

    // MARK: The open row, the logo, the rows that fit

    @Test func theOpenSessionOrMockIsMarked() {
        let done = Row(kind: .study, itemId: "acc-fs-1", title: "Done", at: 1)
        let started = Row(kind: .study, itemId: "acc-fs-4", title: "Started", at: 2)
        let mock = Row(kind: .mock, itemId: "m1", title: "Mock", at: 3)
        let session = Route.studySession(lesson: "acc-fs-1")
        #expect(Sidebar.isActive(done, page: .coach, top: session))
        #expect(!Sidebar.isActive(started, page: .coach, top: session))
        #expect(!Sidebar.isActive(done, page: .questions, top: session))
        #expect(Sidebar.isActive(mock, page: .coach, top: .mock(id: "m1")))
        #expect(!Sidebar.isActive(mock, page: .coach, top: nil))
        #expect(!Sidebar.isActive(chat("m1", "Chat", 1, pinned: false), page: .coach, top: .mock(id: "m1")))
    }

    @Test func chatRowsKeepTheWebsIds() {
        let rows = Sidebar.chatRows([CoachChats.Chat(id: "t1", title: "DCF basics", at: 1, pinned: true)])
        #expect(rows.map(\.id) == ["chat t1"])
        #expect(rows[0].pinned)
    }

    @Test func roomCountsTheRowsThatFitBelowTheLinks() {
        // Unmeasured: no limit, as the web's Infinity.
        #expect(Sidebar.room(available: 0, content: 0, shown: 0, row: 44) == .max)
        // 480 pt of links and controls, five 44 pt rows: 600 pt holds two rows.
        #expect(Sidebar.room(available: 600, content: 700, shown: 5, row: 44) == 2)
        // Spare room adds rows.
        #expect(Sidebar.room(available: 700, content: 568, shown: 2, row: 44) == 5)
        // Not even the links fit: no rows, and the body scrolls.
        #expect(Sidebar.room(available: 300, content: 700, shown: 5, row: 44) == 0)
    }
}
