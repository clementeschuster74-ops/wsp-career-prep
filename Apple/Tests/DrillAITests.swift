import Foundation
import Testing
@testable import WSPPrep

/// DrillAI (src/lib/drillAI.ts) against the web code's own request bodies and reply checks
/// (drill-ai.json, from Apple/scripts/goldens/drill-ai.goldens.ts) on real bank questions: every
/// attempt turn shape, chat and explain, with and without the student's note. Plus the parts of
/// src/lib/drillAI.loading.test.ts that still apply natively: the attempt body carries the full
/// question and rubric unchanged, and a reset (a cancelled task) never starts a paid attempt.
/// The loading, ordering and late-load tests have no native counterpart: the catalog always holds
/// the full question, so there is nothing to load.
struct DrillAITests {
    private static let gateway = URL(string: "http://127.0.0.1:18991")!

    // MARK: Golden shape

    struct Golden: Decodable {
        var noted: String
        var note: String
        var cases: [Case]
        var serverAcceptsPointNotes: Bool
    }

    struct Case: Decodable {
        var id: String
        var attempts: [AttemptCase]
        var chat: ChatCase
        var explain: ExplainCase
    }

    struct TurnIn: Decodable {
        var attempt: Int
        var `final`: Bool
        var helped: Bool
        var nudged: Bool?
        var history: [DrillAI.Turn]
        var answer: String
    }

    struct AttemptCase: Decodable {
        var turn: TurnIn
        var body: AIReplies.JSONValue
        var server: Bool
        var accepted: [String: Bool]
    }

    struct ChatCase: Decodable {
        var points: [DrillAI.Scored]
        var history: [DrillAI.Turn]
        var text: String
        var body: AIReplies.JSONValue
        var server: Bool
        var accepted: [String: Bool]
    }

    struct ExplainCase: Decodable {
        var history: [DrillAI.Turn]
        var body: AIReplies.JSONValue
        var server: Bool
        var accepted: [String: Bool]
    }

    // MARK: A recording gateway

    /// Replies with `next` to every request and keeps each request body.
    private actor Exchange {
        var next = Data("null".utf8)
        var bodies: [AIReplies.JSONValue] = []
        func reply(with value: AIReplies.JSONValue) throws { next = try JSONEncoder().encode(value) }
        func record(_ body: Data?) throws -> Data {
            bodies.append(try JSONDecoder().decode(AIReplies.JSONValue.self, from: body ?? Data()))
            return next
        }
    }

