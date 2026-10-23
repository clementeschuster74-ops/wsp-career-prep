import Testing
@testable import WSPPrep

/// The chat "…" menu's Share and Rename, and History's own limit for the iPhone drawer.
struct ChatActionsTests {
    @Test func shareSendsEachTurnsNewestVersionAsPlainText() {
        let m = { (id: String, role: CoachChats.Message.Role, text: String) in
            CoachChats.Message(id: id, role: role, content: text)
        }
        let messages = [
            m("1", .user, "Walk me through a DCF"),
            m("2", .assistant, "First draft"),
            m("3", .assistant, "**Project** free cash flow"),
        ]
        #expect(ChatActionItems.transcript(messages)
            == "You: Walk me through a DCF\n\nWall Street Prep Coach: Project free cash flow")
    }

    @Test func renameKeepsTheSavedTitleWhenBlank() {
        #expect(ChatActionItems.renamed("  DCF basics \n") == "DCF basics")
        #expect(ChatActionItems.renamed("   ") == nil)
    }

    @Test func historyLimitCanListEveryRow() {
        let rows = (0..<12).map { Sidebar.Row(kind: .chat, itemId: "\($0)", title: "\($0)", at: Double($0)) }
        #expect(Sidebar.lists(chats: rows, study: [], mocks: [], phone: false, kept: nil).recents.count == 8)
        #expect(Sidebar.lists(chats: rows, study: [], mocks: [], phone: false, kept: nil, limit: .max).recents.count == 12)
    }
}

#if os(iOS)
/// The iPhone Chats drawer's size, drag and edge rules.
struct CoachDrawerTests {
    @Test func drawerLeavesAStripOfTheChatShowing() {
        #expect(CoachDrawer.panelWidth(390) == 320)
        #expect(CoachDrawer.panelWidth(320) == 262)
        #expect(CoachDrawer.panelWidth(440) == 340)
    }

    @Test func dragFollowsTheFingerAndSettlesPastHalfway() {
        #expect(CoachDrawer.progress(open: false, drag: 160, width: 320) == 0.5)
        #expect(CoachDrawer.progress(open: true, drag: -400, width: 320) == 0)
        #expect(CoachDrawer.settles(open: false, predicted: 200, width: 320))
        #expect(!CoachDrawer.settles(open: false, predicted: 100, width: 320))
        #expect(!CoachDrawer.settles(open: true, predicted: -200, width: 320))
        #expect(CoachDrawer.settles(open: true, predicted: -100, width: 320))
    }

    @Test func leftEdgeOpensItOnlyOnTheEmptyChatAndTopLevelConversation() {
        #expect(CoachDrawer.edgeSwipes([]))
        #expect(CoachDrawer.edgeSwipes([.chat]))
        #expect(!CoachDrawer.edgeSwipes([.mockHome]))
        #expect(!CoachDrawer.edgeSwipes([.mockHome, .chat]))
    }

    @Test func historyShowsEightUntilShowMore() {
        let rows = (0..<12).map { Sidebar.Row(kind: .chat, itemId: "\($0)", title: "\($0)", at: Double($0)) }
        #expect(CoachDrawer.shown(rows, all: false).count == 8)
        #expect(CoachDrawer.shown(rows, all: true).count == 12)
    }
}
#endif
