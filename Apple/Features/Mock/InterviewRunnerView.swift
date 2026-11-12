import SwiftUI

// A mock interview in progress, or its results once it's done (src/components/mock/InterviewRunner.tsx;
// M-33 to M-53). While it runs the screen is just the interviewer and the candidate: no scores,
// hints or answers, and no coaching (M-36). Each answer is scored quietly (AI, or the rules when AI
// isn't there) and saved like a drill, so the Report Card sees it (M-37); the assessment comes at
// the end (M-49, M-50). Advanced, and Adaptive on a hard target, can ask a follow-up; the question
// is then scored on both answers together and only ever goes up (M-38). A Superday breaks between
// rounds, each with a new interviewer (M-46). End finishes early, with no confirm, as on the web
// (M-47). A reset or a restored backup while an answer is being scored wins: nothing of it is saved
// (M-48, `progressWriteGuard`).
//
// Voice is the web's GPT-Live, deferred this round (contract §6): the voice button shows the web's
// own unavailable state ("Voice isn't available right now. You can keep typing."), as the study
// session's does, so the run always stays in the chat. Dictation works (M-42). M-43 isn't built.
//
// What moved and why, on every width: the web's breadcrumb row (back box, "AI Coach / Study /",
// the Mock chip, the setup line truncating, "Round 1 of 4 · 1 of 12" and End) is the system
// navigation bar (`.coachBreadcrumb`; Apple's guidelines: the system back button and edge swipe at
// every depth): Back, with the rest of the stack in its long-press list, the Mock chip and the setup
// line as the title (on iPhone the one topic, else the mix, so it never truncates, with the whole
// line wrapping at the top of the transcript), the counter as its subtitle (the Mac's window subtitle, `navigationSubtitle`),
// and End as the bar's primary action ("End" on iPhone, the web's own ≤430 px label, "End
// interview" wider; VoiceOver hears "End interview"). "AI Coach" is the AI Coach tab or sidebar
// item. Results are the same bar titled "Results". Nothing is dropped.
// iPhone presentation, against the web at 375 px:
// - The transcript keeps the web's order and look (the setup disclosure first, collapsed, on round
//   one; coach lines full width, the student's bubbles at the right, 88% wide), and the composer is
//   pinned below it in the bottom safe-area inset so it rides above the keyboard (the web's sticky
//   `.mock-dock`).
// - The field isn't focused on open: a phone browser doesn't raise the keyboard for the web's
//   programmatic focus either, so the interviewer's question stays visible. After an answer it gets
//   focus back only if it had it.
// - Results scroll as one column, as the web's do below 640 px ("What went well" above "What to work
//   on"); New mock interview sits under the scroll in the system's bottom bar, not after the last
//   question (design a30ca92).
// The 2026-10-29 redesign (Figma 62, 63): End is a text button after Back in the bar's leading slot
// (iPhone; on iPad and Mac it stays at the trailing end as "End interview"), still with no confirm;
// the answer clock is a thin meter above the composer (AnswerClock.swift), the composer is Composer
// v2; the interviewer's lines and the student's bubbles are the chat's Body; the page gutter is
// 20 pt. Results are Display's average over Title 1 headings with Body bullets, and each question
// a row on a grouped Card.
// iPad and Mac follow Laptop L: an 820 pt stage, the summary's two lists side by side.
// Native touches: the system back button with its long-press history; End as a system toolbar
// button; the round counter as the navigation subtitle; on iPhone the tab bar hides while the
// interview runs (a focus screen) and comes back for Results; the composer in the system's
// safe-area bar, with the scroll edge effect in place of a painted fade.

/// One mock interview: the AI Coach destination's `Route.mock(id:)`. `active` is false while the
/// screen is kept but not shown (the web's kept-mounted MockInterviews); `onNew` opens a new setup.
/// The running interview's model comes from the window's `MockRetention`, so Back or the AI Coach
/// tab can't leave a reply on its way to a model the screen no longer shows.
struct InterviewRunnerView: View {
    let id: String
    var active: Bool = true
    let onNew: () -> Void

    @Environment(ProgressStore.self) private var progress
    @Environment(MockRetention.self) private var retention
    @Environment(\.content) private var catalog
    /// The interview ran on this screen, so its results arrive here rather than being reopened.
    @State private var ranHere = false

    init(id: String, active: Bool = true, onNew: @escaping () -> Void) {
        self.id = id
        self.active = active
        self.onNew = onNew
    }

    var body: some View {
        Group {
            content
        }
        .onAppear { retention.show(runner: id) }
        .onChange(of: running, initial: true) { _, now in if now { ranHere = true } }
        // Results arriving is felt once; reopening old results is not.
        .sensoryFeedback(.success, trigger: running) { was, _ in
            InterviewStage.resultsArrived(wasRunning: was, progress.mockById(id))
        }
        // The run is a focus screen, so the tab bar hides; Results keep it.
        #if os(iOS)
        .tabBarHidden(running)
        #endif
    }

    private var running: Bool {
        InterviewStage.running(progress.mockById(id))
    }

    @ViewBuilder private var content: some View {
        if let m = progress.mockById(id), !m.rounds.isEmpty {
            if m.done {
                InterviewResults(m: m, arriving: ranHere, onNew: onNew)
                    .onAppear { retention.finished(m.id) }
            } else {
                RunningInterview(model: runner(m.id), active: active)
                    .id(m.id)
            }
        } else {
            // M-33: the web's plain Muted line, 48 from the top.
            Text("This mock interview isn’t here.")
                .textStyle(.callout)
                .foregroundStyle(.muted)
                .padding(.top, 48)
                .padding(.horizontal, Space.gutter)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(.page)
        }
    }

    /// The retained model, made once per interview (MockRetention).
    private func runner(_ id: String) -> InterviewRunnerModel {
        let progress = self.progress, catalog = self.catalog
        return retention.runner(for: id) { InterviewRunnerModel(id: id, progress: progress, catalog: catalog) }
    }
}

