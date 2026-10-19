import Foundation

/// Calls the drill's AI (server/drill.ts) at `/api/drill` (src/lib/drillAI.ts). Every call returns
/// nil when AI isn't available (no gateway, offline, an error, a malformed or slow reply), so the
/// drill falls back to its rule-based scoring and keeps going.
///
/// The web loads a question's ideal answer on demand (`withAnswer`) and rechecks `allowed` once it
/// loads; the native catalog always holds the full question, so calls take a `Question`. A reset or
/// a closed screen cancels the call's task, and `APIClient` sends nothing from a cancelled task and
/// drops a reply that arrives after it. Calls run on the main actor because they read the student's
/// note from `ProgressStore`, as the web reads `noteOf`.
enum DrillAI {
    /// A line of the conversation so far, as the server reads it (`{ from, text }`).
    typealias Turn = Progress.Message

    static let path = "/api/drill"
    /// The web's 25-second deadline for every drill call (X-53).
    static let deadline: Duration = .seconds(25)

    /// The question as the server scores it, with its answer framework (to judge delivery against)
    /// and the student's own note so the Coach can build on it. `framework` and `note` are left out
    /// of the JSON when there is none.
    struct QuestionIn: Codable, Hashable, Sendable {
        var q: String
        var a: String
        var keyPoints: [String]
        var framework: [String]?
        var note: String?
    }

    static func payload(_ x: Question, note: String?) -> QuestionIn {
        QuestionIn(
            q: x.q, a: x.a, keyPoints: x.keyPoints ?? [],
            framework: x.framework?.isEmpty == false ? x.framework : nil,
            note: note?.isEmpty == false ? note : nil
        )
    }

    /// How many key points are scored: every one but a "Watch out:" trap.
    static func count(_ x: Question) -> Int {
        (x.keyPoints ?? []).filter { !Drill.isWatchOut($0) }.count
    }

    /// One scored point, as the chat reads it. Only `point` and `result`: the server's check rejects
    /// any other key on a point.
    struct Scored: Codable, Hashable, Sendable {
        var point: String
        var result: Drill.PointResult

        init(point: String, result: Drill.PointResult) {
            self.point = point
            self.result = result
        }

        init(_ scored: Drill.DrillScore.Point) {
            self.init(point: scored.point, result: scored.result)
        }
    }

    // MARK: Replies

    /// The AI's read on an answer. `fragment` (an answer that only adds a piece) is offered only on a
    /// second attempt the student made unaided.
    enum AttemptQuality: String, Codable, Hashable, Sendable, CaseIterable {
        case strong, partial, wrong
        case nonAnswer = "non_answer"
        case fragment
    }

    struct AIAttempt: Codable, Hashable, Sendable {
        var quality: AttemptQuality
        var results: [Drill.PointResult]
        var notes: [String]
        var fell_into_trap: Bool
        var takeaway: String
        var missed: [String]
        /// How the answer was built against the question's framework, when the AI judged it.
        var delivery: Drill.Delivery?
        var delivery_note: String?
        var reply: String
    }

    struct ChatReply: Codable, Hashable, Sendable {
        var reply: String
        var off_topic: Bool
        var wants_retry: Bool
    }

    struct ExplainReply: Codable, Hashable, Sendable {
        var explanation: String
    }

    // MARK: Requests

    /// Which try this is: the first answer or the one retry.
    enum Attempt: Int, Codable, Hashable, Sendable {
        case first = 1
        case second = 2
    }

    /// The drill's state for an attempt (the web's `turn`).
    struct AttemptTurn: Hashable, Sendable {
        var attempt: Attempt
        /// Whether this answer is scored as the result, with no retry after it.
        var `final`: Bool
        /// Whether the student was taught the answer before giving it.
        var helped: Bool
        /// Whether the student was asked to put the whole answer together; nil leaves it out.
        var nudged: Bool?
        var history: [Turn]
        var answer: String

