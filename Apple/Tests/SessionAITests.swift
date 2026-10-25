import Foundation
import Testing
@testable import WSPPrep

/// SessionAI against the web's own src/lib/sessionAI.ts (session-ai.json, from
/// Apple/scripts/goldens/session-ai.goldens.ts) on real sessions' syllabi: the exact body each
/// SessionView and DrillPanel turn sends (which the server's checkSession accepts), and which
/// replies come back accepted, as src/lib/aiClients.test.ts checks: invented concepts, unknown
/// statuses, the model-only `explained` flag and error shapes are nil; a focus concept outside the
/// syllabus is accepted only when it was sent.
struct SessionAITests {
    private static let gateway = URL(string: "http://127.0.0.1:18992")!

    struct Item: Decodable {
        var id: String
        var title: String
        var goal: String
        var native: Syllabus.SyllabusItem { Syllabus.SyllabusItem(id: id, title: title, goal: goal) }
    }

    /// The web's request as the generator passed it to `aiSession`.
    struct RequestIn: Decodable {
        var lesson: SessionAI.Lesson
        var syllabus: [Item]
        var status: [String: Syllabus.SessionStatus]
        var current: String?
        var onCurrent: Int?
        var focus: Item?
        var record: [Focus.ConceptRecord]
        var fromDrill: SessionAI.FromDrill?
        var inline: Bool?
        var history: [SessionAI.Turn]
        var text: String
        var attached: SessionAI.Attached?
        var files: [SessionAI.File]?

        /// The request as a view builds it, with the student model every turn carries.
        func native(learner: OrderedJSON?) -> SessionAI.Request {
            SessionAI.Request(
                lesson: lesson, syllabus: syllabus.map(\.native), status: status, current: current,
                onCurrent: onCurrent, focus: focus?.native, record: record, fromDrill: fromDrill,
                inline: inline, history: history, text: text, attached: attached, files: files, learner: learner)
        }
    }

    struct Case: Decodable {
        var lessonId: String
        var name: String
        var request: RequestIn
        var body: AIReplies.JSONValue
        var server: Bool
        var accepted: [String: Bool]
    }

    struct Goldens: Decodable {
        var replies: [String: [String: AIReplies.JSONValue]]
        var cases: [Case]
    }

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
            #expect(request.url?.path() == SessionAI.path)
            let data = try await exchange.record(request.httpBody)
            return (data, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
    }

    private static func goldens() throws -> Goldens {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/session-ai.json").standardized
        return try JSONDecoder().decode(Goldens.self, from: Data(contentsOf: url))
    }

    /// SessionView sends `attached: null` when nothing is attached and DrillPanel leaves the key out;
    /// the server reads both the same (checkSession accepts the inline case without it), and the
    /// native request sends neither.
    private static func withoutNullAttached(_ body: AIReplies.JSONValue) -> AIReplies.JSONValue {
        guard case .object(var fields) = body, fields["attached"] == .null else { return body }
        fields["attached"] = nil
        return .object(fields)
    }

    @Test func goldensHoldAcceptedAndRejectedCases() throws {
        let g = try Self.goldens()
        #expect(!g.cases.isEmpty)
        #expect(g.cases.allSatisfy { $0.server })
        let results = g.cases.flatMap(\.accepted.values)
        #expect(results.contains(true) && results.contains(false))
    }

    @Test func bodiesAndReplyChecksMatchTheWeb() async throws {
        let g = try Self.goldens()
        // Every body carries the model of a new Investment Banking student, dated like the web's.
        let catalog = try await ContentStore.shared.content()
        let learner = Learner.learnerModel(
            role: "Investment Banking", progress: Progress.State(), goals: GoalsStore.DEFAULT, now: LearnerTests.NOW, in: catalog)
        for c in g.cases {
            let replies = try #require(g.replies[c.lessonId])
            let exchange = Exchange()
            let client = Self.client(exchange)
            let request = c.request.native(learner: learner)
            for (name, expected) in c.accepted {
                let value = try #require(replies[name])
                try await exchange.reply(with: value)
                let reply = await SessionAI.aiSession(request, client: client)
                #expect((reply != nil) == expected, "\(c.lessonId) \(c.name) \(name)")
                if let reply {
                    #expect(reply == AIReplies.decode(SessionAI.SessionReply.self, from: value))
                }
            }
            let sent = await exchange.bodies
            #expect(sent.count == c.accepted.count)
            #expect(sent.allSatisfy { $0 == Self.withoutNullAttached(c.body) }, "\(c.lessonId) \(c.name)")
        }
    }

    @Test func noLearnerLeavesTheKeyOut() async throws {
        let exchange = Exchange()
        let request = SessionAI.Request(
            lesson: .init(title: "", intro: ""), syllabus: [], status: [:], current: nil,
            focus: nil, record: [], fromDrill: nil, history: [], text: "")
        _ = await SessionAI.aiSession(request, client: Self.client(exchange))
        guard case .object(let fields)? = await exchange.bodies.first else {
            Issue.record("nothing sent")
            return
        }
        #expect(fields["learner"] == nil)
    }

    @Test func idsAreTheSyllabusThenTheFocus() {
        let a = Syllabus.SyllabusItem(id: "a", title: "A", goal: "")
        let f = Syllabus.SyllabusItem(id: "f", title: "F", goal: "")
        func request(_ focus: Syllabus.SyllabusItem?) -> SessionAI.Request {
            SessionAI.Request(
                lesson: .init(title: "", intro: ""), syllabus: [a], status: [:], current: nil,
                focus: focus, record: [], fromDrill: nil, history: [], text: "")
        }
        #expect(request(nil).ids == ["a"])
        #expect(request(f).ids == ["a", "f"])
    }

    @Test func noGatewayIsNil() async {
        let client = APIClient(base: { nil }, ownerKey: { _ in nil }) { _, _ in
            Issue.record("nothing is sent without a gateway")
            throw URLError(.notConnectedToInternet)
        }
        let request = SessionAI.Request(
            lesson: .init(title: "", intro: ""), syllabus: [], status: [:], current: nil,
            focus: nil, record: [], fromDrill: nil, history: [], text: "")
        #expect(await SessionAI.aiSession(request, client: client) == nil)
    }
}
