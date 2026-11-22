import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

// The AI Coach's Chat (Ask mode): src/components/coach/CoachWorkspace.tsx. The web embeds the
// frozen Coach bundle in an iframe and talks to it by postMessage; natively the Chat is part of
// the app: it checks that the Coach server answers through the gateway (the web's readiness
// handshake, 15 seconds), takes requests from `CoachBridge` once it can, sends each turn to
// `/coach-api/coach` (CoachAPI) with the student's progress summary and any attached question,
// streams the reply with Stop and Retry, and keeps the threads in `ChatStore`. Theme and role need
// no syncing here (C-39): the Chat reads the same environment as every other screen.
//
// iPhone presentation, against the Coach at 375 px: one column with the system navigation bar in
// place of the Coach's own sidebar and header; the composer rides above the keyboard in the bottom
// safe-area bar with the starters under it, and a new or short chat sits on it, as the Coach's
// phone layout has them; the Coach's context ledger shrinks to one card above the conversation
// (question, answer access and its switch). iPad and Mac: the Coach's 820 pt reading column and its
// full intro line naming the role. Not connected, every width shows the system empty-state layout
// centered in the space under the bar, where the web's overlay sits.
//
// What moved and why: after ChatGPT's iOS app (owner, 2026-10-23: "as similar as possible to
// ChatGPT in terms of UX and icons, keep our color scheme"), a conversation opened from the empty
// chat or the drawer is the AI Coach's first screen and has no Back: the empty chat turns into it
// in place (`CoachMode.inPlace`), and the bar holds ChatGPT's three things: the sidebar button
// (iPhone: the Chats drawer and its left-edge swipe; iPad and Mac: the system sidebar), "AI Coach"
// (where ChatGPT names itself; a chat's title would be cut in the bar), and New chat (the pencil, back to the empty chat in place) with "…" (Pin chat, Share,
// Rename, Delete: ChatActions.swift). Under another AI Coach screen (a chat asked from a study
// session) the system Back stays. The web's Ask breadcrumb ("‹ Chat" / "AI Coach / Chat",
// App.tsx:226-230) is that bar; the title is the window title on the Mac.
//
// Native touches: the system back button with its long-press history and edge swipe; New chat as a
// system toolbar button; the system's safe-area bar for the composer, with the scroll edge effect
// in place of a painted dock; Stop in Send's place while a reply comes in (Esc stops, ⌘↩ sends);
// Jump to latest message as the web's flat round button.
// Voice is the web's GPT-Live (LiveVoice.swift, embedded.js `startVoice`): the orb sits in the
// composer's slot before Mute and End; what the student says is sent as a chat message through
// the composer's own path and the Coach's reply is what voice says, so spoken and typed turns are
// one saved conversation (`voiceTurn`).
// Not connected, the Chat shows the Coach's shared state
// (`CoachNotConnected`: the web's mark, copy, held message, Reconnect and workspace link in the
// system's `ContentUnavailableView` layout); VoiceOver hears the heading when it shows.

// MARK: - Model

/// The Chat's state: whether the Coach is reachable, the open thread, the request the Chat holds
/// until it can send it, and the reply on its way.
///
/// One per window, as the web keeps one CoachWorkspace mounted once visited (App.tsx `coachVisited`;
/// SH-33): RootView owns it and injects it, and every Chat screen reads it with
/// `@Environment(ChatModel.self)`. Leaving the Chat and coming back keeps the open chat, the held
/// request, and each chat's draft, staged files and answer switch; leaving stops a reply (Retry).
/// Any request taken on the way back opens its own chat, and a held Ask it replaces moves into the
/// new chat's draft, unsent.
@MainActor @Observable final class ChatModel {
    /// The web's `loading | ready | unavailable`. Ready carries the Coach server's catalog, or nil
    /// when the server is up without its AI key (it can't reply yet).
    enum Status: Equatable, Sendable {
        case loading
        case ready(catalogVersion: String?)
        case unavailable
    }

    /// How the last turn ended when it didn't complete.
    enum TurnEnd: Equatable, Sendable {
        case stopped
        case failed(CoachAPI.Failure)
    }

    /// The gateway calls, replaceable in tests.
    struct Client: Sendable {
        var status: @Sendable () async -> CoachAPI.Status?
        var stream: @Sendable (CoachAPI.Request) -> AsyncStream<CoachAPI.Update>
        var title: @Sendable (String) async -> String?

        static let live = Client(
            status: { await CoachAPI.status() },
            stream: { CoachAPI.stream($0) },
            title: { await CoachAPI.title($0) })
    }

    /// The Coach's conversation starters (embedded.js:547-550, the bundle's `coach.starter.*`).
    nonisolated static let STARTERS = ["Build a prep plan", "Quiz a weak area", "Run a mock interview"]
    /// The Coach composer's own limit on one message with its files (the bundle's `bC`).
    nonisolated static let MAX_REQUEST = 8000

    /// Whether an Ask from elsewhere is one the web takes: text that isn't blank, at most
    /// `MAX_REQUEST` UTF-16 code units before trimming.
    nonisolated static func acceptsAsk(_ text: String) -> Bool {
        !CoachAPI.jsTrim(text).isEmpty && text.utf16.count <= MAX_REQUEST
    }

    nonisolated static let QUESTION_MISSING = "That question is unavailable and was not added."
    nonisolated static let CONTEXT_UNAVAILABLE = "Question context is unavailable for this conversation."

    private(set) var status: Status = .loading
    private(set) var threadId: String?
    /// A request taken from `CoachBridge` and not sent yet: it waits here while the Coach isn't
    /// connected, never lost, and goes once (C-37, C-38).
    private(set) var held: CoachBridge.CoachRequest?
    /// The reply streaming in.
    private(set) var reply = ""
    private(set) var replying = false
    private(set) var end: TurnEnd?
    /// The words a Stop kept, which Retry replaces (the turn's complete versions stay).
    private var stoppedId: String?
    /// The Coach's own note about the open chat (a question that isn't in the bank).
    private(set) var notice: String?
    /// Counts sends, for the send haptic.
    private(set) var sent = 0
    /// Counts voice requests delivered (`CoachRequest.voice`); the Chat starts voice on each.
    private(set) var voiceRequests = 0
    /// Files staged for the open chat's next message (C-11), and why some couldn't be (C-12).
    var files: [CoachBridge.CoachFile] {
        get { staged[draftKey] ?? [] }
        set { staged[draftKey] = newValue }
    }
    var fileNotice: String {
        get { fileNotices[draftKey] ?? "" }
        set { fileNotices[draftKey] = newValue }
    }
    /// The student's progress summary for each turn (src/lib/coachContext.ts).
    @ObservationIgnored var studentContext: @MainActor () -> String? = { nil }

    private var answerShown: [String: Bool] = [:]
    /// Per chat, keyed like the draft.
    private var staged: [String: [CoachBridge.CoachFile]] = [:]
    private var fileNotices: [String: String] = [:]
    @ObservationIgnored private var attempt = 0
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var replyThread: String?

    private let saved: ChatStore
    /// ChatGPT's Temporary chat (owner, 2026-10-24: "if you want don't save the chat"): while on,
    /// chats live in this memory-only store, never in the history, and go when it turns off.
    private(set) var temporary = false
    private var scratch = ChatStore(fileURL: nil)
    private var chats: ChatStore { temporary ? scratch : saved }
    private let drafts: DraftStore
    private let client: Client

    init(chats: ChatStore, drafts: DraftStore, client: Client = .live) {
        self.saved = chats
        self.drafts = drafts
        self.client = client
    }

