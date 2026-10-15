import SwiftUI

// A study session (src/components/session/SessionView.tsx). With AI set up and a syllabus for the
// session, a tutor works through its concepts one at a time (`/api/session`, SessionAI), and each
// concept's quick check is saved as understood or shaky (S-21). The concepts aren't shown in the
// transcript; the tutor says what the session covers. `focus` is a concept to start with (from
// Focus Areas, S-19); `from` is a question just drilled (S-20).
//
// No AI (owner decision 28, on purpose unlike the web, which answers from a scripted opener and four
// canned replies and saves them, S-18): with no gateway set the session shows the Chat's
// not-connected state (`EmptyState`, the Coach mark, "Coach is not connected", the Chat's copy, any
// message held from the start screen, Reconnect) in place of the conversation, and nothing is sent
// or saved: no progress, no conversation, so no "In progress" status, Search or Recent entry. With a
// gateway set, a tutor call that fails (the opening or a reply) shows the Chat's failed-reply row
// with Retry response, which sends the same turn again; the student's line stays saved as it was.
//
// Each time the student studies is a conversation, saved as it goes (ProgressStore, S-23): opening
// the session resumes the latest unfinished one, `conversation` picks one (or "new"), and coming
// from Focus Areas or a drill always starts a new one. New conversation (in "In this session")
// begins a new one, keeping how each concept stands (S-42). The composer's + attaches a question
// from the bank, or text files, to the next turn only (S-28, S-30, S-31). A first message (files and
// an attached question) from the AI Coach start screen opens a new conversation in place of the
// tutor's opening (S-32, `CoachMode.openStudy`). The first save puts the conversation's id in the
// route, so restoring the window reopens it (S-46).
//
// Voice is the web's GPT-Live, deferred this round: the voice button shows the web's own
// unavailable state ("Voice isn't available right now. You can keep typing."), as CoachStartView's
// does, and a start screen's voice request is read once and dropped (S-33, S-41). Dictation works
// (S-34). Custom sessions ("Build your own session": build steps and a plan card) are switched off
// on the web (App.tsx) and no route opens one here; they stay ported and dormant (S-40).
//
// What moved and why, on every width: the web's breadcrumb row (back box, "AI Coach / Study /",
// the session title truncating, the "1 of 10" pill) is the system navigation bar
// (`.coachBreadcrumb`; Apple's guidelines: the system back button and edge swipe at every depth):
// Back pops one level (to the start screen or the Study library), with the rest of the stack in its
// long-press list; the session title is the inline title (the Mac's window title); and the pill,
// whenever the rail isn't beside the chat, is the bar's primary action, opening "In this session"
// as a sheet with detents (SessionRail's SessionSheetButton). "AI Coach" is the AI Coach tab or
// sidebar item.
// iPhone presentation, against the web at 375 px: the transcript and the composer keep the web's
// order and look (coach text full width, the student's bubbles at the right, at most 88% wide); the
// composer rides above the keyboard in the bottom safe-area inset. Nothing is hidden or reordered.
// The field isn't focused on open: a phone browser doesn't raise the keyboard for the web's
// programmatic focus either, so the transcript stays visible.
// iPad and Mac follow Laptop L: the 720 pt chat column, and the 320 pt "In this session" rail
// beside it when the workspace is wide enough (the web's 1,100 px viewport less its 240 px
// sidebar); narrower, the pill in the bar opens the same content as a sheet.
// Native touches: the system back button with its long-press history; the pill as a system toolbar
// button.

/// One study session: the AI Coach destination's `Route.studySession`. The shell passes the route's
/// values; custom sessions take a `.custom` ref (dormant, S-40).
struct SessionView: View {
    let session: Sessions.SessionRef
    let focus: String?
    let from: String?
    let conversation: String?
    /// A message to open at (from search): scrolled to and highlighted until the student replies.
    let at: Int?

    init(session: Sessions.SessionRef, focus: String? = nil, from: String? = nil, conversation: String? = nil, at: Int? = nil) {
        self.session = session
        self.focus = focus?.isEmpty == false ? focus : nil
        self.from = from?.isEmpty == false ? from : nil
        self.conversation = conversation?.isEmpty == false ? conversation : nil
        self.at = at
    }

    @Environment(\.content) private var catalog
    @Environment(Router.self) private var router
    @Environment(ProgressStore.self) private var progress
    @State private var model: SessionModel?
    /// Which view instance owns the model (a first save hands it to the replaced route's view).
    @State private var token = UUID()

    /// The route this screen was pushed with (lessons only; custom sessions have none).
    private var route: Route? {
        guard case .lesson(let lessonId) = session else { return nil }
        return .studySession(lesson: lessonId, from: from, conversation: conversation, focus: focus, at: at)
    }

