import Foundation
import Testing
@testable import WSPPrep

/// The interview parts of src/lib/aiClients.test.ts (malformed replies and coordinator enums never
/// reach the interview), plus the request bodies server/validation.ts `checkInterview` requires.
/// Run against the bundled ACC-1, as the web test is.
struct InterviewAITests {
    static func acc1() async throws -> Question {
        let catalog = try await ContentStore.shared.content()
        return try #require(catalog.question(id: "acc-statements-001"))
    }

    private func json(_ text: String) throws -> AIReplies.JSONValue {
        try JSONDecoder().decode(AIReplies.JSONValue.self, from: Data(text.utf8))
    }

    private func object(_ value: some Encodable) throws -> [String: Any] {
        let data = try JSONEncoder().encode(value)
        return try #require(try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) as? [String: Any])
    }

    private func keys(_ value: Any?) -> Set<String> {
        Set((value as? [String: Any])?.keys.map { $0 } ?? [])
    }

    private let coordinator = InterviewAI.CoordinatorRequest(
        message: "", answering: nil, role: "Investment Banking", setup: [String: String](),
        roles: ["Investment Banking"], topics: ["Accounting"],
        lists: .init(needsWork: 0, starred: 0, notTried: 0), history: [])

    @Test func countSkipsTheWatchOutPoint() async throws {
        let x = try await Self.acc1()
        #expect(InterviewAI.count(x) == 3)
        #expect(InterviewAI.payload(x).keyPoints.count == 4)
    }

    @Test func everyInterviewBoundaryRejectsMalformedAndErrorShapedReplies() async throws {
        let x = try await Self.acc1()
        let n = InterviewAI.count(x)
        for malformed in [
            "null", "[]", "{}", #"{"error":"unavailable"}"#, #"{"reply":42}"#,
            #"{"reply":"x","current":"invented","updates":[]}"#,
        ] {
            let value = try json(malformed)
            let answer: InterviewAI.AnswerReply? = InterviewAI.accept(value, AIReplies.interviewAnswerReply(n))
            let followUp: InterviewAI.FollowUpReply? = InterviewAI.accept(value, AIReplies.interviewFollowUpReply(n))
            let summary: InterviewAI.SummaryReply? = InterviewAI.accept(value, AIReplies.interviewSummaryReply)
            let setup: InterviewAI.CoordinatorReply? = InterviewAI.accept(
                value, AIReplies.coordinatorReply(coordinator.roles, coordinator.topics))
            #expect(answer == nil && followUp == nil && summary == nil && setup == nil, "\(malformed)")
        }
        #expect((InterviewAI.accept(nil, AIReplies.interviewSummaryReply) as InterviewAI.SummaryReply?) == nil)
    }