// MARK: - What the screen shows (pure, pinned by InterviewRunnerTests)

/// Where a running interview stands: its shape, the round on now, whether it's between Superday
/// rounds, and the bar's counter.
struct InterviewStage: Equatable, Sendable {
    let setup: Mock.Setup
    let rounds: Int
    let perRound: Int
    /// The round on now (0-based).
    let round: Int
    /// Between Superday rounds: no question out, this round's answers all in, and a round to come.
    let between: Bool
    /// "Round 1 of 4 · 3 of 48", or "3 of 8" for one round.
    let counter: String
    /// The phone's bar title, short enough not to truncate: the one topic picked, else the mix
    /// ("Technical"); the whole setup line sits at the top of the transcript instead.
    let shortTitle: String

    init(_ m: Progress.MockInterview) {
        setup = Mock.Setup(m.setup)
        let shape = Mock.shapeOf(setup)
        rounds = shape.rounds
        perRound = shape.perRound
        round = max(0, m.rounds.count - 1)
        let answered = m.rounds.last?.answers.count ?? 0
        between = m.current == nil && answered >= perRound && round < rounds - 1
        let total = rounds * perRound
        let done = m.rounds.reduce(0) { $0 + $1.answers.count }
        let asking = m.current.map { !$0.followUp } ?? false
        counter = (rounds > 1 ? "Round \(round + 1) of \(rounds) · " : "") + "\(min(done + (asking ? 1 : 0), total)) of \(total)"
        shortTitle = setup.topics.count == 1 ? setup.topics[0] : Mock.MIXES[setup.mix]!.label
    }

    /// Under way: started and not over.
    static func running(_ m: Progress.MockInterview?) -> Bool {
        m.map { !$0.done && !$0.rounds.isEmpty } ?? false
    }

    /// The results just arrived: the interview was running and is now done (not deleted).
    static func resultsArrived(wasRunning: Bool, _ m: Progress.MockInterview?) -> Bool {
        wasRunning && m?.done == true && !(m?.rounds.isEmpty ?? true)
    }

    /// The results card's line: "Average across 8 questions", with each round's average on a Superday.
    static func averageLine(_ m: Progress.MockInterview) -> String {
        let n = m.rounds.reduce(0) { $0 + $1.answers.count }
        let rounds = m.rounds.count > 1
            ? " · " + m.rounds.enumerated()
                .map { i, r in "Round \(i + 1): \(Mock.outOf(Mock.average(r.answers.map(\.score))))" }
                .joined(separator: " · ")
            : ""
        return "Average across \(n) \(n == 1 ? "question" : "questions")\(rounds)"
    }

    /// The results' verdict line for the three kinds that count toward Ready (InterviewRunner.tsx:
    /// 523-533); nil for any other mock.
    static func verdictLine(_ m: Progress.MockInterview, in catalog: Catalog) -> String? {
        guard let kind = Behavioral.mockKindOf(m) else { return nil }
        let r = Behavioral.mockResult(m.role, m, in: catalog)
        if r.passed { return "Passed: this counts as \(Behavioral.MOCK_NAME[kind]!.lowercased()) passed." }
        if r.answers < Behavioral.PASS.min { return "Not passed: too short. A pass needs at least \(Behavioral.PASS.min) answers." }
        if r.shakyAlways > 0 {
            return "Not passed: \(r.shakyAlways) always-asked \(r.shakyAlways == 1 ? "question" : "questions") came back Shaky."
        }
        let need = Int((Behavioral.PASS.share * Double(r.answers)).rounded(.up))
        return "Not passed: \(r.good) of \(r.answers) answers at Almost There or better; a pass needs \(need)."
    }

    /// Where the written assessment would be, when it isn't there (InterviewRunner.tsx:555-559).
    static func missingSummaryLine(answers: Int) -> String {
        answers == 0
            ? "No questions were answered."
            : "The written assessment isn’t here: the AI couldn’t be reached when the interview ended."
    }

    /// A results row's second line: the takeaway, or for a poorly built answer without one the
    /// fallback (InterviewRunner.tsx:586-588).
    static func rowNote(_ a: Progress.MockAnswer) -> String? {
        if !a.takeaway.isEmpty { return a.takeaway }
        return a.delivery == .fail ? "Poorly built: lead with the answer and keep it tight." : nil
    }

    /// Where a results row goes: the question's page (the web's `/questions/<number>`).
    static func questionRoute(_ number: String) -> Route {
        .question(number: number, list: QuestionView())
    }
}

// MARK: - The interview's logic

/// The running interview (the web's `Running` component's logic): sending an answer, moving on,
/// the next Superday round, and ending. Reads and saves the mock through `ProgressStore`.
@MainActor @Observable final class InterviewRunnerModel {
    /// The interviewer (`/api/interview`, InterviewAI); tests pass their own.
    struct AI: Sendable {
        typealias Format = InterviewAI.Format
        /// `long` is the answer running well past its time (the interviewer cuts in); `learner` is the
        /// student model (only the answer and summary turns carry it, as the web's `postTailored`).
        var answer: @Sendable (_ role: String, _ x: Question, _ followUps: Bool, _ last: Bool, _ history: [InterviewAI.Turn], _ answer: String, _ format: Format?, _ long: Bool, _ learner: OrderedJSON?) async -> InterviewAI.AnswerReply?
        var followUp: @Sendable (_ role: String, _ x: Question, _ last: Bool, _ history: [InterviewAI.Turn], _ answer: String, _ format: Format?) async -> InterviewAI.FollowUpReply?
        var summary: @Sendable (_ role: String, _ answers: [InterviewAI.SummaryAnswer], _ format: Format?, _ learner: OrderedJSON?) async -> InterviewAI.SummaryReply?

