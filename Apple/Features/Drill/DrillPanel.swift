import SwiftUI

// The drill (src/components/questions/DrillPanel.tsx): one chat about one question, beside it.
// Three ways in, all into the same thread:
//   voice   the orb; the interviewer asks out loud, the student answers out loud, words stay hidden
//           until the exchange ends (like an interview), then the whole thing shows up in the chat
//   dictate the mic fills the message box as the student talks; edit, then send
//   type    the message box
// The flow: answer, at most one follow-up, a scored result, then questions about this one answer.
// Wandering past the question twice earns an offer to continue in the question's study session,
// which then runs right here (D-25), saved as one of that session's conversations.
//
// The study step follows the study session (owner decision 28, unlike the web, which answers from
// four canned replies and saves them): it first checks that the Coach answers (the session's
// check). When it doesn't, the step shows the Coach's not-connected state (`CoachNotConnected`,
// Reconnect checks again) at the end of the conversation, and nothing is started or saved; the
// drill goes on with its own rules. Connected, a tutor call that fails shows the failed-reply row
// (`FailedReplyRow`) with Retry response, which sends the same turn again.
//
// The host (QuestionDetailView) places it: docked beside the card on iPad and Mac (D-01), a
// full-screen cover on iPhone. The host also owns its model, one per question as the web keys the
// panel, so moving between the dock and the cover (an iPad crossing compact and regular in Split
// View or Stage Manager) keeps the conversation, the voice and a reply on its way.
//
// Native, against the web: the conversation scrolls between a top and the composer, which rides
// in `safeAreaBar(edge: .bottom)`: above the keyboard, with the system's scroll-edge effect under
// it. Buttons are the system's (`.borderless` in the header, the option rows on the result in the
// shared outline's box, the brand pill for the study handoff), with the system's hover, press and
// focus ring.
//
// What moved, at compact width (the iPhone cover): the web's panel header gives way to the system
// navigation bar, since a full-screen cover is a modal task and the HIG gives it a bar with a
// standard Close. Close (`xmark`, "Close Coach", Esc on a hardware keyboard) leads, the Coach mark
// and Coach take the title with the number as its subtitle, and Open in Coach (↗ alone) trails, for
// bank questions only. The drill has no Stop (the web's neither), so Esc always means Close. The
// docked panel keeps the web's header (`DrillHeader`): Coach mark, Coach, the number where it
// fits, Open in AI Coach (its arrow alone, the words its tooltip and VoiceOver name), Close; it
// drops the number when it doesn't fit, as the web hides the number under 360 px. The cover also follows the design
// prototype's Drill: 40 pt under the bar, the question as asked as the page's 20 pt heading
// instead of a chat line, the result on a flat card (20 pt padding, 14 pt gaps), and a hard scroll
// edge under the bar so text never shows behind the title.
//
// One column as on the web; the student's bubbles keep the web's phone width (88%) at compact
// width. A chat drill doesn't raise the keyboard on open on iPhone (iOS Safari doesn't either, the
// web's focus there only places the caret); iPad and Mac focus the message box as the web does.
// The Practice a different question picker is a sheet (the web's dialog, full screen at 375 px).

// MARK: - Dictation that waits for the last words

/// Speech whose last words arrive after `stop()` (dictation through the gateway, transcribed a
/// phrase at a time): `transcribing` while they are on their way, and `finish()` to wait for them.
@MainActor protocol DictatingSpeech: ConversationSpeech {
    var transcribing: Bool { get }
    func finish() async -> String
}

extension SpeechRecognizer: DictatingSpeech {}

extension ConversationSpeech {
    /// The last words are still being turned into text (the composer shows "Transcribing…").
    var transcribing: Bool { (self as? any DictatingSpeech)?.transcribing ?? false }

    /// `stop()` that waits for the last words and returns the whole answer; a recognizer that has
    /// everything at once returns at once.
    func finish() async -> String {
        if let late = self as? any DictatingSpeech { return await late.finish() }
        stop()
        return transcript
    }
}

// MARK: - Model

/// The drill's state and its flow: one student turn at a time from any mode, AI scoring and
/// replies when the gateway is set up, the local rules otherwise.
@MainActor @Observable final class DrillPanelModel {
    struct Message: Identifiable, Equatable {
        enum From: Equatable { case coach, student, result, handoff }
        let id: Int
        let from: From
        let text: String
        var score: Drill.DrillScore? = nil
        /// A result's: this week's practice before the answer was recorded (its line's ring starts there).
        var weekBefore: Int? = nil
    }

    /// While answering: `attempt` 1, or 2 after coaching (`first` is how attempt 1 scored).
    /// `reasked` once a non-answer got the question again; `helped` once they were taught it and are
    /// saying it back; `nudged` once asked for the whole answer after a retry that gave a piece of
    /// it. The app caps it there: at most two scored attempts.
    struct Answering: Equatable {
        var attempt: DrillAI.Attempt = .first
        var reasked = false
        var helped = false
        var nudged = false
        /// How many hints they've had on this go (any caps it at Almost There).
        var hints = 0
        /// They answered while the question's answer was on screen: helped, like being taught.
        var peeked = false
        var first: Drill.DrillScore? = nil
    }

    enum Stage: Equatable {
        case answer(Answering)
        case done(score: Drill.DrillScore, drift: Int)
        /// Switched in place to the question's study session; `current` is the concept being taught.
        case study(current: String?)

        var isStudy: Bool {
            if case .study = self { return true }
            return false
        }

        var isAnswer: Bool {
            if case .answer = self { return true }
            return false
        }

        /// The concept the study session is on, nil outside one.
        var studyCurrent: String? {
            if case .study(let current) = self { return current }
            return nil
        }
    }

    enum Showing: Equatable { case chat, voice }

    /// What the interviewer says next, and whether the drill just finished (results are for
    /// reading, so voice mode steps aside for them).
    struct Next: Equatable {
        var say: String
        var finished = false
    }

    /// The gateway calls, replaceable in tests. Each returns nil when AI isn't available.
    struct AI {
        var attempt: @MainActor (Question, DrillAI.AttemptTurn) async -> DrillAI.AIAttempt?
        var chat: @MainActor (Question, [Drill.DrillScore.Point], [DrillAI.Turn], String) async -> DrillAI.ChatReply?
        var explain: @MainActor (Question, [DrillAI.Turn]) async -> DrillAI.ExplainReply?
        var study: @MainActor (SessionAI.Request) async -> SessionAI.SessionReply?
        /// Whether the Coach answers with its AI ready: the study session's check, run before the
        /// study step starts.
        var reach: @MainActor () async -> Bool

        static func live(_ progress: ProgressStore) -> AI {
            AI(
                attempt: { x, turn in
                    await DrillAI.aiAttempt(x, turn, progress: progress, learner: await Learner.current(progress: progress))
                },
                chat: { x, points, history, text in
                    await DrillAI.aiChat(x, points, history, text, progress: progress, learner: await Learner.current(progress: progress))
                },
                explain: { x, history in
                    await DrillAI.aiExplain(x, history, progress: progress, learner: await Learner.current(progress: progress))
                },
                study: { body in
                    var tailored = body
                    tailored.learner = await Learner.current(progress: progress)
                    return await SessionAI.aiSession(tailored)
                },
                reach: { await SessionModel.answers(CoachAPI.status()) })
        }
    }

