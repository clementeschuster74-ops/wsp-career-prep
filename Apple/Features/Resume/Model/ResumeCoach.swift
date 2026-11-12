import CryptoKit
import Foundation
import Observation

/// The editor's Coach conversation (resume-builder/app/app.js `sendCoachMessage`,
/// `checkCoachSelection`, `applyCoachDraft`, `executeCoachAppAction`, the permission menu
/// app.js:148-188), shared by the Coach tab and Review's Fix resume with AI, so both see the same
/// run. Coach's permission (Ask before changes, Full control, Read only) is kept on the device under
/// the web's key. A reply may carry a proposal: the student picks its changes, has the engine check
/// the selection when it ran on a working copy (`/api/coach-run/start` with the proposal), and
/// applies them through `/api/validate-coach-edits`, whose candidate the library takes only after
/// state.mjs `applyValidatedCandidate`'s checks. Full control applies a proposal at once and runs
/// the reply's app action (open a view, undo, redo). Each resume keeps its chats
/// (`ResumeChatStore`): New chat, and Chat history to reopen or delete one; a chat is named by the
/// engine (`/api/chat-title`) after its first reply. While Coach works, the chat stays put: New
/// chat and History wait for it, so a reply never lands in another chat.
@MainActor @Observable
final class ResumeCoach {
    enum Permission: String, CaseIterable, Identifiable {
        case ask, auto, readOnly = "read-only"

        var id: String { rawValue }

        var label: String {
            switch self {
            case .ask: "Ask before changes"
            case .auto: "Full control"
            case .readOnly: "Read only"
            }
        }

        var detail: String {
            switch self {
            case .ask: "Review each draft before applying it."
            case .auto: "Open app views and apply checked resume changes."
            case .readOnly: "Get advice without changing your resume."
            }
        }

        var help: String {
            switch self {
            case .ask: "Review and apply each proposed change. Undo is available."
            case .auto: "Coach can open app views and apply validated resume edits. Undo is available."
            case .readOnly: "Coach can give advice but cannot apply edits."
            }
        }

        /// The web's hand, shield and lock glyphs.
        var symbol: String {
            switch self {
            case .ask: "lucide.hand"
            case .auto: "lucide.shield-check"
            case .readOnly: "lucide.lock"
            }
        }
    }

    struct Message: Identifiable, Equatable {
        let id = UUID()
        let role: String
        var content: String
        var focus: JSONValue?
        /// The resume the reply was written for (`resumeId`, `revision`, `updatedAt`).
        var context: JSONValue?
        var proposal: JSONValue?
        /// The proposal's changes the student unchecked.
        var excluded: [String] = []
        var applied = false
        var appliedChangeIDs: [String] = []
        var appliedRevision: Int?
        /// `appliedChange`: each applied field before and after, so Coach can reverse it.
        var appliedChange: JSONValue?
        /// The selection changed since the engine checked it, or its check failed.
        var reviewRejected = false
        /// The web's fields this app doesn't use (a grade, a job), kept as saved.
        var extra: [String: JSONValue] = [:]

        /// The message as the run reads it, with the proposal's state.
        func json(stale: Bool) -> JSONValue {
            var fields: [String: JSONValue] = ["role": .string(role), "content": .string(content)]
            if let context { fields["context"] = context }
            if role == "user", let focus { fields["focus"] = focus }
            if let grade = extra["grade"] { fields["grade"] = grade }
            if role == "assistant", proposal != nil {
                fields["proposalState"] = .string(applied ? "applied" : stale ? "stale" : "pending")
            }
            return .object(fields)
        }
    }

    struct Status: Equatable {
        let text: String
        let warns: Bool
    }

    /// A checked selection's page, before and after (PNG).
    struct Preview: Equatable {
        let before: Data
        let after: Data
    }

    static let permissionKey = "ai-resume-builder:coach-permission:v1"
    /// The web's prompt for the assessment (`assessCurrentResume`).
    static let assessPrompt = "Review the current resume’s writing, evidence and finished page. Give a concise assessment and actionable priorities without changing facts."
    static let readOnlyRefusal = "Coach is read only. Change permissions to apply edits."
    /// The change kinds Fix resume with AI may apply without review.
    static let automaticKinds: Set<String> = ["replace-field", "set-formatting", "reorder"]

    private let library: ResumeLibrary
    private let defaults: UserDefaults
    private let store: ResumeChatStore

    /// The resume whose chats these are ("" until the editor loads one).
    private(set) var resumeID = ""
    private(set) var chats: [Chat]
    private(set) var activeChatID: String
    /// Saved chats that can't be read or kept, in the web's words; nothing is saved over them.
    private(set) var storageError: String?
    @ObservationIgnored private var blocked = false
    @ObservationIgnored private var naming: Set<String> = []
    /// The resume to open once the run under way has stopped.
    @ObservationIgnored private var pendingLoad: String?

    /// The open chat's messages and unsent draft.
    var messages: [Message] {
        get { chats[active].messages }
        set { chats[active].messages = newValue }
    }

    var draft: String {
        get { chats[active].draft }
        set { chats[active].draft = newValue }
    }

    private var active: Int { chats.firstIndex { $0.id == activeChatID } ?? 0 }
    /// The run's progress line while it works.
    private(set) var progress: String?
    private(set) var status: Status?
    private(set) var running: Task<Void, Never>?
    private(set) var permission: Permission
    private var permissionVersion = 0
    private(set) var previews: [String: Preview] = [:]
    @ObservationIgnored private var previewOrder: [String] = []
    /// Opens an app view for Full control's app actions (a target and, for Resume, an item); false
    /// when the app has no such view. The editor sets it.
    @ObservationIgnored var open: ((String, String?) -> Bool)?
    /// What Review flags right now, which Coach reads with every request as data (`currentFindings`).
    /// The editor sets it.
    @ObservationIgnored var currentFindings: () -> [JSONValue] = { [] }

