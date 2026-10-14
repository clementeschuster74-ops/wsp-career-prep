import Foundation

/// Drill scoring (src/data/drill.ts). Phase 1 needs only the score out of 10 that the Question Bank
/// shows and sorts by; the drill itself comes in phase 2.
enum Drill {
    /// How an answer covered one must-say key point.
    enum PointResult: String, Codable, Hashable, Sendable {
        case hit, partial, missed
    }

    /// Raw values are the web's, as stored progress uses them.
    enum Verdict: String, Codable, Hashable, Sendable {
        case ready, almost
        case needsWork = "needs-work"
    }

    /// A drill's score out of 10, from its key points: full credit for a hit, half for a partial.
    /// Needing to be taught caps it at 4, since the answer wasn't theirs. No points scores 10.
    /// Halves round up, as JavaScript's `Math.round` does for these non-negative scores.
    static func outOf10(_ points: [PointResult], _ helped: Bool = false) -> Int {
        let credit = points.reduce(0.0) { n, p in n + (p == .hit ? 1 : p == .partial ? 0.5 : 0) }
        let score = points.isEmpty ? 10 : Int((credit / Double(points.count) * 10).rounded(.toNearestOrAwayFromZero))
        return helped ? min(score, 4) : score
    }
}