    var body: some View {
        Group {
            if let model {
                SessionScreen(model: model, draftKey: draftKey(model))
            } else {
                Color.page.ignoresSafeArea()
            }
        }
        .onAppear(perform: appear)
        // Leaving is the web's unmount: a turn on its way is dropped (S-39). Coming back (Back, a
        // tab switch) starts a fresh model that resumes the saved conversation, as the web remounts.
        .onDisappear {
            guard let model, model.owner == token else { return }
            model.leave()
        }
        // Kept on screen through the first save's route change: take the hand-off back.
        .onChange(of: conversation) {
            guard let model, let route else { return }
            _ = router.takeState(SessionModel.self, for: route)
            model.owner = token
        }
    }

    private func appear() {
        if let model, !model.left {
            model.owner = token
            // Never started (not connected): a gateway set while away opens it now.
            model.reconnect()
            return
        }
        let router = self.router, from = self.from, focus = self.focus, at = self.at
        let next = route.flatMap { router.takeState(SessionModel.self, for: $0) } ?? SessionModel(
            session: session,
            focus: focus,
            from: from,
            conversation: conversation,
            at: at,
            entry: route.flatMap { router.takeState(CoachMode.StudyEntry.self, for: $0) },
            catalog: catalog,
            progress: progress
        )
        next.owner = token
        next.onFirstSave = { [weak next] id in
            // The web's `navigate(url with c=id, { replace: true })`, keeping the other params. The
            // view for the new route takes this model over, so the turn on its way carries on.
            guard let next, case .lesson(let lessonId) = next.session,
                  case .studySession(let shown, _, _, _, _)? = router.paths[.coach]?.last,
                  shown == lessonId else { return }
            next.owner = nil
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) {
                router.replace(
                    with: .studySession(lesson: lessonId, from: from, conversation: id, focus: focus, at: at),
                    state: next)
            }
        }
        model = next
        next.start()
    }

    /// The web's draft key: `study:<lesson or custom id>:<conversation, resumed id or new>:<focus>:<from>`.
    private func draftKey(_ model: SessionModel) -> String {
        let owner: String = switch session {
        case .lesson(let lessonId): lessonId
        case .custom(let custom, _): custom.id
        }
        return "study:\(owner):\(conversation ?? model.resumedId ?? "new"):\(focus ?? ""):\(from ?? "")"
    }
}

// MARK: - Model

/// The session's conversation and its tutor turns. Everything the web keeps in the component's state
/// and refs; the view only adds the draft, dictation and focus.
@MainActor @Observable final class SessionModel {
    /// One tutor call; nil when AI isn't available. Replaceable in tests.
    typealias Tutor = @Sendable (SessionAI.Request) async -> SessionAI.SessionReply?

    nonisolated static let BUILD_STEPS = [
        "Understanding your question",
        "Finding related curriculum",
        "Drafting a session plan",
    ]
    nonisolated static let BUILD_STEP: Duration = .milliseconds(650)

    /// The conversation being saved: its id, start, the guard a reset or deletion trips, and where
    /// its saved transcript starts (a fresh turn after a reset keeps the earlier lines on screen but
    /// never saves or replays them).
    struct Context {
        var id: String
        var startedAt: Double
        var valid: @MainActor () -> Bool
        var firstMessage: Int
    }

    /// What the student's drills say about the session's concepts, and the drill it came from.
    struct Record: Sendable {
        var concepts: [Focus.ConceptRecord]
        var fromDrill: SessionAI.FromDrill?
    }

    struct Handoff {
        var message: String
        var files: [CoachBridge.CoachFile]
        var attached: CoachMode.Attached?
    }

    /// One tutor call, kept so Retry can send it again: the opening (no text) or a student turn.
    private struct Turn {
        var history: [Sessions.Message]
        var text: String
        var sent: CoachMode.Attached?
        var files: [CoachBridge.CoachFile]
        var context: Context
        var fresh: Bool
    }

    let session: Sessions.SessionRef
    let focus: String?
    let from: String?
    let title: String
    let plan: Sessions.SessionPlan?
    let lessonId: String?
    let lesson: Lesson?
    let syllabus: [Syllabus.SyllabusItem]
    let focusItem: Syllabus.SyllabusItem?
    /// The concepts tracked: the focus first when it's outside the syllabus, then the syllabus.
    let checklist: [Syllabus.SyllabusItem]
    /// The saved conversation this one resumed, if any.
    let resumedId: String?

    /// A gateway is set. Without one the screen shows "not connected" and nothing is sent or saved
    /// (owner decision 28).
    private(set) var connected: Bool
    private(set) var context: Context
    private(set) var covered: [String]
    private(set) var current: String?
    private(set) var messages: [Sessions.Message]
    private(set) var typing: Bool
    private(set) var buildStep: Int
    /// The message opened at, highlighted until the student replies (S-24).
    private(set) var highlight: Int?
    /// The tutor call that failed, which Retry sends again.
    private var failedTurn: Turn? = nil
    var attached: CoachMode.Attached?
    var files: [CoachBridge.CoachFile] = []
    var notice = ""
    var picking = false

    /// Set by the view: the first save's id goes in the route (S-46).
    @ObservationIgnored var onFirstSave: (@MainActor (String) -> Void)?
    @ObservationIgnored var owner: UUID?
    /// The screen went away: nothing on its way may land (S-39).
    @ObservationIgnored private(set) var left = false

