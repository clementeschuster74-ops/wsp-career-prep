import Foundation

/// src/data/mock.ts (FEATURES M-15, M-16, M-18, M-35, M-39). Mock interviews: what an interview is
/// on, how hard and how long, and which questions it asks.
///
/// A setup is four choices (role comes from the app's role setting): the mix (a full interview,
/// technical only, or behavioral only, optionally narrowed to topics), a source (everything, or the
/// student's own lists: what needs work, starred, not tried yet), difficulty, and length. Questions
/// come from the role's list (see Relevance), always-asked ones most often, so an interview tests
/// what the Question Bank and Report Card point to. A source or topic that runs short tops up with
/// list questions first, then the rest of the bank.
///
/// Layout: none. This is pure logic and the web's setup copy; the screens that show it
/// (MockCoordinator, InterviewRunnerView, MockHomeView) own the iPhone and iPad/Mac presentation,
/// so nothing moves here.
enum Mock {
    static let BEHAVIORAL = "Behavioral / Practical Judgment"

    enum Mix: String, Codable, CaseIterable, Hashable, Sendable {
        case full, technical, behavioral
    }

    enum Source: String, Codable, CaseIterable, Hashable, Sendable {
        case all
        case needsWork = "needs-work"
        case starred
        case notTried = "not-tried"
    }

    enum Difficulty: String, Codable, CaseIterable, Hashable, Sendable {
        case standard, advanced, adaptive
    }

    enum Length: String, Codable, CaseIterable, Hashable, Sendable {
        case quick, interview, superday
    }

    /// mock.ts `MockSetup`. `topics` are topic names (`Chapter.name`).
    struct Setup: Codable, Hashable, Sendable {
        var mix: Mix
        var topics: [String]
        var source: Source
        var difficulty: Difficulty
        var length: Length
        /// A set number of questions in one round, instead of the length's: a suggested
        /// interview's own length, or all of a list (`whole`).
        var count: Int?
        var whole: Bool?
        /// A format that isn't a standard interview, with its own fixed questions (see `FORMATS`).
        var format: Format?
        /// The suggested interview it was started from, if any (for its card's last result).
        var from: String?
        /// A fixed list of questions (by number) to ask, and what to call it: the pool is exactly these.
        var list: List?

        init(
            mix: Mix, topics: [String], source: Source, difficulty: Difficulty, length: Length,
            count: Int? = nil, whole: Bool? = nil, format: Format? = nil, from: String? = nil, list: List? = nil
        ) {
            self.mix = mix
            self.topics = topics
            self.source = source
            self.difficulty = difficulty
            self.length = length
            self.count = count
            self.whole = whole
            self.format = format
            self.from = from
            self.list = list
        }

        /// A stored setup (the web's `m.setup as MockSetup`). Stored strings include legacy values
        /// such as difficulty "mixed", which the web's screens can't name: an unknown difficulty
        /// reads as Standard (the flow the web gives it: no adapting, no Advanced follow-ups), any
        /// other unknown value as the default setup's.
        init(_ stored: Progress.MockInterview.Setup) {
            self.init(
                mix: Mix(rawValue: stored.mix) ?? Mock.DEFAULT_SETUP.mix,
                topics: stored.topics,
                source: Source(rawValue: stored.source) ?? Mock.DEFAULT_SETUP.source,
                difficulty: Difficulty(rawValue: stored.difficulty) ?? .standard,
                length: Length(rawValue: stored.length) ?? Mock.DEFAULT_SETUP.length,
                count: stored.count.flatMap { $0.isFinite ? Int(exactly: $0.rounded(.towardZero)) : nil },
                whole: stored.whole, format: stored.format, from: stored.from, list: stored.list
            )
        }

        /// The setup as a mock interview record stores it.
        var stored: Progress.MockInterview.Setup {
            .init(
                mix: mix.rawValue, topics: topics, source: source.rawValue, difficulty: difficulty.rawValue,
                length: length.rawValue, count: count.map(Double.init), whole: whole, format: format, from: from,
                list: list
            )
        }
    }

