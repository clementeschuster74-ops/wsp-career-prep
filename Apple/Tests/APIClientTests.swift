import Foundation
import Testing
@testable import WSPPrep

/// src/lib/ownerFetch.test.ts, and the transport half of src/lib/aiClients.test.ts (malformed and
/// error replies, the deadline over a hanging body, cancellation dropping a delivered reply). The
/// per-route reply checks in aiClients.test.ts belong to each route's own tests.
struct APIClientTests {
    private static let gateway = URL(string: "http://127.0.0.1:18990")!

    private struct Synthetic: Codable, Sendable, Equatable {
        var reply: String
    }

    private actor Recorder {
        var requests: [(request: URLRequest, refusesRedirects: Bool)] = []
        var cancelled = false
        func record(_ request: URLRequest, _ refuses: Bool) { requests.append((request, refuses)) }
        func markCancelled() { cancelled = true }
    }

    /// Holds a transport until the test opens it, whether or not its task is cancelled.
    private actor Gate {
        private var entered = false
        private var waiting: CheckedContinuation<Void, Never>?
        private var held: CheckedContinuation<Void, Never>?
        private var opened = false

        func enter() async {
            entered = true
            waiting?.resume()
            waiting = nil
            if opened { return }
            await withCheckedContinuation { held = $0 }
        }

        func waitUntilEntered() async {
            if entered { return }
            await withCheckedContinuation { waiting = $0 }
        }

        func open() {
            opened = true
            held?.resume()
            held = nil
        }
    }