        static let live = AI(
            answer: { role, x, followUps, last, history, answer, format, long, learner in
                await InterviewAI.aiInterviewAnswer(
                    role, x, followUps: followUps, last: last, history: history, answer: answer,
                    format: format, long: long ? true : nil, learner: learner)
            },
            followUp: { role, x, last, history, answer, format in
                await InterviewAI.aiInterviewFollowUp(role, x, last: last, history: history, answer: answer, format: format)
            },
            summary: { role, answers, format, learner in
                await InterviewAI.aiInterviewSummary(role, answers, format: format, learner: learner)
            }
        )
    }

    static let LAST_CLOSING = "Great, that’s everything I had."
    static let CLOSING = "Okay."

    let id: String
    /// An answer or the assessment is on its way.
    private(set) var busy = false
    /// The screen is showing (the web's `activeRef`): nothing is sent or started while it isn't.
    @ObservationIgnored var active = true
    /// When the student last came back to the screen (milliseconds): the answer clock never counts
    /// earlier. The running screen keeps it current.
    @ObservationIgnored var since = AnswerClock.nowMs
    /// Set at once, before `busy` shows (the web's `busyRef`), so a second send can't slip in.
    /// MockRetention keeps a working model rather than replacing it.
    @ObservationIgnored private(set) var working = false
    private let progress: ProgressStore
    private let catalog: Catalog
    private let ai: AI
    /// Captured when the interview opened: a reset or deleting the mock since stops every save.
    private let interviewValid: @MainActor () -> Bool

    init(id: String, progress: ProgressStore, catalog: Catalog, ai: AI = .live) {
        self.id = id
        self.progress = progress
        self.catalog = catalog
        self.ai = ai
        interviewValid = progress.progressWriteGuard(id)
    }

    var mock: Progress.MockInterview? { progress.mockById(id) }

    private var lists: Mock.Lists {
        Mock.Lists(drills: progress.state.drills, starred: progress.state.starred)
    }

    private func save(_ next: Progress.MockInterview) {
        if interviewValid() { progress.saveMock(next) }
    }

    /// Answers the question on the table. nil when nothing goes (not showing, no words, busy, no
    /// question out); otherwise the caller clears the field, and the task ends once the reply is in.
    @discardableResult
    func send(_ said: String, spokenSeconds: Double? = nil) -> Task<Void, Never>? {
        let text = Utils.trim(said)
        guard active, !text.isEmpty, !working, let m = mock, let current = m.current,
              let x = catalog.question(number: current.number) else { return nil }
        working = true
        return Task { await self.answer(text, m, current, x, spokenSeconds: spokenSeconds) }
    }

    private func answer(_ text: String, _ m: Progress.MockInterview, _ current: Progress.MockInterview.Current, _ x: Question, spokenSeconds: Double? = nil) async {
        let validMock = progress.progressWriteGuard(m.id)
        let validQuestion = progress.progressWriteGuard(x.id)
        let valid: @MainActor () -> Bool = { validMock() && validQuestion() }
        let stage = InterviewStage(m)
        let round = stage.round
        let role = m.role
        var next = m
        let history = next.rounds[round].turns
        next.rounds[round].turns.append(.init(from: .student, text: text))
        save(next)
        busy = true
        defer {
            working = false
            busy = false
        }
        let lastInRound = next.rounds[round].answers.count + (current.followUp ? 0 : 1) >= stage.perRound
        let last = lastInRound && round == stage.rounds - 1
        let must = InterviewAI.count(x)
        let fallback = last ? Self.LAST_CLOSING : Self.CLOSING

        if current.followUp {
            // The follow-up answer counts too: the question is scored on both answers together, and
            // only ever goes up.
            let reply = await ai.followUp(role, x, last, history, text, stage.setup.format)
            guard valid(), let prior = next.rounds[round].answers.indices.last else { return }
            // The first answer's delivery still caps the question.
            let delivery = next.rounds[round].answers[prior].delivery
            if let reply, reply.results.count == must,
               Double(Drill.outOf10(reply.results, false, delivery)) > next.rounds[round].answers[prior].score {
                next.rounds[round].answers[prior].score = Double(Drill.outOf10(reply.results, false, delivery))
                next.rounds[round].answers[prior].takeaway = reply.takeaway
                progress.recordDrill(
                    x.id,
                    Progress.DrillResult(
                        verdict: Drill.verdictOf(reply.results), points: reply.results,
                        takeaway: Self.nonEmpty(reply.takeaway), delivery: delivery),
                    wording: current.asked)
            }
            await advance(next, stage, role, next.rounds[round].answers[prior].score, Self.nonEmpty(reply?.reply) ?? fallback)
            return
        }

        let difficulty = stage.setup.difficulty
        // The interviewer presses with follow-ups at Advanced, and at Adaptive once past the easy
        // questions; the resume walkthrough always gets one.
        let format = stage.setup.format
        let followUps = difficulty == .advanced
            || (difficulty == .adaptive && next.target != Mock.Target.easy.rawValue)
            || format == .resumeStory
        // Ran long: well past the time an answer should take, by the clock when spoken (live voice),
        // by length when typed (about 150 words a minute) (InterviewRunner.tsx:255-259).
        let limit = Mock.answerSeconds(stage.setup)
        let long = spokenSeconds.map { Self.ranLong(spokenFor: $0, seconds: limit) } ?? Self.ranLong(text, seconds: limit)
        let reply = await ai.answer(role, x, followUps, last, history, text, format, long, await Learner.current(progress: progress))
        guard valid() else { return }
        let points = reply.flatMap { $0.results.count == must ? $0.results : nil }
            ?? Drill.scoreAnswer(x, text).points.map(\.result)
        // Nailed It takes a well-built answer here too, as in drills; a reply without a delivery
        // verdict still scores on content.
        let delivery = long ? Drill.Delivery.fail : reply?.delivery
        let score = Double(Drill.outOf10(points, false, delivery))
        // Saved like a drill, so scores, coverage and weak spots update.
        progress.recordDrill(
            x.id,
            Progress.DrillResult(
                verdict: Drill.verdictOf(points), points: points, takeaway: Self.nonEmpty(reply?.takeaway), delivery: delivery),
            wording: current.asked)
        next.rounds[round].answers.append(
            .init(number: x.number, asked: current.asked, score: score, takeaway: reply?.takeaway ?? "", delivery: delivery))
        if let followUp = Self.nonEmpty(reply?.follow_up) {
            next.current = .init(number: current.number, asked: current.asked, followUp: true, at: AnswerClock.nowMs)
            next.rounds[round].turns.append(.init(from: .coach, text: followUp))
            save(next)
            return
        }
        await advance(next, stage, role, score, Self.nonEmpty(reply?.reply) ?? fallback)
    }

