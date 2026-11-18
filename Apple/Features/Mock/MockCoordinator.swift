import SwiftUI

// The interview coordinator (src/components/mock/MockCoordinator.tsx; FEATURES M-10, M-11, M-15,
// M-17 to M-31): a full-screen chat that sets up a mock interview, then hands over to the interview.
// One setup, five settings (role, what to practice, difficulty, length, where the questions come
// from). A new setup fills them in by asking, one question at a time, in a card docked above the
// composer (not the role: it comes from the app's setting, and can be changed through Adjust setup
// or by saying so); a suggested interview (`start`) arrives with them filled in and goes straight to
// "Ready to begin?". Picking an option moves on at once; anything the student says in their own
// words goes to the coordinator (`/api/interview`, InterviewAI), which turns it into changes to the
// setup. The app always decides what to ask next. The role here is for this interview only; it
// doesn't change the app's "Preparing for" setting (M-25). Start saves the interview and replaces
// this screen with it (M-26). Voice (M-28) is the web's browser speech: on-device recognition and
// spoken replies through `ConversationVoice`, opened once when the start screen asked for it.
//
// What moved and why, on every width: the web's breadcrumb row (back box, "AI Coach / Study /",
// the Mock chip, "Setup") is the system navigation bar through `.coachBreadcrumb` (Apple's
// guidelines: the system back button and edge swipe at every depth): Back, with the rest of the
// stack in its long-press list, the Mock chip and "Setup" as the title (the Mac's window title).
// "AI Coach" is the AI Coach tab or sidebar item.
// iPhone presentation, against the web at 375 px (shot mobile/35-mock-new): the web's phone order:
// the coordinator's lines and the student's bubbles, then the open question's card. The card is
// docked in the bottom bar, in thumb reach, rather than at the end of the page (native spec, Mock
// interviews; web-fixes row). As on the web the card replaces the composer;
// the card's "Something else" swaps in the composer, which rides above the keyboard in the same bar,
// and "Show choices" in the composer's + menu (or sending) brings the card back. The web's "Type
// instead" / "Show choices" pill is not drawn: "Something else" already does what it did (the design
// prototype, 2026-10-16; Navigation changes in Apple/docs/web-fixes.md). iPad and Mac
// follow Laptop L (laptop-l/35-mock-new): the thread in an 820 pt column, and the card docked above
// the composer at the bottom, both always shown (no switch). On every width, at accessibility text
// sizes or when the card is taller than 60% of the screen, the card goes into the page flow
// (filling the screen when the thread is short, so the card sits at the bottom, as the web's stage
// does; the web's stage scrolls as one piece at 200% zoom) while the composer stays docked.
// Native touches: the system back button with its long-press history and edge swipe at every
// depth; the Mock chip as a bar item after Back (the Mac's centre item); the dock in the system's
// safe-area bar, with the scroll edge effect in place of a painted fade.

/// One new mock interview's setup: the AI Coach destination's `Route.mockSetup`. `start` is a
/// suggested interview's id (or an old link's list), `message` the student's first message from
/// the start screen, `voice` whether the start screen asked for voice; `active` is false while the
/// screen is kept but not shown. The model (thread, open card and draft) comes from the window's
/// `MockRetention` under the web's key, so Back or the AI Coach tab and back finds it as it was (M-09).
struct MockCoordinator: View {
    let start: String?
    /// A fixed list of questions to ask: the setup opens on its confirmation, like a suggestion.
    let list: Mock.List?
    let message: String?
    let voice: Bool
    let active: Bool

    init(start: String?, list: Mock.List? = nil, message: String? = nil, voice: Bool = false, active: Bool = true) {
        self.start = start?.isEmpty == false ? start : nil
        self.list = list
        self.message = message?.isEmpty == false ? message : nil
        self.voice = voice
        self.active = active
    }

    @Environment(\.content) private var catalog
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roles
    @Environment(Router.self) private var router
    @Environment(MockRetention.self) private var retention
    @State private var model: MockCoordinatorModel?

    var body: some View {
        Group {
            if let model {
                MockSetupScreen(model: model, message: message, voice: voice, active: active)
            } else {
                Color.page.ignoresSafeArea()
            }
        }
        .onAppear {
            let (router, roles, progress, catalog, start, list) = (self.router, self.roles, self.progress, self.catalog, self.start, self.list)
            let kept = retention.setup(for: MockRetention.SetupKey(start: start, list: list, message: message)) {
                MockCoordinatorModel(
                    start: start, list: list, appRole: roles.role, progress: progress, catalog: catalog,
                    onStart: { id in router.replace(with: .mock(id: id)) }
                )
            }
            // A kept setup may have missed a change of the app's role while away.
            kept.appRole = roles.role
            model = kept
        }
        // The app's role orders the role card ("your current role"); it never changes this setup.
        .onChange(of: roles.role) { _, role in model?.appRole = role }
    }
}

// MARK: - The conversation (pinned by MockCoordinatorTests)

/// The setup conversation (the web component's state and handlers). The view only shows it.
@MainActor @Observable final class MockCoordinatorModel {
    enum Step: String, Hashable, Sendable {
        case role, mix, topics, difficulty, confirm, adjust, length, source
    }

    enum Setting: Hashable, Sendable {
        case role, mix, topics, difficulty
    }

    typealias Coordinator = @MainActor (InterviewAI.CoordinatorRequest<Mock.Setup>) async -> InterviewAI.CoordinatorReply?

    // MARK: Copy

