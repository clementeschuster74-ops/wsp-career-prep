import Foundation

/// The Resume engine's routes through the gateway (resume-builder/app/app.js `api`, and the
/// `fetch` calls for bootstrap and downloads). Imports, the page render, PDF and DOCX files, review
/// checks, job tools and AI are the engine's (runtime/resume/server.py), as on the web; the app
/// simulates none of them. Unlike `APIClient`, which answers nil for any failure so callers run an
/// offline path, these calls return the engine's own error message, because the web shows it
/// (a page that overflows, a resume the engine rejects, AI that is off). The owner key rides on
/// the paid routes exactly as `APIClient.withOwnerKey` decides.
struct ResumeGateway: Sendable {
    /// A reply: the engine's JSON, a file (PDF or DOCX bytes), or the message to show.
    enum Reply: Sendable {
        case json(JSONValue)
        case file(Data)
        case failed(ResumeError)

        /// The JSON reply, nil for a file or a failure.
        var value: JSONValue? {
            if case .json(let value) = self { value } else { nil }
        }
    }

    typealias Transport = @Sendable (_ request: URLRequest, _ refusesRedirects: Bool) async throws -> (Data, URLResponse)

    static let live = ResumeGateway()

    var base: @Sendable () -> URL? = { GatewaySettings.baseURL }
    var ownerKey: @Sendable (URL) -> String? = { OwnerKey.read(for: $0) }
    var login: @Sendable (URL) -> String? = { GatewayLogin.authorization(for: $0) }
    var transport: Transport = APIClient.live

    /// The web's text for a reply it can't read, and for a gateway it can't reach.
    static let unreadable = ResumeError("UNREADABLE_RESPONSE", "The local server returned an unreadable response.")
    static let unreachable = ResumeError("UNREACHABLE", "The server did not respond.")
    /// `AI_OFF`, app.js:138.
    static let aiOff = "AI is off on this workspace."

    // MARK: Routes

    /// `/api/bootstrap` (retried once on 502, 503 or 504, as the web does): limits, the example
    /// library, the blank and canonical resumes, the page template, fonts, and the AI and voice
    /// status.
    func bootstrap() async -> Reply {
        let first = await send("/api/bootstrap", method: "GET", body: nil, timeout: .seconds(20))
        if case .failed(let error) = first, ["502", "503", "504"].contains(error.code) {
            return await send("/api/bootstrap", method: "GET", body: nil, timeout: .seconds(20))
        }
        return first
    }

    /// The editor's design.json (presentation.mjs `DESIGN_FIELDS`): every Design setting's label,
    /// group, default, range or options.
    func designFields() async -> Reply {
        await send("/resume-builder/design.json", method: "GET", body: nil, timeout: .seconds(20))
    }

    /// POSTs `body` to an engine route that answers JSON.
    func post(_ path: String, _ body: JSONValue, timeout: Duration = .seconds(60)) async -> Reply {
        guard let data = body.encoded() else { return .failed(ResumeError("INVALID_REQUEST", "Request body is not valid JSON.")) }
        return await send(path, method: "POST", body: data, timeout: timeout)
    }

    /// POSTs `body` to a route that answers a file (`/api/pdf`, `/api/docx`); its bytes come back as
    /// `.file`.
    func file(_ path: String, _ body: JSONValue, timeout: Duration = .seconds(60)) async -> Reply {
        guard let data = body.encoded() else { return .failed(ResumeError("INVALID_REQUEST", "Request body is not valid JSON.")) }
        return await send(path, method: "POST", body: data, timeout: timeout, expectsFile: true)
    }

    // MARK: Transport

    private func send(
        _ path: String,
        method: String,
        body: Data?,
        timeout: Duration,
        expectsFile: Bool = false
    ) async -> Reply {
        guard let gateway = base(), let url = URL(string: path, relativeTo: gateway)?.absoluteURL else {
            return .failed(Self.unreachable)
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let seconds = Double(timeout.components.seconds) + Double(timeout.components.attoseconds) / 1e18
        request.timeoutInterval = max(seconds, 1)
        let lookup = ownerKey, signIn = login
        let (owned, refuses) = APIClient.withOwnerKey(request, gateway: gateway, login: signIn) { lookup(gateway) }
        let transport = self.transport

        let reply: (Data, HTTPURLResponse)? = await withTaskGroup(of: (Data, HTTPURLResponse)?.self) { group in
            group.addTask {
                guard let result = try? await transport(owned, refuses),
                      let http = result.1 as? HTTPURLResponse
                else { return nil }
                return (result.0, http)
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        guard !Task.isCancelled else { return .failed(ResumeError("CANCELLED", "Cancelled.")) }
        guard let reply else { return .failed(Self.unreachable) }
        let (data, http) = reply
        if (200..<300).contains(http.statusCode) {
            if expectsFile { return data.isEmpty ? .failed(Self.unreadable) : .file(data) }
            return JSONValue.decoded(data).map { Reply.json($0) } ?? .failed(Self.unreadable)
        }
        return .failed(Self.error(status: http.statusCode, data))
    }

    /// The engine's `{"error": {"code", "message"}}` as the web words it.
    static func error(status: Int, _ data: Data) -> ResumeError {
        guard let error = JSONValue.decoded(data)?["error"] else {
            return ResumeError(String(status), [502, 503, 504].contains(status) ? unreachable.message : "Request failed.")
        }
        let code = error["code"]?.textValue ?? "REQUEST_FAILED"
        if code == "AI_NOT_CONFIGURED" { return ResumeError(code, "\(aiOff) Editing, review checks and downloads still work.") }
        return ResumeError(code, error["message"]?.textValue ?? "Request failed.")
    }
}
