import Foundation
import Testing
@testable import WSPPrep

/// src/components/resume/ResumeBuilder.test.tsx, as far as it applies natively. The editor is a
/// top-level web view here, so the frame's postMessage bridge becomes window events run in the page;
/// what the app decides is pinned through `ResumeEditor`: the opening state, trusting only the
/// current attempt and the gateway's own origin, the 15 s limit, Reconnect, the startup failure, the
/// no-address state, the hosted and local recovery copy and links, and the Networking view switch
/// (one editor for both pages, a request id per switch, stale replies ignored, a refused switch
/// followed, nothing sent while not ready). The interview-date message (RB-10) is not built.
@MainActor
struct ResumeBuilderTests {
    private static let local = URL(string: "http://127.0.0.1:18990")!
    private static let hosted = URL(string: "https://career.example")!

    private actor Calls {
        var paths: [String] = []
        func record(_ request: URLRequest) { paths.append("\(request.httpMethod ?? "") \(request.url?.path() ?? "")") }
    }

    /// A gateway whose `/healthz` answers `text` with `status`.
    private static func model(
        gateway: URL?,
        health text: String = #"{"ok":true,"service":"wsp-workspace"}"#,
        status: Int = 200,
        calls: Calls = Calls(),
        limit: Duration = .seconds(15),
        router: Router = Router()
    ) -> ResumeEditor {
        let client = APIClient(base: { gateway }, ownerKey: { _ in nil }) { request, _ in
            await calls.record(request)
            return (Data(text.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
        return ResumeEditor(router: router, base: { gateway }, client: client, limit: limit)
    }

    /// Waits (bounded) until the probe answered and the editor's address is set.
    private static func untilMounted(_ model: ResumeEditor) async {
        for _ in 0..<400 where model.editorURL == nil {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    @Test func opensTheEditorAtTheGatewayInTheOpeningThemeAndTrustsOnlyTheCurrentAttempt() async throws {
        let calls = Calls()
        let model = Self.model(gateway: Self.local, calls: calls)
        #expect(model.status == .loading)
        #expect(ResumeEditor.heading(model.status, title: "Resume Builder", hosted: model.hosted) == "Opening Resume Builder…")
        let opening = Task { await model.open(theme: "light") }
        await Self.untilMounted(model)
        #expect(model.editorURL?.absoluteString == "http://127.0.0.1:18990/resume-builder/?theme=light")
        #expect(await calls.paths == ["GET /healthz"])

        // A page from another origin, or one that isn't the editor, is not a ready editor.
        #expect(ResumeEditor.outcome(page: URL(string: "https://foreign.test/resume-builder/"), gateway: Self.local, reported: "ready") == .missing)
        #expect(ResumeEditor.outcome(page: model.editorURL, gateway: Self.local, reported: "missing") == .missing)
        #expect(ResumeEditor.outcome(page: model.editorURL, gateway: Self.local, reported: nil) == .missing)
        #expect(ResumeEditor.outcome(page: model.editorURL, gateway: Self.local, reported: "ready") == .ready)
        #expect(ResumeEditor.outcome(page: model.editorURL, gateway: Self.local, reported: "failed") == .failed)

        // Reconnect remounts; the earlier attempt's ready is ignored, the current one's shows it.
        model.reconnect()
        #expect(model.attempt == 1)
        #expect(model.editorURL == nil)
        model.editorLoaded(.ready, attempt: 0)
        #expect(model.status == .loading)
        opening.cancel()
        await opening.value
        let reopening = Task { await model.open(theme: "dark") }
        await Self.untilMounted(model)
        #expect(model.editorURL?.absoluteString == "http://127.0.0.1:18990/resume-builder/?theme=dark")
        model.editorLoaded(.ready, attempt: 1)
        #expect(model.status == .ready)
        reopening.cancel()
        await reopening.value
        #expect(model.status == .ready)
    }

    @Test func offersRecoveryWhenTheEditorHasNotFinishedOpeningInTime() async {
        let model = Self.model(gateway: Self.local, limit: .milliseconds(100))
        await model.open(theme: "light")
        #expect(model.editorURL != nil)
        #expect(model.status == .unavailable)
        model.reconnect()
        #expect(model.status == .loading)
    }

    @Test func showsRecoveryAsSoonAsTheEditorReportsAStartupFailureOrIsNotTheEditor() {
        let failed = Self.model(gateway: Self.local)
        failed.editorLoaded(.failed, attempt: 0)
        #expect(failed.status == .unavailable)
        let missing = Self.model(gateway: Self.local)
        missing.editorLoaded(.missing, attempt: 0)
        #expect(missing.status == .unavailable)
        let stopped = Self.model(gateway: Self.local)
        stopped.editorFailed(attempt: 0)
        #expect(stopped.status == .unavailable)
    }

    @Test func showsRecoveryWhenTheGatewayDoesNotAnswerOk() async {
        let refused = Self.model(gateway: Self.local, health: #"{"ok":false}"#)
        await refused.open(theme: "light")
        #expect(refused.status == .unavailable)
        #expect(refused.editorURL == nil)
        let down = Self.model(gateway: Self.local, health: "{}", status: 503)
        await down.open(theme: "light")
        #expect(down.status == .unavailable)
        let notJSON = Self.model(gateway: Self.local, health: "<html></html>")
        await notJSON.open(theme: "light")
        #expect(notJSON.status == .unavailable)
    }

    @Test func explainsTheLocalLauncherAtOnceWithNoGatewayAddress() async {
        let calls = Calls()
        let model = Self.model(gateway: nil, calls: calls)
        #expect(model.status == .unavailable)
        await model.open(theme: "light")
        model.reconnect()
        await model.open(theme: "light")
        #expect(model.status == .unavailable)
        #expect(model.editorURL == nil)
        #expect(await calls.paths.isEmpty)
        #expect(ResumeEditor.heading(model.status, title: "Resume Builder", hosted: model.hosted) == "Resume Builder is not connected")
        #expect(ResumeEditor.message(hosted: model.hosted, regularWidth: true, mac: true).contains("“Start WSP Workspace.command”"))
        #expect(ResumeEditor.recovery(gateway: nil, kind: .resume) == nil)
    }

    @Test func localCopyOffTheMacPointsToTheGatewayNotTheLauncher() {
        for (regular, place) in [(false, "in Profile › Gateway"), (true, "under Gateway in the profile menu")] {
            let message = ResumeEditor.message(hosted: false, regularWidth: regular, mac: false)
            #expect(message == "Start the Wall Street Prep workspace on your computer and set its address \(place), then reconnect. Your saved resumes stay in that workspace.")
            #expect(!message.contains("WSP"))
        }
    }

    @Test func linksTheLocalWorkspaceOnTheSamePage() {
        let resume = ResumeEditor.recovery(gateway: Self.local, kind: .resume)
        #expect(resume?.label == "Open the full local workspace")
        #expect(resume?.url.absoluteString == "http://127.0.0.1:18990/WSP%20Interview%20Prep.html#/resume-builder")
        let networking = ResumeEditor.recovery(gateway: Self.local, kind: .networking)
        #expect(networking?.url.absoluteString == "http://127.0.0.1:18990/WSP%20Interview%20Prep.html#/networking")
        #expect(ResumeEditor.heading(.loading, title: ResumeBuilderView.Kind.networking.title, hosted: false) == "Opening Networking…")
        #expect(ResumeEditor.heading(.unavailable, title: ResumeBuilderView.Kind.networking.title, hosted: false) == "Networking is not connected")
        #expect(!ResumeEditor.isHosted(URL(string: "http://localhost:18990")))
        #expect(!ResumeEditor.isHosted(URL(string: "http://[::1]:18990")))
    }

    @Test func offersHostedRecoveryWithoutLocalLauncherInstructions() async {
        let model = Self.model(gateway: Self.hosted, limit: .milliseconds(100))
        await model.open(theme: "light")
        #expect(model.hosted)
        #expect(model.status == .unavailable)
        let message = ResumeEditor.message(hosted: model.hosted, regularWidth: true, mac: true)
        #expect(!message.contains("Start WSP Workspace.command"))
        #expect(message.contains("saved work is unchanged"))
        #expect(ResumeEditor.heading(model.status, title: "Resume Builder", hosted: true) == "Resume Builder couldn’t finish opening")
        let link = ResumeEditor.recovery(gateway: model.gateway, kind: .resume)
        #expect(link?.label == "Open editor directly")
        #expect(link?.url.absoluteString == "https://career.example/resume-builder/")
    }

    /// A ready editor on `router`, with the page showing `kind` (its first appearance).
    private static func ready(on router: Router, showing kind: ResumeBuilderView.Kind) -> ResumeEditor {
        router.select(kind.page)
        let editor = Self.model(gateway: Self.local, limit: .milliseconds(200), router: router)
        editor.editorLoaded(.ready, attempt: 0)
        editor.show(kind, theme: .light)
        return editor
    }

    @Test func asksTheOneEditorForEachPageWithANewRequestIdAndIgnoresStaleReplies() {
        let router = Router()
        // Nothing is sent before the editor is ready.
        let opening = Self.model(gateway: Self.local, limit: .milliseconds(200), router: router)
        opening.show(.networking, theme: .light)
        #expect(opening.pendingRequest == nil)

        let editor = Self.ready(on: router, showing: .networking)
        #expect(editor.shown == .networking)
        #expect(editor.pendingRequest == ResumeEditor.Request(view: .networking, id: 1))
        // Only the view's name and the request id go to the page.
        let arguments = ResumeEditor.arguments(for: ResumeEditor.Request(view: .networking, id: 1))
        #expect(Set(arguments.keys) == ["view", "requestId"])
        #expect(arguments["view"] as? String == "networking")
        #expect(arguments["requestId"] as? Int == 1)

        // Back to Resume Builder before the editor answered: a newer request supersedes it.
        router.select(.resume)
        editor.show(.resume, theme: .light)
        #expect(editor.pendingRequest == ResumeEditor.Request(view: .resume, id: 2))
        editor.viewReplied(view: "networking", requestId: 1)
        editor.viewReplied(view: "networking", requestId: nil)
        editor.viewReplied(view: "networking", requestId: 3)
        #expect(editor.pendingRequest?.id == 2)
        #expect(editor.editorView == nil)
        #expect(router.page == .resume)
        editor.viewReplied(view: "elsewhere", requestId: 2)
        #expect(editor.pendingRequest?.id == 2)
        editor.viewReplied(view: "resume", requestId: 2)
        #expect(editor.pendingRequest == nil)
        #expect(editor.editorView == .resume)
        #expect(router.page == .resume)
        // The editor is already there: nothing more is sent, and a late duplicate is ignored.
        editor.show(.resume, theme: .light)
        #expect(editor.pendingRequest == nil)
        editor.viewReplied(view: "networking", requestId: 2)
        #expect(editor.editorView == .resume)

        // A new page load answers nothing sent to the last one, and is asked again.
        editor.editorLoaded(.ready, attempt: 0)
        #expect(editor.pendingRequest == ResumeEditor.Request(view: .resume, id: 3))
        // Reconnect starts over: no switch waits on the old editor.
        editor.reconnect()
        #expect(editor.pendingRequest == nil)
        #expect(editor.editorView == nil)
    }

    @Test func opensOnTheFirstAppearanceOnlyAndKeepsTheEditorAcrossPages() async {
        let calls = Calls()
        let editor = Self.model(gateway: Self.local, calls: calls, limit: .milliseconds(200))
        editor.show(.resume, theme: .dark)
        await Self.untilMounted(editor)
        #expect(editor.editorURL?.absoluteString == "http://127.0.0.1:18990/resume-builder/?theme=dark")
        editor.hide(.resume)
        editor.show(.networking, theme: .dark)
        #expect(editor.shown == .networking)
        #expect(editor.attempt == 0)
        #expect(await calls.paths == ["GET /healthz"])
    }

    @Test func followsTheEditorWhenItStaysOnAnotherView() {
        let router = Router()
        let editor = Self.ready(on: router, showing: .networking)
        // A form is open, so the editor stays on Resume Builder (navigation.mjs shows why).
        editor.viewReplied(view: "resume", requestId: 1)
        #expect(editor.shown == .resume)
        #expect(editor.editorView == .resume)
        #expect(router.page == .resume)
        // The Resume Builder page then appearing asks nothing; Networking leaving changes nothing.
        editor.show(.resume, theme: .light)
        editor.hide(.networking)
        #expect(editor.pendingRequest == nil)
        #expect(editor.active)

        // Away from both pages, a refusal is noted but the app doesn't move.
        router.select(.networking)
        editor.show(.networking, theme: .light)
        #expect(editor.pendingRequest?.id == 2)
        editor.hide(.networking)
        #expect(!editor.active)
        router.select(.questions)
        editor.viewReplied(view: "resume", requestId: 2)
        #expect(editor.editorView == .resume)
        #expect(editor.shown == .networking)
        #expect(router.page == .questions)
    }
}
