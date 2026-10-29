import Foundation

/// Scoring for a one-question drill (src/data/drill.ts). With no AI, it checks the student's answer
/// against each key point by the point's important words; the AI scores against the same key points
/// as its rubric (`scoreFromAI`), and the rest of the flow stays the same.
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

    /// How an answer was built, judged against the question's framework. Raw values are the web's.
    enum Delivery: String, Codable, Hashable, Sendable {
        case pass, fail
    }

    /// A drill's score out of 10, from its key points: full credit for a hit, half for a partial.
    /// Needing to be taught caps it at 4, since the answer wasn't theirs. A delivery fail caps it at
    /// 9, so Nailed It takes every point and a pass (no delivery verdict scores on content alone).
    /// A hint caps it at 9 too: they got there with a nudge. No points scores 10. Halves round up,
    /// as JavaScript's `Math.round` does for these non-negative scores.
    static func outOf10(
        _ points: [PointResult], _ helped: Bool = false, _ delivery: Delivery? = nil, _ hinted: Bool = false
    ) -> Int {
        let credit = points.reduce(0.0) { n, p in n + (p == .hit ? 1 : p == .partial ? 0.5 : 0) }
        let score = points.isEmpty ? 10 : Int((credit / Double(points.count) * 10).rounded(.toNearestOrAwayFromZero))
        if helped { return min(score, 4) }
        return delivery == .fail || hinted ? min(score, 9) : score
    }

    /// A "Watch out: …" key point is a trap to avoid, not something to say. The web's
    /// `/^Watch out:\s*/i`: without the `u` flag, `i` folds ASCII letters only.
    static func isWatchOut(_ point: String) -> Bool {
        let head = Array(point.utf8.prefix(10))
        return head.count == 10 && zip(head, "watch out:".utf8).allSatisfy { lowerASCII($0) == $1 }
    }

    /// Words that carry no meaning on their own, so they never count toward a match.
    private static let STOP = Set(
        ("the a an and or but of to in on at for from by with as is are was were be been it its this "
            + "that these those you your their they them what which who how why when than then so if not "
            + "no don't do does can could would should will just only also more most less very into out "
            + "about over under per each any all both some such like vs via")
            .split(separator: " ").map(String.init)
    )

    /// The web's `words`: normalize, turn everything outside `[a-z0-9%$&/ -]` into a space, split on
    /// spaces, "/" and "-", and keep words longer than two characters that aren't stop words. What
    /// survives is ASCII, so a word is a run of `[a-z0-9%$&]` and bytes count as JavaScript's units.
    private static func words(_ text: String) -> [String] {
        var out: [String] = []
        var word: [UInt8] = []
        func flush() {
            if word.count > 2 {
                let w = String(decoding: word, as: UTF8.self)
                if !STOP.contains(w) { out.append(w) }
            }
            word.removeAll(keepingCapacity: true)
        }
        for byte in Utils.normalize(text).utf8 {
            switch byte {
            case 0x61...0x7A, 0x30...0x39, 0x25, 0x24, 0x26: word.append(byte) // a-z 0-9 % $ &
            default: flush()
            }
        }
        flush()
        return out
    }

    /// The words a key point expects the answer to contain (the trap prefix doesn't count), each once,
    /// in order.
    static func keywordsOf(_ point: String) -> [String] {
        let body = isWatchOut(point) ? String(String.UnicodeScalarView(point.unicodeScalars.dropFirst(10))) : point
        var seen = Set<String>()
        return words(body).filter { seen.insert($0).inserted }
    }

    /// Rules scoring: a hit when the answer has at least half the point's words, partial at a quarter.
    static func scorePoint(_ point: String, _ answer: String) -> PointResult {
        let want = keywordsOf(point)
        if want.isEmpty { return .hit }
        let have = Set(words(answer))
        let share = Double(want.filter { have.contains($0) }.count) / Double(want.count)
        return share >= 0.5 ? .hit : share >= 0.25 ? .partial : .missed
    }

    /// Scored by AI, or by the local rules (which match key terms).
    enum ScoredBy: String, Codable, Hashable, Sendable, CaseIterable {
        case ai, rules
    }

    /// A drill's result. Keys are the web's `DrillScore`.
    struct DrillScore: Codable, Hashable, Sendable {
        struct Point: Codable, Hashable, Sendable {
            var point: String
            var result: PointResult
            /// The AI's one-line comment on the point, when AI scored it.
            var note: String?
        }

        /// One per must-say point, in order; "Watch out" points are reminders, not scored.
        var points: [Point]
        var watchOut: String?
        /// Whether the AI flagged the student falling into the trap.
        var trapped: Bool?
        var verdict: Verdict
        var by: ScoredBy
        /// They were stuck and got the explanation before answering, so the score is capped at 4.
        var helped: Bool?
        /// They took a hint before answering, so the score is capped at 9 (Almost There).
        var hinted: Bool?
        /// The first attempt's score out of 10, when this is the retry after coaching.
        var first: Int?
        /// What the answer left out or got wrong, a short sentence each (from the AI).
        var missed: [String]?
        /// What the answer missed, in a sentence, for Focus Areas (from the AI).
        var takeaway: String?
        /// How the answer was built against the question's framework, when the AI judged it.
        var delivery: DeliveryNote?
    }

    /// The AI's verdict on delivery and its one-line note (`DrillScore.delivery`).
    struct DeliveryNote: Codable, Hashable, Sendable {
        var result: Delivery
        var note: String
    }

    static func scoreAnswer(_ question: Question, _ answer: String) -> DrillScore {
        let all = question.keyPoints ?? []
        let points = all.filter { !isWatchOut($0) }.map { DrillScore.Point(point: $0, result: scorePoint($0, answer)) }
        return DrillScore(
            points: points, watchOut: all.first(where: isWatchOut),
            verdict: verdictOf(points.map(\.result)), by: .rules
        )
    }

    /// The same score shape from the AI's per-point results, or nil when it returned a different
    /// number of results than the question has must-say points. A note it left out stays off its
    /// point; an empty takeaway or missed list is dropped. Full marks on content but built badly
    /// (`delivery` fail) isn't ready yet: it reads as almost.
    static func scoreFromAI(
        _ question: Question,
        results: [PointResult],
        notes: [String],
        fellIntoTrap: Bool,
        takeaway: String? = nil,
        missed: [String]? = nil,
        delivery: Delivery? = nil,
        deliveryNote: String? = nil
    ) -> DrillScore? {
        let all = question.keyPoints ?? []
        let must = all.filter { !isWatchOut($0) }
        guard results.count == must.count else { return nil }
        let points = must.indices.map { i in
            DrillScore.Point(point: must[i], result: results[i], note: i < notes.count ? notes[i] : nil)
        }
        let verdict = verdictOf(results)
        return DrillScore(
            points: points, watchOut: all.first(where: isWatchOut), trapped: fellIntoTrap,
            verdict: delivery == .fail && verdict == .ready ? .almost : verdict, by: .ai,
            missed: missed?.isEmpty == false ? missed : nil,
            takeaway: takeaway?.isEmpty == false ? takeaway : nil,
            delivery: delivery.map { DeliveryNote(result: $0, note: deliveryNote ?? "") }
        )
    }

    /// Ready at 85% credit or more, almost at 50%, else needs work. No points is ready.
    /// The web takes `{ result }[]`; callers pass `score.points.map(\.result)`.
    static func verdictOf(_ results: [PointResult]) -> Verdict {
        if results.isEmpty { return .ready }
        let credit = results.reduce(0.0) { n, r in n + (r == .hit ? 1 : r == .partial ? 0.5 : 0) }
        let share = credit / Double(results.count)
        return share >= 0.85 ? .ready : share >= 0.5 ? .almost : .needsWork
    }

    enum Quality: String, Codable, Hashable, Sendable, CaseIterable {
        case strong, partial, wrong
        case nonAnswer = "non_answer"
    }

    /// The rule-based stand-in for the AI's read on an answer.
    static func qualityOf(_ score: DrillScore, _ text: String) -> Quality {
        isStuck(text) ? .nonAnswer : score.verdict == .ready ? .strong : .partial
    }

    static let RETRY_COACHING =
        "Good start, but there’s more to it. Think about what else changes, then give me the whole answer again, start to finish."

    /// When a retry only adds a piece instead of the whole answer: what gets scored is one complete
    /// answer, so ask for it once more.
    static let WHOLE_ANSWER = "That’s part of it. Now put it all together for me in one answer, start to finish."

    // After the result, the student can keep talking about this question. Replies stay on answering
    // it well; a couple of turns that wander off it earn an offer to continue as a study session.

    /// How much of what the student said is about this question (its wording, key points, answer),
    /// from 0 to 1. Saying nothing counts as on topic.
    static func relevance(_ question: Question, _ text: String) -> Double {
        var seen = Set<String>()
        let said = words(text).filter { seen.insert($0).inserted }
        if said.isEmpty { return 1 }
        let vocab = Set(words("\(question.q) \(question.a) \((question.keyPoints ?? []).joined(separator: " "))"))
        return Double(said.filter { vocab.contains($0) }.count) / Double(said.count)
    }

    static func wantsRetry(_ text: String) -> Bool {
        matches(#"(?:again|retry|redo|one more|another go)"#, text)
    }

    struct CoachTurn: Hashable, Sendable {
        enum Kind: String, Hashable, Sendable {
            case explain, redirect, handoff
        }
        var kind: Kind
        var text: String
    }

    /// On topic: the key point closest to what they asked, backed by the ideal answer's matching
    /// sentence. Off topic once: a nudge back. Off topic again: the study-session offer.
    static func coachTurn(_ question: Question, _ score: DrillScore, _ text: String, _ drift: Int) -> CoachTurn {
        if relevance(question, text) >= 0.34 {
            let asked = Set(words(text))
            func overlap(_ s: String) -> Int { keywordsOf(s).filter { asked.contains($0) }.count }
            // The web's stable sort, then [0]: the first point with the most overlap, a miss before a hit.
            var best: DrillScore.Point?
            var bestKey = (0, 0)
            for p in score.points {
                let key = (overlap(p.point), p.result != .hit ? 1 : 0)
                if best == nil || key > bestKey {
                    best = p
                    bestKey = key
                }
            }
            let sentences = sentencesOf(question.a)
            var support = sentences[0]
            if let best {
                var most = overlap(support + best.point)
                for s in sentences.dropFirst() {
                    let n = overlap(s + best.point)
                    if n > most {
                        support = s
                        most = n
                    }
                }
                return CoachTurn(
                    kind: .explain,
                    text: "The piece to land here: \(dropFinalPeriod(best.point)). \(support) Want to try the full answer again?"
                )
            }
            return CoachTurn(kind: .explain, text: "\(support) Want to try the full answer again?")
        }
        return drift >= 1
            ? CoachTurn(
                kind: .handoff,
                text: "We're getting past this one question. I'm here to help you answer it well, but a study session is the place to dig into the bigger topic."
            )
            : CoachTurn(
                kind: .redirect,
                text: "Let's keep this to answering the question well. Is there a part of the answer you'd like to work on?"
            )
    }

    /// A non-answer: "I don't know", "no idea", "pass". The AI decides when it's set up; this is the
    /// rule-based stand-in, for short replies only (a longer reply is an attempt, even if unsure).
    static func isStuck(_ text: String) -> Bool {
        text.unicodeScalars.split(whereSeparator: Utils.isJSSpace).count <= 8
            && matches(
                #"(?:i\#(space)*(?:really\#(space)*)?(?:don'?t|do not|dunno)\#(space)*know|idk|no idea|not sure|no clue|pass|skip|i'?m stuck|stuck)"#,
                text
            )
    }

    /// The rule-based explanation: the key points, said plainly.
    static func explainFromKeyPoints(_ question: Question) -> String {
        (question.keyPoints ?? []).filter { !isWatchOut($0) }.map(dropFinalPeriod).joined(separator: ". ") + "."
    }

    /// After being helped, the result counts as needing work (capped at 4/10) however the say-back scores.
    static func markHelped(_ score: DrillScore) -> DrillScore {
        var helped = score
        helped.helped = true
        helped.verdict = .needsWork
        return helped
    }

    /// After a hint, the best it can be is Almost There, however the answer scores.
    static func markHinted(_ score: DrillScore) -> DrillScore {
        var hinted = score
        hinted.hinted = true
        if hinted.verdict == .ready { hinted.verdict = .almost }
        return hinted
    }

    /// Hints, in order, built only from the question's own content (no AI): how many steps the
    /// answer has and the first of them (from its framework), then the next. A question without a
    /// framework uses its first two key points. After those, there are no more.
    static func hintsFor(_ question: Question) -> [String] {
        func bare(_ t: String) -> String {
            var s = Utils.trim(t)
            while s.hasSuffix(".") { s.removeLast() }
            return s
        }
        let steps = (question.framework ?? []).map(bare)
        if steps.count >= 2 {
            return ["Build it in \(steps.count) steps. Start with: \(steps[0]).", "Next step: \(steps[1])."]
        }
        let points = (question.keyPoints ?? []).filter { !isWatchOut($0) }.map(bare)
        return (points.first.map { ["Make sure you cover this: \($0)."] } ?? [])
            + (points.count > 1 ? ["And this: \(points[1])."] : [])
    }

    static let NO_MORE_HINTS = "That’s all the hints for this one. Show the answer if you’re stuck."

    /// Asking for a hint in words, typed or said ("hint", "can I get a hint?").
    static func wantsHint(_ text: String) -> Bool {
        text.range(
            of: #"^\s*(a )?(hint|(can|could|may) i (get|have) a hint|give me a hint|any hints?)( please)?\W*$"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil
    }

    /// Which wording to ask this time: any of the main question and its variants, at random. It never
    /// repeats the wording asked last (`avoid`, or the most recent in `asked`), so a retry or the next
    /// drill always sounds different. `asked` is oldest first, most recent last.
    static func pickWording(_ question: Question, _ asked: [String] = [], _ avoid: String? = nil) -> String {
        let all = [question.q] + (question.variants ?? [])
        let last = avoid ?? asked.last
        let pool = all.count > 1 ? all.filter { $0 != last } : all
        // The pool is empty only when every wording is the one to avoid; the web then returns undefined.
        return pool.randomElement() ?? question.q
    }

    // MARK: - JavaScript regex and string rules

    /// JavaScript's `\s`: ECMAScript WhiteSpace and LineTerminator, as an ICU class.
    private static let space = #"[\t\n\x{0B}\x{0C}\r \x{A0}\x{1680}\x{2000}-\x{200A}\x{2028}\x{2029}\x{202F}\x{205F}\x{3000}\x{FEFF}]"#

    private static func lowerASCII(_ byte: UInt8) -> UInt8 { (0x41...0x5A).contains(byte) ? byte + 0x20 : byte }

    /// The web's `/\b(alternatives)\b/i.test(text)`. Without the `u` flag JavaScript's `\b` sees ASCII
    /// word characters and `i` folds ASCII letters only, where ICU's are Unicode-wide; so the text is
    /// lowercased in ASCII (keeping its UTF-16 positions) and the boundaries are spelled out.
    private static func matches(_ alternatives: String, _ text: String) -> Bool {
        let lower = String(decoding: text.utf8.map(lowerASCII), as: UTF8.self)
        guard let regex = try? NSRegularExpression(pattern: #"(?<![A-Za-z0-9_])"# + alternatives + #"(?![A-Za-z0-9_])"#) else {
            return false
        }
        return regex.firstMatch(in: lower, range: NSRange(location: 0, length: (lower as NSString).length)) != nil
    }

    /// The web's `text.split(/(?<=[.!?])\s+/)`: a break at each run of white space after ".", "!" or
    /// "?", keeping a trailing empty piece as JavaScript does.
    private static func sentencesOf(_ text: String) -> [String] {
        var pieces: [String] = []
        var current = String.UnicodeScalarView()
        var previous: Unicode.Scalar?
        var inBreak = false
        for s in text.unicodeScalars {
            if Utils.isJSSpace(s) {
                if inBreak {
                    previous = s
                    continue
                }
                if let p = previous, p == "." || p == "!" || p == "?" {
                    pieces.append(String(current))
                    current = String.UnicodeScalarView()
                    inBreak = true
                    previous = s
                    continue
                }
            } else {
                inBreak = false
            }
            current.append(s)
            previous = s
        }
        pieces.append(String(current))
        return pieces
    }

    /// The web's `.replace(/\.$/, '')`.
    private static func dropFinalPeriod(_ s: String) -> String {
        s.unicodeScalars.last == "." ? String(String.UnicodeScalarView(s.unicodeScalars.dropLast())) : s
    }
}
