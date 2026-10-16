import SwiftUI
import WebKit

// src/components/resume/ResumeBuilder.tsx (FEATURES RB-02 to RB-09, RB-11): Resume Builder and
// Networking, the gateway's editor in a first-party web view, or the web's opening and recovery
// states. The native Resume Builder (`NativeResumeBuilder`, FEATURES RB-15 on) is built but not
// routed yet: Resume Builder moves to it once it has the web editor's features and imports the
// library the web view holds, so no resume seems to vanish. A DEBUG build launched with
// `-NativeResumeBuilder` routes it natively, for checking the screens on the Mac; Release builds
// don't have the switch.
//
// One editor per window (App.tsx:220-224, `resumeVisited || resumeActive`): `ResumeEditor`, which
// RootView owns as `@State` and injects with `.environment`, holds the opening state, the single
// web view (made on the first connected load and kept across destination switches and pops off the
// iPhone More stack), its navigation delegate, the request id sequence and the editor's current
// view. Both destinations show that one editor: the destination on screen hosts the web view, and
// moving between Resume Builder and Networking asks the editor to switch views instead of opening a
// second one, so nothing is lost mid-edit and two editors never write the same store. Reconnect
// makes a fresh web view, as the web keys its iframe by attempt.
//
// iPhone layout (compared with the web at 375 px): the web's 52 px top bar and menu become the
// system navigation bar of the Explore tab's stack, titled "Resume Builder" or "Networking", because
// both pages are rows under Explore (contract section 4). Below it the recovery state is the app's
// one not-connected page (`NotConnectedState`, the Coach's too) filled with the web's icon, heading,
// copy, Reconnect and the recovery link, and while the editor opens the same layout with the
// heading alone, centered in the space on the page background and scrolling instead of clipping at
// AX5; once the gateway's editor opens it fills the whole screen
// under the navigation bar, as the web's iframe fills the workspace. iPad and Mac show the same
// state, centered in the workspace beside the sidebar where the web's overlay sits, and the same
// editor, as Laptop L does, under the destination's system navigation bar titled "Resume Builder"
// or "Networking" (the Mac's window title). Laptop L has no top bar; the bar used to be hidden at
// regular width to match it, and now always shows, because Apple's guidelines keep the system bar
// and its title on every sidebar destination (native spec chrome rule 3, "Back works everywhere").
// The page draws no heading of its own, so there is nothing to delete beside the bar.
//
// Native touches: the opening and recovery state uses the system's `ContentUnavailableView`
// layout (senior review finding 10), the web's copy and buttons unchanged; VoiceOver reads the
// heading as a header, then the message, Reconnect and the link (the system `Link`, opened in the
// browser). The system navigation bar shows
// on every width: on iPhone its back button (and edge swipe) returns to More, on iPad and Mac it
// carries the page's inline title.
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
//   failed (`#startup-recovery` shown, its `wsp-resume-failed`).
// - What embedded.mjs would do with the frame's messages is done with the same window events, in
//   the page world, after the editor is ready, with no injected script: the view switch
//   (`wsp-resume-navigate` {view, requestId}, answered by navigation.mjs's `wsp-resume-view`;
//   stale replies ignored, a refused switch followed, RB-11), leaving both pages
//   (`wsp-workspace-inactive`, so the editor's voice stops) and theme changes
//   (`dataset.wspTheme`, RB-09; the opening theme rides in the URL).
//
// Not built yet: RB-10 (the interview date; the editor's app.js:5100-5104 posts it only to a
// workspace parent, which a top-level web view doesn't have), the microphone permission, downloads,
// same-origin `target=_blank` links (needs a WKUIDelegate) and view changes made inside the editor
// itself (embedded.mjs posts those only to a parent).

/// The Resume Builder and Networking destinations: one view, `.resume` or `.networking`, both
/// showing the window's one `ResumeEditor`.
struct ResumeBuilderView: View {
    /// The editor's views, with navigation.mjs's names as raw values.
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

    @Environment(ResumeEditor.self) private var editor
    @Environment(Router.self) private var router
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL
    @Environment(\.isRegularWidth) private var isRegularWidth
    /// On screen in its stack; with `router.page` it says whether this page is the one showing
    /// (iPad and Mac keep a visited page alive while hidden).
    @State private var appeared = false

    /// Explicit, because the private state above would make the memberwise init file-private and
    /// the shell builds this view from AppShell.swift.
    init(view: Kind) {
        self.view = view
    }