    /// mock.ts `Format`: a Coffee chat or a Resume story. Each asks a fixed short script, in order. A
    /// Coffee chat is a casual networking call with a friendly analyst: your story, why the firm,
    /// something beyond the resume, then your questions for them. A Resume story is the resume
    /// walkthrough on its own, timed, always with a follow-up.
    typealias Format = Progress.MockInterview.Setup.Format

    /// mock.ts `MockList`: a fixed list of questions by number ("BEH-1"), and what to call it.
    typealias List = Progress.MockInterview.MockList

    /// The fixed list a link names (MockInterviews.tsx `listOf`): the bank questions it knows, once
    /// each, called `name` (trimmed, at most 60 characters, "Your questions" when blank). None of
    /// them is no list.
    static func listOf(name: String?, numbers: [String], in catalog: Catalog) -> List? {
        var seen = Set<String>()
        let known = numbers.filter { seen.insert($0).inserted && catalog.question(number: $0) != nil }
        guard !known.isEmpty else { return nil }
        let title = Progress.slice(Utils.trim(name ?? ""), Progress.LIMITS.name)
        return List(name: title.isEmpty ? "Your questions" : title, numbers: known)
    }

    /// An interview of a fixed list: all of it, or the first `MAX_COUNT` picked by importance.
    static func listSetup(_ list: List) -> Setup {
        var s = DEFAULT_SETUP
        s.list = list
        s.count = min(list.numbers.count, MAX_COUNT)
        s.whole = list.numbers.count <= MAX_COUNT
        return s
    }

    struct FormatInfo: Hashable, Sendable {
        var label: String
        var script: [String]
        var opening: String
        var seconds: Int
    }

    static let FORMATS: [Format: FormatInfo] = [
        .coffeeChat: FormatInfo(
            label: "Coffee chat", script: ["BEH-2", "BEH-11", "BEH-95", "BEH-10"],
            opening: "Hey, thanks for making the time. I’m an analyst on the team, happy to chat.", seconds: 90
        ),
        .resumeStory: FormatInfo(
            label: "Resume story", script: ["BEH-1"],
            opening: "Hi, thanks for coming in. Let’s start with the classic.", seconds: 120
        ),
    ]

    /// How long an answer should take, in seconds: the format's, or two minutes.
    static func answerSeconds(_ s: Setup) -> Int {
        s.format.map { FORMATS[$0]!.seconds } ?? 120
    }

    struct Shape: Hashable, Sendable {
        var rounds: Int
        var perRound: Int
    }

    /// How many rounds, and questions per round, an interview runs.
    static func shapeOf(_ s: Setup) -> Shape {
        if let count = s.count, count != 0 { return Shape(rounds: 1, perRound: count) }
        let l = LENGTHS[s.length]!
        return Shape(rounds: l.rounds, perRound: l.perRound)
    }

    /// A list longer than this is capped (most important questions first).
    static let MAX_COUNT = 40

    struct Choice: Hashable, Sendable {
        var label: String
        var detail: String
    }

    /// The length of an interview, in words: its usual length, or "All 23 questions".
    static func lengthLabel(_ s: Setup) -> Choice {
        if let count = s.count, count != 0 {
            return Choice(
                label: s.whole == true ? "All \(count)" : "\(count) questions",
                detail: "\(count) questions, ~\(jsRound(Double(count) * 2.5)) min"
            )
        }
        let l = LENGTHS[s.length]!
        return Choice(label: l.label, detail: l.detail)
    }

    static let DEFAULT_SETUP = Setup(mix: .full, topics: [], source: .all, difficulty: .adaptive, length: .interview)

    struct LengthInfo: Hashable, Sendable {
        var label: String
        var detail: String
        var rounds: Int
        var perRound: Int
    }

