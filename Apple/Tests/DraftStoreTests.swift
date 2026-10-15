import Foundation
import Testing
@testable import WSPPrep

/// DraftStore against src/lib/composerDraft.test.tsx. A web remount is a fresh store on the same
/// UserDefaults suite (which is also an app relaunch); blocked storage is a store with no defaults.
/// Each test uses its own suite, never the real one.
@MainActor
struct DraftStoreTests {
    /// Runs `body` with a throwaway UserDefaults suite, removed when it ends.
    private func withSuite(_ body: (UserDefaults) throws -> Void) rethrows {
        let name = "DraftStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    @Test func draftsSurviveRemountsIsolateIdentitiesAndClearOnlyTheirOwnKey() {
        withSuite { defaults in
            let first = DraftStore(defaults: defaults)
            first["test:a"] = "Unsent answer"
            #expect(first["test:b"] == "")
            first["test:b"] = "Different answer"

            let reopened = DraftStore(defaults: defaults)
            #expect(reopened["test:a"] == "Unsent answer")
            reopened["test:a"] = ""

            let last = DraftStore(defaults: defaults)
            #expect(last["test:a"] == "")
            #expect(last["test:b"] == "Different answer")
        }
    }

    @Test func savesUnderTheWebKeysAndRemovesAnEmptiedDraft() {
        withSuite { defaults in
            let store = DraftStore(defaults: defaults)
            store["drill:ACC-12"] = "Depreciation lowers taxes"
            #expect(defaults.string(forKey: "wsp-composer-draft:drill:ACC-12") == "Depreciation lowers taxes")
            store["drill:ACC-12"] = ""
            #expect(defaults.object(forKey: "wsp-composer-draft:drill:ACC-12") == nil)
        }
    }

    @Test func removeAllClearsEveryDraftAndNothingElse() {
        withSuite { defaults in
            defaults.set("dark", forKey: "theme")
            let store = DraftStore(defaults: defaults)
            store["drill:ACC-12"] = "Depreciation lowers taxes"
            store["mock:m1"] = "My answer"
            store.removeAll()
            #expect(store["drill:ACC-12"] == "" && store["mock:m1"] == "")
            #expect(defaults.dictionaryRepresentation().keys.allSatisfy { !$0.hasPrefix(DraftStore.PREFIX) })
            #expect(defaults.string(forKey: "theme") == "dark")
            #expect(DraftStore(defaults: defaults)["mock:m1"] == "")
        }
    }

    @Test func blockedStorageStillRetainsADraftForThisRun() {
        let store = DraftStore(defaults: nil)
        store["test:blocked"] = "Keep this locally"
        #expect(store["test:blocked"] == "Keep this locally")
    }
}
