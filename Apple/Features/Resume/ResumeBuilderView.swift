import SwiftUI
import WebKit

// src/components/resume/ResumeBuilder.tsx (FEATURES RB-02 to RB-11): Resume Builder and Networking,
// the gateway's editor in a first-party web view, or the web's opening and recovery states.
//
// iPhone layout (compared with the web at 375 px): the web's 52 px top bar and menu become the
// system navigation bar of the More tab's stack, titled "Resume Builder" or "Networking", because
// both pages are rows under More (contract section 4). Below it nothing moves: the state is the
// web's full-width centered card (icon, title, copy, Reconnect, the recovery link) on the page
// background, scrolling instead of clipping at AX5; once the gateway's editor opens it fills the
// whole screen under the navigation bar, as the web's iframe fills the workspace. iPad and Mac
// show the same card and editor in the workspace beside the sidebar, as Laptop L does, with no
// navigation bar on iPad (Laptop L has no top bar; the title stays for VoiceOver and history).
//
// Native differences, each because the native app is not a page that can frame the editor:
// - The web's "origin" is the page's own; here it is the gateway (`GatewaySettings.baseURL`).
//   "Local" is no address or a loopback host, "hosted" an https gateway elsewhere (the web's
//   `https:` page). With no address there is nothing to open, so the state shows at once and has
//   no link (the web's file mode, RB-08, has no native counterpart).
// - Before loading the editor, Reconnect re-probes the gateway (`GET /healthz`); the whole opening
//   (probe and editor) keeps the web's 15 s limit (RB-05).
// - The editor is a top-level web view, not a child frame, so its `parent` is itself and its
//   postMessage bridge (embedded.mjs) neither sends nor accepts anything. The ready handshake
//   (RB-04) is read from the page instead, in an isolated script world that only observes: the
//   page is ours (same origin as the gateway), it loaded embedded.mjs (the web's `loadedModule`),
//   and its startup finished (`#app-shell` no longer inert, the editor's own ready signal) or
//   failed (`#startup-recovery` shown, its `wsp-resume-failed`). Nothing is injected into the page.

/// The Resume Builder and Networking destinations: one view, `.resume` or `.networking`.
struct ResumeBuilderView: View {
    enum Kind: String, CaseIterable, Sendable {
        case resume, networking

        /// "Resume Builder" / "Networking" (`Page.label`).
        var title: String { page.label }

        var page: Page {
            switch self {
            case .resume: .resume
            case .networking: .networking
            }
        }

        /// The local workspace's route for this page.
        var workspaceHash: String {
            switch self {
            case .resume: "resume-builder"
            case .networking: "networking"
            }
        }
    }

    let view: Kind

    @State private var model = ResumeBuilderModel()
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL
    @Environment(\.isRegularWidth) private var isRegularWidth
    /// Lucide FileText `size-8`, scaling with Dynamic Type.
    @ScaledMetric(relativeTo: .title) private var stateIcon: CGFloat = 26
    /// RefreshCw `size={16}`.
    @ScaledMetric(relativeTo: .body) private var reconnectIcon: CGFloat = 16

