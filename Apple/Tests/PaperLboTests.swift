import Foundation
import Testing
@testable import WSPPrep

/// src/lib/paperLbo.test.ts, plus the web code's outputs for seeded cases, estimates, sensitivity
/// and grading (run against src/lib/paperLbo.ts), so the generator matches the web bit for bit and
/// a case saved there reopens here as the same case.
struct PaperLboTests {
    typealias LboCase = PaperLbo.LboCase

    @Test func everySeedMakesACase() throws {
        for seed in 1...500 {
            let foundationCase = try #require(PaperLbo.caseFor("foundation-\(seed)"))
            let foundation = try #require(PaperLbo.calculateLbo(foundationCase))
            #expect((foundation.moic * 4).rounded() == foundation.moic * 4 && foundation.moic >= 1.25, "foundation-\(seed)")
            let advanced = try #require(PaperLbo.caseFor("advanced-\(seed)"))
            let r = try #require(PaperLbo.calculateLbo(advanced))
            #expect(r.moic >= 1.3, "advanced-\(seed)")
            #expect(r.moic <= 4.5, "advanced-\(seed)")
            #expect((advanced.growthPercent ?? 0) > 0 && (advanced.feePercent ?? 0) > 0)
        }
        // The same seed reopens the same case
        #expect(PaperLbo.caseFor("advanced-42") == PaperLbo.caseFor("advanced-42"))
    }

    /// The web's generator output for these seeds.
    @Test func seedsMakeTheWebsCases() {
        #expect(PaperLbo.caseFor("foundation-1") == LboCase(id: "foundation-1", ebitda: 50, entryMultiple: 8, debtPercent: 60, years: 5, repaymentPercent: 100, exitMultiple: 8))
        #expect(PaperLbo.caseFor("foundation-7") == LboCase(id: "foundation-7", ebitda: 50, entryMultiple: 6, debtPercent: 60, years: 5, repaymentPercent: 50, exitMultiple: 6))
        #expect(PaperLbo.caseFor("foundation-0007") == PaperLbo.caseFor("foundation-7"))
        #expect(PaperLbo.caseFor("advanced-1") == LboCase(id: "advanced-1", ebitda: 40, entryMultiple: 9.5, debtPercent: 60, years: 6, repaymentPercent: 80, exitMultiple: 9, growthPercent: 10, feePercent: 3))
        #expect(PaperLbo.caseFor("advanced-42") == LboCase(id: "advanced-42", ebitda: 90, entryMultiple: 9, debtPercent: 70, years: 6, repaymentPercent: 30, exitMultiple: 9.5, growthPercent: 5, feePercent: 2.5))
        #expect(PaperLbo.caseFor("advanced-999999999") == LboCase(id: "advanced-999999999", ebitda: 120, entryMultiple: 7, debtPercent: 65, years: 5, repaymentPercent: 70, exitMultiple: 6, growthPercent: 15, feePercent: 3))
        #expect(PaperLbo.caseFor("foundation-1234567890") == nil)
        #expect(PaperLbo.caseFor("standard-3") == nil)
        #expect(PaperLbo.caseFor("advanced-") == nil)
        #expect(PaperLbo.caseFor("advanced-٣") == nil)
    }