    static let LENGTHS: [Length: LengthInfo] = [
        .quick: LengthInfo(label: "Quick round", detail: "About 8 questions, ~15 min", rounds: 1, perRound: 8),
        .interview: LengthInfo(label: "Standard length", detail: "About 15 questions, ~30–45 min", rounds: 1, perRound: 15),
        .superday: LengthInfo(label: "Superday", detail: "4 rounds of 6, about an hour, a new interviewer each round", rounds: 4, perRound: 6),
    ]

    static let MIXES: [Mix: Choice] = [
        .full: Choice(label: "Full interview", detail: "Behavioral and technical, like the real thing"),
        .technical: Choice(label: "Technical", detail: "Accounting, valuation, M&A, LBOs and more"),
        .behavioral: Choice(label: "Behavioral & fit", detail: "Your story, motivation and judgment"),
    ]

    static let DIFFICULTIES: [Difficulty: Choice] = [
        .standard: Choice(label: "Standard", detail: "A typical first round"),
        .advanced: Choice(label: "Advanced", detail: "Tougher questions, with follow-ups"),
        .adaptive: Choice(label: "Adaptive", detail: "Adjusts to how you’re doing"),
    ]

    struct SourceInfo: Hashable, Sendable {
        var label: String
        var detail: String
        /// Why the option is disabled when the source has no questions (M-16); empty for Your list.
        var empty: String
    }

    static let SOURCES: [Source: SourceInfo] = [
        .all: SourceInfo(
            label: "Your list", detail: "The always- and often-asked questions for your role", empty: ""
        ),
        .needsWork: SourceInfo(
            label: "What needs work", detail: "Questions you’re Shaky on, and your weak spots",
            empty: "Drill some questions first. What comes out Shaky shows up here."
        ),
        .starred: SourceInfo(
            label: "Starred", detail: "Questions you’ve starred",
            empty: "Star questions in Questions to use them here."
        ),
        .notTried: SourceInfo(
            label: "Not tried yet", detail: "Always-asked questions on your list you haven’t drilled",
            empty: "You’ve tried every always-asked question on your list."
        ),
    ]

    // How often each question is asked for the role decides how often it comes up: always-asked
    // most, sometimes-asked only now and then, never-asked not at all while anything else is left.
    // A source like Your list is the role's list (always + usually).
    private static let TIER_WEIGHT: [AskTier: Double] = [.always: 3, .usually: 1.5, .sometimes: 0.2, .never: 0]

    private static func listed(_ role: String, _ x: Question, in catalog: Catalog) -> Bool {
        Relevance.inPrep(role, x, in: catalog)
    }

    /// The topics an interview draws from.
    private static func topicsFor(_ setup: Setup, in catalog: Catalog) -> [String] {
        if setup.mix == .behavioral { return [BEHAVIORAL] }
        let chosen = setup.topics.isEmpty ? catalog.chapters.map(\.name) : setup.topics
        return setup.mix == .technical ? chosen.filter { $0 != BEHAVIORAL } : chosen
    }

    /// The student's lists a source reads: their drills and their stars.
    struct Lists: Hashable, Sendable {
        var drills: [String: Progress.DrillRecord]
        var starred: [String: Bool]

        init(drills: [String: Progress.DrillRecord] = [:], starred: [String: Bool] = [:]) {
            self.drills = drills
            self.starred = starred
        }
    }

    private static func questions(_ topics: [String], in catalog: Catalog) -> [Question] {
        topics.flatMap { catalog.topicQuestions[$0] ?? [] }
    }

    /// The questions a source offers, before any top-up. Without `topics`, every topic's.
    static func sourceQuestions(
        _ source: Source, _ role: String, _ lists: Lists, _ topics: [String]? = nil, in catalog: Catalog
    ) -> [Question] {
        let all = questions(topics ?? catalog.chapters.map(\.name), in: catalog)
        switch source {
        case .all:
            return all.filter { listed(role, $0, in: catalog) }
        case .starred:
            return all.filter { lists.starred[$0.id] == true }
        case .notTried:
            return all.filter {
                Relevance.askTierOf(role, $0, in: catalog) == .always && Progress.lastScore(lists.drills[$0.id]) == nil
            }
        case .needsWork:
            let weak = Set(Focus.focusAreas(lists.drills, [:], in: catalog).concepts.map(\.concept.id))
            return all.filter { x in
                if QuestionMeta.bandOf(Progress.lastScore(lists.drills[x.id]).map(Double.init)) == .shaky { return true }
                return Focus.conceptsOf(x, in: catalog).contains { weak.contains($0) }
            }
        }
    }