    private static func reply(_ text: String, status: Int = 200, to recorder: Recorder? = nil) -> APIClient.Transport {
        { request, refuses in
            await recorder?.record(request, refuses)
            return (Data(text.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    private static func client(_ transport: @escaping APIClient.Transport, key: String? = "synthetic-owner") -> APIClient {
        APIClient(base: { Self.gateway }, ownerKey: { _ in key }, transport: transport)
    }

    private static func post(_ path: String, method: String = "POST") -> URLRequest {
        var request = URLRequest(url: URL(string: path, relativeTo: gateway)!.absoluteURL)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("{}".utf8)
        return request
    }

    // MARK: ownerFetch.test.ts

    @Test func ownerHeaderOnlyOnSameOriginPaidPostsAndOtherHeadersSurvive() {
        for path in [
            "/api/drill", "/api/plan/next", "/coach-api/coach", "/coach-api/live/session",
            "/api/quality-review", "/api/voice/transcribe",
        ] {
            let (request, refuses) = APIClient.withOwnerKey(Self.post(path), gateway: Self.gateway) { "synthetic-owner" }
            #expect(request.value(forHTTPHeaderField: "X-WSP-Owner") == "synthetic-owner", "\(path)")
            #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json", "\(path)")
            #expect(refuses, "\(path)")
        }
        for path in ["https://elsewhere.invalid/api/drill", "/api/unrelated", "/api/voice/status"] {
            let (request, refuses) = APIClient.withOwnerKey(Self.post(path), gateway: Self.gateway) { "synthetic-owner" }
            #expect(request.value(forHTTPHeaderField: "X-WSP-Owner") == nil, "\(path)")
            #expect(!refuses, "\(path)")
        }
        let (get, _) = APIClient.withOwnerKey(Self.post("/api/drill", method: "GET"), gateway: Self.gateway) { "synthetic-owner" }
        #expect(get.value(forHTTPHeaderField: "X-WSP-Owner") == nil)
    }

    @Test func blockedStorageRetainsTheOriginalRequest() {
        let original = Self.post("/api/drill")
        let (request, refuses) = APIClient.withOwnerKey(original, gateway: Self.gateway) { nil }
        #expect(request == original)
        #expect(!refuses)
        let (invalid, _) = APIClient.withOwnerKey(original, gateway: Self.gateway) { "bad\nkey" }
        #expect(invalid.value(forHTTPHeaderField: "X-WSP-Owner") == nil)
    }

    @Test func theClientSendsTheKeyOnlyToPaidPaths() async {
        let recorder = Recorder()
        let client = Self.client(Self.reply(#"{"reply":"ok"}"#, to: recorder))
        let paid: Synthetic? = await client.post("/api/drill", ["answer": "x"], timeout: .seconds(5))
        let status: Synthetic? = await client.get("/api/drill/status", timeout: .seconds(5))
        #expect(paid == Synthetic(reply: "ok"))
        #expect(status == Synthetic(reply: "ok"))
        let sent = await recorder.requests
        #expect(sent.count == 2)
        #expect(sent.first?.request.url?.absoluteString == "http://127.0.0.1:18990/api/drill")
        #expect(sent.first?.request.value(forHTTPHeaderField: "X-WSP-Owner") == "synthetic-owner")
        #expect(sent.first?.refusesRedirects == true)
        #expect(sent.last?.request.value(forHTTPHeaderField: "X-WSP-Owner") == nil)
        #expect(sent.last?.refusesRedirects == false)
    }

    // MARK: aiClients.test.ts (transport)

    @Test func noGatewayReturnsNilWithoutSending() async {
        let recorder = Recorder()
        let client = APIClient(base: { nil }, ownerKey: { _ in nil }, transport: Self.reply(#"{"reply":"ok"}"#, to: recorder))
        let reply: Synthetic? = await client.post("/api/drill", ["answer": "x"], timeout: .seconds(5))
        #expect(reply == nil)
        #expect(await recorder.requests.isEmpty)
    }

    @Test func malformedAndErrorShapedSuccessfulRepliesAreRejected() async {
        for malformed in ["null", "[]", "{}", #"{"error":"unavailable"}"#, #"{"reply":42}"#, "not json"] {
            let reply: Synthetic? = await Self.client(Self.reply(malformed)).post("/api/drill", ["a": "b"], timeout: .seconds(5))
            #expect(reply == nil, "\(malformed)")
        }
        let failed: Synthetic? = await Self.client(Self.reply(#"{"reply":"ok"}"#, status: 503)).post("/api/drill", ["a": "b"], timeout: .seconds(5))
        #expect(failed == nil)
        let refused: Synthetic? = await Self.client(Self.reply(#"{"reply":"ok"}"#))
            .post("/api/drill", ["a": "b"], timeout: .seconds(5)) { $0.reply != "ok" }
        #expect(refused == nil)
    }

    @Test func deadlineCoversAHangingResponse() async {
        let recorder = Recorder()
        let client = Self.client { _, _ in
            do {
                try await Task.sleep(for: .seconds(60))
            } catch {
                await recorder.markCancelled()
                throw error
            }
            throw URLError(.timedOut)
        }
        let start = ContinuousClock.now
        let reply: Synthetic? = await client.post("/api/session", ["a": "b"], timeout: .milliseconds(50))
        #expect(reply == nil)
        #expect(ContinuousClock.now - start < .seconds(5))
        #expect(await recorder.cancelled)
    }

    /// The transport ignores cancellation and delivers a valid reply only once the test lets it, after
    /// the call is cancelled. The same transport, uncancelled, gets its reply through, so this fails
    /// if a late reply is ever used.
    @Test func aReplyDeliveredAfterCancellationIsDropped() async {
        func client(_ gate: Gate) -> APIClient {
            Self.client { request, _ in
                await gate.enter()
                return (Data(#"{"reply":"Late"}"#.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
        }
        let onTime = Gate(), onTimeClient = client(onTime)
        let answered = Task { () -> Synthetic? in
            await onTimeClient.post("/api/session", ["a": "b"], timeout: .seconds(30))
        }
        await onTime.waitUntilEntered()
        await onTime.open()
        #expect(await answered.value == Synthetic(reply: "Late"))

        let late = Gate(), lateClient = client(late)
        let cancelled = Task { () -> Synthetic? in
            await lateClient.post("/api/session", ["a": "b"], timeout: .seconds(30))
        }
        await late.waitUntilEntered()
        cancelled.cancel()
        await late.open()
        #expect(await cancelled.value == nil)
    }

    // MARK: Gateway address

    @Test func gatewayAddressIsAnOrigin() {
        #expect(GatewaySettings.origin(" https://Example.com/ ")?.absoluteString == "https://Example.com")
        #expect(GatewaySettings.origin("http://127.0.0.1:18990")?.absoluteString == "http://127.0.0.1:18990")
        #expect(GatewaySettings.origin("http://LOCALHOST:18990") != nil)
        #expect(GatewaySettings.origin("http://[::1]:18990") != nil)
        // Plain http anywhere else would carry the owner key in the clear.
        for bad in ["http://example.com", "http://192.168.1.20:18990", "http://mac.local:18990", "http://127.0.0.1.example.com"] {
            #expect(GatewaySettings.origin(bad) == nil, "\(bad)")
        }
        for bad in ["", "127.0.0.1:18990", "ftp://example.com", "https://example.com/app", "https://user:pw@example.com", "https://example.com?x=1", "https://example.com#top"] {
            #expect(GatewaySettings.origin(bad) == nil, "\(bad)")
        }
        #expect(GatewaySettings.sameOrigin(URL(string: "https://example.com:443/api/drill")!, URL(string: "https://EXAMPLE.com")!))
        #expect(!GatewaySettings.sameOrigin(URL(string: "http://example.com/api/drill")!, URL(string: "https://example.com")!))
    }
}
