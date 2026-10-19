import Foundation
import WebKit
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// The WebRTC half of live voice: a hidden web view hosting the bundled live.html (no WebRTC
/// framework is linked). It loads only that file: any other navigation is cancelled, windows it
/// opens are refused, the microphone is granted to that file alone, and its messages are checked
/// (`LiveBridgeMessage.parse`) before the session sees them. Nothing is logged: not the SDP, not
/// the transcript.
@MainActor final class LiveVoiceWebView: NSObject, LiveVoiceTransport {
    var onMessage: ((LiveBridgeMessage) -> Void)?

    /// The one page this view will ever show.
    static let page = Bundle.main.url(forResource: "live", withExtension: "html")

    private let view: WKWebView
    private var loaded = false
    private var closed = false
    /// Calls made before the page said it was ready, run in order once it is.
    private var queued: [@MainActor (WKWebView) -> Void] = []

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        #if os(iOS)
        configuration.allowsInlineMediaPlayback = true
        #endif
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let handler = Handler()
        configuration.userContentController.add(handler, name: "voice")
        view = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: configuration)
        super.init()
        handler.owner = self
        view.navigationDelegate = self
        view.uiDelegate = self
        attach()
        if let page = Self.page {
            view.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        } else {
            DispatchQueue.main.async { [weak self] in self?.onMessage?(.failure(.provider)) }
        }
    }

    // MARK: LiveVoiceTransport

    func start() {
        run("window.wspVoice.start()")
    }

    func answer(_ sdp: String) {
        run("window.wspVoice.answer(sdp)", ["sdp": sdp])
    }

    func send(_ json: String) {
        run("window.wspVoice.send(json)", ["json": json])
    }

    func setMuted(_ muted: Bool) {
        run("window.wspVoice.mute(muted)", ["muted": muted])
    }

    func resumeAudio() {
        run("window.wspVoice.resume()")
    }

    func close() {
        guard !closed else { return }
        closed = true
        queued = []
        // The page lets go of the mic and the connection first; the view goes after it has had the
        // chance, and at the latest when this object does.
        view.configuration.userContentController.removeScriptMessageHandler(forName: "voice")
        view.evaluateJavaScript("window.wspVoice && window.wspVoice.close()") { [view] _, _ in
            // Replacing the page ends any media it still held.
            view.loadHTMLString("", baseURL: nil)
            view.removeFromSuperview()
        }
        view.navigationDelegate = nil
        view.uiDelegate = nil
        onMessage = nil
    }

    // MARK: Calls into the page

    /// Runs `body` in the page (with `arguments` as its variables, never spliced into the script).
    private func run(_ body: String, _ arguments: [String: Any] = [:]) {
        guard !closed else { return }
        guard loaded else {
            queued.append { [weak self] view in self?.call(view, body, arguments) }
            return
        }
        call(view, body, arguments)
    }

    private func call(_ view: WKWebView, _ body: String, _ arguments: [String: Any]) {
        Task { [weak self] in
            do {
                _ = try await view.callAsyncJavaScript(body, arguments: arguments, in: nil, contentWorld: .page)
            } catch {
                self?.onMessage?(.failure(.provider))
            }
        }
    }

    /// The view sits in the window at one point, almost clear and out of VoiceOver's reach: a view
    /// that isn't in a window is throttled, and its audio can stop.
    private func attach() {
        #if os(iOS)
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        view.alpha = 0.01
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        window?.addSubview(view)
        #else
        view.alphaValue = 0.01
        view.setAccessibilityElement(false)
        NSApp.keyWindow?.contentView?.addSubview(view)
        #endif
    }

    private func isPage(_ url: URL?) -> Bool {
        guard let url, let page = Self.page else { return false }
        return url.isFileURL && url.standardizedFileURL.path == page.standardizedFileURL.path
    }

    // MARK: Messages from the page

    /// WebKit keeps its message handlers alive, so this one holds the view weakly.
    private final class Handler: NSObject, WKScriptMessageHandler {
        weak var owner: LiveVoiceWebView?

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            // The body is plain data; check where it came from and what shape it has on the main actor.
            let body = message.body
            let main = message.frameInfo.isMainFrame
            let url = message.frameInfo.request.url
            MainActor.assumeIsolated {
                guard let owner, main, owner.isPage(url), let parsed = LiveBridgeMessage.parse(body) else { return }
                if parsed == .ready {
                    owner.loaded = true
                    let calls = owner.queued
                    owner.queued = []
                    for call in calls { call(owner.view) }
                }
                owner.onMessage?(parsed)
            }
        }
    }
}

extension LiveVoiceWebView: WKNavigationDelegate {
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
    ) {
        decisionHandler(isPage(navigationAction.request.url) && navigationAction.targetFrame?.isMainFrame != false ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        onMessage?(.failure(.provider))
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        onMessage?(.failure(.provider))
    }
}

extension LiveVoiceWebView: WKUIDelegate {
    /// The microphone, to the bundled page's own frame and no one else.
    func webView(
        _ webView: WKWebView,
        requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        type: WKMediaCaptureType,
        decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void
    ) {
        decisionHandler(type == .microphone && frame.isMainFrame && isPage(frame.request.url) ? .grant : .deny)
    }

    /// No windows.
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? { nil }
}
