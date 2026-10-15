import Foundation
import Testing
@testable import WSPPrep

/// Report a problem (src/components/questions/ReportProblem.tsx), mirroring ReportProblem.test.tsx:
/// a report goes to the Coach service in its shape and says sent only when accepted, and a server
/// without reporting set up gets an honest failure. Also pins the result mapping, the retry ID,
/// the note limit and the catalog version against the Coach's lock file.
@MainActor
struct ReportProblemTests {
    actor Recorder {
        var requests: [URLRequest] = []
        func add(_ request: URLRequest) { requests.append(request) }
    }

    static let gateway = URL(string: "http://127.0.0.1:18995")!

    static func respond(_ status: Int, _ json: String, into recorder: Recorder) -> ReportProblem.Transport {
        { request in
            await recorder.add(request)
            let response: URLResponse = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (Data(json.utf8), response)
        }
    }

    /// A throwaway UserDefaults suite for `body`, removed when it ends.
    static func withFreshDefaults(_ body: (UserDefaults) async throws -> Void) async throws {
        let name = "ReportProblemTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try await body(defaults)
    }

    /// The web test's `fill`: Unclear explanation, a note, Send.
    static func fill(_ transport: @escaping ReportProblem.Transport, defaults: UserDefaults) async throws -> ReportProblemModel {
        let catalog = try await ContentStore.shared.content()
        let question = try #require(catalog.question(number: "ACC-3"))
        let model = ReportProblemModel(question: question, transport: transport, defaults: defaults)
        model.reason = .unclear
        model.note = "Second sentence is confusing"
        await model.submit(baseURL: gateway)
        return model
    }