    /// A "Fix resume with AI" run (app.js `fixAllRun`): the finding it is on, of how many.
    struct FixRun: Equatable {
        var at = 0
        let total: Int
        var stopped = false
    }

    private(set) var fixRun: FixRun?
    /// The assessment's failure line, while "Retry assessment" is offered.
    private(set) var gradeFailed: String?
    /// Whether the run under way is the assessment.
    private(set) var assessing = false
    /// How many assessments have come back, so Review can show the AI checklist for a new one.
    private(set) var graded = 0

    init(library: ResumeLibrary = .shared, defaults: UserDefaults = .standard, store: ResumeChatStore = .shared) {
        self.library = library
        self.defaults = defaults
        self.store = store
        permission = Permission(rawValue: defaults.string(forKey: Self.permissionKey) ?? "") ?? .ask
        let first = Chat.new()
        chats = [first]
        activeChatID = first.id
        Self.live.add(self)
    }

    /// The open editors' coaches, so the shell's flush can save their chats, unsent draft included.
    private static let live = NSHashTable<ResumeCoach>.weakObjects()

    /// Saves every open editor's chats (the shell's scene-phase flush).
    static func saveOpen() {
        for coach in live.allObjects { coach.save() }
    }

    // MARK: Chats (coachArchive, startCoachConversation, selectCoachConversation)

    /// Opens `resumeID`'s chats, after saving the ones open now. A run under way stops first, so
    /// its reply never lands in the other resume's chat.
    func load(_ resumeID: String) {
        guard resumeID != self.resumeID else { return }
        fixRun?.stopped = true
        if let running {
            pendingLoad = resumeID
            running.cancel()
            return
        }
        save()
        self.resumeID = resumeID
        status = nil
        storageError = nil
        blocked = false
        previews = [:]
        previewOrder = []
        let first = Chat.new()
        switch Self.saved(store.archive(resumeID)) {
        case .empty:
            chats = [first]
            activeChatID = first.id
        case .unreadable:
            chats = [first]
            activeChatID = first.id
            blocked = true
            storageError = "Saved chats could not be read. The saved data is unchanged."
        case .chats(let saved, let activeID):
            chats = saved
            activeChatID = activeID
        }
    }

    /// `saveCoachSession`: the resume's chats in the web's archive shape, while the resume is
    /// still in the library (its chats go when it is deleted).
    func save() {
        guard !blocked, library.resume(resumeID) != nil else { return }
        let archive: JSONValue = .object([
            "version": .number(2), "activeId": .string(activeChatID), "chats": .array(chats.map(\.stored)),
        ])
        guard archive.canonical.count <= ResumeChatStore.limit else {
            storageError = "Chat history reached its 1.5-million-character limit. Delete unneeded chats and retry."
            return
        }
        storageError = nil
        store.save(resumeID, archive)
    }

    /// The chats newest first, as Chat history lists them.
    var history: [Chat] { chats.sorted { $0.updatedAt > $1.updatedAt } }

    /// New chat: a fresh chat, unless the open one is still empty.
    func newChat() {
        guard !busy else { return }
        let current = chats[active]
        guard !current.messages.isEmpty || !current.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let chat = Chat.new()
        chats.append(chat)
        activeChatID = chat.id
        status = nil
        save()
    }

    func select(_ id: String) {
        guard !busy, chats.contains(where: { $0.id == id }) else { return }
        activeChatID = id
        status = nil
        save()
    }

    /// `deleteCoachConversation`: the last one gone leaves a new, empty chat.
    func deleteChat(_ id: String) {
        guard !busy || id != activeChatID else { return }
        chats.removeAll { $0.id == id }
        if chats.isEmpty { chats = [Chat.new()] }
        if !chats.contains(where: { $0.id == activeChatID }) {
            activeChatID = chats[0].id
            status = nil
        }
        save()
    }

    /// `nameCoachConversation`: the engine names a chat once it has a reply; the chat keeps its
    /// first message as its name when that fails.
    private func nameChat(_ chatID: String) {
        guard library.engine?.aiConfigured == true, !naming.contains(chatID),
              let chat = chats.first(where: { $0.id == chatID }), chat.title == nil,
              let message = chat.messages.first(where: { $0.role == "user" })?.content,
              !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, message.count <= 6000,
              chat.messages.contains(where: { $0.role == "assistant" }), let resume = library.current
        else { return }
        naming.insert(chatID)
        let owner = resumeID
        Task {
            let reply = await ResumeGateway.live.post("/api/chat-title", .object(["message": .string(message), "resume": resume]),
                                                      timeout: .seconds(12))
            guard let title = reply.value?["title"]?.textValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !title.isEmpty, title.count <= 60, owner == resumeID,
                  let index = chats.firstIndex(where: { $0.id == chatID }), chats[index].title == nil
            else { return }
            chats[index].title = title
            save()
        }
    }

    var busy: Bool { running != nil || fixRun != nil }

    /// The status line while Coach works (`renderCoach`'s `progress`): which finding a Fix run is on.
    var progressLine: String? { fixRun.map { "Fixing \($0.at) of \($0.total)…" } ?? progress }

    /// One spoken (or typed-while-talking) turn for live voice (the Resume Builder's voice.mjs, mode
    /// "resume"): the same run as the composer, answered with Coach's reply. Throws when nothing was
    /// sent or no reply came, so voice says it couldn't reach Coach rather than inventing a line.
    func voiceTurn(_ said: String, nodeID: String?) async throws -> String {
        try await LiveVoice.wait(seconds: 120) { !busy }
        let before = messages.count
        send(said, nodeID: nodeID)
        guard messages.count > before else { throw CancellationError() }
        try await LiveVoice.wait(seconds: 120) { !busy }
        guard let last = messages.last, last.role == "assistant", messages.count > before + 1 else { throw CancellationError() }
        return last.content
    }