    var body: some View {
        ZStack {
            // Mounted under the opening card, as the web's iframe is under its overlay.
            if let url = model.editorURL, let gateway = model.gateway {
                EditorWebView(url: url, gateway: gateway, attempt: model.attempt, model: model, openURL: openURL)
                    .id(model.attempt)
            }
            if model.status != .ready {
                stateCard
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.page)
        .task(id: model.attempt) {
            // The opening theme rides in the URL so the editor paints in it (RB-09).
            await model.open(theme: colorScheme == .dark ? "dark" : "light")
        }
        .onChange(of: model.status) { _, status in
            // The web's role="status": say what the card now says.
            if status != .ready { AccessibilityNotification.Announcement(heading).post() }
        }
        .navigationTitle(view.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(isRegularWidth ? .hidden : .automatic, for: .navigationBar)
        #endif
    }

    // MARK: The opening and recovery card (ResumeBuilder.tsx:140-200)

    private var heading: String {
        ResumeBuilderModel.heading(model.status, title: view.title, hosted: model.hosted)
    }

    /// Centered when it fits, scrolling when it doesn't (AX5).
    private var stateCard: some View {
        ViewThatFits(in: .vertical) {
            stateContent.frame(maxWidth: .infinity, maxHeight: .infinity)
            ScrollView { stateContent.frame(maxWidth: .infinity) }
        }
        .background(.page)
    }

    private var stateContent: some View {
        VStack(spacing: 16) {
            // Lucide FileText, size-8, Muted.
            Image(systemName: "doc.text")
                .font(.system(size: stateIcon, weight: .regular))
                .foregroundStyle(.muted)
                .frame(minWidth: 32, minHeight: 32)
                .accessibilityHidden(true)
            // The workspace's page title: 28 pt semibold, -0.035 em (index.css `.app-workspace h1`).
            Text(heading)
                .textStyle(.headline)
                .foregroundStyle(.ink)
                .accessibilityAddTraits(.isHeader)
            if model.status == .unavailable {
                Text(ResumeBuilderModel.message(hosted: model.hosted))
                    .font(Self.small(.regular))
                    .lineSpacing(7)
                    .foregroundStyle(.muted)
                    .frame(maxWidth: 448)
                // primaryButton with the call site's `min-h-11 gap-2 px-4 text-sm`: 44 pt tall on
                // every platform (the pill's own Mac height is 36), 16 pt in, 8 pt gap, 14 pt.
                Button {
                    model.reconnect()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: reconnectIcon))
                            .accessibilityHidden(true)
                        Text("Reconnect").font(Self.small(.medium))
                    }
                    .padding(.horizontal, 2)
                    .frame(minHeight: 32)
                }
                .buttonStyle(.primary)
                if let link = ResumeBuilderModel.recovery(gateway: model.gateway, kind: view) {
                    recoveryLink(link.label, link.url)
                }
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 40)
        .padding(.vertical, 24)
        .accessibilityElement(children: .contain)
    }

    /// The web's `text-sm` (14 px; no TextStyle has it), scaling with Dynamic Type.
    private static func small(_ weight: TextStyle.Weight) -> Font {
        .custom(weight.postScriptName, size: 14, relativeTo: .body)
    }

    /// The web's underlined text link, 44 pt tall, opened in the default browser.
    private func recoveryLink(_ label: String, _ url: URL) -> some View {
        Button {
            openURL(url)
        } label: {
            Text(label)
                .underline()
                .font(Self.small(.regular))
                .foregroundStyle(.ink)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isLink)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
    }
}

// MARK: - Model

/// What the page shows: opening, the editor, or recovery; and which opening attempt is current
/// (the web's `attempt`, which remounts the frame).
@MainActor @Observable final class ResumeBuilderModel {
    enum Status: Equatable, Sendable {
        case loading, ready, unavailable
    }

    /// What the loaded page reported: its startup finished, failed, or it isn't the editor.
    enum Outcome: String, Sendable {
        case ready, failed, missing
    }

    private(set) var status: Status
    private(set) var attempt = 0
    /// The gateway this attempt opens; nil when no address is set.
    private(set) var gateway: URL?
    /// The editor's address once the gateway answered; the web view mounts with it.
    private(set) var editorURL: URL?

    private let base: @Sendable () -> URL?
    private let client: APIClient
    private let limit: Duration

    /// `limit` is the web's 15 s for the whole opening.
    init(
        base: @escaping @Sendable () -> URL? = { GatewaySettings.baseURL },
        client: APIClient = .shared,
        limit: Duration = .seconds(15)
    ) {
        self.base = base
        self.client = client
        self.limit = limit
        let gateway = base()
        self.gateway = gateway
        status = gateway == nil ? .unavailable : .loading
    }

