import Foundation
import Testing
@testable import WSPPrep

/// PaperLbo (src/lib/paperLbo.ts) against the web code's outputs (wave1-paperlbo.json): the cases
/// that 70 seeds make at both generated levels (wrapping and out-of-range seeds included) and
/// malformed IDs, their returns, sensitivity grids at the repayment edges, estimates, grading
/// either side of each tolerance, the Standard order and saved drafts. Returns go through `pow`,
/// which may differ from V8's in the last bit, so they compare within 1e-9 (relative).
struct PaperLboGoldenTests {
    struct Case: Decodable, Equatable, CustomStringConvertible {
        let id: String
        let ebitda: Double
        let entryMultiple: Double
        let debtPercent: Double
        let years: Int
        let repaymentPercent: Double
        let exitMultiple: Double
        let growthPercent: Double?
        let feePercent: Double?

        init(_ c: PaperLbo.LboCase) {
            id = c.id
            ebitda = c.ebitda
            entryMultiple = c.entryMultiple
            debtPercent = c.debtPercent
            years = c.years
            repaymentPercent = c.repaymentPercent
            exitMultiple = c.exitMultiple
            growthPercent = c.growthPercent
            feePercent = c.feePercent
        }

        var lbo: PaperLbo.LboCase {
            PaperLbo.LboCase(
                id: id, ebitda: ebitda, entryMultiple: entryMultiple, debtPercent: debtPercent, years: years,
                repaymentPercent: repaymentPercent, exitMultiple: exitMultiple, growthPercent: growthPercent,
                feePercent: feePercent
            )
        }

        var description: String { id }
    }

    struct Golden: Decodable {
        struct Made: Decodable {
            let id: String
            let level: PaperLbo.LboLevel
            let `case`: Case?
        }
        struct Returns: Decodable {
            let id: String
            let result: [String: Double]?
        }
        struct Corner: Decodable {
            let `case`: Case
            let result: [String: Double]?
        }
        struct Grid: Decodable {
            struct Row: Decodable {
                struct Cell: Decodable {
                    let exitMultiple: Double
                    let repaymentPercent: Double
                    let base: Bool
                    let result: [String: Double]?
                }
                let repaymentPercent: Double
                let cells: [Cell]
            }
            struct Sensitivity: Decodable {
                let exits: [Double]
                let rows: [Row]
            }
            let `case`: Case
            let sensitivity: Sensitivity
        }
        struct Estimate: Decodable {
            let raw: String
            let moic: Double?
            let irr: Double?
        }
        struct Graded: Decodable {
            struct Grade: Decodable {
                let moic: Bool
                let irr: Bool
            }
            let id: String
            let moic: Double
            let irr: Double
            let grade: Grade
        }
        struct Draft: Decodable {
            let raw: String?
            let draft: PaperLbo.LboDraft?
        }
        struct Level: Decodable {
            let id: PaperLbo.LboLevel
            let label: String
            let blurb: String
        }
        let LBO_KEY: String
        let newDraft: PaperLbo.LboDraft
        let cases: [Made]
        let results: [Returns]
        let corners: [Corner]
        let sensitivity: [Grid]
        let estimates: [Estimate]
        let grades: [Graded]
        /// [after or nil, the next Standard case].
        let next: [[String?]]
        let drafts: [Draft]
        let levels: [Level]
    }

    static func fields(_ r: PaperLbo.LboResult) -> [String: Double] {
        [
            "entryEV": r.entryEV, "fees": r.fees, "initialDebt": r.initialDebt, "entryEquity": r.entryEquity,
            "debtRepaid": r.debtRepaid, "exitDebt": r.exitDebt, "exitEbitda": r.exitEbitda, "exitEV": r.exitEV,
            "exitEquity": r.exitEquity, "moic": r.moic, "irrPercent": r.irrPercent,
        ]
    }

