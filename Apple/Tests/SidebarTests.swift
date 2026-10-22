import Testing
@testable import WSPPrep

/// src/components/sidebar/Sidebar.test.tsx's list rules, with the same inputs and outputs: what the
/// expanded sidebar lists under Pinned and History, what the phone's short lists keep (the iPhone
/// Search tab), a chat kept after a pin, the flyout's groups and the open row.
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
        let lists = Sidebar.lists(chats: chats, study: study, mocks: [], phone: false, kept: nil)
        #expect(lists.pinned.map(\.title) == ["LBO returns"])
        #expect(lists.recents.map(\.title) == ["DCF basics", "Started lesson"] + (0..<6).map { "Old chat \($0)" })

        // Once the Coach moves the chat to Pinned it lists there, newest first.
        let pinned = chats.map { $0.itemId == "t2" ? chat("t2", "DCF basics", 2_000, pinned: true) : $0 }
        let after = Sidebar.lists(chats: pinned, study: study, mocks: [], phone: false, kept: "chat t2")
        #expect(after.pinned.map(\.title) == ["LBO returns", "DCF basics"])
        #expect(after.recents.first?.title == "Started lesson")
    }

    @Test func expandedListsEveryPinnedChatAndEightHistoryRows() {
        // Twenty chats, the first five pinned: the system sidebar scrolls, so nothing is cut to fit.
        let twenty = (0..<20).map { chat("c\($0)", "Chat \($0)", Double(100 - $0), pinned: $0 < 5) }
        let lists = Sidebar.lists(chats: twenty, study: [], mocks: [], phone: false, kept: nil)
        #expect(lists.pinned.map(\.itemId) == (0..<5).map { "c\($0)" })
        #expect(lists.recents.map(\.itemId) == (5..<13).map { "c\($0)" })
    }

    // MARK: The phone's short lists (iPhone Search tab)

    @Test func phoneKeepsThreePinnedAndThreeRecent() {
        let lists = Sidebar.lists(chats: ten, study: [], mocks: [], phone: true, kept: nil)
        #expect(lists.pinned.map(\.title) == ["Chat 0", "Chat 1", "Chat 2"])
        #expect(lists.recents.map(\.title) == ["Chat 4", "Chat 5", "Chat 6"])
    }

    @Test func aChatPinnedStaysListedPastTheThreeShownUntilLetGo() {
        // The Coach pins it without touching its time: it's older than the three pinned rows shown.
        let chats = ten.map { $0.itemId == "c6" ? chat("c6", "Chat 6", 94, pinned: true) : $0 }
        let kept = Sidebar.lists(chats: chats, study: [], mocks: [], phone: true, kept: "chat c6")
        #expect(kept.pinned.map(\.title) == ["Chat 0", "Chat 1", "Chat 2", "Chat 6"])
        // Let go (the menu closed, the page or layout changed), the list is back to three rows.
        let back = Sidebar.lists(chats: chats, study: [], mocks: [], phone: true, kept: nil)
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
        #expect(groups.map(\.label) == ["Drills", "Study sessions", "Mock interviews", "Chats"])
        #expect(groups[1].rows.map(\.title) == ["Started", "Done"])
        #expect(groups[3].rows.map(\.title) == ["DCF basics"])
        // An empty group isn't shown.
        #expect(groups.filter { !$0.rows.isEmpty }.map(\.label) == ["Study sessions", "Chats"])

        let mock = Row(kind: .mock, itemId: "m1", title: "Technical · Quick round", at: 4_000)
        let withMock = Sidebar.groups(.history, chats: chats, study: study, mocks: [mock])
        #expect(withMock[2].rows.map(\.title) == ["Technical · Quick round"])
    }

    /// Sidebar.tsx:331, 474-479: the sets the student has drilled in head History (Target icon),
    /// newest first, and each reopens where the set picks up. They list with the rest by time.
    @Test func historyHasADrillsGroupOfDrilledSets() async throws {
        let catalog = try await ContentStore.shared.content()
        let role = Curriculum.ROLES[0]
        let acc = DrillOrder.setQuestions(role, "Accounting", .always, in: catalog)
        let ev = DrillOrder.setQuestions(role, "EV / Equity Value / Capital Structure", .usually, in: catalog)
        let drills: [String: Progress.DrillRecord] = [
            acc[0].id: .init(verdict: .almost, at: 5_000),
            ev[0].id: .init(verdict: .ready, at: 9_000),
        ]
        let rows = Sidebar.drillRows(role, drills, in: catalog)
        // Newest first, named as the sets are, each opening the sealed drill at its start.
        #expect(rows.map(\.title) == ["Depth EV & Cap Structure", "Core Accounting"])
        #expect(rows.map(\.kind) == [.drill, .drill])
        #expect(rows[1].to == DrillLink(set: .core(topic: "Accounting"), number: acc[0].number, from: DrillOrder.QUESTIONS_URL).url)

        let groups = Sidebar.groups(.history, chats: [], study: [], mocks: [], drills: rows)
        #expect(groups.map(\.label) == ["Drills", "Study sessions", "Mock interviews", "Chats"])
        #expect(groups[0].rows == rows)
        #expect(groups[0].symbol == "lucide.target")
        // The pinned flyout has none.
        #expect(Sidebar.groups(.pinned, chats: [], study: [], mocks: [], drills: rows).allSatisfy { $0.rows.isEmpty })

        // With the rest, newest first.
        let study = [Row(kind: .study, itemId: "acc-fs-4", title: "Started lesson", at: 7_000)]
        let lists = Sidebar.lists(chats: [], study: study, mocks: [], drills: rows, phone: false, kept: nil)
        #expect(lists.recents.map(\.title) == ["Depth EV & Cap Structure", "Started lesson", "Core Accounting"])
        // The phone keeps three.
        let many = (0..<5).map { Row(kind: .drill, itemId: "d\($0)", title: "Set \($0)", at: Double(100 - $0)) }
        #expect(Sidebar.lists(chats: [], study: [], mocks: [], drills: many, phone: true, kept: nil).recents.count == 3)
    }

    /// A drilled set's row opens the sealed drill where the set picks up, as a link opens it.
    @MainActor @Test func aDrillRowOpensItsSealedDrill() async throws {
        let catalog = try await ContentStore.shared.content()
        let router = Router()
        let chats = ChatStore(fileURL: nil)
        let link = DrillLink(set: .depth(topic: "Valuation"), number: "VAL-2", from: DrillOrder.QUESTIONS_URL)
        let row = Row(kind: .drill, itemId: "drill depth:Valuation", title: "Depth Valuation", at: 1, to: link.url)
        Sidebar.open(row, router: router, bridge: CoachBridge(router: router, chats: chats), openLesson: { _ in }, catalog: catalog)
        #expect(router.page == .questions)
        guard case .question(let number, let list, true)? = router.paths[.questions]?.last else {
            Issue.record("no sealed drill")
            return
        }
        #expect(number == "VAL-2" && list.drillSet == .depth(topic: "Valuation") && list.from == DrillOrder.QUESTIONS_URL)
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

    // MARK: The open row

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
}