    var hosted: Bool { Self.isHosted(gateway) }

    /// One opening attempt: probe the gateway, mount the editor, and give up when it hasn't
    /// finished starting within the limit. Runs in the view's `.task(id: attempt)`.
    func open(theme: String) async {
        guard status == .loading else { return }
        let attempt = self.attempt
        let deadline = ContinuousClock.now + limit
        if editorURL == nil {
            gateway = base()
            guard let gateway = self.gateway else {
                status = .unavailable
                return
            }
            let health: GatewayHealth? = await client.get("/healthz", timeout: limit)
            guard !Task.isCancelled, attempt == self.attempt, status == .loading else { return }
            guard health?.ok == true else {
                status = .unavailable
                return
            }
            editorURL = Self.editorURL(gateway, theme: theme)
        }
        try? await Task.sleep(until: deadline, clock: .continuous)
        guard !Task.isCancelled, attempt == self.attempt, status == .loading else { return }
        status = .unavailable
    }

    /// Reconnect: opens again from the start, remounting the editor.
    func reconnect() {
        status = .loading
        editorURL = nil
        attempt += 1
    }

    /// The loaded page's report; one from an earlier attempt is ignored. A finished startup shows
    /// the editor even after the limit passed, as the web's late ready message does.
    func editorLoaded(_ outcome: Outcome, attempt: Int) {
        guard attempt == self.attempt else { return }
        switch outcome {
        case .ready: status = .ready
        case .failed: status = .unavailable
        case .missing: if status == .loading { status = .unavailable }
        }
    }

    /// The editor's page couldn't load, or its web content stopped.
    func editorFailed(attempt: Int) {
        guard attempt == self.attempt else { return }
        status = .unavailable
    }

    // MARK: Web logic and copy

    /// An https gateway somewhere other than this device: the web's hosted (`https:`) page.
    nonisolated static func isHosted(_ gateway: URL?) -> Bool {
        guard let host = gateway?.host()?.lowercased() else { return false }
        return !GatewaySettings.LOOPBACK.contains(host)
    }

    /// `${origin}/resume-builder/?theme=light|dark`.
    nonisolated static func editorURL(_ gateway: URL, theme: String) -> URL? {
        URL(string: "\(gateway.absoluteString)/resume-builder/?theme=\(theme)")
    }

    nonisolated static func heading(_ status: Status, title: String, hosted: Bool) -> String {
        if status == .loading { return "Opening \(title)…" }
        return hosted ? "\(title) couldn’t finish opening" : "\(title) is not connected"
    }

    nonisolated static func message(hosted: Bool) -> String {
        hosted
            ? "The editor did not finish opening. Retry, or open it directly. Your saved work is unchanged."
            : "Open “Start WSP Workspace.command” in the interview folder, then reconnect. Your saved resumes remain on this computer."
    }

    /// The recovery link: the editor itself when hosted, the full local workspace on this page
    /// otherwise; none without a gateway address.
    nonisolated static func recovery(gateway: URL?, kind: ResumeBuilderView.Kind) -> (label: String, url: URL)? {
        guard let gateway else { return nil }
        if isHosted(gateway) {
            return URL(string: "\(gateway.absoluteString)/resume-builder/").map { (label: "Open editor directly", url: $0) }
        }
        return URL(string: "\(gateway.absoluteString)/WSP%20Interview%20Prep.html#/\(kind.workspaceHash)")
            .map { (label: "Open the full local workspace", url: $0) }
    }

    /// The page's report, trusted only from the gateway's own origin (RB-04).
    nonisolated static func outcome(page: URL?, gateway: URL, reported: String?) -> Outcome {
        guard let page, GatewaySettings.sameOrigin(page, gateway) else { return .missing }
        return reported.flatMap(Outcome.init(rawValue:)) ?? .missing
    }