    static func close(_ r: PaperLbo.LboResult?, _ web: [String: Double]?) -> Bool {
        guard let r, let web else { return r == nil && web == nil }
        let mine = fields(r)
        return mine.keys.sorted() == web.keys.sorted()
            && mine.allSatisfy { key, value in abs(value - web[key]!) <= 1e-9 * max(1, abs(web[key]!)) }
    }

    @Test func seedsAndIdsMakeTheWebsCases() throws {
        let golden = try Wave1Goldens.load(Golden.self, "paperlbo")
        #expect(golden.cases.count > 140)
        for g in golden.cases {
            #expect(PaperLbo.levelOf(g.id) == g.level, "\(g.id.debugDescription)")
            #expect(PaperLbo.caseFor(g.id).map { Case($0) } == g.case, "\(g.id.debugDescription)")
        }
    }

    @Test func returnsAndGridsMatchTheWeb() throws {
        let golden = try Wave1Goldens.load(Golden.self, "paperlbo")
        for g in golden.results {
            let c = try #require(PaperLbo.caseFor(g.id))
            #expect(Self.close(PaperLbo.calculateLbo(c), g.result), "\(g.id)")
        }
        for g in golden.corners {
            #expect(Self.close(PaperLbo.calculateLbo(g.case.lbo), g.result), "\(g.case)")
        }
        for g in golden.sensitivity {
            let grid = PaperLbo.lboSensitivity(g.case.lbo)
            #expect(grid.exits == g.sensitivity.exits, "\(g.case)")
            #expect(grid.rows.map(\.repaymentPercent) == g.sensitivity.rows.map(\.repaymentPercent), "\(g.case)")
            for (row, web) in zip(grid.rows, g.sensitivity.rows) {
                #expect(row.cells.count == web.cells.count)
                for (cell, w) in zip(row.cells, web.cells) {
                    #expect(cell.exitMultiple == w.exitMultiple && cell.repaymentPercent == w.repaymentPercent && cell.base == w.base, "\(g.case)")
                    #expect(Self.close(cell.result, w.result), "\(g.case) \(cell.exitMultiple)× \(cell.repaymentPercent)%")
                }
            }
        }
    }

    @Test func estimatesAndGradesMatchTheWeb() throws {
        let golden = try Wave1Goldens.load(Golden.self, "paperlbo")
        for e in golden.estimates {
            #expect(PaperLbo.parseEstimate(e.raw, .moic) == e.moic, "\(e.raw.debugDescription) moic")
            #expect(PaperLbo.parseEstimate(e.raw, .irr) == e.irr, "\(e.raw.debugDescription) irr")
        }
        for g in golden.grades {
            let r = try #require(PaperLbo.caseFor(g.id).flatMap(PaperLbo.calculateLbo))
            let grade = PaperLbo.gradeLbo(r, g.moic, g.irr)
            #expect(grade.moic == g.grade.moic && grade.irr == g.grade.irr, "\(g.id) \(g.moic)× \(g.irr)%")
        }
    }

    @Test func orderDraftsAndLevelsMatchTheWeb() throws {
        let golden = try Wave1Goldens.load(Golden.self, "paperlbo")
        #expect(PaperLbo.LBO_KEY == golden.LBO_KEY)
        #expect(PaperLbo.newDraft() == golden.newDraft)
        for pair in golden.next {
            #expect(PaperLbo.nextCaseId(.standard, after: pair[0]) == pair[1], "\(pair)")
        }
        for d in golden.drafts {
            #expect(PaperLbo.parseDraft(d.raw) == d.draft, "\(d.raw.debugDescription)")
        }
        #expect(PaperLbo.LBO_LEVELS.map(\.id) == golden.levels.map(\.id))
        #expect(PaperLbo.LBO_LEVELS.map(\.label) == golden.levels.map(\.label))
        #expect(PaperLbo.LBO_LEVELS.map(\.blurb) == golden.levels.map(\.blurb))
    }
}
