import Foundation

// Throwaway UserDefaults suites for tests, never the real settings. `removePersistentDomain`
// empties a suite but leaves its plist in the test host's Library/Preferences, so a run left
// hundreds of them; `removeSuite` deletes the file too.

/// A new suite with a unique name, as `(defaults, name)`; pair it with `removeSuite(name)`.
func makeSuite(_ file: String = #fileID) -> (UserDefaults, String) {
    let test = file.split(separator: "/").last.map { $0.replacing(".swift", with: "") } ?? "Tests"
    let name = "\(test)-\(UUID().uuidString)"
    // The name is valid (not the app's own domain or global), so it always makes a suite.
    return (UserDefaults(suiteName: name)!, name)
}

/// Runs `body` with a new suite, removed when it ends.
func withSuite<T>(_ file: String = #fileID, _ body: (UserDefaults) throws -> T) rethrows -> T {
    let (defaults, name) = makeSuite(file)
    defer { removeSuite(name) }
    return try body(defaults)
}

/// Empties the suite and deletes its plist file; one already gone is fine.
func removeSuite(_ name: String) {
    let defaults = UserDefaults(suiteName: name)
    defaults?.removePersistentDomain(forName: name)
    defaults?.synchronize()
    let file = URL.libraryDirectory.appending(path: "Preferences/\(name).plist")
    try? FileManager.default.removeItem(at: file)
    // cfprefsd writes changed suites to disk on its own 10-second tick, after `synchronize`
    // returns, which brings the emptied suite's file back (61 of a full run's). Delete it again
    // once that tick has passed, without holding up the test.
    DispatchQueue.global().asyncAfter(deadline: .now() + 12) {
        try? FileManager.default.removeItem(at: file)
    }
}