    /// The topic a bank question is in.
    static func topicOf(_ x: Question, in catalog: Catalog) -> String? {
        catalog.topic(of: x)
    }

    struct Pool: Hashable, Sendable {
        var pool: [Question]
        var toppedUp: Int
        var own: [Question]
    }

    /// The pool an interview picks from: the source's questions in its topics. One that runs short
    /// is topped up from the role's list in those topics, then (say a topic with a short list for
    /// the role) the rest of the bank. Your own list's questions still come first (see
    /// `preferred`), and list questions outweigh the rest when picking.
    static func interviewPool(_ setup: Setup, _ role: String, _ lists: Lists, in catalog: Catalog) -> Pool {
        // A fixed list is the pool as it is, never topped up.
        if let list = setup.list {
            let own = list.numbers.compactMap { catalog.question(number: $0) }
            return Pool(pool: own, toppedUp: 0, own: own)
        }
        let topics = topicsFor(setup, in: catalog)
        let own = sourceQuestions(setup.source, role, lists, topics, in: catalog)
        let shape = shapeOf(setup)
        let needed = shape.rounds * shape.perRound
        if own.count >= needed { return Pool(pool: own, toppedUp: 0, own: own) }
        let inOwn = Set(own.map(\.id))
        let rest = questions(topics, in: catalog).filter { !inOwn.contains($0.id) }
        let onList = rest.filter { listed(role, $0, in: catalog) }
        let extra = own.count + onList.count >= needed ? onList : rest
        // Picking from everything isn't a top-up of a list of your own.
        let toppedUp = setup.source == .all ? 0 : min(extra.count, needed - own.count)
        return Pool(pool: own + extra, toppedUp: toppedUp, own: own)
    }

    enum Target: String, Codable, CaseIterable, Hashable, Sendable {
        case easy, medium, hard
    }

    /// How much each target prefers a question's difficulty (keyed by `Question.difficulty`'s raw value).
    private static let DIFFICULTY_PREF: [Target: [String: Double]] = [
        .easy: ["easy": 3, "medium": 1.5, "hard": 0.3],
        .medium: ["easy": 1, "medium": 3, "hard": 1],
        .hard: ["easy": 0.3, "medium": 1.5, "hard": 3],
    ]

    static func startTarget(_ d: Difficulty) -> Target {
        switch d {
        case .standard: .easy
        case .advanced: .hard
        case .adaptive: .medium
        }
    }

    /// Adaptive: a strong answer steps the next question up, a weak one steps it down.
    static func nextTarget(_ d: Difficulty, _ current: Target, _ lastScoreOutOf10: Double) -> Target {
        guard d == .adaptive else { return current }
        let order: [Target] = [.easy, .medium, .hard]
        let i = order.firstIndex(of: current)!
        return lastScoreOutOf10 >= 8
            ? order[min(2, i + 1)]
            : lastScoreOutOf10 <= 4 ? order[max(0, i - 1)] : current
    }