    /// Moves on: the next question in this round, a break between rounds, or the end.
    private func advance(_ m: Progress.MockInterview, _ stage: InterviewStage, _ role: String, _ lastScore: Double, _ closing: String) async {
        var next = m
        // A stored target the web's screens can't name stays as stored.
        if let target = Mock.Target(rawValue: next.target) {
            next.target = Mock.nextTarget(stage.setup.difficulty, target, lastScore).rawValue
        }
        next.current = nil
        let r = next.rounds.count - 1
        let q = Mock.nextQuestion(next, role, lists, in: catalog)
        if let q, next.rounds[r].answers.count < stage.perRound {
            next.current = .init(number: q.question.number, asked: q.asked, followUp: false, at: AnswerClock.nowMs)
            next.rounds[r].turns.append(.init(from: .coach, text: "\(closing) \(q.asked)"))
            save(next)
            return
        }
        next.rounds[r].turns.append(.init(from: .coach, text: closing))
        // Web fix: the web checks the question for *this* round here, which is always gone once the
        // round is full, so a Superday ended after round one and its break never showed. The check
        // is whether the next round has a question.
        if r < stage.rounds - 1, Self.nextRoundHasQuestion(next, role, lists, in: catalog) {
            save(next)
            return
        }
        await finish(next, role)
    }

    private static func nextRoundHasQuestion(_ m: Progress.MockInterview, _ role: String, _ lists: Mock.Lists, in catalog: Catalog) -> Bool {
        var probe = m
        probe.rounds.append(.init(turns: [], answers: []))
        return Mock.nextQuestion(probe, role, lists, in: catalog) != nil
    }

    /// Marks it done with the assessment (none when nothing was answered, or AI isn't there).
    private func finish(_ m: Progress.MockInterview, _ role: String) async {
        let valid = progress.progressWriteGuard(m.id)
        var next = m
        next.current = nil
        save(next)
        let answers = next.rounds.flatMap(\.answers)
        var summary: InterviewAI.SummaryReply?
        if !answers.isEmpty {
            summary = await ai.summary(
                role,
                answers.map { InterviewAI.SummaryAnswer(q: $0.asked, score: $0.score, takeaway: $0.takeaway, delivery: $0.delivery) },
                m.setup.format, await Learner.current(progress: progress))
        }
        guard valid(), var saved = progress.mockById(next.id) else { return }
        saved.done = true
        saved.summary = summary
        save(saved)
    }

    /// The next round of a Superday: a new interviewer, a fresh conversation.
    func startRound() {
        guard active, !working, let m = mock else { return }
        var next = m
        next.rounds.append(.init(turns: [], answers: []))
        let q = Mock.nextQuestion(next, m.role, lists, in: catalog)
        let opening = Mock.roundOpening(next, next.rounds.count - 1)
        next.rounds[next.rounds.count - 1].turns.append(.init(from: .coach, text: q.map { "\(opening) \($0.asked)" } ?? opening))
        if let q { next.current = .init(number: q.question.number, asked: q.asked, followUp: false, at: AnswerClock.nowMs) }
        save(next)
    }

    /// Ends the interview now (End, or "End here and see results"); the task ends once it's assessed.
    @discardableResult
    func end() -> Task<Void, Never>? {
        guard active, !working, let m = mock else { return nil }
        working = true
        busy = true
        return Task {
            await self.finish(m, m.role)
            self.working = false
            self.busy = false
        }
    }

    /// A typed answer past `limit / 60 × 150 × 1.4` words (InterviewRunner.tsx:259).
    static func ranLong(_ text: String, seconds limit: Int) -> Bool {
        Double(text.split(whereSeparator: \.isWhitespace).count) > Double(limit) / 60 * 150 * 1.4
    }

    /// A spoken answer past 1.5 × the limit, by the clock (InterviewRunner.tsx:259).
    static func ranLong(spokenFor elapsed: Double, seconds limit: Int) -> Bool {
        elapsed > Double(limit) * 1.5
    }

    /// One spoken (or typed-while-talking) answer for live voice (InterviewRunner.tsx:101-108): the
    /// same turn as a typed one, timed by the clock since `askedAt` (milliseconds), then what the
    /// interviewer said after it, for voice to speak. Throws when nothing was sent.
    func voiceTurn(_ said: String) async throws -> String {
        try await LiveVoice.wait(seconds: 120) { !working }
        let askedAt = AnswerClock.askedAt(current: mock?.current?.at, since: since)
        let seconds = (AnswerClock.nowMs - askedAt) / 1000
        guard let work = send(said, spokenSeconds: seconds) else { throw CancellationError() }
        await work.value
        let turns = mock?.rounds.last?.turns ?? []
        let answer = turns.lastIndex { $0.from == .student } ?? -1
        let reply = turns[(answer + 1)...].map(\.text).joined(separator: " ")
        guard !reply.isEmpty else { throw CancellationError() }
        return reply
    }

