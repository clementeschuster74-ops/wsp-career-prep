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
// iPhone presentation, against the web at 375 px:
// - The web's breadcrumb row (back box, Mock chip, the setup line truncating, "Round 1 of 4 · 1 of
//   12" and End) becomes the system navigation bar (`.coachBreadcrumb`): Back, the Mock chip and the
//   setup line as the title, and the counter with "End" (the web's own ≤430 px label; VoiceOver
//   hears "End interview") in the bar's trailing slot. Nothing is dropped.
// - The transcript keeps the web's order and look (the setup disclosure first, collapsed, on round
//   one; coach lines full width, the student's bubbles at the right, 88% wide), and the composer is
//   pinned below it in the bottom safe-area inset so it rides above the keyboard (the web's sticky
//   `.mock-dock`).
// - The field isn't focused on open: a phone browser doesn't raise the keyboard for the web's
//   programmatic focus either, so the interviewer's question stays visible. After an answer it gets
//   focus back only if it had it.
// - Results scroll as one column, as the web's do below 640 px ("What went well" above "What to work
//   on"); the breadcrumb is the navigation bar titled "Results".
// iPad and Mac follow Laptop L: the web's breadcrumb bar pinned above an 820 pt stage, the
// summary's two lists side by side.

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
    }

    @ViewBuilder private var content: some View {
        if let m = progress.mockById(id), !m.rounds.isEmpty {
            if m.done {
                InterviewResults(m: m, onNew: onNew)
                    .onAppear { retention.finished(m.id) }
            } else {
                RunningInterview(model: runner(m.id), active: active)
                    .id(m.id)
            }
        } else {
            // M-33
            Text("This mock interview isn’t here.")
                .font(inter(.regular, 14, .subheadline))
                .foregroundStyle(.muted)
                .padding(.top, 48)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
/// rounds, and the breadcrumb's counter.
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
        var answer: @Sendable (_ role: String, _ x: Question, _ followUps: Bool, _ last: Bool, _ history: [InterviewAI.Turn], _ answer: String) async -> InterviewAI.AnswerReply?
        var followUp: @Sendable (_ role: String, _ x: Question, _ last: Bool, _ history: [InterviewAI.Turn], _ answer: String) async -> InterviewAI.FollowUpReply?
        var summary: @Sendable (_ role: String, _ answers: [InterviewAI.SummaryAnswer]) async -> InterviewAI.SummaryReply?

        static let live = AI(
            answer: { role, x, followUps, last, history, answer in
                await InterviewAI.aiInterviewAnswer(role, x, followUps: followUps, last: last, history: history, answer: answer)
            },
            followUp: { role, x, last, history, answer in
                await InterviewAI.aiInterviewFollowUp(role, x, last: last, history: history, answer: answer)
            },
            summary: { role, answers in await InterviewAI.aiInterviewSummary(role, answers) }
        )
    }

    static let LAST_CLOSING = "Great, that’s everything I had."
    static let CLOSING = "Okay."

    let id: String
    /// An answer or the assessment is on its way.
    private(set) var busy = false
    /// The screen is showing (the web's `activeRef`): nothing is sent or started while it isn't.
    @ObservationIgnored var active = true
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
    func send(_ said: String) -> Task<Void, Never>? {
        let text = Utils.trim(said)
        guard active, !text.isEmpty, !working, let m = mock, let current = m.current,
              let x = catalog.question(number: current.number) else { return nil }
        working = true
        return Task { await self.answer(text, m, current, x) }
    }

    private func answer(_ text: String, _ m: Progress.MockInterview, _ current: Progress.MockInterview.Current, _ x: Question) async {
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
            let reply = await ai.followUp(role, x, last, history, text)
            guard valid(), let prior = next.rounds[round].answers.indices.last else { return }
            if let reply, reply.results.count == must,
               Double(Drill.outOf10(reply.results)) > next.rounds[round].answers[prior].score {
                next.rounds[round].answers[prior].score = Double(Drill.outOf10(reply.results))
                next.rounds[round].answers[prior].takeaway = reply.takeaway
                progress.recordDrill(
                    x.id,
                    Progress.DrillResult(
                        verdict: Drill.verdictOf(reply.results), points: reply.results,
                        takeaway: Self.nonEmpty(reply.takeaway)),
                    wording: current.asked)
            }
            await advance(next, stage, role, next.rounds[round].answers[prior].score, Self.nonEmpty(reply?.reply) ?? fallback)
            return
        }

        let difficulty = stage.setup.difficulty
        let followUps = difficulty == .advanced || (difficulty == .adaptive && next.target == Mock.Target.hard.rawValue)
        let reply = await ai.answer(role, x, followUps, last, history, text)
        guard valid() else { return }
        let points = reply.flatMap { $0.results.count == must ? $0.results : nil }
            ?? Drill.scoreAnswer(x, text).points.map(\.result)
        let score = Double(Drill.outOf10(points))
        // Saved like a drill, so scores, coverage and weak spots update.
        progress.recordDrill(
            x.id,
            Progress.DrillResult(verdict: Drill.verdictOf(points), points: points, takeaway: Self.nonEmpty(reply?.takeaway)),
            wording: current.asked)
        next.rounds[round].answers.append(
            .init(number: x.number, asked: current.asked, score: score, takeaway: reply?.takeaway ?? ""))
        if let followUp = Self.nonEmpty(reply?.follow_up) {
            next.current = .init(number: current.number, asked: current.asked, followUp: true)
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
            next.current = .init(number: q.question.number, asked: q.asked, followUp: false)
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
            summary = await ai.summary(role, answers.map { InterviewAI.SummaryAnswer(q: $0.asked, score: $0.score, takeaway: $0.takeaway) })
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
        if let q { next.current = .init(number: q.question.number, asked: q.asked, followUp: false) }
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
    @State private var size: CGSize = .zero
    /// The transcript column's width, for the student's bubbles.
    @State private var column: CGFloat = 0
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

    /// The workspace's gutter (`.app-workspace`: `clamp(28px, 3.5vw, 64px)`, 12 px on phones).
    private var gutter: CGFloat { regular ? min(64, max(28, size.width * 0.035)) : 12 }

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
            if !on { pause() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { pause() }
        }
        .onChange(of: speech.transcript) {
            if speech.listening { drafts[draftKey] = speech.transcript }
        }
        .onAppear {
            model.active = active
            // Starting from setup removes the option that had focus: it goes on to the answer box.
            if regular, active { field = true }
        }
        .onDisappear {
            model.active = false
            pause()
        }
    }

    @ViewBuilder private func stage(_ m: Progress.MockInterview, _ stage: InterviewStage) -> some View {
        VStack(spacing: 0) {
            if stage.between {
                ScrollView {
                    RoundBreak(
                        m: m, round: stage.round, rounds: stage.rounds, busy: model.busy,
                        onNext: { model.startRound() },
                        onEnd: end
                    )
                    .padding(.bottom, 24)
                }
            } else {
                transcript(m, stage)
            }
        }
        .frame(maxWidth: 820)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, gutter)
        .coachBreadcrumb(.mock, current: Mock.setupLine(stage.setup), maxWidth: 820, gutter: gutter) {
            controls(stage)
        }
    }

    // MARK: Breadcrumb controls (M-34, M-47)

    private func controls(_ stage: InterviewStage) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: stage.counter)
                .font(inter(.regular, 12.5, .caption))
                .foregroundStyle(.muted)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .padding(.trailing, 8)
            Button(action: end) {
                HStack(spacing: 6) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .regular))
                        .accessibilityHidden(true)
                    // Just "End" on phones, leaving room for the interview's name.
                    Text(regular ? "End interview" : "End")
                        .font(inter(.regular, 13, .footnote))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .buttonStyle(EndButtonStyle())
            .disabled(model.busy)
            .accessibilityLabel("End interview")
        }
    }

    // MARK: Transcript (M-36, M-40, M-41)

    private func transcript(_ m: Progress.MockInterview, _ stage: InterviewStage) -> some View {
        let turns = m.rounds[stage.round].turns
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 20) {
                        if stage.round == 0, let setupTurns = m.setupTurns {
                            SetupDisclosure(turns: setupTurns)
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
                    .padding(.vertical, short ? 4 : 24)
                    .frame(minHeight: 112, alignment: .top)
                    .motion(Motion.reveal, value: turns.count)
                    .motion(Motion.reveal, value: model.busy)
                    Color.clear.frame(height: 1).id(Self.bottom)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Interview")
            .safeAreaInset(edge: .bottom, spacing: 0) { dock }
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
            level: { speech.level() },
            onDictate: {
                if dictating {
                    speech.stop()
                    drafts[draftKey] = speech.transcript
                } else {
                    speech.start(from: draft)
                }
            },
            // The web's GPT-Live voice is deferred: the button shows its unavailable state.
            onVoice: {
                if dictating {
                    speech.stop()
                    drafts[draftKey] = speech.transcript
                }
            },
            voiceReady: false,
            actions: [],
            error: speech.error,
            mode: AnyView(ModeLabel(mode: .mock))
        )
        .padding(.top, 12)
        // pb-4; 8 pt on a short screen.
        .padding(.bottom, short ? 8 : 16)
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

    private func send() {
        let hadFocus = field
        guard let work = model.send(shown) else { return }
        speech.stop()
        drafts[draftKey] = ""
        speech.transcript = ""
        Task {
            await work.value
            if model.active, regular || hadFocus { field = true }
        }
    }

    private func end() {
        guard model.end() != nil else { return }
        speech.stop()
    }

    /// Leaving or going to the background: the mic stops, what it heard stays in the draft.
    private func pause() {
        if speech.listening { drafts[draftKey] = speech.transcript }
        speech.stop()
    }
}