    func setPermission(_ value: Permission) {
        guard value != permission else { return }
        permission = value
        defaults.set(value.rawValue, forKey: Self.permissionKey)
        permissionVersion += 1
        running?.cancel()
    }

    func stop() {
        fixRun?.stopped = true
        running?.cancel()
    }

    // MARK: Message state

    /// `coachDraftStale`: the resume moved on since the reply.
    func isStale(_ message: Message) -> Bool {
        guard let current = library.current else { return true }
        return message.context?["revision"]?.integerValue == nil
            || message.context?["revision"]?.integerValue != current["revision"]?.integerValue
            || message.context?.text("updatedAt") != current.text("updatedAt")
    }

    func selection(_ message: Message) -> [String] {
        (message.proposal?["changes"]?.items ?? []).map(\.nodeID).filter { !message.excluded.contains($0) }
    }

    /// `coachReviewMatches`: no working-copy run, or the engine passed exactly this selection.
    func reviewMatches(_ message: Message) -> Bool {
        guard !message.reviewRejected, let proposal = message.proposal else { return false }
        guard !proposal.text("runId").isEmpty else { return true }
        let review = proposal["visualReview"]
        return review?.text("status") == "pass" && (review?["selectedChangeIds"]?.items ?? []).compactMap(\.textValue) == selection(message)
    }

    /// `coachCanUndoApplied`: the applied changes are still the latest step.
    func canUndo(_ message: Message) -> Bool {
        guard message.applied, let current = library.current, current["documentRef"] == nil,
              let revision = message.appliedRevision else { return false }
        return revision == current["revision"]?.integerValue
            && library.undoStack.last?["revision"]?.integerValue == message.context?["revision"]?.integerValue
    }

    func setExcluded(_ id: UUID, change: String, excluded: Bool) {
        guard let index = position(id), !messages[index].applied else { return }
        messages[index].excluded.removeAll { $0 == change }
        if excluded { messages[index].excluded.append(change) }
        save()
    }

    private func position(_ id: UUID) -> Int? { messages.firstIndex { $0.id == id } }

    /// `stateToken`: any change to the library, or another resume opened.
    private func token() -> String { "\(library.activeID):\(library.generation)" }

    private func work(_ body: @escaping @MainActor @Sendable () async -> Void) {
        let chatID = activeChatID
        running = Task {
            await body()
            progress = nil
            running = nil
            assessing = false
            save()
            nameChat(chatID)
            if let next = pendingLoad {
                pendingLoad = nil
                load(next)
            }
        }
    }

    // MARK: Send (sendCoachMessage)

    /// Sends `prompt` (a starter, a Fix, or the assessment), or the field when nil, about `nodeID`.
    /// `mode` is the run's: "auto", "chat" for a Fix that applies what it may, "grade" for the
    /// assessment. `findings` default to what Review flags now, and travel as data (not with the
    /// assessment).
    func send(_ prompt: String?, nodeID: String?, applyAutomatically: Bool = false, mode: String = "auto",
              findings: [JSONValue]? = nil) {
        guard library.engine?.aiConfigured == true, running == nil, fixRun == nil || applyAutomatically else { return }
        let document = library.current?["documentRef"] != nil
        if applyAutomatically, permission == .readOnly || document { return }
        if mode == "grade", document { return }
        let content = (prompt ?? draft).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty, content.unicodeScalars.count <= ResumeCoachView.inputLimit else { return }
        library.endTextEdit()
        guard let resume = library.current else { return }
        let node = nodeID.flatMap { ResumeTree.node(resume, $0) }
        if messages.last?.role == "user", messages.last?.content == content { messages.removeLast() }
        messages.append(Message(role: "user", content: content, focus: node.map { ResumeCoachView.focus(resume, $0) }))
        if prompt == nil { draft = "" }
        chats[active].updatedAt = ResumeLibrary.now()
        save()
        status = nil
        let asked = permission, version = permissionVersion, state = token()
        let sent = findings ?? currentFindings()
        var payload: [String: JSONValue] = [
            "resume": resume, "maxLines": .number(2), "mode": .string(applyAutomatically ? "chat" : mode), "permission": .string(asked.rawValue),
            "messages": .array(messages.suffix(ResumeCoachView.messageLimit).map { $0.json(stale: isStale($0)) }),
        ]
        if !sent.isEmpty, mode != "grade" { payload["findings"] = .array(sent.map(ResumeReview.withoutID)) }
        if let node { payload["selectedNodeId"] = .string(node.nodeID) }
        if let applied = appliedChangeContext(resume) { payload["appliedChange"] = applied }
        let request = JSONValue.object(payload)
        // A single finding's Fix may remove the item it names, or the section holding only that item.
        let removable = sent.count == 1 && applyAutomatically ? sent[0].text("nodeId") : nil
        if mode == "grade" { gradeFailed = nil }
        assessing = mode == "grade"
        work { [self] in
            progress = mode == "grade" ? "Reviewing your resume…" : "Preparing your response…"
            guard let reply = await respond(request, state: state, applyAutomatically: applyAutomatically, mode: mode, removable: removable)
            else { return }
            let current = { self.permissionVersion == version && self.token() == state && !Task.isCancelled }
            if reply.proposal, applyAutomatically || asked == .auto, permission != .readOnly, current() {
                await apply(reply.id)
            }
            if let action = reply.action, asked == .auto, !applyAutomatically, permission == .auto, current(),
               let index = position(reply.id) {
                messages[index].content = perform(action)
            }
        }
    }

    /// Runs the AI assessment of the resume (`assessCurrentResume`); its grade stays in the chat.
    func assess() {
        send(Self.assessPrompt, nodeID: nil, mode: "grade")
    }