    /// The study conversation this drill turned into, saved as one of the session's conversations
    /// (from this drill), drill exchange included, so it can be reopened from the session page.
    /// Messages before `messageStart` belong to an earlier one a reset deleted.
    struct StudyConversation {
        let id: String
        let startedAt: Double
        let allowed: @MainActor () -> Bool
        let messageStart: Int
    }

    /// One study tutor call, kept so Retry response can send it again: the opening (no text) or a
    /// student turn, with the conversation as it stood.
    struct StudyTurn {
        let text: String
        let current: String?
        let start: Int
        let snapshot: [Message]
        let allowed: @MainActor () -> Bool
        var opening: Bool { text.isEmpty }
    }

    nonisolated static let PAUSE: Duration = .milliseconds(2500)

    let base: Question
    let startMode: DrillMode
    let lesson: Lesson?
    let speech: any ConversationSpeech
    let voice: any ConversationSpeaker

    /// The wording asked this time (the main one or a variant). Everything sees the question as
    /// asked, so scoring and replies follow the interviewer's actual words.
    private(set) var asked: String
    private(set) var messages: [Message] = []
    private(set) var stage: Stage = .answer(Answering())
    private(set) var showing: Showing
    private(set) var phase: VoicePhase = .thinking
    private(set) var voiceMuted = false
    /// A drill that opens talking has no focused control left: the orb takes focus, once.
    private(set) var focusOrb: Bool
    private(set) var dictating = false
    private(set) var busy = false
    /// The question's answer is on screen beside the drill (the docked panel on iPad and Mac): an
    /// answer sent now counts as helped. The host keeps it current.
    var answerShown = false
    private(set) var studyConvo: StudyConversation?
    private(set) var studyCovered: [String] = []
    /// The Coach didn't answer when the student asked to study: the step shows the Coach's
    /// not-connected state, and nothing was started or saved (owner decision 28).
    private(set) var studyUnavailable = false
    /// The study tutor call that failed, which Retry response sends again.
    private var failedStudy: StudyTurn?
    /// A study conversation that isn't saved yet: one the drill just turned into, until the tutor's
    /// opening lands or the student says something (no empty conversation in History or Search).
    @ObservationIgnored private var unsavedStudy: String?

