#if os(iOS)
import Testing
@testable import WSPPrep

/// The Chats sheet's search keeps the rows whose title holds it, in both lists.
struct CoachChatsSheetTests {
    @Test func searchKeepsMatchingTitlesInBothLists() {
        let row = { (title: String, pinned: Bool) in
            Sidebar.Row(kind: .chat, itemId: title, title: title, at: 0, pinned: pinned)
        }
        let lists = (pinned: [row("WACC basics", true)], recents: [row("Accretion", false), row("wacc drill", false)])
        let found = CoachChatsSheet.filtered(lists, " wacc ")
        #expect(found.pinned.map(\.title) == ["WACC basics"])
        #expect(found.recents.map(\.title) == ["wacc drill"])
        #expect(CoachChatsSheet.filtered(lists, "  ").recents.count == 2)
    }
}
#endif
