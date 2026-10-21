import Foundation
import Testing
@testable import WSPPrep

/// Report a problem and Send feedback (src/components/questions/ReportProblem.tsx), mirroring
/// ReportProblem.test.tsx: a report goes to the gateway's `/api/reports` in the Coach's protocol-v1
/// shape and says sent only when accepted, and a server without reporting set up gets an honest
/// failure. Also pins the result mapping, the retry ID, the note limit and the catalog version read at
/// run time. No network: the client's transport is a stub.
@MainActor
struct ReportProblemTests {
    actor Recorder {
        var requests: [URLRequest] = []
        func add(_ request: URLRequest) { requests.append(request) }
    }

    nonisolated static let gateway = URL(string: "http://127.0.0.1:18995")!
    nonisolated static let version = "sha256:" + String(repeating: "c", count: 64)

    static func client(_ status: Int, _ json: String, into recorder: Recorder, login: String? = nil) -> APIClient {
        APIClient(base: { gateway }, ownerKey: { _ in nil }, transport: { request, _ in
            await recorder.add(request)
            return (Data(json.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }, login: { _ in login })
    }

    /// A throwaway UserDefaults suite for `body`, removed when it ends.
    static func withFreshDefaults(_ body: (UserDefaults) async throws -> Void) async throws {
        let name = "ReportProblemTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try await body(defaults)
    }

    static func model(_ target: ReportProblem.Target, _ client: APIClient, _ defaults: UserDefaults) -> ReportProblemModel {
        ReportProblemModel(target: target, client: client, defaults: defaults, catalogVersion: { version })
    }

    /// The web test's `fill`: Unclear explanation, a note, Send.
    static func fill(_ client: APIClient, defaults: UserDefaults) async -> ReportProblemModel {
        let model = model(.question("ACC-3"), client, defaults)
        model.reason = .unclear
        model.note = "Second sentence is confusing"
        await model.submit()
        return model
    }

    static func body(_ request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func aQuestionReportGoesToTheGatewayInItsShapeAndSaysSentOnlyWhenAccepted() async throws {
        try await Self.withFreshDefaults { defaults in
            let recorder = Recorder()
            let model = await Self.fill(Self.client(201, #"{"status":"accepted","acceptedAt":"2026-10-09T12:00:00.000Z"}"#, into: recorder), defaults: defaults)
            #expect(model.sent)
            #expect(model.failure == nil)
            #expect(ReportProblem.sentMessage(model.target) == "Report sent. Thanks for flagging ACC-3.")

            let requests = await recorder.requests
            let request = try #require(requests.first)
            #expect(requests.count == 1)
            #expect(request.url?.absoluteString == "http://127.0.0.1:18995/api/reports")
            #expect(request.httpMethod == "POST")
            #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
            #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
            #expect(request.value(forHTTPHeaderField: "Origin") == nil)

            let body = try Self.body(request)
            #expect(body["protocolVersion"] as? Int == 1)
            let report = try #require(body["report"] as? [String: Any])
            #expect(report["targetType"] as? String == "question")
            #expect(report["targetId"] as? String == "ACC-3")
            #expect(report["reason"] as? String == "unclear")
            #expect(report["details"] as? String == "Second sentence is confusing")
            #expect(report["reportCatalogVersion"] as? String == Self.version)
            let client = try #require(body["client"] as? [String: Any])
            #expect(client["application"] as? String == "wsp-interview-prep")
            #expect(client["version"] as? String == "1.0.0")
            let id = try #require(report["clientSubmissionId"] as? String)
            #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == id)
            #expect(id == id.lowercased() && UUID(uuidString: id) != nil)
            let created = try #require(report["clientCreatedAt"] as? String)
            #expect(created.wholeMatch(of: /\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z/) != nil)
            #expect(report["deliveryPseudonym"] as? String == defaults.string(forKey: ReportProblem.PSEUDONYM_KEY))
        }
    }

    @Test func appFeedbackNamesTheScreenAndNoCatalog() async throws {
        try await Self.withFreshDefaults { defaults in
            let recorder = Recorder()
            let model = Self.model(.app(path: "/questions/ACC-1"), Self.client(201, #"{"status":"accepted"}"#, into: recorder), defaults)
            #expect(!model.canSend)
            model.reason = .suggestion
            // The app's note is required.
            #expect(!model.canSend)
            model.note = "  Add a dark mode toggle  "
            #expect(model.canSend)
            await model.submit()
            #expect(model.sent)
            #expect(ReportProblem.sentMessage(model.target) == "Feedback sent. Thanks for letting us know.")
            #expect(model.title == "Send feedback")

            let sent = try #require(await recorder.requests.first)
            let report = try #require(Self.body(sent)["report"] as? [String: Any])
            #expect(report["targetType"] as? String == "app")
            #expect(report["targetId"] as? String == "/questions/ACC-1")
            #expect(report["reason"] as? String == "suggestion")
            #expect(report["details"] as? String == "Add a dark mode toggle")
            #expect(report["reportCatalogVersion"] == nil)
        }
    }

    @Test func theReasonsAndCopyAreTheWebs() {
        #expect(ReportProblem.Reason.question.map(\.label) == [
            "Incorrect answer", "Unclear wording or explanation", "Typo or broken formatting",
            "Wrong topic or difficulty", "Something else",
        ])
        #expect(ReportProblem.Reason.app.map(\.label) == [
            "Something’s broken", "Something’s confusing", "A suggestion", "Something else",
        ])
        #expect(ReportProblem.Reason.question.map(\.rawValue) == ["incorrect", "unclear", "typo", "classification", "other"])
        #expect(ReportProblem.Reason.app.map(\.rawValue) == ["bug", "confusing", "suggestion", "other"])
        let question = ReportProblemModel(target: .question("ACC-3"), catalogVersion: { nil })
        #expect(question.title == "Report a problem with ACC-3" && question.noteLabel == "Note (optional)")
        #expect(ReportProblemModel(target: .app(path: "/home"), catalogVersion: { nil }).noteLabel == "Your feedback")
        #expect(ReportProblem.noteHint == "Up to 1000 characters. Leave out names and anything confidential.")
    }

    @Test func aServerWithoutReportingSetUpGetsAnHonestFailureNotASuccess() async throws {
        try await Self.withFreshDefaults { defaults in
            let model = await Self.fill(Self.client(503, #"{"status":"retryable","code":"provider_failure"}"#, into: Recorder()), defaults: defaults)
            #expect(!model.sent)
            #expect(model.failure?.hasPrefix("Couldn’t send the report. Reporting isn’t available here right now.") == true)
            // The form stays filled for a retry.
            #expect(model.reason == .unclear && model.note == "Second sentence is confusing")
        }
    }

    @Test func eachResponseMapsToItsOutcome() {
        let json = { (status: String) in Data(#"{"status":"\#(status)"}"#.utf8) }
        #expect(ReportProblem.outcome(status: 201, body: json("accepted")) == .sent)
        #expect(ReportProblem.outcome(status: 409, body: json("duplicate")) == .sent)
        #expect(ReportProblem.outcome(status: 201, body: json("queued")) == .unavailable)
        #expect(ReportProblem.outcome(status: 201, body: Data("not json".utf8)) == .unavailable)
        #expect(ReportProblem.outcome(status: 201, body: Data(#"{"status":1}"#.utf8)) == .unavailable)
        #expect(ReportProblem.outcome(status: 200, body: json("accepted")) == .unavailable)
        #expect(ReportProblem.outcome(status: 409, body: json("accepted")) == .unavailable)
        #expect(ReportProblem.outcome(status: 429, body: json("rate_limited")) == .rateLimited)
        #expect(ReportProblem.outcome(status: 400, body: json("rejected")) == .rejected)
        #expect(ReportProblem.outcome(status: 422, body: Data()) == .rejected)
        #expect(ReportProblem.outcome(status: 503, body: json("retryable")) == .unavailable)
        #expect(ReportProblem.outcome(status: 401, body: Data()) == .unavailable)
        #expect(ReportProblem.outcome(status: 404, body: Data()) == .unavailable)
        #expect(ReportProblem.failureMessage(.sent) == nil)
        #expect(ReportProblem.failureMessage(.rateLimited) == "Couldn’t send the report. Too many reports from this device for now. Try again later.")
        #expect(ReportProblem.failureMessage(.rejected) == "Couldn’t send the report. The report service didn’t accept it. Check the note and try again.")
        #expect(ReportProblem.failureMessage(.network) == "Couldn’t send the report. Check your connection and try again.")
    }

    @Test func noConnectionIsANetworkFailure() async throws {
        try await Self.withFreshDefaults { defaults in
            let failing = APIClient(base: { Self.gateway }, ownerKey: { _ in nil }, transport: { _, _ in throw URLError(.timedOut) }, login: { _ in nil })
            let model = await Self.fill(failing, defaults: defaults)
            #expect(model.phase == .finished(.network))
        }
    }

    @Test func theSignInGoesWithTheReportAndOnlyToTheGateway() async throws {
        try await Self.withFreshDefaults { defaults in
            let recorder = Recorder()
            _ = await Self.fill(Self.client(201, #"{"status":"accepted"}"#, into: recorder, login: "Basic c3R1ZGVudDpzZWNyZXQ="), defaults: defaults)
            let request = try #require(await recorder.requests.first)
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Basic c3R1ZGVudDpzZWNyZXQ=")
        }
    }

    @Test func aRetryOfTheSameReportKeepsItsIDAndAnEditGetsANewOne() async throws {
        try await Self.withFreshDefaults { defaults in
            let recorder = Recorder()
            let model = await Self.fill(Self.client(503, "{}", into: recorder), defaults: defaults)
            await model.submit()
            model.note += " "
            await model.submit()
            let requests = await recorder.requests
            let keys = requests.map { $0.value(forHTTPHeaderField: "Idempotency-Key") }
            #expect(keys.count == 3)
            #expect(keys[0] == keys[1])
            #expect(keys[1] != keys[2])
            // The note goes trimmed; the pseudonym is the same install-wide.
            let reports = try requests.map { request -> [String: Any] in
                let parsed = try Self.body(request)
                return try #require(parsed["report"] as? [String: Any])
            }
            #expect(reports.last?["details"] as? String == "Second sentence is confusing")
            let pseudonym = try #require(defaults.string(forKey: ReportProblem.PSEUDONYM_KEY))
            #expect(Set(reports.compactMap { $0["deliveryPseudonym"] as? String }) == [pseudonym])
            #expect(ReportProblem.pseudonym(defaults) == pseudonym)
        }
    }

    @Test func noReasonSendsNothing() async throws {
        try await Self.withFreshDefaults { defaults in
            let recorder = Recorder()
            let model = Self.model(.question("ACC-3"), Self.client(201, "{}", into: recorder), defaults)
            model.note = "Something"
            await model.submit()
            #expect(model.phase == .idle)
            #expect(await recorder.requests.isEmpty)
        }
    }

    @Test func theNoteStopsAt1000UTF16CodeUnitsAndLosesControlCharacters() {
        #expect(ReportProblem.clamp(String(repeating: "a", count: 1001)).utf16.count == 1000)
        #expect(ReportProblem.clamp(String(repeating: "a", count: 999) + "😀") == String(repeating: "a", count: 999))
        #expect(ReportProblem.clamp("short") == "short")
        #expect(ReportProblem.cleaned("a\tb\nc\r\u{7}d") == "a\tb\ncd")
    }

    @Test func aScreenPathIsOneTheGatewayAccepts() {
        let pattern = /\/[A-Za-z0-9\/._%-]{0,199}/
        #expect(ReportProblem.screenPath(page: .progress, route: nil) == "/home")
        #expect(ReportProblem.screenPath(page: .questions, route: .question(number: "ACC-1", list: QuestionView())) == "/questions/ACC-1")
        #expect(ReportProblem.screenPath(page: .coach, route: .mock(id: "a b/ü")) == "/mock-interviews/ab/")
        // The web's addresses for the Coach's screens (src/lib/routes.ts).
        #expect(ReportProblem.screenPath(page: .coach, route: .chat) == "/ask")
        #expect(ReportProblem.screenPath(page: .coach, route: .studyLibrary(topic: nil, status: nil, q: "")) == "/sessions")
        #expect(ReportProblem.screenPath(page: .coach, route: .studySession(lesson: "acc-fs-1")) == "/sessions/acc-fs-1")
        #expect(ReportProblem.screenPath(page: .coach, route: .mockHome) == "/mock-interviews")
        #expect(ReportProblem.screenPath(page: .coach, route: .mockSetup()) == "/mock-interviews/new")
        #expect(ReportProblem.screenPath(page: .coach, route: nil) == "/coach")
        let long = ReportProblem.screenPath(page: .coach, route: .studySession(lesson: String(repeating: "x", count: 400)))
        #expect(long.count == 200)
        for path in [long, ReportProblem.screenPath(page: .resume, route: nil), ReportProblem.screenPath(page: .coach, route: .chat)] {
            #expect(path.wholeMatch(of: pattern) != nil, "\(path)")
        }
    }

    @Test func theCatalogVersionIsReadOnceFromTheStatusRoutePerGateway() async {
        let cache = CatalogVersion()
        let calls = Counter()
        let status: @Sendable () async -> CoachAPI.Status? = {
            await calls.hit()
            return CoachAPI.Status(status: "ready", catalogVersion: Self.version)
        }
        let first = await cache.current(gateway: Self.gateway, status: status)
        let second = await cache.current(gateway: Self.gateway, status: status)
        #expect(first == Self.version && second == Self.version)
        #expect(await calls.count == 1)
        // Another gateway has its own catalog.
        _ = await cache.current(gateway: URL(string: "http://localhost:1")!, status: status)
        #expect(await calls.count == 2)
        // A failed lookup caches nothing.
        let down = CatalogVersion()
        #expect(await down.current(gateway: Self.gateway, status: { nil }) == nil)
        #expect(await down.current(gateway: Self.gateway, status: status) == Self.version)
        #expect(await down.current(gateway: nil, status: status) == nil)
    }

    actor Counter {
        var count = 0
        func hit() { count += 1 }
    }
}