    var thread: CoachChats.Thread? { threadId.flatMap { chats.thread($0) } }
    var messages: [CoachChats.Message] { thread?.messages ?? [] }
    var questionId: String? { thread?.questionId }
    var answerIsShown: Bool { threadId.flatMap { answerShown[$0] } ?? false }

    /// The unsent text of the open chat (a new chat's until its first message), kept in `DraftStore`.
    var draft: String {
        get { drafts[draftKey] }
        set { drafts[draftKey] = newValue }
    }

    private var draftKey: String { Self.key(threadId) }
    private nonisolated static func key(_ thread: String?) -> String { "chat:\(thread ?? "new")" }

    // MARK: Connection

    /// Checks that the Coach answers (Reconnect runs it again). An older check that finishes late
    /// changes nothing, as the web's reload drops a stale frame's readiness.
    func connect() async {
        attempt += 1
        let mine = attempt
        status = .loading
        let answer = await client.status()
        // Left before the check finished (the screen went away): it stays loading, so the next
        // appearance checks again instead of showing a false "not connected".
        guard mine == attempt, !Task.isCancelled else { return }
        if let answer {
            status = .ready(catalogVersion: answer.status == "ready" ? answer.catalogVersion : nil)
        } else {
            status = .unavailable
        }
    }

    /// Takes the bridge's request once the Chat isn't loading, and sends it when connected. The
    /// view calls this only while the Chat is showing (a Chat in a hidden tab leaves it waiting).
    func take(from bridge: CoachBridge, in catalog: Catalog) {
        guard status != .loading, bridge.pending != nil, let request = bridge.takeCoachRequest() else { return }
        // The web drops an Ask it would refuse (embedded.js): blank, or over MAX_REQUEST UTF-16 units.
        if case .ask(let text, _) = request, !Self.acceptsAsk(text) { return }
        // A held Ask is never dropped: the request after it moves it into the new chat's draft. The
        // same Ask again (sent twice while the Coach was away) replaces it, so it's sent once.
        if case .ask(let text, let files)? = held, request != held { keep(text, files) }
        held = request
        deliver(in: catalog)
    }

    /// Sends the held request once the Coach is ready, then drops it, so nothing is sent twice.
    func deliver(in catalog: Catalog) {
        guard case .ready = status, let request = held else { return }
        held = nil
        switch request {
        case .ask(let text, let added):
            newChat()
            // A new chat that already holds a draft keeps both, unsent.
            if !CoachAPI.jsTrim(draft).isEmpty {
                keep(text, added)
            } else {
                draft = text
                files = withAsksFiles(files, added)
                send(text, in: catalog)
            }
        case .question(let id, let shown):
            openQuestion(id, answerShown: shown, in: catalog)
        case .thread(let id):
            open(id)
        case .voice:
            newChat()
            voiceRequests += 1
        }
    }

    /// Adds an Ask to the new chat's draft and staged files, unsent.
    private func keep(_ text: String, _ files: [CoachBridge.CoachFile]) {
        let key = Self.key(nil)
        drafts[key] = CoachAPI.jsTrim(drafts[key]).isEmpty ? text : drafts[key] + "\n\n" + text
        staged[key] = withAsksFiles(staged[key] ?? [], files)
    }

    /// The staged files plus as many of an Ask's as fit the web's three (embedded.js:615); any left
    /// over raise the composer's "Attach up to 3 files" notice.
    private func withAsksFiles(_ staged: [CoachBridge.CoachFile], _ added: [CoachBridge.CoachFile]) -> [CoachBridge.CoachFile] {
        let kept = Self.capped(staged, added)
        if kept.count < staged.count + added.count { fileNotice = CoachBridge.TOO_MANY }
        return kept
    }

    nonisolated static func capped(_ staged: [CoachBridge.CoachFile], _ added: [CoachBridge.CoachFile]) -> [CoachBridge.CoachFile] {
        Array((staged + added).prefix(CoachBridge.MAX_FILES))
    }

    // MARK: Threads

    func newChat() {
        stop()
        threadId = nil
        end = nil
        notice = nil
    }

    /// Turns Temporary chat on or off, on a new empty chat either way; what a temporary chat said
    /// is gone once it's off.
    func setTemporary(_ on: Bool) {
        guard on != temporary else { return }
        newChat()
        temporary = on
        scratch = ChatStore(fileURL: nil)
    }

    func open(_ id: String) {
        setTemporary(false)
        stop()
        threadId = chats.thread(id) == nil ? nil : id
        end = nil
        notice = nil
    }

    /// The question's own chat (the latest one about it, else a new one), with its answer sent to
    /// the Coach only when the student had it showing. An unknown question opens a new chat with
    /// the Coach's note.
    private func openQuestion(_ id: String, answerShown shown: Bool, in catalog: Catalog) {
        setTemporary(false)
        stop()
        end = nil
        notice = nil
        guard let x = catalog.question(number: id), catalog.topic(of: x) != nil else {
            threadId = nil
            notice = Self.QUESTION_MISSING
            return
        }
        let chat = chats.threads.last(where: { $0.questionId == x.number && !$0.archived })?.id
            ?? chats.startThread(questionId: x.number).id
        threadId = chat
        answerShown[chat] = shown
    }

    func question(in catalog: Catalog) -> Question? {
        questionId.flatMap { catalog.question(number: $0) }
    }

    /// The Coach's answer-access switch for a question chat ("Include revealed answer" / "Hide
    /// answer from Coach"): it applies from the next message.
    func setAnswerShown(_ shown: Bool) {
        guard let threadId else { return }
        answerShown[threadId] = shown
    }

    // MARK: Turns

    private enum Attached {
        case none
        case question(CoachAPI.QuestionContext)
        case unavailable
    }

    private func attached(_ catalogVersion: String, in catalog: Catalog) -> Attached {
        guard let questionId else { return .none }
        guard let x = catalog.question(number: questionId),
              let context = CoachAPI.context(x, revealed: answerIsShown, catalogVersion: catalogVersion, in: catalog)
        else { return .unavailable }
        return .question(context)
    }

    /// What a starter sends: the plan names the role being prepared for, the quiz sends its words,
    /// and "Run a mock interview" sends nothing (it opens Mock setup, C-40).
    nonisolated static func starterMessage(_ starter: String, role: String) -> String? {
        switch starter {
        case STARTERS[0]: CoachStartView.prepPlan(role)
        case STARTERS[2]: nil
        default: starter
        }
    }

    /// The composer's Send. The Coach composer refuses a request over `MAX_REQUEST` UTF-16 code
    /// units: the trimmed text alone here, or with files staged the text and files together, which
    /// `send` measures (`CoachBridge.tooLarge`, the bundle's `ux`). A request handed over from
    /// elsewhere in the app isn't measured again, as on the web.
    func submit(_ text: String, in catalog: Catalog) {
        if files.isEmpty, CoachAPI.jsTrim(text).utf16.count > Self.MAX_REQUEST {
            fileNotice = CoachBridge.TOO_LARGE
            return
        }
        send(text, in: catalog)
    }