    nonisolated static let QUESTION: [Step: String] = [
        .role: "What role are you interviewing for?",
        .mix: "What kind of interview would you like to run?",
        .topics: "Which topics should I focus on?",
        .difficulty: "How challenging should I make it?",
        .confirm: "Ready to begin?",
        .adjust: "What do you want to change?",
        .length: "How long should it be?",
        .source: "Where should the questions come from?",
    ]

    /// A line after some questions: how to answer.
    nonisolated static let AFTER: [Step: String] = [
        .topics: "Pick as many as you like.",
    ]

    /// What to practice: the setup's mix, or technical on topics the student picks.
    nonisolated static let PRACTICE: [CardOption] = [
        CardOption(id: "full", label: "Full interview"),
        CardOption(id: "technical", label: "Technical-heavy"),
        CardOption(id: "behavioral", label: "Behavioral-heavy"),
        CardOption(id: "topics", label: "Focus on specific topics"),
    ]

    nonisolated static let ADJUST: [CardOption] = [
        CardOption(id: "role", label: "Role"),
        CardOption(id: "mix", label: "What to practice"),
        CardOption(id: "difficulty", label: "Difficulty"),
        CardOption(id: "length", label: "Length"),
        CardOption(id: "source", label: "Where the questions come from"),
        CardOption(id: "none", label: "Nothing, it’s fine as is"),
    ]

    nonisolated static let SOURCE_LABEL: [Mock.Source: String] = [
        .all: "Your list",
        .needsWork: "What needs work",
        .starred: "Starred",
        .notTried: "Not tried yet",
    ]

    nonisolated static let FEEDBACK = "Feedback comes at the end."

    nonisolated static let NOT_FOLLOWED = "I couldn’t follow that. Pick an option, or try saying it another way."

    // MARK: Rules

    /// The next thing to ask: the first setting not decided yet, then the confirmation.
    nonisolated static func nextStep(_ filled: Set<Setting>, _ targeting: Bool) -> Step {
        if !filled.contains(.role) { return .role }
        if !filled.contains(.mix) { return .mix }
        if targeting && !filled.contains(.topics) { return .topics }
        if !filled.contains(.difficulty) { return .difficulty }
        return .confirm
    }

    /// When a list holds fewer questions than the interview asks, what fills the rest.
    nonisolated static func topUp(_ setup: Mock.Setup, _ role: String, _ available: Int?) -> String {
        let shape = Mock.shapeOf(setup)
        guard let available, available > 0, available < shape.rounds * shape.perRound else { return "" }
        let label = Mock.SOURCES[setup.source]?.label ?? ""
        return " \(label) has \(available) \(available == 1 ? "question" : "questions"); the rest will come from your \(role) list."
    }

    /// What the confirmation says: the whole setup, and anything to know about the questions.
    nonisolated static func confirmation(_ setup: Mock.Setup, _ role: String, _ available: Int?) -> String {
        "Here’s your interview: \(Mock.setupSentence(setup, role)).\(topUp(setup, role, available)) \(FEEDBACK)"
    }

    /// A Coffee chat or Resume story is a fixed script, and a suggested interview's card remembers
    /// its result: change any setting and it's a standard interview of your own (MockCoordinator.tsx
    /// `edited`). A fixed list of questions stays through a change of difficulty, but not of what is
    /// asked or how many: that is a standard interview too.
    nonisolated static func edited(_ s: Mock.Setup, _ was: Mock.Setup) -> Mock.Setup {
        let sameSize = s.mix == was.mix && s.topics == was.topics && s.length == was.length
            && s.source == was.source && s.count == was.count && s.whole == was.whole
        if sameSize && s.difficulty == was.difficulty { return s }
        var own = s
        own.format = nil
        own.from = nil
        if !sameSize {
            own.list = nil
            // "All 6 questions" was the list's
            if was.list != nil && own.source == .all {
                own.count = nil
                own.whole = nil
            }
        }
        return own
    }

    /// A suggested interview's opening line, in one sentence: what it is, how many questions, how
    /// long and how hard.
    nonisolated static func pickedLine(_ x: MockSuggestions.Suggestion, _ role: String, _ available: Int?) -> String {
        let n = x.setup.count ?? Mock.shapeOf(x.setup).perRound
        let size = x.setup.whole == true ? "all \(n)" : x.setup.format != nil ? "\(n)" : "about \(n)"
        // A format runs a fixed script at a set pace, so it has no difficulty to name.
        let pace = x.setup.format.map { "about \(Mock.FORMATS[$0]!.seconds) seconds an answer" }
            ?? "\((Mock.DIFFICULTIES[x.setup.difficulty]?.label ?? "").lowercased()) difficulty"
        return [
            "Here’s your interview: \(x.title), \(size) \(n == 1 ? "question" : "questions") (\(x.time)), \(pace).\(topUp(x.setup, role, available))",
            x.note ?? "",
            FEEDBACK,
        ]
        .filter { !$0.isEmpty }
        .joined(separator: " ")
    }

    /// The confirmation as the screen draws it (Figma 61): the interview's name, how big it is, and
    /// the lines that came with it. The conversation keeps its one sentence (`confirmation`,
    /// `pickedLine`); this is the same facts laid out, not a second copy of them.
    struct Summary: Equatable, Sendable {
        /// One number with its unit, drawn big in the confirmation's row ("5" over "questions").
        struct Fact: Equatable, Sendable {
            let value: String
            let unit: String
        }
        let role: String
        let title: String
        let meta: String
        let facts: [Fact]
        let lines: [String]
    }

