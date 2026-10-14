import Foundation
import Testing
@testable import WSPPrep

/// DrillMode against src/lib/drillMode.ts (no web test of its own): voice by default where the
/// device can talk, the chat where it can't, a saved "voice" still needs voice to be available,
/// and legacy saves ("type", "dictate") read as the chat. Each test uses its own UserDefaults suite.
struct DrillModeTests {
    private func suite() -> UserDefaults {
        let name = "DrillModeTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func nothingSavedStartsInVoiceWhereTheDeviceCanTalk() {
        let defaults = suite()
        #expect(DrillMode.loadDrillMode(defaults, voiceAvailable: true) == .voice)
        #expect(DrillMode.loadDrillMode(defaults, voiceAvailable: false) == .chat)
    }

    @Test func anEmptySaveReadsAsNothingSaved() {
        let defaults = suite()
        defaults.set("", forKey: DrillMode.MODE_KEY)
        #expect(DrillMode.loadDrillMode(defaults, voiceAvailable: true) == .voice)
    }

    @Test func savedChoiceRoundTripsUnderTheWebKey() {
        let defaults = suite()
        DrillMode.saveDrillMode(.chat, defaults)
        #expect(defaults.string(forKey: "drill-mode") == "chat")
        #expect(DrillMode.loadDrillMode(defaults, voiceAvailable: true) == .chat)
        DrillMode.saveDrillMode(.voice, defaults)
        #expect(defaults.string(forKey: "drill-mode") == "voice")
        #expect(DrillMode.loadDrillMode(defaults, voiceAvailable: true) == .voice)
        #expect(DrillMode.loadDrillMode(defaults, voiceAvailable: false) == .chat)
    }

    @Test(arguments: ["type", "dictate", "chat", "anything"])
    func legacyAndUnknownSavesMeanTheChat(_ saved: String) {
        let defaults = suite()
        defaults.set(saved, forKey: DrillMode.MODE_KEY)
        #expect(DrillMode.loadDrillMode(defaults, voiceAvailable: true) == .chat)
    }
}