    /// Sends `text` (with the staged files) as the next message and streams the Coach's reply. With
    /// the Coach up but no AI key, nothing is sent and the draft stays.
    func send(_ text: String, in catalog: Catalog) {
        let message = CoachAPI.jsTrim(text)
        guard !replying, case .ready(let version) = status, !message.isEmpty else { return }
        if CoachBridge.tooLarge(message, files) {
            fileNotice = CoachBridge.TOO_LARGE
            return
        }
        guard let catalogVersion = version else {
            end = .failed(.unconfigured)
            return
        }
        let context: CoachAPI.QuestionContext?
        switch attached(catalogVersion, in: catalog) {
        case .none: context = nil
        case .question(let c): context = c
        case .unavailable:
            notice = Self.CONTEXT_UNAVAILABLE
            return
        }
        let key = draftKey
        let attachments = files
        let id = threadId ?? chats.startThread().id
        threadId = id
        guard let thread = chats.thread(id) else { return }
        let first = thread.messages.isEmpty
        let user = CoachChats.Message(
            id: UUID().uuidString.lowercased(), role: .user,
            content: CoachAPI.userMessage(message, files: attachments))
        let provisional = first
            ? CoachAPI.provisionalTitle(context.map { "\($0.questionId) · \($0.prompt)" } ?? message) : nil
        chats.update(id) {
            $0.messages.append(user)
            if let provisional { $0.title = provisional }
        }
        drafts[key] = ""
        staged[key] = nil
        fileNotices[key] = nil
        notice = nil
        sent += 1
        respond(in: id, to: user, context: context, catalogVersion: catalogVersion)
        if first, context == nil, let provisional { name(id, first: message, provisional: provisional) }
    }

    /// Sends the last message again, in place of the reply that stopped or failed.
    func retry(in catalog: Catalog) {
        resend(in: catalog, dropping: stoppedId)
    }

    /// Regenerate response (the bundle's `regenerateResponse`): asks again for the last message's
    /// reply, which is added as the turn's newest version, the earlier ones kept.
    func regenerate(in catalog: Catalog) {
        guard end == nil, messages.last?.role == .assistant else { return }
        resend(in: catalog, dropping: nil)
    }

    private func resend(in catalog: Catalog, dropping: String?) {
        guard !replying, case .ready(let catalogVersion?) = status, let id = threadId, let thread,
              let i = thread.messages.lastIndex(where: { $0.role == .user })
        else { return }
        let context: CoachAPI.QuestionContext?
        switch attached(catalogVersion, in: catalog) {
        case .none: context = nil
        case .question(let c): context = c
        case .unavailable:
            notice = Self.CONTEXT_UNAVAILABLE
            return
        }
        if let dropping { chats.update(id) { $0.messages.removeAll { $0.id == dropping } } }
        respond(in: id, to: thread.messages[i], context: context, catalogVersion: catalogVersion)
    }

    /// One exchange as the bundle groups it: a student's message, or a Coach reply with its
    /// versions (the replies in a row, oldest first; Regenerate adds one).
    struct Turn: Identifiable, Hashable, Sendable {
        var versions: [CoachChats.Message]
        var id: String { versions[0].id }
        var role: CoachChats.Message.Role { versions[0].role }
    }

    /// `inherited`: a branch's copied messages, after which a reply starts its own turn.
    nonisolated static func turns(_ messages: [CoachChats.Message], inherited: Int? = nil) -> [Turn] {
        var turns: [Turn] = []
        for (i, message) in messages.enumerated() {
            if message.role == .assistant, i != inherited, let last = turns.last, last.role == .assistant {
                turns[turns.count - 1].versions.append(message)
            } else {
                turns.append(Turn(versions: [message]))
            }
        }
        return turns
    }

    /// Branch in new chat (the bundle's `branchThreadAtMessage`): a new chat holding this one up to
    /// and including reply `messageId` (every version before it, as the bundle copies them), on the
    /// same question, titled "Branch · …", and opened.
    func branch(at messageId: String) {
        guard !replying, let thread,
              let i = thread.messages.firstIndex(where: { $0.id == messageId }),
              thread.messages[i].role == .assistant
        else { return }
        let copied = thread.messages[...i].map {
            CoachChats.Message(id: UUID().uuidString.lowercased(), role: $0.role, content: $0.content)
        }
        let source = Self.oneBranchPrefix(thread.title)
        let origin = CoachChats.BranchOrigin(
            sourceThreadId: thread.id, sourceMessageId: messageId, sourceTitle: source,
            inheritedMessageCount: copied.count)
        let id = chats.startThread(questionId: thread.questionId).id
        chats.update(id) {
            $0.title = Self.branchTitle(source)
            $0.messages = copied
            $0.branchOrigin = origin
        }
        answerShown[id] = answerShown[thread.id]
        open(id)
    }

    /// The bundle's branch title: one "Branch · " in front, however often the chat was branched.
    nonisolated static func branchTitle(_ title: String) -> String {
        let once = oneBranchPrefix(title)
        return once.hasPrefix("Branch · ") ? once : "Branch · \(once)"
    }

    /// The title with repeated "Branch · " prefixes cut to one: the origin's `sourceTitle`.
    nonisolated static func oneBranchPrefix(_ title: String) -> String {
        title.replacing(#/^(?:Branch · )+/#, with: "Branch · ")
    }

    /// The open chat's origin, when it's a branch.
    var branchOrigin: CoachChats.BranchOrigin? { thread?.branchOrigin }

    /// The chat a branch came from, while it's still there: its current title (the bundle's
    /// `branchSourceTitle`), else nil and the line shows the saved title, unlinked.
    func branchSource(_ origin: CoachChats.BranchOrigin) -> String? {
        chats.thread(origin.sourceThreadId).flatMap { $0.archived ? nil : $0.title }
    }

    /// The turn the "Branched from" line follows: the one that ends the copied messages.
    nonisolated static func originTurn(_ turns: [Turn], _ origin: CoachChats.BranchOrigin?) -> String? {
        guard let origin else { return nil }
        var count = 0
        return turns.first { turn in
            count += turn.versions.count
            return count == origin.inheritedMessageCount
        }?.id
    }

    /// The history the Coach is sent: each turn's newest version, the turns grouped as on screen.
    nonisolated static func latestVersions(_ messages: [CoachChats.Message], inherited: Int? = nil) -> [CoachChats.Message] {
        turns(messages, inherited: inherited).compactMap(\.versions.last)
    }

    /// Whether Retry can help after this ending.
    nonisolated static func retries(_ end: TurnEnd) -> Bool {
        switch end {
        case .stopped: true
        case .failed(let failure): failure != .rejected && failure != .unconfigured
        }
    }

    private func respond(
        in id: String, to user: CoachChats.Message, context: CoachAPI.QuestionContext?, catalogVersion: String
    ) {
        guard let thread = chats.thread(id), let i = thread.messages.firstIndex(where: { $0.id == user.id }) else { return }
        let request = CoachAPI.request(
            threadId: id, messageId: user.id, message: user.content,
            earlier: Self.latestVersions(Array(thread.messages[..<i]), inherited: thread.branchOrigin?.inheritedMessageCount),
            context: context,
            catalogVersion: catalogVersion, studentContext: studentContext())
        turn += 1
        let mine = turn
        reply = ""
        replying = true
        end = nil
        stoppedId = nil
        replyThread = id
        let updates = client.stream(request)
        task = Task { [weak self] in
            var outcome: TurnEnd? = .failed(.other)
            for await update in updates {
                guard let self, mine == self.turn else { return }
                switch update {
                case .text(let more): self.reply += more
                case .done: outcome = nil
                case .failed(let failure): outcome = .failed(failure)
                }
            }
            guard let self, mine == self.turn else { return }
            self.finish(outcome)
        }
    }

    /// Saves a complete reply; a failed one shows why, with Retry.
    private func finish(_ outcome: TurnEnd?) {
        task = nil
        replying = false
        if outcome == nil, !reply.isEmpty, let id = replyThread {
            let text = reply
            chats.update(id) { $0.messages.append(CoachChats.Message(id: UUID().uuidString.lowercased(), role: .assistant, content: text)) }
        } else {
            end = outcome ?? .failed(.malformed)
        }
        reply = ""
        replyThread = nil
    }

    /// Stops the reply now (Stop, or the Chat going out of view): the request is cancelled and the
    /// words that arrived are kept as a stopped response, which Retry replaces.
    func stop() {
        guard replying else { return }
        turn += 1
        task?.cancel()
        task = nil
        if !reply.isEmpty, let id = replyThread {
            let kept = CoachChats.Message(id: UUID().uuidString.lowercased(), role: .assistant, content: reply)
            chats.update(id) { $0.messages.append(kept) }
            stoppedId = kept.id
        }
        reply = ""
        replying = false
        replyThread = nil
        end = .stopped
    }

    /// Replaces a new chat's first-message title with the Coach's generated one, unless it was
    /// renamed meanwhile.
    private func name(_ id: String, first: String, provisional: String) {
        let client = client
        Task { [weak self] in
            guard let title = await client.title(first), let self, self.chats.thread(id)?.title == provisional else { return }
            self.chats.update(id) { $0.title = title }
        }
    }
}

// MARK: - Screen

/// The Chat for `Route.chat`, showing the window's `ChatModel`. The web's Ask breadcrumb is the
/// navigation bar, with New chat in it.
struct ChatView: View {
    @State private var speech = SpeechRecognizer()
    /// GPT-Live; its turns are this chat's own (`voiceTurn`).
    @State private var live = LiveVoice()
    @State private var importing = false
    /// On screen in its stack; with `router.page` it says whether the Chat is the page showing
    /// (iPad keeps a visited destination alive while hidden).
    @State private var visible = false
    @State private var copied = 0
    /// Read aloud, from a response's More response actions: the response being read, while the
    /// voice speaks it.
    @State private var voice = SpeechVoice()
    @State private var reading: String?
    /// The version each reply shows, by its turn; the newest when unset, as in the bundle.
    @State private var shownVersion: [String: Int] = [:]
    /// The conversation column's width, for the student's bubbles.
    @State private var column: CGFloat = 0
    /// The conversation's width, for the empty heading's `clamp(26px, 2.4vw, 32px)`.
    @State private var width: CGFloat = 0
    /// Where the conversation is scrolled, for Jump to latest message.
    @State private var position = ScrollPosition(edge: .bottom)
    /// Scrolled up more than a screen from the end.
    @State private var farFromEnd = false
    /// The message just sent here, kept at the top of the screen while its reply comes in.
    @State private var pinned: String?
    /// The conversation's visible height, so that exchange fills a screen.
    @State private var viewport: CGFloat = 0
    @FocusState private var focused: Bool