    @ObservationIgnored private var voiceLive: Bool
    @ObservationIgnored private var playback = 0
    @ObservationIgnored private var nextId = 0
    @ObservationIgnored private var began = false
    @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]
    /// Bumped by every dictation start, stop, cancel and send, so a Stop still waiting for the last
    /// words does nothing once the dictation was cancelled or ended another way.
    @ObservationIgnored private var dictation = 0
    /// When the recognizer last brought words, for the orb's swell without a mic level.
    @ObservationIgnored private var heardAt = Date.distantPast

    private let catalog: Catalog
    private let progress: ProgressStore
    private let drafts: DraftStore
    private let ai: AI
    private let defaults: UserDefaults
    private let voiceAvailable: Bool

    init(
        question: Question,
        startMode: DrillMode,
        catalog: Catalog,
        progress: ProgressStore,
        drafts: DraftStore,
        speech: any ConversationSpeech = SpeechRecognizer(),
        voice: any ConversationSpeaker = SpeechVoice(),
        ai: AI? = nil,
        defaults: UserDefaults = StoreFiles.defaults,
        voiceAvailable: Bool = DrillMode.voiceAvailable
    ) {
        base = question
        self.startMode = startMode
        self.catalog = catalog
        self.progress = progress
        self.drafts = drafts
        self.speech = speech
        self.voice = voice
        self.ai = ai ?? .live(progress)
        self.defaults = defaults
        self.voiceAvailable = voiceAvailable
        lesson = Sessions.findLesson(question.lesson, in: catalog)?.lesson
        let first = Drill.pickWording(question, progress.drillHistory(question.id)?.asked ?? [])
        asked = first
        showing = startMode == .voice ? .voice : .chat
        voiceLive = startMode == .voice
        focusOrb = startMode == .voice
        nextId = 1
        messages = [Message(id: 1, from: .coach, text: first)]
    }

    /// The question as asked.
    var x: Question {
        var x = base
        x.q = asked
        return x
    }

    /// The unsent answer, per question (`drill:<id>`).
    var draft: String {
        get { drafts["drill:\(base.id)"] }
        set { drafts["drill:\(base.id)"] = newValue }
    }

    /// Dictation writes into the message box as the student talks.
    var shown: String { dictating ? speech.transcript : draft }

    /// The interviewer's latest line, asked out loud and shown as a caption under the orb.
    var lastLine: String? { messages.last(where: { $0.from == .coach || $0.from == .handoff })?.text }

    /// The mic is off when muted, or closed on the student's turn (nothing heard, a mic error, an
    /// audio interruption); the toggle shows that, and pressing it then opens the mic.
    var micOff: Bool { voiceMuted || (!speech.listening && (phase == .listening || phase == .missed)) }

    /// The student is being heard: the orb swells with their voice.
    var hearing: Bool { showing == .voice && phase == .listening && !voiceMuted }

    /// A pause of a couple of seconds ends the student's turn, as it would in conversation. Only
    /// while the mic is really open: after an interruption the words wait for the student.
    var pauseEndsTurn: Bool { hearing && speech.listening && !speech.transcript.isEmpty }

    var results: Int { messages.count(where: { $0.from == .result }) }

    /// How a result's answer was built: the AI's delivery verdict and note on that reply.
    func delivery(for id: Int) -> (result: Drill.Delivery, note: String)? {
        messages.first(where: { $0.id == id })?.score?.delivery.map { ($0.result, $0.note) }
    }

    /// The latest result's haptic: success for Nailed It, a warning for Shaky.
    var resultFeedback: SensoryFeedback? {
        guard let m = messages.last(where: { $0.from == .result }), let score = m.score else { return nil }
        switch DrillResultCard.band(score, delivery: delivery(for: m.id)?.result) {
        case .nailed: return .success
        case .shaky: return .warning
        default: return nil
        }
    }

    /// The last study tutor call failed, and no reset or deletion has dropped it since.
    var studyFailed: Bool { failedStudy?.allowed() == true }

    // MARK: Turns

    private func add(_ from: Message.From, _ text: String, score: Drill.DrillScore? = nil, weekBefore: Int? = nil) {
        // Whatever comes next, a failed or unreachable study step is behind it.
        failedStudy = nil
        studyUnavailable = false
        nextId += 1
        messages.append(Message(id: nextId, from: from, text: text, score: score, weekBefore: weekBefore))
        persistStudy()
    }

    private func move(to stage: Stage) {
        self.stage = stage
        persistStudy()
    }

    /// The conversation so far as plain turns, for the AI's context.
    private func history(_ messages: [Message], from start: Int) -> [DrillAI.Turn] {
        messages.dropFirst(start).map { Progress.Message(from: $0.from == .student ? .student : .coach, text: $0.text) }
    }

    /// Work that outlives the tap that started it, cancelled when the drill goes away.
    @discardableResult
    func run(_ work: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let id = UUID()
        let task = Task { @MainActor [weak self] in
            await work()
            self?.tasks[id] = nil
        }
        tasks[id] = task
        return task
    }

    /// One student turn, from any mode. AI scores and replies when it's set up; otherwise the local
    /// rules do. nil when a reset (or deleting the question or its conversation) made it stale, or
    /// when the study tutor's reply failed (the chat then offers Retry response).
    func respond(_ text: String) async -> Next? {
        let stage = self.stage
        let before = messages
        let x = self.x
        let renewed = studyConvo.map { !$0.allowed() } ?? false
        let convo = renewed ? startStudyConversation(messages.count) : studyConvo
        let questionAllowed = progress.progressWriteGuard(base.id)
        let allowed: @MainActor () -> Bool = { questionAllowed() && (convo?.allowed() ?? true) && !Task.isCancelled }
        guard allowed() else { return nil }
        if renewed, stage.isStudy { move(to: .study(current: nil)) }
        // A line said to the tutor is saved, whatever the tutor does with it.
        if stage.isStudy { unsavedStudy = nil }
        add(.student, text)
        busy = true
        defer { busy = false }
        let start = convo?.messageStart ?? 0
        switch stage {
        case .answer(let s):
            // "hint", typed or said, is asking for one, not an answer.
            if Drill.wantsHint(text) { return hint() }
            return await answer(text, s, x: x, before: before, start: start, allowed: allowed)
        case .done(let score, let drift):
            return await followUp(text, score: score, drift: drift, x: x, before: before, start: start, allowed: allowed)
        case .study(let current):
            return await sendStudy(
                StudyTurn(text: text, current: renewed ? nil : current, start: start, snapshot: before, allowed: allowed))
        }
    }

    private func answer(
        _ text: String, _ s: Answering, x: Question, before: [Message], start: Int, allowed: @MainActor () -> Bool
    ) async -> Next? {
        let isFinal = s.attempt == .second || s.helped
        let peeked = s.peeked || answerShown
        let ai = await self.ai.attempt(
            x,
            DrillAI.AttemptTurn(
                attempt: s.attempt, final: isFinal, helped: s.helped, nudged: s.nudged,
                history: history(before, from: start), answer: text))
        guard allowed() else { return nil }
        let fromAI = ai.flatMap {
            Drill.scoreFromAI(
                x, results: $0.results, notes: $0.notes, fellIntoTrap: $0.fell_into_trap,
                takeaway: $0.takeaway, missed: $0.missed, delivery: $0.delivery, deliveryNote: $0.delivery_note)
        }
        var score = fromAI ?? Drill.scoreAnswer(x, text)
        let quality: DrillAI.AttemptQuality
        if fromAI != nil, let ai {
            quality = ai.quality
        } else {
            quality = Self.quality(Drill.qualityOf(score, text))
        }
        // The AI's own words, when it scored this answer (the web's `fromAI && ai.reply`).
        let said: String? = fromAI == nil ? nil : ai.flatMap { $0.reply.isEmpty ? nil : $0.reply }

        // Not an answer: ask again (in another wording when there is one), once. Still nothing:
        // teach it briefly and have them say it back. Neither counts as an attempt.
        if quality == .nonAnswer && !s.helped {
            var next = s
            if !s.reasked {
                let wording = Drill.pickWording(base, progress.drillHistory(base.id)?.asked ?? [], asked)
                asked = wording
                let line = "\(said ?? "No problem, let’s try that again.") \(wording)"
                add(.coach, line)
                next.reasked = true
                move(to: .answer(next))
                return Next(say: line)
            }
            let explained = await self.ai.explain(x, history(before, from: start))?.explanation
            let taught = explained.flatMap { $0.isEmpty ? nil : $0 } ?? Drill.explainFromKeyPoints(x)
            guard allowed() else { return nil }
            let sayBack = "\(taught) Now give me the answer in your own words."
            add(.coach, sayBack)
            next.helped = true
            move(to: .answer(next))
            return Next(say: sayBack)
        }

        // A retry that only adds the missing piece isn't the whole answer. What gets scored is one
        // complete answer, so ask for it once more; the answer after that is scored as is.
        if quality == .fragment && !s.nudged {
            let line = said ?? Drill.WHOLE_ANSWER
            add(.coach, line)
            var next = s
            next.nudged = true
            move(to: .answer(next))
            return Next(say: line)
        }

        // Short of strong on the first try: one piece of coaching, then one more full attempt.
        if !isFinal && quality != .strong {
            let coaching = said ?? Drill.RETRY_COACHING
            add(.coach, coaching)
            move(to: .answer(Answering(attempt: .second, reasked: s.reasked, hints: s.hints, peeked: peeked, first: score)))
            return Next(say: coaching)
        }

        if let first = s.first { score.first = Drill.outOf10(first.points.map(\.result), false, first.delivery?.result) }
        // Taught it, or answered with the answer on screen: helped. A hint: Almost There at best.
        if s.helped || peeked {
            score = Drill.markHelped(score)
        } else if s.hints > 0 {
            score = Drill.markHinted(score)
        }
        let weekBefore = Activity.practiceThisWeek(progress.state)
        progress.recordDrill(
            x.id,
            Progress.DrillResult(
                verdict: score.verdict, points: score.points.map(\.result), helped: score.helped,
                hinted: score.hinted, takeaway: score.takeaway, delivery: score.delivery?.result),
            wording: asked)
        let close = said ?? (s.helped || peeked ? "Good, that’s the answer in your own words." : "Here’s how you did.")
        add(.result, close, score: score, weekBefore: weekBefore)
        move(to: .done(score: score, drift: 0))
        return Next(say: close, finished: true)
    }

    private func followUp(
        _ text: String, score: Drill.DrillScore, drift: Int, x: Question, before: [Message], start: Int,
        allowed: @MainActor () -> Bool
    ) async -> Next? {
        let ai = await self.ai.chat(x, score.points, history(before, from: start), text)
        guard allowed() else { return nil }
        if ai?.wants_retry ?? Drill.wantsRetry(text) {
            let again = "Sure. From the top: \(x.q)"
            add(.coach, again)
            move(to: .answer(Answering()))
            return Next(say: again)
        }
        // Off topic once: a nudge back (the AI's own reply). Off topic again: the handoff.
        let turn: Drill.CoachTurn
        if let ai {
            turn = ai.off_topic && drift >= 1
                ? Drill.coachTurn(x, score, "", 1)
                : Drill.CoachTurn(kind: ai.off_topic ? .redirect : .explain, text: ai.reply)
        } else {
            turn = Drill.coachTurn(x, score, text, drift)
        }
        add(turn.kind == .handoff ? .handoff : .coach, turn.text)
        move(to: .done(score: score, drift: turn.kind == .explain ? drift : drift + 1))
        return Next(say: turn.text)
    }

    /// The rule-based reading as the AI's kinds of answer.
    private static func quality(_ q: Drill.Quality) -> DrillAI.AttemptQuality {
        switch q {
        case .strong: .strong
        case .partial: .partial
        case .wrong: .wrong
        case .nonAnswer: .nonAnswer
        }
    }

    // MARK: Study session, in place

    /// The same tutor as the session page (server/session.ts), tracking concepts and saving
    /// progress, opening knowing this drill and the student's record on the session's concepts.
    private func studyTurn(
        _ text: String, current: String?, allowed: @MainActor () -> Bool, start: Int, snapshot: [Message]
    ) async -> SessionAI.SessionReply? {
        guard let lesson else { return nil }
        let syllabus = Syllabus.syllabusFor(lesson.id, in: catalog)
        guard !syllabus.isEmpty else { return nil }
        let last = snapshot.dropFirst(start).last(where: { $0.from == .result })?.score
        let reply = await ai.study(
            SessionAI.Request(
                lesson: SessionAI.Lesson(title: lesson.title, intro: lesson.intro),
                syllabus: syllabus,
                status: (progress.state.sessions[lesson.id] ?? [:]).mapValues(\.status),
                current: current,
                focus: nil,
                record: Focus.conceptRecords(syllabus.map(\.id), progress.state.drills, in: catalog),
                fromDrill: last.map {
                    SessionAI.FromDrill(
                        number: base.number, q: x.q,
                        score: Double(Drill.outOf10($0.points.map(\.result), $0.helped ?? false, $0.delivery?.result, $0.hinted ?? false)),
                        takeaway: $0.takeaway ?? "")
                },
                inline: true,
                history: history(snapshot, from: start),
                text: text))
        guard let reply, allowed() else { return nil }
        for u in reply.updates { progress.recordSessionConcept(lesson.id, u.concept, u.status) }
        let marked = reply.updates.map(\.concept)
        if !marked.isEmpty {
            let covered = studyCovered
            studyCovered = covered + marked.filter { !covered.contains($0) }
            persistStudy()
        }
        return reply
    }

    /// A new study conversation from `messageStart`, saved at once unless `unsaved` (the drill
    /// turning into one, saved once the tutor's opening lands).
    private func startStudyConversation(_ messageStart: Int, unsaved: Bool = false) -> StudyConversation {
        let convo = Progress.newConversation()
        let questionAllowed = progress.progressWriteGuard(base.id)
        let conversationAllowed = progress.progressWriteGuard(convo.id)
        let next = StudyConversation(
            id: convo.id, startedAt: convo.startedAt,
            allowed: { questionAllowed() && conversationAllowed() }, messageStart: messageStart)
        let previous = studyConvo?.messageStart
        studyConvo = next
        unsavedStudy = unsaved ? next.id : nil
        if messageStart != previous {
            studyCovered = []
        }
        persistStudy()
        return next
    }

    /// Saves the study conversation as it stands (the web's effect on its parts).
    private func persistStudy() {
        guard let convo = studyConvo, convo.id != unsavedStudy, let lesson, convo.allowed() else { return }
        progress.saveConversation(
            Progress.Conversation(
                id: convo.id, lessonId: lesson.id, startedAt: convo.startedAt, updatedAt: convo.startedAt,
                origin: .drill(number: base.number),
                // Earlier messages remain visible after a reset, but belong to the deleted conversation.
                messages: history(messages, from: convo.messageStart),
                current: stage.studyCurrent, covered: studyCovered))
    }

    /// "Study the concepts", the handoff's button and Reconnect: once the Coach answers, the drill
    /// switches to the question's study session right here, the conversation so far staying above.
    /// When it doesn't, the step shows the Coach's not-connected state and nothing is started or
    /// saved (owner decision 28); the drill itself goes on with its own rules. Once it's a study
    /// session, the result card's button again starts nothing (no second conversation).
    @discardableResult
    func becomeStudy() -> Task<Void, Never>? {
        guard lesson != nil, !busy, !stage.isStudy else { return nil }
        studyUnavailable = false
        busy = true
        return run { [self] in
            let answers = await ai.reach()
            // Cancelled by Try again or leaving: nothing starts.
            guard !Task.isCancelled else {
                busy = false
                return
            }
            guard answers else {
                studyUnavailable = true
                busy = false
                return
            }
            let start = (studyConvo.map { !$0.allowed() } ?? false) ? messages.count : (studyConvo?.messageStart ?? 0)
            let convo = startStudyConversation(start, unsaved: true)
            move(to: .study(current: nil))
            let next = await sendStudy(
                StudyTurn(
                    text: "", current: nil, start: convo.messageStart, snapshot: messages,
                    allowed: { convo.allowed() && !Task.isCancelled }))
            busy = false
            if let next, showing == .voice { ask(next.say) }
        }
    }

    /// Retry response: sends the failed study tutor call again.
    @discardableResult
    func retryStudy() -> Task<Void, Never>? {
        guard let turn = failedStudy, turn.allowed(), !busy else { return nil }
        failedStudy = nil
        busy = true
        return run { [self] in
            let next = await sendStudy(turn)
            busy = false
            if let next, showing == .voice { ask(next.say) }
        }
    }

    /// One study tutor call and its reply in the chat; nil when it's stale or failed. A failed call
    /// is kept for Retry response, which lives in the chat, so voice mode steps aside for it.
    private func sendStudy(_ turn: StudyTurn) async -> Next? {
        guard let lesson else { return nil }
        let reply = await studyTurn(
            turn.text, current: turn.current, allowed: turn.allowed, start: turn.start, snapshot: turn.snapshot)
        guard turn.allowed() else { return nil }
        guard let reply, !reply.reply.isEmpty else {
            failedStudy = turn
            if voiceLive {
                playback += 1
                voiceLive = false
                speech.abort()
                speech.transcript = ""
                showing = .chat
                focusOrb = false
            }
            return nil
        }
        // The tutor answered: the conversation is saved from here on.
        unsavedStudy = nil
        // The opening says first that this is one of the real study sessions, also under Study
        // Sessions, started here; the tutor picks up from there.
        let say = turn.opening
            ? "OK, this question is covered in our \(lesson.title) study session. You can always find it under Study Sessions, but we'll start it right here. \(reply.reply)"
            : reply.reply
        add(.coach, say)
        move(to: .study(current: reply.current))
        return Next(say: say)
    }

    // MARK: Voice mode. Mute turns off only the mic: the interviewer still speaks.

    private func ask(_ text: String) {
        guard voiceLive else { return }
        playback += 1
        let turn = playback
        speech.abort()
        phase = .speaking
        voice.say(text) { [weak self] in
            guard let self, turn == self.playback, self.voiceLive else { return }
            self.phase = .listening
            if !self.voiceMuted { self.speech.start(from: "") }
        }
    }

    /// The student's turn ends (a pause, a tap on the orb, or a typed message sent from the
    /// composer) and goes straight to the interviewer; the chat shows it afterward.
    func endTurn(_ typed: String = "") async {
        guard voiceLive, !busy, phase != .thinking, !(voiceMuted && typed.isEmpty) else { return }
        // A typed answer can arrive while the interviewer is still talking: cut the line off, so
        // its end doesn't open the mic while the interviewer is thinking.
        playback += 1
        voice.hush()
        phase = .thinking
        // The last words are transcribed first, so none are lost.
        let said = [Utils.trim(await speech.finish()), typed].filter { !$0.isEmpty }.joined(separator: " ")
        guard voiceLive else { return }
        if said.isEmpty {
            phase = .missed
            return
        }
        if !typed.isEmpty { draft = "" }
        guard let next = await respond(said), voiceLive else { return }
        speech.transcript = ""
        if next.finished {
            voice.say(next.say, onEnd: nil)
            voiceLive = false
            showing = .chat
        } else {
            ask(next.say)
        }
    }

    func finishTurn() { run { [self] in await endTurn() } }

    // MARK: Hints

    /// The next hint, built from the question's own content (`Drill.hintsFor`), then that there are
    /// none left. Any hint caps this go at Almost There. Only while answering.
    @discardableResult
    private func hint() -> Next {
        guard case .answer(var s) = stage else { return Next(say: "") }
        let hints = Drill.hintsFor(base)
        let line = s.hints < hints.count ? hints[s.hints] : Drill.NO_MORE_HINTS
        add(.coach, line)
        if s.hints < hints.count {
            s.hints += 1
            move(to: .answer(s))
        }
        return Next(say: line)
    }

    /// Get a hint: the interviewer gives it (out loud when talking) and listens again.
    func hintNow() {
        guard !busy, stage.isAnswer else { return }
        let next = hint()
        if showing == .voice { ask(next.say) }
    }

    /// The composer's Send while talking: the typed words end the turn.
    func sendInVoice() {
        let typed = Utils.trim(draft)
        run { [self] in await endTurn(typed) }
    }

    func toggleMute() {
        voiceMuted = !micOff
        if voiceMuted {
            speech.stop()
        } else if !busy && !voice.speaking {
            phase = .listening
            speech.start(from: speech.transcript)
        }
    }

    func enterVoice() {
        voiceLive = true
        voiceMuted = false
        DrillMode.saveDrillMode(.voice, defaults)
        if dictating { draft = speech.transcript }
        dictation += 1
        speech.abort()
        speech.transcript = ""
        dictating = false
        showing = .voice
        ask(lastLine ?? x.q)
    }

    /// Words said and not yet sent go to the message box.
    private func keepSpoken() {
        let spoken = Utils.trim(speech.transcript)
        if !spoken.isEmpty { draft = [Utils.trim(draft), spoken].filter { !$0.isEmpty }.joined(separator: " ") }
    }

    /// End voice: the words go to the message box, which the view then focuses.
    func leaveVoice() {
        playback += 1
        voiceLive = false
        DrillMode.saveDrillMode(.chat, defaults)
        keepSpoken()
        speech.abort()
        voice.hush()
        showing = .chat
        focusOrb = false
    }

    /// Starting the question over (Try again, another wording). If they'd been talking, it goes
    /// back to voice mode and asks out loud; otherwise it stays in the chat.
    private func restart(with line: String) {
        add(.coach, line)
        move(to: .answer(Answering()))
        if DrillMode.loadDrillMode(defaults, voiceAvailable: voiceAvailable) == .voice && voiceAvailable {
            voiceLive = true
            showing = .voice
            ask(line)
        }
    }

    /// Try again: asked in one of the question's other wordings, when it has them (D-30). Once per
    /// result: tapped again with the question already asked, it does nothing (the web re-asks;
    /// web-fixes.md). Work still on its way (a follow-up's reply, a study session starting) ends,
    /// so it can't move the restarted drill on.
    func retry() {
        guard !stage.isAnswer else { return }
        for task in tasks.values { task.cancel() }
        let next = Drill.pickWording(base, progress.drillHistory(base.id)?.asked ?? [], asked)
        asked = next
        restart(with: "Sure. From the top: \(next)")
    }

    /// The orb's swell: the mic's level, or a little while words are arriving without one.
    func level(at date: Date) -> Double {
        if let rms = speech.level() { return rms.squareRoot() }
        return date.timeIntervalSince(heardAt) < 0.35 ? 1 : 0
    }

    // MARK: Chat

    /// Copies the recognizer's words into the draft while dictating; an error ends dictation.
    func rememberDictation() {
        guard dictating else { return }
        draft = speech.transcript
        if speech.error != nil { dictating = false }
    }

    func heard() {
        if !speech.transcript.isEmpty { heardAt = .now }
    }

    /// The recorder's Stop (or the mic, to start). Through the gateway the last words are still being
    /// transcribed after Stop: `finish()` waits for them (the composer shows "Transcribing…"), and
    /// they land in the message box, none lost.
    func toggleDictate() {
        guard dictating else {
            dictation += 1
            dictating = true
            speech.start(from: draft)
            return
        }
        guard !speech.transcribing else { return }
        dictation += 1
        let turn = dictation
        run { [self] in
            let text = await speech.finish()
            // Cancelled meanwhile: the words went with it.
            guard turn == dictation else { return }
            draft = text
            dictating = false
        }
    }

    /// The recorder's Cancel: the words, even those still on their way, go. The composer then puts
    /// the draft back exactly as it was.
    func cancelDictate() {
        dictation += 1
        speech.abort()
        dictating = false
    }

    @discardableResult
    func send() -> Task<Void, Never>? {
        if dictating {
            // Sent mid-dictation: the last words are transcribed first, then the whole answer goes.
            guard !speech.transcribing else { return nil }
            dictation += 1
            return run { [self] in
                let text = Utils.trim(await speech.finish())
                dictating = false
                guard !text.isEmpty, !busy else { return }
                draft = ""
                speech.transcript = ""
                _ = await respond(text)
            }
        }
        let text = Utils.trim(draft)
        guard !text.isEmpty, !busy else { return nil }
        draft = ""
        speech.transcript = ""
        return run { [self] in _ = await respond(text) }
    }

    func setDraft(_ text: String) { draft = text }

    // MARK: Lifetime

    /// Start the way the student last answered: talking, or in the chat. Once per drill.
    func begin() {
        guard !began else { return }
        began = true
        if startMode == .voice { ask(x.q) }
    }

    /// Leaving: what was said goes to the draft, the mic and the voice stop, work in flight ends.
    func end() {
        playback += 1
        if voiceLive { keepSpoken() }
        voiceLive = false
        dictation += 1
        speech.abort()
        voice.hush()
        dictating = false
        if showing == .voice {
            showing = .chat
            focusOrb = false
        }
        for task in tasks.values { task.cancel() }
        tasks = [:]
        busy = false
    }

    /// Before Open in AI Coach hands the question over.
    func quiet() {
        speech.abort()
        voice.hush()
    }
}

