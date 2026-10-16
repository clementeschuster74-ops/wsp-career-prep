import SwiftUI

// resume-builder/app/app.js `renderCoach` and `sendCoachMessage` (app.js:2980-3330), the editor's
// Coach tab, as the design prototype draws it (design/ResumeCoach.dc.html, polish pass): the
// conversation, the web's empty state with its starters as outlined boxes in a 2-column grid (one
// column at large text), and the app's shared composer (`AIComposer`) with dictation.
//
// Coach knows what is being edited without a Focus chip (clemente, 2026-10-16: "remove the
// focus… the AI Coach should be able to tell what section we are editing"): the section, item or
// bullet last opened or typed in on the Resume tab goes with each message as the web's `selectedNodeId` and the
// message's `focus`, and the field says so ("Ask about Harrowgate Partners…"). It stays after
// going back to the list, so Coach keeps the last thing worked on until another is opened.
//
// The run is the engine's (`/api/coach-run/start`, then `/step` until it settles, `/cancel` on
// Stop), with the web's status lines. Stop before the start's reply leaves no run id to cancel;
// that run does nothing, since the engine works only on `/step` (coach_run.py `create`), and it
// expires with the engine's other idle runs. It runs as the web's "Read only" permission: Coach advises
// and drafts wording but applies nothing, until its proposals can be reviewed and applied here
// (Apple/FEATURES.md RB-31). The conversation lasts while the editor is open; the web's saved
// chats and Tailor for a job come with RB-31 and RB-25.

struct ResumeCoachView: View {
    /// The section, item or bullet last opened or typed in on the Resume tab.
    let nodeID: String?

    @State private var library = ResumeLibrary.shared
    @State private var messages: [Message] = []
    @State private var draft = ""
    /// The run's progress line while it works.
    @State private var progress: String?
    @State private var failure: String?
    @State private var running: Task<Void, Never>?
    @State private var speech = SpeechRecognizer()
    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    init(nodeID: String?) {
        self.nodeID = nodeID
    }

    struct Message: Identifiable, Equatable {
        let id = UUID()
        let role: String
        let content: String
        var focus: JSONValue?

        var json: JSONValue {
            var fields: [String: JSONValue] = ["role": .string(role), "content": .string(content)]
            if let focus { fields["focus"] = focus }
            return .object(fields)
        }
    }

    /// The web's starters that work here, with its prompts.
    static let starters: [(title: String, prompt: String)] = [
        ("Rewrite a bullet", "Improve the selected line or bullet using only its existing facts. If nothing is selected, ask which activity to work on."),
        ("Draft from notes", "Help me turn my notes into resume content. Ask me about my role, work, and results, then draft using only the facts I provide."),
        ("Adjust formatting", "Help me adjust my resume’s formatting. Ask which colors, fonts, or spacing I want to change, then propose the changes for me to review."),
    ]

    /// `COACH_MESSAGE_LIMIT`, `COACH_INPUT_LIMIT`.
    static let messageLimit = 8
    static let inputLimit = 8000

    var body: some View {
        let aiOn = library.engine?.aiConfigured == true
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if messages.isEmpty { empty(aiOn) }
                ForEach(messages) { row($0) }
                if let progress {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(progress)
                            .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                            .foregroundStyle(.muted)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let failure {
                    Text(failure)
                        .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                        .foregroundStyle(.weak)
                }
            }
            .padding(16)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
        .background(.page)
        .safeAreaBar(edge: .bottom, spacing: 0) {
            AIComposer(
                value: draft,
                onChange: { draft = $0 },
                onSend: { send(nil) },
                onStop: { running?.cancel() },
                label: "Message Coach",
                placeholder: placeholder,
                field: $focused,
                busy: running != nil,
                disabled: !aiOn,
                dictating: speech.listening,
                level: { speech.level() },
                onDictate: { speech.listening ? speech.stop() : speech.start(from: draft) },
                actions: [],
                error: speech.error
            )
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .onChange(of: speech.transcript) {
            if speech.listening { draft = speech.transcript }
        }
        .onDisappear { speech.stop() }
    }

    /// The node Coach looks at, while it is still in the resume.
    private var selected: JSONValue? {
        guard let nodeID, let resume = library.current else { return nil }
        return ResumeTree.node(resume, nodeID)
    }

    private var placeholder: String {
        selected.map { "Ask about \(ResumeNodes.label($0, maxLength: 40))…" } ?? "Ask Coach"
    }

    // MARK: Pieces

    private func empty(_ aiOn: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Make your experience stand out.")
                    .font(.inter(.semibold, size: 22, relativeTo: .title2))
                    .foregroundStyle(.inkStrong)
                Text(aiOn ? "Coach can give advice but cannot apply edits." : "\(ResumeGateway.aiOff) Editing, review checks and downloads still work.")
                    .font(.inter(.regular, size: 15, relativeTo: .subheadline))
                    .foregroundStyle(.muted)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize.isAccessibilitySize ? 1 : 2),
                      alignment: .leading, spacing: 10) {
                ForEach(Self.starters, id: \.title) { starter in
                    Button { send(starter.prompt) } label: {
                        Text(starter.title)
                            .font(.inter(.medium, size: 14, relativeTo: .subheadline))
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    }
                    .outlineButton(.box, border: .cardBorder)
                    .disabled(!aiOn || running != nil)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Conversation starters")
        }
        .padding(.top, 24)
    }

