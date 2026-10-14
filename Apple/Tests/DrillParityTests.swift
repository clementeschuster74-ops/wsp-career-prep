import Foundation
import Testing
@testable import WSPPrep

/// `outOf10` scores as src/data/drill.ts does. No web test covers it directly (demo.test.ts only
/// replays demo drills), so these compare against the web code's outputs
/// (Apple/scripts/goldens/lastScore.json, written by search-lastscore.goldens.ts): every ordered
/// list of up to 3 point results and every mix of 4 to 12, each without, with false and with true help.
struct DrillParityTests {
    struct Golden: Decodable {
        struct Score: Decodable {
            let points: [Drill.PointResult]
            /// nil: the argument was left out.
            let helped: Bool?
            let score: Int
        }
        let scores: [Score]
    }

    @Test func outOf10MatchesTheWeb() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/lastScore.json").standardized
        let golden = try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
        #expect(golden.scores.count > 1000)
        for g in golden.scores {
            let score = g.helped.map { Drill.outOf10(g.points, $0) } ?? Drill.outOf10(g.points)
            #expect(score == g.score, "\(g.points.map(\.rawValue)) helped \(g.helped.map { "\($0)" } ?? "default")")
        }
    }

    /// Spec §11: a hit, a partial and a miss score 5; help caps all hits at 4; no points score 10.
    /// Halves round up.
    @Test func specExamples() {
        #expect(Drill.outOf10([.hit, .partial, .missed]) == 5)
        #expect(Drill.outOf10([.hit, .hit], true) == 4)
        #expect(Drill.outOf10([]) == 10)
        #expect(Drill.outOf10([.partial, .missed]) == 3) // 2.5
        #expect(Drill.outOf10([.partial, .missed, .missed, .missed]) == 1) // 1.25 rounds down
        #expect(Drill.outOf10([.partial, .missed, .missed, .missed, .missed, .missed, .missed, .missed]) == 1) // 0.625 rounds up
    }
}