    private static func client(_ exchange: Exchange) -> APIClient {
        APIClient(base: { Self.gateway }, ownerKey: { _ in nil }) { request, _ in
            let data = try await exchange.record(request.httpBody)
            return (data, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
    }

    /// The generator's attempt reply: `n` results cycling hit, partial, missed, and `n` notes.
    private static func attemptReply(_ quality: String, _ n: Int) -> AIReplies.JSONValue {
        let marks = ["hit", "partial", "missed"]
        return .object([
            "quality": .string(quality),
            "results": .array((0..<n).map { .string(marks[$0 % 3]) }),
            "notes": .array((0..<n).map { .string("Note \($0 + 1)") }),
            "fell_into_trap": .bool(false),
            "takeaway": .string("Synthetic takeaway"),
            "missed": .array([]),
            "reply": .string("Synthetic reply"),
        ])
    }

    private static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/drill-ai.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    // MARK: Tests

    @Test func deadlineAndPathAreTheWebs() {
        #expect(DrillAI.deadline == .seconds(25))
        #expect(DrillAI.path == "/api/drill")
    }

    @Test @MainActor func bodiesAndReplyChecksMatchTheWeb() async throws {
        let golden = try Self.golden()
        let catalog = try await ContentStore.shared.content()
        #expect(golden.cases.count > 10)
        // The web sends AI-scored points with their notes, which the server rejects; Scored drops them.
        #expect(golden.serverAcceptsPointNotes == false)

        let progress = ProgressStore(fileURL: nil)
        progress.setNote(golden.noted, golden.note)
        // Every body carries the student model, dated like the web's: a new student with one note.
        let learner = Learner.learnerModel(
            role: "Investment Banking", progress: LearnerTests.noted(), goals: GoalsStore.DEFAULT, now: LearnerTests.NOW, in: catalog)
        let exchange = Exchange()
        let client = Self.client(exchange)

        for c in golden.cases {
            let x = try #require(catalog.question(id: c.id))
            let n = DrillAI.count(x)
            for g in c.attempts {
                #expect(g.server, "\(c.id) attempt body passes the server check")
                let turn = DrillAI.AttemptTurn(
                    attempt: try #require(DrillAI.Attempt(rawValue: g.turn.attempt)), final: g.turn.final,
                    helped: g.turn.helped, nudged: g.turn.nudged, history: g.turn.history, answer: g.turn.answer)
                for (key, reply) in [
                    ("strong", Self.attemptReply("strong", n)),
                    ("fragment", Self.attemptReply("fragment", n)),
                    ("extra", Self.attemptReply("partial", n + 1)),
                ] {
                    try await exchange.reply(with: reply)
                    let result = await DrillAI.aiAttempt(x, turn, progress: progress, learner: learner, client: client)
                    #expect((result != nil) == g.accepted[key], "\(c.id) \(key) \(g.turn)")
                    #expect(await exchange.bodies.last == g.body, "\(c.id) attempt body \(g.turn)")
                }
            }

            // Points carry notes, as AI-scored ones do; the body must still match the web's note-free one.
            let points = c.chat.points.map { Drill.DrillScore.Point(point: $0.point, result: $0.result, note: "n") }
            let chatReply: [String: AIReplies.JSONValue] = [
                "reply": .string("Synthetic reply"), "off_topic": .bool(false), "wants_retry": .bool(true),
            ]
            #expect(c.chat.server)
            try await exchange.reply(with: .object(chatReply))
            let chat = await DrillAI.aiChat(x, points, c.chat.history, c.chat.text, progress: progress, learner: learner, client: client)
            #expect((chat != nil) == c.chat.accepted["valid"])
            #expect(chat == DrillAI.ChatReply(reply: "Synthetic reply", off_topic: false, wants_retry: true))
            #expect(await exchange.bodies.last == c.chat.body, "\(c.id) chat body")
            try await exchange.reply(with: .object(chatReply.merging(["note": .string("")]) { $1 }))
            let chatExtra = await DrillAI.aiChat(x, points, c.chat.history, c.chat.text, progress: progress, learner: learner, client: client)
            #expect((chatExtra != nil) == c.chat.accepted["extra"])

            #expect(c.explain.server)
            try await exchange.reply(with: .object(["explanation": .string("Synthetic explanation")]))
            let explain = await DrillAI.aiExplain(x, c.explain.history, progress: progress, learner: learner, client: client)
            #expect((explain != nil) == c.explain.accepted["valid"])
            #expect(await exchange.bodies.last == c.explain.body, "\(c.id) explain body")
            try await exchange.reply(with: .object(["explanation": .number(7)]))
            let wrongType = await DrillAI.aiExplain(x, c.explain.history, progress: progress, learner: learner, client: client)
            #expect((wrongType != nil) == c.explain.accepted["wrongType"])
        }
    }

    /// drillAI.loading.test.ts: "metadata attempts send the unchanged full question and rubric".
    @Test @MainActor func attemptsSendTheUnchangedFullQuestionAndRubric() async throws {
        let full = try #require(try await ContentStore.shared.content().question(id: "acc-statements-001"))
        let exchange = Exchange()
        let turn = DrillAI.AttemptTurn(attempt: .first, final: false, helped: false, history: [], answer: "Synthetic answer")
        _ = await DrillAI.aiAttempt(full, turn, progress: ProgressStore(fileURL: nil), client: Self.client(exchange))
        let one = try JSONDecoder().decode(AIReplies.JSONValue.self, from: Data("1".utf8))
        var question: [String: AIReplies.JSONValue] = [
            "q": .string(full.q), "a": .string(full.a),
            "keyPoints": .array((full.keyPoints ?? []).map { .string($0) }),
        ]
        // The answer framework goes with it, to judge delivery against.
        let framework = try #require(full.framework)
        question["framework"] = .array(framework.map { .string($0) })
        let expected: AIReplies.JSONValue = .object([
            "kind": .string("attempt"),
            "question": .object(question),
            "attempt": one,
            "final": .bool(false), "helped": .bool(false), "history": .array([]),
            "answer": .string("Synthetic answer"),
        ])
        #expect(await exchange.bodies == [expected])
    }

    /// drillAI.loading.test.ts: "a reset during answer loading never starts a paid attempt". The
    /// native reset cancels the call's task; an uncancelled call reaches the gateway, so this fails
    /// if cancellation is ever ignored.
    @Test @MainActor func aResetNeverStartsAPaidAttempt() async throws {
        let full = try #require(try await ContentStore.shared.content().question(id: "acc-statements-001"))
        let turn = DrillAI.AttemptTurn(attempt: .first, final: false, helped: false, history: [], answer: "Synthetic answer")
        let progress = ProgressStore(fileURL: nil)
        let exchange = Exchange()
        let client = Self.client(exchange)
        try await exchange.reply(with: Self.attemptReply("strong", DrillAI.count(full)))

        let reset = Task { @MainActor () -> DrillAI.AIAttempt? in
            while !Task.isCancelled { await Task.yield() }
            return await DrillAI.aiAttempt(full, turn, progress: progress, client: client)
        }
        reset.cancel()
        #expect(await reset.value == nil)
        #expect(await exchange.bodies.isEmpty)

        #expect(await DrillAI.aiAttempt(full, turn, progress: progress, client: client) != nil)
        #expect(await exchange.bodies.count == 1)
    }

    /// aiReplies.ts: a reply may carry the delivery verdict and its note, both optional; anything else
    /// outside the schema still rejects the reply.
    @Test @MainActor func deliveryIsOptionalAndChecked() async throws {
        let full = try #require(try await ContentStore.shared.content().question(id: "acc-statements-001"))
        let turn = DrillAI.AttemptTurn(attempt: .first, final: false, helped: false, history: [], answer: "Synthetic answer")
        let n = DrillAI.count(full)
        func reply(_ extra: [String: AIReplies.JSONValue]) -> AIReplies.JSONValue {
            guard case .object(let base) = Self.attemptReply("strong", n) else { return .null }
            return .object(base.merging(extra) { $1 })
        }
        func call(_ value: AIReplies.JSONValue) async throws -> DrillAI.AIAttempt? {
            let exchange = Exchange()
            try await exchange.reply(with: value)
            return await DrillAI.aiAttempt(full, turn, progress: ProgressStore(fileURL: nil), client: Self.client(exchange))
        }
        #expect(try await call(reply([:]))?.delivery == nil)
        let fail = try await call(reply(["delivery": .string("fail"), "delivery_note": .string("Lead with the answer.")]))
        #expect(fail?.delivery == .fail && fail?.delivery_note == "Lead with the answer.")
        #expect(try await call(reply(["delivery": .string("pass")]))?.delivery == .pass)
        #expect(try await call(reply(["delivery_note": .string("Fine.")]))?.delivery_note == "Fine.")
        #expect(try await call(reply(["delivery": .string("maybe")])) == nil)
        #expect(try await call(reply(["delivery": .number(1)])) == nil)
        #expect(try await call(reply(["delivery_extra": .string("x")])) == nil)
    }

    @Test func fragmentOnlyOnAnUnaidedSecondAttempt() {
        func turn(_ attempt: DrillAI.Attempt, helped: Bool = false, nudged: Bool? = nil) -> DrillAI.AttemptTurn {
            .init(attempt: attempt, final: true, helped: helped, nudged: nudged, history: [], answer: "")
        }
        #expect(turn(.second).fragmentable)
        #expect(turn(.second, nudged: false).fragmentable)
        #expect(!turn(.second, nudged: true).fragmentable)
        #expect(!turn(.second, helped: true).fragmentable)
        #expect(!turn(.first).fragmentable)
    }
}
