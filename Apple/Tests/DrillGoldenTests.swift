import Foundation
import Testing
@testable import WSPPrep

/// Drill (src/data/drill.ts) against the web code's outputs (wave1-drill.json) on every 45th bank
/// question: keywords, rules scores for its own answer, another question's, its key points, a
/// third of its answer, nothing and "I don't know"; relevance and coach turns for on- and
/// off-topic lines; the explanation; plus edge texts for the stuck, retry and trap patterns, every
/// verdict of up to four points, and AI scores. `outOf10` is DrillParityTests'.
struct DrillGoldenTests {
    /// Where an answer or chat line comes from: literal text, the first `units` UTF-16 units of a
    /// question's answer (all of it without `units`), or a question's wording.
    enum Source: Decodable {
        case text(String)
        case answer(id: String, units: Int?)
        case question(id: String)

        private enum Keys: String, CodingKey { case a, units, q }

        init(from decoder: any Decoder) throws {
            if let text = try? decoder.singleValueContainer().decode(String.self) {
                self = .text(text)
                return
            }
            let c = try decoder.container(keyedBy: Keys.self)
            if let id = try c.decodeIfPresent(String.self, forKey: .q) {
                self = .question(id: id)
            } else {
                self = .answer(id: try c.decode(String.self, forKey: .a), units: try c.decodeIfPresent(Int.self, forKey: .units))
            }
        }

        func resolve(_ catalog: Catalog) throws -> String {
            switch self {
            case .text(let text): return text
            case .question(let id): return try #require(catalog.question(id: id)).q
            case .answer(let id, let units):
                let a = try #require(catalog.question(id: id)).a
                return units.map { WSPPrep.Progress.slice(a, $0) } ?? a
            }
        }
    }

    struct Golden: Decodable {
        struct Brief: Decodable {
            let results: [Drill.PointResult]
            /// FNV of the trap point, or nil when there is none.
            let watchOut: UInt32?
            let verdict: Drill.Verdict
        }
        struct Scored: Decodable {
            let answer: Source
            let score: Brief
        }
        struct Chat: Decodable {
            struct Turn: Decodable {
                let kind: String
                let text: UInt32
            }
            let text: Source
            let relevance: Double
            let turn: Turn
        }
        struct Sampled: Decodable {
            let id: String
            let keywords: [[String]]
            let watchOut: [Bool]
            let explain: UInt32
            let scores: [Scored]
            /// Line j answers score 0 when j is odd, else score 2, after drifting once when j % 3 is 2.
            let chats: [Chat]
        }
        struct Text: Decodable {
            let text: String
            let stuck: Bool
            let retry: Bool
            let watchOut: Bool
            let keywords: [String]
            let quality: Drill.Quality
        }
        struct FromAI: Decodable {
            struct AI: Decodable {
                let results: [Drill.PointResult]
                let notes: [String]
                let trap: Bool
                let takeaway: String?
                let missed: [String]?
            }
            let id: String
            let ai: AI
            let score: Drill.DrillScore?
        }
        let RETRY_COACHING: String
        let WHOLE_ANSWER: String
        let questions: [Sampled]
        let texts: [Text]
        /// [results, verdict].
        let verdicts: [[AIReplies.JSONValue]]
        let fromAI: [FromAI]
    }

    @Test func sampledQuestionsMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Wave1Goldens.load(Golden.self, "drill")
        #expect(golden.questions.count > 40)
        for g in golden.questions {
            let x = try #require(catalog.question(id: g.id))
            let points = x.keyPoints ?? []
            #expect(points.map(Drill.keywordsOf) == g.keywords, "\(g.id)")
            #expect(points.map(Drill.isWatchOut) == g.watchOut, "\(g.id)")
            #expect(Wave1Goldens.fnv(Drill.explainFromKeyPoints(x)) == g.explain, "\(g.id)")
            let scores = try g.scores.map { s -> Drill.DrillScore in
                let score = Drill.scoreAnswer(x, try s.answer.resolve(catalog))
                #expect(score.points.map(\.result) == s.score.results, "\(g.id) \(s.answer)")
                #expect(score.watchOut.map(Wave1Goldens.fnv) == s.score.watchOut, "\(g.id)")
                #expect(score.verdict == s.score.verdict, "\(g.id) \(s.answer)")
                #expect(score.by == .rules)
                return score
            }
            for (j, chat) in g.chats.enumerated() {
                let text = try chat.text.resolve(catalog)
                #expect(Drill.relevance(x, text) == chat.relevance, "\(g.id) \(chat.text)")
                let turn = Drill.coachTurn(x, j % 2 == 1 ? scores[0] : scores[2], text, j % 3 == 2 ? 1 : 0)
                #expect(turn.kind.rawValue == chat.turn.kind, "\(g.id) \(chat.text)")
                #expect(Wave1Goldens.fnv(turn.text) == chat.turn.text, "\(g.id) \(chat.text): \(turn.text)")
            }
        }
    }

    @Test func edgeTextsMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Wave1Goldens.load(Golden.self, "drill")
        var noPoints = catalog.all[0]
        noPoints.keyPoints = []
        for t in golden.texts {
            #expect(Drill.isStuck(t.text) == t.stuck, "\(t.text.debugDescription)")
            #expect(Drill.wantsRetry(t.text) == t.retry, "\(t.text.debugDescription)")
            #expect(Drill.isWatchOut(t.text) == t.watchOut, "\(t.text.debugDescription)")
            #expect(Drill.keywordsOf(t.text) == t.keywords, "\(t.text.debugDescription)")
            #expect(Drill.qualityOf(Drill.scoreAnswer(noPoints, t.text), t.text) == t.quality, "\(t.text.debugDescription)")
        }
    }

    @Test func verdictsAndCopyMatchTheWeb() throws {
        let golden = try Wave1Goldens.load(Golden.self, "drill")
        #expect(Drill.RETRY_COACHING == golden.RETRY_COACHING)
        #expect(Drill.WHOLE_ANSWER == golden.WHOLE_ANSWER)
        #expect(golden.verdicts.count == 1 + 3 + 9 + 27 + 81)
        for row in golden.verdicts {
            guard case .array(let raw) = row[0], case .string(let verdict) = row[1] else {
                Issue.record("bad row \(row)")
                continue
            }
            let results = raw.compactMap { v -> Drill.PointResult? in
                if case .string(let s) = v { Drill.PointResult(rawValue: s) } else { nil }
            }
            #expect(Drill.verdictOf(results).rawValue == verdict, "\(results)")
        }
    }

    @Test func aiScoresMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Wave1Goldens.load(Golden.self, "drill")
        #expect(golden.fromAI.count >= 8)
        for g in golden.fromAI {
            let x = try #require(catalog.question(id: g.id))
            let score = Drill.scoreFromAI(
                x, results: g.ai.results, notes: g.ai.notes, fellIntoTrap: g.ai.trap,
                takeaway: g.ai.takeaway, missed: g.ai.missed
            )
            #expect(score == g.score, "\(g.id) \(g.ai.results)")
        }
    }
}