    private let handoff: Handoff?
    private let resumed: Bool
    /// Saved once the student says something (just opening a session isn't a conversation yet).
    @ObservationIgnored private var started: Bool
    /// Tutor replies spent on the current concept, so a tutor going in circles is told to move on.
    @ObservationIgnored private var onCurrent = 0
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var record: Record?
    @ObservationIgnored private var openAt: Int?
    @ObservationIgnored private var begun = false
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []

    private let catalog: Catalog
    private let progress: ProgressStore
    private let tutorCall: Tutor

    init(
        session: Sessions.SessionRef,
        focus: String? = nil,
        from: String? = nil,
        conversation: String? = nil,
        at: Int? = nil,
        entry: CoachMode.StudyEntry? = nil,
        catalog: Catalog,
        progress: ProgressStore,
        connected: Bool = GatewaySettings.baseURL != nil,
        tutor: @escaping Tutor = { await SessionAI.aiSession($0) }
    ) {
        self.connected = connected
        self.session = session
        self.focus = focus
        self.from = from
        self.catalog = catalog
        self.progress = progress
        tutorCall = tutor
        let opening = Sessions.openSession(session, in: catalog)
        title = opening.title
        plan = opening.plan
        let lessonId: String? = if case .lesson(let id) = session { id } else { nil }
        self.lessonId = lessonId
        lesson = lessonId.flatMap { Sessions.findLesson($0, in: catalog)?.lesson }
        let syllabus = lessonId.map { Syllabus.syllabusFor($0, in: catalog) } ?? []
        self.syllabus = syllabus
        // From Focus Areas, `focus` is a concept id (older links carried its title).
        let focusItem = focus.flatMap { Syllabus.conceptItem($0, in: catalog) }
        self.focusItem = focusItem
        let checklist = (focusItem.map { f in syllabus.contains { $0.id == f.id } ? [] : [f] } ?? []) + syllabus
        self.checklist = checklist
        let status = Self.status(progress, lessonId)

        // The conversation: one picked, the latest unfinished one, or a new one.
        var saved: Progress.Conversation?
        if let lessonId, !checklist.isEmpty {
            if let conversation, conversation != "new" {
                saved = progress.conversationById(conversation)
            } else if conversation != "new", focus == nil, from == nil {
                saved = progress.conversationToResume(lessonId)
            }
        }
        resumed = saved != nil
        resumedId = saved?.id
        let start = saved.map { (id: $0.id, startedAt: $0.startedAt) } ?? Progress.newConversation()
        context = Context(id: start.id, startedAt: start.startedAt, valid: progress.progressWriteGuard(start.id), firstMessage: 0)
        // Read once; a reload resumes by the saved id instead.
        var handed: Handoff?
        if saved == nil, let entry, let message = entry.message {
            handed = Handoff(message: message, files: entry.files, attached: entry.attached)
        }
        // `entry.voice` (open talking) has nothing to start while live voice is deferred.
        handoff = handed
        started = saved != nil
        covered = saved?.covered ?? []
        // A new conversation starts on the focus, else the first concept not yet understood; the
        // tutor's opening only suggests where to go, so the student's answer is what moves it.
        current = saved?.current ?? focusItem?.id ?? checklist.first { status[$0.id] != .understood }?.id
        // A just-built custom session plays a short "building" step before the plan.
        buildStep = if case .custom(_, true) = session { 0 } else { Self.BUILD_STEPS.count }
        // A tutor writes the opening, so until it lands there's only the typing mark.
        let opensWithTutor = saved == nil && (handed != nil || !checklist.isEmpty)
        if let saved {
            messages = saved.messages.map { line in Sessions.message(Self.side(line.from), line.text) }
        } else {
            messages = opensWithTutor ? [] : opening.messages
        }
        typing = connected && opensWithTutor
        highlight = at
        openAt = at
    }

    // MARK: Derived

    var tutored: Bool { !checklist.isEmpty }
    var building: Bool { buildStep < Self.BUILD_STEPS.count }
    /// How each concept stands, from the saved quick checks.
    var status: [String: Syllabus.SessionStatus] { Self.status(progress, lessonId) }
    /// The student has said something in this conversation (New conversation is offered then).
    var spoke: Bool { messages.contains { $0.from == .student } }
    /// Only a tutor can take an attached question or files (S-28).
    var takesAttachments: Bool { tutored && lesson != nil }
    /// The last tutor call failed, and no reset or deletion has dropped it since; Retry sends it again.
    var failed: Bool { failedTurn?.context.valid() == true }
    /// The start screen's first message, held while not connected.
    var held: String? { handoff?.message }

    private static func status(_ progress: ProgressStore, _ lessonId: String?) -> [String: Syllabus.SessionStatus] {
        guard let lessonId else { return [:] }
        return (progress.state.sessions[lessonId] ?? [:]).mapValues(\.status)
    }