    /// JavaScript's `text || fallback`: an empty reply counts as none.
    private static func nonEmpty(_ s: String?) -> String? {
        guard let s, !s.isEmpty else { return nil }
        return s
    }
}

// MARK: - Running

private struct RunningInterview: View {
    let active: Bool
    /// From MockRetention: it outlives this screen, so a reply still on its way lands here.
    let model: InterviewRunnerModel

    @Environment(DraftStore.self) private var drafts
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var speech = SpeechRecognizer()
    /// GPT-Live; its answers are this interview's typed answers (`InterviewRunnerModel.voiceTurn`).
    @State private var live = LiveVoice()
    @State private var size: CGSize = .zero
    /// The transcript column's width, for the student's bubbles.
    @State private var column: CGFloat = 0
    /// When the student last came back to the screen: the answer clock never counts earlier.
    @State private var since = AnswerClock.nowMs
    @FocusState private var field: Bool

    private static let bottom = "interview-end"

    init(model: InterviewRunnerModel, active: Bool) {
        self.model = model
        self.active = active
    }

    private var draftKey: String { "mock:\(model.id)" }
    private var draft: String { drafts[draftKey] }
    private var dictating: Bool { speech.listening }
    private var shown: String { dictating ? speech.transcript : draft }

    /// The page gutter: 20 pt on phones, `clamp(28px, 3.5vw, 64px)` wider.
    private var gutter: CGFloat { regular ? min(64, max(28, size.width * 0.035)) : Space.gutter }

    /// A short screen (`max-width: 900px and max-height: 600px`, an iPhone on its side): the
    /// transcript and dock take less padding.
    private var short: Bool { size.width <= 900 && size.height <= 600 }

