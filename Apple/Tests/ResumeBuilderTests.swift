import Foundation
import Testing
@testable import WSPPrep

/// src/components/resume/ResumeBuilder.test.tsx, as far as it applies natively. The editor is a
/// top-level web view here, so the frame's postMessage bridge is not ported: the Networking view
/// switch with its stale-reply check, the active-state and theme messages, and the interview-date
/// message (RB-10) have no counterpart, and their assertions are listed in the port's report. The
/// rest is pinned through the model: the opening state, trusting only the current attempt and the
/// gateway's own origin, the 15 s limit, Reconnect, the startup failure, the no-address state and
/// the hosted and local recovery copy and links.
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
        limit: Duration = .seconds(15)
    ) -> ResumeBuilderModel {
        let client = APIClient(base: { gateway }, ownerKey: { _ in nil }) { request, _ in
            await calls.record(request)
            return (Data(text.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
        return ResumeBuilderModel(base: { gateway }, client: client, limit: limit)
    }

    /// Waits (bounded) until the probe answered and the editor's address is set.
    private static func untilMounted(_ model: ResumeBuilderModel) async {
        for _ in 0..<400 where model.editorURL == nil {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    @Test func opensTheEditorAtTheGatewayInTheOpeningThemeAndTrustsOnlyTheCurrentAttempt() async throws {
        let calls = Calls()
        let model = Self.model(gateway: Self.local, calls: calls)
        #expect(model.status == .loading)
        #expect(ResumeBuilderModel.heading(model.status, title: "Resume Builder", hosted: model.hosted) == "Opening Resume Builder…")
        let opening = Task { await model.open(theme: "light") }
        await Self.untilMounted(model)
        #expect(model.editorURL?.absoluteString == "http://127.0.0.1:18990/resume-builder/?theme=light")
        #expect(await calls.paths == ["GET /healthz"])

        // A page from another origin, or one that isn't the editor, is not a ready editor.
        #expect(ResumeBuilderModel.outcome(page: URL(string: "https://foreign.test/resume-builder/"), gateway: Self.local, reported: "ready") == .missing)
        #expect(ResumeBuilderModel.outcome(page: model.editorURL, gateway: Self.local, reported: "missing") == .missing)
        #expect(ResumeBuilderModel.outcome(page: model.editorURL, gateway: Self.local, reported: nil) == .missing)
        #expect(ResumeBuilderModel.outcome(page: model.editorURL, gateway: Self.local, reported: "ready") == .ready)
        #expect(ResumeBuilderModel.outcome(page: model.editorURL, gateway: Self.local, reported: "failed") == .failed)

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
        #expect(ResumeBuilderModel.heading(model.status, title: "Resume Builder", hosted: model.hosted) == "Resume Builder is not connected")
        #expect(ResumeBuilderModel.message(hosted: model.hosted).contains("Start WSP Workspace.command"))
        #expect(ResumeBuilderModel.recovery(gateway: nil, kind: .resume) == nil)
    }

    @Test func linksTheLocalWorkspaceOnTheSamePage() {
        let resume = ResumeBuilderModel.recovery(gateway: Self.local, kind: .resume)
        #expect(resume?.label == "Open the full local workspace")
        #expect(resume?.url.absoluteString == "http://127.0.0.1:18990/WSP%20Interview%20Prep.html#/resume-builder")
        let networking = ResumeBuilderModel.recovery(gateway: Self.local, kind: .networking)
        #expect(networking?.url.absoluteString == "http://127.0.0.1:18990/WSP%20Interview%20Prep.html#/networking")
        #expect(ResumeBuilderModel.heading(.loading, title: ResumeBuilderView.Kind.networking.title, hosted: false) == "Opening Networking…")
        #expect(ResumeBuilderModel.heading(.unavailable, title: ResumeBuilderView.Kind.networking.title, hosted: false) == "Networking is not connected")
        #expect(!ResumeBuilderModel.isHosted(URL(string: "http://localhost:18990")))
        #expect(!ResumeBuilderModel.isHosted(URL(string: "http://[::1]:18990")))
    }

    @Test func offersHostedRecoveryWithoutLocalLauncherInstructions() async {
        let model = Self.model(gateway: Self.hosted, limit: .milliseconds(100))
        await model.open(theme: "light")
        #expect(model.hosted)
        #expect(model.status == .unavailable)
        let message = ResumeBuilderModel.message(hosted: model.hosted)
        #expect(!message.contains("Start WSP Workspace.command"))
        #expect(message.contains("saved work is unchanged"))
        #expect(ResumeBuilderModel.heading(model.status, title: "Resume Builder", hosted: true) == "Resume Builder couldn’t finish opening")
        let link = ResumeBuilderModel.recovery(gateway: model.gateway, kind: .resume)
        #expect(link?.label == "Open editor directly")
        #expect(link?.url.absoluteString == "https://career.example/resume-builder/")
    }
}
