import Foundation
import Security

/// The gateway transport: src/lib/aiTransport.ts (`aiPost`) and src/lib/ownerFetch.ts.
///
/// Every call returns nil, and never throws, when there is no gateway address, the reply isn't
/// 2xx, the deadline passes, the calling task is cancelled, the JSON doesn't decode or the
/// caller's check fails, so the caller runs its offline path (X-52: rule-based scoring, scripted
/// replies, the rules plan, the system voice). The deadline covers the whole exchange, body
/// included (X-53); each route family passes the web's own deadline. Cancel a call by cancelling
/// its task (the web's `AbortSignal`); a reply that arrives after cancellation is dropped.
///
/// The web's `withAnswer` isn't ported: it loaded a question's ideal answer before the call, and the
/// native catalog always holds full questions.
actor APIClient {
    static let shared = APIClient()

    /// Sends one request; `refusesRedirects` is true when it carries the owner key.
    typealias Transport = @Sendable (_ request: URLRequest, _ refusesRedirects: Bool) async throws -> (Data, URLResponse)

    private let base: @Sendable () -> URL?
    private let ownerKey: @Sendable (URL) -> String?
    private let login: @Sendable (URL) -> String?
    private let transport: Transport

    init(
        base: @escaping @Sendable () -> URL? = { GatewaySettings.baseURL },
        ownerKey: @escaping @Sendable (URL) -> String? = { OwnerKey.read(for: $0) },
        transport: @escaping Transport = APIClient.live,
        login: @escaping @Sendable (URL) -> String? = { GatewayLogin.authorization(for: $0) }
    ) {
        self.base = base
        self.ownerKey = ownerKey
        self.login = login
        self.transport = transport
    }

    // MARK: Calls

    /// `aiPost`: POSTs `body` as JSON and returns the decoded reply only when `validate` accepts it.
    func post<Body: Encodable & Sendable, Reply: Decodable & Sendable>(
        _ path: String,
        _ body: Body,
        timeout: Duration,
        validate: @Sendable (Reply) -> Bool = { _ in true }
    ) async -> Reply? {
        guard let json = try? JSONEncoder().encode(body),
              let data = await exchange(path, method: "POST", body: json, timeout: timeout),
              let reply = try? JSONDecoder().decode(Reply.self, from: data),
              !Task.isCancelled, validate(reply)
        else { return nil }
        return reply
    }

    /// POSTs `body` as JSON and returns the raw reply body (spoken audio from `/api/voice`).
    func postData<Body: Encodable & Sendable>(_ path: String, _ body: Body, timeout: Duration) async -> Data? {
        guard let json = try? JSONEncoder().encode(body) else { return nil }
        return await exchange(path, method: "POST", body: json, timeout: timeout)
    }

    /// GETs a status route (`/api/voice/status`, `/api/drill/status`) and decodes its reply.
    func get<Reply: Decodable & Sendable>(_ path: String, timeout: Duration) async -> Reply? {
        guard let data = await exchange(path, method: "GET", body: nil, timeout: timeout),
              let reply = try? JSONDecoder().decode(Reply.self, from: data),
              !Task.isCancelled
        else { return nil }
        return reply
    }

    // MARK: Transport

    /// A gateway reply: its status and body.
    struct Response: Sendable {
        let status: Int
        let data: Data
    }

    /// Sends one request and returns whatever the gateway answered (any status), or nil when there is
    /// no gateway, the deadline passes, the connection fails or the calling task is cancelled. The
    /// Basic sign-in and owner key go along as `withOwnerKey` decides.
    func send(
        _ path: String,
        method: String,
        body: Data?,
        headers: [String: String] = [:],
        timeout: Duration
    ) async -> Response? {
        guard !Task.isCancelled,
              let gateway = base(),
              let url = URL(string: path, relativeTo: gateway)?.absoluteURL
        else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        // URLSession's own idle timeout must not cut a slow reply (the 80 s plan) short.
        let seconds = Double(timeout.components.seconds) + Double(timeout.components.attoseconds) / 1e18
        request.timeoutInterval = max(seconds, 1)
        let lookup = ownerKey, signIn = login
        let (owned, refuses) = Self.withOwnerKey(request, gateway: gateway, login: signIn) { lookup(gateway) }
        let transport = self.transport

        let reply = await withTaskGroup(of: Response?.self) { group in
            group.addTask {
                guard let reply = try? await transport(owned, refuses),
                      let http = reply.1 as? HTTPURLResponse
                else { return nil }
                return Response(status: http.statusCode, data: reply.0)
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        return Task.isCancelled ? nil : reply
    }

    /// The body of a 2xx reply, else nil.
    private func exchange(_ path: String, method: String, body: Data?, timeout: Duration) async -> Data? {
        guard let reply = await send(path, method: method, body: body, timeout: timeout),
              (200..<300).contains(reply.status)
        else { return nil }
        return reply.data
    }

    private static let session = URLSession(configuration: .ephemeral)

    /// The transport over `session`; tests pass one whose `protocolClasses` are stubs.
    static func transport(on session: URLSession) -> Transport {
        { request, refusesRedirects in
            let delegate: (any URLSessionTaskDelegate)? = refusesRedirects ? RefuseRedirects.shared : nil
            return try await session.data(for: request, delegate: delegate)
        }
    }

    static let live: Transport = transport(on: session)

    // MARK: Owner key (ownerFetch.ts)

    /// The gateway paths that spend AI budget: the web's `PAID` pattern, written out.
    static let PAID: Set<String> = [
        "/api/drill", "/api/session", "/api/interview", "/api/plan", "/api/plan/next",
        "/api/voice", "/api/voice/transcribe", "/api/coach", "/api/coach-run/start",
        "/api/coach-run/step", "/api/docs/coach", "/api/chat-title", "/api/quality-review",
        "/api/tailor", "/api/proposals", "/api/intake-proposals", "/api/ai/connection",
        "/api/import", "/api/job-watch",
        "/coach-api/coach", "/coach-api/coach/title", "/coach-api/coach/note-cleanup",
        "/coach-api/coach/passage-summary", "/coach-api/study-playlists/generate",
        "/coach-api/live/session", "/coach-api/live/delegate",
    ]

    /// The gateway's optional Basic sign-in (`GatewayLogin`) goes on every request to the gateway's
    /// own origin, never to another host, and such a request refuses redirects so the credential
    /// can't follow one. Then `ownerFetch`: only a POST to one of the gateway's own paid paths
    /// carries the owner key, as `X-WSP-Owner`, and then refuses redirects so the key never reaches
    /// another origin. Each is read only then; none, or an unreadable or invalid one, leaves the
    /// request as it was, so ordinary access stays available. Other headers are kept.
    static func withOwnerKey(
        _ request: URLRequest,
        gateway: URL,
        login: (URL) -> String? = { GatewayLogin.authorization(for: $0) },
        key: () -> String?
    ) -> (request: URLRequest, refusesRedirects: Bool) {
        var owned = request
        var refuses = false
        if let url = request.url, GatewaySettings.sameOrigin(url, gateway), let basic = login(gateway) {
            owned.setValue(basic, forHTTPHeaderField: "Authorization")
            refuses = true
        }
        guard let url = request.url,
              GatewaySettings.sameOrigin(url, gateway),
              (request.httpMethod ?? "GET").uppercased() == "POST",
              PAID.contains(url.path(percentEncoded: true)),
              let key = key(), OwnerKey.isValid(key)
        else { return (owned, refuses) }
        owned.setValue(key, forHTTPHeaderField: "X-WSP-Owner")
        return (owned, true)
    }
}

/// Stops a request that carries the owner key from following a redirect (the web's
/// `redirect: 'error'`); the 3xx comes back as the reply, which isn't 2xx, so the call returns nil.
private final class RefuseRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    static let shared = RefuseRedirects()

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

/// Where the gateway is: an https origin (or http on this device's own loopback) saved in
/// UserDefaults `gatewayURL` from Profile › Gateway, else the live Wall Street Prep gateway the
/// website itself uses, so a fresh install reaches AI with no setup.
enum GatewaySettings {
    static let key = "gatewayURL"

    /// The live gateway, the website's own origin.
    static let DEFAULT_ADDRESS = "https://resume-builder-mbce.onrender.com"
    static let defaultOrigin: URL = origin(DEFAULT_ADDRESS)!

    /// The origin saved in Profile › Gateway, nil when the student never changed it (or reset it).
    static func savedOrigin(in defaults: UserDefaults = StoreFiles.defaults) -> URL? {
        defaults.string(forKey: key).flatMap(origin)
    }

    /// The gateway every call goes to: the saved one, else the default.
    static var baseURL: URL? { savedOrigin() ?? defaultOrigin }

    /// Hosts plain http may reach: this device itself, where nothing crosses a network.
    static let LOOPBACK: Set<String> = ["localhost", "127.0.0.1", "::1", "[::1]"]

    /// The origin `text` names (scheme, host and port, with an empty path), or nil when it isn't an
    /// https address (http only for `LOOPBACK`, so the owner key never travels in the clear) or
    /// carries credentials, a path, a query or a fragment, like the gateway's own `public_origin`
    /// check.
    static func origin(_ text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var parts = URLComponents(string: text),
              let scheme = parts.scheme?.lowercased(),
              let host = parts.host, !host.isEmpty,
              scheme == "https" || (scheme == "http" && LOOPBACK.contains(host.lowercased())),
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              parts.path.isEmpty || parts.path == "/"
        else { return nil }
        parts.scheme = scheme
        parts.path = ""
        return parts.url
    }

    /// Same scheme, host and port, with the default port filled in, as `URL.origin` compares.
    static func sameOrigin(_ a: URL, _ b: URL) -> Bool {
        func parts(_ url: URL) -> (String, String, Int)? {
            guard let scheme = url.scheme?.lowercased(), let host = url.host(percentEncoded: true)?.lowercased()
            else { return nil }
            return (scheme, host, url.port ?? (scheme == "https" ? 443 : 80))
        }
        guard let x = parts(a), let y = parts(b) else { return false }
        return x == y
    }

    /// Saves `origin` as the gateway; nil, or the default itself, resets to the default.
    static func save(_ origin: URL?, in defaults: UserDefaults = StoreFiles.defaults) {
        if let origin, origin != defaultOrigin {
            defaults.set(origin.absoluteString, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}

/// One Keychain generic-password item per service, holding one text value bound to the gateway
/// origin it was saved for, on this device only (a write replaces any other: one value at most).
struct GatewayKeychain: Sendable {
    let service: String

    /// The value saved for `origin`, or nil when there is none or the Keychain can't be read.
    func read(for origin: URL) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: origin.absoluteString,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Saves `value` for `origin`, replacing any value saved before: the saved item is updated in
    /// place, and only added when there's none, so a refused write never loses the old value. False
    /// when the Keychain refuses.
    func save(_ value: String, for origin: URL) -> Bool {
        let match: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
        ]
        var fields: [String: Any] = [
            kSecAttrAccount as String: origin.absoluteString,
            kSecValueData as String: Data(value.utf8),
        ]
        #if os(iOS)
        // The Mac's login keychain never syncs; this only matters on iPhone and iPad.
        fields[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        #endif
        let updated = SecItemUpdate(match as CFDictionary, fields as CFDictionary)
        guard updated == errSecItemNotFound else { return updated == errSecSuccess }
        return SecItemAdd(match.merging(fields) { $1 } as CFDictionary, nil) == errSecSuccess
    }

    /// Deletes the saved value. True when none is left.
    @discardableResult
    func remove() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}

/// The optional owner key (`WSP_OWNER_KEY` on the gateway), kept in the Keychain on this device
/// only and bound to the gateway it was saved for, as the web's per-origin `localStorage` is. One
/// key at most: saving replaces any other.
enum OwnerKey {
    private static let keychain = GatewayKeychain(service: "Wall Street Prep gateway owner key")

    /// A value an HTTP header can carry as is: printable ASCII with no edge spaces.
    static func isValid(_ key: String) -> Bool {
        !key.isEmpty
            && key == key.trimmingCharacters(in: .whitespaces)
            && key.unicodeScalars.allSatisfy { (0x20...0x7E).contains($0.value) }
    }

    static func read(for origin: URL) -> String? { keychain.read(for: origin) }

    static func save(_ key: String, for origin: URL) -> Bool {
        isValid(key) && keychain.save(key, for: origin)
    }

    @discardableResult
    static func remove() -> Bool { keychain.remove() }
}

/// The optional HTTP Basic sign-in for a gateway that is closed to the public (`WORKSPACE_USERNAME`
/// and `WORKSPACE_PASSWORD` on the gateway). Kept in the Keychain beside the owner key, bound to
/// the gateway it was saved for, sent as `Authorization: Basic …` to that gateway only, and never
/// shown or logged.
enum GatewayLogin {
    private static let keychain = GatewayKeychain(service: "Wall Street Prep gateway sign-in")

    /// A username can't hold ":" (Basic splits there) and neither field can hold control characters.
    static func isValid(username: String, password: String) -> Bool {
        func clean(_ text: String) -> Bool { !text.unicodeScalars.contains { $0.properties.generalCategory == .control } }
        return !username.isEmpty && !password.isEmpty && !username.contains(":") && clean(username) && clean(password)
    }

    /// The `Authorization` header value for these, as RFC 7617 writes it (UTF-8).
    static func authorization(username: String, password: String) -> String {
        "Basic " + Data("\(username):\(password)".utf8).base64EncodedString()
    }

    /// The sign-in saved for `origin`.
    static func read(for origin: URL) -> (username: String, password: String)? {
        guard let text = keychain.read(for: origin), let colon = text.firstIndex(of: ":") else { return nil }
        return (String(text[..<colon]), String(text[text.index(after: colon)...]))
    }

    /// The header for the sign-in saved for `origin`, nil when there is none.
    static func authorization(for origin: URL) -> String? {
        read(for: origin).map { authorization(username: $0.username, password: $0.password) }
    }

    static func save(username: String, password: String, for origin: URL) -> Bool {
        isValid(username: username, password: password) && keychain.save("\(username):\(password)", for: origin)
    }

    @discardableResult
    static func remove() -> Bool { keychain.remove() }
}
