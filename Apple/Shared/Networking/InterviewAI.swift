import Foundation

/// Calls the mock interviewer (server/interview.ts) at `/api/interview` (src/lib/interviewAI.ts).
/// Every call returns nil when AI isn't available, so the interview falls back to rule-based
/// scoring and plain lines.
///
/// The web loads a question's ideal answer on demand (`withAnswer`) and rechecks `allowed` after
/// the load; the native catalog always holds the full question, so calls take a `Question` and the
/// caller's own after-the-call check (InterviewRunner's `valid()`) is the only guard needed.
/// Cancel a call by cancelling its task.
enum InterviewAI {
    /// A line of the conversation so far, as the server reads it (`{ from, text }`).
    typealias Turn = Progress.Message

    static let path = "/api/interview"
    /// The web's 30-second deadline for every interview call (X-53).
    static let deadline: Duration = .seconds(30)

    /// The question as the server scores it (`QuestionIn`).
    struct QuestionIn: Codable, Hashable, Sendable {
        var q: String
        var a: String
        var keyPoints: [String]
        /// The answer framework, to judge delivery against; left out when the question has none.
        var framework: [String]?
    }

    static func payload(_ x: Question) -> QuestionIn {
        QuestionIn(q: x.q, a: x.a, keyPoints: x.keyPoints ?? [], framework: x.framework?.isEmpty == false ? x.framework : nil)
    }

    /// A Coffee chat or Resume story (`Mock.FORMATS`), which the interviewer plays differently.
    typealias Format = Progress.MockInterview.Setup.Format

    /// How many key points are scored: every one but a "Watch out:" trap.
    static func count(_ x: Question) -> Int {
        (x.keyPoints ?? []).filter { !Drill.isWatchOut($0) }.count
    }

    // MARK: Replies

    struct AnswerReply: Codable, Hashable, Sendable {
        var results: [Drill.PointResult]
        var takeaway: String
        /// How the answer was built against the question's framework, when the interviewer judged it.
        var delivery: Drill.Delivery?
        var follow_up: String
        var reply: String
    }

    struct FollowUpReply: Codable, Hashable, Sendable {
        var results: [Drill.PointResult]
        var takeaway: String
        var reply: String
    }

    /// The end-of-interview assessment, saved on the mock as it comes back.
    typealias SummaryReply = Progress.MockInterview.Summary

    /// The setup coordinator: what the student said, as changes to the setup ("unchanged" for
    /// the rest).
    struct CoordinatorReply: Codable, Hashable, Sendable {
        var role: String
        var mix: String
        var topics_changed: Bool
        var topics: [String]
        var difficulty: String
        var length: String
        var source: String
        var all_of_list: Bool
        var start: Bool
        var reply: String
        var note: String
    }

    // MARK: Requests

    struct AnswerRequest: Encodable, Sendable {
        let kind = "answer"
        var role: String
        var question: QuestionIn
        /// Whether a follow-up may be asked on this answer (Advanced, or Adaptive on a hard target).
        var followUps: Bool
        var last: Bool
        var history: [Turn]
        var answer: String
        var format: Format?
        /// The answer ran well past the time it should take: the interviewer cuts in.
        var long: Bool?
        var learner: OrderedJSON?
    }

    struct FollowUpRequest: Encodable, Sendable {
        let kind = "followup"
        var role: String
        var question: QuestionIn
        var last: Bool
        var history: [Turn]
        var answer: String
        var format: Format?
    }

    /// One scored answer, as the summary reads it: the question, its score out of 10, what it missed.
    struct SummaryAnswer: Codable, Hashable, Sendable {
        var q: String
        var score: Double
        var takeaway: String
        var delivery: Drill.Delivery?
    }

    struct SummaryRequest: Encodable, Sendable {
        let kind = "summary"
        var role: String
        var answers: [SummaryAnswer]
        var format: Format?
        var learner: OrderedJSON?
    }

    /// How many questions the student's own lists hold.
    struct Lists: Codable, Hashable, Sendable {
        var needsWork: Int
        var starred: Int
        var notTried: Int

        private enum CodingKeys: String, CodingKey {
            case needsWork = "needs-work"
            case starred
            case notTried = "not-tried"
        }
    }

    /// The coordinator's input. `setup` is the setup so far (the web's `Record<string, unknown>`;
    /// the server accepts mix, topics, difficulty, length, source, count and whole).
    struct CoordinatorRequest<Setup: Encodable & Sendable>: Encodable, Sendable {
        var message: String
        /// The open setup question this answers, if any; sent as null otherwise.
        var answering: String?
        var role: String
        var setup: Setup
        var roles: [String]
        var topics: [String]
        var lists: Lists
        var history: [Turn]

        private enum CodingKeys: String, CodingKey {
            case kind, message, answering, role, setup, roles, topics, lists, history
        }

        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode("coordinator", forKey: .kind)
            try c.encode(message, forKey: .message)
            // The server requires the key, so nil goes out as null, not omitted.
            try c.encode(answering, forKey: .answering)
            try c.encode(role, forKey: .role)
            try c.encode(setup, forKey: .setup)
            try c.encode(roles, forKey: .roles)
            try c.encode(topics, forKey: .topics)
            try c.encode(lists, forKey: .lists)
            try c.encode(history, forKey: .history)
        }
    }

    // MARK: Calls

    /// Scores an answer and returns the interviewer's reply (and a follow-up, when allowed).
    static func aiInterviewAnswer(
        _ role: String,
        _ x: Question,
        followUps: Bool,
        last: Bool,
        history: [Turn],
        answer: String,
        format: Format? = nil,
        long: Bool? = nil,
        learner: OrderedJSON? = nil
    ) async -> AnswerReply? {
        await post(
            AnswerRequest(
                role: role, question: payload(x), followUps: followUps, last: last,
                history: history, answer: answer, format: format, long: long, learner: learner),
            AIReplies.interviewAnswerReply(count(x)))
    }

    /// Rescores the question on the first answer and the follow-up answer together.
    static func aiInterviewFollowUp(
        _ role: String,
        _ x: Question,
        last: Bool,
        history: [Turn],
        answer: String,
        format: Format? = nil
    ) async -> FollowUpReply? {
        await post(
            FollowUpRequest(role: role, question: payload(x), last: last, history: history, answer: answer, format: format),
            AIReplies.interviewFollowUpReply(count(x)))
    }

    static func aiInterviewSummary(
        _ role: String, _ answers: [SummaryAnswer], format: Format? = nil, learner: OrderedJSON? = nil
    ) async -> SummaryReply? {
        await post(SummaryRequest(role: role, answers: answers, format: format, learner: learner), AIReplies.interviewSummaryReply)
    }

    static func aiCoordinator<Setup>(_ req: CoordinatorRequest<Setup>) async -> CoordinatorReply? {
        await post(req, AIReplies.coordinatorReply(req.roles, req.topics))
    }

    /// The typed reply when `value` matches `schema` exactly, else nil (the web's `validReply`
    /// before any caller can use or save it).
    static func accept<Reply: Decodable>(_ value: AIReplies.JSONValue?, _ schema: AIReplies.ReplySchema) -> Reply? {
        guard let value, AIReplies.validReply(schema, value) else { return nil }
        return AIReplies.decode(Reply.self, from: value)
    }

    private static func post<Body: Encodable & Sendable, Reply: Decodable>(
        _ body: Body, _ schema: AIReplies.ReplySchema
    ) async -> Reply? {
        let value: AIReplies.JSONValue? = await APIClient.shared.post(path, body, timeout: deadline)
        return accept(value, schema)
    }
}
