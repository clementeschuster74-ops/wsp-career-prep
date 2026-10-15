import Foundation
import Observation

/// src/lib/composerDraft.ts. Unsent composer text, one draft per key, so leaving a drill, a study
/// conversation or a mock round and coming back finds what the student had typed (S-27, X-42).
/// Callers build the web's keys: `drill:<question id>`, `mock:<mock id>` and
/// `study:<lesson or custom session id>:<conversation id or "new">:<focus>:<from>`.
///
/// Read and write with the subscript (`drafts["drill:\(id)"] = text`); a view binds a field with
/// `Binding(get: { drafts[key] }, set: { drafts[key] = $0 })`. A key with no draft reads as "".
/// Setting "" clears that key's draft and no other.
///
/// Saved to UserDefaults under the web's keys (`wsp-composer-draft:` + key) as plain strings, so a
/// draft also survives the app being quit (SD-41; the web's tab-session storage ends with the tab).
/// With no defaults (previews) drafts still last for this run, as the web's do when storage is
/// blocked.
@MainActor @Observable final class DraftStore {
    static let shared = DraftStore(defaults: .standard)

    nonisolated static let PREFIX = "wsp-composer-draft:"

    /// Every saved draft by its caller's key (without the prefix).
    private var drafts: [String: String]
    /// nil keeps everything in memory (previews).
    private let defaults: UserDefaults?

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        var saved: [String: String] = [:]
        for (name, value) in defaults?.dictionaryRepresentation() ?? [:] {
            guard name.hasPrefix(Self.PREFIX), let text = value as? String, !text.isEmpty else { continue }
            saved[String(name.dropFirst(Self.PREFIX.count))] = text
        }
        drafts = saved
    }

    /// composerDraft.ts `useComposerDraft(key)`: the draft and its update.
    subscript(key: String) -> String {
        get { drafts[key] ?? "" }
        set {
            guard newValue != self[key] else { return }
            drafts[key] = newValue.isEmpty ? nil : newValue
            if newValue.isEmpty {
                defaults?.removeObject(forKey: Self.PREFIX + key)
            } else {
                defaults?.set(newValue, forKey: Self.PREFIX + key)
            }
        }
    }

    /// Clears every draft, with Reset on Progress: natively drafts outlive the app (the web's end
    /// with the tab), so unsent text never survives erasing the progress it was about.
    func removeAll() {
        let saved = defaults?.dictionaryRepresentation().keys.filter { $0.hasPrefix(Self.PREFIX) } ?? []
        for name in saved { defaults?.removeObject(forKey: name) }
        drafts = [:]
    }
}