    private var active: Bool { appeared && router.page == view.page }
    private var theme: ResumeEditor.Theme { colorScheme == .dark ? .dark : .light }

    var body: some View {
        #if DEBUG
        if view == .resume, NativeResumeBuilder.launchedNatively {
            NativeResumeBuilder()
        } else {
            webEditor
        }
        #else
        webEditor
        #endif
    }

    private var webEditor: some View {
        ZStack {
            // Mounted under the opening card, as the web's iframe is under its overlay; only the
            // page showing hosts the one web view.
            if editor.shown == view, editor.editorURL != nil {
                EditorHost(editor: editor, openURL: openURL)
                    .id(editor.attempt)
            }
            if editor.status != .ready {
                stateCard
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.page)
        .onAppear { appeared = true }
        .onDisappear { appeared = false }
        .onChange(of: active, initial: true) { _, active in
            if active { editor.show(view, theme: theme) } else { editor.hide(view) }
        }
        .onChange(of: colorScheme) { editor.setTheme(theme) }
        .onChange(of: editor.status) { _, status in
            // The web's role="status": say what the card now says. The recovery state says its own
            // heading as it shows (NotConnectedState).
            if active, status == .loading { AccessibilityNotification.Announcement(heading).post() }
        }
        .navigationTitle(view.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    // MARK: The opening and recovery card (ResumeBuilder.tsx:140-200)

    private var heading: String {
        ResumeEditor.heading(editor.status, title: view.title, hosted: editor.hosted)
    }

    /// The web's FileText icon, heading, copy, Reconnect and the recovery link on the app's one
    /// not-connected page; while opening, the same layout with the heading alone, so the heading
    /// stays put when the editor can't open. On the page background, as the web's `bg-page` overlay.
    @ViewBuilder private var stateCard: some View {
        if editor.status == .unavailable {
            NotConnectedState(
                heading,
                message: ResumeEditor.message(hosted: editor.hosted, regularWidth: isRegularWidth),
                link: ResumeEditor.recovery(gateway: editor.gateway, kind: view),
                onReconnect: { editor.reconnect() }
            ) {
                fileIcon
            }
            .background(.page)
        } else {
            EmptyState(heading, titleStyle: .page) {
                fileIcon
            }
            // NotConnectedState's padding, so nothing moves between the two.
            .padding(.horizontal, isRegularWidth ? 40 : 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.page)
        }
    }

    /// Lucide FileText at the web's `size-8`, text-muted.
    private var fileIcon: some View {
        Image(icon: "lucide.file-text")
            .font(.system(size: 32))
            .foregroundStyle(.muted)
    }
}

// MARK: - Resume Builder, native

/// Resume Builder, native: the library ("Your resumes"), opening a resume in the native editor. On
/// iPhone the editor covers the screen with its own stack (the design prototype's default); on iPad
/// and Mac it is pushed on this destination's stack, beside the sidebar, with the system back
/// button (Apple/docs/web-fixes.md, Navigation changes). Not routed yet (file header).
struct NativeResumeBuilder: View {
    @State private var editing = false
    @Environment(\.isRegularWidth) private var regular

    /// Explicit, because the private state above would make the memberwise init file-private.
    init() {}

    #if DEBUG
    /// The DEBUG launch argument that routes Resume Builder natively before it ships (file header).
    static let launchedNatively = ProcessInfo.processInfo.arguments.contains("-NativeResumeBuilder")
    #endif

    var body: some View {
        ResumeLibraryView { _ in editing = true }
        #if os(iOS)
            .fullScreenCover(isPresented: Binding(get: { editing && !regular }, set: { editing = $0 })) {
                // Each of the editor's tabs has its own stack.
                ResumeEditorView(onClose: { editing = false })
            }
            .navigationDestination(isPresented: Binding(get: { editing && regular }, set: { editing = $0 })) {
                ResumeEditorView(onClose: nil)
            }
        #else
            .navigationDestination(isPresented: $editing) {
                ResumeEditorView(onClose: nil)
            }
        #endif
    }
}

// MARK: - The window's editor

/// The window's one Resume Builder and Networking editor (the web's single, kept-alive
/// `<ResumeBuilder>`): what the pages show (opening, the editor, or recovery), which opening attempt
/// is current (the web's `attempt`, which remounts the frame), the web view itself, and the view
/// switch between the two pages. One per window, like `Router`: RootView owns it as `@State`
/// (`ResumeEditor(router:)` with the window's router) and injects it; views read it with
/// `@Environment(ResumeEditor.self)`.
@MainActor @Observable final class ResumeEditor {
    enum Status: Equatable, Sendable {
        case loading, ready, unavailable
    }

    /// What the loaded page reported: its startup finished, failed, or it isn't the editor.
    enum Outcome: String, Sendable {
        case ready, failed, missing
    }

    enum Theme: String, Sendable {
        case light, dark
    }

    /// One `wsp-resume-navigate` request: the view asked for and its id.
    struct Request: Equatable, Sendable {
        let view: ResumeBuilderView.Kind
        let id: Int
    }

    private(set) var status: Status
    private(set) var attempt = 0
    /// The gateway this attempt opens; nil when no address is set.
    private(set) var gateway: URL?
    /// The editor's address once the gateway answered; the web view mounts with it.
    private(set) var editorURL: URL?
    /// The page that hosts the editor: the one showing, or the one shown last.
    private(set) var shown: ResumeBuilderView.Kind?
    /// The editor's view as its last reply said; nil until it has answered on this page load.
    private(set) var editorView: ResumeBuilderView.Kind?
    /// The switch waiting for its reply (ResumeBuilder.tsx `pendingRequest`).
    private(set) var pendingRequest: Request?
    /// One of the two pages is showing (the web's `active`).
    private(set) var active = false

    @ObservationIgnored private var requestSequence = 0
    @ObservationIgnored private var theme: Theme = .light
    /// The first appearance starts the opening; later ones only switch the view.
    @ObservationIgnored private var started = false
    @ObservationIgnored private var opening: Task<Void, Never>?
    @ObservationIgnored private var webView: WKWebView?
    /// The web view's navigation delegate (WKWebView holds it weakly).
    @ObservationIgnored private var delegate: EditorDelegate?

    private let router: Router
    private let base: @Sendable () -> URL?
    private let client: APIClient
    private let limit: Duration

    /// `limit` is the web's 15 s for the whole opening.
    init(
        router: Router,
        base: @escaping @Sendable () -> URL? = { GatewaySettings.baseURL },
        client: APIClient = .shared,
        limit: Duration = .seconds(15)
    ) {
        self.router = router
        self.base = base
        self.client = client
        self.limit = limit
        let gateway = base()
        self.gateway = gateway
        status = gateway == nil ? .unavailable : .loading
    }

    var hosted: Bool { Self.isHosted(gateway) }

    // MARK: The pages

    /// A page came on screen. The first time, the opening starts (probe, then the editor); after
    /// that the editor is asked to switch to this page's view when it isn't there.
    func show(_ kind: ResumeBuilderView.Kind, theme: Theme) {
        shown = kind
        active = true
        self.theme = theme
        if !started {
            started = true
            // An address saved since the window opened is used.
            if gateway == nil, let address = base() {
                gateway = address
                status = .loading
            }
            startOpening()
        }
        sendView()
    }

    /// A page went off screen. Leaving both pages tells the editor it is inactive, so its voice
    /// stops; moving between Resume Builder and Networking isn't leaving (the other page's `show`
    /// arrives in the same update).
    func hide(_ kind: ResumeBuilderView.Kind) {
        guard active, shown == kind else { return }
        active = false
        Task { [weak self] in
            guard let self, !self.active, self.status == .ready else { return }
            self.runInPage(Self.inactiveScript)
        }
    }

    /// The color scheme changed: the editor follows it (embedded.mjs `applyTheme`).
    func setTheme(_ theme: Theme) {
        self.theme = theme
        sendTheme()
    }

    /// Reconnect: opens again from the start with a fresh web view.
    func reconnect() {
        opening?.cancel()
        status = .loading
        editorURL = nil
        webView = nil
        delegate = nil
        editorView = nil
        pendingRequest = nil
        attempt += 1
        if started { startOpening() }
    }

    // MARK: Opening

    private func startOpening() {
        opening?.cancel()
        opening = Task { [weak self] in
            guard let self else { return }
            await self.open(theme: self.theme.rawValue)
        }
    }

    /// One opening attempt: probe the gateway, mount the editor, and give up when it hasn't
    /// finished starting within the limit.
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

    /// The loaded page's report; one from an earlier attempt is ignored. A finished startup shows
    /// the editor even after the limit passed, as the web's late ready message does; then the
    /// editor gets the current theme and the page showing (the web's `sendTheme`, `sendView`).
    func editorLoaded(_ outcome: Outcome, attempt: Int) {
        guard attempt == self.attempt else { return }
        switch outcome {
        case .ready:
            status = .ready
            // A fresh page load starts its own view and answers nothing sent to the last one.
            editorView = nil
            pendingRequest = nil
            sendTheme()
            sendView()
        case .failed: status = .unavailable
        case .missing: if status == .loading { status = .unavailable }
        }
    }

    /// The editor's page couldn't load, or its web content stopped.
    func editorFailed(attempt: Int) {
        guard attempt == self.attempt else { return }
        status = .unavailable
    }

    // MARK: The view switch (ResumeBuilder.tsx:44-55, 110-125)

    /// The switch to send now, if any, with a new id: the editor is ready, a page is showing, and
    /// the editor isn't on that page's view and hasn't been asked for it.
    func nextRequest() -> Request? {
        guard status == .ready, active, let shown, shown != (pendingRequest?.view ?? editorView) else { return nil }
        requestSequence += 1
        let request = Request(view: shown, id: requestSequence)
        pendingRequest = request
        return request
    }

    /// The editor's `wsp-resume-view` reply. Only the latest request's reply counts. When the editor
    /// stayed on another view than the one asked for (a form is open; it shows its own error), the
    /// page follows the editor, as the web's `navigate(…, { replace: true })` does.
    func viewReplied(view: String?, requestId: Int?) {
        guard let request = pendingRequest, requestId == request.id,
              let kind = view.flatMap(ResumeBuilderView.Kind.init(rawValue:))
        else { return }
        pendingRequest = nil
        editorView = kind
        guard active, kind != request.view else { return }
        shown = kind
        router.select(kind.page)
    }

    private func sendView() {
        guard let request = nextRequest(), let webView else { return }
        webView.callAsyncJavaScript(
            Self.navigateScript, arguments: Self.arguments(for: request), in: nil, in: .page
        ) { [weak self] result in
            let reply = (try? result.get()) as? [String: Any]
            let view = reply?["view"] as? String
            let id = reply?["requestId"] as? Int
            MainActor.assumeIsolated {
                self?.viewReplied(view: view, requestId: id)
            }
        }
    }

    private func sendTheme() {
        guard status == .ready else { return }
        runInPage(Self.themeScript, arguments: ["theme": theme.rawValue])
    }

    private func runInPage(_ script: String, arguments: [String: Any] = [:]) {
        webView?.callAsyncJavaScript(script, arguments: arguments, in: nil, in: .page, completionHandler: nil)
    }

    // MARK: The web view

    /// The window's one web view, made on the first connected load of this attempt.
    fileprivate func makeWebView(openURL: OpenURLAction) -> WKWebView? {
        if let webView { return webView }
        guard let url = editorURL, let gateway else { return nil }
        let delegate = EditorDelegate(editor: self, gateway: gateway, attempt: attempt, openURL: openURL)
        let configuration = WKWebViewConfiguration()
        // The persistent store, so the editor's saved resumes survive a relaunch as the browser's do.
        configuration.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = delegate
        webView.load(URLRequest(url: url))
        self.delegate = delegate
        self.webView = webView
        return webView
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

    /// The web's local copy on the Mac, where the workspace runs; on iPhone and iPad it runs on
    /// another computer, reached through the gateway address.
    nonisolated static func message(hosted: Bool, regularWidth: Bool, mac: Bool = GatewaySettings.isMac) -> String {
        if hosted { return "The editor did not finish opening. Retry, or open it directly. Your saved work is unchanged." }
        if mac { return "Open “Start WSP Workspace.command” in the interview folder, then reconnect. Your saved resumes remain on this computer." }
        return "Start the Wall Street Prep workspace on your computer and set its address \(GatewaySettings.place(regularWidth: regularWidth, mac: false)), then reconnect. Your saved resumes stay in that workspace."
    }

    /// The recovery link: the editor itself when hosted, the full local workspace on this page
    /// otherwise; none without a gateway address.
    nonisolated static func recovery(gateway: URL?, kind: ResumeBuilderView.Kind) -> (label: String, url: URL)? {
        guard let gateway else { return nil }
        if isHosted(gateway) {
            return URL(string: "\(gateway.absoluteString)/resume-builder/").map { (label: "Open editor directly", url: $0) }
        }
        return GatewaySettings.workspacePage(gateway, hash: kind.workspaceHash)
            .map { (label: "Open the full local workspace", url: $0) }
    }

    /// The page's report, trusted only from the gateway's own origin (RB-04).
    nonisolated static func outcome(page: URL?, gateway: URL, reported: String?) -> Outcome {
        guard let page, GatewaySettings.sameOrigin(page, gateway) else { return .missing }
        return reported.flatMap(Outcome.init(rawValue:)) ?? .missing
    }

    /// The navigate script's only arguments: the view's name and the request id.
    nonisolated static func arguments(for request: Request) -> [String: Any] {
        ["view": request.view.rawValue, "requestId": request.id]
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

    /// Run in the page world with `view` and `requestId`: what embedded.mjs does with the frame's
    /// `wsp-resume-navigate` message, then the reply navigation.mjs sends. navigation.mjs answers
    /// only the latest request, so a superseded one resolves with the newer reply, which the app
    /// then ignores as stale.
    nonisolated static let navigateScript = """
        const reply = new Promise((resolve) => {
          const heard = (event) => {
            const id = event.detail?.requestId
            if (!Number.isSafeInteger(id) || id < requestId) return
            window.removeEventListener('wsp-resume-view', heard)
            resolve({ view: String(event.detail.view), requestId: id })
          }
          window.addEventListener('wsp-resume-view', heard)
        })
        window.dispatchEvent(new CustomEvent('wsp-resume-navigate', { detail: { view, requestId } }))
        return await reply
        """

    /// embedded.mjs for `wsp-workspace-active` with `active === false`.
    nonisolated static let inactiveScript = "window.dispatchEvent(new Event('wsp-workspace-inactive'))"

    /// embedded.mjs `applyTheme`, run in the page world with `theme`.
    nonisolated static let themeScript = """
        if (theme === 'dark' || theme === 'light') document.documentElement.dataset.wspTheme = theme
        """
}

/// The gateway's `/healthz` reply (resume-builder/server.py); only `ok` matters.
private struct GatewayHealth: Decodable, Sendable {
    let ok: Bool
}

// MARK: - The editor's web view

/// Keeps the web view on the gateway and reports its loads to the editor, for one attempt.
@MainActor private final class EditorDelegate: NSObject, WKNavigationDelegate {
    weak var editor: ResumeEditor?
    let gateway: URL
    let attempt: Int
    let openURL: OpenURLAction

    init(editor: ResumeEditor, gateway: URL, attempt: Int, openURL: OpenURLAction) {
        self.editor = editor
        self.gateway = gateway
        self.attempt = attempt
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
            ResumeEditor.startupScript, arguments: [:], in: nil, in: .defaultClient
        ) { [weak self] result in
            let reported = (try? result.get()) as? String
            MainActor.assumeIsolated {
                guard let self else { return }
                self.editor?.editorLoaded(
                    ResumeEditor.outcome(page: page, gateway: self.gateway, reported: reported),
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
        editor?.editorFailed(attempt: attempt)
    }

    /// A cancelled load (another one replaced it) isn't a failure.
    private func failed(_ error: any Error) {
        if (error as NSError).code == NSURLErrorCancelled { return }
        editor?.editorFailed(attempt: attempt)
    }
}

#if os(iOS)
private typealias HostView = UIView
#else
private typealias HostView = NSView
#endif

/// The page's place for the window's one web view, filling the workspace as the web's iframe does.
/// It holds the same `WKWebView` instance every time and never reloads it: the page showing hosts
/// it, and moving it to another page's host takes it out of the last one without tearing it down.
@MainActor private struct EditorHost {
    let editor: ResumeEditor
    let openURL: OpenURLAction

    fileprivate func embed(in host: HostView) {
        guard let webView = editor.makeWebView(openURL: openURL), webView.superview !== host else { return }
        webView.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            webView.topAnchor.constraint(equalTo: host.topAnchor),
            webView.bottomAnchor.constraint(equalTo: host.bottomAnchor),
        ])
    }
}

#if os(iOS)
extension EditorHost: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let host = UIView()
        embed(in: host)
        return host
    }

    func updateUIView(_ host: UIView, context: Context) { embed(in: host) }
}
#else
extension EditorHost: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let host = NSView()
        embed(in: host)
        return host
    }

    func updateNSView(_ host: NSView, context: Context) { embed(in: host) }
}
#endif

#Preview("Resume Builder") {
    let router = Router()
    ResumeBuilderView(view: .resume)
        .environment(router)
        .environment(ResumeEditor(router: router))
}

#Preview("Networking") {
    let router = Router()
    ResumeBuilderView(view: .networking)
        .environment(router)
        .environment(ResumeEditor(router: router))
}