    /// "Fix with AI" on one finding (app.js `fixWithAi`): the request goes through the propose,
    /// check and apply flow, so the student applies the proposal (Full control applies it at once).
    func fix(_ finding: JSONValue) {
        guard !busy, library.current?["documentRef"] == nil else { return }
        guard permission != .readOnly else {
            status = Status(text: Self.readOnlyRefusal, warns: true)
            return
        }
        let node = finding.text("nodeId")
        send(ResumeReview.fixPrompt(finding), nodeID: node.isEmpty ? nil : node, findings: [finding])
    }

    /// "Fix resume with AI" (app.js `fixAllWithAi`): the first eight findings one at a time through
    /// the single Fix, applying each change Coach's check passes (Undo restores) and moving on
    /// after an item it can't change or that fails. Coach makes what the existing facts support
    /// without asking; the summary lists what changed, what needs the student's facts and what
    /// failed. A finding on a field this run already changed is left for the next check; Stop, or
    /// leaving the chat, ends the run. Review checks once, at the end.
    func fixAll() async {
        guard let resume = library.current, library.engine?.aiConfigured == true, fixRun == nil, running == nil,
              permission != .readOnly, resume["documentRef"] == nil
        else { return }
        let findings = Array(currentFindings().prefix(8))
        guard !findings.isEmpty else {
            send(ResumeReview.fixPrompt(nil), nodeID: nil, applyAutomatically: true, findings: [])
            return
        }
        let owner = resumeID, chat = activeChatID
        fixRun = FixRun(total: findings.count)
        var changed: [String] = []
        var needsInput: [JSONValue] = [], failed: [JSONValue] = [], later: [JSONValue] = []
        var touched: Set<String> = []
        for finding in findings {
            guard fixRun?.stopped == false, resumeID == owner, activeChatID == chat, library.current?.nodeID == owner else { break }
            fixRun?.at += 1
            let node = finding.text("nodeId"), field = finding.text("field")
            if touched.contains("\(node):\(field)") || (!node.isEmpty && ResumeTree.node(library.current ?? .null, node) == nil) {
                later.append(finding)
                continue
            }
            let start = messages.count
            let prompt = ResumeReview.fixPrompt(finding, noQuestions: true)
            send(prompt, nodeID: node.isEmpty ? nil : node, applyAutomatically: true, findings: [finding])
            await running?.value
            let reply = messages.dropFirst(min(start, messages.count)).last { $0.role == "assistant" }
            if let reply, reply.applied {
                let current = library.current ?? resume
                let fields = library.engine?.designFields ?? .null
                for change in (reply.proposal?["changes"]?.items ?? []) where reply.appliedChangeIDs.contains(change.nodeID) {
                    changed.append(change.text("kind") != "reorder" ? Self.describe(change, in: current, fields: fields)
                        : change.text("targetId") == owner ? "Reordered sections" : "Reordered \(Self.name(change.text("targetId"), in: current))")
                    touched.insert("\(change.text("targetId")):\(change.text("field"))")
                }
                if reply.content.range(of: "\\?|\\b(?:add|share|need|needs|tell me)\\b", options: [.regularExpression, .caseInsensitive]) != nil {
                    needsInput.append(finding)
                }
            } else if fixRun?.stopped == false {
                if reply != nil, status?.warns != true { needsInput.append(finding) } else { failed.append(finding) }
            }
            // A skipped item puts its request back in the composer for a retry; the run moves on instead.
            if draft == prompt { draft = "" }
        }
        let run = fixRun ?? FixRun(total: findings.count)
        fixRun = nil
        guard resumeID == owner else { return }
        func list(_ items: [String]) -> String { items.map { "\n- \($0)" }.joined() }
        func line(_ finding: JSONValue) -> String { (finding.text("label").isEmpty ? "" : "\(finding.text("label")): ") + finding.text("problem") }
        let stopped = run.at < run.total || run.stopped ? "Stopped after \(run.at) of \(run.total). " : ""
        let summary = [
            "\(stopped)\(changed.isEmpty ? "Nothing changed." : "Changed \(changed.count) item\(changed.count == 1 ? "" : "s"). Undo restores each one.")\(list(changed))",
            needsInput.isEmpty ? "" : "Needs your own facts:\(list(needsInput.map(line)))",
            failed.isEmpty ? "" : "Couldn’t fix here, so try Fix with AI on each:\(list(failed.map(line)))",
            later.isEmpty ? "" : "Already changed in this run, so check again before fixing:\(list(later.map(line)))",
        ].filter { !$0.isEmpty }.joined(separator: "\n\n")
        messages.append(Message(role: "assistant", content: summary))
        chats[active].updatedAt = ResumeLibrary.now()
        status = Status(text: "\(stopped)\(changed.count) changed, \(needsInput.count + failed.count + later.count) left for you.", warns: false)
        save()
    }