    @Environment(ChatModel.self) private var model
    @Environment(\.content) private var catalog
    @Environment(CoachBridge.self) private var bridge
    @Environment(Router.self) private var router
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goals
    @Environment(LearnerStore.self) private var learner
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ChatStore.self) private var chatStore
    @Environment(\.shellNewConversation) private var newConversation
    #if os(iOS)
    @Environment(\.openCoachDrawer) private var openDrawer
    #endif
    @State private var renaming: ChatTarget?
    @State private var deleting: ChatTarget?

    /// Explicit, because the private state above would make the memberwise init file-private and
    /// the shell builds this view from AppShell.swift.
    init() {}

    private var showing: Bool { visible && router.page == .coach }

    /// The reading column: 820 pt at most, the page gutter (20 pt) at every width.
    private var gutter: CGFloat { Space.gutter }

    var body: some View {
        Group {
            switch model.status {
            case .loading: CoachLoading()
            case .unavailable: notConnected
            case .ready: conversation
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.page)
        // ChatGPT's bar (file header): the sidebar button, "AI Coach", New chat and "…".
        .navigationTitle(model.temporary ? "Temporary chat" : title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationBarBackButtonHidden(topLevel || bridge.returnPoint != nil)
        .toolbar {
            if let back = bridge.returnPoint {
                ToolbarItem(placement: .cancellationAction) { backToQuestion(back) }
                .sharedBackgroundVisibility(.hidden)
            }
            #if os(iOS)
            if bridge.returnPoint == nil, topLevel, let openDrawer {
                CoachDrawerItem(open: openDrawer.open)
            }
            #endif
            if model.status != .loading && model.status != .unavailable {
                ToolbarItem(placement: .primaryAction) { newChat }
                .sharedBackgroundVisibility(.hidden)
                if let chat = listedChat {
                    ToolbarItem(placement: .primaryAction) { chatMenu(chat) }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
        }
        .chatActionDialogs(renaming: $renaming, deleting: $deleting)
        .task { await live.refreshAvailability() }
        .task {
            live.delegate = { [weak model, catalog] said in try await Self.voiceTurn(said, model: model, catalog: catalog) }
            model.studentContext = { [progress, goals, learner, roles, catalog] in
                CoachContext.coachContext(
                    progress: progress.state, goals: goals.goals, learner: learner.learner,
                    role: roles.role, now: Progress.now(), in: catalog)
            }
            if model.status == .loading { await model.connect() }
        }
        .onAppear {
            visible = true
            take()
        }
        // Out of view or behind another destination, the Chat stops what it's doing (the web's
        // inactive Coach, embedded.js `stopActivity`): the words so far stay as a stopped reply
        // with Retry, dictation ends, the draft and chat stay.
        .onDisappear {
            visible = false
            pause()
        }
        .onChange(of: router.page) {
            if showing { take() } else { pause() }
            // Away from the AI Coach, the way back to the question is spent.
            if router.page != .coach { bridge.returnPoint = nil }
        }
        .onChange(of: bridge.pending) { take() }
        // Another chat, or a new one: the response being read is no longer on screen.
        .onChange(of: model.threadId) { old, _ in
            // Another chat opens at its end; a new chat's first message stays at the top.
            if old != nil { pinned = nil }
            voice.hush()
            // Another chat (not the new one's first message) is not the conversation voice joined.
            if old != nil { live.stop() }
        }
        .onChange(of: model.status) {
            take()
            model.deliver(in: catalog)
        }
        // Voice from the start screen: the new chat is open; started after this update, so the
        // thread change above doesn't end it.
        .onChange(of: model.voiceRequests) {
            Task { startVoice() }
        }
        // How a turn ended is read out once, when it ends, and only while the Chat is showing (a
        // reply stopped by leaving isn't).
        .onChange(of: model.end) { _, end in
            guard showing, let end else { return }
            let failure: String? = if case .failed(let f) = end { f.message } else { nil }
            FailedReplyRow.announce(failure: failure)
        }
        // Dictating stops Read aloud, so the voice never talks over the mic.
        .onChange(of: speech.listening) { _, listening in
            if listening { voice.hush() }
        }
        .onChange(of: speech.transcript) {
            if speech.listening { model.draft = speech.transcript }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: model.sent)
    }

    /// Back to the question Ask Coach was opened from: its tab, still on the question.
    private func backToQuestion(_ back: CoachBridge.ReturnPoint) -> some View {
        Button {
            router.page = back.page
        } label: {
            HStack(spacing: 4) {
                Image(icon: "lucide.chevron-left").font(.system(size: 17, weight: .semibold))
                Text(verbatim: back.title)
            }
            .foregroundStyle(.inkStrong)
        }
        .accessibilityLabel(Text(verbatim: "Back to question \(back.title)"))
        .help("Back to the question")
    }

    /// The bar's pencil: the empty chat, in place, its composer ready (the shell's New
    /// conversation where it has one).
    private var newChat: some View {
        Button {
            model.newChat()
            model.setTemporary(false)
            CoachMode.inPlace {
                if let newConversation { newConversation() } else { CoachMode.goToStart(router) }
            }
        } label: {
            Image(icon: "lucide.square-pen").foregroundStyle(.inkStrong)
        }
        .accessibilityLabel("New chat")
        .help("New chat")
    }

    /// No Back where the Chat is the AI Coach's first screen (file header).
    private var topLevel: Bool { CoachMode.isTopLevelChat(router.paths[.coach] ?? []) }

    /// "AI Coach", where ChatGPT's bar names ChatGPT: a chat's own title would be cut with "…" in
    /// the bar (the Whole Words Rule); the drawer shows it whole.
    private let title = "Coach"

    /// The open chat, once it is listed (a first message makes it so).
    private var listedChat: CoachChats.Chat? {
        model.threadId.flatMap { id in chatStore.chats.first { $0.id == id } }
    }

    private func chatMenu(_ chat: CoachChats.Chat) -> some View {
        ChatActionMenu(title: "More actions", chat: ChatTarget(id: chat.id, title: chat.title),
                       pin: (chat.pinned, { bridge.pinCoachChat(chat.id, !chat.pinned) }),
                       renaming: $renaming, deleting: $deleting) {
            Image(icon: "lucide.ellipsis")
                .foregroundStyle(.inkStrong)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .help("More actions")
    }

    private func pause() {
        model.stop()
        // The gateway's last words still land in the draft.
        if speech.listening { Task { model.draft = await speech.finish() } }
        voice.hush()
        live.stop(now: true)
    }

    /// Read aloud, or Stop reading on the response being read.
    private func read(_ message: CoachChats.Message) {
        if voice.speaking && reading == message.id {
            voice.hush()
            reading = nil
            return
        }
        reading = message.id
        voice.say(MessageRow.plain(message.content))
    }

    private func take() {
        guard showing else { return }
        model.take(from: bridge, in: catalog)
    }

    // MARK: Not connected (C-35, C-37)

    /// The Coach's not-connected state with the Ask it holds, unsent.
    private var notConnected: some View {
        CoachNotConnected(held: heldAsk) {
            Task { await model.connect() }
        }
    }

    private var heldAsk: String? {
        if case .ask(let text, _)? = model.held { return text }
        return nil
    }

    // MARK: Conversation (C-33)

    private var general: Bool { model.questionId == nil }

    /// The student's bubble: at most 68% of the column (38rem); 88% on phones, as in study sessions.
    private var bubbleMax: CGFloat {
        guard column > 0 else { return .infinity }
        return regular ? min(column * 0.68, 608) : column * 0.88
    }
    private var empty: Bool { model.messages.isEmpty && !model.replying }

    private var conversation: some View {
        ScrollViewReader { proxy in
            conversationScroll
                .onChange(of: pinned) { _, id in
                    guard id != nil else { return }
                    // Once the exchange is laid out a screen tall, its message goes to the top.
                    Task {
                        try? await Task.sleep(for: .milliseconds(50))
                        withAnimation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion)) {
                            proxy.scrollTo(Self.exchange, anchor: .top)
                        }
                    }
                }
        }
    }

    /// The exchange being answered, for scrolling its message to the top.
    private static let exchange = "exchange"

    private var conversationScroll: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                if let notice = model.notice {
                    Text(notice)
                        .textStyle(.label)
                        .foregroundStyle(.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let x = model.question(in: catalog) {
                    questionCard(x)
                }
                // While talking, an empty chat is only the orb, as ChatGPT's.
                if empty && !live.voiceActive {
                    emptyHeading
                }
                let origin = model.branchOrigin
                let turns = ChatModel.turns(model.messages, inherited: origin?.inheritedMessageCount)
                let cut = pinned.flatMap { id in turns.firstIndex { $0.id == id } } ?? turns.count
                rows(Array(turns[..<cut]), of: turns, origin: origin)
                // The message just sent sits at the top of the screen and the reply writes itself
                // under it, as ChatGPT's: the exchange is at least a screen tall, so it can.
                if cut < turns.count || model.replying || model.end != nil {
                VStack(alignment: .leading, spacing: 20) {
                    rows(Array(turns[cut...]), of: turns, origin: origin)
                    if model.replying {
                        if model.reply.isEmpty {
                            Typing(label: "Coach is responding.", text: "Coach is responding.")
                        } else {
                            CoachRichText(text: model.reply)
                        }
                    }
                    if let end = model.end {
                        endRow(end)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: pinned == nil ? nil : max(0, viewport - 32), alignment: .topLeading)
                .id(Self.exchange)
                }
            }
            .motion(Motion.reveal, value: model.messages.count)
            .frame(maxWidth: 820)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { column = $0 }
            .padding(.horizontal, gutter)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
        // A new or short chat sits on the composer, as the Coach's phone layout puts it.
        .defaultScrollAnchor(.bottom)
        .defaultScrollAnchor(.bottom, for: .alignment)
        // An old chat follows its end; a message just sent stays put while its reply grows.
        .defaultScrollAnchor(pinned == nil ? .bottom : .top, for: .sizeChanges)
        .scrollPosition($position)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            // More than a screen from the end; under a message just sent, as soon as the reply
            // runs past the screen.
            geometry.contentSize.height - geometry.visibleRect.maxY > (pinned == nil ? geometry.containerSize.height : 48)
        } action: { _, far in
            farFromEnd = far
        }
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.containerSize.height
        } action: { _, height in
            viewport = height
        }
        .onChange(of: model.messages.last { $0.role == .user }?.id, initial: true) { pin() }
        .onChange(of: model.replying) { pin() }
        .scrollDismissesKeyboard(.interactively)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .overlay(alignment: .bottom) {
            if farFromEnd { jumpToLatest }
        }
        .motion(Motion.reveal, value: farFromEnd)
        .safeAreaBar(edge: .bottom, spacing: 0) { dock }
        .sensoryFeedback(.success, trigger: copied)
    }

    /// The Coach's Jump to latest message (embedded.css:880-947): a round button floating centered
    /// over the end of the conversation once it's scrolled up more than a screen. While a reply
    /// streams, three dots replace its arrow.
    /// The turns' rows: each message, and the line under the reply a branch starts after.
    @ViewBuilder
    private func rows(_ shown: [ChatModel.Turn], of turns: [ChatModel.Turn], origin: CoachChats.BranchOrigin?) -> some View {
        let originAfter = ChatModel.originTurn(turns, origin)
        // "Coach can make mistakes" shows once, under the conversation's first reply.
        let firstReply = turns.first { $0.role == .assistant }?.id
        ForEach(shown) { turn in
            let last = turn.role == .assistant && turn.id == turns.last?.id
            // A reply being regenerated gives way to the new one streaming in below, except a
            // branch's last copied reply: as in the bundle, the new one is a turn of its own.
            if !(last && model.replying && turn.id != originAfter) {
                let index = min(shownVersion[turn.id] ?? turn.versions.count - 1, turn.versions.count - 1)
                let message = turn.versions[index]
                MessageRow(
                    message: message, copied: $copied, bubbleMax: bubbleMax,
                    reading: voice.speaking && reading == message.id, onRead: { read(message) },
                    disclaimer: turn.id == firstReply,
                    version: index, versionCount: turn.versions.count,
                    onVersion: { shownVersion[turn.id] = $0 },
                    onRegenerate: last && model.end == nil
                        ? { shownVersion[turn.id] = nil; model.regenerate(in: catalog) } : nil,
                    onBranch: model.replying ? nil : { model.branch(at: message.id) })
                    .transition(Motion.transition(reduceMotion: reduceMotion))
            }
            if let origin, turn.id == originAfter {
                BranchOriginLine(origin: origin, source: model.branchSource(origin)) {
                    model.open(origin.sourceThreadId)
                }
            }
        }
    }

    /// A message being answered (not an old chat opened) goes to the top of the screen.
    private func pin() {
        guard model.replying, let id = model.messages.last(where: { $0.role == .user })?.id, pinned != id else { return }
        pinned = id
    }

    private var jumpToLatest: some View {
        Button {
            withAnimation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion)) {
                position.scrollTo(edge: .bottom)
            }
        } label: {
            // The bundle's chevron, its own glyph at 22 pt; while a reply comes in SF's ellipsis at 20
            // (SF draws a size larger than Lucide), in the same 44 pt circle.
            Image(icon: model.replying ? "ellipsis" : "lucide.chevron-down")
                .font(.system(size: model.replying ? 20 : 22, weight: .semibold))
                .symbolEffect(.variableColor.iterative, isActive: model.replying && !reduceMotion)
                .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
        }
        // The web's flat 44 pt round button (embedded.css:880-884): Page fill, a 16% Ink hairline,
        // Muted icon. Glass stays on system chrome only.
        .outlineButton(.circle, fill: .page, border: Color.ink.opacity(0.16), foreground: .muted)
        .accessibilityLabel("Jump to latest message")
        .help("Jump to latest message")
        .padding(.bottom, 12)
        .transition(.opacity)
    }

