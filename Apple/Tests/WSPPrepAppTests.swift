import SwiftUI
import Testing
@testable import WSPPrep

/// src/main.tsx's tests (main.test.tsx) all pin the stale-build reload (X-22), which a bundled app
/// doesn't have. What the entry adds natively is its menu shortcuts: ⌘K as App.tsx, and a New
/// conversation shortcut that leaves ⌘N to New Window.
@MainActor
struct WSPPrepAppTests {
    @Test func searchIsCommandK() {
        #expect(AppCommands.search == KeyboardShortcut("k", modifiers: .command))
    }

    @Test func newConversationLeavesNewWindowAlone() {
        #expect(AppCommands.newConversation != KeyboardShortcut("n", modifiers: .command))
        #expect(AppCommands.newConversation != AppCommands.search)
    }

    /// The View menu: ⌘1 to ⌘6 in the web's sidebar order, clear of ⌘K and ⇧⌘O.
    @Test func destinationsAreCommandNumbersInSidebarOrder() {
        #expect(Page.allCases.map(AppCommands.destination) == (1...6).map {
            KeyboardShortcut(KeyEquivalent(Character(String($0))), modifiers: .command)
        })
        #expect(!Page.allCases.map(AppCommands.destination).contains(AppCommands.search))
    }
}