/// "Show interview setup" (round one only, M-40): the coordinator conversation that set this
/// interview up, collapsed until asked for.
private struct SetupDisclosure: View {
    let turns: [Progress.SetupTurn]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { open.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: open ? "minus" : "plus")
                        .font(.system(size: 13, weight: .regular))
                        .frame(width: 15, height: 15)
                        .accessibilityHidden(true)
                    Text(open ? "Hide interview setup" : "Show interview setup")
                        .font(inter(.medium, 13, .footnote))
                }
                .foregroundStyle(hovering ? Color.ink : Color.muted)
                .frame(minHeight: summaryHeight)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            if open {
                VStack(alignment: .leading, spacing: 20) {
                    SetupThread(turns: turns)
                }
                .padding(.top, 20)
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
/// Shown verbatim, line breaks and spaces kept (`.wsp-conversation-message`).
private struct TurnView: View {
    let turn: Progress.Message
    let bubbleMax: CGFloat

    /// line-height 1.68 (coach) and 1.6 (student) at 16 px, as the study session's messages.
    @ScaledMetric(relativeTo: .body) private var coachLeading: CGFloat = 7.5
    @ScaledMetric(relativeTo: .body) private var studentLeading: CGFloat = 6.2

    var body: some View {
        if turn.from == .coach {
            Text(verbatim: turn.text)
                .font(inter(.regular, 16, .body))
                .lineSpacing(coachLeading)
                .foregroundStyle(.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                // max-width: 72ch.
                .frame(maxWidth: 648, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(verbatim: turn.text)
                .font(inter(.regular, 16, .body))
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

/// The breadcrumb's End: the web's `h-10 rounded-lg px-3` muted text button, Row on hover.
private struct EndButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        Hovering { hovering in
            let lit = isEnabled && (hovering || configuration.isPressed)
            configuration.label
                .foregroundStyle(lit ? Color.inkStrong : Color.muted)
                .padding(.horizontal, 12)
                .frame(minHeight: height)
                .background(lit ? Color.row : .clear, in: .rect(cornerRadius: 8, style: .continuous))
                .contentShape(.rect(cornerRadius: 8))
                .opacity(isEnabled ? 1 : 0.5)
        }
    }

    private var height: CGFloat {
        #if os(macOS)
        40
        #else
        44
        #endif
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
                .font(inter(.regular, 13, .footnote))
                .foregroundStyle(.muted)
            Text(verbatim: Mock.outOf(avg))
                .font(inter(.semibold, 26, .title))
                .foregroundStyle(.inkStrong)
                .monospacedDigit()
                .padding(.top, 4)
            Text(verbatim: "Average score across \(answers.count) questions")
                .font(inter(.regular, 13, .footnote))
                .foregroundStyle(.cardBody)
                .padding(.top, 4)
            if Mock.INTERVIEWERS.indices.contains(round + 1) {
                Text(verbatim: "Next up: \(Mock.INTERVIEWERS[round + 1]), round \(round + 2) of \(rounds).")
                    .font(inter(.regular, 14, .subheadline))
                    .foregroundStyle(.ink)
                    .padding(.top, 24)
            }
            // flex-wrap: side by side, or one above the other where they don't fit.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons }
                VStack(spacing: 8) { buttons }
            }
            .padding(.top, 16)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 40)
        .background(.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.cardBorder, lineWidth: 1)
        }
        .padding(.top, 40)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Between rounds")
    }

    @ViewBuilder private var buttons: some View {
        Button(action: onNext) { Text(verbatim: "Start round \(round + 2)") }
            .buttonStyle(.brand)
            .disabled(busy)
        Button("End here and see results", action: onEnd)
            .buttonStyle(.secondary)
            .disabled(busy)
    }
}

// MARK: - Results (M-49 to M-53)

/// The assessment once it's over: how it went overall, per round for a Superday, and each question.
private struct InterviewResults: View {
    let m: Progress.MockInterview
    let onNew: () -> Void

    @Environment(Router.self) private var router
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0

    private var gutter: CGFloat { regular ? min(64, max(28, width * 0.035)) : 12 }

    var body: some View {
        let answers = m.rounds.flatMap(\.answers)
        let setup = Mock.Setup(m.setup)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Breadcrumb(.mock, current: "Results")
                    .padding(.top, 12)
                Text("Mock interview results")
                    .font(inter(.semibold, 24, .title2))
                    .tracking(-0.025 * 24)
                    .foregroundStyle(.inkStrong)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 24)
                Text(verbatim: "\(Date(timeIntervalSince1970: m.startedAt / 1000).formatted(.dateTime.month(.abbreviated).day())) · \(m.role) · \(Mock.setupLine(setup))")
                    .font(inter(.regular, 13, .footnote))
                    .foregroundStyle(.muted)
                    .padding(.top, 8)
                howItWent(answers)
                    .padding(.top, 32)
                if !answers.isEmpty {
                    eachQuestion(answers)
                        .padding(.top, 40)
                }
                Button(action: onNew) {
                    HStack(spacing: 16) {
                        Text("New mock interview")
                        Image(systemName: "arrow.right")
                            .font(.system(size: 15, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(InterviewPrimaryStyle())
                .padding(.top, 32)
            }
            .frame(maxWidth: 820, alignment: .leading)
            .padding(.bottom, 64)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, gutter)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(.page)
        .coachBreadcrumb(.mock, current: "Results", pinned: false, maxWidth: 820, gutter: gutter)
    }

    private func howItWent(_ answers: [Progress.MockAnswer]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // flex-wrap items-baseline gap-x-6 gap-y-2
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 24) { average }
                VStack(alignment: .leading, spacing: 8) { average }
            }
            if let summary = m.summary {
                Text(verbatim: summary.overall)
                    .font(inter(.regular, 14.5, .subheadline))
                    .lineSpacing(14.5 * 0.6 - 4)
                    .foregroundStyle(.inkStrong)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
                Group {
                    if regular && !typeSize.isAccessibilitySize {
                        HStack(alignment: .top, spacing: 24) {
                            SummaryList(title: "What went well", items: summary.strengths)
                            SummaryList(title: "What to work on", items: summary.improve)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 24) {
                            SummaryList(title: "What went well", items: summary.strengths)
                            SummaryList(title: "What to work on", items: summary.improve)
                        }
                    }
                }
                .padding(.top, 20)
            } else if answers.isEmpty {
                Text("No questions were answered.")
                    .font(inter(.regular, 13, .footnote))
                    .foregroundStyle(.cardBody)
                    .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
        .background(.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.cardBorder, lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("How it went")
    }

    @ViewBuilder private var average: some View {
        let answers = m.rounds.flatMap(\.answers)
        Text(verbatim: Mock.outOf(Mock.average(answers.map(\.score))))
            .font(inter(.semibold, 26, .title))
            .foregroundStyle(.inkStrong)
            .monospacedDigit()
            .fixedSize()
        Text(verbatim: InterviewStage.averageLine(m))
            .font(inter(.regular, 13, .footnote))
            .foregroundStyle(.cardBody)
            .monospacedDigit()
            .fixedSize(horizontal: false, vertical: true)
    }

    private func eachQuestion(_ answers: [Progress.MockAnswer]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Each question")
                .font(inter(.semibold, 15, .headline))
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(answers.enumerated()), id: \.offset) { i, a in
                    if i > 0 { Rectangle().fill(.cardBorder).frame(height: 1) }
                    Button {
                        router.open(InterviewStage.questionRoute(a.number))
                    } label: {
                        ResultRow(answer: a, stacked: typeSize.isAccessibilitySize)
                    }
                    .buttonStyle(ResultRowStyle())
                    .accessibilityHint("Opens the question")
                }
            }
            .overlay(alignment: .top) { Rectangle().fill(.cardBorder).frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().fill(.cardBorder).frame(height: 1) }
            .padding(.top, 12)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Each question")
    }
}

