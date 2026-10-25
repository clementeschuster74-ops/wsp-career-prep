import Foundation

/// Behavioral readiness (src/data/behavioral.ts): a short set of milestones per role, each checked
/// off from what the app already saves. Most are a question nailed on its latest try (in a drill or
/// a mock interview, whose answers are saved as drills); three are mock interviews passed. A role is
/// ready when Technical reaches Managing Director (`Readiness`) and every milestone here is done.
/// In order, by group:
///   story    your story: every always-asked behavioral question for the role, and "Why [role]?"
///   stories  the four stories: leadership, teamwork, a failure, a conflict (all four)
///   piece    the role's signature piece
///   mock     three mock interviews passed: behavioral & fit, technical, and a final round
enum Behavioral {
    /// Each role's "Why [role]?" and its signature piece: the one thing the student brings prepared.
    private struct ForRole {
        let why: String
        let piece: StoryQuestion
    }

    private static let FOR_ROLE: [String: ForRole] = [
        "Investment Banking": ForRole(why: "BEH-3", piece: StoryQuestion(name: "A deal you’ve followed", number: "IND-21")),
        "Private Equity": ForRole(why: "BEH-4", piece: StoryQuestion(name: "An investment you’d make", number: "LBO-53")),
        // No question about a distressed situation yet, so the deal you've followed stands in.
        "Restructuring": ForRole(why: "BEH-157", piece: StoryQuestion(name: "A situation you’ve followed", number: "IND-21")),
        "Hedge Fund / Equity Research": ForRole(why: "BEH-155", piece: StoryQuestion(name: "A stock pitch", number: "MKT-51")),
        "Corporate FP&A": ForRole(why: "BEH-156", piece: StoryQuestion(name: "Why this company", number: "BEH-11")),
        "Sales & Trading": ForRole(why: "BEH-77", piece: StoryQuestion(name: "A trade idea", number: "MKT-54")),
    ]

    struct StoryQuestion: Hashable, Sendable {
        let name: String
        let number: String
    }

    /// The stories every interview draws on; all four nailed.
    static let STORY_QUESTIONS = [
        StoryQuestion(name: "A leadership story", number: "BEH-56"),
        StoryQuestion(name: "A teamwork story", number: "BEH-8"),
        StoryQuestion(name: "A failure story", number: "BEH-70"),
        StoryQuestion(name: "A conflict story", number: "BEH-18"),
    ]
    private static let STORIES = STORY_QUESTIONS.map(\.number)
    /// "Tell me about yourself"
    private static let ABOUT_YOU = "BEH-2"

    enum MilestoneGroup: String, Codable, Hashable, Sendable {
        case story, stories, piece, mock
    }

    struct Milestone: Codable, Hashable, Sendable {
        var id: String
        var group: MilestoneGroup
        var name: String
        /// How it's done, in a line.
        var detail: String
        var done: Bool
        /// The question to drill for it (none for a mock).
        var number: String?
        /// A mock's kind, for opening the right interview.
        var mock: MockKind?
    }

    /// The nailed check: the question's latest try is Nailed It.
    private static func nailed(_ progress: Progress.State, _ number: String, in catalog: Catalog) -> Bool {
        guard let x = catalog.question(number: number) else { return false }
        return Progress.scoreBandOf(progress.drills[x.id]) == .nailed
    }

