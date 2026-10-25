import Foundation
import Testing
@testable import WSPPrep

/// LearnerStore against src/lib/learner.ts: the name rules (trimmed, spaces collapsed, counted in
/// characters as people see them), reading a missing, partial or broken saved value, and saving
/// under the web's key in the web's JSON. Each test uses its own UserDefaults suite, never the
/// real one.
@MainActor
struct LearnerStoreTests {
    /// Runs `body` with a throwaway UserDefaults suite, removed when it ends.
    private func withSuite(_ body: (UserDefaults) throws -> Void) rethrows {
        let name = "LearnerStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    private func stored(_ defaults: UserDefaults) throws -> [String: Any] {
        let text = try #require(defaults.string(forKey: "learner"))
        return try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    @Test func cleanNameTrimsAndCollapsesSpaces() {
        #expect(LearnerStore.cleanName("  Mary   Ann  ") == "Mary Ann")
        #expect(LearnerStore.cleanName("\tAna\n\nRuiz\r") == "Ana Ruiz")
        #expect(LearnerStore.cleanName("\u{A0}Jo\u{3000}\u{2003}Lee\u{FEFF}") == "Jo Lee")
        #expect(LearnerStore.cleanName("   ") == "")
        #expect(LearnerStore.cleanName("Clemente") == "Clemente")
    }

    @Test func graphemesCountWhatPeopleSee() {
        #expect(LearnerStore.graphemes("Jose\u{301}👩‍👩‍👧") == ["J", "o", "s", "e\u{301}", "👩‍👩‍👧"])
        #expect(LearnerStore.graphemes("").isEmpty)
        #expect(LearnerStore.NAME_MAX == 24)
    }

    @Test func defaultsToNoNameNotDeclined() {
        withSuite { defaults in
            let store = LearnerStore(defaults: defaults)
            #expect(store.learner == .init(name: "", declined: false))
        }
    }

    @Test func readsAndCleansTheSavedName() {
        withSuite { defaults in
            defaults.set(#"{"name":"  Mary   Ann ","declined":false}"#, forKey: "learner")
            #expect(LearnerStore(defaults: defaults).learner == .init(name: "Mary Ann", declined: false))
            defaults.set(#"{"name":"","declined":true}"#, forKey: "learner")
            #expect(LearnerStore(defaults: defaults).learner == .init(name: "", declined: true))
        }
    }

    /// Web: a name that isn't a string is none, only `true` is declined, broken JSON is a fresh start.
    @Test func brokenOrPartialSavedValuesFallBack() {
        withSuite { defaults in
            for saved in [#"{"name":5,"declined":"true"}"#, #"{"declined":1}"#, "null", "[]", "not json", "{"] {
                defaults.set(saved, forKey: "learner")
                #expect(LearnerStore(defaults: defaults).learner == .init(name: "", declined: false), "\(saved)")
            }
            defaults.set(#"{"name":"Sam"}"#, forKey: "learner")
            #expect(LearnerStore(defaults: defaults).learner == .init(name: "Sam", declined: false))
        }
    }

    @Test func settingSavesTheWebJSONAndPersists() throws {
        try withSuite { defaults in
            let store = LearnerStore(defaults: defaults)
            store.setLearner(.init(name: "Mary Ann", declined: false))
            #expect(store.learner == .init(name: "Mary Ann", declined: false))
            let saved = try stored(defaults)
            #expect(saved["name"] as? String == "Mary Ann")
            #expect(saved["declined"] as? Bool == false)
            #expect(saved.count == 2)
            #expect(LearnerStore(defaults: defaults).learner == .init(name: "Mary Ann", declined: false))

            store.setLearner(.init(name: "A/B", declined: false))
            #expect(defaults.string(forKey: "learner")?.contains("A/B") == true)

            store.setLearner(.init(name: "", declined: true))
            #expect(LearnerStore(defaults: defaults).learner == .init(name: "", declined: true))
        }
    }

    /// Without storage the name applies for this run.
    @Test func memoryOnlyStillApplies() {
        let store = LearnerStore(defaults: nil)
        #expect(store.learner == .init(name: "", declined: false))
        store.setLearner(.init(name: "Alex", declined: false))
        #expect(store.learner.name == "Alex")
    }
}
