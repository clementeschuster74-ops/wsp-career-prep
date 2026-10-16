#if os(iOS)
import Foundation
import Testing
@testable import WSPPrep

/// Every Home Screen quick action in the Info.plist opens one of the app's addresses.
@MainActor struct QuickActionsTests {
    @Test func everyActionIsAnAddress() throws {
        let items = try #require(Bundle.main.object(forInfoDictionaryKey: "UIApplicationShortcutItems") as? [[String: Any]])
        #expect(items.count == 4)
        for item in items {
            let type = try #require(item["UIApplicationShortcutItemType"] as? String)
            #expect(QuickActions.location(for: type)?.path == type, "\(type)")
        }
    }

    @Test func anOtherTypeOpensNothing() {
        #expect(QuickActions.location(for: "com.example.other") == nil)
    }
}
#endif