    private static func side(_ speaker: Progress.Speaker) -> Sessions.Message.From {
        speaker == .student ? .student : .coach
    }

    private static func speaker(_ from: Sessions.Message.From) -> Progress.Speaker {
        from == .student ? .student : .coach
    }

    /// The transcript line a sent turn leaves: the attached question and the files' names (never
    /// their content) above the words.
    nonisolated static func studentLine(_ text: String, attached: Question?, files: [String]) -> String {
        var lead: [String] = []
        if let attached { lead.append("\(attached.number) · \(attached.q)") }
        if !files.isEmpty { lead.append("Attached: \(files.joined(separator: ", "))") }
        return (lead + [text]).joined(separator: "\n\n")
    }

    // MARK: Lifetime

    /// Starts the build steps and the tutor's opening (or the start screen's first message) once,
    /// when connected.
    func start() {
        guard !begun, connected else { return }
        begun = true
        if building {
            run {
                while self.building, !self.left {
                    try? await Task.sleep(for: Self.BUILD_STEP)
                    if self.left { return }
                    self.buildStep += 1
                }
            }
        }
        run { self.begin() }
    }

    /// Reconnect on the not-connected screen: a gateway set since then opens the session. Nothing
    /// once it has started.
    func reconnect() {
        guard !begun else { return }
        connected = GatewaySettings.baseURL != nil
        start()
    }

    /// The screen is gone: cancel what's on its way. A session that never started (not connected)
    /// has nothing on its way, and keeps its held message for coming back (a tab switch).
    func leave() {
        guard begun else { return }
        left = true
        for task in tasks { task.cancel() }
    }

    /// Waits for every turn in flight (tests).
    func settle() async {
        var i = 0
        while i < tasks.count {
            await tasks[i].value
            i += 1
        }
    }

    /// The message to scroll to on open, handed over once.
    func takeOpenAt() -> Int? {
        defer { openAt = nil }
        return openAt
    }

    private func run(_ work: @escaping @MainActor () async -> Void) {
        tasks.append(Task { await work() })
    }

    // MARK: Turns

    /// With a tutor, the session opens on its first concept (or the focus). A resumed conversation
    /// just carries on.
    private func begin() {
        if let handoff {
            respond(handoff.message, handoff.attached, handoff.files)
            return
        }
        // Not while a turn sent just after Reconnect is on its way.
        guard tutored, !resumed, !busy else { return }
        ask(Turn(history: [], text: "", sent: nil, files: [], context: context, fresh: false))
    }

    /// Sends the composer's words with what's attached; false when nothing goes (busy, empty, or
    /// too large, which the status line then says).
    @discardableResult func send(_ raw: String) -> Bool {
        let text = Utils.trim(raw)
        guard connected, !text.isEmpty, !typing, !building, !busy else { return false }
        if CoachBridge.tooLarge(text, files) {
            notice = CoachBridge.TOO_LARGE
            return false
        }
        let sent = attached
        let sentFiles = files
        attached = nil
        files = []
        respond(text, sent, sentFiles)
        return true
    }

    /// One turn: saved, answered by the tutor, and saved again.
    private func respond(_ text: String, _ sent: CoachMode.Attached?, _ files: [CoachBridge.CoachFile]) {
        guard !busy, !left else { return }
        // A fresh explicit turn after a reset or deletion gets its own identity and save boundary.
        // Keep the transcript on screen, but never replay or save its invalidated prefix.
        let fresh = !self.context.valid()
        if fresh {
            let next = Progress.newConversation()
            self.context = Context(id: next.id, startedAt: next.startedAt, valid: progress.progressWriteGuard(next.id), firstMessage: messages.count)
            covered = []
            current = nil
            record = nil
        }
        let context = self.context
        let history = Array(messages[min(context.firstMessage, messages.count)...])
        started = true
        highlight = nil
        messages.append(Sessions.message(.student, Self.studentLine(text, attached: sent?.question, files: files.map(\.name))))
        save()
        ask(Turn(history: history, text: text, sent: sent, files: files, context: context, fresh: fresh))
    }

    /// Retry response: sends the failed tutor call again.
    func retry() {
        guard failed, let failedTurn, !busy, !left else { return }
        ask(failedTurn)
    }

    /// Asks the tutor and shows its reply (saved once the student has spoken), or the failure with
    /// Retry. A reset or deletion since drops either.
    private func ask(_ turn: Turn) {
        busy = true
        typing = true
        failedTurn = nil
        run {
            let reply = await self.tutor(turn)
            if !self.left, turn.context.valid() {
                if let reply {
                    self.messages.append(Sessions.message(.coach, reply))
                    self.save()
                } else {
                    self.failedTurn = turn
                }
            }
            self.busy = false
            if !self.left { self.typing = false }
        }
    }

