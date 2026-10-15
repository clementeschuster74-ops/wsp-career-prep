import Foundation

/// The Paper LBO (src/lib/paperLbo.ts): a fictional buyout worked in your head (entry, debt
/// repayment, exit), its returns, the grading of the student's estimates and the saved case, at
/// three levels. Standard is the Coach release's nine cases (the cases, math, tolerances and
/// storage key are unchanged, so a case saved there reads back here as it was left). Foundation
/// and Advanced are generated from a seed kept in the case ID ("advanced-4821"), so they never run
/// out and reopen exactly.
enum PaperLbo {
    struct LboCase: Hashable, Sendable, Identifiable {
        var id: String
        var ebitda: Double
        var entryMultiple: Double
        var debtPercent: Double
        var years: Int
        var repaymentPercent: Double
        var exitMultiple: Double
        /// Advanced only: EBITDA compounding each year, and fees on entry EV paid with equity.
        var growthPercent: Double? = nil
        var feePercent: Double? = nil
    }

    static let LBO_CASES: [LboCase] = [
        LboCase(id: "baseline", ebitda: 100, entryMultiple: 10, debtPercent: 60, years: 5, repaymentPercent: 50, exitMultiple: 11),
        LboCase(id: "no-repayment", ebitda: 80, entryMultiple: 9, debtPercent: 60, years: 4, repaymentPercent: 0, exitMultiple: 12),
        LboCase(id: "full-repayment", ebitda: 120, entryMultiple: 8, debtPercent: 50, years: 5, repaymentPercent: 100, exitMultiple: 8),
        LboCase(id: "multiple-expansion", ebitda: 90, entryMultiple: 8.5, debtPercent: 65, years: 5, repaymentPercent: 40, exitMultiple: 11),
        LboCase(id: "contraction-loss", ebitda: 100, entryMultiple: 10, debtPercent: 60, years: 5, repaymentPercent: 0, exitMultiple: 9),
        LboCase(id: "repayment-led", ebitda: 75, entryMultiple: 12, debtPercent: 70, years: 6, repaymentPercent: 80, exitMultiple: 10),
        LboCase(id: "repayment-offsets-contraction", ebitda: 100, entryMultiple: 10, debtPercent: 50, years: 3, repaymentPercent: 20, exitMultiple: 9),
        LboCase(id: "unlevered-expansion", ebitda: 50, entryMultiple: 8, debtPercent: 0, years: 3, repaymentPercent: 0, exitMultiple: 10),
        LboCase(id: "two-year-square", ebitda: 100, entryMultiple: 8, debtPercent: 50, years: 2, repaymentPercent: 50, exitMultiple: 11),
    ]

    struct LboResult: Hashable, Sendable {
        let entryEV: Double
        let fees: Double
        let initialDebt: Double
        let entryEquity: Double
        let debtRepaid: Double
        let exitDebt: Double
        let exitEbitda: Double
        let exitEV: Double
        let exitEquity: Double
        let moic: Double
        let irrPercent: Double
    }

    /// Nil when the assumptions leave the sponsor no positive equity (some sensitivity corners).
    static func calculateLbo(_ c: LboCase) -> LboResult? {
        let entryEV = c.ebitda * c.entryMultiple
        let fees = (entryEV * (c.feePercent ?? 0)) / 100
        let initialDebt = (entryEV * c.debtPercent) / 100
        let entryEquity = entryEV + fees - initialDebt
        let debtRepaid = (initialDebt * c.repaymentPercent) / 100
        let exitDebt = initialDebt - debtRepaid
        let years = Double(c.years)
        let exitEbitda = c.ebitda * pow(1 + (c.growthPercent ?? 0) / 100, years)
        let exitEV = exitEbitda * c.exitMultiple
        let exitEquity = exitEV - exitDebt
        let moic = exitEquity / entryEquity
        let irrPercent = (pow(moic, 1 / years) - 1) * 100
        let values = [entryEV, fees, initialDebt, entryEquity, debtRepaid, exitDebt, exitEbitda, exitEV, exitEquity, moic, irrPercent]
        let valid = c.repaymentPercent >= 0 && c.repaymentPercent <= 100 && c.exitMultiple > 0
            && entryEquity > 0 && exitEquity > 0 && values.allSatisfy(\.isFinite)
        guard valid else { return nil }
        return LboResult(
            entryEV: entryEV, fees: fees, initialDebt: initialDebt, entryEquity: entryEquity,
            debtRepaid: debtRepaid, exitDebt: exitDebt, exitEbitda: exitEbitda, exitEV: exitEV,
            exitEquity: exitEquity, moic: moic, irrPercent: irrPercent
        )
    }