// MARK: - Screen

/// The drill for `model`, which the host makes for each question and ends when the drill closes or
/// the page goes.
struct DrillPanel: View {
    let model: DrillPanelModel
    let onClose: () -> Void
    /// Takes this question to the AI Coach for an open conversation about it (the header's link).
    var onOpenInCoach: (() -> Void)? = nil
    var onNext: (() -> Void)? = nil
    /// Moves the drill to another question, picked from the bank (the + menu).
    var onSwitchQuestion: ((Question) -> Void)? = nil
    /// Each change moves focus into the message box (Q-66: Ask Coach while the drill is open).
    var focusComposer: Int = 0

    @State private var picking = false
    @State private var column: CGFloat = 0
    @State private var viewport: CGFloat = 0
    @State private var bottomSafeArea: CGFloat = 0
    @FocusState private var field: Bool
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Heard: Equatable {
        var transcript: String
        var error: String?
        var dictating: Bool
    }

    private struct PauseKey: Equatable {
        var on: Bool
        var transcript: String
    }

    var body: some View {
        panel
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomSafeArea = $0 }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(model.stage.isStudy ? "Study session" : "Drill")
            .task {
                model.begin()
                // Only take keyboard focus when nothing else has it; an iPhone keeps its keyboard down.
                if model.startMode == .chat && regular { field = true }
            }
            // Ask Coach with the drill already open: focus goes into the message box (Q-66).
            .onChange(of: focusComposer) { field = true }
            .onChange(of: Heard(transcript: model.speech.transcript, error: model.speech.error, dictating: model.dictating)) {
                model.rememberDictation()
            }
            .onChange(of: model.speech.transcript) { model.heard() }
            .task(id: PauseKey(on: model.pauseEndsTurn, transcript: model.speech.transcript)) {
                guard model.pauseEndsTurn else { return }
                try? await Task.sleep(for: DrillPanelModel.PAUSE)
                if !Task.isCancelled { model.finishTurn() }
            }
            // A reply that finished in the chat is read out by its first sentence (voice speaks its
            // own; the student's own lines aren't).
            .onChange(of: model.busy) { was, now in
                guard was, !now, model.showing == .chat, let last = model.messages.last, last.from != .student else { return }
                ReplyAnnouncement.post(last.text)
            }
            // Nailed It is a success, Shaky a warning; Almost There is quiet.
            .sensoryFeedback(trigger: model.results) { _, _ in model.resultFeedback }
            // The picker presents its own sheet and hands the question back after it closes.
            .background {
                if picking {
                    QuestionPicker(
                        lessonId: model.base.lesson,
                        title: "Practice a different question"
                    ) { picked in
                        picking = false
                        if let picked, picked.id != model.base.id {
                            onSwitchQuestion?(picked)
                        } else {
                            field = true
                        }
                    }
                }
            }
    }

    /// Docked (regular width), the web's panel header; in the iPhone cover (compact width, the only
    /// place the host presents it), the system navigation bar.
    @ViewBuilder private var panel: some View {
        #if os(iOS)
        if regular {
            docked
        } else {
            NavigationStack {
                conversation
                    // A firm edge under the bar, so scrolled text never shows behind the title.
                    .scrollEdgeEffectStyle(.hard, for: .top)
                    .background(.page)
                    .navigationTitle("Coach")
                    .navigationSubtitle(model.base.number)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { coverToolbar }
            }
        }
        #else
        docked
        #endif
    }

    private var docked: some View {
        VStack(spacing: 0) {
            DrillHeader(number: model.base.number, onOpenInCoach: openInCoach, onClose: onClose)
            conversation
        }
        .background(.page)
    }

    #if os(iOS)
    /// The cover's bar: the standard Close (Esc on a hardware keyboard), the Coach mark with Coach
    /// over the number, and Open in AI Coach for bank questions.
    @ToolbarContentBuilder private var coverToolbar: some ToolbarContent {
        // The app's quiet close circle, not the system's glass X (the drill keeps Close, not End).
        ToolbarItem(placement: .cancellationAction) {
            CloseCircle(label: "Close Coach", action: onClose)
        }
        .sharedBackgroundVisibility(.hidden)
        // `.title`, not `.principal`: it replaces only the title, so the number stays as the
        // navigation subtitle under it.
        ToolbarItem(placement: .title) {
            Label {
                Text("Coach").font(.inter(.semibold, size: 15, relativeTo: .headline)).foregroundStyle(.inkStrong)
            } icon: {
                CoachMark(size: 22).foregroundStyle(.brand)
            }
            .labelStyle(.titleAndIcon)
            .accessibilityAddTraits(.isHeader)
        }
        .sharedBackgroundVisibility(.hidden)
        if let openInCoach {
            ToolbarItem(placement: .primaryAction) {
                Button(action: openInCoach) { Label("Open in Coach", icon: "lucide.arrow-up-right") }
                    .labelStyle(.iconOnly)
                    .tint(.brand)
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }
    #endif

    /// Open in AI Coach: the mic and the voice stop first, then the question goes to the Coach.
    private var openInCoach: (() -> Void)? {
        guard let onOpenInCoach else { return nil }
        let model = self.model
        return {
            model.quiet()
            onOpenInCoach()
        }
    }

    // MARK: Conversation

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if model.showing == .voice {
                    voiceStage.frame(maxWidth: .infinity, minHeight: viewport, alignment: .bottom)
                } else {
                    chat
                }
            }
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .scrollDismissesKeyboard(.interactively)
            // The room the orb's stage fills: the visible height, less the composer's inset.
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.visibleHeight
            } action: { _, height in
                viewport = height
            }
            // A bar, not an inset: it rides above the keyboard the same way, and the conversation
            // gets the system's scroll-edge effect under it.
            .safeAreaBar(edge: .bottom, spacing: 0) { composer }
            // The conversation is part of the page: as it grows, the newest message stays in view
            // above the message box. A result is read from the top, so it scrolls to the score.
            .onChange(of: model.messages.count) {
                guard model.showing == .chat else { return }
                withAnimation(Motion.resolved(Motion.navigation, reduceMotion: reduceMotion)) {
                    if let last = model.messages.last, last.from == .result {
                        proxy.scrollTo(last.id, anchor: .top)
                    } else if model.messages.count > 1 {
                        proxy.scrollTo(End.id, anchor: .bottom)
                    }
                }
            }
            // A failed study reply, or the Coach not connected, shows at the end of the
            // conversation: kept in view, and a failed reply read out, as the reply it stands in
            // for would have been (the not-connected state reads its own heading).
            .onChange(of: model.studyFailed || model.studyUnavailable) { _, shown in
                guard shown else { return }
                if model.studyFailed { FailedReplyRow.announce(failure: Sessions.TUTOR_OFFLINE) }
                withAnimation(Motion.resolved(Motion.navigation, reduceMotion: reduceMotion)) {
                    proxy.scrollTo(End.id, anchor: .bottom)
                }
            }
        }
    }

    private enum End { static let id = "drill-end" }

    /// Voice mode: the orb, the interviewer's line as a caption, one short status line.
    private var voiceStage: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !model.hearing)) { timeline in
            VoiceView(
                autoFocus: model.focusOrb,
                line: model.lastLine,
                phase: model.phase,
                level: model.level(at: timeline.date),
                onDone: { model.finishTurn() },
                muted: model.voiceMuted,
                error: model.speech.error)
        }
    }

    private var chat: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(model.messages) { message in
                row(message)
            }
            if model.studyFailed {
                FailedReplyRow(failure: Sessions.TUTOR_OFFLINE) { _ = model.retryStudy() }
            }
            if model.studyUnavailable {
                CoachNotConnected(held: nil) { _ = model.becomeStudy() }
                    .padding(.vertical, 24)
            }
            if model.busy {
                Typing(label: "Coach is thinking")
            }
            // Kept in view as the conversation grows.
            Color.clear.frame(height: 0).id(End.id)
        }
        // Messages fade in as they arrive; opening the chat (or coming back from voice) shows the
        // conversation as it stands, since the whole list appears at once then.
        .motion(Motion.reveal, value: model.messages.count)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { column = $0 }
        .padding(.horizontal, Space.gutter)
        // iPhone: room under the bar before the question (the prototype's Drill).
        .padding(.top, regular ? 24 : 40)
        .padding(.bottom, 16)
        .frame(maxWidth: 768)
        .frame(maxWidth: .infinity)
    }

    /// The student's bubble at most min(68%, 38rem) of the column; 88% on phones (the web's
    /// max-width: 700px rule is the window's width, not the panel's, so a docked iPad panel keeps 68%).
    private var bubbleWidth: CGFloat {
        guard column > 0 else { return .infinity }
        return regular ? min(column * 0.68, 608) : column * 0.88
    }

    @ViewBuilder private func row(_ m: DrillPanelModel.Message) -> some View {
        switch m.from {
        case .coach where !regular && m.id == model.messages.first?.id:
            // iPhone: the question as asked is the page's heading, not one more chat line.
            Text(m.text)
                .textStyle(.title1)
                .lineSpacing(4)
                .foregroundStyle(.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
        case .coach:
            Text(m.text)
                .modifier(ConversationText())
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(Motion.transition(reduceMotion: reduceMotion))
        case .student:
            Text(m.text)
                .modifier(ConversationText(student: true))
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(.row, in: .rect(cornerRadius: 22, style: .continuous))
                .frame(maxWidth: bubbleWidth, alignment: .trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(x: 8)))
        case .result:
            if let score = m.score {
                DrillResultCard(
                    score: score, debrief: m.text, ideal: model.x.a, framework: model.x.framework ?? [],
                    delivery: model.delivery(for: m.id),
                    weekBefore: m.weekBefore,
                    onRetry: { model.retry() },
                    onStudy: model.lesson == nil ? nil : { _ = model.becomeStudy() },
                    onNext: onNext)
                    .id(m.id)
                    .transition(Motion.transition(reduceMotion: reduceMotion))
            }
        case .handoff:
            VStack(alignment: .leading, spacing: 12) {
                Text(m.text)
                    .font(.inter(.regular, size: 15, relativeTo: .body))
                    .lineSpacing(Inter.leading(15, 1.6))
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let lesson = model.lesson, !model.stage.isStudy {
                    Button {
                        _ = model.becomeStudy()
                    } label: {
                        Text("Continue as study session: \(lesson.title)")
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .pillButton(.brand)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(Motion.transition(reduceMotion: reduceMotion))
        }
    }

    // MARK: Composer

    /// Pinned to the bottom of the panel; the same bar in chat and voice. While answering, a hint is
    /// one tap away above it (typing or saying "hint" works too).
    private var composer: some View {
        VStack(alignment: .leading, spacing: 4) {
            if model.stage.isAnswer {
                Button {
                    model.hintNow()
                    if model.showing == .chat { field = true }
                } label: {
                    Label("Get a hint", icon: "lucide.lightbulb")
                        .textStyle(.callout)
                }
                .pillButton(.quiet)
                .disabled(model.busy)
                .transition(.opacity)
            }
            composerField
        }
        .animation(reduceMotion ? nil : Motion.reveal, value: model.stage.isAnswer)
            .padding(.horizontal, Space.gutter)
            .padding(.top, 8)
            // The web's max(20px, the home indicator's inset): the safe area already holds the inset.
            .padding(.bottom, max(0, 20 - bottomSafeArea))
            .frame(maxWidth: 768)
            .frame(maxWidth: .infinity)
    }

    private var composerField: some View {
        AIComposer(
            value: model.shown,
            onChange: { model.setDraft($0) },
            onSend: {
                if model.showing == .voice {
                    model.sendInVoice()
                } else {
                    model.send()
                }
            },
            label: "Message",
            placeholder: model.stage.isAnswer ? "Type your answer…" : "Ask Coach",
            field: $field,
            busy: model.busy,
            dictating: model.dictating,
            transcribing: model.speech.transcribing,
            onCancelDictate: { model.cancelDictate() },
            level: { model.speech.level() },
            onDictate: { model.toggleDictate() },
            onVoice: { model.enterVoice() },
            // Next and closing live on the card and the bar (or header); files have no place in a
            // spoken answer's scoring, so the one action is another question.
            actions: onSwitchQuestion == nil ? [] : [switchQuestion],
            error: model.showing == .chat ? model.speech.error : nil,
            voiceActive: model.showing == .voice,
            voiceMicOff: model.micOff,
            onMuteVoice: { model.toggleMute() },
            onEndVoice: {
                model.leaveVoice()
                // End voice leaves with the voice view: focus goes on to the message box.
                Task { @MainActor in field = true }
            },
            // Composer v2, as the Coach's chat (Figma 14).
            style: .surface)
    }

    private var switchQuestion: ComposerAction {
        var action = ComposerAction.attachQuestion { picking = true }
        action.detail = "Choose a different question"
        return action
    }
}

// MARK: - Header

/// The Coach's panel header (D-03): the Coach mark, Coach, the question's number where there is
/// room, Open in AI Coach (bank questions only) and Close.
private struct DrillHeader: View {
    let number: String
    let onOpenInCoach: (() -> Void)?
    let onClose: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(number: true)
            row(number: false)
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .frame(minHeight: 60)
        .overlay(alignment: .bottom) { Rectangle().fill(.cardBorder).frame(height: 1) }
    }

    private func row(number showsNumber: Bool) -> some View {
        HStack(spacing: 10) {
            CoachMark(size: 22).foregroundStyle(.brand)
            Text("Coach")
                .font(.inter(.semibold, size: 15, relativeTo: .headline))
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
                .fixedSize()
            if showsNumber {
                Text(number)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.muted)
                    .fixedSize()
            }
            Spacer(minLength: 0)
            if let onOpenInCoach {
                Button(action: onOpenInCoach) {
                    // ArrowUpRight alone, 18 px at a 2 stroke; its words are the tooltip and name.
                    MetaSymbol("lucide.arrow-up-right", size: 18, weight: .semibold)
                        .foregroundStyle(.brand)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Open in Coach")
                .help("Open in Coach")
            }
            Button(action: onClose) {
                // The web's X, 18 px at a 2 stroke.
                MetaSymbol("lucide.x", size: 18, weight: .semibold)
                    .foregroundStyle(.iconMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Close Coach")
            .help("Close")
        }
    }
}

// MARK: - Result

/// The scored result, written like a chat reply (D-21): the band, the coach's debrief, how the
/// answer was built, what was missed, how a stronger answer sounds, and what to do next. Never a
/// number: Shaky, Almost There or Nailed It.
struct DrillResultCard: View {
    let score: Drill.DrillScore
    let debrief: String
    let ideal: String
    /// The question's answer framework, numbered under "How you built it" when the delivery fell short.
    var framework: [String] = []
    /// How the answer was built (against the framework) and the AI's one line on it; nil when no
    /// verdict was reached, which scores on content alone.
    var delivery: (result: Drill.Delivery, note: String)? = nil
    /// This week's practice before the answer was recorded; nil for a result that wasn't (no week line).
    var weekBefore: Int? = nil
    let onRetry: () -> Void
    let onStudy: (() -> Void)?
    let onNext: (() -> Void)?

    @Environment(\.isRegularWidth) private var regular

    struct Option: Hashable, Sendable {
        var label: String
        /// An `Image(icon:)` name: RotateCcw, BookOpen, ArrowRight on the web.
        var icon: String
    }

    // MARK: Pure rules (pinned by DrillPanelTests)

    /// What was missed: the AI's sentences, or (scored without AI) the key points that fell short.
    nonisolated static func missed(_ score: Drill.DrillScore) -> [String] {
        score.missed ?? score.points.filter { $0.result != .hit }.map(\.point)
    }

    /// The score out of 10 that decides the band (never shown): helped caps it at 4, a delivery
    /// fail at 9.
    nonisolated static func ten(_ score: Drill.DrillScore, delivery: Drill.Delivery? = nil) -> Int {
        Drill.outOf10(score.points.map(\.result), score.helped ?? false, delivery, score.hinted ?? false)
    }

    /// Text-safe band colours (the dot colours are under 4.5:1 as text).
    static func verdictInk(_ band: QuestionMeta.ScoreBand) -> Color {
        switch band {
        case .nailed: .progress
        case .almost: .shaky
        case .shaky: .weak
        case .none: .inkStrong
        }
    }

    nonisolated static func band(_ score: Drill.DrillScore, delivery: Drill.Delivery? = nil) -> QuestionMeta.ScoreBand {
        QuestionMeta.bandOf(Double(ten(score, delivery: delivery)))
    }

    /// The delivery block's title.
    nonisolated static func deliveryTitle(_ delivery: Drill.Delivery) -> String {
        delivery == .pass ? "Well built" : "How you built it"
    }

    /// What to do next, in order; Study and Next only where the drill has them.
    nonisolated static func options(study: Bool, next: Bool) -> [Option] {
        var options = [Option(label: "Try again", icon: "lucide.rotate-ccw")]
        if study { options.append(Option(label: "Study the concepts", icon: "lucide.book-open")) }
        if next { options.append(Option(label: "Next question", icon: "lucide.arrow-right")) }
        return options
    }

    /// Why the band is capped (help, or a hint), behind the bulb beside it; nil when it isn't.
    nonisolated static func capped(_ score: Drill.DrillScore) -> (label: String, rule: String)? {
        if score.helped == true { return ("Needed help", HELPED) }
        if score.hinted == true { return ("Used a hint", HINTED) }
        return nil
    }

    nonisolated static let HELPED = "Since you needed help on this one, it counts as Shaky for now. Drill it again later to raise it."
    nonisolated static let HINTED = "You used a hint, so the best this one can be is Almost There. Drill it again without one to nail it."
    nonisolated static let RULES = "Scored without AI, by each key point’s main terms, so wording matters more."

    @State private var showsCap = false

    var body: some View {
        let ten = Self.ten(score, delivery: delivery?.result)
        let missed = Self.missed(score)
        VStack(alignment: .leading, spacing: regular ? 16 : 14) {
            scoreLine(ten)
            if let weekBefore { DrillWeekLine(before: weekBefore) }
            Text(debrief)
            if let delivery, !delivery.note.isEmpty { deliveryBlock(delivery) }
            if !missed.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("What you missed").textStyle(.title)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(missed.enumerated()), id: \.offset) { _, line in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("•").foregroundStyle(.iconMuted).accessibilityHidden(true)
                                Text(line).fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.leading, 8)
                        }
                    }
                }
            }
            if ten < 10 {
                VStack(alignment: .leading, spacing: 8) {
                    Text("A stronger version would sound like:")
                    AnswerText(text: ideal)
                        .foregroundStyle(.ink)
                }
            }
            // What to do next: equal tiles, each its icon over its name (DrillPanel.tsx:900-915).
            HStack(alignment: .top, spacing: 8) {
                ForEach(Self.options(study: onStudy != nil, next: onNext != nil), id: \.label) { option in
                    Button {
                        act(option.label)
                    } label: {
                        VStack(spacing: 6) {
                            MetaSymbol(option.icon, size: 16, weight: .semibold)
                            Text(option.label)
                                .font(.inter(.medium, size: 13, relativeTo: .footnote))
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(.inkStrong)
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 10)
                        .contentShape(.rect)
                    }
                    .outlineButton(.box, fill: .page)
                }
            }
            if score.by == .rules {
                Text(Self.RULES)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.muted)
            }
        }
        .textStyle(.body)
        .lineSpacing(3)
        .foregroundStyle(.inkStrong)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        // iPhone: the result on its own flat card (the prototype's Drill), set off from the chat.
        .padding(regular ? 0 : Space.gutter)
        .background {
            if !regular { RoundedRectangle(cornerRadius: Corner.card, style: .continuous).fill(.surface) }
        }
        .overlay {
            if !regular { RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(.cardBorder) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Drill result")
    }

    /// Content (the key points, below) and delivery: how the answer was built. On a fail, the
    /// framework's steps in order.
    private func deliveryBlock(_ delivery: (result: Drill.Delivery, note: String)) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Self.deliveryTitle(delivery.result))
                .textStyle(.title)
                .accessibilityAddTraits(.isHeader)
            if !delivery.note.isEmpty { Text(delivery.note).fixedSize(horizontal: false, vertical: true) }
            if delivery.result == .fail && !framework.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(framework.enumerated()), id: \.offset) { i, step in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(i + 1).").foregroundStyle(.muted).textStyle(.calloutMedium)
                            Text(step).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .textStyle(.callout)
                .foregroundStyle(.ink)
                .padding(.top, 4)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Answer framework")
            }
        }
    }

    private func scoreLine(_ ten: Int) -> some View {
        // The verdict at Title 1 in its band's color (Figma 14).
        let band = Self.band(score, delivery: delivery?.result)
        let main = Text(verbatim: QuestionMeta.bandLabel(Double(ten)))
            .font(TextStyle.title1.font)
            .foregroundStyle(Self.verdictInk(band))
        // The web's `ml-2` before First try: an en space.
        let first = score.first.map {
            Text(verbatim: "\u{2002}First try: \(QuestionMeta.bandLabel(Double($0)))").font(TextStyle.callout.font).foregroundStyle(.muted)
        } ?? Text(verbatim: "")
        return Flow(spacing: 8, rowSpacing: 2) {
            Text("\(main)\(first)")
                .accessibilityAddTraits(.isHeader)
            // Help or a hint caps the band: a bulb beside it, the rule behind a tap (a tooltip on
            // the web).
            if let cap = Self.capped(score) {
                Button { showsCap = true } label: {
                    MetaSymbol("lucide.lightbulb", size: 16, weight: .semibold)
                        .foregroundStyle(.iconMuted)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .padding(.vertical, -12)
                .accessibilityLabel(cap.label)
                .accessibilityHint(cap.rule)
                .help(cap.rule)
                .popover(isPresented: $showsCap) {
                    Text(cap.rule)
                        .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                        .foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 280)
                        .padding(14)
                        .presentationCompactAdaptation(.popover)
                }
            }
        }
    }

    private func act(_ label: String) {
        switch label {
        case "Try again": onRetry()
        case "Study the concepts": onStudy?()
        default: onNext?()
        }
    }
}