    @Test func advancedFeesArePaidWithEquityAndEbitdaCompounds() throws {
        let r = try #require(PaperLbo.calculateLbo(LboCase(
            id: "x", ebitda: 100, entryMultiple: 10, debtPercent: 60, years: 5,
            repaymentPercent: 50, exitMultiple: 10, growthPercent: 10, feePercent: 2
        )))
        #expect(r.entryEquity == 420) // 1,000 + 20 − 600
        #expect(abs(r.exitEbitda - 161.05) < 0.005)
        #expect(abs(r.exitEquity - 1310.51) < 0.005) // 1,610.51 − 300
    }

    @Test func returnsMatchTheWeb() throws {
        let baseline = try #require(PaperLbo.calculateLbo(PaperLbo.LBO_CASES[0]))
        #expect(baseline.entryEquity == 400 && baseline.exitEquity == 800 && baseline.moic == 2)
        #expect(abs(baseline.irrPercent - 14.869835499703509) < 1e-9)
        let advancedCase = try #require(PaperLbo.caseFor("advanced-42"))
        let advanced = try #require(PaperLbo.calculateLbo(advancedCase))
        #expect(abs(advanced.fees - 20.25) < 1e-9)
        #expect(abs(advanced.moic - 2.8447550721153863) < 1e-9)
        #expect(abs(advanced.irrPercent - 19.034854858116866) < 1e-9)
    }

    @Test func levelsNextCasesAndSavedDrafts() {
        #expect(PaperLbo.levelOf("baseline") == .standard)
        #expect(PaperLbo.levelOf(PaperLbo.nextCaseId(.advanced)) == .advanced)
        #expect(PaperLbo.nextCaseId(.standard, after: "two-year-square") == "baseline")
        #expect(PaperLbo.nextCaseId(.standard) == "baseline")
        func saved(_ caseId: String) -> String {
            #"{"schemaVersion":1,"caseRevision":1,"caseId":"\#(caseId)","moicInput":"2","irrInput":"","answerLocale":"en","status":"draft"}"#
        }
        #expect(PaperLbo.parseDraft(saved("foundation-7"))?.caseId == "foundation-7")
        #expect(PaperLbo.parseDraft(saved("nonsense")) == nil)
        #expect(PaperLbo.parseEstimate("2.5x", .moic) == 2.5)
        #expect(PaperLbo.parseEstimate("15%", .irr) == 15)
        #expect(PaperLbo.parseEstimate("-", .irr) == nil)
    }

    /// Each input against the web's `parseEstimate` for MOIC and IRR (nil = the web's null).
    @Test func estimatesParseAsTheWebDoes() {
        let cases: [(String, Double?, Double?)] = [
            ("2.1", 2.1, 2.1), ("2.1x", 2.1, nil), ("2.1X", 2.1, nil), (" 2.1 × ", 2.1, nil),
            ("15", 15, 15), ("15%", nil, 15), (".5", 0.5, 0.5), ("2.", 2, 2), ("+2", 2, 2),
            ("-2", nil, -2), ("-2%", nil, -2), ("-150", nil, nil), ("-100", nil, -100),
            ("abc", nil, nil), ("", nil, nil), ("x", nil, nil), ("1.2.3", nil, nil), ("1e3", nil, nil),
            ("٣", nil, nil), ("+.5x", 0.5, nil), ("-.5", nil, -0.5), ("15 %", nil, 15),
        ]
        for (raw, moic, irr) in cases {
            #expect(PaperLbo.parseEstimate(raw, .moic) == moic, "moic \(raw)")
            #expect(PaperLbo.parseEstimate(raw, .irr) == irr, "irr \(raw)")
        }
    }

    @Test func gradingTolerances() throws {
        let r = try #require(PaperLbo.calculateLbo(PaperLbo.LBO_CASES[0]))
        #expect(PaperLbo.gradeLbo(r, 2.1, 15) == PaperLbo.Grade(moic: true, irr: true))
        #expect(PaperLbo.gradeLbo(r, r.moic + 0.1, r.irrPercent - 1) == PaperLbo.Grade(moic: true, irr: true))
        #expect(PaperLbo.gradeLbo(r, r.moic + 0.11, r.irrPercent - 1.01) == PaperLbo.Grade(moic: false, irr: false))
    }

    @Test func sensitivityKeepsRepaymentWithinRange() throws {
        let full = PaperLbo.lboSensitivity(try #require(PaperLbo.caseFor("full-repayment")))
        #expect(full.exits == [7, 8, 9])
        #expect(full.rows.map(\.repaymentPercent) == [80, 90, 100])
        let moics: [[Double]] = [[1.55, 1.8, 2.05], [1.65, 1.9, 2.15], [1.75, 2, 2.25]]
        for (row, expected) in zip(full.rows, moics) {
            for (cell, moic) in zip(row.cells, expected) {
                #expect(abs((cell.result?.moic ?? -1) - moic) < 1e-6)
            }
        }
        #expect(full.rows.flatMap(\.cells).filter(\.base).map { [$0.exitMultiple, $0.repaymentPercent] } == [[8, 100]])
        let none = PaperLbo.lboSensitivity(try #require(PaperLbo.caseFor("no-repayment")))
        #expect(none.rows.map(\.repaymentPercent) == [0, 10, 20])
    }

    @Test func savedDraftsRoundTripAndRejectBadSaves() throws {
        let suite = "PaperLboTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(PaperLbo.readDraft(from: defaults) == PaperLbo.newDraft())
        #expect(PaperLbo.newDraft().caseId == "baseline")
        var draft = PaperLbo.newDraft("advanced-42")
        draft.moicInput = "2.8x"
        draft.irrInput = "19%"
        draft.status = .checked
        #expect(PaperLbo.saveDraft(draft, to: defaults))
        #expect(PaperLbo.readDraft(from: defaults) == draft)

        // Invalid saves fall back to the first Standard case.
        let long = String(repeating: "1", count: 81)
        for bad in [
            "", "null", "[]", "{}", "not json",
            #"{"schemaVersion":2,"caseId":"baseline","moicInput":"","irrInput":"","status":"draft"}"#,
            #"{"schemaVersion":1,"caseId":"baseline","moicInput":2,"irrInput":"","status":"draft"}"#,
            #"{"schemaVersion":1,"caseId":"baseline","moicInput":"","irrInput":"","status":"done"}"#,
            #"{"schemaVersion":1,"caseId":"baseline","moicInput":"\#(long)","irrInput":"","status":"draft"}"#,
        ] {
            #expect(PaperLbo.parseDraft(bad) == nil, "\(bad)")
            defaults.set(bad, forKey: PaperLbo.LBO_KEY)
            #expect(PaperLbo.readDraft(from: defaults) == PaperLbo.newDraft())
        }
        #expect(PaperLbo.parseDraft(nil) == nil)

        // Fields the web ignores don't matter; the read-back draft is normalized.
        let loose = PaperLbo.parseDraft(#"{"schemaVersion":1,"caseRevision":9,"caseId":"foundation-0007","moicInput":"\#(String(repeating: "1", count: 80))","irrInput":"","answerLocale":"fr","status":"revealed"}"#)
        #expect(loose?.caseId == "foundation-0007")
        #expect(loose?.caseRevision == 1 && loose?.answerLocale == "en" && loose?.status == .revealed)
    }
}
