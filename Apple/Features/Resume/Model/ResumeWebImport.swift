import Foundation
import WebKit

/// Moving to the native Resume Builder (Apple/FEATURES.md RB-33). The web editor, the gateway's
/// page in the app's web view (`ResumeBuilderView`), kept its library, saved jobs and Coach chats
/// in that page's local storage (state.mjs `STORAGE_KEY`, saved-jobs.mjs, coach-storage.mjs). Once,
/// when the native Resume Builder opens with its library ready, a hidden web view on the gateway's
/// origin reads them, and each goes through the app's own checks:
/// - the library through Restore backup's checks when the app's library holds only the examples
///   (versions and notes come with it); otherwise each web resume the app doesn't have is added;
/// - saved jobs and their stages when the app has none of its own;
/// - each resume's chats when the app has none for it.
/// The web view's copy is left as it was. With no gateway set, or a gateway that doesn't answer,
/// nothing is marked done and the next opening tries again.
@MainActor @Observable final class ResumeWebImport {
    static let shared = ResumeWebImport()

    static let doneKey = "wsp-resume-native-import:v1"
    /// state.mjs `STORAGE_KEY`, saved-jobs.mjs `SAVED_JOBS_KEY` and `JOB_STAGES_KEY`, and
    /// coach-storage.mjs's per-resume key.
    static let libraryKey = "ai-resume-builder:team-demo:v1"
    static let jobsKey = "wsp-resume-saved-jobs:v1"
    static let stagesKey = "wsp-resume-job-stages:v1"
    static let chatsPrefix = "wsp-resume-coach:v2:"

    /// What the import brought over, for the library's toast.
    private(set) var report: String?
    @ObservationIgnored private var running = false

    func runOnce(library: ResumeLibrary = .shared, jobs: ResumeSavedJobs = .shared, chats: ResumeChatStore = .shared,
                 defaults: UserDefaults = StoreFiles.defaults) async {
        guard !running, !defaults.bool(forKey: Self.doneKey), library.phase == .ready,
              let gateway = GatewaySettings.baseURL
        else { return }
        running = true
        defer { running = false }
        guard let stored = await Self.read(gateway) else { return }
        report = Self.bring(stored, library: library, jobs: jobs, chats: chats)
        defaults.set(true, forKey: Self.doneKey)
    }

    /// Takes the web's stored values; the toast's line, or nil when there was nothing to bring.
    static func bring(_ stored: [String: String], library: ResumeLibrary, jobs: ResumeSavedJobs, chats: ResumeChatStore) -> String? {
        var parts: [String] = []
        if let raw = stored[libraryKey], let web = JSONValue.decoded(Data(raw.utf8)),
           let resumes = web["resumes"]?.items, resumes.contains(where: { !ResumeLibrary.isExample($0) }) {
            if library.resumes.allSatisfy({ ResumeLibrary.isExample($0) }) {
                if (try? library.restore(Data(raw.utf8))) != nil {
                    parts.append("\(resumes.count) resume\(resumes.count == 1 ? "" : "s")")
                }
            } else {
                let added = resumes.filter { library.resume($0.nodeID) == nil && !ResumeLibrary.isExample($0) }
                    .filter { (try? library.add($0, activate: false)) != nil }
                if !added.isEmpty { parts.append("\(added.count) resume\(added.count == 1 ? "" : "s")") }
            }
        }
        if jobs.adopt(saved: stored[jobsKey].flatMap { JSONValue.decoded(Data($0.utf8)) },
                      stages: stored[stagesKey].flatMap { JSONValue.decoded(Data($0.utf8)) }) {
            parts.append("saved jobs")
        }
        var conversations = 0
        for (key, raw) in stored where key.hasPrefix(chatsPrefix) {
            let id = String(key.dropFirst(chatsPrefix.count))
            guard library.resume(id) != nil, chats.archive(id) == nil, let archive = JSONValue.decoded(Data(raw.utf8)) else { continue }
            chats.save(id, archive)
            conversations += 1
        }
        if conversations > 0 { parts.append("Coach chats") }
        guard !parts.isEmpty else { return nil }
        return "Brought over \(parts.formatted(.list(type: .and))) from the web editor."
    }

    /// The web page's stored values, read in a hidden web view on the gateway's origin; nil when
    /// the gateway doesn't answer.
    private static func read(_ gateway: URL) async -> [String: String]? {
        guard let url = URL(string: "\(gateway.absoluteString)/healthz") else { return nil }
        let configuration = WKWebViewConfiguration()
        // The editor's own persistent store, where its local storage lives.
        configuration.websiteDataStore = .default()
        let view = WKWebView(frame: .zero, configuration: configuration)
        let loader = Loader()
        view.navigationDelegate = loader
        guard await loader.load(URLRequest(url: url, timeoutInterval: 15), in: view) else { return nil }
        let keys = [libraryKey, jobsKey, stagesKey].map { "\"\($0)\"" }.joined(separator: ",")
        let script = """
        const wanted = new Set([\(keys)]);
        const out = {};
        for (let index = 0; index < localStorage.length; index++) {
          const key = localStorage.key(index);
          if (wanted.has(key) || key.startsWith("\(chatsPrefix)")) out[key] = localStorage.getItem(key);
        }
        return JSON.stringify(out);
        """
        let text: String? = await withCheckedContinuation { continuation in
            view.callAsyncJavaScript(script, arguments: [:], in: nil, in: .defaultClient) { result in
                continuation.resume(returning: (try? result.get()) as? String)
            }
        }
        guard let text, let fields = JSONValue.decoded(Data(text.utf8))?.fields else { return nil }
        return fields.compactMapValues(\.textValue)
    }

    /// Waits for the hidden page to load.
    @MainActor private final class Loader: NSObject, WKNavigationDelegate {
        private var continuation: CheckedContinuation<Bool, Never>?

        func load(_ request: URLRequest, in view: WKWebView) async -> Bool {
            await withCheckedContinuation { continuation in
                self.continuation = continuation
                view.load(request)
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finish(true) }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { finish(false) }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
            finish(false)
        }

        private func finish(_ loaded: Bool) {
            continuation?.resume(returning: loaded)
            continuation = nil
        }
    }
}