    /// The general chat's heading follows the web's clamp at regular width; 26 pt on iPhone and for
    /// a question's chat.
    private var headingSize: CGFloat {
        Self.headingSize(width: width, regular: regular && general)
    }

    nonisolated static func headingSize(width: CGFloat, regular: Bool) -> CGFloat {
        regular ? min(32, max(26, width * 0.024)) : 26
    }

    private var emptyHeading: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(general ? "What can I help you work through?" : "Work through this question")
                .font(.inter(.semibold, size: headingSize, relativeTo: .title))
                .tracking(-0.025 * headingSize)
                .foregroundStyle(.ink)
                .accessibilityAddTraits(.isHeader)
            // The Coach's intro: its full line at laptop width, the compact one on phones.
            Text(general
                ? (regular
                    ? "Work through \(roles.role) questions, strengthen an answer, or plan your prep."
                    : "Work through a concept, plan practice, or refine an answer.")
                : "Use the attached canonical question to work through a precise interview answer.")
                .textStyle(.body)
                .foregroundStyle(.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 24)
        .transition(Motion.transition(reduceMotion: reduceMotion))
    }

    /// The attached question, as the Coach's context ledger lists it, with its answer-access switch.
    /// The answer is sent only with key points to send with it (`CoachAPI.context`), so a question
    /// without them has no switch and always reads "Hints only".
    private func questionCard(_ x: Question) -> some View {
        let switchable = !(x.keyPoints ?? []).isEmpty
        let revealed = switchable && model.answerIsShown
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Question \(x.number) context")
                    .textStyle(.caption)
                    .foregroundStyle(.muted)
                Text(x.q)
                    .textStyle(.title)
                    .foregroundStyle(.ink)
                Text(revealed ? "Revealed answer included" : "Hints only · answer hidden")
                    .textStyle(.caption)
                    .foregroundStyle(.muted)
            }
            .accessibilityElement(children: .combine)
            if switchable {
                Button(revealed ? "Hide answer from Coach" : "Include revealed answer") {
                    model.setAnswerShown(!revealed)
                }
                .pillButton(.quiet)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.surface, in: .rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.cardBorder, lineWidth: 1) }
        .accessibilityElement(children: .contain)
    }

    private func endRow(_ end: ChatModel.TurnEnd) -> some View {
        let failure: String? = if case .failed(let f) = end { f.message } else { nil }
        return FailedReplyRow(failure: failure, onRetry: ChatModel.retries(end) ? { model.retry(in: catalog) } : nil)
    }

    // MARK: Composer

    /// The empty chat's composer and starters, in the same place: ChatGPT's suggestion lines above it
    /// in a new chat, as the start screen's.
    private var dock: some View {
        VStack(spacing: 0) {
            if empty, general, model.notice == nil, !live.voiceActive {
                starters
                    .padding(.bottom, 8)
            }
            AIComposer(
                value: model.draft,
                onChange: { text in
                    model.draft = text
                    model.fileNotice = ""
                },
                onSend: { send() },
                // While a reply comes in, Stop takes Send's place (the Coach's `.coach-stop`).
                onStop: { model.stop() },
                label: "Message Coach",
                placeholder: general ? "Ask Coach" : "Ask about this question",
                field: $focused,
                busy: model.replying,
                dictating: speech.listening,
                transcribing: speech.transcribing,
                onCancelDictate: { speech.abort() },
                level: { speech.level() },
                onDictate: { dictate() },
                // A temporary chat has no voice (as ChatGPT's): Send keeps the end slot.
                onVoice: model.temporary ? nil : { startVoice() },
                voiceReady: live.voiceReady,
                actions: [.addFiles { importing = true }],
                error: live.statusLine ?? micError ?? (model.fileNotice.isEmpty ? nil : model.fileNotice),
                voiceActive: live.voiceActive,
                voiceMicOff: live.voiceMicOff,
                onMuteVoice: { live.setMuted(!live.muted) },
                onEndVoice: { live.stop() },
                voiceOrb: AnyView(LiveVoiceOrb(voice: live)),
                attachment: model.files.isEmpty
                    ? nil
                    : AnyView(ComposerFileChips(files: Bindable(model).files, notice: Bindable(model).fileNotice, field: $focused)),
                // Composer v2, the empty chat's (CoachStartView), so the first message changes
                // nothing under the thumb.
                style: .surface)
        }
        .motion(Motion.reveal, value: empty)
        .frame(maxWidth: 820)
        .padding(.horizontal, gutter)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .composerFileImporter(
            isPresented: $importing, files: Bindable(model).files, text: model.draft,
            notice: Bindable(model).fileNotice, field: $focused)
    }

    /// The Coach's conversation starters in a new chat (`starterMessage`), as the empty chat's.
    private var starters: some View {
        CoachStarters { starter in
            if let message = ChatModel.starterMessage(starter, role: roles.role) {
                model.send(message, in: catalog)
            } else {
                router.open(.mockSetup())
            }
        }
    }

    /// SpeechRecognizer's `error` is already the web's copy (an aborted session never sets it).
    private var micError: String? { speech.error }

    private func startVoice() {
        speech.stop()
        voice.hush()
        live.start(mode: .chat)
    }

    private func dictate() {
        if speech.listening {
            // The gateway's last words land a moment after the mic stops.
            Task { model.draft = await speech.finish() }
        } else {
            speech.start(from: model.draft)
        }
    }

    /// One spoken (or typed-while-talking) turn (embedded.js `voiceTurn`): sent as a chat message
    /// the way the composer sends it, keeping any draft, and answered with the Coach's reply as
    /// plain text. Throws when the turn didn't happen or the student moved to another chat, and
    /// voice says it couldn't reach the Coach rather than another chat's answer.
    private static func voiceTurn(_ said: String, model: ChatModel?, catalog: Catalog) async throws -> String {
        guard let model else { throw CancellationError() }
        try await LiveVoice.wait(seconds: 120) { !model.replying }
        let before = model.messages.count
        let draft = model.draft
        model.send(said, in: catalog)
        // Send clears the draft; the typed words come back, in the chat now open.
        if !draft.isEmpty { model.draft = draft }
        guard let id = model.threadId, model.messages.count > before else { throw CancellationError() }
        try await LiveVoice.wait(seconds: 120) { !model.replying }
        guard model.threadId == id, model.end == nil, let reply = model.messages.last, reply.role == .assistant
        else { throw CancellationError() }
        return MessageRow.plain(reply.content)
    }

    private func send() {
        // Voice on: typing goes to the voice, as a turn it answers aloud.
        if live.voiceActive {
            live.sendText(model.draft)
            model.draft = ""
            return
        }
        // Dictating: wait for the last words, then send them.
        if speech.listening {
            Task {
                model.draft = await speech.finish()
                send()
            }
            return
        }
        model.submit(model.draft, in: catalog)
    }
}