    /// The run's reply as a message: its id, whether it carries a proposal, and its app action.
    private func respond(_ payload: JSONValue, state: String, applyAutomatically: Bool, mode: String, removable: String?) async
        -> (id: UUID, proposal: Bool, action: JSONValue?)? {
        guard let reply = await ResumeCoachView.run(payload, progress: { self.progress = $0 }) else {
            fail("Coach stopped. Your message is still here.", mode: mode)
            return nil
        }
        guard token() == state else {
            fail("The resume changed. Send again for current guidance. Your message is still here.", mode: mode)
            return nil
        }
        switch reply {
        case .json(let result):
            let text = (result["reply"] ?? result["message"] ?? result["content"])?.textValue ?? ""
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                fail("Coach returned an empty response. Try again.", mode: mode)
                return nil
            }
            if text.count > 6000 {
                fail("Coach returned a response that was too long. Try again.", mode: mode)
                return nil
            }
            guard ["ready", "complete"].contains(result.text("state")) else {
                fail("Coach could not finish checking the draft. Nothing was applied.", mode: mode)
                return nil
            }
            let proposal = Self.validProposal(result["proposal"], fields: library.engine?.designFields ?? .null)
            // Automatic edits keep the structure; a Fix may also remove the item its finding says to
            // remove, or the section holding only that item (both checked by the engine too).
            if applyAutomatically, (proposal?["changes"]?.items ?? []).contains(where: { !Self.allowedAutomatically($0, removable: removable, in: library.current) }) {
                fail("This draft changes the resume’s structure. Nothing was applied. Ask Coach for a specific edit instead.", mode: mode)
                return nil
            }
            if let proposal { keepPreview(result["preview"], for: proposal) }
            var message = Message(role: "assistant", content: text, context: result["context"], proposal: proposal)
            if let grade = result["grade"], grade != .null {
                message.extra["grade"] = grade
                gradeFailed = nil
                graded += 1
            }
            messages.append(message)
            chats[active].updatedAt = ResumeLibrary.now()
            status = applyAutomatically && proposal == nil ? Status(text: "No changes applied. See Coach’s response for details.", warns: false) : nil
            return (message.id, proposal != nil, result["appAction"])
        case .failed(let error):
            fail(error.message, mode: mode)
        case .file:
            fail(ResumeGateway.unreadable.message, mode: mode)
        }
        return nil
    }

    /// `findingRemoval` and the web's list of kinds a Fix applies without review.
    static func allowedAutomatically(_ change: JSONValue, removable: String?, in resume: JSONValue?) -> Bool {
        let kind = change.text("kind")
        if automaticKinds.contains(kind) { return true }
        guard let removable else { return false }
        if kind == "remove-item" { return true }
        let entries = ResumeTree.node(resume ?? .null, change.text("targetId"))?["entries"]?.items?.map(\.nodeID)
        return kind == "delete-section" && !removable.isEmpty && entries?.joined(separator: ",") == removable
    }

    /// A failed or stopped message goes back to the field, as on the web; an assessment offers Retry.
    private func fail(_ text: String, mode: String = "auto") {
        status = Status(text: text, warns: true)
        if mode == "grade" { gradeFailed = text }
        guard let last = messages.last, last.role == "user" else { return }
        messages.removeLast()
        if mode != "grade", draft.isEmpty { draft = last.content }
    }

    // MARK: Check and apply

    /// `checkCoachSelection`: the engine checks exactly the selected changes on a working copy.
    func check(_ id: UUID) {
        guard permission != .readOnly else {
            status = Status(text: Self.readOnlyRefusal, warns: true)
            return
        }
        guard running == nil, let index = position(id), let proposal = messages[index].proposal,
              !messages[index].applied, !isStale(messages[index]), let resume = library.current
        else { return }
        let selected = selection(messages[index])
        guard !selected.isEmpty else { return }
        let version = permissionVersion, state = token()
        messages[index].reviewRejected = true
        work { [self] in
            progress = "Checking your selected changes…"
            let reply = await ResumeCoachView.run(.object([
                "resume": resume, "proposal": proposal, "selectedChangeIds": .array(selected.map(JSONValue.string)),
                "permission": .string(permission.rawValue),
            ]), progress: { self.progress = $0 })
            guard let reply else {
                status = Status(text: "Checking stopped. Nothing was applied.", warns: true)
                return
            }
            guard permissionVersion == version, token() == state, let index = self.position(id) else {
                status = Status(text: "The resume or permissions changed. Nothing was applied.", warns: true)
                return
            }
            switch reply {
            case .json(let result):
                guard ["ready", "complete"].contains(result.text("state")),
                      let checked = Self.validProposal(result["proposal"], fields: library.engine?.designFields ?? .null)
                else {
                    let reason = result["reply"]?.textValue ?? "The selected changes need revision."
                    status = Status(text: "\(reason) Nothing was applied.", warns: true)
                    return
                }
                messages[index].proposal = checked
                messages[index].reviewRejected = false
                keepPreview(result["preview"], for: checked)
                status = Status(text: "Selected changes checked. Review the preview, then apply.", warns: false)
            case .failed(let error):
                status = Status(text: "\(error.message) Nothing was applied.", warns: true)
            case .file:
                status = Status(text: "\(ResumeGateway.unreadable.message) Nothing was applied.", warns: true)
            }
        }
    }

    /// Apply selected changes, from a button.
    func applySelected(_ id: UUID) {
        guard permission != .readOnly else {
            status = Status(text: Self.readOnlyRefusal, warns: true)
            return
        }
        guard running == nil else { return }
        work { [self] in await apply(id) }
    }

    /// `applyCoachDraft`: the engine validates the selection and returns the resume with it
    /// applied, which the library checks before it becomes the open resume (one undo step).
    private func apply(_ id: UUID) async {
        guard permission != .readOnly else { return }
        guard let index = position(id), let proposal = messages[index].proposal, !messages[index].applied,
              !isStale(messages[index]), reviewMatches(messages[index])
        else { return }
        let selected = selection(messages[index])
        guard !selected.isEmpty else { return }
        library.endTextEdit()
        guard let before = library.current else { return }
        let version = permissionVersion, state = token()
        progress = "Checking the selected changes and page fit…"
        let reply = await ResumeGateway.live.post("/api/validate-coach-edits", .object([
            "resume": before, "proposal": proposal, "selectedChangeIds": .array(selected.map(JSONValue.string)),
            "permission": .string(permission.rawValue),
        ]), timeout: .seconds(95))
        guard !Task.isCancelled else {
            status = Status(text: "Validation stopped. Nothing was applied.", warns: true)
            return
        }
        let result: JSONValue
        switch reply {
        case .json(let value): result = value
        case .failed(let error):
            status = Status(text: "\(error.message) Nothing was applied.", warns: true)
            return
        case .file:
            status = Status(text: "\(ResumeGateway.unreadable.message) Nothing was applied.", warns: true)
            return
        }
        guard permission != .readOnly, permissionVersion == version, token() == state, let now = position(id),
              !messages[now].applied, selection(messages[now]) == selected,
              (result["selectedChangeIds"]?.items ?? []).compactMap(\.textValue) == selected
        else {
            status = Status(text: "The resume or selection changed. Ask Coach for a fresh draft. Nothing was applied.", warns: true)
            return
        }
        let chosen = (proposal["changes"]?.items ?? []).filter { selected.contains($0.nodeID) }
        var formatting: [String: JSONValue] = [:]
        for change in chosen where change.text("kind") == "set-formatting" {
            formatting[change.text("field")] = change["value"] ?? .null
        }
        do {
            try library.applyValidatedCandidate(result, formatting: formatting)
        } catch {
            status = Status(text: "\(error.localizedDescription) Nothing was applied.", warns: true)
            return
        }
        guard let after = library.current else { return }
        messages[now].applied = true
        messages[now].appliedRevision = after["revision"]?.integerValue
        messages[now].appliedChangeIDs = selected
        let fields = chosen.map { change in
            (change, ResumeTree.node(before, change.text("targetId"))?[change.text("field")]?.textValue)
        }
        if fields.allSatisfy({ $0.0.text("kind") == "replace-field" && $0.1 != nil }) {
            var context: [String: JSONValue] = [
                "schemaVersion": .string("coach-history-1"), "resumeId": .string(before.nodeID),
                "changes": .array(fields.map { pair -> JSONValue in
                    let (change, old) = pair
                    let target = change.text("targetId"), field = change.text("field")
                    var entry: [String: JSONValue] = [
                        "targetId": .string(target), "field": .string(field), "before": .string(old ?? ""),
                        "after": .string(ResumeTree.node(after, target)?.text(field) ?? ""),
                    ]
                    if let owner = Self.owner(after, target) { entry["owner"] = owner }
                    return .object(entry)
                }),
            ]
            if let revision = before["revision"] { context["baseRevision"] = revision }
            if let revision = after["revision"] { context["appliedRevision"] = revision }
            messages[now].appliedChange = .object(context)
        }
        status = Status(text: "\(selected.count) change\(selected.count == 1 ? "" : "s") applied. Undo restores the previous resume.", warns: false)
    }

    /// Undo on an applied card, while its changes are still the latest step.
    func undoApplied(_ id: UUID) {
        guard running == nil, let index = position(id), canUndo(messages[index]) else { return }
        do {
            try library.undo()
            save()
            status = Status(text: "Change undone.", warns: false)
        } catch {
            status = Status(text: error.localizedDescription, warns: true)
        }
    }

    /// `coachAppliedChangeContext`: the latest applied edit, while every field still reads as applied.
    func appliedChangeContext(_ resume: JSONValue) -> JSONValue? {
        guard let message = messages.last(where: { $0.role == "assistant" && $0.applied }),
              let context = message.appliedChange, context.text("resumeId") == resume.nodeID,
              let changes = context["changes"]?.items, !changes.isEmpty, changes.count == message.appliedChangeIDs.count
        else { return nil }
        let current = changes.allSatisfy { change in
            let target = change.text("targetId")
            return ResumeTree.node(resume, target)?[change.text("field")]?.textValue == change["after"]?.textValue
                && (change["owner"] == nil || Self.owner(resume, target) == change["owner"])
        }
        return current ? context : nil
    }

    // MARK: App actions (executeCoachAppAction)

    static let views = [
        "resume": "Edit", "coach": "Coach", "design": "Design", "preview": "Preview", "review": "Review",
        "document": "document editor", "library": "resume library", "jobs": "Jobs", "contacts": "Contacts",
        "firms": "Firms", "follow-ups": "Follow-ups", "settings": "Coach settings", "history": "chat history",
        "versions": "version history", "download": "download formats",
    ]

    private func perform(_ command: JSONValue) -> String {
        let action = command.text("action")
        if action == "undo" || action == "redo" {
            if command["target"] != nil || command["nodeId"] != nil { return "That history action is unavailable." }
            let redo = action == "redo"
            guard redo ? library.canRedo : library.canUndo else { return "There is nothing to \(action)." }
            do {
                if redo { try library.redo() } else { try library.undo() }
            } catch {
                return error.localizedDescription
            }
            return redo ? "Redid the last change." : "Undid the last change."
        }
        let target = command.text("target")
        guard action == "open", let label = Self.views[target] else { return "That app view is unavailable." }
        let node = command["nodeId"]?.textValue
        if let node, target != "resume" || library.current.flatMap({ ResumeTree.node($0, node) }) == nil {
            return "That resume item is no longer available."
        }
        guard open?(target, node) == true else { return "That app view is unavailable." }
        return "Opened \(node.flatMap { id in library.current.map { Self.name(id, in: $0) } } ?? label)."
    }

    // MARK: Previews

    /// The engine's page images for a checked selection, the four latest kept.
    private func keepPreview(_ value: JSONValue?, for proposal: JSONValue) {
        let hash = proposal.text("proposalHash")
        func image(_ key: String) -> Data? {
            let prefix = "data:image/png;base64,"
            guard let text = value?[key]?.textValue, text.hasPrefix(prefix), text.count < 4_000_000 else { return nil }
            return Data(base64Encoded: String(text.dropFirst(prefix.count)))
        }
        guard !hash.isEmpty, let before = image("before"), let after = image("after") else { return }
        previews[hash] = Preview(before: before, after: after)
        previewOrder.removeAll { $0 == hash }
        previewOrder.append(hash)
        if previewOrder.count > 4 { previews[previewOrder.removeFirst()] = nil }
    }

    // MARK: Rules

    /// The card's checks (`coachDraftMarkup`): a coach-1 proposal of 1 to 24 well-formed changes.
    static func validProposal(_ value: JSONValue?, fields: JSONValue) -> JSONValue? {
        guard let value, value.text("schemaVersion") == "coach-1", let changes = value["changes"]?.items,
              !changes.isEmpty, changes.count <= 24
        else { return nil }
        let valid = changes.allSatisfy { change in
            guard change.fields != nil, change["id"]?.textValue != nil, change["targetId"]?.textValue != nil else { return false }
            if change.text("kind") == "set-formatting" {
                guard let field = change["field"]?.textValue, fields[field] != nil,
                      ResumeRules.validDesignValue(field, change["value"] ?? .null, fields: fields)
                else { return false }
            }
            if change.text("kind") == "reorder" {
                guard let ids = change["orderedIds"]?.items, ids.allSatisfy({ $0.textValue != nil }) else { return false }
            }
            if let bullets = change["bullets"] {
                guard let list = bullets.items, list.allSatisfy({ $0["text"]?.textValue != nil }) else { return false }
            }
            return true
        }
        return valid ? value : nil
    }

    /// `nodeName`: what Coach calls an item.
    static func name(_ id: String, in resume: JSONValue) -> String {
        guard let found = ResumeTree.find(resume, id) else { return id }
        func direct(_ node: JSONValue?) -> String {
            ResumePageSketch.clean(["organization", "title", "label", "role"].map { node?.text($0) ?? "" }.first { !$0.isEmpty } ?? "")
        }
        let label = direct(found.node)
        if !label.isEmpty { return label }
        let text = ResumePageSketch.clean(found.node.text("text"))
        if text.isEmpty { return ResumeNodes.label(found.node) }
        let parent = direct(found.parent)
        if !text.unicodeScalars.contains(where: { CharacterSet.alphanumerics.contains($0) }) {
            return "\(parent.isEmpty ? "Resume" : parent) bullet"
        }
        let excerpt = text.count > 48 ? "\(text.prefix(48))…" : text
        return parent.isEmpty ? excerpt : "\(parent): \(excerpt)"
    }

    /// A Design field's label, as the Design tab shows it.
    static func fieldLabel(_ key: String, fields: JSONValue) -> String {
        ResumeDesignView.labels[key] ?? (fields[key]?.text("label")).flatMap { $0.isEmpty ? nil : $0 } ?? key
    }

    /// `coachChangeDescription`.
    static func describe(_ change: JSONValue, in resume: JSONValue, fields: JSONValue) -> String {
        let name = { (id: String) in
            id == resume.nodeID ? "Resume" : ResumeTree.node(resume, id) != nil ? Self.name(id, in: resume) : "Resume item"
        }
        let target = change.text("targetId")
        let item = change["itemTitle"]?.textValue.flatMap { $0.isEmpty ? nil : $0 } ?? Self.name(target, in: resume)
        switch change.text("kind") {
        case "delete-section":
            let title = change.text("sectionTitle").isEmpty ? Self.name(target, in: resume) : change.text("sectionTitle")
            return "Delete \(title)\(change["hidden"]?.flagValue == true ? " (hidden section)" : "")"
        case "add-section": return "Add \(change.text("sectionTitle"))"
        case "add-entry":
            let entry = [change["fields"]?.text("organization") ?? "", change["fields"]?.text("label") ?? ""].first { !$0.isEmpty }
            return "Add \(entry ?? "entry")"
        case "remove-item": return "Remove \(item)"
        case "set-visibility": return "\(change["visible"]?.flagValue == true ? "Show" : "Hide") \(item)"
        case "set-formatting":
            let field = change.text("field")
            return "\(field.hasPrefix("role") ? "Role text · " : "")\(fieldLabel(field, fields: fields))"
        case "reorder":
            let order = (change["orderedIds"]?.items ?? []).compactMap(\.textValue).map(name).joined(separator: " → ")
            return "\(name(target)): \(order)"
        case "move-activity": return "Move \(name(target)) to \(name(change.text("destinationId")))"
        case "replace-field": return "\(name(target)) · Replace \(change.text("field")) with “\(change.text("value"))”"
        case "add-bullet": return "\(name(target)) · Add bullet: \(change.text("text"))"
        default: return "\(name(target)) · Add \(change.text("role")) at \(change.text("organization"))"
        }
    }

    /// `coachAppliedSummary`.
    static func summary(_ message: Message, in resume: JSONValue, fields: JSONValue) -> String {
        let all = message.proposal?["changes"]?.items ?? []
        let changes = all.filter { message.appliedChangeIDs.contains($0.nodeID) }
        guard !changes.isEmpty else { return "Changes applied." }
        func describe(_ change: JSONValue) -> String {
            let target = change["itemTitle"]?.textValue.flatMap { $0.isEmpty ? nil : $0 } ?? name(change.text("targetId"), in: resume)
            switch change.text("kind") {
            case "replace-field":
                let field = change.text("field")
                let part = ["date": "dates", "text": "wording", "value": "details"][field] ?? field
                return "Updated \(part) for \(target)"
            case "set-formatting": return "Changed \(Self.describe(change, in: resume, fields: fields).lowercased())"
            case "delete-section": return "Removed \(change.text("sectionTitle").isEmpty ? target : change.text("sectionTitle")) section"
            case "add-section": return "Added \(change.text("sectionTitle")) section"
            case "add-entry":
                let entry = [change["fields"]?.text("organization") ?? "", change["fields"]?.text("label") ?? ""].first { !$0.isEmpty }
                return "Added \(entry ?? "entry")"
            case "remove-item": return "Removed \(target)"
            case "set-visibility": return "\(change["visible"]?.flagValue == true ? "Showed" : "Hid") \(target)"
            case "add-bullet": return "Added a bullet to \(target)"
            case "refine-bullet": return "Updated \(target)"
            case "rename-section": return "Renamed \(target) section"
            default: return Self.describe(change, in: resume, fields: fields)
            }
        }
        let labels = changes.prefix(2).map(describe)
        if changes.count == 1 { return "\(labels[0])." }
        return "\(changes.count) of \(all.count) changes applied: \(labels.joined(separator: "; "))\(changes.count > 2 ? "; and more" : "")."
    }

    /// `coachRequestedValue`: a value the student asked for in so many words needs no "Why".
    static func requested(_ change: JSONValue, _ proposal: JSONValue, fields: JSONValue) -> Bool {
        let kind = change.text("kind")
        if kind == "delete-section" || kind == "rename-section" { return true }
        guard kind == "replace-field" || kind == "set-formatting" else { return false }
        if kind == "replace-field", change["value"]?.textValue == nil { return false }
        if (change["evidenceIds"]?.items ?? []).contains(.string("applied-history")) { return true }
        func words(_ text: String) -> String {
            let folded = text.precomposedStringWithCompatibilityMapping.lowercased()
            let spaced = String(String.UnicodeScalarView(folded.unicodeScalars.map {
                CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0) ? $0 : " "
            }))
            return spaced.split(separator: " ").joined(separator: " ")
        }
        let request = words(proposal.text("sourceText"))
        let value: String
        if kind == "set-formatting" {
            let field = fields[change.text("field")]
            let raw = change["value"] ?? .null
            if field?["binary"]?.flagValue == true {
                value = words(ResumeDesignView.number(raw) ?? 0 != 0 ? "on" : "off")
            } else {
                value = words(raw.textValue.flatMap { field?["options"]?[$0]?.textValue ?? $0 } ?? raw.canonical)
            }
        } else {
            value = words(change.text("value"))
        }
        let verbs = request.range(of: "\\b(change|set|update|replace|rename|correct|make|use|switch)\\b", options: .regularExpression) != nil
        return !value.isEmpty && verbs && " \(request) ".contains(" \(value) ")
    }

    /// `coachComparisonValue` as text: a field's value, or a Design value with its unit.
    static func comparison(_ change: JSONValue, _ value: JSONValue?, fields: JSONValue) -> String {
        guard let value else { return "The original value was not saved with this draft." }
        guard change.text("kind") == "set-formatting" else {
            let text = value.textValue ?? ""
            return text.isEmpty ? "No text" : text
        }
        let key = change.text("field")
        guard let field = fields[key], ResumeRules.validDesignValue(key, value, fields: fields) else { return "Value unavailable" }
        if field["binary"]?.flagValue == true { return ResumeDesignView.number(value) ?? 0 != 0 ? "On" : "Off" }
        if field["color"]?.flagValue == true, let color = value.textValue?.uppercased() {
            return color == "#000000" ? "Black · \(color)" : color
        }
        if let option = value.textValue, let label = field["options"]?[option]?.textValue { return label }
        return ResumeDesignView.display(key, value, fields: fields)
    }

    /// `coachChangeOwner`: the activity a node belongs to.
    static func owner(_ resume: JSONValue, _ id: String) -> JSONValue? {
        guard var found = ResumeTree.find(resume, id) else { return nil }
        while let parent = found.parent,
              !(["experience", "education"].contains(found.node.nodeType) && found.node["entries"] == nil) {
            if parent["entries"] != nil { break }
            guard let next = ResumeTree.find(resume, parent.nodeID) else { break }
            found = next
        }
        let node = found.node
        return .object([
            "id": .string(node.nodeID), "type": .string(node.nodeType),
            "organization": .string(node.text("organization")), "role": .string(node.text("role")),
        ])
    }
}