    @ViewBuilder private func row(_ message: Message) -> some View {
        if message.role == "user" {
            Text(message.content)
                .font(.inter(.regular, size: 16, relativeTo: .body))
                .foregroundStyle(.ink)
                .textSelection(.enabled)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(.row, in: .rect(cornerRadius: 16, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityLabel("Your message: \(message.content)")
        } else {
            CoachRichText(text: message.content)
                .textSelection(.enabled)
        }
    }

    // MARK: Run (sendCoachMessage, runCoachWorkingCopy)

    /// Sends `prompt` (a starter), or the field when nil.
    private func send(_ prompt: String?) {
        if speech.listening {
            speech.stop()
            draft = speech.transcript
        }
        let content = (prompt ?? draft).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty, content.unicodeScalars.count <= Self.inputLimit, running == nil,
              library.engine?.aiConfigured == true
        else { return }
        library.endTextEdit()
        guard let resume = library.current else { return }
        let node = selected
        messages.append(Message(role: "user", content: content, focus: node.map { Self.focus(resume, $0) }))
        if prompt == nil { draft = "" }
        failure = nil
        var payload: [String: JSONValue] = [
            "resume": resume, "maxLines": .number(2), "mode": .string("auto"), "permission": .string("read-only"),
            "messages": .array(messages.suffix(Self.messageLimit).map(\.json)),
        ]
        if let node { payload["selectedNodeId"] = .string(node.nodeID) }
        running = Task {
            await run(.object(payload))
            progress = nil
            running = nil
        }
    }

    /// A user message's `focus`: the node, and the resume and revision it was in.
    static func focus(_ resume: JSONValue, _ node: JSONValue) -> JSONValue {
        var focus: [String: JSONValue] = [
            "resumeId": .string(resume.nodeID), "nodeId": .string(node.nodeID),
            "label": .string(String(ResumeNodes.label(node, maxLength: 120).prefix(120))),
        ]
        if let revision = resume["revision"]?.integerValue { focus["revision"] = .number(Double(revision)) }
        return .object(focus)
    }

    private func run(_ payload: JSONValue) async {
        progress = "Preparing your response…"
        guard let reply = await Self.run(payload, progress: { progress = $0 }) else {
            failure = "Coach stopped. Your message is still here."
            restoreDraft()
            return
        }
        switch reply {
        case .json(let result):
            let text = (result["reply"] ?? result["message"] ?? result["content"])?.textValue ?? ""
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                failure = "Coach returned an empty response. Try again."
                restoreDraft()
            } else if text.count > 6000 {
                failure = "Coach returned a response that was too long. Try again."
                restoreDraft()
            } else {
                messages.append(Message(role: "assistant", content: text))
            }
        case .failed(let error):
            failure = error.message
            restoreDraft()
        case .file:
            failure = ResumeGateway.unreadable.message
            restoreDraft()
        }
    }

    /// `runCoachWorkingCopy`: the engine's run, started and stepped until it settles, with its
    /// status lines; nil when cancelled, which cancels the engine's run too. Review's AI
    /// assessment runs through here as well.
    static func run(_ payload: JSONValue, progress: (String) -> Void) async -> ResumeGateway.Reply? {
        let gateway = ResumeGateway.live
        var reply = await gateway.post("/api/coach-run/start", payload, timeout: .seconds(185))
        var runID: String?
        while case .json(let result) = reply, ["editing", "checking", "reviewing"].contains(result.text("state")) {
            runID = result.text("runId")
            guard !Task.isCancelled else { break }
            progress(Self.progress(result))
            reply = await gateway.post("/api/coach-run/step", .object([
                "runId": .string(result.text("runId")), "sequence": result["sequence"] ?? .number(0),
            ]), timeout: .seconds(185))
        }
        guard Task.isCancelled else { return reply }
        // Its own task: this one is cancelled, and the engine should stop the run too.
        if let runID { Task { _ = await gateway.post("/api/coach-run/cancel", .object(["runId": .string(runID)])) } }
        return nil
    }

    /// A failed or stopped message goes back to the field, as on the web.
    private func restoreDraft() {
        guard let last = messages.last, last.role == "user" else { return }
        messages.removeLast()
        if draft.isEmpty { draft = last.content }
    }

    /// The web's status line for a run still working.
    static func progress(_ result: JSONValue) -> String {
        switch result.text("state") {
        case "reviewing": "Inspecting the draft page…"
        case "checking": "Checking your selected changes…"
        default: (result["iteration"]?.integerValue ?? 0) > 0 ? "Refining the response…" : "Working on your request…"
        }
    }
}