    var body: some View {
        Group {
            if let m = model.mock, !m.rounds.isEmpty {
                stage(m, InterviewStage(m))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .background(.page)
        // Pause when not showing (M-45): dictation stops with its words kept in the draft, and
        // nothing is sent or started.
        .onChange(of: active, initial: true) { _, on in
            model.active = on
            if on { rearm() } else {
                live.stop(now: true)
                pause()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { pause() } else { rearm() }
        }
        .onChange(of: speech.transcript) {
            if speech.listening { drafts[draftKey] = speech.transcript }
        }
        .onAppear {
            model.active = active
            // Starting from setup removes the option that had focus: it goes on to the answer box.
            if regular, active { field = true }
        }
        .task { await live.refreshAvailability() }
        .onDisappear {
            model.active = false
            live.stop(now: true)
            pause()
        }
    }

    private func rearm() {
        since = AnswerClock.nowMs
        model.since = since
    }

    @ViewBuilder private func stage(_ m: Progress.MockInterview, _ stage: InterviewStage) -> some View {
        VStack(spacing: 0) {
            if !stage.between && live.voiceActive {
                // Voice: the interviewer's orb and the line they said, in place of the transcript;
                // the dock and its answer clock stay.
                LiveVoiceStage(voice: live, speaker: "Interviewer", line: lastCoach(m, stage))
                    .safeAreaBar(edge: .bottom, spacing: 0) { dock }
            } else if stage.between {
                ScrollView {
                    RoundBreak(
                        m: m, round: stage.round, rounds: stage.rounds, busy: model.busy,
                        onNext: { model.startRound() },
                        onEnd: end
                    )
                    .padding(.bottom, 24)
                }
                // A Superday's break ends voice, as the web's does; the next round starts it again.
                .onAppear { live.stop() }
            } else {
                transcript(m, stage)
            }
        }
        .frame(maxWidth: 820)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, gutter)
        // The counter is the bar's subtitle, End its primary action (M-34, M-47): after Back on a
        // phone (Figma 62), at the trailing end wider.
        .coachBreadcrumb(
            .mock, current: regular ? Mock.setupLine(stage.setup) : stage.shortTitle, subtitle: stage.counter,
            showsTrailing: regular
        ) {
            endButton
        }
        #if os(iOS)
        .toolbar {
            if !regular { ToolbarItem(placement: .topBarLeading) { endButton }.sharedBackgroundVisibility(.hidden) }
        }
        #endif
    }

    /// What the interviewer last said this round (voice's opening line and caption).
    private func lastCoach(_ m: Progress.MockInterview, _ stage: InterviewStage) -> String? {
        m.rounds[stage.round].turns.last { $0.from == .coach }?.text
    }

    /// End, with no confirm (M-47): just "End" on phones, leaving room for the interview's name.
    /// Its own words are the whole label, so no icon beside them there.
    private var endButton: some View {
        Button(action: end) {
            if regular { Label("End interview", icon: "lucide.x") } else { Text("End").foregroundStyle(Color.inkStrong) }
        }
        .disabled(model.busy)
        .accessibilityLabel("End interview")
        .help("End interview")
    }

    // MARK: Transcript (M-36, M-40, M-41)

    private func transcript(_ m: Progress.MockInterview, _ stage: InterviewStage) -> some View {
        let turns = m.rounds[stage.round].turns
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: Space.loose) {
                        VStack(alignment: .leading, spacing: 0) {
                            if !regular {
                                // The setup line the phone's bar title shortens, in full and wrapping.
                                Text(Mock.setupLine(stage.setup))
                                    .textStyle(.label)
                                    .foregroundStyle(.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if stage.round == 0, let setupTurns = m.setupTurns {
                                SetupDisclosure(turns: setupTurns)
                            }
                        }
                        ForEach(Array(turns.enumerated()), id: \.offset) { _, turn in
                            TurnView(turn: turn, bubbleMax: bubbleMax)
                                .transition(arrival(turn.from))
                        }
                        if model.busy {
                            Typing(label: "Interviewer is thinking")
                                .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { column = $0 }
                    // pt-6 pb-6; 4 pt on a short screen (`.mock-stage .mock-transcript`).
                    .padding(.vertical, short ? 4 : Space.loose)
                    .frame(minHeight: 112, alignment: .top)
                    .motion(Motion.reveal, value: turns.count)
                    .motion(Motion.reveal, value: model.busy)
                    Color.clear.frame(height: 1).id(Self.bottom)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Interview")
            .safeAreaBar(edge: .bottom, spacing: 0) { dock }
            .onAppear { proxy.scrollTo(Self.bottom, anchor: .bottom) }
            .onChange(of: turns.count) {
                follow(proxy)
                // The web's polite live region: the interviewer's line is read out as it lands.
                if let last = turns.last, last.from == .coach {
                    AccessibilityNotification.Announcement(last.text).post()
                }
            }
            .onChange(of: model.busy) { follow(proxy) }
            .onChange(of: stage.round) { proxy.scrollTo(Self.bottom, anchor: .bottom) }
        }
    }

    private func follow(_ proxy: ScrollViewProxy) {
        withAnimation(Motion.resolved(Motion.navigation, reduceMotion: reduceMotion)) {
            proxy.scrollTo(Self.bottom, anchor: .bottom)
        }
    }

    /// The student's bubble: at most 68% of the column (38rem); 88% on phones.
    private var bubbleMax: CGFloat {
        guard column > 0 else { return .infinity }
        return regular ? min(column * 0.68, 608) : column * 0.88
    }

    /// Turns fade in as they arrive (a coach line rises 6 pt, the student's slides 8 pt from the
    /// right); opening the interview shows it as it stands; with Reduce Motion they just appear.
    private func arrival(_ from: Progress.Speaker) -> AnyTransition {
        guard !reduceMotion else { return .identity }
        let offset = from == .student ? CGSize(width: 8, height: 0) : CGSize(width: 0, height: 6)
        return .asymmetric(insertion: .opacity.combined(with: .offset(offset)), removal: .identity)
    }

    // MARK: Composer (M-42)

    private var dock: some View {
        VStack(spacing: 0) {
            // The answer clock (InterviewRunner.tsx:343): a thin meter while a question is out to
            // answer. It keeps its place while the reply is on its way, so the dock doesn't bounce.
            if let m = model.mock, let current = m.current {
                let shown = !model.busy && active
                AnswerClockView(
                    since: AnswerClock.askedAt(current: current.at, since: since),
                    limit: Mock.answerSeconds(Mock.Setup(m.setup))
                )
                .opacity(shown ? 1 : 0)
                .accessibilityHidden(!shown)
                .padding(.horizontal, Space.tight)
                .padding(.top, Space.tight)
                .padding(.bottom, Space.base)
            }
            composer
        }
    }

    private var composer: some View {
        AIComposer(
            value: shown,
            onChange: { drafts[draftKey] = $0 },
            onSend: send,
            label: "Your answer",
            placeholder: "Answer the interviewer",
            field: $field,
            busy: model.busy,
            disabled: !active,
            dictating: dictating,
            transcribing: speech.transcribing,
            onCancelDictate: { speech.abort() },
            level: { speech.level() },
            onDictate: {
                if dictating {
                    // The gateway's last words land a moment after the mic stops.
                    Task { drafts[draftKey] = await speech.finish() }
                } else {
                    speech.start(from: draft)
                }
            },
            onVoice: {
                if dictating { Task { drafts[draftKey] = await speech.finish() } }
                let opening = model.mock.flatMap { m in lastCoach(m, InterviewStage(m)) } ?? ""
                live.start(mode: .mock, opening: opening) { [model] said in try await model.voiceTurn(said) }
            },
            voiceReady: live.voiceReady,
            actions: [],
            error: live.statusLine ?? live.blocked ?? speech.error,
            voiceActive: live.voiceActive,
            voiceMicOff: live.voiceMicOff,
            onMuteVoice: { live.setMuted(!live.muted) },
            onEndVoice: { live.stop() },
            style: .surface
        )
        // Composer v2: 8 pt above the keyboard or the bottom edge.
        .padding(.top, Space.tight)
        .padding(.bottom, Space.tight)
        .frame(maxWidth: .infinity)
    }

    private func send() {
        // Voice on: typing goes to the voice, as an answer it takes and answers aloud.
        if live.voiceActive {
            live.sendText(shown)
            drafts[draftKey] = ""
            return
        }
        // Dictating: wait for the last words, then send them.
        if dictating {
            Task {
                drafts[draftKey] = await speech.finish()
                send()
            }
            return
        }
        let hadFocus = field
        guard let work = model.send(shown) else { return }
        speech.abort()
        drafts[draftKey] = ""
        speech.transcript = ""
        Task {
            await work.value
            if model.active, regular || hadFocus { field = true }
        }
    }

    private func end() {
        guard model.end() != nil else { return }
        speech.abort()
    }

    /// Leaving or going to the background: the mic stops, what it heard stays in the draft.
    private func pause() {
        guard speech.listening else { return }
        drafts[draftKey] = speech.transcript
        // The gateway's last words still land in the draft.
        Task { drafts[draftKey] = await speech.finish() }
    }
}

/// "Show interview setup" (round one only, M-40): the coordinator conversation that set this
/// interview up, collapsed until asked for. A text button with a chevron after it (Figma 62): its
/// label keeps still while the thread opens under it.
private struct SetupDisclosure: View {
    let turns: [Progress.SetupTurn]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { open.toggle() }
            } label: {
                HStack(spacing: Space.tight) {
                    Text(open ? "Hide interview setup" : "Show interview setup")
                        // The words swap in place; only the thread below moves.
                        .animation(nil, value: open)
                    Image(icon: "lucide.chevron-right")
                        .font(.system(size: 13, weight: .semibold))
                        .rotationEffect(.degrees(open ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .textStyle(.calloutMedium)
                .foregroundStyle(.muted)
                .frame(minHeight: summaryHeight)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? "Expanded" : "Collapsed")
            if open {
                SetupThread(turns: turns)
                    .padding(.top, Space.base)
                    .transition(Motion.transition(reduceMotion: reduceMotion))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The web's 36 px summary; 44 pt to touch.
    private var summaryHeight: CGFloat {
        #if os(macOS)
        36
        #else
        44
        #endif
    }
}

/// A line of the interview: the interviewer's full width, the student's in a bubble at the right.
/// Shown verbatim, line breaks and spaces kept (`.wsp-conversation-message`). Body, as the chat.
private struct TurnView: View {
    let turn: Progress.Message
    let bubbleMax: CGFloat

    var body: some View {
        if turn.from == .coach {
            Text(verbatim: turn.text)
                .textStyle(.body)
                .foregroundStyle(.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                // max-width: 72ch.
                .frame(maxWidth: 648, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(verbatim: turn.text)
                .textStyle(.body)
                .foregroundStyle(.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.base)
                .padding(.vertical, Space.snug)
                .background(.row, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .frame(maxWidth: bubbleMax, alignment: .trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

// MARK: - Between Superday rounds (M-46)

/// How that round went, then on to the next interviewer.
private struct RoundBreak: View {
    let m: Progress.MockInterview
    let round: Int
    let rounds: Int
    let busy: Bool
    let onNext: () -> Void
    let onEnd: () -> Void

    var body: some View {
        let answers = m.rounds[round].answers
        let avg = Mock.average(answers.map(\.score))
        VStack(spacing: 0) {
            Text(verbatim: "Round \(round + 1) of \(rounds) done")
                .textStyle(.callout)
                .foregroundStyle(.muted)
            Text(verbatim: Mock.outOf(avg))
                .textStyle(.largeTitle)
                .foregroundStyle(.inkStrong)
                .monospacedDigit()
                .padding(.top, Space.hair)
            Text(verbatim: "Average score across \(answers.count) question\(answers.count == 1 ? "" : "s")")
                .textStyle(.callout)
                .foregroundStyle(.muted)
                .padding(.top, Space.hair)
            if Mock.INTERVIEWERS.indices.contains(round + 1) {
                Text(verbatim: "Next up: \(Mock.INTERVIEWERS[round + 1]), round \(round + 2) of \(rounds).")
                    .textStyle(.body)
                    .foregroundStyle(.ink)
                    .padding(.top, Space.loose)
            }
            VStack(spacing: Space.snug) {
                Button(action: onNext) { Text(verbatim: "Start round \(round + 2)").frame(maxWidth: .infinity) }
                    .pillButton(.primary, size: .large)
                    .disabled(busy)
                Button(action: onEnd) { Text("End here and see results").frame(maxWidth: .infinity) }
                    .pillButton(.secondary, size: .large)
                    .disabled(busy)
            }
            .padding(.top, Space.loose)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(Space.gutter)
        .background(.surface, in: RoundedRectangle(cornerRadius: Corner.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(.cardBorder, lineWidth: 1)
        }
        .padding(.top, Space.section)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Between rounds")
    }
}

// MARK: - Results (M-49 to M-53)

/// The assessment once it's over (Figma 63): how it went overall, per round for a Superday, and
/// each question.
private struct InterviewResults: View {
    let m: Progress.MockInterview
    let onNew: () -> Void

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var width: CGFloat = 0
    /// How many of the average (0) and the question rows (1...) are in: as results arrive they
    /// come in one after another; reopened, all at once.
    @State private var landed: Int

    init(m: Progress.MockInterview, arriving: Bool, onNew: @escaping () -> Void) {
        self.m = m
        self.onNew = onNew
        _landed = State(initialValue: arriving ? 0 : .max)
    }

    private var gutter: CGFloat { regular ? min(64, max(28, width * 0.035)) : Space.gutter }

    var body: some View {
        let answers = m.rounds.flatMap(\.answers)
        let setup = Mock.Setup(m.setup)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text("Mock interview results")
                        .textStyle(.title1)
                        .foregroundStyle(.inkStrong)
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: "\(Date(timeIntervalSince1970: m.startedAt / 1000).formatted(.dateTime.month(.abbreviated).day())) · \(m.role) · \(Mock.setupLine(setup))")
                        .textStyle(.callout)
                        .foregroundStyle(.muted)
                }
                howItWent(answers)
                if !answers.isEmpty { eachQuestion(answers) }
            }
            .padding(.top, Space.base)
            .frame(maxWidth: 820, alignment: .leading)
            .padding(.bottom, Space.loose)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, gutter)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        // The page's one action stays in reach under the scroll, with the system scroll edge
        // effect behind it, in place of the web's button after the last question (design a30ca92,
        // clemente 2026-10-16).
        .safeAreaBar(edge: .bottom, spacing: 0) {
            Button(action: onNew) { Text("New mock interview").frame(maxWidth: .infinity) }
                .pillButton(.primary, size: .large)
                .frame(maxWidth: 820, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, gutter)
                .padding(.vertical, Space.snug)
        }
        .background(.page)
        .coachBreadcrumb(.mock, current: "Results")
        .task {
            guard landed == 0 else { return }
            for i in 1...(m.rounds.flatMap(\.answers).count + 1) {
                withAnimation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion)) { landed = i }
                do { try await Task.sleep(for: .milliseconds(70)) } catch { landed = .max; return }
            }
            landed = .max
        }
    }

    /// The app's list insertion (`Motion.transition`) for the item at `index`: clear and 8 pt low
    /// until it lands; only the fade with Reduce Motion.
    private func arrival(_ index: Int) -> some ViewModifier {
        Arrival(shown: index < landed, reduceMotion: reduceMotion)
    }

    /// The average, the verdict and the written assessment, one block after another (Figma 63):
    /// 40 pt apart, as the page's sections.
    private func howItWent(_ answers: [Progress.MockAnswer]) -> some View {
        VStack(alignment: .leading, spacing: Space.section) {
            VStack(alignment: .leading, spacing: Space.tight) {
                average
                    .modifier(arrival(0))
                Text(verbatim: InterviewStage.averageLine(m))
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                if let verdict = InterviewStage.verdictLine(m, in: catalog) {
                    Text(verbatim: verdict)
                        .textStyle(.bodyMedium)
                        .foregroundStyle(.inkStrong)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, Space.tight)
                }
            }
            if let summary = m.summary {
                Text(verbatim: summary.overall)
                    .textStyle(.body)
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if regular && !typeSize.isAccessibilitySize {
                    HStack(alignment: .top, spacing: Space.loose) {
                        SummaryList(title: "What went well", items: summary.strengths)
                        SummaryList(title: "What to work on", items: summary.improve)
                    }
                } else {
                    SummaryList(title: "What went well", items: summary.strengths)
                    SummaryList(title: "What to work on", items: summary.improve)
                }
            } else {
                Text(verbatim: InterviewStage.missingSummaryLine(answers: answers.count))
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("How it went")
    }

    /// "2.0" at Display over "/10" at Title 1 in Muted, on one baseline. A mock's average is the
    /// one number results show.
    @ViewBuilder private var average: some View {
        let answers = m.rounds.flatMap(\.answers)
        let text = Mock.outOf(Mock.average(answers.map(\.score)))
        let value = String(text.prefix { $0 != "/" })
        HStack(alignment: .lastTextBaseline, spacing: Space.tight) {
            Text(verbatim: value)
                .textStyle(.display)
                .foregroundStyle(.inkStrong)
                .monospacedDigit()
            if value.count < text.count {
                Text(verbatim: String(text.dropFirst(value.count)))
                    .textStyle(.title1)
                    .foregroundStyle(.muted)
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    private func eachQuestion(_ answers: [Progress.MockAnswer]) -> some View {
        VStack(alignment: .leading, spacing: Space.snug) {
            Text("Each question")
                .textStyle(.title1)
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(answers.enumerated()), id: \.offset) { i, a in
                    if i > 0 { Rectangle().fill(.cardBorder).frame(height: 1).padding(.leading, Space.base) }
                    Button {
                        router.open(InterviewStage.questionRoute(a.number))
                    } label: {
                        ResultRow(answer: a, stacked: typeSize.isAccessibilitySize)
                            .modifier(arrival(i + 1))
                    }
                    .buttonStyle(.borderless)
                    #if os(iOS)
                    // The system's pointer highlight (iPad) for the web's `hover:bg-row`.
                    .hoverEffect(.highlight)
                    #endif
                    .accessibilityHint("Opens the question")
                }
            }
            .background(.card, in: .rect(cornerRadius: Corner.card, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(.cardBorder, lineWidth: 1) }
            .clipShape(.rect(cornerRadius: Corner.card, style: .continuous))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Each question")
    }
}

private struct Arrival: ViewModifier {
    let shown: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 8)
    }
}

/// One answer (Figma 63): its band in the band's color with the question's number and a chevron
/// at the end of the line, the question as asked (Title 2) and what it missed (Callout).
private struct ResultRow: View {
    let answer: Progress.MockAnswer
    /// Accessibility sizes: the number under the band instead of beside it.
    let stacked: Bool

    var body: some View {
        // A band, never a number (InterviewRunner.tsx:581).
        let band = Text(verbatim: QuestionMeta.bandLabel(answer.score))
            .textStyle(.calloutMedium)
            .foregroundStyle(Self.color(answer.score))
        VStack(alignment: .leading, spacing: Space.hair) {
            if stacked {
                VStack(alignment: .leading, spacing: Space.hair) {
                    band
                    number
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Space.tight) {
                    band
                    Spacer(minLength: Space.tight)
                    number
                }
            }
            Text(verbatim: answer.asked)
                .textStyle(.title)
                .foregroundStyle(.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
            if let note = InterviewStage.rowNote(answer) {
                Text(verbatim: note)
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, Space.base)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var number: some View {
        HStack(spacing: Space.tight) {
            Text(verbatim: answer.number)
                .textStyle(.label)
            HomeChevron()
        }
        .foregroundStyle(.muted)
        .fixedSize()
    }

    /// The band's text color: Shaky in the red, Almost There in the amber, Nailed It in Progress green.
    private static func color(_ score: Double) -> Color {
        switch QuestionMeta.bandOf(score) {
        case .shaky: .weak
        case .almost: .shaky
        case .nailed: .progress
        case .none: .muted
        }
    }
}

/// "What went well" / "What to work on": a Title 1 heading over Body bullets.
private struct SummaryList: View {
    let title: String
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.snug) {
            Text(title)
                .textStyle(.title1)
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: Space.snug) {
                    Circle()
                        .fill(Color.ink)
                        .frame(width: 6, height: 6)
                        .alignmentGuide(.firstTextBaseline) { $0[.top] + 10 }
                        .accessibilityHidden(true)
                    Text(verbatim: item)
                        .textStyle(.body)
                        .foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview("Running") {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    let store = ProgressStore(fileURL: nil)
    let m = Mock.startMock(Mock.DEFAULT_SETUP, catalog.roles[0], Mock.Lists(), in: catalog)
    let _ = store.saveMock(m)
    NavigationStack {
        InterviewRunnerView(id: m.id, onNew: {})
    }
    .environment(\.content, catalog)
    .environment(Router())
    .environment(MockRetention())
    .environment(store)
    .environment(DraftStore(defaults: nil))
}

#Preview("Missing") {
    NavigationStack {
        InterviewRunnerView(id: "missing", onNew: {})
    }
    .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
    .environment(Router())
    .environment(MockRetention())
    .environment(ProgressStore(fileURL: nil))
    .environment(DraftStore(defaults: nil))
}