    /// The summary for a setup. `title` is a suggested interview's own name; `line` what the
    /// coordinator said first ("Adaptive it is."); `sentence` whether to add the whole setup in one
    /// line (not for a suggestion, whose name and size already say it); `note` what a suggestion adds.
    nonisolated static func summary(
        _ s: Mock.Setup, _ role: String, available: Int?, title: String?, line: String, sentence: Bool, note: String?
    ) -> Summary {
        let name = title ?? s.format.map { Mock.FORMATS[$0]!.label } ?? s.list?.name ?? Mock.MIXES[s.mix]!.label
        let size: String
        if let count = s.count, count != 0 {
            size = "\(count) \(count == 1 ? "question" : "questions") · about \(MockSuggestions.timeOf(s))"
        } else {
            size = Mock.lengthLabel(s).detail.replacingOccurrences(of: ", ", with: " · ")
        }
        let pace = s.format.map { "\(Mock.FORMATS[$0]!.seconds) s an answer" }
            ?? "\(Mock.DIFFICULTIES[s.difficulty]!.label.lowercased()) difficulty"
        let whole = Mock.setupSentence(s, role)
        // A list's sentence only repeats its name, size and difficulty, which the facts already show.
        let lines = [
            line,
            sentence && s.list == nil ? "\(whole.prefix(1).uppercased())\(whole.dropFirst())." : "",
            topUp(s, role, available).trimmingCharacters(in: .whitespaces),
            note ?? "",
            FEEDBACK,
        ]
        var facts: [Summary.Fact] = []
        if let count = s.count, count != 0 {
            let time = MockSuggestions.timeOf(s).split(separator: " ", maxSplits: 1).map(String.init)
            facts = [
                .init(value: "\(count)", unit: count == 1 ? "question" : "questions"),
                .init(value: time[0], unit: time.count > 1 ? time[1] : ""),
                s.format.map { .init(value: "\(Mock.FORMATS[$0]!.seconds) s", unit: "per answer") }
                    ?? .init(value: Mock.DIFFICULTIES[s.difficulty]!.label, unit: "difficulty"),
            ]
        }
        return Summary(
            role: role, title: name, meta: "\(size) · \(pace)", facts: facts, lines: lines.filter { !$0.isEmpty })
    }

