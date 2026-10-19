import Foundation
import Observation

/// src/lib/role.ts. The role the student is preparing for, remembered across the app: Questions,
/// the plan and Home follow it. Investment Banking by default. One copy for the whole app, so every
/// window and feature follows a change at once (Observation re-renders whoever reads `role`).
///
/// Saved to UserDefaults under the web's key `role`, as a plain string. A saved value that isn't
/// one of the allowed ones reads as the default. With no defaults (previews) the choice still
/// applies for this run, as the web's does when storage is blocked. The retired Focused /
/// Comprehensive setting's `depth` key is deleted on load.
@MainActor @Observable final class RoleStore {
    static let shared = RoleStore(defaults: StoreFiles.defaults)

    nonisolated static let KEY = "role"

    /// One of `Curriculum.ROLES`.
    private(set) var role: String
    /// role.ts `roleChosen()`: whether the student has picked a role, rather than having the default.
    /// Any saved value counts, as on the web; with no storage it reads true so nobody is held at the
    /// role step.
    private(set) var roleChosen: Bool

    /// nil keeps everything in memory (previews).
    private let defaults: UserDefaults?

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        role = defaults?.string(forKey: RoleStore.KEY).flatMap { Curriculum.ROLES.contains($0) ? $0 : nil } ?? Curriculum.ROLES[0]
        roleChosen = defaults.map { $0.object(forKey: RoleStore.KEY) != nil } ?? true
        defaults?.removeObject(forKey: "depth")
    }

    /// A role that isn't one of `Curriculum.ROLES` is ignored (the web's type allows only those).
    func setRole(_ next: String) {
        guard Curriculum.ROLES.contains(next) else { return }
        role = next
        roleChosen = true
        defaults?.set(next, forKey: Self.KEY)
    }
}
