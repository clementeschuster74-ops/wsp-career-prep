import SwiftUI

// resume-builder/app/app.js `openBulletCoach`, `generateProposals`, `refineProposal` and
// `acceptProposal`, with resume-builder/embedded.mjs's quick refinements (2026-10-28): Rewrite with
// AI for one bullet, as a sheet. Top to bottom: the original as a quote; while it writes, the status
// with Cancel; the suggestion (editable) with its version ("‹ 2 of 3 ›"); Replace bullet (⌘↩) and
// Try another; chips that send at once (Shorter, More impact, Add a number, More formal) and a
// one-line "Describe a change"; the facts to clarify; the reason. One bullet is one /api/proposals
// call; Replace checks the edit with /api/validate-proposal before it changes the resume, then the
// sheet closes and the editor's toast says "Bullet replaced" with Undo, as the web's.
//
// What changed and why: the web's dialog also holds the Bullet Coach's settings (goal, lines,
// supporting facts, provider) under a fold-out that its refinements replaced; the sheet keeps the
// refinements and the bullet's saved line target. A margin-fit rewrite ("Rewrite to fit") and
// "Add as new bullet" stay on the web.

struct ResumeRewriteSheet: View {
    let nodeID: String
    /// The change was made: the editor shows its toast with Undo.
    let applied: (String) -> Void

    @State private var library = ResumeLibrary.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The last reply's binding (`sourceHash`) and questions; the options gathered so far.
    @State private var bundle: JSONValue?
    @State private var options: [JSONValue] = []
    @State private var edits: [String: String] = [:]
    @State private var prompts: [String: String] = [:]
    @State private var index = 0
    @State private var working: Task<Void, Never>?
    @State private var checking: Task<Void, Never>?
    /// The student pressed Cancel on the request in flight.
    @State private var stopped = false
    @State private var status: String?
    @State private var ask = ""
    /// The resume generation the options were written for.
    @State private var generation = -1

    /// app.js `REWRITE_GOALS`.
    private static let goals = [
        "improve": "Improve clarity and phrasing while preserving every supported fact.",
        "shorter": "Make this bullet more concise, preserving its key facts.",
        "quantitative": "Use only verified metrics in Supporting facts. Ask for missing numbers; never invent a metric.",
        "professional": "Use a precise, professional finance resume tone.",
    ]
    /// embedded.mjs `REFINES`: label, rewrite style, instruction.
    private static let refines = [
        ("Shorter", "shorter", ""),
        ("More impact", "custom", "Lead with a strong action verb and end on the result. Keep every fact as written."),
        ("Add a number", "quantitative", ""),
        ("More formal", "professional", ""),
    ]

    private var node: JSONValue? { library.current.flatMap { ResumeTree.node($0, nodeID) } }
    private var option: JSONValue? { options.indices.contains(index) ? options[index] : nil }
    private var optionID: String { option?.text("id") ?? "" }
    private var text: String { edits[optionID] ?? option?.text("text") ?? "" }
    private var busy: Bool { working != nil || checking != nil }
    private var stale: Bool { generation != library.generation && !options.isEmpty }
    private var targetLines: Int { node?["targetLines"]?.integerValue.map { min(max($0, 1), 6) } ?? 2 }