    /// What a coordinator turn says aloud and to the coordinator: its line, question and note.
    nonisolated static func spoken(_ turn: Progress.SetupTurn) -> String? {
        guard case .agent(let text, let bold, let after) = turn else { return nil }
        return [text, bold, after].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// The conversation so far as the coordinator reads it: an answered card is its question, then
    /// the answer.
    nonisolated static func history(_ turns: [Progress.SetupTurn]) -> [Progress.Message] {
        turns.flatMap { turn -> [Progress.Message] in
            switch turn {
            case .student(let text):
                [Progress.Message(from: .student, text: text)]
            case .answered(let question, let answer, _):
                [Progress.Message(from: .coach, text: question), Progress.Message(from: .student, text: answer)]
            case .agent:
                [Progress.Message(from: .coach, text: spoken(turn) ?? "")]
            }
        }
    }

    // MARK: State

    /// The app's role ("Preparing for"): only the role card reads it after the opening.
    var appRole: String
    /// This interview's role.
    private(set) var role: String
    private(set) var setup: Mock.Setup
    private(set) var filled: Set<Setting>
    /// "Focus on specific topics" was chosen: topics are asked next.
    private(set) var targeting = false
    private(set) var step: Step
    /// The topics ticked on the open topics card.
    private(set) var picked: [String] = []
    /// Waiting on the coordinator.
    private(set) var busy = false
    private(set) var turns: [Progress.SetupTurn]
    /// Shown (the web's `activeRef`): nothing starts while away.
    var active = true
    /// The composer's words, kept with the setup while away (ModeRetention.test.tsx).
    var draft = ""
    /// The open confirmation, drawn as a card in place of its turn while it is the last one: once
    /// the student says something else its turn goes back to plain text, so a card never shows a
    /// setup that has since changed.
    private(set) var confirmCard: (turn: Progress.SetupTurn, summary: Summary)?
    /// The suggested interview this setup was opened with: its name titles the confirmation.
    private let fromSuggestion: (id: String, title: String)?

    private let catalog: Catalog
    private let progress: ProgressStore
    private let coordinator: Coordinator
    private let onStart: @MainActor (String) -> Void
    /// The turns since the last reset: a reset (or restored backup) starts the saved setup over.
    @ObservationIgnored private var savedTurns: (valid: @MainActor () -> Bool, first: Int)
    @ObservationIgnored private var sentFirst = false

    init(
        start: String?,
        list: Mock.List? = nil,
        appRole: String,
        progress: ProgressStore,
        catalog: Catalog,
        coordinator: @escaping Coordinator = { await InterviewAI.aiCoordinator($0) },
        onStart: @escaping @MainActor (String) -> Void
    ) {
        let lists = Mock.Lists(drills: progress.state.drills, starred: progress.state.starred)
        let suggestion = start.flatMap { id in
            MockSuggestions.suggestionsFor(
                appRole, { Mock.sourceQuestions($0, appRole, lists, in: catalog).count }, progress.state.drills,
                in: catalog
            )
            .first { $0.id == id }
        }
        self.appRole = appRole
        self.progress = progress
        self.catalog = catalog
        self.coordinator = coordinator
        self.onStart = onStart
        fromSuggestion = suggestion.map { ($0.id, $0.title) }
        role = appRole
        let ready = suggestion?.setup ?? list.map(Mock.listSetup)
        setup = ready ?? Mock.DEFAULT_SETUP
        filled = ready != nil ? [.role, .mix, .topics, .difficulty] : [.role]
        step = ready != nil ? .confirm : .mix
        if let suggestion {
            let available = suggestion.setup.source == .all
                ? nil : Mock.sourceQuestions(suggestion.setup.source, appRole, lists, in: catalog).count
            let turn = Progress.SetupTurn.agent(
                text: Self.pickedLine(suggestion, appRole, available), bold: Self.QUESTION[.confirm], after: nil)
            turns = [turn]
            confirmCard = (turn, Self.summary(
                suggestion.setup, appRole, available: available, title: suggestion.title, line: "", sentence: false,
                note: suggestion.note))
        } else if let ready {
            let turn = Progress.SetupTurn.agent(
                text: Self.confirmation(ready, appRole, nil), bold: Self.QUESTION[.confirm], after: nil)
            turns = [turn]
            confirmCard = (turn, Self.summary(
                ready, appRole, available: nil, title: nil, line: "", sentence: true, note: nil))
        } else {
            turns = [.agent(text: nil, bold: Self.QUESTION[.mix], after: nil)]
        }
        savedTurns = (progress.progressWriteGuard(), 0)
    }

    private var lists: Mock.Lists {
        Mock.Lists(drills: progress.state.drills, starred: progress.state.starred)
    }

    /// How many questions a list holds for a role.
    func count(_ source: Mock.Source, _ r: String? = nil) -> Int {
        Mock.sourceQuestions(source, r ?? role, lists, in: catalog).count
    }

    private func available(_ s: Mock.Setup, _ r: String) -> Int? {
        s.source == .all ? nil : count(s.source, r)
    }

    /// The turns this setup saves: those since the last reset.
    private func currentTurns() -> [Progress.SetupTurn] {
        if !savedTurns.valid() { savedTurns = (progress.progressWriteGuard(), turns.count) }
        return Array(turns[min(savedTurns.first, turns.count)...])
    }

    /// The latest coordinator turn, said aloud with voice on.
    var lastAgentText: String {
        turns.last { if case .agent = $0 { true } else { false } }.flatMap(Self.spoken) ?? ""
    }

    /// Ask a question: the coordinator's line, then the question, and open its card. `countRole`
    /// is the role the confirmation's list size is counted for: the web counts it before a role
    /// change in the same step lands.
    private func ask(_ next: Step, _ line: String, _ s: Mock.Setup, _ r: String, countRole: String) -> Progress.SetupTurn {
        step = next
        if next == .topics { picked = s.topics }
        if next == .confirm {
            let open = available(s, countRole)
            let text = "\(line.isEmpty ? "" : "\(line) ")\(Self.confirmation(s, r, open))"
            let turn = Progress.SetupTurn.agent(text: text, bold: Self.QUESTION[.confirm], after: nil)
            let title = fromSuggestion.flatMap { $0.id == s.from ? $0.title : nil }
            confirmCard = (turn, Self.summary(s, r, available: open, title: title, line: line, sentence: true, note: nil))
            return turn
        }
        return .agent(text: line.isEmpty ? nil : line, bold: Self.QUESTION[next], after: Self.AFTER[next])
    }

    private func ask(_ next: Step, _ line: String) -> Progress.SetupTurn {
        ask(next, line, setup, role, countRole: role)
    }

    private func answered(_ answer: String, skipped: Bool = false) -> Progress.SetupTurn {
        .answered(question: Self.QUESTION[step] ?? "", answer: answer, skipped: skipped ? true : nil)
    }

    /// After a setting is decided: on to the next one, or back to the confirmation when adjusting.
    private func decide(
        _ patch: (inout Mock.Setup) -> Void,
        _ setting: Setting?,
        _ line: String,
        role newRole: String? = nil,
        targeting newTargeting: Bool? = nil,
        answer: Progress.SetupTurn
    ) {
        var s = setup
        patch(&s)
        s = Self.edited(s, setup)
        let r = newRole ?? role
        let t = newTargeting ?? targeting
        var f = filled
        if let setting { f.insert(setting) }
        // Choosing topics comes right after "Focus on specific topics", even when adjusting.
        let next: Step = t && s.topics.isEmpty ? .topics : Self.nextStep(f, t)
        let q = ask(next, line, s, r, countRole: role)
        setup = s
        role = r
        targeting = t
        filled = f
        turns += [answer, q]
    }

    /// Starting saves the interview and turns this screen into it (Back from it returns to the
    /// start screen). `before` is the conversation a reply started from.
    private func begin(_ answer: Progress.SetupTurn?, _ s: Mock.Setup, _ r: String, before: [Progress.SetupTurn]? = nil) {
        guard active else { return }
        var m = Mock.startMock(s, r, lists, in: catalog)
        m.setupTurns = (before ?? currentTurns()) + (answer.map { [$0] } ?? [])
        progress.saveMock(m)
        onStart(m.id)
    }

    // MARK: The card

    var cardTitle: String { Self.QUESTION[step] ?? "" }

    /// A new question gets a new card.
    var cardKey: String {
        let last = turns.lastIndex { if case .agent = $0 { true } else { false } } ?? -1
        return "\(last)-\(step.rawValue)"
    }

    /// Skip takes the default; the confirmation and Adjust have none.
    var canSkip: Bool { step != .confirm && step != .adjust }

    var cardOptions: [CardOption] {
        switch step {
        case .role:
            return ([appRole] + Curriculum.ROLES.filter { $0 != appRole }).map { r in
                CardOption(id: r, label: r, tag: r == appRole ? "(your current role)" : nil)
            }
        case .mix:
            return Self.PRACTICE
        case .topics:
            // How much of the role's list each topic holds, as the Question Bank and Report Card
            // count it.
            let list = Relevance.yourList(role, in: catalog)
            let word = (QuestionMeta.TIER_LABEL[.always]?.label ?? "").lowercased()
            return Curriculum.chaptersFor(role, in: catalog).filter { $0 != Mock.BEHAVIORAL }.map { c in
                let n = list.first { $0.topic == c }?.always.count ?? 0
                return CardOption(id: c, label: c, tag: n > 0 ? "(\(n) \(word))" : nil)
            }
        case .difficulty:
            return [Mock.Difficulty.adaptive, .standard, .advanced].map { d in
                CardOption(
                    id: d.rawValue, label: Mock.DIFFICULTIES[d]?.label ?? "", detail: Mock.DIFFICULTIES[d]?.detail,
                    tag: d == .adaptive ? "(recommended)" : nil
                )
            }
        case .confirm:
            return [CardOption(id: "start", label: "Start interview"), CardOption(id: "adjust", label: "Adjust setup")]
        case .adjust:
            return Self.ADJUST
        case .length:
            return Mock.Length.allCases.map { l in
                CardOption(id: l.rawValue, label: Mock.LENGTHS[l]?.label ?? "", detail: Mock.LENGTHS[l]?.detail)
            }
        case .source:
            return Mock.Source.allCases.map { src in
                let n = src == .all ? nil : count(src)
                return CardOption(
                    id: src.rawValue,
                    label: Self.SOURCE_LABEL[src] ?? "",
                    tag: n.map { "(\($0))" },
                    disabled: n == 0 ? Mock.SOURCES[src]?.empty : nil
                )
            }
        }
    }

    // MARK: Answers from the card

    func pick(_ o: CardOption) {
        let answer = answered(o.label)
        switch step {
        case .role:
            decide({ _ in }, .role, "\(o.id) it is.", role: o.id, answer: answer)
        case .mix:
            if o.id == "topics" {
                decide({ $0.mix = .technical; $0.topics = [] }, .mix, "Got it.", targeting: true, answer: answer)
            } else if let mix = Mock.Mix(rawValue: o.id) {
                decide({ $0.mix = mix; $0.topics = [] }, .mix, "\(o.label), got it.", targeting: false, answer: answer)
            }
        case .difficulty:
            guard let d = Mock.Difficulty(rawValue: o.id) else { return }
            decide({ $0.difficulty = d }, .difficulty, "\(o.label) it is.", answer: answer)
        case .length:
            guard let l = Mock.Length(rawValue: o.id) else { return }
            decide({ $0.length = l; $0.count = nil; $0.whole = nil }, nil, "\(o.label), got it.", answer: answer)
        case .source:
            guard let src = Mock.Source(rawValue: o.id) else { return }
            decide({ $0.source = src; $0.count = nil; $0.whole = nil }, nil, "\(o.label), got it.", answer: answer)
        case .confirm:
            if o.id == "start" { return begin(answer, setup, role) }
            let q = ask(.adjust, "")
            turns += [answer, q]
        case .adjust:
            let next: Step? = o.id == "none" ? .confirm : Step(rawValue: o.id)
            guard let next else { return }
            let q = ask(next, "")
            turns += [answer, q]
        case .topics:
            toggle(o.id)
        }
    }

    /// Skip takes the step's default (the recommended option) and moves on.
    func skip() {
        switch step {
        case .role:
            decide({ _ in }, .role, "", answer: answered(role, skipped: true))
        case .mix:
            decide(
                { $0.mix = .full; $0.topics = [] }, .mix, "", targeting: false,
                answer: answered(Self.PRACTICE[0].label, skipped: true))
        case .difficulty:
            decide({ $0.difficulty = .adaptive }, .difficulty, "", answer: answered("Adaptive", skipped: true))
        case .length:
            decide({ _ in }, nil, "", answer: answered(Mock.LENGTHS[setup.length]?.label ?? "", skipped: true))
        case .source:
            decide({ _ in }, nil, "", answer: answered(Self.SOURCE_LABEL[setup.source] ?? "", skipped: true))
        case .topics, .confirm, .adjust:
            break
        }
    }

    func toggle(_ id: String) {
        if picked.contains(id) { picked.removeAll { $0 == id } } else { picked.append(id) }
    }

    func doneTopics() {
        let topics = picked
        decide(
            { $0.topics = topics }, .topics, "Focusing on \(topics.joined(separator: ", ")).",
            answer: answered(topics.joined(separator: ", ")))
    }

    /// The composer's "Adjust interview setup".
    func adjust() {
        turns.append(ask(.adjust, ""))
    }

    // MARK: Own words

    /// Runs the first message from the start screen once; false when it already ran.
    func takeFirst() -> Bool {
        defer { sentFirst = true }
        return !sentFirst
    }

    /// In their own words, in the composer: the coordinator turns it into setup changes.
    func say(_ message: String) async {
        guard active, !busy else { return }
        busy = true
        let history = currentTurns()
        let valid = savedTurns.valid
        let open = step
        let (wasRole, wasSetup, wasFilled, wasTargeting) = (role, setup, filled, targeting)
        turns.append(.student(text: message))
        let ai = await coordinator(
            InterviewAI.CoordinatorRequest(
                message: message,
                answering: Self.QUESTION[open],
                role: wasRole,
                // The AI's request format has no list: only the rest of the setup goes.
                setup: { var s = wasSetup; s.list = nil; return s }(),
                roles: Curriculum.ROLES,
                topics: catalog.chapters.map(\.name).filter { $0 != Mock.BEHAVIORAL },
                lists: InterviewAI.Lists(
                    needsWork: count(.needsWork, wasRole), starred: count(.starred, wasRole),
                    notTried: count(.notTried, wasRole)),
                history: Self.history(history)
            ))
        busy = false
        // A reset while waiting: the reply belongs to a setup that's gone.
        guard valid() else { return }
        guard let ai else {
            turns.append(ask(open, Self.NOT_FOLLOWED, wasSetup, wasRole, countRole: wasRole))
            return
        }
        // Apply what's valid, and mark those settings decided.
        let r = ai.role != "unchanged" && Curriculum.ROLES.contains(ai.role) ? ai.role : wasRole
        var s = wasSetup
        var f = wasFilled
        var t = wasTargeting
        if r != wasRole { f.insert(.role) }
        if let mix = Mock.Mix(rawValue: ai.mix) {
            s.mix = mix
            f.insert(.mix)
            t = false
            if !ai.topics_changed { s.topics = [] }
        }
        if ai.topics_changed && s.mix != .behavioral {
            let names = Set(catalog.chapters.map(\.name))
            s.topics = ai.topics.filter { names.contains($0) }
            if !s.topics.isEmpty {
                if s.mix == .full { s.mix = .technical }
                f.insert(.mix)
                f.insert(.topics)
                t = true
            }
        }
        if let d = Mock.Difficulty(rawValue: ai.difficulty) {
            s.difficulty = d
            f.insert(.difficulty)
        }
        if let l = Mock.Length(rawValue: ai.length) {
            s.length = l
            s.count = nil
            s.whole = nil
        }
        if let src = Mock.Source(rawValue: ai.source), src == .all || count(src, r) > 0 {
            s.source = src
            s.count = nil
            s.whole = nil
        }
        if s.source != .all && ai.all_of_list {
            s.count = min(count(s.source, r), Mock.MAX_COUNT)
            s.whole = true
        }
        s = Self.edited(s, wasSetup)
        if open == .role { f.insert(.role) }
        role = r
        setup = s
        filled = f
        targeting = t
        let line = [ai.reply, ai.note].filter { !$0.isEmpty }.joined(separator: " ")
        let ready = Self.nextStep(f, t)
        // Decided and asked to start: the interview starts with the conversation as it stood.
        if active && ai.start && ready == .confirm { return begin(nil, s, r, before: history) }
        // Adjusting one setting goes back to the confirmation once it's answered.
        let next: Step =
            t && s.topics.isEmpty
            ? .topics
            : open == .length || open == .source || open == .adjust ? .confirm : ready
        turns.append(ask(next, line, s, r, countRole: wasRole))
    }
}

// MARK: - The screen

private struct MockSetupScreen: View {
    @Bindable var model: MockCoordinatorModel
    let message: String?
    let voice: Bool
    let active: Bool