    @Test func aReportGoesToTheCoachServiceInItsShapeAndSaysSentOnlyWhenAccepted() async throws {
        try await Self.withFreshDefaults { defaults in
            let recorder = Recorder()
            let model = try await Self.fill(Self.respond(201, #"{"status":"accepted","acceptedAt":"2026-10-09T12:00:00.000Z"}"#, into: recorder), defaults: defaults)
            #expect(model.sent)
            #expect(model.failure == nil)
            #expect(ReportProblem.sentMessage(model.question.number) == "Report sent. Thanks for flagging ACC-3.")

            let requests = await recorder.requests
            let request = try #require(requests.first)
            #expect(requests.count == 1)
            #expect(request.url?.path() == "/coach-api/question-reports")
            #expect(request.httpMethod == "POST")
            #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
            #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")

            let data = try #require(request.httpBody)
            let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(body["protocolVersion"] as? Int == 1)
            let report = try #require(body["report"] as? [String: Any])
            #expect(report["targetType"] as? String == "question")
            #expect(report["targetId"] as? String == "ACC-3")
            #expect(report["reason"] as? String == "unclear")
            #expect(report["details"] as? String == "Second sentence is confusing")
            let version = try #require(report["reportCatalogVersion"] as? String)
            #expect(version.wholeMatch(of: /sha256:[0-9a-f]{64}/) != nil)
            let client = try #require(body["client"] as? [String: Any])
            #expect(client["application"] as? String == "wsp-interview-prep")
            let id = try #require(report["clientSubmissionId"] as? String)
            #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == id)
            #expect(id == id.lowercased() && UUID(uuidString: id) != nil)
            let created = try #require(report["clientCreatedAt"] as? String)
            #expect(created.wholeMatch(of: /\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z/) != nil)
            #expect(report["deliveryPseudonym"] as? String != nil)
        }
    }

    @Test func aServerWithoutReportingSetUpGetsAnHonestFailureNotASuccess() async throws {
        try await Self.withFreshDefaults { defaults in
            let model = try await Self.fill(Self.respond(503, #"{"status":"retryable","code":"provider_failure"}"#, into: Recorder()), defaults: defaults)
            #expect(!model.sent)
            #expect(model.failure?.hasPrefix("Couldn’t send the report. Reporting isn’t available here right now.") == true)
            // The form stays filled for a retry.
            #expect(model.reason == .unclear && model.note == "Second sentence is confusing")
        }
    }

    @Test func onlyTheServicesOwnAcceptanceCountsAsSent() {
        let json = { (status: String) in Data(#"{"status":"\#(status)"}"#.utf8) }
        #expect(ReportProblem.outcome(status: 201, body: json("accepted")) == .sent)
        #expect(ReportProblem.outcome(status: 409, body: json("duplicate")) == .sent)
        #expect(ReportProblem.outcome(status: 201, body: json("queued")) == .unavailable)
        #expect(ReportProblem.outcome(status: 201, body: Data("not json".utf8)) == .unavailable)
        #expect(ReportProblem.outcome(status: 201, body: Data(#"{"status":1}"#.utf8)) == .unavailable)
        #expect(ReportProblem.outcome(status: 200, body: json("accepted")) == .unavailable)
        #expect(ReportProblem.outcome(status: 409, body: json("accepted")) == .unavailable)
        #expect(ReportProblem.outcome(status: 429, body: Data()) == .rateLimited)
        #expect(ReportProblem.outcome(status: 400, body: Data()) == .rejected)
        #expect(ReportProblem.outcome(status: 422, body: Data()) == .rejected)
        #expect(ReportProblem.outcome(status: 404, body: Data()) == .unavailable)
        #expect(ReportProblem.failureMessage(.sent) == nil)
        #expect(ReportProblem.failureMessage(.rateLimited) == "Couldn’t send the report. Too many reports from this browser for now. Try again later.")
        #expect(ReportProblem.failureMessage(.rejected) == "Couldn’t send the report. The report service didn’t accept it. Check the note and try again.")
        #expect(ReportProblem.failureMessage(.network) == "Couldn’t send the report. Check your connection and try again.")
    }

    @Test func noConnectionAndNoGatewayAreFailures() async throws {
        try await Self.withFreshDefaults { defaults in
            let failing: ReportProblem.Transport = { _ in throw URLError(.timedOut) }
            let model = try await Self.fill(failing, defaults: defaults)
            #expect(model.phase == .finished(.network))

            let recorder = Recorder()
            let offline = ReportProblemModel(question: model.question, transport: Self.respond(201, #"{"status":"accepted"}"#, into: recorder), defaults: defaults)
            offline.reason = .typo
            await offline.submit(baseURL: nil)
            #expect(offline.phase == .finished(.unavailable))
            #expect(await recorder.requests.isEmpty)
        }
    }

    @Test func aRetryOfTheSameReportKeepsItsIDAndAnEditGetsANewOne() async throws {
        try await Self.withFreshDefaults { defaults in
            let recorder = Recorder()
            let model = try await Self.fill(Self.respond(503, "{}", into: recorder), defaults: defaults)
            await model.submit(baseURL: Self.gateway)
            model.note += " "
            await model.submit(baseURL: Self.gateway)
            let requests = await recorder.requests
            let keys = requests.map { $0.value(forHTTPHeaderField: "Idempotency-Key") }
            #expect(keys.count == 3)
            #expect(keys[0] == keys[1])
            #expect(keys[1] != keys[2])
            // The note goes trimmed; the pseudonym is the same install-wide.
            let reports = requests.compactMap { request -> [String: Any]? in
                let body = (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data())) as? [String: Any]
                return body?["report"] as? [String: Any]
            }
            #expect(reports.count == 3)
            #expect(reports.last?["details"] as? String == "Second sentence is confusing")
            let pseudonym = try #require(defaults.string(forKey: ReportProblem.PSEUDONYM_KEY))
            #expect(Set(reports.compactMap { $0["deliveryPseudonym"] as? String }) == [pseudonym])
        }
    }

    @Test func noReasonSendsNothing() async throws {
        try await Self.withFreshDefaults { defaults in
            let recorder = Recorder()
            let catalog = try await ContentStore.shared.content()
            let model = ReportProblemModel(question: try #require(catalog.question(number: "ACC-3")), transport: Self.respond(201, "{}", into: recorder), defaults: defaults)
            model.note = "Something"
            await model.submit(baseURL: Self.gateway)
            #expect(model.phase == .idle)
            #expect(await recorder.requests.isEmpty)
        }
    }

    @Test func theNoteStopsAt500UTF16CodeUnits() {
        #expect(ReportProblem.clamp(String(repeating: "a", count: 501)).utf16.count == 500)
        #expect(ReportProblem.clamp(String(repeating: "a", count: 499) + "😀") == String(repeating: "a", count: 499))
        #expect(ReportProblem.clamp("short") == "short")
        #expect(ReportProblem.noteHint == "Up to 500 characters. Leave out names and anything confidential.")
    }

    @Test func theCatalogVersionIsTheCoachsLockFile() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../runtime/coach/src/data/questionBankCatalog.lock.json")
        struct Lock: Decodable { let catalogVersion: String }
        let lock = try JSONDecoder().decode(Lock.self, from: Data(contentsOf: url))
        #expect(ReportProblem.catalogVersion == lock.catalogVersion)
    }
}
