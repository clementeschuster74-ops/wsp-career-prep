import Foundation
import Synchronization
import Testing
@testable import WSPPrep

/// The gateway address (the live Wall Street Prep gateway unless changed or reset) and the optional
/// Basic sign-in. No network: requests go to stubs, and nothing here touches the Keychain.
struct GatewayAuthTests {
    private static let gateway = URL(string: "https://gateway.test")!

    private static func request(_ path: String, method: String = "POST", host: String = "gateway.test") -> URLRequest {
        var request = URLRequest(url: URL(string: "https://\(host)\(path)")!)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return request
    }

    private static func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let name = "GatewayAuthTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    // MARK: The address

    @Test func aFreshInstallReachesTheLiveGatewayAndTheAddressCanBeChangedOrReset() throws {
        #expect(GatewaySettings.defaultOrigin.absoluteString == "https://resume-builder-mbce.onrender.com")
        try Self.withDefaults { defaults in
            #expect(GatewaySettings.savedOrigin(in: defaults) == nil)

            let own = try #require(GatewaySettings.origin("http://127.0.0.1:18990"))
            GatewaySettings.save(own, in: defaults)
            #expect(GatewaySettings.savedOrigin(in: defaults) == own)

            // Saving the default, or nothing, is a reset.
            GatewaySettings.save(GatewaySettings.defaultOrigin, in: defaults)
            #expect(GatewaySettings.savedOrigin(in: defaults) == nil)
            GatewaySettings.save(own, in: defaults)
            GatewaySettings.save(nil, in: defaults)
            #expect(GatewaySettings.savedOrigin(in: defaults) == nil)
        }
    }

    @Test func theDefaultStaysHttpsOnlyAndPlainHttpIsForThisDevice() {
        #expect(GatewaySettings.defaultOrigin.scheme == "https")
        #expect(GatewaySettings.origin("http://resume-builder-mbce.onrender.com") == nil)
        #expect(GatewaySettings.origin("http://localhost:18990") != nil)
    }

    // MARK: The sign-in

    @Test func theSignInIsAnRFC7617BasicHeader() {
        #expect(GatewayLogin.authorization(username: "student", password: "secret") == "Basic c3R1ZGVudDpzZWNyZXQ=")
        // A password may hold a colon and non-ASCII text; a username may not hold a colon.
        #expect(GatewayLogin.authorization(username: "a", password: "b:ü") == "Basic " + Data("a:b:ü".utf8).base64EncodedString())
        #expect(GatewayLogin.isValid(username: "student", password: "p:w"))
        #expect(!GatewayLogin.isValid(username: "stu:dent", password: "pw"))
        #expect(!GatewayLogin.isValid(username: "", password: "pw"))
        #expect(!GatewayLogin.isValid(username: "student", password: ""))
        #expect(!GatewayLogin.isValid(username: "student", password: "p\nw"))
    }

    @Test func theSignInGoesOnEveryRequestToTheGatewayAndNothingElse() {
        let basic = "Basic c3R1ZGVudDpzZWNyZXQ="
        for (path, method) in [("/api/drill", "POST"), ("/api/drill/status", "GET"), ("/api/voice", "POST"), ("/api/reports", "POST"), ("/coach-api/study-playlists/status", "GET")] {
            let (request, refuses) = APIClient.withOwnerKey(Self.request(path, method: method), gateway: Self.gateway, login: { _ in basic }) { nil }
            #expect(request.value(forHTTPHeaderField: "Authorization") == basic, "\(path)")
            // A request that carries it never follows a redirect.
            #expect(refuses, "\(path)")
            #expect(request.value(forHTTPHeaderField: "X-WSP-Owner") == nil)
        }
        let elsewhere = APIClient.withOwnerKey(Self.request("/api/drill", host: "elsewhere.test"), gateway: Self.gateway, login: { _ in basic }) { "synthetic-owner" }
        #expect(elsewhere.request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(elsewhere.request.value(forHTTPHeaderField: "X-WSP-Owner") == nil)
        #expect(!elsewhere.refusesRedirects)
    }

