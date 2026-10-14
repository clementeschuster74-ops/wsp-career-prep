import Foundation

/// The student's drill results and the scores read from them (src/data/progress.ts). The types match
/// the web's stored JSON (Apple/docs/questions-spec.md §1.5); storing them is phase 1b's.
enum Progress {
    /// One finished drill: the verdict, how each scored key point went (in key point order), whether
    /// they needed teaching first, and the wording they were asked. `at` is milliseconds since 1970.
    struct Attempt: Codable, Hashable, Sendable {
        var at: Double
        var verdict: Drill.Verdict
        var points: [Drill.PointResult]
        var helped: Bool?
        var wording: String?
        /// What it missed, in a sentence, when the AI scored it.
        var takeaway: String?
    }

    /// Per question: the latest verdict, the wordings drilled so far (so drills rotate), and the last
    /// few attempts, oldest first.
    struct DrillRecord: Codable, Hashable, Sendable {
        var verdict: Drill.Verdict
        var at: Double
        var asked: [String]?
        var attempts: [Attempt]?
    }

    /// The student's own questions ("My questions") have ids "my-1", "my-2", ….
    static func isOwn(_ x: Question) -> Bool {
        x.id.hasPrefix("my-")
    }

    /// How a question's latest drill scored, out of 10 ("7/10"). Drills saved before scores were kept
    /// per key point have no score to show ("Not scored"); nil when it hasn't been drilled.
    static func scoreLabel(_ record: DrillRecord? = nil) -> String? {
        guard let record else { return nil }
        return lastScore(record).map { "\($0)/10" } ?? "Not scored"
    }

    /// The latest drill's score out of 10, when there is one: nil without a record, without
    /// attempts, or when the last attempt has no points (an earlier attempt never stands in).
    static func lastScore(_ record: DrillRecord? = nil) -> Int? {
        guard let last = record?.attempts?.last, !last.points.isEmpty else { return nil }
        return Drill.outOf10(last.points, last.helped ?? false)
    }

    /// Which score band a question falls in, for the Question Bank's Score filter.
    static func scoreBandOf(_ record: DrillRecord? = nil) -> QuestionMeta.ScoreBand {
        guard let score = lastScore(record) else { return QuestionMeta.ScoreBand.none }
        return QuestionMeta.SCORE_BANDS.first { score >= $0.min && score <= $0.max }!.id
    }
}
