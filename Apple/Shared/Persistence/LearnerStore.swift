import Foundation
import Observation

/// src/lib/learner.ts. What the student asked to be called, remembered on this device only: their
/// name, or that they skipped the question (so the welcome screen asks just once). The welcome
/// screen greets them with it, Progress and the profile show it (through `Student`), and the coach
/// is told it. One copy for the whole app; Observation re-renders whoever reads `learner`.
///
/// Saved to UserDefaults under the web's key `learner` as the web's JSON string
/// (`{"name":"…","declined":false}`). A saved value that can't be read gives no name and not
/// declined; a saved name is cleaned on load. With no defaults (previews) the name still applies
/// for this run, as the web's does when storage is blocked.
@MainActor @Observable final class LearnerStore {
    static let shared = LearnerStore(defaults: StoreFiles.defaults)

    /// learner.ts `Learner`.
    struct Learner: Codable, Sendable, Equatable {
        var name: String
        var declined: Bool

        init(name: String, declined: Bool) {
            self.name = name
            self.declined = declined
        }

        /// The web's `load()`: a name that isn't a string reads as none, and only `true` counts as
        /// declined. A saved name is cleaned (trimmed, spaces collapsed).
        init(from decoder: any Decoder) throws {
            let saved = try decoder.container(keyedBy: CodingKeys.self)
            name = (try? saved.decode(String.self, forKey: .name)).map(LearnerStore.cleanName) ?? ""
            declined = (try? saved.decode(Bool.self, forKey: .declined)) == true
        }
    }

    nonisolated static let KEY = "learner"

    /// The name's limit in characters as people see them (an emoji or an accented letter is one),
    /// so the limit never splits one.
    nonisolated static let NAME_MAX = 24

    /// JavaScript's `\s`, so a name cleans exactly as on the web.
    private nonisolated static let space = CharacterSet(
        charactersIn: "\t\n\u{0B}\u{0C}\r \u{A0}\u{1680}\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}\u{FEFF}"
    ).union(CharacterSet(charactersIn: "\u{2000}"..."\u{200A}"))

    /// The whole name as typed, trimmed, with repeated spaces collapsed.
    nonisolated static func cleanName(_ name: String) -> String {
        name.components(separatedBy: space).filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Its characters as people see them (extended grapheme clusters, as `Intl.Segmenter`).
    nonisolated static func graphemes(_ text: String) -> [String] {
        text.map(String.init)
    }

    /// learner.ts `currentLearner()` / `useLearner()`.
    private(set) var learner: Learner

    /// nil keeps everything in memory (previews).
    private let defaults: UserDefaults?

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        learner = LearnerStore.load(defaults)
    }

    /// Kept as given, as on the web; callers pass a cleaned name (or none, when declined).
    func setLearner(_ next: Learner) {
        learner = next
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        guard let data = try? encoder.encode(next) else { return }
        defaults?.set(String(decoding: data, as: UTF8.self), forKey: Self.KEY)
    }

    private static func load(_ defaults: UserDefaults?) -> Learner {
        guard let text = defaults?.string(forKey: KEY),
              let saved = try? JSONDecoder().decode(Learner.self, from: Data(text.utf8))
        else { return Learner(name: "", declined: false) }
        return saved
    }
}
