import Foundation
import SwiftUI
import Testing
@testable import WSPPrep

/// AppearanceStore against src/lib/theme.ts and index.html's first-paint script: no saved theme
/// follows the system, `"dark"` is dark and any other saved value is light, choices save under the
/// web's key `theme`, and System removes it. Each test uses its own UserDefaults suite.
@MainActor
struct AppearanceStoreTests {
    /// A throwaway suite, removed when the test ends.
    private func withSuite(_ body: (UserDefaults) -> Void) {
        let name = "AppearanceStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        body(defaults)
    }

    @Test func followsTheSystemUntilChosen() {
        withSuite { defaults in
            let store = AppearanceStore(defaults: defaults)
            #expect(store.theme == nil)
            #expect(store.colorScheme == nil)
        }
    }

    @Test func readsSavedValuesAsTheWebDoes() {
        withSuite { defaults in
            defaults.set("dark", forKey: "theme")
            #expect(AppearanceStore(defaults: defaults).colorScheme == .dark)
            defaults.set("light", forKey: "theme")
            #expect(AppearanceStore(defaults: defaults).colorScheme == .light)
            // index.html: `saved ? saved === 'dark' : system`, so an unknown value is light.
            defaults.set("sepia", forKey: "theme")
            #expect(AppearanceStore(defaults: defaults).theme == .light)
            // An empty string is falsy there, so it follows the system.
            defaults.set("", forKey: "theme")
            #expect(AppearanceStore(defaults: defaults).theme == nil)
        }
    }

    @Test func savesUnderTheWebKeyAndSystemRemovesIt() {
        withSuite { defaults in
            let store = AppearanceStore(defaults: defaults)
            store.setTheme(.dark)
            #expect(store.theme == .dark)
            #expect(defaults.string(forKey: "theme") == "dark")
            #expect(AppearanceStore(defaults: defaults).theme == .dark)
            store.setTheme(.light)
            #expect(defaults.string(forKey: "theme") == "light")
            store.setTheme(nil)
            #expect(store.theme == nil)
            #expect(defaults.object(forKey: "theme") == nil)
        }
    }

    @Test func appliesWithoutStorage() {
        let store = AppearanceStore(defaults: nil)
        store.setTheme(.dark)
        #expect(store.colorScheme == .dark)
    }
}