    /// The next question: weighted by its tier on the role's list and the difficulty wanted. In a
    /// full interview each round opens with a behavioral question and has one more later on.
    /// Questions from the student's own list (`preferred`) come before top-ups.
    static func pickNext(
        pool: [Question], used: Set<String>, role: String, target: Target, mix: Mix, slot: Int,
        perRound: Int, preferred: Set<String>? = nil, random: () -> Double = { Double.random(in: 0..<1) },
        in catalog: Catalog
    ) -> Question? {
        let behavioralSlot = mix == .full && (slot == 0 || Double(slot) == (Double(perRound) * 0.6).rounded(.down))
        var candidates = pool.filter { !used.contains($0.id) }
        if mix == .full {
            let wanted = candidates.filter { (topicOf($0, in: catalog) == BEHAVIORAL) == behavioralSlot }
            if !wanted.isEmpty { candidates = wanted }
        }
        if let preferred, !preferred.isEmpty {
            let own = candidates.filter { preferred.contains($0.id) }
            if !own.isEmpty { candidates = own }
        }
        guard let last = candidates.last else { return nil }
        let prefs = DIFFICULTY_PREF[target]!
        func weight(_ x: Question) -> Double {
            TIER_WEIGHT[Relevance.askTierOf(role, x, in: catalog)]! * prefs[x.difficulty.rawValue]!
        }
        let total = candidates.reduce(0) { $0 + weight($1) }
        var r = random() * total
        for x in candidates {
            r -= weight(x)
            if r <= 0 { return x }
        }
        return last
    }

    /// A short line naming a setup, e.g. "Full interview · Adaptive · Standard length".
    static func setupLine(_ s: Setup) -> String {
        if let format = s.format { return FORMATS[format]!.label }
        let mix = MIXES[s.mix]!.label
        return [
            s.list?.name ?? (s.topics.isEmpty ? mix : "\(mix): \(s.topics.joined(separator: ", "))"),
            s.source != .all ? SOURCES[s.source]!.label : nil,
            DIFFICULTIES[s.difficulty]!.label,
            lengthLabel(s).label,
        ]
        .compactMap { $0 }
        .filter { !$0.isEmpty }
        .joined(separator: " · ")
    }

    /// The whole setup in one sentence, for the coordinator to confirm: "a technical-heavy
    /// Investment Banking interview on LBO / Sponsors, about 15 questions from your starred
    /// questions, adaptive difficulty".
    static func setupSentence(_ s: Setup, _ role: String) -> String {
        if let format = s.format { return "a \(FORMATS[format]!.label.lowercased()) for \(role)" }
        if let list = s.list {
            let n = list.numbers.count
            let size = s.whole == true
                ? "all \(n) \(n == 1 ? "question" : "questions")"
                : "\(s.count ?? 0) of its \(n) questions"
            return "“\(list.name)” for \(role), \(size), \(DIFFICULTIES[s.difficulty]!.label.lowercased()) difficulty"
        }
        let kind: String =
            switch s.mix {
            case .full: "full"
            case .technical: "technical-heavy"
            case .behavioral: "behavioral-heavy"
            }
        let count = s.count.flatMap { $0 != 0 ? $0 : nil }
        let what = s.length == .superday && count == nil ? "Superday" : "interview"
        let on = s.mix != .behavioral && !s.topics.isEmpty ? " on \(s.topics.joined(separator: ", "))" : ""
        let usual: String =
            switch s.length {
            case .quick: "about 8 questions"
            case .interview: "about 15 questions"
            case .superday: "4 rounds of 12 questions"
            }
        let size = count.map { "\(s.whole == true ? "all" : "about") \($0) \($0 == 1 ? "question" : "questions")" } ?? usual
        let from: String =
            switch s.source {
            case .all: ""
            case .needsWork: " on what needs work"
            case .starred: " from your starred questions"
            case .notTried: " you haven’t tried yet"
            }
        return "a \(kind) \(role) \(what)\(on), \(size)\(from), \(DIFFICULTIES[s.difficulty]!.label.lowercased()) difficulty"
    }

    /// Each round of a Superday is a different interviewer, more senior as the day goes on.
    static let INTERVIEWERS = [
        "an Associate",
        "a Vice President",
        "a Director",
        "a Managing Director",
    ]

    static func roundOpening(_ m: Progress.MockInterview, _ round: Int) -> String {
        if let format = m.setup.format { return FORMATS[format]!.opening }
        let rounds = shapeOf(Setup(m.setup)).rounds
        return rounds > 1
            ? "Hi, thanks for coming in. I'm \(INTERVIEWERS[round]) on the team, and this is round \(round + 1) of \(rounds). Let's get into it."
            : "Hi, thanks for coming in. Let's get started."
    }

