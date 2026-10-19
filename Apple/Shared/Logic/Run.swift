import Foundation
import Synchronization

/// A sealed drill's run (src/lib/run.ts): its set as it was when it started, so answering a
/// question (which can move it out of Redo Shaky, say) never reshuffles the set under the student.
/// The web keeps it per browser tab, in sessionStorage, under the drill's address without the
/// question; here it is kept in memory for the app session (the web's per-tab lifetime), under the
/// same key: `run:/questions?set=core%3Aaccounting&from=%2Fhome`.
struct Run: Hashable, Sendable {
    var numbers: [String]
    var before: [String: QuestionMeta.ScoreBand]
    /// When it started, milliseconds since 1970.
    var at: Double

    private static let runs = Mutex<[String: Run]>([:])

    /// `runKey`: a drill's key, from its set and the page it was opened from.
    static func key(_ set: DrillSet, from: String?) -> String {
        var params = [("set", set.param)]
        if let from { params.append(("from", from)) }
        return "run:\(Routes.WebPage.questionBank.path)?\(Routes.encode(params))"
    }

    /// `getRun`
    static func get(_ key: String) -> Run? {
        runs.withLock { $0[key] }
    }

    /// `startRun`: freezes `xs` (and the band each is at now), and remembers it.
    @discardableResult
    static func start(_ key: String, _ xs: [Question], _ drills: [String: Progress.DrillRecord], at: Double = Progress.now()) -> Run {
        let run = Run(
            numbers: xs.map(\.number),
            before: Dictionary(xs.map { ($0.number, Progress.scoreBandOf(drills[$0.id])) }, uniquingKeysWith: { _, last in last }),
            at: at
        )
        runs.withLock { $0[key] = run }
        return run
    }

    /// `clearRun`
    static func clear(_ key: String) {
        runs.withLock { _ = $0.removeValue(forKey: key) }
    }

    /// `runFor`: a question page's run: the one this drill is in if it holds the question (and the
    /// drill isn't being started afresh, `drill=1`), otherwise a new one from the set as it is now.
    static func runFor(_ key: String, _ set: [Question], _ drills: [String: Progress.DrillRecord], number: String, fresh: Bool) -> Run {
        if !fresh, let saved = get(key), saved.numbers.contains(number) { return saved }
        return start(key, set, drills)
    }

    private static let RANK: [QuestionMeta.ScoreBand: Int] = [.none: -1, .shaky: 0, .almost: 1, .nailed: 2]

    /// The Finish summary: how many of the run's questions were drilled since it started, how many
    /// came up a band, and how many now sit at Nailed It.
    struct Summary: Hashable, Sendable {
        var total: Int
        var drilled: Int
        var up: Int
        var nailed: Int
    }

    /// `runSummary`
    static func summary(_ run: Run, _ drills: [String: Progress.DrillRecord], in catalog: Catalog) -> Summary {
        let xs = run.numbers.compactMap { catalog.question(number: $0) }
        func now(_ x: Question) -> QuestionMeta.ScoreBand { Progress.scoreBandOf(drills[x.id]) }
        return Summary(
            total: xs.count,
            drilled: xs.filter { (drills[$0.id]?.at ?? 0) >= run.at }.count,
            up: xs.filter { RANK[now($0)]! > RANK[run.before[$0.number] ?? .none]! }.count,
            nailed: xs.filter { now($0) == .nailed }.count
        )
    }
}
