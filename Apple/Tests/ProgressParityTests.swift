import Foundation
import Testing
@testable import WSPPrep

/// `lastScore`, `scoreBandOf` and `scoreLabel` read drill records as src/data/progress.ts does.
/// Mirrors progress.ssr.test.ts (no record) and compares every other case against the web code's
/// outputs (Apple/scripts/goldens/lastScore.json, written by search-lastscore.goldens.ts): no
/// attempts, empty attempts, a last attempt without points after a scored one, and the last attempt
/// of every ordered list of up to 3 point results, without, with false and with true help.
///
/// Foundation also has a `Progress` (NSProgress), so the app's is written `WSPPrep.Progress` here: a
/// bare `Progress` is ambiguous in a file that imports both, and a private typealias can't name the
/// type of an internal property.
struct ProgressParityTests {
    struct Golden: Decodable {
        struct Record: Decodable {
            let record: WSPPrep.Progress.DrillRecord?
            let lastScore: Int?
            let band: String
            let label: String?
        }
        let records: [Record]
    }

    /// progress.ssr.test.ts: nothing drilled.
    @Test func noRecord() {
        #expect(WSPPrep.Progress.scoreLabel() == nil)
        #expect(WSPPrep.Progress.lastScore() == nil)
        #expect(WSPPrep.Progress.scoreBandOf() == QuestionMeta.ScoreBand.none)
    }

    @Test func recordsMatchTheWeb() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/lastScore.json").standardized
        let golden = try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
        #expect(golden.records.count > 100)
        #expect(golden.records.contains { $0.lastScore == 4 && $0.band == "0-4" })
        for (i, g) in golden.records.enumerated() {
            #expect(WSPPrep.Progress.lastScore(g.record) == g.lastScore, "record \(i)")
            #expect(WSPPrep.Progress.scoreBandOf(g.record).rawValue == g.band, "record \(i)")
            #expect(WSPPrep.Progress.scoreLabel(g.record) == g.label, "record \(i)")
        }
    }

    /// Spec §11: a hit, a partial and a miss score 5, in 5-7; help caps all hits at 4, in 0-4; a
    /// last attempt with no points has no score, in none (though `outOf10([])` is 10).
    @Test func specExamples() {
        typealias Attempt = WSPPrep.Progress.Attempt
        let record = { (points: [Drill.PointResult], helped: Bool?) in
            WSPPrep.Progress.DrillRecord(
                verdict: .almost, at: 0, attempts: [Attempt(at: 0, verdict: .almost, points: points, helped: helped)]
            )
        }
        #expect(WSPPrep.Progress.scoreBandOf(record([.hit, .partial, .missed], nil)) == .middle)
        #expect(WSPPrep.Progress.scoreLabel(record([.hit, .partial, .missed], nil)) == "5/10")
        #expect(WSPPrep.Progress.scoreBandOf(record([.hit, .hit, .hit], true)) == .low)
        #expect(WSPPrep.Progress.lastScore(record([.hit, .hit, .hit], true)) == 4)
        #expect(WSPPrep.Progress.lastScore(record([], nil)) == nil)
        #expect(WSPPrep.Progress.scoreBandOf(record([], nil)) == QuestionMeta.ScoreBand.none)
        #expect(WSPPrep.Progress.scoreLabel(record([], nil)) == "Not scored")
    }

    /// The stored JSON shape round-trips (spec §1.5's example record).
    @Test func drillRecordReadsTheWebShape() throws {
        let json = """
            {"verdict":"almost","at":1760400000000,"asked":["wording drilled earlier","latest wording"],
             "attempts":[{"at":1760400000000,"verdict":"almost","points":["hit","partial","missed"],
             "helped":true,"wording":"latest wording","takeaway":"Missed the tax shield."}]}
            """
        let record = try JSONDecoder().decode(WSPPrep.Progress.DrillRecord.self, from: Data(json.utf8))
        #expect(record.verdict == .almost)
        #expect(record.attempts?.last?.points == [Drill.PointResult.hit, .partial, .missed])
        #expect(WSPPrep.Progress.lastScore(record) == 4)
        #expect(WSPPrep.Progress.scoreBandOf(record) == .low)
        #expect(WSPPrep.Progress.scoreLabel(record) == "4/10")
        let again = try JSONDecoder().decode(WSPPrep.Progress.DrillRecord.self, from: JSONEncoder().encode(record))
        #expect(again == record)
    }
}
