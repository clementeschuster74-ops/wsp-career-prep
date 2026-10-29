import Foundation

// src/lib/drillMode.ts (D-05, and D-11's fallback to the chat). How a drill runs: talking with the
// interviewer, or in the chat (typing, with dictation as a button there).

enum DrillMode: String, Codable, CaseIterable, Sendable {
    case voice, chat

    /// The UserDefaults key, the web's localStorage key. The value is the mode's raw string.
    nonisolated static let MODE_KEY = "drill-mode"

    /// Whether this device can hold a voice drill: it can both hear the student and talk back.
    nonisolated static var voiceAvailable: Bool {
        SpeechRecognizer.speechSupported && SpeechVoice.voiceSupported
    }

    /// The drill starts the way the student last answered, talking by default (the most
    /// interview-like), falling back to the chat where the device can't talk. Switching inside the
    /// drill updates it (`saveDrillMode`). Earlier saves of "type" or "dictate" both mean the chat.
    nonisolated static func loadDrillMode(
        _ defaults: UserDefaults = StoreFiles.defaults,
        voiceAvailable: Bool = DrillMode.voiceAvailable
    ) -> DrillMode {
        if let saved = defaults.string(forKey: MODE_KEY), !saved.isEmpty, saved != DrillMode.voice.rawValue {
            return .chat
        }
        return voiceAvailable ? .voice : .chat
    }

    /// Whether the student has said how they want to answer. Before the first drill the question
    /// page asks once ("How do you want to answer?"); any saved mode counts, whether picked there or
    /// by switching in a drill. Where the device can't talk there's nothing to ask.
    nonisolated static func hasChosen(
        _ defaults: UserDefaults = StoreFiles.defaults, voiceAvailable: Bool = DrillMode.voiceAvailable
    ) -> Bool {
        !voiceAvailable || defaults.string(forKey: MODE_KEY) != nil
    }

    nonisolated static func saveDrillMode(_ mode: DrillMode, _ defaults: UserDefaults = StoreFiles.defaults) {
        defaults.set(mode.rawValue, forKey: MODE_KEY)
    }
}
