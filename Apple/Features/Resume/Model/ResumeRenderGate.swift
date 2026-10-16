import Foundation

/// One engine page render at a time. The PDF render, the review read-back (`/api/analyze`) and
/// the skill match (`/api/job-match`) each lay out the page on the shared gateway, which has 512 MB,
/// so the Preview, the Design gallery, Download and the Review checks take turns here instead of
/// landing together after an edit.
@MainActor enum ResumeRenderGate {
    private static var busy = false

    /// `work`'s result after any render already running; nil when cancelled while waiting.
    static func run<T>(_ work: () async -> T) async -> T? {
        while busy {
            try? await Task.sleep(for: .milliseconds(100))
            if Task.isCancelled { return nil }
        }
        busy = true
        defer { busy = false }
        return await work()
    }
}