    /// One tutor turn: the reply, the concept it's on now, and any quick checks just finished. Nil
    /// when the call fails, the screen is gone, or a reset made the turn stale.
    private func tutor(_ turn: Turn) async -> String? {
        guard tutored, let lesson, let lessonId, !left else { return nil }
        let (history, text, fresh) = (turn.history, turn.text, turn.fresh)
        let valid = turn.context.valid
        if self.record == nil { self.record = fresh ? Record(concepts: [], fromDrill: nil) : drillRecord() }
        let record = self.record ?? Record(concepts: [], fromDrill: nil)
        let current = self.current
        let request = SessionAI.Request(
            lesson: SessionAI.Lesson(title: lesson.title, intro: lesson.intro),
            syllabus: syllabus,
            status: fresh ? [:] : status,
            current: fresh ? nil : current,
            onCurrent: fresh ? 0 : onCurrent,
            focus: focusItem,
            record: record.concepts,
            fromDrill: record.fromDrill,
            history: history.map { Progress.Message(from: Self.speaker($0.from), text: $0.text) },
            text: text,
            attached: turn.sent.map {
                SessionAI.Attached(number: $0.question.number, q: $0.question.q, a: $0.question.a, answerShown: $0.shown)
            },
            files: turn.files.isEmpty ? nil : turn.files.map { SessionAI.File(name: $0.name, content: $0.content) }
        )
        guard let reply = await tutorCall(request), !left, valid() else { return nil }
        onCurrent = !fresh && reply.current == current ? onCurrent + 1 : 0
        if !text.isEmpty || !history.isEmpty { self.current = reply.current }
        for u in reply.updates { progress.recordSessionConcept(lessonId, u.concept, u.status) }
        let marked = reply.updates.map(\.concept).filter { !covered.contains($0) }
        if !marked.isEmpty { covered += marked }
        return reply.reply
    }

    /// What the student's drills say about this session's concepts (and the drill it came from),
    /// worked out once per conversation.
    private func drillRecord() -> Record {
        let drills = progress.state.drills
        let fromQuestion = from.flatMap { catalog.question(number: $0) }
        let last = fromQuestion.flatMap { drills[$0.id]?.attempts?.last }
        var fromDrill: SessionAI.FromDrill?
        if let fromQuestion, let last {
            fromDrill = SessionAI.FromDrill(
                number: fromQuestion.number,
                q: fromQuestion.q,
                score: Double(Drill.outOf10(last.points, last.helped ?? false)),
                takeaway: last.takeaway ?? ""
            )
        }
        return Record(concepts: Focus.conceptRecords(checklist.map(\.id), drills, in: catalog), fromDrill: fromDrill)
    }

    /// Saves the conversation as it goes. The first save hands its id to the route (S-46).
    private func save() {
        guard let lessonId, started, context.valid() else { return }
        let first = progress.conversationById(context.id) == nil
        let origin: Progress.Conversation.Origin = from.map { Progress.Conversation.Origin.drill(number: $0) }
            ?? focus.map { Progress.Conversation.Origin.focus(concept: $0) } ?? .session
        progress.saveConversation(Progress.Conversation(
            id: context.id,
            lessonId: lessonId,
            startedAt: context.startedAt,
            updatedAt: Progress.now(),
            origin: origin,
            messages: messages[min(context.firstMessage, messages.count)...].map { Progress.Message(from: Self.speaker($0.from), text: $0.text) },
            current: current,
            covered: covered
        ))
        if first, progress.conversationById(context.id) != nil { onFirstSave?(context.id) }
    }

    // MARK: Attachments

    /// A picked question is attached (its answer hidden); nil closes the picker.
    func pick(_ question: Question?) {
        picking = false
        guard let question else { return }
        attached = CoachMode.Attached(question: question, open: false, shown: false)
    }

    /// Show or hide the attached question's answer; once shown, the tutor is told (S-43).
    func toggleAttached() {
        attached?.open.toggle()
        attached?.shown = true
    }
}

// MARK: - Screen

private struct SessionScreen: View {
    @Bindable var model: SessionModel
    let draftKey: String

    @Environment(Router.self) private var router
    @Environment(ProgressStore.self) private var progress
    @Environment(DraftStore.self) private var drafts
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var speech = SpeechRecognizer()
    @State private var importing = false
    @State private var width: CGFloat = 0
    /// The transcript column's width, for the student's bubbles.
    @State private var column: CGFloat = 0
    /// The held message's height, for its box (as the Chat's not-connected state).
    @State private var heldHeight: CGFloat = 0
    @FocusState private var field: Bool

    private static let end = "session-end"

    private var draft: String { drafts[draftKey] }
    private var shown: String { speech.listening ? speech.transcript : draft }

    /// The rail beside the chat: the web's 1,100 px viewport less its 240 px sidebar.
    private var wide: Bool { regular && width >= 860 }
    /// The workspace's gutter around the session (`.app-workspace`: `clamp(28px, 3.5vw, 64px)`,
    /// 12 px on phones), as CoachStartView measures it.
    private var gutter: CGFloat { regular ? min(64, max(28, width * 0.035)) : 12 }
    /// `.study-session`'s own padding inside its 820 (1,180 with the rail) box: `clamp(12px, 4vw,
    /// 48px)`, none on phones.
    private var inset: CGFloat { regular ? min(48, max(12, width * 0.04)) : 0 }