    enum LboLevel: String, Codable, CaseIterable, Hashable, Sendable {
        case foundation, standard, advanced
    }

    struct LevelInfo: Hashable, Sendable, Identifiable {
        let id: LboLevel
        let label: String
        let blurb: String
    }

    static let LBO_LEVELS: [LevelInfo] = [
        LevelInfo(id: .foundation, label: "Foundation",
                  blurb: "Round numbers. EBITDA stays flat and the business exits at its entry multiple."),
        LevelInfo(id: .standard, label: "Standard",
                  blurb: "Partial debt repayment, and an exit multiple that expands or contracts."),
        LevelInfo(id: .advanced, label: "Advanced",
                  blurb: "EBITDA growth, transaction fees and less friendly numbers."),
    ]

    /// The web's `^(foundation|advanced)-(\d{1,9})$`: a generated level and its seed (ASCII digits only).
    private static func generated(_ caseId: String) -> (level: LboLevel, seed: Int)? {
        for level in [LboLevel.foundation, .advanced] {
            let prefix = level.rawValue + "-"
            guard caseId.hasPrefix(prefix) else { continue }
            let digits = caseId.unicodeScalars.dropFirst(prefix.unicodeScalars.count)
            guard (1...9).contains(digits.count), digits.allSatisfy({ (48...57).contains($0.value) }),
                  let seed = Int(String(digits))
            else { return nil }
            return (level, seed)
        }
        return nil
    }

    static func levelOf(_ caseId: String) -> LboLevel {
        generated(caseId)?.level ?? .standard
    }

    /// A small seeded generator (mulberry32, bit for bit as the web's), so a seed always makes the
    /// same case.
    private struct Mulberry32 {
        var a: UInt32

        mutating func pick<T>(_ list: [T]) -> T {
            a &+= 0x6D2B_79F5
            var t = (a ^ (a >> 15)) &* (1 | a)
            t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
            let unit = Double(t ^ (t >> 14)) / 4_294_967_296
            return list[Int((unit * Double(list.count)).rounded(.down))]
        }
    }

    /// Foundation keeps the answer on a quarter turn (1.5×, 2.25×) so it can be done cleanly in
    /// your head; Advanced keeps returns plausible (1.3× to 4.5×). Each draw is retried until it
    /// fits. The draws run in the web's order, so the same seed makes the same case.
    private static func generate(_ level: LboLevel, _ seed: Int) -> LboCase? {
        var rng = Mulberry32(a: UInt32(truncatingIfNeeded: seed))
        let id = "\(level.rawValue)-\(seed)"
        for _ in 0..<200 {
            let c: LboCase
            if level == .foundation {
                let entryMultiple = rng.pick([6.0, 8, 10])
                let ebitda = rng.pick([50.0, 100, 150, 200])
                let debtPercent = rng.pick([50.0, 60])
                let years = rng.pick([3, 5])
                let repaymentPercent = rng.pick([0.0, 50, 100])
                c = LboCase(id: id, ebitda: ebitda, entryMultiple: entryMultiple, debtPercent: debtPercent,
                            years: years, repaymentPercent: repaymentPercent, exitMultiple: entryMultiple)
            } else {
                let entryMultiple = rng.pick([7.0, 7.5, 8, 8.5, 9, 9.5, 10, 11])
                let ebitda = rng.pick([40.0, 60, 75, 90, 120, 150, 180])
                let debtPercent = rng.pick([50.0, 55, 60, 65, 70])
                let years = rng.pick([4, 5, 6])
                let repaymentPercent = rng.pick([20.0, 30, 40, 50, 60, 70, 80])
                let exitMultiple = entryMultiple + rng.pick([-1.0, -0.5, 0, 0.5, 1, 1.5])
                let growthPercent = rng.pick([4.0, 5, 6, 8, 10, 12, 15])
                let feePercent = rng.pick([2.0, 2.5, 3])
                c = LboCase(id: id, ebitda: ebitda, entryMultiple: entryMultiple, debtPercent: debtPercent,
                            years: years, repaymentPercent: repaymentPercent, exitMultiple: exitMultiple,
                            growthPercent: growthPercent, feePercent: feePercent)
            }
            guard let r = calculateLbo(c) else { continue }
            let fits = level == .foundation
                ? r.moic >= 1.25 && (r.moic * 4).rounded(.towardZero) == r.moic * 4
                : r.moic >= 1.3 && r.moic <= 4.5
            if fits { return c }
        }
        return nil
    }