    @Environment(\.isRegularWidth) private var regular
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var audio = ConversationVoice()
    /// On a phone the open card replaces the composer; "Something else" and "Show choices" swap them.
    @State private var ownWords = false
    @State private var width: CGFloat = 0
    /// The screen's height without the keyboard, so raising it can't move the card out of the bar.
    @State private var height: CGFloat = 0
    @State private var viewport: CGFloat = 0
    @State private var cardHeight: CGFloat = 0
    @FocusState private var field: Bool

    private static let end = "mock-setup-end"
    private static let cardID = "mock-setup-card"

    private var dictating: Bool { audio.speech.listening }
    private var shown: String { dictating ? audio.speech.transcript : model.draft }
    /// The composer is in use: typing, dictating or voice (the web's `data-own-words`).
    private var inOwnWords: Bool { ownWords || audio.voiceActive || dictating }
    /// The page gutter: 20 pt on phones, `clamp(28px, 3.5vw, 64px)` wider.
    private var gutter: CGFloat { regular ? min(64, max(28, width * 0.035)) : Space.gutter }
    /// The card docks in the bottom bar while it fits in 60% of the screen: above the composer on
    /// iPad and Mac (Laptop L), in the composer's place on iPhone.
    private var docked: Bool {
        !typeSize.isAccessibilitySize && (height == 0 || cardHeight <= height * 0.6)
    }
    /// The phone's swap between the card and the composer (the web at 700 px and below).
    private var swaps: Bool { !regular }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    // The web's visually hidden page heading.
                    Text("Set up a mock interview")
                        .foregroundStyle(.clear)
                        .frame(width: 1, height: 1)
                        .clipped()
                        .padding(.bottom, -1)
                        .accessibilityAddTraits(.isHeader)
                    transcript
                    Spacer(minLength: 0)
                    if !docked && !(swaps && inOwnWords) {
                        // The web's dock in the page: 12 above, 16 below.
                        VStack(spacing: 0) {
                            card.id(Self.cardID)
                        }
                        .padding(.top, 12)
                        .padding(.bottom, 16)
                    }
                    Color.clear.frame(height: 1).id(Self.end)
                }
                // Fills the screen when the thread is short, so an in-page card sits at the bottom.
                .frame(maxWidth: 820, minHeight: viewport, alignment: .top)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, gutter)
            }
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.visibleHeight
            } action: { _, height in
                viewport = max(0, height)
            }
            .safeAreaBar(edge: .bottom, spacing: 0) { dock }
            .onAppear { proxy.scrollTo(Self.end, anchor: .bottom) }
            .onChange(of: model.turns.count) { follow(proxy) }
            .onChange(of: model.busy) { follow(proxy) }
            .onChange(of: model.step) { follow(proxy) }
            // Again once the new card has been measured (the web's effect runs after layout).
            .onChange(of: cardHeight) { follow(proxy) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background {
            Color.clear
                .ignoresSafeArea(.keyboard)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .background(.page)
        .coachBreadcrumb(.mock, current: "Setup")
        .conversationVoice(audio, draft: $model.draft, reply: model.lastAgentText, active: active)
        .onChange(of: active, initial: true) { _, on in model.active = on }
        .onAppear {
            model.active = active
            // A kept draft comes back in the composer, not behind the phone's card.
            if swaps && !model.draft.isEmpty { ownWords = true }
        }
        .onDisappear { model.active = false }
        .task { openFromStart() }
    }

    // MARK: Thread (M-19, M-23)

    private var transcript: some View {
        // The open confirmation is a card (Figma 61), in place of its line.
        let open = model.confirmCard.flatMap { $0.turn == model.turns.last ? $0.summary : nil }
        return VStack(alignment: .leading, spacing: Space.loose) {
            SetupThread(turns: open == nil ? model.turns : Array(model.turns.dropLast()))
            if let open { SetupSummaryCard(summary: open) }
            if model.busy {
                Typing(label: "Setting it up", text: "Setting up your \(model.role) interview")
                    .transition(Motion.transition(reduceMotion: reduceMotion))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Space.loose)
        .motion(Motion.reveal, value: model.busy)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Set up a mock interview")
    }

    /// Where the page scrolls, bring the open card into view: all of it when it fits, otherwise from
    /// its question down (M-30). Instantly, as on the web; it runs again when the new card's height
    /// is measured, so a tall card is judged by its own size.
    private func follow(_ proxy: ScrollViewProxy) {
        if !docked && !(swaps && inOwnWords) && cardHeight > viewport && viewport > 0 {
            proxy.scrollTo(Self.cardID, anchor: .top)
        } else {
            proxy.scrollTo(Self.end, anchor: .bottom)
        }
    }

    // MARK: Card and composer (M-12, M-20, M-24)

    /// The open question's card; it stays (dimmed) while the coordinator replies, and a new question
    /// gives it a new identity.
    private var card: some View {
        MockQuestionCard(
            title: model.cardTitle,
            active: active,
            busy: model.busy,
            options: model.cardOptions,
            multi: model.step == .topics
                ? MockQuestionCard.Multi(
                    selected: model.picked,
                    onToggle: { model.toggle($0) },
                    onDone: { model.doneTopics() })
                : nil,
            onPick: { model.pick($0) },
            onOther: {
                // On a phone the composer is behind the card, so it swaps in first.
                ownWords = true
                Task { field = true }
            },
            onSkip: model.canSkip ? { model.skip() } : nil,
            composerFocused: field,
            actions: model.step == .confirm
        )
        .id(model.cardKey)
        .padding(.bottom, 8)
        // The same width docked or in the page, so docking can't flip back and forth.
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeight = $0 }
    }

    /// iPad and Mac: the composer and the docked card. iPhone: the docked card, or, while it's in
    /// use, the composer; with the card in the page and the composer not in use, nothing.
    @ViewBuilder private var dock: some View {
        if !swaps || inOwnWords || docked {
            dockContent
        }
    }

    private var dockContent: some View {
        let typing = swaps && inOwnWords
        return VStack(spacing: 0) {
            if docked && !typing { card }
            if !swaps || typing { composer }
        }
        .frame(maxWidth: 820)
        .padding(.top, typing ? Space.tight : Space.snug)
        .padding(.bottom, typing ? Space.tight : Space.base)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, gutter)
    }

    private var composer: some View {
        AIComposer(
            value: shown,
            onChange: { audio.onChange($0) },
            onSend: send,
            label: "Message the coordinator",
            placeholder: "Describe a mock",
            field: $field,
            busy: model.busy,
            disabled: !active,
            dictating: dictating,
            transcribing: audio.transcribing,
            onCancelDictate: { audio.speech.abort() },
            level: { audio.speech.level() },
            onDictate: { audio.onDictate() },
            onVoice: { audio.onVoice() },
            actions: composerActions,
            error: audio.speech.error,
            voiceActive: audio.voiceActive,
            voiceMicOff: audio.voiceMicOff,
            onMuteVoice: { audio.onMuteVoice() },
            onEndVoice: { audio.onEndVoice() },
            style: .surface
        )
    }

    /// "Adjust interview setup", then on a phone, while the composer took the card's place by a tap
    /// (not voice or dictation, which hold it), "Show choices" (M-20, the web's switch's icon).
    private var composerActions: [ComposerAction] {
        var actions = [
            ComposerAction(icon: "lucide.sliders-horizontal", label: "Adjust interview setup") { model.adjust() }
        ]
        if swaps && ownWords && !audio.voiceActive && !dictating {
            actions.append(ComposerAction(icon: "lucide.list-checks", label: "Show choices") {
                ownWords = false
                field = false
            })
        }
        return actions
    }

    private func send() {
        // Dictating: wait for the last words, then send them.
        if dictating {
            Task {
                await audio.finishListening()
                send()
            }
            return
        }
        let message = shown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard active, !message.isEmpty, !model.busy else { return }
        audio.beforeSend()
        model.draft = ""
        ownWords = false
        Task { await model.say(message) }
    }

    /// The start screen's hand-off, once (M-27, M-28): its first message is sent as the setup opens;
    /// voice asked for there comes on, waiting for that message's reply, or reading the latest line.
    private func openFromStart() {
        guard model.takeFirst() else { return }
        let awaiting = message != nil && model.turns.count == 1
        if let message { Task { await model.say(message) } }
        if voice && active { audio.onVoice(awaitingReply: awaiting) }
    }
}