    /// "In this session" (lessons with a tutor only, S-38).
    private var rail: SessionRail.Props? {
        guard let lessonId = model.lessonId, model.tutored else { return nil }
        let router = self.router
        return SessionRail.Props(
            syllabus: model.checklist,
            status: model.status,
            current: model.current,
            conversations: Progress.conversationsFor(progress.state, lessonId),
            open: model.context.id,
            // Switching conversations replaces the screen, so Back leaves the session (native spec
            // N15) instead of walking the conversations already seen.
            onOpenConversation: { id in router.replace(with: .studySession(lesson: lessonId, conversation: id)) },
            onNewConversation: model.spoke ? { @MainActor in startNew(lessonId) } : nil
        )
    }

    var body: some View {
        // Not connected, there's no rail or pill: nothing in this session to show or start.
        let props = model.connected ? rail : nil
        let beside = wide && props != nil
        let box: CGFloat = beside ? 1180 : 820
        Group {
            if model.connected {
                HStack(spacing: 0) {
                    chat
                    if beside, let props {
                        SessionRail(props)
                            .frame(width: 320)
                            .overlay(alignment: .leading) {
                                Rectangle().fill(.cardBorder).frame(width: 1)
                            }
                            .padding(.leading, 24)
                    }
                }
                // The box holds its padding (border-box); with the rail beside, none on the right.
                .padding(.leading, inset)
                .padding(.trailing, beside ? 0 : inset)
                .frame(maxWidth: box)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, gutter)
            } else {
                notConnected
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(.page)
        // AI Coach / Study / title as the navigation bar. The "1 of 10" pill rides in it whenever
        // the rail isn't beside the chat (S-16, S-37).
        .coachBreadcrumb(.study, current: model.title) {
            if !beside, let props { SessionSheetButton(props) }
        }
        .composerFileImporter(isPresented: $importing, files: $model.files, text: shown, notice: $model.notice, field: $field)
        // The picker presents its own sheet and hands the question back after it closes (S-29).
        .background {
            if model.picking, let lessonId = model.lessonId {
                QuestionPicker(lessonId: lessonId) { question in
                    model.pick(question)
                    if question != nil { field = true }
                }
            }
        }
        .onAppear {
            if regular, !model.building { field = true }
        }
        .onChange(of: model.building) { _, building in
            if regular, !building { field = true }
        }
        // Reconnected: the composer takes the keyboard, as on open.
        .onChange(of: model.connected) { _, connected in
            if regular, connected, !model.building { field = true }
        }
        .onDisappear { speech.stop() }
    }

    // MARK: Not connected (owner decision 28)

    /// The Chat's not-connected state: the system empty-state layout (`EmptyState`) with the Coach
    /// mark, heading, copy, the start screen's held message and Reconnect. It only shows with no
    /// gateway set, so the copy is the Chat's no-gateway sentence.
    private var notConnected: some View {
        EmptyState(
            "Coach is not connected",
            message: ChatModel.notConnectedCopy(gateway: false, place: GatewaySettings.place(regularWidth: regular))
        ) {
            CoachMark(size: 48).foregroundStyle(.ink)
        } detail: {
            if let text = model.held {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Not sent yet. It goes to the Coach when it reconnects:")
                        .foregroundStyle(.muted)
                    // The Chat's `max-h-40` blockquote: as tall as the text, scrolling past 160 pt.
                    ScrollView {
                        Text(text)
                            .foregroundStyle(.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .padding(12)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heldHeight = $0 }
                    }
                    .frame(height: min(heldHeight, 160))
                    .scrollBounceBehavior(.basedOnSize)
                    .background(.surface, in: .rect(cornerRadius: 8))
                    .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.cardBorder, lineWidth: 1) }
                }
                .font(.custom(TextStyle.Weight.regular.postScriptName, size: 14, relativeTo: .body))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: 448, alignment: .leading)
            }
        } actions: {
            Button {
                model.reconnect()
            } label: {
                Label("Reconnect", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.primary)
        }
        .padding(.horizontal, regular ? 40 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Chat column

    private var chat: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    thread
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { column = $0 }
                        .padding(.horizontal, 4)
                        .padding(.top, 32)
                        .padding(.bottom, 24)
                        .frame(maxWidth: 720)
                        .frame(maxWidth: .infinity)
                    Color.clear.frame(height: 1).id(Self.end)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) { dock }
            .onAppear {
                // Opened at a message: show it once, then follow the conversation as usual (S-24).
                if let at = model.takeOpenAt(), model.messages.indices.contains(at) {
                    proxy.scrollTo(model.messages[at].id, anchor: .center)
                } else {
                    proxy.scrollTo(Self.end, anchor: .bottom)
                }
            }
            .onChange(of: model.messages.count) { follow(proxy) }
            .onChange(of: model.typing) { follow(proxy) }
            .onChange(of: model.buildStep) { follow(proxy) }
            // The web's polite live region: a coach reply is read out as it lands.
            .onChange(of: model.messages.last?.id) {
                guard let last = model.messages.last, last.from == .coach else { return }
                AccessibilityNotification.Announcement(last.text).post()
            }
            // A failed reply is read out too, as the reply it stands in for would have been.
            .onChange(of: model.failed) { _, failed in
                if failed { AccessibilityNotification.Announcement(CoachAPI.Failure.other.message).post() }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func follow(_ proxy: ScrollViewProxy) {
        withAnimation(Motion.resolved(Motion.navigation, reduceMotion: reduceMotion)) {
            proxy.scrollTo(Self.end, anchor: .bottom)
        }
    }

    private var thread: some View {
        VStack(alignment: .leading, spacing: 24) {
            if model.building, case .custom(let custom, _) = model.session {
                BuildingSteps(topic: custom.topic, step: model.buildStep)
            }
            if !model.building, let plan = model.plan {
                PlanCard(plan: plan) { lessonId in router.open(.studySession(lesson: lessonId)) }
            }
            if !model.building {
                ForEach(Array(model.messages.enumerated()), id: \.element.id) { i, m in
                    MessageView(message: m, highlighted: i == model.highlight, bubbleMax: bubbleMax)
                        .transition(arrival(m.from))
                }
            }
            if model.typing {
                Typing(label: "Coach is typing")
                    .transition(.opacity)
            }
            if model.failed {
                failure
            }
        }
        .motion(Motion.reveal, value: model.messages.count)
        .motion(Motion.reveal, value: model.typing)
    }

    /// A tutor call that failed: the Chat's failed-reply row and its Retry response.
    private var failure: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(CoachAPI.Failure.other.message, systemImage: "exclamationmark.circle")
                .textStyle(.label)
                .foregroundStyle(.ink)
            Button {
                model.retry()
            } label: {
                Label("Retry response", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    /// The student's bubble: at most 68% of the column (38rem); 88% on phones.
    private var bubbleMax: CGFloat {
        guard column > 0 else { return .infinity }
        return regular ? min(column * 0.68, 608) : column * 0.88
    }

    /// Messages fade in as they arrive (a coach line rises 6 pt, the student's slides 8 pt from the
    /// right); with Reduce Motion they just appear.
    private func arrival(_ from: Sessions.Message.From) -> AnyTransition {
        guard !reduceMotion else { return .identity }
        let offset = from == .student ? CGSize(width: 8, height: 0) : CGSize(width: 0, height: 6)
        return .asymmetric(insertion: .opacity.combined(with: .offset(offset)), removal: .identity)
    }

    // MARK: Composer (S-26, S-28, S-34)

    private var dock: some View {
        AIComposer(
            value: shown,
            onChange: { value in
                if speech.listening { speech.stop() }
                drafts[draftKey] = value
                model.notice = ""
            },
            onSend: send,
            label: "Your response",
            placeholder: model.attached != nil ? "Ask about this question" : "Answer in your own words",
            field: $field,
            busy: model.typing || model.building,
            dictating: speech.listening,
            level: { speech.level() },
            onDictate: {
                if speech.listening {
                    speech.stop()
                    drafts[draftKey] = speech.transcript
                } else {
                    speech.start(from: draft)
                }
            },
            // The web's GPT-Live voice is deferred: the button shows its unavailable state.
            onVoice: { speech.stop() },
            voiceReady: false,
            actions: model.takesAttachments
                ? [ComposerAction.addFiles { importing = true }, ComposerAction.attachQuestion { model.picking = true }]
                : [],
            error: model.notice.isEmpty ? speech.error : model.notice,
            mode: AnyView(ModeLabel(mode: .study)),
            attachment: attachment
        )
        .frame(maxWidth: 720)
        .padding(.top, 12)
        .padding(.bottom, regular ? 24 : 12)
        .frame(maxWidth: .infinity)
        // No rule above the composer: the conversation fades out as it scrolls under it.
        .background(alignment: .top) {
            VStack(spacing: 0) {
                LinearGradient(colors: [Color.page.opacity(0), Color.page], startPoint: .top, endPoint: .bottom)
                    .frame(height: 24)
                Color.page
            }
            .padding(.top, -24)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
    }

    /// The attached question (showing its answer tells the tutor) and the staged files.
    private var attachment: AnyView? {
        guard model.attached != nil || !model.files.isEmpty else { return nil }
        return AnyView(VStack(alignment: .leading, spacing: 6) {
            if let current = model.attached {
                AttachedQuestion(
                    question: current.question,
                    open: current.open,
                    onToggle: { model.toggleAttached() },
                    onRemove: {
                        model.attached = nil
                        field = true
                    }
                )
            }
            ComposerFileChips(files: $model.files, notice: $model.notice, field: $field)
        })
    }

    private func send() {
        guard model.send(shown) else { return }
        speech.stop()
        speech.transcript = ""
        drafts[draftKey] = ""
    }

    /// New conversation: a new one replaces this one; how each concept stands is kept (S-42).
    private func startNew(_ lessonId: String) {
        speech.stop()
        drafts[draftKey] = ""
        router.replace(with: .studySession(lesson: lessonId, conversation: "new"))
    }
}

// MARK: - Messages (S-25)

/// A coach line full width; the student's in a bubble at the right. Exact text: shown verbatim, no
/// markdown or markup, line breaks and spaces kept.
private struct MessageView: View {
    let message: Sessions.Message
    let highlighted: Bool
    let bubbleMax: CGFloat

    @ScaledMetric(relativeTo: .body) private var coachLeading: CGFloat = 7.5
    @ScaledMetric(relativeTo: .body) private var studentLeading: CGFloat = 6.2

    var body: some View {
        content
            .padding(.horizontal, highlighted ? 12 : 0)
            .padding(.vertical, highlighted ? 8 : 0)
            .background {
                if highlighted {
                    RoundedRectangle(cornerRadius: 8).fill(Color.levelMedium.opacity(0.15))
                }
            }
    }

    @ViewBuilder private var content: some View {
        if message.from == .coach {
            Text(verbatim: message.text)
                .font(.custom(TextStyle.Weight.regular.postScriptName, size: 16, relativeTo: .body))
                .lineSpacing(coachLeading)
                .foregroundStyle(.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(verbatim: message.text)
                .font(.custom(TextStyle.Weight.regular.postScriptName, size: 16, relativeTo: .body))
                .lineSpacing(studentLeading)
                .foregroundStyle(.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(.row, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .frame(maxWidth: bubbleMax, alignment: .trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

// MARK: - Custom sessions (dormant, S-40)

private struct BuildingSteps: View {
    let topic: String
    let step: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Building your session on \(Text(verbatim: "“\(topic)”").font(.custom(TextStyle.Weight.medium.postScriptName, size: 13, relativeTo: .footnote)).foregroundStyle(.inkStrong))")
                .font(.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote))
                .foregroundStyle(.cardBody)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(SessionModel.BUILD_STEPS.enumerated()), id: \.offset) { i, label in
                    HStack(spacing: 8) {
                        Group {
                            if i < step {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.inkStrong)
                            } else if i == step {
                                SwiftUI.ProgressView().controlSize(.small).tint(.iconMuted)
                            } else {
                                Color.clear
                            }
                        }
                        .frame(width: 16, height: 16)
                        .accessibilityHidden(true)
                        Text(label)
                            .font(.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote))
                            .foregroundStyle(i <= step ? Color.inkStrong : Color.mutedFaint)
                    }
                    .motion(Motion.crossfade, value: step)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.cardBorder, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

private struct PlanCard: View {
    let plan: Sessions.SessionPlan
    let onOpenLesson: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your session plan")
                .font(.custom(TextStyle.Weight.medium.postScriptName, size: 11.5, relativeTo: .caption))
                .tracking(0.025 * 11.5)
                .textCase(.uppercase)
                .foregroundStyle(.muted)
            Text(verbatim: plan.title)
                .font(.custom(TextStyle.Weight.semibold.postScriptName, size: 15, relativeTo: .headline))
                .tracking(-0.015 * 15)
                .foregroundStyle(.inkStrong)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            Text("What we'll cover")
                .font(.custom(TextStyle.Weight.medium.postScriptName, size: 12.5, relativeTo: .footnote))
                .foregroundStyle(.inkStrong)
                .padding(.top, 12)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(plan.steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .top, spacing: 10) {
                        Text(verbatim: "\(i + 1)")
                            .font(.custom(TextStyle.Weight.semibold.postScriptName, size: 10.5, relativeTo: .caption2))
                            .foregroundStyle(.inkStrong)
                            .frame(width: 18, height: 18)
                            .background(.tab, in: Circle())
                            .padding(.top, 1)
                        Text(verbatim: step)
                            .font(.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote))
                            .foregroundStyle(.cardBody)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 6)
            if !plan.related.isEmpty {
                Text("Related in the curriculum")
                    .font(.custom(TextStyle.Weight.medium.postScriptName, size: 12.5, relativeTo: .footnote))
                    .foregroundStyle(.inkStrong)
                    .padding(.top, 16)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(plan.related, id: \.lessonId) { r in
                        Button {
                            onOpenLesson(r.lessonId)
                        } label: {
                            HStack(spacing: 6) {
                                Text(verbatim: r.title).foregroundStyle(.inkStrong)
                                Text(verbatim: "· \(r.section)").foregroundStyle(.cardBody)
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.iconMuted)
                                    .accessibilityHidden(true)
                            }
                            .font(.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote))
                            // The web's 20 px link is too small to tap: 44 pt here.
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        #if os(iOS)
                        .hoverEffect(.highlight)
                        #endif
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.cardBorder, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Session plan")
    }
}

#Preview {
    let router = Router()
    NavigationStack {
        SessionView(session: .lesson(lessonId: "acc-fs-1"))
    }
    .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
    .environment(router)
    .environment(ProgressStore(fileURL: nil))
    .environment(DraftStore(defaults: nil))
}