    /// The case behind an ID: a Standard case, or the Foundation or Advanced case its seed makes.
    /// A generated ID with leading zeros ("advanced-0042") makes the case "advanced-42".
    static func caseFor(_ caseId: String) -> LboCase? {
        if let g = generated(caseId) { return generate(g.level, g.seed) }
        return LBO_CASES.first { $0.id == caseId }
    }

    /// The case after this one at a level: Standard steps through its nine; the others draw a new seed.
    static func nextCaseId(_ level: LboLevel, after: String? = nil) -> String {
        if level == .standard {
            let i = LBO_CASES.firstIndex { $0.id == after } ?? -1
            return LBO_CASES[(i + 1) % LBO_CASES.count].id
        }
        while true {
            let id = "\(level.rawValue)-\(Int.random(in: 1...999_999_999))"
            if id != after, caseFor(id) != nil { return id }
        }
    }

    struct SensitivityCell: Hashable, Sendable {
        let exitMultiple: Double
        let repaymentPercent: Double
        let base: Bool
        let result: LboResult?
    }

    struct SensitivityRow: Hashable, Sendable {
        let repaymentPercent: Double
        let cells: [SensitivityCell]
    }

    struct Sensitivity: Hashable, Sendable {
        let exits: [Double]
        let rows: [SensitivityRow]
    }

    /// Exit multiple ±1× across the columns; repayment ±10 points down the rows, kept within 0–100%.
    static func lboSensitivity(_ c: LboCase) -> Sensitivity {
        let p = c.repaymentPercent
        let repayments = p <= 10 ? [p, p + 10, p + 20] : p >= 90 ? [p - 20, p - 10, p] : [p - 10, p, p + 10]
        let exits = [c.exitMultiple - 1, c.exitMultiple, c.exitMultiple + 1]
        return Sensitivity(exits: exits, rows: repayments.map { repaymentPercent in
            SensitivityRow(repaymentPercent: repaymentPercent, cells: exits.map { exitMultiple in
                var variant = c
                variant.exitMultiple = exitMultiple
                variant.repaymentPercent = repaymentPercent
                return SensitivityCell(
                    exitMultiple: exitMultiple, repaymentPercent: repaymentPercent,
                    base: exitMultiple == c.exitMultiple && repaymentPercent == p,
                    result: calculateLbo(variant)
                )
            })
        })
    }

    enum EstimateKind: String, Codable, CaseIterable, Hashable, Sendable {
        case moic, irr
    }

    /// "2.1", "2.1x", "15", "15%", ".5": nil when it isn't a number (MOIC ≥ 0, IRR ≥ −100%).
    /// Digits are ASCII only and exponents aren't numbers, as the web's pattern has it.
    static func parseEstimate(_ raw: String, _ kind: EstimateKind) -> Double? {
        var text = Utils.trim(raw)
        let suffixes: Set<Character> = kind == .moic ? ["x", "X", "×"] : ["%"]
        // `text` has no leading space, so trimming both ends here is the web's `trimEnd`.
        if let last = text.last, suffixes.contains(last) { text = Utils.trim(String(text.dropLast())) }

        var body = Substring(text)
        var negative = false
        if body.first == "+" {
            body = body.dropFirst()
        } else if kind == .irr, body.first == "-" {
            body = body.dropFirst()
            negative = true
        }
        let parts = body.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let whole = parts[0]
        let fraction = parts.count > 1 ? parts[1] : ""
        func isDigits(_ s: Substring) -> Bool { s.unicodeScalars.allSatisfy { (48...57).contains($0.value) } }
        guard isDigits(whole), isDigits(fraction), !whole.isEmpty || !fraction.isEmpty else { return nil }

        let normalized = "\(negative ? "-" : "")\(whole.isEmpty ? "0" : whole).\(fraction.isEmpty ? "0" : fraction)"
        guard let value = Double(normalized), value.isFinite, value >= (kind == .moic ? 0 : -100) else { return nil }
        return value
    }

