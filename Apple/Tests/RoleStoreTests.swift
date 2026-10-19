import Foundation
import Testing
@testable import WSPPrep

/// RoleStore against src/lib/role.ts: the default, the fallback for a missing or unknown saved
/// value, saving under the web's key, `roleChosen`, and the retired `depth` key. Each test uses its
/// own UserDefaults suite, never the real one.
@MainActor
struct RoleStoreTests {
    /// Runs `body` with a throwaway UserDefaults suite, removed when it ends.
    private func withSuite(_ body: (UserDefaults) throws -> Void) rethrows {
        let name = "RoleStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    @Test func defaultsToInvestmentBankingAndNotChosen() {
        withSuite { defaults in
            let store = RoleStore(defaults: defaults)
            #expect(store.role == "Investment Banking")
            #expect(store.roleChosen == false)
        }
    }

    @Test func readsSavedRole() {
        withSuite { defaults in
            defaults.set("Private Equity", forKey: "role")
            let store = RoleStore(defaults: defaults)
            #expect(store.role == "Private Equity")
            #expect(store.roleChosen)
        }
    }

    /// An unknown saved role reads as the default, but still counts as chosen (web: key not null).
    @Test func unknownSavedRoleFallsBack() {
        withSuite { defaults in
            defaults.set("Wealth Management", forKey: "role")
            let store = RoleStore(defaults: defaults)
            #expect(store.role == "Investment Banking")
            #expect(store.roleChosen)
        }
    }

    @Test func settingSavesAndPersistsAcrossLaunches() {
        withSuite { defaults in
            let store = RoleStore(defaults: defaults)
            store.setRole("Sales & Trading")
            #expect(store.role == "Sales & Trading")
            #expect(store.roleChosen)
            #expect(defaults.string(forKey: "role") == "Sales & Trading")
            let relaunched = RoleStore(defaults: defaults)
            #expect(relaunched.role == "Sales & Trading")
            #expect(relaunched.roleChosen)
        }
    }

    @Test func ignoresRolesOutsideTheList() {
        withSuite { defaults in
            let store = RoleStore(defaults: defaults)
            store.setRole("Wealth Management")
            #expect(store.role == "Investment Banking")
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

    @Test func retiredDepthKeyIsDeletedOnLoad() {
        withSuite { defaults in
            defaults.set("comprehensive", forKey: "depth")
            _ = RoleStore(defaults: defaults)
            #expect(defaults.object(forKey: "depth") == nil)
        }
    }
}
