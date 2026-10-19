import Foundation
import Testing
@testable import WSPPrep

/// RoleStore against src/lib/role.ts: the defaults, the fallback for a missing or unknown saved
/// value, saving under the web's keys, `roleChosen`, and the depth copy. Each test uses its own
/// UserDefaults suite, never the real one.
@MainActor
struct RoleStoreTests {
    /// Runs `body` with a throwaway UserDefaults suite, removed when it ends.
    private func withSuite(_ body: (UserDefaults) throws -> Void) rethrows {
        let name = "RoleStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    @Test func defaultsToInvestmentBankingFocusedAndNotChosen() {
        withSuite { defaults in
            let store = RoleStore(defaults: defaults)
            #expect(store.role == "Investment Banking")
            #expect(store.depth == "focused")
            #expect(store.roleChosen == false)
        }
    }

    @Test func readsSavedValues() {
        withSuite { defaults in
            defaults.set("Private Equity", forKey: "role")
            defaults.set("comprehensive", forKey: "depth")
            let store = RoleStore(defaults: defaults)
            #expect(store.role == "Private Equity")
            #expect(store.depth == "comprehensive")
            #expect(store.roleChosen)
        }
    }

    /// An unknown saved role reads as the default, but still counts as chosen (web: key not null).
    @Test func unknownSavedValuesFallBack() {
        withSuite { defaults in
            defaults.set("Wealth Management", forKey: "role")
            defaults.set("deep", forKey: "depth")
            let store = RoleStore(defaults: defaults)
            #expect(store.role == "Investment Banking")
            #expect(store.depth == "focused")
            #expect(store.roleChosen)
        }
    }

    @Test func settingSavesAndPersistsAcrossLaunches() {
        withSuite { defaults in
            let store = RoleStore(defaults: defaults)
            store.setRole("Sales & Trading")
            store.setDepth("comprehensive")
            #expect(store.role == "Sales & Trading")
            #expect(store.depth == "comprehensive")
            #expect(store.roleChosen)
            #expect(defaults.string(forKey: "role") == "Sales & Trading")
            #expect(defaults.string(forKey: "depth") == "comprehensive")
            let relaunched = RoleStore(defaults: defaults)
            #expect(relaunched.role == "Sales & Trading")
            #expect(relaunched.depth == "comprehensive")
            #expect(relaunched.roleChosen)
        }
    }

    @Test func ignoresValuesOutsideTheLists() {
        withSuite { defaults in
            let store = RoleStore(defaults: defaults)
            store.setRole("Wealth Management")
            store.setDepth("deep")
            #expect(store.role == "Investment Banking")
            #expect(store.depth == "focused")
            #expect(store.roleChosen == false)
            #expect(defaults.object(forKey: "role") == nil)
        }
    }

    /// Without storage the choice applies for this run and nobody is held at the role step.
    @Test func memoryOnlyStillApplies() {
        let store = RoleStore(defaults: nil)
        #expect(store.roleChosen)
        store.setRole("Restructuring")
        #expect(store.role == "Restructuring")
    }

    @Test func depthCopyMatchesTheWeb() {
        #expect(RoleStore.DEPTHS.map(\.id) == ["focused", "comprehensive"])
        #expect(RoleStore.DEPTHS.map(\.label) == ["Focused", "Comprehensive"])
        #expect(RoleStore.DEPTHS.map(\.detail) == [
            "Always- and usually-asked questions for your role.",
            "Adds the questions that sometimes come up.",
        ])
    }
}