/// One answer: its score, the question as asked and what it missed, and the question's number.
private struct ResultRow: View {
    let answer: Progress.MockAnswer
    /// Accessibility sizes: the score above the question instead of beside it.
    let stacked: Bool

    var body: some View {
        let score = Text(verbatim: Mock.outOf(answer.score))
            .font(inter(.semibold, 14, .subheadline))
            .foregroundStyle(.inkStrong)
            .monospacedDigit()
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: 4) {
                    score
                    asked
                    number
                }
            } else {
                HStack(alignment: .top, spacing: 16) {
                    score
                        .frame(width: 56, alignment: .leading)
                        .padding(.top, 1)
                    asked
                        .frame(maxWidth: .infinity, alignment: .leading)
                    number
                }
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var asked: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: answer.asked)
                .font(inter(.regular, 14, .subheadline))
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !answer.takeaway.isEmpty {
                Text(verbatim: answer.takeaway)
                    .font(inter(.regular, 12.5, .caption))
                    .foregroundStyle(.cardBody)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var number: some View {
        HStack(spacing: 4) {
            Text(verbatim: answer.number)
                .font(inter(.regular, 12, .caption))
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .regular))
                .accessibilityHidden(true)
        }
        .foregroundStyle(.muted)
        .fixedSize()
    }
}