    /// `a.localeCompare(b, undefined, { numeric: true })` for question numbers.
    private static func numberOrder(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: .numeric) == .orderedAscending
    }

    /// Your story's questions for a role: its always-asked behavioral questions, by number, plus its
    /// "Why [role]?" if that isn't one; never a story or the signature piece, which have their own.
    static func storyQuestions(_ role: String, in catalog: Catalog) -> [String] {
        guard let forRole = FOR_ROLE[role] else { return [] }
        let always = (catalog.topicQuestions[Curriculum.BEHAVIORAL_CHAPTER] ?? [])
            .filter { Relevance.askTierOf(role, $0, in: catalog) == .always }
            .map(\.number)
        var seen = Set<String>()
        return (always + [forRole.why])
            .filter { seen.insert($0).inserted }
            .filter { $0 != forRole.piece.number && !STORIES.contains($0) }
            // "Tell me about yourself" first, as interviews open; the rest by number
            .stableSorted { a, b in
                if (a == ABOUT_YOU) != (b == ABOUT_YOU) { return a == ABOUT_YOU }
                return numberOrder(a, b)
            }
    }

    /// The question sets a Home stage drills, one after another: your story's questions, and the four
    /// stories with the signature piece. Each item of the stage opens its set at that question.
    enum QuestionSet: String, CaseIterable, Hashable, Sendable {
        case story, stories

        var name: String { self == .story ? "Your Story" : "Behavioral Stories" }
    }

    static let QUESTION_SETS = QuestionSet.allCases

    static func setQuestions(_ role: String, _ set: QuestionSet, in catalog: Catalog) -> [String] {
        switch set {
        case .story: storyQuestions(role, in: catalog)
        case .stories: STORIES + [FOR_ROLE[role]?.piece.number].compactMap { $0 }
        }
    }

    /// A question's name as a milestone: the question, without a closing period.
    private static func nameOf(_ number: String, in catalog: Catalog) -> String {
        let q = catalog.question(number: number)?.q ?? number
        return q.hasSuffix(".") ? String(q.dropLast()) : q
    }

    static func milestones(_ role: String, _ progress: Progress.State, in catalog: Catalog) -> [Milestone] {
        guard let piece = FOR_ROLE[role]?.piece else { return [] }
        func question(_ group: MilestoneGroup, _ number: String, _ name: String? = nil) -> Milestone {
            Milestone(
                id: number,
                group: group,
                name: name ?? nameOf(number, in: catalog),
                detail: "Nail “\(catalog.question(number: number)?.q ?? "")”",
                done: nailed(progress, number, in: catalog),
                number: number
            )
        }
        return storyQuestions(role, in: catalog).map { question(.story, $0) }
            + STORY_QUESTIONS.map { question(.stories, $0.number, $0.name) }
            + [question(.piece, piece.number, piece.name)]
            + MOCKS.map { mockMilestone(role, progress, $0, in: catalog) }
    }

    /// Every question a milestone names, for checking they all exist.
    static var MILESTONE_QUESTIONS: [String] {
        [ABOUT_YOU] + STORIES + FOR_ROLE.values.flatMap { [$0.why, $0.piece.number] }
    }

    // MARK: Mock interviews: the exam, three of them, each passed
    //   behavioral   behavioral and fit questions (not a coffee chat or resume story)
    //   technical    technical questions across categories (not a single category's mock)
    //   final        a full, advanced interview: the Superday for IB, the Advanced Interview elsewhere
    // Passed: finished, at least 4 answers, at least 75% of them Almost There or better, and none of
    // the role's always-asked questions Shaky.

    enum MockKind: String, Codable, CaseIterable, Hashable, Sendable {
        case behavioral, technical, `final`
    }

    static let MOCKS = MockKind.allCases

    static let MOCK_NAME: [MockKind: String] = [
        .behavioral: "A behavioral & fit mock",
        .technical: "A technical mock",
        .final: "A final-round mock",
    ]

    static let PASS = (share: 0.75, min: 4)

    static func mockKindOf(_ m: Progress.MockInterview) -> MockKind? {
        mockKindOfSetup(
            mix: m.setup.mix, topics: m.setup.topics, difficulty: m.setup.difficulty,
            length: m.setup.length, format: m.setup.format != nil
        )
    }

    /// A setup's kind, saved or suggested (`format` is whether it is a Coffee chat or Resume story).
    static func mockKindOfSetup(
        mix: String, topics: [String], difficulty: String, length: String? = nil, format: Bool = false
    ) -> MockKind? {
        if mix == "behavioral" && !format { return .behavioral }
        if mix == "technical" && topics.count != 1 { return .technical }
        if mix == "full" && (difficulty == "advanced" || length == "superday") { return .final }
        return nil
    }

    /// How a finished mock went: its answers at Almost There or better, and whether that passes.
    struct MockResult: Codable, Hashable, Sendable {
        var answers: Int
        var good: Int
        /// How many always-asked questions came back Shaky (any one fails the mock).
        var shakyAlways: Int
        var passed: Bool
    }

    static func mockResult(_ role: String, _ m: Progress.MockInterview, in catalog: Catalog) -> MockResult {
        let answers = m.rounds.flatMap(\.answers)
        let good = answers.filter { [.almost, .nailed].contains(QuestionMeta.bandOf($0.score)) }.count
        let shakyAlways = answers.filter { a in
            guard let x = catalog.question(number: a.number) else { return false }
            return Relevance.askTierOf(role, x, in: catalog) == .always && QuestionMeta.bandOf(a.score) == .shaky
        }.count
        let passed = m.done && answers.count >= PASS.min
            && Double(good) / Double(answers.count) >= PASS.share && shakyAlways == 0
        return MockResult(answers: answers.count, good: good, shakyAlways: shakyAlways, passed: passed)
    }

    /// One kind of mock so far: whether it's passed, and the best finished try (by share of good
    /// answers).
    struct MockProgress: Codable, Hashable, Sendable {
        var kind: MockKind
        var passed: Bool
        var best: MockResult?
        /// Short, for the checklist's right side: passed, not tried, or how the best try went.
        var detail: String
    }

    static func mockProgress(_ role: String, _ progress: Progress.State, _ kind: MockKind, in catalog: Catalog) -> MockProgress {
        // Id order, so ties in the best try don't depend on a dictionary's order.
        let tries = progress.mocks.keys.sorted()
            .compactMap { progress.mocks[$0] }
            .filter { $0.done && mockKindOf($0) == kind }
            .map { mockResult(role, $0, in: catalog) }
        let passed = tries.contains { $0.passed }
        func share(_ t: MockResult) -> Double { Double(t.good) / Double(t.answers == 0 ? 1 : t.answers) }
        let best = tries.stableSorted { share($0) > share($1) }.first
        let detail: String
        if passed {
            detail = "Passed"
        } else if let best {
            detail = best.answers < PASS.min
                ? "Too short (\(best.answers))"
                : "Best \(best.good) of \(best.answers)\(best.shakyAlways > 0 ? " · \(best.shakyAlways) shaky" : "")"
        } else {
            detail = "Not yet"
        }
        return MockProgress(kind: kind, passed: passed, best: best, detail: detail)
    }

    private static func mockMilestone(_ role: String, _ progress: Progress.State, _ kind: MockKind, in catalog: Catalog) -> Milestone {
        let p = mockProgress(role, progress, kind, in: catalog)
        return Milestone(
            id: "mock-\(kind.rawValue)", group: .mock, name: MOCK_NAME[kind]!, detail: p.detail,
            done: p.passed, number: nil, mock: kind
        )
    }
}