    /// Run in an isolated script world after the page loads; it only reads the DOM. Resolves with
    /// "ready" once the editor's startup finishes, "failed" when its recovery shows, and "missing"
    /// when the page isn't the editor (no embedded.mjs: an error page).
    nonisolated static let startupScript = """
        const shell = document.getElementById('app-shell')
        const recovery = document.getElementById('startup-recovery')
        if (!shell || !document.querySelector('script[src="embedded.mjs"]')) return 'missing'
        return await new Promise((resolve) => {
          const check = () => {
            if (recovery && !recovery.hidden) resolve('failed')
            else if (!shell.inert) resolve('ready')
          }
          const observer = new MutationObserver(check)
          observer.observe(shell, { attributes: true, attributeFilter: ['inert'] })
          if (recovery) observer.observe(recovery, { attributes: true, attributeFilter: ['hidden'] })
          check()
        })
        """
}

/// The gateway's `/healthz` reply (resume-builder/server.py); only `ok` matters.
private struct GatewayHealth: Decodable, Sendable {
    let ok: Bool
}

// MARK: - The editor's web view

/// The gateway's editor filling the workspace, as the web's iframe does.
@MainActor private struct EditorWebView {
    let url: URL
    let gateway: URL
    let attempt: Int
    let model: ResumeBuilderModel
    let openURL: OpenURLAction

    func makeCoordinator() -> Coordinator {
        Coordinator(gateway: gateway, attempt: attempt, model: model, openURL: openURL)
    }

    fileprivate func makeWebView(_ coordinator: Coordinator) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // The persistent store, so the editor's saved resumes survive a relaunch as the browser's do.
        configuration.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = coordinator
        webView.load(URLRequest(url: url))
        return webView
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        let gateway: URL
        let attempt: Int
        let model: ResumeBuilderModel
        let openURL: OpenURLAction

        init(gateway: URL, attempt: Int, model: ResumeBuilderModel, openURL: OpenURLAction) {
            self.gateway = gateway
            self.attempt = attempt
            self.model = model
            self.openURL = openURL
        }

        /// The web view stays on the gateway, as the iframe stays in its frame: a link to anywhere
        /// else opens in the default browser.
        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            // Frames inside the editor and its own about:, blob: and data: pages stay as they are.
            guard let url = navigationAction.request.url, navigationAction.targetFrame?.isMainFrame != false,
                  !["about", "blob", "data"].contains(url.scheme ?? ""),
                  !GatewaySettings.sameOrigin(url, gateway)
            else { return .allow }
            if ["https", "http", "mailto"].contains(url.scheme ?? "") { openURL(url) }
            return .cancel
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            let page = webView.url
            webView.callAsyncJavaScript(
                ResumeBuilderModel.startupScript, arguments: [:], in: nil, in: .defaultClient
            ) { [weak self] result in
                let reported = (try? result.get()) as? String
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.model.editorLoaded(
                        ResumeBuilderModel.outcome(page: page, gateway: self.gateway, reported: reported),
                        attempt: self.attempt
                    )
                }
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            failed(error)
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: any Error
        ) {
            failed(error)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            model.editorFailed(attempt: attempt)
        }

        /// A cancelled load (another one replaced it) isn't a failure.
        private func failed(_ error: any Error) {
            if (error as NSError).code == NSURLErrorCancelled { return }
            model.editorFailed(attempt: attempt)
        }
    }
}

#if os(iOS)
extension EditorWebView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView { makeWebView(context.coordinator) }
    func updateUIView(_ webView: WKWebView, context: Context) {}
}
#else
extension EditorWebView: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView { makeWebView(context.coordinator) }
    func updateNSView(_ webView: WKWebView, context: Context) {}
}
#endif

#Preview("Resume Builder") {
    ResumeBuilderView(view: .resume)
}

#Preview("Networking") {
    ResumeBuilderView(view: .networking)
}
