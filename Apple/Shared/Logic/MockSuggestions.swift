import Foundation

/// src/components/mock/suggestions.ts (FEATURES M-06). The interviews suggested on the Mock
/// Interviews page, for the app's role: A good place to start (built from the student's own
/// record) and the role's catalog (the headline set, then More interviews). Picking one opens the
/// coordinator with the setup filled in.
///
/// Layout: none. This is pure logic and the web's card copy; the screens that show it
/// (MockHomeView, MockCoordinator, SessionListsView) own the iPhone and iPad/Mac presentation, so
/// nothing moves here.
enum MockSuggestions {
    /// Which part of the page a suggestion sits in (the web's `group`).
    enum SuggestionGroup: String, Codable, CaseIterable, Hashable, Sendable {
        case forYou = "for-you"
        case popular
        case more
    }

    /// suggestions.ts `Suggestion`.
    struct Suggestion: Codable, Hashable, Sendable, Identifiable {
        var id: String
        var title: String
        /// How long it runs ("20 min").
        var time: String
        var detail: String
        /// What the coordinator adds when confirming it (e.g. how many questions a list holds).
        var note: String?
        var setup: Mock.Setup
        var group: SuggestionGroup
    }

    /// How long a setup runs, for a card.
    static func timeOf(_ s: Mock.Setup) -> String {
        if let count = s.count, count != 0 {
            // Math.round(count * 2.5 / 5) * 5, at least 5: JavaScript rounds halves up.
            return "\(max(5, Int((Double(count) * 2.5 / 5 + 0.5).rounded(.down)) * 5)) min"
        }
        switch s.length {
        case .quick: return "15 min"
        case .interview: return "30–45 min"
        case .superday: return "4 rounds"
        }
    }

    /// The fewest answers a finished mock needs to pass: `PASS.min` in behavioral.ts, which lives
    /// in `Behavioral` once that lands (a mock under it never counts), so a suggestion asks at least this many.
    static let PASS_MIN = 4

    private static func plural(_ n: Int, _ one: String, _ many: String) -> String {
        "\(n) \(n == 1 ? one : many)"
    }

    /// The technical topics the student has done worst on lately (Shaky on average),
    /// worst first, at most two.
    private static func weakestTopics(
        _ role: String, _ drills: [String: Progress.DrillRecord], in catalog: Catalog
    ) -> [String] {
        Curriculum.chaptersFor(role, in: catalog)
            .filter { $0 != Mock.BEHAVIORAL }
            .map { c -> (c: String, avg: Double) in
                let scores = (catalog.topicQuestions[c] ?? []).compactMap { Progress.lastScore(drills[$0.id]) }
                return (c: c, avg: scores.isEmpty ? 10 : Double(scores.reduce(0, +)) / Double(scores.count))
            }
            .filter { QuestionMeta.bandOf($0.avg) == .shaky }
            .stableSorted { $0.avg < $1.avg }
            .prefix(2)
            .map { $0.c }
    }

    private static func forYou(
        _ role: String, _ count: (Mock.Source) -> Int, _ drills: [String: Progress.DrillRecord],
        in catalog: Catalog
    ) -> [Suggestion] {
        var out: [Suggestion] = []
        let weak = count(.needsWork)
        if weak > 0 {
            // Never fewer than a mock needs to pass: a short list is topped up from the role's.
            let k = max(PASS_MIN, min(weak, 8))
            var setup = Mock.DEFAULT_SETUP
            setup.source = .needsWork
            setup.count = k
            let questions = plural(
                weak, "Shaky question or one that tests a weak spot",
                "Shaky questions or ones that test your weak spots"
            )
            out.append(Suggestion(
                id: "needs-work",
                title: "Strengthen your weak areas",
                time: timeOf(setup),
                detail: "Built around your Shaky questions and the topics you’ve done worst on.",
                note: "You have \(questions). \(weak > k ? "I’ll pick \(k) of them." : "I’ll ask all of them.")",
                setup: setup,
                group: .forYou
            ))
        }
        let topics = weakestTopics(role, drills, in: catalog)
        if !topics.isEmpty {
            var setup = Mock.DEFAULT_SETUP
            setup.mix = .technical
            setup.topics = topics
            setup.count = 6
            out.append(Suggestion(
                id: "tune-up",
                title: "\(topics.map { Curriculum.short($0, in: catalog) }.joined(separator: " & ")) tune-up",
                time: timeOf(setup),
                detail: "Your recent answers in \(topics.count > 1 ? "these topics" : "this topic") are Shaky.",
                note: nil,
                setup: setup,
                group: .forYou
            ))
        }
        let starred = count(.starred)
        if starred > 0 {
            var setup = Mock.DEFAULT_SETUP
            setup.source = .starred
            setup.count = max(PASS_MIN, min(starred, Mock.MAX_COUNT))
            setup.whole = starred >= PASS_MIN
            out.append(Suggestion(
                id: "starred",
                title: "Your starred questions",
                time: timeOf(setup),
                detail: "\(plural(starred, "question", "questions")) you’ve starred, asked like a real interview.",
                note: starred > Mock.MAX_COUNT
                    ? "You have \(starred) starred questions. I’ll take \(Mock.MAX_COUNT) of them."
                    : "You have \(plural(starred, "starred question", "starred questions")). I’ll ask all of them.",
                setup: setup,
                group: .forYou
            ))
        }
        // Nothing to work on yet: start with what matters most for the role, with enough questions
        // for the mock to count as passed.
        let untried = count(.notTried)
        if weak == 0 && topics.isEmpty && untried >= PASS_MIN {
            let k = min(untried, 8)
            var setup = Mock.DEFAULT_SETUP
            setup.mix = .technical
            setup.source = .notTried
            setup.count = k
            let questions = plural(untried, "always-asked question", "always-asked questions")
            out.append(Suggestion(
                id: "not-tried",
                title: "Always-asked questions you haven’t tried",
                time: timeOf(setup),
                detail: "Always-asked questions on your list you haven’t drilled yet.",
                note: "You have \(questions) on your list you haven’t drilled. \(untried > k ? "I’ll pick \(k) of them." : "I’ll ask all of them.")",
                setup: setup,
                group: .forYou
            ))
        }
        return out
    }

    /// A catalog interview's preset laid over the default setup (the web's
    /// `{ ...DEFAULT_SETUP, ...c.setup }`).
    static func setupOf(_ p: MockCatalog.Preset) -> Mock.Setup {
        let d = Mock.DEFAULT_SETUP
        return Mock.Setup(
            mix: p.mix ?? d.mix, topics: p.topics ?? d.topics, source: p.source ?? d.source,
            difficulty: p.difficulty ?? d.difficulty, length: p.length ?? d.length,
            count: p.count ?? d.count, whole: p.whole ?? d.whole, format: p.format
        )
    }

    /// Every suggestion for the role: A good place to start first, then the role's catalog. `count`
    /// is how many questions a source holds for the student (the web passes
    /// `sourceQuestions(s, role, lists).length`).
    static func suggestionsFor(
        _ role: String, _ count: (Mock.Source) -> Int, _ drills: [String: Progress.DrillRecord],
        in catalog: Catalog
    ) -> [Suggestion] {
        let interviews = MockCatalog.catalogFor(role).map { c in
            Suggestion(
                id: c.id, title: c.title, time: c.time, detail: c.detail, note: nil,
                setup: setupOf(c.setup), group: c.more ? .more : .popular
            )
        }
        // Each remembers the card it came from, for the card's last result.
        return (forYou(role, count, drills, in: catalog) + interviews).map { x in
            var x = x
            x.setup.from = x.id
            return x
        }
    }
}