// MARK: - Pieces

/// Loading the Coach (C-34): nothing visible, no skeleton (the web's 89455a97); screen readers hear
/// the state. The Chat and a study session show it while they check that the Coach answers.
struct CoachLoading: View {
    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement()
            .accessibilityLabel("Loading the Coach")
    }
}

/// One message: the student's in a Row Tint bubble on the right (its files listed above it), the
/// Coach's as rich text across the column with the bundle's response actions under it, left
/// aligned in one row as ChatGPT's app has them (`.coach-response-actions`): Copy response, Share
/// response, Regenerate response (the last reply only), and More response actions with Read aloud
/// (Stop reading while it reads); then, once a reply has versions, Previous and Next response
/// version around "2 of 3". More opens with today's time, as the bundle's, and also holds Branch in
/// new chat.
struct MessageRow: View {
    let message: CoachChats.Message
    @Binding var copied: Int
    let bubbleMax: CGFloat
    /// This response is being read aloud.
    let reading: Bool
    let onRead: () -> Void
    /// "Coach can make mistakes" shows under this reply: the conversation's first.
    var disclaimer = false
    /// The version showing, of `versionCount`, and the turn's switch between them.
    var version = 0
    var versionCount = 1
    var onVersion: (Int) -> Void = { _ in }
    /// nil where the reply can't be regenerated (all but the last).
    var onRegenerate: (() -> Void)?
    /// nil while a reply streams.
    var onBranch: (() -> Void)?
    /// This response's copies; the latest shows "Response copied" and a check for 2 seconds.
    @State private var copies = 0
    @State private var justCopied = false

