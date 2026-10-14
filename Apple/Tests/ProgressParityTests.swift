import Foundation
import Testing
@testable import WSPPrep

/// Foundation also has a `Progress` (NSProgress); name the app's explicitly so the lookup can't be
/// ambiguous in this test module.
private typealias Progress = WSPPrep.Progress

/// `lastScore`, `scoreBandOf` and `scoreLabel` read drill records as src/data/progress.ts does.
/// Mirrors progress.ssr.test.ts (no record) and compares every other case against the web code's
/// outputs (Apple/scripts/goldens/lastScore.json, written by search-lastscore.goldens.ts): no
/// attempts, empty attempts, a last attempt without points after a scored one, and the last attempt
/// of every ordered list of up to 3 point results, without, with false and with true help.
struct ProgressParityTests {
    struct Golden: Decodable {
        struct Record: Decodable {
            let record: Progress.DrillRecord?
            let lastScore: Int?
            let band: String
            let label: String?
        }
        let records: [Record]
    }

    /// progress.ssr.test.ts: nothing drilled.
    @Test func noRecord() {
        #expect(Progress.scoreLabel() == nil)
        #expect(Progress.lastScore() == nil)
        #expect(Progress.scoreBandOf() == QuestionMeta.ScoreBand.none)
    }

    @Test func recordsMatchTheWeb() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/lastScore.json").standardized
        let golden = try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
        #expect(golden.records.count > 100)
        #expect(golden.records.contains { $0.lastScore == 4 && $0.band == "0-4" })
        for (i, g) in golden.records.enumerated() {
            #expect(Progress.lastScore(g.record) == g.lastScore, "record \(i)")
            #expect(Progress.scoreBandOf(g.record).rawValue == g.band, "record \(i)")
            #expect(Progress.scoreLabel(g.record) == g.label, "record \(i)")
        }
    }

    /// The stored JSON shape round-trips (spec §1.5's example record).
    @Test func drillRecordReadsTheWebShape() throws {
        let json = """
            {"verdict":"almost","at":1760400000000,"asked":["wording drilled earlier","latest wording"],
             "attempts":[{"at":1760400000000,"verdict":"almost","points":["hit","partial","missed"],
             "helped":true,"wording":"latest wording","takeaway":"Missed the tax shield."}]}
            """
        let record = try JSONDecoder().decode(Progress.DrillRecord.self, from: Data(json.utf8))
        #expect(record.verdict == .almost)
        #expect(record.attempts?.last?.points == [.hit, .partial, .missed])
        #expect(Progress.lastScore(record) == 4)
        #expect(Progress.scoreBandOf(record) == .low)
        #expect(Progress.scoreLabel(record) == "4/10")
        let again = try JSONDecoder().decode(Progress.DrillRecord.self, from: JSONEncoder().encode(record))
        #expect(again == record)
    }
}
