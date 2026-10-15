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
    private let transport: Transport

    init(
        base: @escaping @Sendable () -> URL? = { GatewaySettings.baseURL },
        ownerKey: @escaping @Sendable (URL) -> String? = { OwnerKey.read(for: $0) },
        transport: @escaping Transport = APIClient.live
    ) {
        self.base = base
        self.ownerKey = ownerKey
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

    private func exchange(_ path: String, method: String, body: Data?, timeout: Duration) async -> Data? {
        guard !Task.isCancelled,
              let gateway = base(),
              let url = URL(string: path, relativeTo: gateway)?.absoluteURL
        else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        // URLSession's own idle timeout must not cut a slow reply (the 80 s plan) short.
        let seconds = Double(timeout.components.seconds) + Double(timeout.components.attoseconds) / 1e18
        request.timeoutInterval = max(seconds, 1)
        let lookup = ownerKey
        let (owned, refuses) = Self.withOwnerKey(request, gateway: gateway) { lookup(gateway) }
        let transport = self.transport

        let data = await withTaskGroup(of: Data?.self) { group in
            group.addTask {
                guard let reply = try? await transport(owned, refuses),
                      let http = reply.1 as? HTTPURLResponse,
                      (200..<300).contains(http.statusCode)
                else { return nil }
                return reply.0
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        return Task.isCancelled ? nil : data
    }

    private static let session = URLSession(configuration: .ephemeral)

    static let live: Transport = { request, refusesRedirects in
        let delegate: (any URLSessionTaskDelegate)? = refusesRedirects ? RefuseRedirects.shared : nil
        return try await APIClient.session.data(for: request, delegate: delegate)
    }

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

    /// `ownerFetch`: only a POST to one of the gateway's own paid paths carries the owner key, as
    /// `X-WSP-Owner`, and then refuses redirects so the key never reaches another origin. The key is
    /// read only then; no key, or an unreadable or invalid one, leaves the request as it was, so
    /// ordinary access stays available. Other headers are kept.
    static func withOwnerKey(
        _ request: URLRequest,
        gateway: URL,
        key: () -> String?
    ) -> (request: URLRequest, refusesRedirects: Bool) {
        guard let url = request.url,
              GatewaySettings.sameOrigin(url, gateway),
              (request.httpMethod ?? "GET").uppercased() == "POST",
              PAID.contains(url.path(percentEncoded: true)),
              let key = key(), OwnerKey.isValid(key)
        else { return (request, false) }
        var owned = request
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
/// UserDefaults `gatewayURL` from More › Gateway. No address means every call returns nil at once.
enum GatewaySettings {
    static let key = "gatewayURL"

    static var baseURL: URL? {
        UserDefaults.standard.string(forKey: key).flatMap(origin)
    }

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

    static func save(_ origin: URL?) {
        if let origin {
            UserDefaults.standard.set(origin.absoluteString, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}

/// The optional owner key (`WSP_OWNER_KEY` on the gateway), kept in the Keychain on this device
/// only and bound to the gateway it was saved for, as the web's per-origin `localStorage` is. One
/// key at most: saving replaces any other.
enum OwnerKey {
    private static let service = "Wall Street Prep gateway owner key"

    /// A value an HTTP header can carry as is: printable ASCII with no edge spaces.
    static func isValid(_ key: String) -> Bool {
        !key.isEmpty
            && key == key.trimmingCharacters(in: .whitespaces)
            && key.unicodeScalars.allSatisfy { (0x20...0x7E).contains($0.value) }
    }

    /// The key saved for `origin`, or nil when there is none or the Keychain can't be read.
    static func read(for origin: URL) -> String? {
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

    /// Saves `key` for `origin`, replacing any key saved before: the saved item is updated in
    /// place, and only added when there's none, so a refused write never loses the old key. False
    /// when the Keychain refuses.
    static func save(_ key: String, for origin: URL) -> Bool {
        guard isValid(key) else { return false }
        let match: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
        ]
        var fields: [String: Any] = [
            kSecAttrAccount as String: origin.absoluteString,
            kSecValueData as String: Data(key.utf8),
        ]
        #if os(iOS)
        // The Mac's login keychain never syncs; this only matters on iPhone and iPad.
        fields[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        #endif
        let updated = SecItemUpdate(match as CFDictionary, fields as CFDictionary)
        guard updated == errSecItemNotFound else { return updated == errSecSuccess }
        return SecItemAdd(match.merging(fields) { $1 } as CFDictionary, nil) == errSecSuccess
    }

    /// Deletes the saved key. True when none is left.
    @discardableResult
    static func remove() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