    var body: some View {
        NavigationStack {
            Form {
                Section("Original") {
                    Text(verbatim: node?.text("text") ?? "")
                        .font(.inter(.regular, size: 16, relativeTo: .body))
                        .foregroundStyle(.cardBody)
                }
                if working != nil || status != nil || (options.isEmpty && stopped) {
                    Section { statusRow }
                }
                if option != nil {
                    suggestion
                    refinements
                    details
                }
            }
            .navigationTitle("Rewrite with AI")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                SheetClose { close() }
            }
        }
        .task { if options.isEmpty, working == nil { generate(instruction: Self.goals["improve"]!) } }
        .onDisappear { working?.cancel(); checking?.cancel() }
    }

    // MARK: Parts

    /// What it's doing: a pulsing dot and the words, Cancel beside them; or what went wrong.
    @ViewBuilder private var statusRow: some View {
        if working != nil {
            HStack(spacing: 10) {
                // The pulse shows work in progress and goes with this row when the work ends; with
                // Reduce Motion a plain spinner instead.
                if reduceMotion {
                    ProgressView().controlSize(.small).tint(.brand).accessibilityHidden(true)
                } else {
                    Circle().fill(Color.brand).frame(width: 8, height: 8)
                        .phaseAnimator([1.0, 0.35]) { dot, opacity in dot.opacity(opacity) }
                            animation: { _ in .easeInOut(duration: 0.8) }
                        .accessibilityHidden(true)
                }
                Text("Writing your suggestion…").foregroundStyle(.cardBody)
                Spacer(minLength: 8)
                Button("Cancel") {
                    working?.cancel()
                    working = nil
                    stopped = true
                }
                .buttonStyle(.borderless)
            }
            .font(.inter(.regular, size: 15, relativeTo: .subheadline))
        } else {
            if let status {
                Text(status)
                    .font(.inter(.regular, size: 15, relativeTo: .subheadline))
                    .foregroundStyle(.weak)
            }
            // Nothing to show after a Cancel or a failure: ask again from here.
            if options.isEmpty {
                Button("Try again") { generate(instruction: Self.goals["improve"]!) }
                    .font(.inter(.medium, size: 15, relativeTo: .subheadline))
                    .foregroundStyle(.brand)
                    .buttonStyle(.borderless)
            }
        }
    }

    private var suggestion: some View {
        Section {
            TextField("Suggestion", text: Binding(get: { text }, set: { edits[optionID] = $0 }), axis: .vertical)
                .font(.inter(.regular, size: 16, relativeTo: .body))
                .lineLimit(2...8)
                .disabled(busy)
                .accessibilityLabel("Edit suggested rewrite")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { actions }
                VStack(alignment: .leading, spacing: 8) { actions }
            }
            .listRowSeparator(.hidden)
        } header: {
            HStack {
                Text("Suggestion")
                Spacer()
                if options.count > 1 { versions }
            }
            .textCase(nil)
        }
    }

    @ViewBuilder private var actions: some View {
        Button(checking != nil ? "Checking…" : "Replace bullet") { replace() }
            .pillButton(.primary)
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(busy || stale || Utils.trim(text).isEmpty)
        Button("Try another") { tryAnother() }
            .pillButton(.secondary)
            .disabled(busy || stale)
    }

    /// "‹ 2 of 3 ›": steps through the versions.
    private var versions: some View {
        HStack(spacing: 0) {
            Button { index -= 1 } label: { Image(icon: "lucide.chevron-left").frame(width: 44, height: 44) }
                .disabled(index <= 0 || busy)
                .accessibilityLabel("Previous version")
            Text("\(index + 1) of \(options.count)")
                .monospacedDigit()
                .textCase(nil)
                .rollingNumber()
            Button { index += 1 } label: { Image(icon: "lucide.chevron-right").frame(width: 44, height: 44) }
                .disabled(index >= options.count - 1 || busy)
                .accessibilityLabel("Next version")
        }
        .buttonStyle(.borderless)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Versions")
    }

    /// The quick refinements: chips that send at once, and a one-line instruction.
    private var refinements: some View {
        Section {
            Flow(spacing: 8) {
                ForEach(Self.refines, id: \.0) { label, style, instruction in
                    Button(label) { refine(style: style, instruction: instruction) }
                        .outlineButton()
                        .disabled(busy || stale)
                }
            }
            HStack(spacing: 8) {
                TextField("Describe a change", text: $ask)
                    .submitLabel(.send)
                    .onSubmit(sendAsk)
                    // The web's maxLength.
                    .onChange(of: ask) { if ask.count > 300 { ask = String(ask.prefix(300)) } }
                    .accessibilityLabel("Tell Wall Street Prep what to change")
                Button(action: sendAsk) {
                    Image(icon: "lucide.arrow-right").frame(width: 44, height: 44)
                }
                .buttonStyle(.borderless)
                .disabled(busy || stale || Utils.trim(ask).isEmpty)
                .accessibilityLabel("Rewrite with this change")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Change the suggestion")
    }

    /// The facts the AI asks for, and why it wrote this version.
    @ViewBuilder private var details: some View {
        let questions = (bundle?["questions"]?.items ?? []).map { $0.text("question") }.filter { !$0.isEmpty }
        if !questions.isEmpty {
            Section("Facts to clarify") {
                ForEach(questions, id: \.self) { Text($0).font(.inter(.regular, size: 15, relativeTo: .subheadline)) }
            }
        }
        if let reason = option?.text("rationale"), !reason.isEmpty {
            Section {
                DisclosureGroup("View reason") {
                    Text(reason).font(.inter(.regular, size: 15, relativeTo: .subheadline)).foregroundStyle(.cardBody)
                }
            }
        }
    }

    // MARK: Writing

    private func sendAsk() {
        let instruction = Utils.trim(ask)
        guard !instruction.isEmpty, !busy, !stale else { return }
        ask = ""
        refine(style: "custom", instruction: instruction)
    }

    /// app.js `refineProposal`: a new version of the one showing, in that style or with that change.
    private func refine(style: String, instruction: String) {
        guard let option, !busy else { return }
        let rewrite = [Self.goals[style] ?? "", instruction].filter { !$0.isEmpty }.joined(separator: " ")
        generate(instruction: rewrite, source: text, feedback: option.text("feedback"))
    }

    /// Try another: a different approach to the version showing.
    private func tryAnother() {
        guard let option, !busy else { return }
        let again = "Try a different approach to this alternative."
        let prompt = prompts[optionID] ?? ""
        let rewrite = prompt.hasPrefix(again) ? prompt : [again, prompt].filter { !$0.isEmpty }.joined(separator: " ")
        generate(instruction: rewrite, source: text, feedback: option.text("feedback"))
    }

    /// app.js `generateProposals`: one /api/proposals call for this bullet; the new versions join
    /// the ones already here, and the first new one shows.
    private func generate(instruction: String, source: String = "", feedback: String = "") {
        guard let resume = library.current, node != nil else { return }
        status = nil
        stopped = false
        let started = library.generation
        let keep = generation == started ? options : []
        let body: JSONValue = .object([
            "resume": resume, "nodeId": .string(nodeID), "field": .string("text"),
            "rewriteInstruction": .string(instruction), "sourceDraft": .string(source), "feedback": .string(feedback),
            "evidence": .string(""), "jobText": .string(resume["target"]?.text("jobText") ?? ""),
            "fitMode": .string("lines"), "targetLines": .number(Double(targetLines)),
        ])
        working = Task {
            let reply = await ResumeGateway.live.post("/api/proposals", body, timeout: .seconds(45))
            guard !Task.isCancelled else { return }
            defer { working = nil }
            switch reply {
            case .json(let result):
                guard library.generation == started else {
                    status = "The resume or selected bullet changed. Draft new proposals."
                    return
                }
                let fresh = result["options"]?.items ?? []
                guard !fresh.isEmpty else {
                    status = ResumeGateway.unreadable.message
                    return
                }
                for item in fresh { prompts[item.text("id")] = instruction }
                bundle = result
                generation = started
                options = keep + fresh
                withAnimation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion)) { index = keep.count }
            case .failed(let error):
                status = error.message
            case .file:
                status = ResumeGateway.unreadable.message
            }
        }
    }

    // MARK: Replacing

    /// app.js `acceptProposal` (replace): the engine checks the edited text against this bullet as
    /// it was proposed, then the bullet takes it as its own change, which Undo reverses.
    private func replace() {
        guard let option, let bundle, let resume = library.current, !busy, !stale else { return }
        let edited = Utils.trim(text)
        var sent = option
        sent["text"] = .string(edited)
        let body: JSONValue = .object([
            "resume": resume, "nodeId": .string(nodeID), "field": .string("text"),
            "sourceHash": bundle["sourceHash"] ?? .string(""), "evidence": .string(""),
            "jobText": .string(resume["target"]?.text("jobText") ?? ""), "fitMode": .string("lines"),
            "targetLines": .number(Double(targetLines)), "option": sent, "applyMode": .string("replace"),
        ])
        let started = library.generation
        status = nil
        checking = Task {
            defer { checking = nil }
            let reply = await ResumeGateway.live.post("/api/validate-proposal", body, timeout: .seconds(45))
            // Closed while checking: the student backed out, so nothing is applied.
            guard !Task.isCancelled else { return }
            guard library.generation == started else {
                status = "The resume, proposal, evidence, or fit target changed during validation. No changes were applied."
                return
            }
            switch reply {
            case .json(let result):
                let patch = result["patch"]
                guard result["valid"]?.flagValue == true, patch?.text("op") == "replace_text", patch?.text("value") == edited,
                      patch?.text("nodeId") == nodeID
                else {
                    status = "The validated proposal did not match this edit. Nothing was applied."
                    return
                }
                do {
                    let lines = targetLines
                    try library.mutate(versionLabel: "Replaced Coach bullet") { resume in
                        _ = ResumeTree.update(&resume, nodeID) { node in
                            node["text"] = .string(edited)
                            node["formatting"] = nil
                            node["fitMode"] = .string("lines")
                            node["targetLines"] = .number(Double(lines))
                        }
                    }
                    applied("Bullet replaced")
                    dismiss()
                } catch {
                    status = error.localizedDescription
                }
            case .failed(let error):
                status = error.message
            case .file:
                status = ResumeGateway.unreadable.message
            }
        }
    }

    private func close() {
        working?.cancel()
        working = nil
        checking?.cancel()
        dismiss()
    }
}

/// The bullet the editor's Rewrite with AI sheet is open on.
struct RewriteTarget: Identifiable {
    let id: String
}