extension ResumeLibrary {
    /// state.mjs `applyValidatedCandidate`: the engine's validated resume replaces the open one
    /// (one undo step) only when it was validated for this resume and revision, changes nothing
    /// but its sections and the selected Design values, keeps transaction groups with their item,
    /// and hashes to the engine's `candidateHash`.
    func applyValidatedCandidate(_ validation: JSONValue, formatting: [String: JSONValue]) throws {
        let invalid = ResumeError("invalid-candidate", "Invalid validated candidate.")
        guard let current, let engine else { throw Self.notReady }
        let candidate = validation["candidate"] ?? .null
        let selected = (validation["selectedChangeIds"]?.items ?? []).compactMap(\.textValue)
        guard formatting.isEmpty || ResumeRules.validFormatting(.object(formatting), fields: engine.designFields) else { throw invalid }
        var fixedCandidate = candidate
        fixedCandidate["sections"] = nil
        var fixedCurrent = current
        fixedCurrent["sections"] = nil
        if !formatting.isEmpty {
            let format = (current["presentation"]?["format"]?.fields ?? [:]).merging(formatting) { $1 }
            fixedCurrent["presentation"]?["format"] = .object(format)
        }
        func hex64(_ key: String) -> Bool {
            validation.text(key).range(of: "^[0-9a-fA-F]{64}$", options: .regularExpression) != nil
        }
        guard candidate.fields != nil, validation["valid"]?.flagValue == true, validation.text("status") == "validated",
              validation.text("resumeId") == current.nodeID,
              let revision = current["revision"]?.integerValue, validation["baseRevision"]?.integerValue == revision,
              !selected.isEmpty, selected.count == validation["selectedChangeIds"]?.items?.count,
              selected.allSatisfy({ !$0.trimmingCharacters(in: .whitespaces).isEmpty }), Set(selected).count == selected.count,
              hex64("sourceHash"), hex64("proposalHash"), hex64("candidateHash"),
              fixedCandidate.canonical == fixedCurrent.canonical, candidate != current
        else { throw invalid }
        for section in current["sections"]?.items ?? [] {
            for entry in section["entries"]?.items ?? [] {
                for group in entry["bullets"]?.items ?? [] where group.nodeType == "transaction" {
                    if let found = ResumeTree.find(candidate, group.nodeID), found.parent?.nodeID != entry.nodeID {
                        throw ResumeError("transaction-owner", "Transaction groups stay with their item. Move the whole item instead.")
                    }
                }
            }
        }
        let digest = SHA256.hash(data: Data(candidate.canonical.utf8)).map { String(format: "%02x", $0) }.joined()
        guard digest == validation.text("candidateHash").lowercased() else { throw invalid }
        try mutate { $0 = candidate }
    }
}
