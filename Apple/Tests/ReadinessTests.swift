import Foundation
import Testing
@testable import WSPPrep

/// src/data/readiness.test.ts, plus the web's own outputs for every role at both depths over four
/// drill histories built from the bundled bank (Apple/scripts/goldens/readiness.json, written by
/// readiness.goldens.ts), and the Report Card's goal line (ReportCard.tsx `goalText`).
struct ReadinessTests {
    static let ib = "Investment Banking"

    /// A drill whose latest attempt scored `hits` out of 10 key points.
    static func scored(_ hits: Int) -> Progress.DrillRecord {
        Progress.DrillRecord(
            verdict: .almost,
            at: 1,
            attempts: [
                Progress.Attempt(at: 1, verdict: .almost, points: (0..<10).map { $0 < hits ? .hit : .missed }),
            ]
        )
    }

    static func accounting(_ depth: String, in catalog: Catalog) throws -> Relevance.ListTopic {
        try #require(Relevance.yourList(ib, depth, in: catalog).first { $0.topic == "Accounting" })
    }

    static func all(_ xs: [Question], _ hits: Int) -> Readiness.Drills {
        Dictionary(xs.map { ($0.id, scored(hits)) }, uniquingKeysWith: { _, b in b })
    }

    static func usuallyNeeded(_ t: Relevance.ListTopic) -> Int {
        Int((0.9 * Double(t.usually.count)).rounded(.up))
    }

    // MARK: readiness.test.ts

    @Test func milestonesUseTheFinanceCareerLadderAndTheGoalAverageIs8_5() {
        #expect(Readiness.LEVELS.map(\.rawValue) == ["Intern", "Analyst", "Associate", "Managing Director"])
        #expect(Readiness.GOAL_AVERAGE == 8.5)
    }

    @Test func theGoalIsEveryAlwaysAskedQuestionAnd90PercentOfTheUsuallyAsked() async throws {
        let catalog = try await ContentStore.shared.content()
        let t = try Self.accounting("focused", in: catalog)
        let g = Readiness.topicGrade(t, [:])
        #expect(g.done == false)
        #expect(g.total == t.always.count + t.usually.count)
        #expect(g.toGoal.more == t.always.count + Self.usuallyNeeded(t))
        #expect(g.goalProgress == 0)
    }

    @Test func withThemPracticedTheNextStepIsRaisingTheAverage() async throws {
        let catalog = try await ContentStore.shared.content()
        let t = try Self.accounting("focused", in: catalog)
        let core = t.always + t.usually
        let drills = Dictionary(uniqueKeysWithValues: core.enumerated().map { i, x in (x.id, Self.scored(i < 2 ? 3 : 6)) })
        let g = Readiness.topicGrade(t, drills)
        #expect(g.toGoal.more == 0)
        #expect(g.toGoal.needsStrength == true)
        #expect(g.low.count == 2)
        #expect(g.mid.count == core.count - 2)
    }

    @Test func anAlwaysAskedQuestionUnder5HoldsBackTheTopLevel() async throws {
        let catalog = try await ContentStore.shared.content()
        let t = try Self.accounting("focused", in: catalog)
        var drills = Self.all(t.always + t.usually, 10)
        drills[t.always[0].id] = Self.scored(4)
        let g = Readiness.topicGrade(t, drills)
        #expect((g.strength ?? 0) >= Readiness.GOAL_AVERAGE)
        #expect(g.toGoal.alwaysLow == 1)
        #expect(g.toGoal.needsStrength == true)
        #expect(g.done == false)
    }

    @Test func ninetyPercentOfTheUsuallyAskedIsEnoughAtFocusedDepth() async throws {
        let catalog = try await ContentStore.shared.content()
        let t = try Self.accounting("focused", in: catalog)
        let needed = Self.usuallyNeeded(t)
        let drills = Self.all(t.always, 10).merging(Self.all(Array(t.usually.prefix(needed)), 9)) { _, b in b }
        let g = Readiness.topicGrade(t, drills)
        #expect(g.toGoal.more == 0)
        #expect(g.level == .managingDirector)
        #expect(g.done == true)
        #expect(g.goalProgress == 1)
        // One short of 90% isn't
        let short = Self.all(t.always, 10).merging(Self.all(Array(t.usually.prefix(needed - 1)), 9)) { _, b in b }
        #expect(Readiness.topicGrade(t, short).toGoal.more == 1)
        #expect(Readiness.topicGrade(t, short).level == .associate)
    }

    @Test func atComprehensiveDepthTheTopLevelAlsoTakesAQuarterOfTheSometimesAsked() async throws {
        let catalog = try await ContentStore.shared.content()
        let t = try Self.accounting("focused", in: catalog)
        let wide = try Self.accounting("comprehensive", in: catalog)
        #expect(wide.sometimes.count > 0)
        let strong = Self.all(t.always + t.usually, 10)
        let g = Readiness.topicGrade(wide, strong)
        #expect(g.toGoal.extraMore == Int((Double(wide.sometimes.count) / 4).rounded(.up)))
        #expect(g.done == false)
        let done = Readiness.topicGrade(wide, strong.merging(Self.all(wide.sometimes, 10)) { _, b in b })
        #expect(done.level == .managingDirector)
        #expect(done.done == true)
    }

    @Test func theWholeCardMeasuresTheAlwaysAndUsuallyAskedQuestionsOnTheList() async throws {
        let catalog = try await ContentStore.shared.content()
        let card = Readiness.reportCard(Self.ib, "focused", [:], in: catalog)
        #expect(card.overall.total == 315)
        #expect(card.topics.map(\.topic) == Relevance.yourList(Self.ib, "focused", in: catalog).map(\.topic))
        #expect(card.topics.allSatisfy { $0.graded })
    }