        init(attempt: Attempt, final: Bool, helped: Bool, nudged: Bool? = nil, history: [Turn], answer: String) {
            self.attempt = attempt
            self.`final` = `final`
            self.helped = helped
            self.nudged = nudged
            self.history = history
            self.answer = answer
        }

        /// A fragment is only a reading of an unaided second attempt.
        var fragmentable: Bool { attempt == .second && !helped && nudged != true }
    }

    struct AttemptRequest: Encodable, Sendable {
        let kind = "attempt"
        var question: QuestionIn
        var attempt: Attempt
        var `final`: Bool
        var helped: Bool
        var nudged: Bool?
        var history: [Turn]
        var answer: String
        var learner: OrderedJSON?

        init(question: QuestionIn, turn: AttemptTurn, learner: OrderedJSON?) {
            self.question = question
            attempt = turn.attempt
            self.`final` = turn.`final`
            self.helped = turn.helped
            nudged = turn.nudged
            history = turn.history
            answer = turn.answer
            self.learner = learner
        }
    }

    struct ChatRequest: Encodable, Sendable {
        let kind = "chat"
        var question: QuestionIn
        var points: [Scored]
        var history: [Turn]
        var text: String
        var learner: OrderedJSON?
    }

    struct ExplainRequest: Encodable, Sendable {
        let kind = "explain"
        var question: QuestionIn
        var history: [Turn]
        var learner: OrderedJSON?
    }

    // MARK: Calls

    /// Scores an answer against the question's key points and returns the Coach's reply. Every call
    /// carries the student model (`Learner.learnerModel`, the web's `withLearner`), so the coaching
    /// can be tailored to them; without one the call goes out without it.
    @MainActor static func aiAttempt(
        _ x: Question,
        _ turn: AttemptTurn,
        progress: ProgressStore = .shared,
        learner: OrderedJSON? = nil,
        client: APIClient = .shared
    ) async -> AIAttempt? {
        await post(
            AttemptRequest(question: payload(x, note: progress.noteOf(x.id)), turn: turn, learner: learner),
            AIReplies.drillAttemptReply(turn.fragmentable, count(x)),
            client)
    }

    /// Answers a follow-up after the result; `points` is the score's points (their notes aren't sent).
    @MainActor static func aiChat(
        _ x: Question,
        _ points: [Drill.DrillScore.Point],
        _ history: [Turn],
        _ message: String,
        progress: ProgressStore = .shared,
        learner: OrderedJSON? = nil,
        client: APIClient = .shared
    ) async -> ChatReply? {
        await post(
            ChatRequest(
                question: payload(x, note: progress.noteOf(x.id)), points: points.map { Scored($0) },
                history: history, text: message, learner: learner),
            AIReplies.drillChatReply,
            client)
    }

    /// Teaches the answer when the student is stuck.
    @MainActor static func aiExplain(
        _ x: Question,
        _ history: [Turn],
        progress: ProgressStore = .shared,
        learner: OrderedJSON? = nil,
        client: APIClient = .shared
    ) async -> ExplainReply? {
        await post(
            ExplainRequest(question: payload(x, note: progress.noteOf(x.id)), history: history, learner: learner),
            AIReplies.drillExplainReply,
            client)
    }

    /// The typed reply when `value` matches `schema` exactly, else nil (the web's `validReply`
    /// before any caller can use or save it).
    static func accept<Reply: Decodable & Sendable>(_ value: AIReplies.JSONValue?, _ schema: AIReplies.ReplySchema) -> Reply? {
        guard let value, AIReplies.validReply(schema, value) else { return nil }
        return AIReplies.decode(Reply.self, from: value)
    }

    private static func post<Body: Encodable & Sendable, Reply: Decodable & Sendable>(
        _ body: Body, _ schema: AIReplies.ReplySchema, _ client: APIClient
    ) async -> Reply? {
        let value: AIReplies.JSONValue? = await client.post(path, body, timeout: deadline)
        return accept(value, schema)
    }
}
