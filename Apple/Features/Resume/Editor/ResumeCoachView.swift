import SwiftUI

// resume-builder/app/app.js `renderCoach` and `sendCoachMessage` (app.js:2980-3330), the editor's
// Coach tab, as the design prototype draws it (design/ResumeCoach.dc.html, polish pass): the
// conversation, the web's empty state, its starters as the AI Coach's suggestion lines just above
// the composer while the chat is empty (owner, 2026-10-29: the same lines as the AI Coach's), and
// the app's shared composer (`AIComposer`) with dictation.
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
// expires with the engine's other idle runs. The conversation and its proposals live in
// `ResumeCoach`, which the editor keeps, so Review's Fix resume with AI runs here too. Above the
// composer, Coach's permission as the web's menu (Ask before changes, Full control, Read only);
// under a reply, its proposed changes (`ResumeCoachProposalCard`). Beside the permission, the
// web's New chat and History (`ResumeCoachHistorySheet`), each resume's chats saved on the device.
// Voice is the Resume Builder's GPT-Live (voice.mjs, LiveVoice.swift): a spoken turn is the typed one.

struct ResumeCoachView: View {
    /// The section, item or bullet last opened or typed in on the Resume tab.
    let nodeID: String?
    let coach: ResumeCoach
    /// The editor's open tab is this one. Leaving it stops dictation and voice and saves the chat,
    /// as closing the tab did when each tab was torn down.
    var active = true

    @State private var library = ResumeLibrary.shared
    @State private var speech = SpeechRecognizer()
    @State private var live = LiveVoice()
    @State private var showingHistory = false
    /// What the field shows while typing. Kept here and written to `coach.draft` when typing
    /// pauses, a message goes, or the tab closes: `draft` lives in `coach.chats`, which Review reads,
    /// so writing it on every keystroke made the Review page redraw for each letter and typing here
    /// dropped words.
    @State private var text = ""
    @State private var settling: Task<Void, Never>?
    /// What `flush` last wrote, so its own echo from `coach.draft` isn't taken for a draft set
    /// elsewhere and written over words typed since.
    @State private var written = ""
    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    init(nodeID: String?, coach: ResumeCoach, active: Bool = true) {
        self.nodeID = nodeID
        self.coach = coach
        self.active = active
    }

    /// The web's starters that work here, with its prompts.
    static let starters: [(title: String, prompt: String)] = [
        ("Rewrite a bullet", "Improve the selected line or bullet using only its existing facts. If nothing is selected, ask which activity to work on."),
        ("Draft from notes", "Help me turn my notes into resume content. Ask me about my role, work, and results, then draft using only the facts I provide."),
        ("Adjust formatting", "Help me adjust my resume’s formatting. Ask which colors, fonts, or spacing I want to change, then propose the changes for me to review."),
    ]

    /// Each starter's duotone icon and fill, in the AI Coach starters' three fills.
    private static let starterIcons: [(name: String, fill: Int)] = [("list-bullets", 0), ("notebook", 3), ("paint-brush", 2)]

    /// `COACH_MESSAGE_LIMIT`, `COACH_INPUT_LIMIT`.
    static let messageLimit = 8
    static let inputLimit = 8000

    var body: some View {
        let aiOn = library.engine?.aiConfigured == true
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if coach.messages.isEmpty { empty(aiOn) }
                ForEach(coach.messages) { row($0) }
                if let progress = coach.progressLine {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(progress)
                            .textStyle(.callout)
                            .foregroundStyle(.muted)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let status = coach.status {
                    Text(status.text)
                        .textStyle(.callout)
                        .foregroundStyle(status.warns ? Color.weak : Color.muted)
                }
                if let error = coach.storageError {
                    Text(error)
                        .textStyle(.callout)
                        .foregroundStyle(.weak)
                }
            }
            .padding(Space.gutter)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        // A conversation sits at its latest message; the empty state sits in the middle, not under
        // half a screen of nothing.
        .defaultScrollAnchor(coach.messages.isEmpty ? .center : .bottom)
        .scrollDismissesKeyboard(.interactively)
        .background(.page)
        .safeAreaBar(edge: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                if coach.messages.isEmpty {
                    starterLines(aiOn)
                }
                HStack(spacing: 0) {
                    if aiOn { permissionMenu }
                    Spacer(minLength: 8)
                    chatButton("New chat", icon: "web.rb-new-chat", hint: "Start a new chat. This conversation stays in History.") {
                        flush()
                        coach.newChat()
                    }
                    chatButton("History", icon: "web.rb-chat-history", hint: "Reopen a previous chat") {
                        flush()
                        coach.save()
                        showingHistory = true
                    }
                }
                AIComposer(
                    value: text,
                    onChange: { typed in
                        text = typed
                        settling?.cancel()
                        settling = Task {
                            try? await Task.sleep(for: .milliseconds(600))
                            if !Task.isCancelled { flush() }
                        }
                    },
                    onSend: { send(nil) },
                    onStop: { coach.stop() },
                    label: "Message Coach",
                    placeholder: placeholder,
                    field: $focused,
                    busy: coach.busy,
                    disabled: !aiOn,
                    dictating: speech.listening,
                    transcribing: speech.transcribing,
                    onCancelDictate: { speech.abort() },
                    level: { speech.level() },
                    onDictate: {
                        if speech.listening {
                            // The gateway's last words land a moment after the mic stops.
                            Task { text = await speech.finish(); flush() }
                        } else {
                            flush()
                            speech.start(from: coach.draft)
                        }
                    },
                    onVoice: {
                        live.start(mode: .resume) { [coach, nodeID] said in try await coach.voiceTurn(said, nodeID: nodeID) }
                    },
                    voiceReady: live.voiceReady,
                    actions: [],
                    error: live.statusLine ?? live.blocked ?? speech.error,
                    voiceActive: live.voiceActive,
                    voiceMicOff: live.voiceMicOff,
                    onMuteVoice: { live.setMuted(!live.muted) },
                    onEndVoice: { live.stop() },
                    voiceOrb: AnyView(LiveVoiceOrb(voice: live)),
                    // Composer v2, as the AI Coach's.
                    style: .surface
                )
            }
            .padding(.horizontal, Space.gutter)
            .padding(.vertical, Space.tight)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .onChange(of: speech.transcript) {
            if speech.listening { text = speech.transcript }
        }
        .onAppear { text = coach.draft }
        // A draft set elsewhere: sent, restored from History, or spoken.
        .onChange(of: coach.draft) { _, draft in if draft != text, draft != written { text = draft } }
        .onChange(of: coach.status) { _, status in
            // The web's role="status".
            if let status { AccessibilityNotification.Announcement(status.text).post() }
        }
        .task { await live.refreshAvailability() }
        .onDisappear { leave() }
        .onChange(of: active) { _, now in if !now { leave() } }
        .sheet(isPresented: $showingHistory) { ResumeCoachHistorySheet(coach: coach) }
    }