// MARK: - Setup thread

/// The setup conversation (also under "Show interview setup" in a running interview): the student's
/// messages, the coordinator's lines (a line, then a note), and each question answered from its
/// card. A question itself shows only in its card (and, once answered, with its answer), so it's
/// never on screen twice; voice and the coordinator still get it from the turn.
struct SetupThread: View {
    let turns: [Progress.SetupTurn]

    /// Explicit: the private `@ScaledMetric`s and `@State` would make the memberwise init
    /// file-private, and InterviewRunnerView builds this view.
    init(turns: [Progress.SetupTurn]) { self.turns = turns }

    enum Block: Hashable, Sendable {
        case student(String)
        /// `answer` as shown: "Skipped: …" when skipped.
        case answered(question: String, answer: String)
        case coach([String])
    }

    nonisolated static func blocks(_ turns: [Progress.SetupTurn]) -> [Block] {
        turns.compactMap { turn in
            switch turn {
            case .student(let text):
                return .student(text)
            case .answered(let question, let answer, let skipped):
                return .answered(question: question, answer: skipped == true ? "Skipped: \(answer)" : answer)
            case .agent(let text, _, let after):
                let lines = [text, after].compactMap { $0 }.filter { !$0.isEmpty }
                return lines.isEmpty ? nil : .coach(lines)
            }
        }
    }