    struct Next: Hashable, Sendable {
        var question: Question
        /// The wording asked (rotates through the question's wordings).
        var asked: String
    }

    /// The next question for an interview, or nil when its round (or the pool) is used up.
    static func nextQuestion(
        _ m: Progress.MockInterview, _ role: String, _ lists: Lists, random: () -> Double = { Double.random(in: 0..<1) },
        in catalog: Catalog
    ) -> Next? {
        let setup = Setup(m.setup)
        let perRound = shapeOf(setup).perRound
        let slot = m.rounds.last?.answers.count ?? 0
        if slot >= perRound { return nil }
        // A format asks its script, in order.
        if let format = setup.format {
            let script = FORMATS[format]!.script
            guard slot < script.count, let x = catalog.question(number: script[slot]) else { return nil }
            return Next(question: x, asked: x.q)
        }
        let p = interviewPool(setup, role, lists, in: catalog)
        var used = Set(m.rounds.flatMap { $0.answers.map { catalog.question(number: $0.number)?.id ?? "" } })
        if let current = m.current { used.insert(catalog.question(number: current.number)?.id ?? "") }
        // A stored target the web doesn't know falls back to where the setup starts.
        let target = Target(rawValue: m.target) ?? startTarget(setup.difficulty)
        guard let x = pickNext(
            pool: p.pool, used: used, role: role, target: target, mix: setup.mix, slot: slot,
            perRound: perRound, preferred: p.toppedUp != 0 ? Set(p.own.map(\.id)) : nil,
            random: random, in: catalog
        ) else { return nil }
        return Next(question: x, asked: Drill.pickWording(x, lists.drills[x.id]?.asked ?? []))
    }

    /// A new interview: its record, opening on the first question.
    static func startMock(_ setup: Setup, _ role: String, _ lists: Lists, in catalog: Catalog) -> Progress.MockInterview {
        let (id, startedAt) = Progress.newConversation()
        var m = Progress.MockInterview(
            id: id, role: role, setup: setup.stored, setupTurns: nil, startedAt: startedAt,
            updatedAt: startedAt, done: false, current: nil, target: startTarget(setup.difficulty).rawValue,
            rounds: [.init(turns: [], answers: [])], summary: nil
        )
        let first = nextQuestion(m, role, lists, in: catalog)
        let opening = roundOpening(m, 0)
        m.rounds[0].turns.append(.init(from: .coach, text: first.map { "\(opening) \($0.asked)" } ?? opening))
        if let first { m.current = .init(number: first.question.number, asked: first.asked, followUp: false, at: startedAt) }
        return m
    }

    /// A mock's average score, and every score on its screens: one decimal, out of 10.
    static func average(_ scores: [Double]) -> Double? {
        guard !scores.isEmpty else { return nil }
        return Double(jsRound(scores.reduce(0, +) / Double(scores.count) * 10)) / 10
    }

    static func outOf(_ score: Double?) -> String {
        guard let score else { return "—" }
        return "\(toFixed1(score))/10"
    }

    // MARK: JavaScript number rules

    /// `Math.round`: halves go up, also below zero.
    private static func jsRound(_ x: Double) -> Int {
        let down = x.rounded(.down)
        return Int(x - down >= 0.5 ? down + 1 : down)
    }

    /// `toFixed(1)`: the nearest tenth of the exact value, away from zero on an exact tie. printf
    /// rounds an exact tie (only odd quarters are exact ties at one decimal) to even, so those are
    /// moved off the tie here. Internal so other screens' one-decimal scores share it.
    static func toFixed1(_ x: Double) -> String {
        let quarters = x * 4
        if quarters.isFinite, quarters == quarters.rounded(.towardZero), abs(quarters.truncatingRemainder(dividingBy: 2)) == 1 {
            return String(format: "%.1f", (x * 10 + (x < 0 ? -0.5 : 0.5)) / 10)
        }
        return String(format: "%.1f", x)
    }
}