/// Under the band, what the answer moved: the weekly goal's ring growing from where it stood
/// before, and "13 of 20 this week" (or "Weekly goal reached: 20 of 20"), the count rolling to new
/// numbers. One static line for VoiceOver.
private struct DrillWeekLine: View {
    let before: Int

    @Environment(ProgressStore.self) private var progress
    @Environment(GoalsStore.self) private var goals
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

    var body: some View {
        let goal = goals.goals.weeklyGoal
        let done = Activity.practiceThisWeek(progress.state)
        let reached = done >= goal
        let fill = { (n: Int) in min(1, Double(n) / Double(max(1, goal))) }
        let words = reached ? "Weekly goal reached: \(done) of \(goal)" : "\(done) of \(goal) this week"
        HStack(spacing: Space.tight) {
            WeeklyRing(part: grown ? fill(done) : fill(before), reached: reached, size: 24, lineWidth: 4)
                .animation(reduceMotion ? nil : Motion.morph, value: done)
            Text(verbatim: words)
                .textStyle(.callout)
                .monospacedDigit()
                .foregroundStyle(.muted)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(done)))
                .motion(Motion.control, value: done)
        }
        .onAppear {
            if reduceMotion { grown = true } else { withAnimation(Motion.grow) { grown = true } }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words)
    }
}

// MARK: - Pieces

/// The web's `.wsp-conversation-message`: 16 pt Inter, line height 1.68 (1.6 in the student's
/// bubble), Ink, wrapping anywhere, selectable.
private struct ConversationText: ViewModifier {
    var student = false

    func body(content: Content) -> some View {
        content
            .textStyle(.body)
            .lineSpacing(student ? 3 : 4)
            .foregroundStyle(.ink)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }
}

/// The extra space a CSS line height adds over Inter's own (about 1.21 of the size).
private enum Inter {
    static func leading(_ size: CGFloat, _ lineHeight: CGFloat) -> CGFloat {
        max(0, (lineHeight - 1.21) * size)
    }
}

#Preview("Chat") {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    let progress = ProgressStore(fileURL: nil)
    let drafts = DraftStore(defaults: nil)
    DrillPanel(
        model: DrillPanelModel(
            question: catalog.question(number: "ACC-5")!, startMode: .chat, catalog: catalog,
            progress: progress, drafts: drafts),
        onClose: {}, onOpenInCoach: {}, onNext: {})
        .environment(\.content, catalog)
        .environment(progress)
        .environment(drafts)
        .environment(GoalsStore(defaults: nil))
}
