import Foundation
import Testing
@testable import WSPPrep

/// DrillMode against src/lib/drillMode.ts (no web test of its own): voice by default where the
/// device can talk, the chat where it can't, a saved "voice" still needs voice to be available,
/// and legacy saves ("type", "dictate") read as the chat. Each test uses its own UserDefaults suite.
struct DrillModeTests {
    /// Runs `body` with a throwaway UserDefaults suite, removed when it ends.
    private func withSuite(_ body: (UserDefaults) -> Void) {
        let name = "DrillModeTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        body(defaults)
    }

    @Test func nothingSavedStartsInVoiceWhereTheDeviceCanTalk() {
        withSuite { defaults in
            #expect(DrillMode.loadDrillMode(defaults, voiceAvailable: true) == .voice)
            #expect(DrillMode.loadDrillMode(defaults, voiceAvailable: false) == .chat)
        }
    }

    @Test func anEmptySaveReadsAsNothingSaved() {
        withSuite { defaults in
            defaults.set("", forKey: DrillMode.MODE_KEY)
            #expect(DrillMode.loadDrillMode(defaults, voiceAvailable: true) == .voice)
        }
    }

    @Test func savedChoiceRoundTripsUnderTheWebKey() {
        withSuite { defaults in
            DrillMode.saveDrillMode(.chat, defaults)
            #expect(defaults.string(forKey: "drill-mode") == "chat")
            #expect(DrillMode.loadDrillMode(defaults, voiceAvailable: true) == .chat)
            DrillMode.saveDrillMode(.voice, defaults)
            #expect(defaults.string(forKey: "drill-mode") == "voice")
            #expect(DrillMode.loadDrillMode(defaults, voiceAvailable: true) == .voice)
            #expect(DrillMode.loadDrillMode(defaults, voiceAvailable: false) == .chat)
        }
    }

    @Test(arguments: ["type", "dictate", "chat", "anything"])
    func legacyAndUnknownSavesMeanTheChat(_ saved: String) {
        withSuite { defaults in
            defaults.set(saved, forKey: DrillMode.MODE_KEY)
            #expect(DrillMode.loadDrillMode(defaults, voiceAvailable: true) == .chat)
        }
    }
}
