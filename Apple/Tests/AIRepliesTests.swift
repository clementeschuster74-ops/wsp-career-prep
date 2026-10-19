import Foundation
import Testing
@testable import WSPPrep

/// src/data/aiReplies.ts has no web test, so these pin the web code's own `validReply` results on
/// the same inputs (run through node when this was written).
struct AIRepliesTests {
    private func json(_ text: String) throws -> AIReplies.JSONValue {
        try JSONDecoder().decode(AIReplies.JSONValue.self, from: Data(text.utf8))
    }

    private func attempt(_ overrides: [String: String] = [:]) -> String {
        var fields: [String: String] = [
            "quality": #""strong""#, "results": #"["hit","missed"]"#, "notes": #"["a","b"]"#,
            "fell_into_trap": "false", "takeaway": #""t""#, "missed": "[]", "reply": #""r""#,
        ]
        fields.merge(overrides) { _, new in new }
        return "{" + fields.map { "\"\($0.key)\":\($0.value)" }.joined(separator: ",") + "}"
    }

    private func strings(_ count: Int) -> String {
        "[" + Array(repeating: #""x""#, count: count).joined(separator: ",") + "]"
    }

    @Test func drillAttemptMatchesTheWeb() throws {
        let two = AIReplies.drillAttemptReply(false, 2)
        let cases: [(String, AIReplies.ReplySchema, String, Bool)] = [
            ("ok", two, attempt(), true),
            ("fragment not allowed", two, attempt(["quality": #""fragment""#]), false),
            ("fragment allowed", AIReplies.drillAttemptReply(true, 2), attempt(["quality": #""fragment""#]), true),
            ("3 results", two, attempt(["results": #"["hit","hit","hit"]"#]), false),
            ("bad result", two, attempt(["results": #"["hit","maybe"]"#]), false),
            ("1 note", two, attempt(["notes": #"["a"]"#]), false),
            ("extra key", two, attempt(["extra": "1"]), false),
            ("null key", two, attempt(["reply": "null"]), false),
            ("trap string", two, attempt(["fell_into_trap": #""false""#]), false),
            ("zero count", AIReplies.drillAttemptReply(false, 0), attempt(["results": "[]", "notes": "[]"]), true),
            ("missed 200", two, attempt(["missed": strings(200)]), true),
            ("missed 201", two, attempt(["missed": strings(201)]), false),
        ]
        for (name, schema, text, expected) in cases {
            let value = try json(text)
            #expect(AIReplies.validReply(schema, value) == expected, "\(name)")
        }
    }

    @Test func stringLimitCountsUTF16LikeTheWeb() {
        let explain = AIReplies.drillExplainReply
        let cases: [(String, Bool)] = [
            (String(repeating: "a", count: 65_536), true),
            (String(repeating: "a", count: 65_537), false),
            (String(repeating: "😀", count: 32_768), true),
            (String(repeating: "😀", count: 32_769), false),
        ]
        for (text, expected) in cases {
            #expect(AIReplies.validReply(explain, .object(["explanation": .string(text)])) == expected)
        }
    }

    @Test func otherRepliesMatchTheWeb() throws {
        let session = AIReplies.sessionReply(["a", "b"])
        let coordinator = AIReplies.coordinatorReply(
            ["Investment Banking", "Private Equity"], ["Accounting", "Valuation"])
        let coord = #""mix":"technical","topics_changed":true,"difficulty":"adaptive","length":"superday","all_of_list":false,"start":true,"reply":"r","note":"""#
        let cases: [(String, AIReplies.ReplySchema, String, Bool)] = [
            ("explain number", AIReplies.drillExplainReply, #"{"explanation":5}"#, false),
            ("null", AIReplies.drillExplainReply, "null", false),
            ("array top", AIReplies.drillExplainReply, "[]", false),
            ("chat ok", AIReplies.drillChatReply, #"{"reply":"x","off_topic":true,"wants_retry":false}"#, true),
            ("chat missing", AIReplies.drillChatReply, #"{"reply":"x","off_topic":true}"#, false),
            ("session done", session, #"{"reply":"r","current":"done","updates":[{"concept":"a","status":"shaky"}]}"#, true),
            ("session c", session, #"{"reply":"r","current":"c","updates":[]}"#, false),
            ("session concept done", session, #"{"reply":"r","current":"a","updates":[{"concept":"done","status":"shaky"}]}"#, false),
            ("session explained", session, #"{"reply":"r","current":"a","updates":[{"concept":"a","status":"understood","explained":true}]}"#, false),
            ("session bad status", AIReplies.sessionReply(["a"]), #"{"reply":"r","current":"a","updates":[{"concept":"a","status":"mastered"}]}"#, false),
            ("summary", AIReplies.interviewSummaryReply, #"{"overall":"o","strengths":["s"],"improve":[]}"#, true),
            ("follow-up", AIReplies.interviewFollowUpReply(1), #"{"results":["partial"],"takeaway":"t","reply":"r"}"#, true),
            ("answer", AIReplies.interviewAnswerReply(2), #"{"results":["partial","hit"],"takeaway":"t","follow_up":"f","reply":"r"}"#, true),
            ("answer no follow-up", AIReplies.interviewAnswerReply(2), #"{"results":["partial","hit"],"takeaway":"t","reply":"r"}"#, false),
            ("coord ok", coordinator, #"{"role":"unchanged","topics":["Accounting"],"source":"needs-work","# + coord + "}", true),
            ("coord role", coordinator, #"{"role":"Private Equity","topics":["Accounting"],"source":"needs-work","# + coord + "}", true),
            ("coord bad role", coordinator, #"{"role":"Hedge Fund","topics":["Accounting"],"source":"needs-work","# + coord + "}", false),
            ("coord topic unchanged", coordinator, #"{"role":"unchanged","topics":["unchanged"],"source":"needs-work","# + coord + "}", false),
            ("coord source", coordinator, #"{"role":"unchanged","topics":["Accounting"],"source":"weak","# + coord + "}", false),
        ]
        for (name, schema, text, expected) in cases {
            let value = try json(text)
            #expect(AIReplies.validReply(schema, value) == expected, "\(name)")
        }
    }

    @Test func decodesAValidatedReply() throws {
        struct Chat: Decodable, Equatable {
            var reply: String
            var off_topic: Bool
            var wants_retry: Bool
        }
        let value = try json(#"{"reply":"Try again","off_topic":false,"wants_retry":true}"#)
        #expect(AIReplies.validReply(AIReplies.drillChatReply, value))
        #expect(AIReplies.decode(Chat.self, from: value) == Chat(reply: "Try again", off_topic: false, wants_retry: true))
        #expect(AIReplies.decode(Chat.self, from: .null) == nil)
    }
}