    @Environment(\.isRegularWidth) private var regular
    /// A coordinator line's measure: 72ch of Body.
    @ScaledMetric(relativeTo: .body) private var measure: CGFloat = 712
    @State private var column: CGFloat = 0

    /// The student's bubble: at most 68% of the column (38rem); 88% on phones.
    private var bubbleMax: CGFloat {
        guard column > 0 else { return .infinity }
        return regular ? min(column * 0.68, 608) : column * 0.88
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.loose) {
            ForEach(Array(Self.blocks(turns).enumerated()), id: \.offset) { _, block in
                view(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { column = $0 }
    }

    @ViewBuilder private func view(_ block: Block) -> some View {
        switch block {
        case .student(let text):
            // The chat's bubble (Row fill, 22 pt corners, Body).
            Text(verbatim: text)
                .textStyle(.body)
                .foregroundStyle(.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.base)
                .padding(.vertical, Space.snug)
                .background(.row, in: RoundedRectangle(cornerRadius: Corner.bubble, style: .continuous))
                .frame(maxWidth: bubbleMax, alignment: .trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        case .answered(let question, let answer):
            VStack(alignment: .leading, spacing: Space.hair) {
                Text(verbatim: question)
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                Text(verbatim: answer)
                    .textStyle(.bodyMedium)
                    .foregroundStyle(.inkStrong)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Space.base)
            .padding(.vertical, Space.snug)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay { RoundedRectangle(cornerRadius: Corner.tile, style: .continuous).strokeBorder(.cardBorder) }
            .accessibilityElement(children: .combine)
        case .coach(let lines):
            VStack(alignment: .leading, spacing: Space.tight) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(verbatim: line)
                        .textStyle(.body)
                        .foregroundStyle(.ink)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: measure, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The open confirmation: the role, the interview's name as the page's hero, its size as a row of
/// big numbers, then what came with it. It sits on the page, not in a card: the actions below are
/// the only thing it groups with.
private struct SetupSummaryCard: View {
    let summary: MockCoordinatorModel.Summary

    var body: some View {
        VStack(alignment: .leading, spacing: Space.loose) {
            VStack(alignment: .leading, spacing: Space.tight) {
                Text(verbatim: summary.role)
                    .textStyle(.label)
                    .foregroundStyle(.brand)
                Text(verbatim: summary.title)
                    .textStyle(.display)
                    .foregroundStyle(.inkStrong)
                    .accessibilityAddTraits(.isHeader)
            }
            if summary.facts.isEmpty {
                Text(verbatim: summary.meta)
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
            } else {
                facts
            }
            VStack(alignment: .leading, spacing: Space.snug) {
                ForEach(Array(summary.lines.enumerated()), id: \.offset) { i, line in
                    Text(verbatim: line)
                        .textStyle(i == summary.lines.count - 1 ? .callout : .body)
                        .foregroundStyle(i == summary.lines.count - 1 ? .muted : .ink)
                        .textSelection(.enabled)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, Space.base)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private var facts: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(summary.facts.enumerated()), id: \.offset) { i, fact in
                if i > 0 {
                    Rectangle().fill(.cardBorder).frame(width: 1).padding(.horizontal, Space.base)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text(verbatim: fact.value)
                        .textStyle(.title1)
                        .monospacedDigit()
                        .foregroundStyle(.inkStrong)
                    Text(verbatim: fact.unit)
                        .textStyle(.caption)
                        .foregroundStyle(.muted)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, Space.base)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Rectangle().fill(.cardBorder).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(.cardBorder).frame(height: 1) }
    }
}

#Preview {
    @Previewable @State var router = Router()
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    NavigationStack {
        MockCoordinator(start: nil)
    }
    .environment(\.content, catalog)
    .environment(ProgressStore(fileURL: nil))
    .environment(RoleStore(defaults: nil))
    .environment(router)
    .environment(MockRetention())
}