    // MARK: Goldens

    struct Golden: Decodable {
        struct Topic: Decodable {
            let measure: Readiness.Measure
            let topic: String
            let graded: Bool
            let extra: Int
            let extraPracticed: Int
            let untested: [String]
            let practicedQuestions: [String]
            let low: [String]
            let mid: [String]
            let extraUntested: [String]

            enum CodingKeys: String, CodingKey {
                case topic, graded, extra, extraPracticed, untested, practicedQuestions, low, mid, extraUntested
            }

            init(from decoder: any Decoder) throws {
                measure = try Readiness.Measure(from: decoder)
                let c = try decoder.container(keyedBy: CodingKeys.self)
                topic = try c.decode(String.self, forKey: .topic)
                graded = try c.decode(Bool.self, forKey: .graded)
                extra = try c.decode(Int.self, forKey: .extra)
                extraPracticed = try c.decode(Int.self, forKey: .extraPracticed)
                untested = try c.decode([String].self, forKey: .untested)
                practicedQuestions = try c.decode([String].self, forKey: .practicedQuestions)
                low = try c.decode([String].self, forKey: .low)
                mid = try c.decode([String].self, forKey: .mid)
                extraUntested = try c.decode([String].self, forKey: .extraUntested)
            }
        }
        struct Case: Decodable {
            let role: String
            let depth: String
            let pattern: String
            let overall: Readiness.Measure
            let topics: [Topic]
        }
        let patterns: [String: Readiness.Drills]
        let cases: [Case]
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/readiness.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    /// Fractions are compared to within 1e-12 (JSON's text form round-trips them, the decoder may
    /// differ in the last bit); everything else exactly.
    static func same(_ a: Readiness.Measure, _ b: Readiness.Measure) -> Bool {
        func close(_ x: Double?, _ y: Double?) -> Bool {
            switch (x, y) {
            case (nil, nil): true
            case let (x?, y?): abs(x - y) < 1e-12
            default: false
            }
        }
        return a.level == b.level && a.levelIndex == b.levelIndex && a.done == b.done
            && a.toGoal == b.toGoal && a.practiced == b.practiced && a.total == b.total
            && close(a.progress, b.progress) && close(a.goalProgress, b.goalProgress)
            && close(a.coverage, b.coverage) && close(a.strength, b.strength)
    }

    @Test func everyRoleAndDepthMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(golden.cases.count == catalog.roles.count * 2 * 4)
        for c in golden.cases {
            let drills = try #require(golden.patterns[c.pattern])
            let card = Readiness.reportCard(c.role, c.depth, drills, in: catalog)
            let label = "\(c.role) \(c.depth) \(c.pattern)"
            #expect(Self.same(card.overall, c.overall), "\(label) overall")
            #expect(card.topics.map(\.topic) == c.topics.map(\.topic), "\(label) topics")
            for (g, w) in zip(card.topics, c.topics) {
                let at = "\(label) \(w.topic)"
                #expect(Self.same(g.measure, w.measure), "\(at) measure")
                #expect(g.graded == w.graded && g.extra == w.extra && g.extraPracticed == w.extraPracticed, "\(at) counts")
                #expect(g.untested.map(\.number) == w.untested, "\(at) untested")
                #expect(g.practicedQuestions.map(\.number) == w.practicedQuestions, "\(at) practiced")
                #expect(g.low.map(\.number) == w.low, "\(at) low")
                #expect(g.mid.map(\.number) == w.mid, "\(at) mid")
                #expect(g.extraUntested.map(\.number) == w.extraUntested, "\(at) extraUntested")
            }
        }
    }

    // MARK: Goal line (ReportCard.tsx goalText)

    static func measure(done: Bool = false, strength: Double?, more: Int, alwaysLow: Int, extraMore: Int) -> Readiness.Measure {
        Readiness.Measure(
            level: done ? .managingDirector : .intern, levelIndex: done ? 3 : 0, progress: 0, done: done,
            toGoal: Readiness.ToGoal(more: more, strength: 8.5, needsStrength: true, alwaysLow: alwaysLow, extraMore: extraMore),
            goalProgress: 0, practiced: 0, total: 0, coverage: 0, strength: strength
        )
    }

    @Test func goalLineSaysWhatIsLeftInOrder() {
        #expect(Readiness.goalText(Self.measure(done: true, strength: 9, more: 0, alwaysLow: 0, extraMore: 0))
            == "You’ve reached it. Keep it fresh with a mock interview.")
        #expect(Readiness.goalText(Self.measure(strength: 5.2, more: 12, alwaysLow: 0, extraMore: 0))
            == "Left: practice 12 more questions · raise your average to 8.5 (now 5.2).")
        #expect(Readiness.goalText(Self.measure(strength: nil, more: 1, alwaysLow: 1, extraMore: 1))
            == "Left: practice 1 more question · redo 1 always-asked question scored under 5 · raise your average to 8.5 · practice 1 sometimes-asked question.")
        #expect(Readiness.goalText(Self.measure(strength: 9, more: 0, alwaysLow: 2, extraMore: 3))
            == "Left: redo 2 always-asked questions scored under 5 · practice 3 sometimes-asked questions.")
        #expect(Readiness.goalText(Self.measure(strength: 6, more: 0, alwaysLow: 0, extraMore: 0))
            == "Left: raise your average to 8.5 (now 6.0).")
    }
}