    private func leave() {
        flush()
        speech.stop()
        live.stop(now: true)
        coach.save()
    }

    /// New chat and History: the web's quiet icon buttons, waiting while Coach works.
    private func chatButton(_ label: String, icon: String, hint: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, icon: icon)
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.muted)
        .disabled(coach.busy)
        .accessibilityHint(hint)
    }

    /// The web's permission picker (`#coach-permission`): what Coach may do, with each choice's line.
    private var permissionMenu: some View {
        Menu {
            Picker("How can Coach edit your resume?", selection: Binding(
                get: { coach.permission },
                set: { coach.setPermission($0) }
            )) {
                ForEach(ResumeCoach.Permission.allCases) { permission in
                    Label {
                        Text(permission.label)
                        Text(permission.detail)
                    } icon: {
                        Image(systemName: permission.symbol)
                    }
                    .tag(permission)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label {
                // Every choice held in place, so the menu keeps its width when it changes.
                ZStack(alignment: .leading) {
                    ForEach(ResumeCoach.Permission.allCases) { Text($0.label).hidden() }
                    Text(coach.permission.label)
                }
            } icon: {
                Image(systemName: coach.permission.symbol)
            }
            .textStyle(.calloutMedium)
            .foregroundStyle(.muted)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .accessibilityLabel("Coach permissions: \(coach.permission.label)")
        .accessibilityHint(coach.permission.help)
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

    /// The empty state (Figma 72), as the AI Coach's: the greeting at Large Title and its line in Body,
    /// centred; the starters are lines above the composer (`starterLines`).
    private func empty(_ aiOn: Bool) -> some View {
        VStack(spacing: Space.snug) {
            Text("Make your experience stand out.")
                .textStyle(.largeTitle)
                .foregroundStyle(.inkStrong)
                .multilineTextAlignment(.center)
            Text(aiOn ? coach.permission.help : "\(ResumeGateway.aiOff) Editing, review checks and downloads still work.")
                .textStyle(.body)
                .foregroundStyle(.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Space.loose)
    }

    /// The starters as the AI Coach's suggestion lines (`StarterRow`), each sending at once.
    private func starterLines(_ aiOn: Bool) -> some View {
        ActionList(title: "Conversation starters") {
            ForEach(Array(Self.starters.enumerated()), id: \.offset) { i, starter in
                StarterRow(
                    icon: Self.starterIcons[i].name, fill: Curriculum.iconFill(row: Self.starterIcons[i].fill),
                    title: starter.title
                ) { send(starter.prompt) }
                .disabled(!aiOn || coach.busy)
            }
        }
    }

    @ViewBuilder private func row(_ message: ResumeCoach.Message) -> some View {
        if message.role == "user" {
            Text(message.content)
                .textStyle(.body)
                .foregroundStyle(.ink)
                .textSelection(.enabled)
                .padding(.horizontal, Space.base)
                .padding(.vertical, Space.snug)
                .background(.row, in: .rect(cornerRadius: 22, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityLabel("Your message: \(message.content)")
        } else {
            VStack(alignment: .leading, spacing: 12) {
                CoachRichText(text: message.content)
                    .textSelection(.enabled)
                if message.proposal != nil {
                    ResumeCoachProposalCard(coach: coach, message: message)
                }
            }
        }
    }

    // MARK: Run (sendCoachMessage, runCoachWorkingCopy)

    private func flush() {
        settling?.cancel()
        written = text
        if coach.draft != text { coach.draft = text }
    }

    /// Sends `prompt` (a starter), or the field when nil.
    private func send(_ prompt: String?) {
        flush()
        // Voice on: typing goes to the voice, as a turn it answers aloud.
        if prompt == nil, live.voiceActive {
            live.sendText(coach.draft)
            text = ""
            coach.draft = ""
            return
        }
        // Dictating: wait for the last words, then send.
        if speech.listening {
            Task {
                text = await speech.finish()
                send(prompt)
            }
            return
        }
        coach.send(prompt, nodeID: nodeID)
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

    /// The web's status line for a run still working.
    static func progress(_ result: JSONValue) -> String {
        switch result.text("state") {
        case "reviewing": "Inspecting the draft page…"
        case "checking": "Checking your selected changes…"
        default: (result["iteration"]?.integerValue ?? 0) > 0 ? "Refining the response…" : "Working on your request…"
        }
    }
}