    @Test func withoutASignInNoAuthorizationHeaderIsSentAndTheOwnerKeyBehavesAsBefore() {
        let plain = APIClient.withOwnerKey(Self.request("/api/drill/status", method: "GET"), gateway: Self.gateway, login: { _ in nil }) { nil }
        #expect(plain.request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(!plain.refusesRedirects)
        let both = APIClient.withOwnerKey(Self.request("/api/voice/transcribe"), gateway: Self.gateway, login: { _ in "Basic eDp5" }) { "synthetic-owner" }
        #expect(both.request.value(forHTTPHeaderField: "Authorization") == "Basic eDp5")
        #expect(both.request.value(forHTTPHeaderField: "X-WSP-Owner") == "synthetic-owner")
        #expect(both.refusesRedirects)
    }

    @Test func theClientAddsTheSignInToEveryCallKind() async {
        let seen = Mutex<[String?]>([])
        let client = APIClient(base: { Self.gateway }, ownerKey: { _ in nil }, transport: { request, refuses in
            seen.withLock { $0.append(request.value(forHTTPHeaderField: "Authorization") == "Basic eDp5" && refuses ? "ok" : nil) }
            return (Data(#"{"ai":true}"#.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }, login: { _ in "Basic eDp5" })
        struct Reply: Codable, Sendable { var ai: Bool }
        let _: Reply? = await client.post("/api/drill", ["a": "b"], timeout: .seconds(5))
        let _: Reply? = await client.get("/api/drill/status", timeout: .seconds(5))
        _ = await client.postData("/api/voice", ["text": "hi"], timeout: .seconds(5))
        #expect(seen.withLock { $0 } == ["ok", "ok", "ok"])
    }

    /// A gateway that redirects to another host: the redirect is not followed, so the sign-in never
    /// reaches the other host. Uses a URLProtocol stub session, with the client's real redirect rule.
    @Test func theSignInIsNeverSentToAnotherHostAfterARedirect() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RedirectingGateway.self]
        let transport = APIClient.transport(on: URLSession(configuration: configuration))
        RedirectingGateway.reset()

        let (signedIn, refuses) = APIClient.withOwnerKey(Self.request("/api/drill/status", method: "GET"), gateway: Self.gateway, login: { _ in "Basic eDp5" }) { nil }
        #expect(refuses)
        let (_, response) = try await transport(signedIn, refuses)
        #expect((response as? HTTPURLResponse)?.statusCode == 302)
        #expect(RedirectingGateway.hosts() == ["gateway.test"])
    }

    // MARK: The check

    @MainActor
    @Test func aStatusCheckTellsASignInFromAnOutageAndReadsAiAndVoice() {
        func reply(_ status: Int, _ json: String = "{}") -> APIClient.Response { .init(status: status, data: Data(json.utf8)) }
        let status = GatewaySettingsModel.status
        #expect(status(reply(200, #"{"ai":true}"#), reply(200, #"{"voice":true}"#)) == .reached(ai: true, voice: true))
        #expect(status(reply(200, #"{"ai":true}"#), reply(200, #"{"voice":false}"#)) == .reached(ai: true, voice: false))
        #expect(status(reply(200, #"{"ai":false}"#), nil) == .reached(ai: false, voice: false))
        // AUTH_REQUIRED on either is a gateway that wants a sign-in, not a generic failure.
        #expect(status(reply(401, #"{"error":"AUTH_REQUIRED"}"#), reply(401)) == .signInRequired)
        #expect(status(reply(200, #"{"ai":true}"#), reply(401)) == .signInRequired)
        #expect(status(nil, nil) == .unreachable)
        #expect(status(reply(503), reply(503)) == .unreachable)
        #expect(status(reply(200, "not json"), nil) == .unreachable)
        #expect(GatewaySettingsView.result(.signInRequired)?.text.hasPrefix("This gateway needs a sign-in") == true)
    }
}

/// Answers `gateway.test` with a 302 to another host and records every host asked.
private final class RedirectingGateway: URLProtocol, @unchecked Sendable {
    private static let asked = Mutex<[String]>([])

    static func reset() { asked.withLock { $0 = [] } }
    static func hosts() -> [String] { asked.withLock { $0 } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        Self.asked.withLock { $0.append(url.host() ?? "") }
        if url.host() == "gateway.test" {
            let target = URL(string: "https://elsewhere.test/steal")!
            let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: nil, headerFields: ["Location": target.absoluteString])!
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: target), redirectResponse: response)
            // A refused redirect leaves the 302 itself as the reply.
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        } else {
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}