    var body: some View {
        switch message.role {
        case .user:
            let parts = CoachAPI.split(message.content)
            VStack(alignment: .trailing, spacing: 0) {
                if !parts.files.isEmpty {
                    Label(parts.files.map(\.name).joined(separator: ", "), systemImage: "paperclip")
                        .textStyle(.caption)
                        .foregroundStyle(.muted)
                        .accessibilityLabel("Attached files: \(parts.files.map(\.name).joined(separator: ", "))")
                }
                // ChatGPT's pill (clemente, 2026-10-16): rounder, a little roomier. Body 17 on a Row fill.
                Text(parts.message)
                    .textStyle(.body)
                    .lineSpacing(Self.bodyLead)
                    .foregroundStyle(.ink)
                    .textSelection(.enabled)
                    .padding(.horizontal, Space.base)
                    .padding(.vertical, Space.snug)
                    .background(.row, in: .rect(cornerRadius: Corner.bubble, style: .continuous))
                // Under it, as under ChatGPT's: Copy and Share (no Edit: a sent message stays).
                HStack(spacing: 0) {
                    copyButton(parts.message, label: "message")
                    ShareLink(item: parts.message) {
                        actionIcon("web.share")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Share message")
                    .help("Share message")
                }
                // Glyphs 8 pt under the bubble and in line with its text; the targets stay 44 pt.
                .padding(.top, -4)
                .padding(.bottom, -12)
                .padding(.trailing, 4)
            }
            .frame(maxWidth: bubbleMax, alignment: .trailing)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityElement(children: .contain)
        case .assistant:
            VStack(alignment: .leading, spacing: 0) {
                CoachRichText(text: message.content)
                    .textSelection(.enabled)
                // Wraps at large type sizes, the versions as one piece.
                // ChatGPT's order: Copy, Share, Read aloud, Regenerate, then More.
                Flow(spacing: 0) {
                    copyButton(message.content, label: "response")
                    ShareLink(item: Self.plain(message.content), subject: Text("Wall Street Prep Coach response")) {
                        actionIcon("web.share")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Share response")
                    .help("Share response")
                    Button(action: onRead) {
                        actionIcon(reading ? "web.stop" : "web.read")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(reading ? "Stop reading" : "Read aloud")
                    .help(reading ? "Stop reading" : "Read aloud")
                    if let onRegenerate {
                        Button(action: onRegenerate) {
                            actionIcon("web.regenerate")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Regenerate response")
                        .help("Regenerate response")
                    }
                    // The web's panel, no glass; the bundle's `.coach-response-menu-time` is its
                    // note: today's clock as the menu opens.
                    ActionMenu(title: "More response actions",
                               items: onBranch.map { [ActionMenuItem(label: "Branch in new chat", icon: "web.branch", action: $0)] } ?? [],
                               note: { "Today, \(Date.now.formatted(date: .omitted, time: .shortened))" }) {
                        actionIcon("web.more")
                    }
                    .buttonStyle(.borderless)
                    .help("More response actions")
                    if versionCount > 1 {
                        versions
                    }
                }
                .padding(.leading, -12)
                if disclaimer {
                    Text("Coach can make mistakes. Check important answers.")
                        .textStyle(.label)
                        .foregroundStyle(.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Body 17 sits on a 25 pt line in the redesign (Inter's own line is 1.21 em).
    static let bodyLead: CGFloat = 4.5

    /// Copy, with the web's check and "… copied" label for 2 seconds after the last copy.
    private func copyButton(_ text: String, label: String) -> some View {
        Button {
            Self.copy(text)
            copied += 1
            copies += 1
        } label: {
            actionIcon(justCopied ? "web.check" : "web.copy")
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(justCopied ? "\(label.capitalized) copied" : "Copy \(label)")
        .help(justCopied ? "\(label.capitalized) copied" : "Copy \(label)")
        .task(id: copies) {
            guard copies > 0 else { return }
            justCopied = true
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { justCopied = false }
        }
    }

    /// The bundle's `.coach-response-versions`: Previous, "2 of 3", Next. The ends disable rather
    /// than hide, so the row never shifts.
    private var versions: some View {
        HStack(spacing: 0) {
            Button { onVersion(version - 1) } label: {
                actionIcon("web.chevron-left")
            }
            .buttonStyle(.borderless)
            .disabled(version == 0)
            .accessibilityLabel("Previous response version")
            .help("Previous response version")
            Text("\(version + 1) of \(versionCount)")
                .font(.inter(.regular, size: 13, relativeTo: .footnote))
                .monospacedDigit()
                .foregroundStyle(.muted)
            Button { onVersion(version + 1) } label: {
                actionIcon("web.chevron-right")
            }
            .buttonStyle(.borderless)
            .disabled(version == versionCount - 1)
            .accessibilityLabel("Next response version")
            .help("Next response version")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Response versions")
    }

    /// One action's icon, 20 pt Icon Muted in a 44 pt square (the bundle's 32 px buttons, at Apple's
    /// target size): the glyphs sit 24 pt apart.
    private func actionIcon(_ symbol: String) -> some View {
        Image(icon: symbol)
            .font(.system(size: 20))
            .foregroundStyle(.iconMuted)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
    }

    /// A response as plain words, for Share and Read aloud: the Markdown's inline marks, heading
    /// hashes, bullets and code fences dropped, math as text (`CoachMath`), its line breaks and list
    /// numbers kept.
    nonisolated static func plain(_ markdown: String) -> String {
        var inMath = false
        let lines = markdown.components(separatedBy: "\n").compactMap { line -> String? in
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") { return nil }
            if t == "$$" {
                inMath.toggle()
                return nil
            }
            if inMath { return CoachMath.text(t) }
            if let formulas = CoachMath.display(t) { return formulas.map(CoachMath.text).joined(separator: "\n") }
            // Rules and setext underlines are drawn, not words.
            if t.contains(/^([-*_])(\s*\1){2,}$|^[-=]+$/) { return nil }
            var rest = Substring(t)
            if let r = rest.range(of: #"^((#{1,6}|[-*+])\s+|>\s?)"#, options: .regularExpression) {
                rest = rest[r.upperBound...]
            }
            return (try? AttributedString(
                markdown: CoachMath.inline(String(rest)), options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
                .map { String($0.characters) } ?? String(rest)
        }
        return lines.joined(separator: "\n").replacing(/\n{3,}/, with: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func copy(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}

/// The bundle's `.coach-branch-origin`: after a branch's copied messages, "Branched from" and the
/// source chat's title between two hairlines, 12 pt in Subtle (Muted Faint); the underlined title
/// opens that chat while it's still there, else shows as saved. The bundle also scrolls to the reply
/// it branched at; native opens the chat at its end.
private struct BranchOriginLine: View {
    let origin: CoachChats.BranchOrigin
    /// The source chat's current title; nil once it's gone.
    let source: String?
    let open: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            hairline
            HStack(spacing: 0) {
                Text("Branched from ")
                if let source {
                    // Underlined in the line's own colour, 44 pt tall, as the bundle's.
                    Button(action: open) {
                        Text(source)
                            .underline()
                            .padding(.horizontal, 4)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.mutedFaint)
                    .accessibilityLabel("Open source chat \(source)")
                } else {
                    Text(origin.sourceTitle)
                }
            }
            .font(.inter(.medium, size: 13, relativeTo: .caption))
            .foregroundStyle(.mutedFaint)
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
            hairline
        }
        .padding(.top, 32 - 12)
        .padding(.bottom, 20 - 12)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Branched conversation origin")
    }

    private var hairline: some View {
        Rectangle()
            .fill(.cardBorder)
            .frame(minWidth: 8, maxWidth: .infinity, maxHeight: 1)
            .accessibilityHidden(true)
    }
}

/// The Coach's rich responses: headings, bulleted and numbered lists, code blocks, display math
/// and paragraphs with inline Markdown (bold, italic, code, links) and math (`CoachMath`), at Body
/// 17 in Ink on a 25 pt line.
struct CoachRichText: View {
    let text: String

    enum Block: Hashable {
        case heading(String)
        case item(marker: String, text: String)
        case code(String)
        /// A `$$…$$` formula, as TeX.
        case math(String)
        /// A `>` quote's lines (a blank one parts paragraphs).
        case quote(String)
        /// A `---` thematic break.
        case rule
        case paragraph(String)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(Self.blocks(text).enumerated()), id: \.offset) { _, block in
                switch block {
                case .heading(let line):
                    inline(line).textStyle(.title).accessibilityAddTraits(.isHeader)
                case .item(let marker, let line):
                    // The marker's column is 10 pt wide, 6 in, then 10 to the words (Figma).
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(marker).monospacedDigit().foregroundStyle(.muted)
                            .frame(minWidth: 10, alignment: .leading)
                        inline(line)
                    }
                    .padding(.leading, 6)
                case .code(let code):
                    Text(code)
                        .font(.system(.callout, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(.row, in: .rect(cornerRadius: 8))
                case .math(let tex):
                    // Centred on its own line in a serif, as KaTeX sets display math.
                    Text(CoachMath.text(tex))
                        .font(.system(.body, design: .serif))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                case .quote(let lines):
                    // The bundle's .coach-rich-text blockquote: a 2 px line-strong frame, 16 px
                    // corners, the page fill and muted words.
                    inline(lines)
                        .foregroundStyle(.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 12)
                        .padding(.horizontal, 16)
                        .background(.page, in: .rect(cornerRadius: 16))
                        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.controlBorder, lineWidth: 2) }
                case .rule:
                    Divider().accessibilityHidden(true)
                case .paragraph(let line):
                    inline(line)
                }
            }
        }
        .textStyle(.body)
        .foregroundStyle(.ink)
        .lineSpacing(MessageRow.bodyLead)
        .tint(.brand)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func inline(_ line: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let line = CoachMath.inline(line)
        return Text(Self.safeLinks(try? AttributedString(markdown: line, options: options)) ?? AttributedString(line))
    }

    /// A reply can carry [text](url) from a prompt-injected file: only https links stay tappable;
    /// tel:, sms:, other apps' schemes and the like lose their link and show as plain text.
    nonisolated static func safeLinks(_ text: AttributedString?) -> AttributedString? {
        guard var text else { return nil }
        for run in text.runs {
            if let url = run.link, url.scheme?.lowercased() != "https" { text[run.range].link = nil }
        }
        return text
    }

    /// The reply's blocks, line by line; an unclosed code fence (a reply still streaming) runs to
    /// the end.
    nonisolated static func blocks(_ text: String) -> [Block] {
        var blocks: [Block] = []
        var paragraph: [String] = []
        var code: [String]?
        var math: [String]?
        var quote: [String] = []
        func flush() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))) }
            paragraph = []
            if !quote.isEmpty { blocks.append(.quote(quote.joined(separator: "\n"))) }
            quote = []
        }
        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if let open = code {
                if line.hasPrefix("```") {
                    blocks.append(.code(open.joined(separator: "\n")))
                    code = nil
                } else {
                    code = open + [raw]
                }
                continue
            }
            if let open = math {
                if line.hasSuffix("$$") {
                    blocks.append(.math((open + [String(line.dropLast(2))]).joined(separator: "\n")
                        .trimmingCharacters(in: .whitespacesAndNewlines)))
                    math = nil
                } else {
                    math = open + [line]
                }
                continue
            }
            if let match = line.firstMatch(of: /^>\s?(.*)$/) {
                if !paragraph.isEmpty { flush() }
                quote.append(String(match.1))
                continue
            }
            if !quote.isEmpty { flush() }
            if line.hasPrefix("```") {
                flush()
                code = []
            } else if line.contains(/^[-=]+$/), !paragraph.isEmpty {
                // A setext underline: the paragraph above is a heading, as remark reads it.
                blocks.append(.heading(paragraph.joined(separator: " ")))
                paragraph = []
            } else if line.contains(/^([-*_])(\s*\1){2,}$/) {
                flush()
                blocks.append(.rule)
            } else if let formulas = CoachMath.display(line) {
                flush()
                blocks += formulas.map(Block.math)
            } else if line.hasPrefix("$$") {
                flush()
                math = [String(line.dropFirst(2))]
            } else if line.isEmpty {
                flush()
            } else if let match = line.firstMatch(of: /^#{1,6}\s+(.+)$/) {
                flush()
                blocks.append(.heading(String(match.1)))
            } else if let match = line.firstMatch(of: /^[-*•]\s+(.+)$/) {
                flush()
                blocks.append(.item(marker: "•", text: String(match.1)))
            } else if let match = line.firstMatch(of: /^(\d+)[.)]\s+(.+)$/) {
                flush()
                blocks.append(.item(marker: "\(match.1).", text: String(match.2)))
            } else {
                paragraph.append(line)
            }
        }
        if let code { blocks.append(.code(code.joined(separator: "\n"))) }
        if let math { blocks.append(.math(math.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))) }
        flush()
        return blocks
    }
}

#Preview {
    let router = Router()
    let chats = ChatStore(fileURL: nil)
    let drafts = DraftStore(defaults: nil)
    NavigationStack {
        ChatView()
    }
    .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
    .environment(chats)
    .environment(drafts)
    .environment(ChatModel(chats: chats, drafts: drafts))
    .environment(router)
    .environment(CoachBridge(router: router, chats: chats))
    .environment(ProgressStore(fileURL: nil))
    .environment(RoleStore(defaults: nil))
    .environment(GoalsStore(defaults: nil))
    .environment(LearnerStore(defaults: nil))
}
