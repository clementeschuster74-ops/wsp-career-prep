import Foundation
import Testing
@testable import WSPPrep

/// Home's Recent on iPhone: the search's Recent, its three newest, and nothing with no history.
struct HomeTests {
    @Test func recentIsTheSearchsThreeNewest() async throws {
        let catalog = try await ContentStore.shared.content()
        let chats = (1...5).map { CoachChats.Chat(id: "c\($0)", title: "Chat \($0)", at: Double($0) * 1000, pinned: false) }
        #expect(HomeRules.recent(Progress.State(), chats, in: catalog).map(\.key) == ["c5", "c4", "c3"])
        #expect(HomeRules.recent(Progress.State(), [], in: catalog).isEmpty)
    }
}