/// A results row: the web's `-mx-2 rounded-lg px-2 hover:bg-row` button.
private struct ResultRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Hovering { hovering in
            configuration.label
                .background((hovering || configuration.isPressed) ? Color.row : .clear, in: .rect(cornerRadius: 8, style: .continuous))
                .contentShape(.rect)
        }
        .padding(.horizontal, -8)
    }
}

/// `.interview-primary`: the Bankers' Green pill with an arrow, 14 px semibold, 12 × 20 padding.
private struct InterviewPrimaryStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Hovering { hovering in
            configuration.label
                .font(inter(.semibold, 14, .subheadline))
                .foregroundStyle(.page)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(minHeight: 44)
                .background(Capsule().fill(.brand).brightness((hovering || configuration.isPressed) ? -0.05 : 0))
                .contentShape(.capsule)
        }
    }
}

/// A pointer over the content (Mac, iPad): button styles keep no state of their own, so this view
/// holds it for them.
private struct Hovering<Content: View>: View {
    @ViewBuilder let content: (Bool) -> Content
    @State private var hovering = false

    var body: some View {
        content(hovering).onHover { hovering = $0 }
    }
}

/// "What went well" / "What to work on": a bold title over a bulleted list.
private struct SummaryList: View {
    let title: String
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(inter(.semibold, 13, .footnote))
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(verbatim: "•")
                            .foregroundStyle(.iconMuted)
                            .accessibilityHidden(true)
                        Text(verbatim: item)
                            .foregroundStyle(.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(inter(.regular, 13.5, .footnote))
                    .padding(.leading, 6)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Inter at a web pixel size, scaling with Dynamic Type relative to `style`.
private func inter(_ weight: TextStyle.Weight, _ size: CGFloat, _ style: Font.TextStyle) -> Font {
    .custom(weight.postScriptName, size: size, relativeTo: style)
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