    @Test func answerAndFollowUpNeedOneResultPerScoredPoint() async throws {
        let n = InterviewAI.count(try await Self.acc1())
        let good: InterviewAI.AnswerReply? = InterviewAI.accept(
            try json(#"{"results":["hit","partial","missed"],"takeaway":"t","follow_up":"","reply":"Okay."}"#),
            AIReplies.interviewAnswerReply(n))
        #expect(good == InterviewAI.AnswerReply(results: [.hit, .partial, .missed], takeaway: "t", follow_up: "", reply: "Okay."))
        let four: InterviewAI.AnswerReply? = InterviewAI.accept(
            try json(#"{"results":["hit","hit","hit","hit"],"takeaway":"","follow_up":"","reply":""}"#),
            AIReplies.interviewAnswerReply(n))
        #expect(four == nil)
        let followUp: InterviewAI.FollowUpReply? = InterviewAI.accept(
            try json(#"{"results":["hit","right","hit"],"takeaway":"","reply":""}"#),
            AIReplies.interviewFollowUpReply(n))
        #expect(followUp == nil)
    }

    @Test func coordinatorOnlyAcceptsOfferedRolesTopicsAndKnownSetupEnums() throws {
        let schema = AIReplies.coordinatorReply(coordinator.roles, coordinator.topics)
        func reply(_ overrides: [String: String] = [:]) throws -> InterviewAI.CoordinatorReply? {
            var fields: [String: String] = [
                "role": #""unchanged""#, "mix": #""full""#, "topics_changed": "false", "topics": "[]",
                "difficulty": #""adaptive""#, "length": #""quick""#, "source": #""all""#,
                "all_of_list": "false", "start": "false", "reply": #""""#, "note": #""""#,
            ]
            fields.merge(overrides) { _, new in new }
            let text = "{" + fields.map { "\"\($0.key)\":\($0.value)" }.joined(separator: ",") + "}"
            return InterviewAI.accept(try json(text), schema)
        }
        #expect(try reply() == InterviewAI.CoordinatorReply(
            role: "unchanged", mix: "full", topics_changed: false, topics: [], difficulty: "adaptive",
            length: "quick", source: "all", all_of_list: false, start: false, reply: "", note: ""))
        for bad in [
            ["mix": #""made-up""#], ["role": #""invented""#], ["topics": #"["invented"]"#],
            ["start": #""false""#],
        ] {
            #expect(try reply(bad) == nil, "\(bad)")
        }
    }

    @Test func requestBodiesCarryTheServersKindsAndKeys() async throws {
        let x = try await Self.acc1()
        let turn = [InterviewAI.Turn(from: .coach, text: "Walk me through it.")]
        let answer = try object(InterviewAI.AnswerRequest(
            role: "Investment Banking", question: InterviewAI.payload(x), followUps: false, last: false,
            history: turn, answer: "Synthetic answer"))
        #expect(Set(answer.keys) == ["kind", "role", "question", "followUps", "last", "history", "answer"])
        #expect(answer["kind"] as? String == "answer")
        // ACC-1 has an answer framework, which goes with it to judge delivery against.
        #expect(keys(answer["question"]) == ["q", "a", "keyPoints", "framework"])
        #expect((answer["history"] as? [[String: Any]])?.first?["from"] as? String == "coach")

        let followUp = try object(InterviewAI.FollowUpRequest(
            role: "Investment Banking", question: InterviewAI.payload(x), last: true, history: [], answer: "x"))
        #expect(Set(followUp.keys) == ["kind", "role", "question", "last", "history", "answer"])
        #expect(followUp["kind"] as? String == "followup")

        let summary = try object(InterviewAI.SummaryRequest(
            role: "Investment Banking", answers: [.init(q: x.q, score: 7, takeaway: "")]))
        #expect(Set(summary.keys) == ["kind", "role", "answers"])
        #expect(summary["kind"] as? String == "summary")
        #expect(keys((summary["answers"] as? [Any])?.first) == ["q", "score", "takeaway"])

        let setup = try object(coordinator)
        #expect(Set(setup.keys) == [
            "kind", "message", "answering", "role", "setup", "roles", "topics", "lists", "history",
        ])
        #expect(setup["kind"] as? String == "coordinator")
        #expect(setup["answering"] is NSNull)
        #expect(keys(setup["lists"]) == ["needs-work", "starred", "not-tried"])
    }

    /// checkInterview's optional keys: `format` and `long` on an answer, `format` on a follow-up and
    /// a summary, `delivery` on a summary's answers, and the student model on an answer and a
    /// summary (not a follow-up or the coordinator). They go out only when given.
    @Test func optionalKeysGoOutOnlyWhenGiven() async throws {
        let x = try await Self.acc1()
        let learner: OrderedJSON = .obj(["role": .string("Investment Banking")])
        let answer = try object(InterviewAI.AnswerRequest(
            role: "Investment Banking", question: InterviewAI.payload(x), followUps: true, last: true,
            history: [], answer: "a", format: .coffeeChat, long: true, learner: learner))
        #expect(Set(answer.keys) == ["kind", "role", "question", "followUps", "last", "history", "answer", "format", "long", "learner"])
        #expect(answer["format"] as? String == "coffee-chat")
        #expect(answer["long"] as? Bool == true)
        #expect(keys(answer["learner"]) == ["role"])

        let followUp = try object(InterviewAI.FollowUpRequest(
            role: "Investment Banking", question: InterviewAI.payload(x), last: true, history: [], answer: "x", format: .resumeStory))
        #expect(Set(followUp.keys) == ["kind", "role", "question", "last", "history", "answer", "format"])
        #expect(followUp["format"] as? String == "resume-story")

        let summary = try object(InterviewAI.SummaryRequest(
            role: "Investment Banking", answers: [.init(q: x.q, score: 7, takeaway: "", delivery: .fail)],
            format: .coffeeChat, learner: learner))
        #expect(Set(summary.keys) == ["kind", "role", "answers", "format", "learner"])
        #expect(keys((summary["answers"] as? [Any])?.first) == ["q", "score", "takeaway", "delivery"])
        #expect(((summary["answers"] as? [[String: Any]])?.first?["delivery"] as? String) == "fail")
    }
}
