import Foundation
import Observation

/// src/lib/role.ts. The role the student is preparing for, and how deep (see `Relevance`),
/// remembered across the app: Questions, the plan and Progress follow both. Investment Banking,
/// Focused by default. One copy for the whole app, so every window and feature follows a change at
/// once (Observation re-renders whoever reads `role` or `depth`).
///
/// Saved to UserDefaults under the web's keys `role` and `depth`, as plain strings. A saved value
/// that isn't one of the allowed ones reads as the default. With no defaults (previews) the choice
/// still applies for this run, as the web's does when storage is blocked.
@MainActor @Observable final class RoleStore {
    static let shared = RoleStore(defaults: StoreFiles.defaults)

    /// role.ts `Depth`: `"focused"` or `"comprehensive"`, a plain string as `Relevance` takes it.
    struct Depth: Sendable, Identifiable, Equatable {
        let id: String
        let label: String
        let detail: String
    }

    nonisolated static let DEPTHS: [Depth] = [
        Depth(id: "focused", label: "Focused", detail: "Always- and usually-asked questions for your role."),
        Depth(id: "comprehensive", label: "Comprehensive", detail: "Adds the questions that sometimes come up."),
    ]

    nonisolated static let KEY = "role"
    nonisolated static let DEPTH_KEY = "depth"

    /// One of `Curriculum.ROLES`.
    private(set) var role: String
    /// One of `DEPTHS`' ids.
    private(set) var depth: String
    /// role.ts `roleChosen()`: whether the student has picked a role, rather than having the default.
    /// Any saved value counts, as on the web; with no storage it reads true so nobody is held at the
    /// role step.
    private(set) var roleChosen: Bool

    /// nil keeps everything in memory (previews).
    private let defaults: UserDefaults?

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        role = RoleStore.load(defaults, RoleStore.KEY, Curriculum.ROLES)
        depth = RoleStore.load(defaults, RoleStore.DEPTH_KEY, RoleStore.DEPTHS.map(\.id))
        roleChosen = defaults.map { $0.object(forKey: RoleStore.KEY) != nil } ?? true
    }

    /// A role that isn't one of `Curriculum.ROLES` is ignored (the web's type allows only those).
    func setRole(_ next: String) {
        guard Curriculum.ROLES.contains(next) else { return }
        role = next
        roleChosen = true
        defaults?.set(next, forKey: Self.KEY)
    }

    /// A depth that isn't one of `DEPTHS` is ignored (the web's type allows only those).
    func setDepth(_ next: String) {
        guard Self.DEPTHS.contains(where: { $0.id == next }) else { return }
        depth = next
        defaults?.set(next, forKey: Self.DEPTH_KEY)
    }

    /// The saved value when it's allowed, otherwise the first allowed one.
    private static func load(_ defaults: UserDefaults?, _ key: String, _ allowed: [String]) -> String {
        if let saved = defaults?.string(forKey: key), allowed.contains(saved) { return saved }
        return allowed[0]
    }
}
