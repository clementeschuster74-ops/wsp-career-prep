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
/// The web view's copy is left as it was. Resumes that can't come over (one that breaks the rules,
/// a full library, a complete Docs document) are named in the toast with the reason. With no
/// gateway set, a gateway that doesn't answer, or resumes left behind, nothing is marked done and
/// the next opening tries again. The web's older `wsp-resume-coach:v1:` chats aren't read.
@MainActor @Observable final class ResumeWebImport {
    static let shared = ResumeWebImport()

    static let doneKey = "wsp-resume-native-import:v1"
    /// state.mjs `STORAGE_KEY`, saved-jobs.mjs `SAVED_JOBS_KEY` and `JOB_STAGES_KEY`, and
    /// coach-storage.mjs's per-resume key.
    static let libraryKey = "ai-resume-builder:team-demo:v1"
    static let jobsKey = "wsp-resume-saved-jobs:v1"
    static let stagesKey = "wsp-resume-job-stages:v1"
    static let chatsPrefix = "wsp-resume-coach:v2:"

    /// The web's resumes that couldn't come over, by id, already shown in a toast.
    static let failedKey = "wsp-resume-native-import:failed"

    /// What the import brought over, for the library's toast, which clears it once shown.
    var report: String?
    @ObservationIgnored private var running = false

    /// What one pass brought over (the toast's items) and the web's resumes that couldn't come
    /// over, by id, with the reason.
    struct Outcome: Equatable {
        var brought: [String] = []
        var failures: [String: String] = [:]
    }

    /// A resume kept as a complete Docs document can't open here yet (RB-32 Edit document).
    static let documentReason = "Complete Docs documents open only in the web editor for now."

    /// Runs until a pass brings everything over. A pass that leaves resumes behind says so and
    /// tries again at the next opening (what came over is skipped); once the only ones left are
    /// those it has already reported, it stops.
    func runOnce(library: ResumeLibrary = .shared, jobs: ResumeSavedJobs = .shared, chats: ResumeChatStore = .shared,
                 defaults: UserDefaults = StoreFiles.defaults) async {
        guard !running, !defaults.bool(forKey: Self.doneKey), library.phase == .ready,
              let gateway = GatewaySettings.baseURL
        else { return }
        running = true
        defer { running = false }
        guard let stored = await Self.read(gateway) else { return }
        let outcome = Self.bring(stored, library: library, jobs: jobs, chats: chats)
        let reported = Set(defaults.stringArray(forKey: Self.failedKey) ?? [])
        let unreported = outcome.failures.filter { !reported.contains($0.key) }
        report = Self.message(brought: outcome.brought, failures: unreported)
        if outcome.failures.isEmpty || (unreported.isEmpty && outcome.brought.isEmpty) {
            defaults.set(true, forKey: Self.doneKey)
        }
        defaults.set(Array(reported.union(outcome.failures.keys)), forKey: Self.failedKey)
    }

    /// Takes the web's stored values into the app's library, saved jobs and chats.
    static func bring(_ stored: [String: String], library: ResumeLibrary, jobs: ResumeSavedJobs, chats: ResumeChatStore) -> Outcome {
        var outcome = Outcome()
        if let raw = stored[libraryKey], let web = JSONValue.decoded(Data(raw.utf8)), let resumes = web["resumes"]?.items {
            let theirs = resumes.filter { !ResumeLibrary.isExample($0) }
            let documents = theirs.filter { $0["documentRef"] != nil }
            for resume in documents where library.resume(resume.nodeID) == nil {
                outcome.failures[resume.nodeID] = documentReason
            }
            // The whole library, versions and notes with it, when the app holds only the examples;
            // otherwise, or when that fails, each resume the app doesn't have, so one that breaks
            // the rules doesn't hold back the rest.
            if !theirs.isEmpty, documents.isEmpty, library.resumes.allSatisfy({ ResumeLibrary.isExample($0) }),
               (try? library.restore(Data(raw.utf8))) != nil {
                outcome.brought.append(plural(theirs.count))
            } else {
                var added = 0
                for resume in theirs where resume["documentRef"] == nil && library.resume(resume.nodeID) == nil {
                    do {
                        try library.add(resume, activate: false)
                        added += 1
                    } catch {
                        outcome.failures[resume.nodeID] = error.localizedDescription
                    }
                }
                if added > 0 { outcome.brought.append(plural(added)) }
            }
        }
        if jobs.adopt(saved: stored[jobsKey].flatMap { JSONValue.decoded(Data($0.utf8)) },
                      stages: stored[stagesKey].flatMap { JSONValue.decoded(Data($0.utf8)) }) {
            outcome.brought.append("saved jobs")
        }
        var conversations = 0
        for (key, raw) in stored where key.hasPrefix(chatsPrefix) {
            let id = String(key.dropFirst(chatsPrefix.count))
            guard library.resume(id) != nil, chats.archive(id) == nil, let archive = JSONValue.decoded(Data(raw.utf8)) else { continue }
            chats.save(id, archive)
            conversations += 1
        }
        if conversations > 0 { outcome.brought.append("Coach chats") }
        return outcome
    }

    /// The toast: what came over, then each reason resumes were left behind; nil when neither.
    static func message(brought: [String], failures: [String: String]) -> String? {
        var lines: [String] = []
        if !brought.isEmpty { lines.append("Brought over \(brought.formatted(.list(type: .and))) from the web editor.") }
        let reasons = Dictionary(grouping: failures.values) { $0 }
        for reason in reasons.keys.sorted() {
            let text = reason.hasSuffix(".") ? reason : "\(reason)."
            lines.append("\(plural(reasons[reason]?.count ?? 0)) couldn't come over: \(text)")
        }
        return lines.isEmpty ? nil : lines.joined(separator: " ")
    }

    private static func plural(_ resumes: Int) -> String { "\(resumes) resume\(resumes == 1 ? "" : "s")" }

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