    /// Within ±0.10× MOIC and ±1 percentage point IRR (a hair of float slack).
    private static func within(_ actual: Double, _ estimate: Double, _ tolerance: Double) -> Bool {
        abs(actual - estimate) <= tolerance + Double.ulpOfOne * max(1, abs(actual)) * 8
    }

    struct Grade: Hashable, Sendable {
        let moic: Bool
        let irr: Bool
    }

    static func gradeLbo(_ r: LboResult, _ moic: Double, _ irr: Double) -> Grade {
        Grade(moic: within(r.moic, moic, 0.1), irr: within(r.irrPercent, irr, 1))
    }

    /// The saved case: one per device, in the Coach release's shape and JSON keys (answerLocale
    /// stays "en").
    struct LboDraft: Codable, Hashable, Sendable {
        enum Status: String, Codable, CaseIterable, Hashable, Sendable {
            case draft, checked, revealed
        }

        var schemaVersion = 1
        var caseRevision = 1
        var caseId: String
        var moicInput = ""
        var irrInput = ""
        var answerLocale = "en"
        var status: Status = .draft
    }

    /// The UserDefaults key, the web's localStorage key. The value is the draft's JSON text, so a
    /// view can watch it with `@AppStorage(PaperLbo.LBO_KEY)` and every window shows the same case
    /// (the web's cross-tab `storage` sync): read it back with `parseDraft(_:) ?? newDraft()`.
    static let LBO_KEY = "wspPaperLbo.v1"

    static func newDraft(_ caseId: String = PaperLbo.LBO_CASES[0].id) -> LboDraft {
        LboDraft(caseId: caseId)
    }

    /// The fields a saved case is checked on. Others (caseRevision, answerLocale) are ignored, as
    /// on the web; a field of the wrong type makes the whole save unreadable.
    private struct SavedFields: Decodable {
        let schemaVersion: Double?
        let caseId: String?
        let moicInput: String?
        let irrInput: String?
        let status: String?
    }

    /// A saved case read back: nil when missing, unreadable or not a case this app can make.
    /// Input lengths count UTF-16 units, as JavaScript's `length` does.
    static func parseDraft(_ raw: String?) -> LboDraft? {
        guard let raw, let data = raw.data(using: .utf8),
              let d = try? JSONDecoder().decode(SavedFields.self, from: data),
              d.schemaVersion == 1,
              let caseId = d.caseId, caseFor(caseId) != nil,
              let moicInput = d.moicInput, moicInput.utf16.count <= 80,
              let irrInput = d.irrInput, irrInput.utf16.count <= 80,
              let status = d.status.flatMap(LboDraft.Status.init(rawValue:))
        else { return nil }
        var draft = newDraft(caseId)
        draft.moicInput = moicInput
        draft.irrInput = irrInput
        draft.status = status
        return draft
    }

    static func readDraft(from defaults: UserDefaults = StoreFiles.defaults) -> LboDraft {
        parseDraft(defaults.string(forKey: LBO_KEY)) ?? newDraft()
    }

    /// False when this device can't save. UserDefaults reports no write failures, so only a draft
    /// that can't be encoded returns false.
    @discardableResult
    static func saveDraft(_ d: LboDraft, to defaults: UserDefaults = StoreFiles.defaults) -> Bool {
        guard let data = try? JSONEncoder().encode(d), let text = String(data: data, encoding: .utf8) else { return false }
        defaults.set(text, forKey: LBO_KEY)
        return true
    }
}
