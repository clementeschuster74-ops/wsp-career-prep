import Foundation
import Testing
@testable import WSPPrep

/// src/data/readiness.test.ts, plus the web's own outputs for every role over four drill histories
/// built from the bundled bank (Apple/scripts/goldens/readiness.json, written by
/// readiness.goldens.ts), `readiness()` (the Technical level, the Behavioral milestones and the three
/// mocks to pass) over the same drill histories with mock sets that pass, fall short or are
/// unfinished, and Home's goal line (`goalText`).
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

    static func accounting(in catalog: Catalog) throws -> Relevance.ListTopic {
        try #require(Relevance.yourList(ib, in: catalog).first { $0.topic == "Accounting" })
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
        let t = try Self.accounting(in: catalog)
        let g = Readiness.topicGrade(t, [:])
        #expect(g.done == false)
        #expect(g.total == t.always.count + t.usually.count)
        #expect(g.toGoal.more == t.always.count + Self.usuallyNeeded(t))
        #expect(g.goalProgress == 0)
    }

    @Test func withThemPracticedTheNextStepIsRaisingTheAverage() async throws {
        let catalog = try await ContentStore.shared.content()
        let t = try Self.accounting(in: catalog)
        let core = t.always + t.usually
        // 3 hits is Shaky, 8 Almost There.
        let drills = Dictionary(uniqueKeysWithValues: core.enumerated().map { i, x in (x.id, Self.scored(i < 2 ? 3 : 8)) })
        let g = Readiness.topicGrade(t, drills)
        #expect(g.toGoal.more == 0)
        #expect(g.toGoal.needsStrength == true)
        #expect(g.low.count == 2)
        #expect(g.mid.count == core.count - 2)
    }

    @Test func aShakyAlwaysAskedQuestionHoldsBackTheTopLevel() async throws {
        let catalog = try await ContentStore.shared.content()
        let t = try Self.accounting(in: catalog)
        var drills = Self.all(t.always + t.usually, 10)
        drills[t.always[0].id] = Self.scored(4)
        let g = Readiness.topicGrade(t, drills)
        #expect((g.strength ?? 0) >= Readiness.GOAL_AVERAGE)
        #expect(g.toGoal.alwaysLow == 1)
        #expect(g.toGoal.needsStrength == true)
        #expect(g.done == false)
    }

    @Test func ninetyPercentOfTheOftenAskedIsEnough() async throws {
        let catalog = try await ContentStore.shared.content()
        let t = try Self.accounting(in: catalog)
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

    @Test func rarelyAskedQuestionsAreExtraPracticeAndNeverChangeAGrade() async throws {
        let catalog = try await ContentStore.shared.content()
        let t = try Self.accounting(in: catalog)
        let rarely = (catalog.topicQuestions["Accounting"] ?? []).filter { Relevance.askTierOf(Self.ib, $0, in: catalog) == .sometimes }
        #expect(!rarely.isEmpty)
        let strong = Self.all(t.always + t.usually, 10)
        #expect(Readiness.topicGrade(t, strong).done)
        #expect(Readiness.topicGrade(t, strong.merging(Self.all(rarely, 3)) { _, b in b }) == Readiness.topicGrade(t, strong))
    }

    @Test func theWholeCardMeasuresTheTechnicalAlwaysAndOftenAskedQuestionsOnTheList() async throws {
        let catalog = try await ContentStore.shared.content()
        let card = Readiness.reportCard(Self.ib, [:], in: catalog)
        // 209 on the list, 22 of them behavioral.
        #expect(card.overall.total == 187)
        #expect(card.topics.map(\.topic) == Relevance.yourList(Self.ib, in: catalog).map(\.topic).filter { $0 != Curriculum.BEHAVIORAL_CHAPTER })
    }

    @Test func behavioralQuestionsNeverMoveTheTechnicalLevel() async throws {
        let catalog = try await ContentStore.shared.content()
        let behavioral = catalog.topicQuestions[Curriculum.BEHAVIORAL_CHAPTER] ?? []
        let drills = Self.all(behavioral, 10)
        for role in catalog.roles {
            #expect(!Readiness.reportCard(role, [:], in: catalog).topics.map(\.topic).contains(Curriculum.BEHAVIORAL_CHAPTER))
            #expect(Readiness.reportCard(role, drills, in: catalog) == Readiness.reportCard(role, [:], in: catalog))
        }
    }

    // MARK: Goldens

    struct Golden: Decodable {
        struct Topic: Decodable {
            let measure: Readiness.Measure
            let topic: String
            let untested: [String]
            let practicedQuestions: [String]
            let low: [String]
            let mid: [String]

            enum CodingKeys: String, CodingKey {
                case topic, untested, practicedQuestions, low, mid
            }

            init(from decoder: any Decoder) throws {
                measure = try Readiness.Measure(from: decoder)
                let c = try decoder.container(keyedBy: CodingKeys.self)
                topic = try c.decode(String.self, forKey: .topic)
                untested = try c.decode([String].self, forKey: .untested)
                practicedQuestions = try c.decode([String].self, forKey: .practicedQuestions)
                low = try c.decode([String].self, forKey: .low)
                mid = try c.decode([String].self, forKey: .mid)
            }
        }
        struct Case: Decodable {
            let role: String
            let pattern: String
            let overall: Readiness.Measure
            let topics: [Topic]
        }
        struct ReadinessCase: Decodable {
            struct Behavioral: Decodable {
                let done: Int
                let total: Int
                let milestones: [WSPPrep.Behavioral.Milestone]
            }
            let role: String
            let pattern: String
            let mocks: String
            let technical: Readiness.Measure
            let behavioral: Behavioral
            let mockProgress: [String: WSPPrep.Behavioral.MockProgress]
            let ready: Bool
        }
        let patterns: [String: Readiness.Drills]
        /// Role → mock set name → mocks by id.
        let mockSets: [String: [String: [String: Progress.MockInterview]]]
        let cases: [Case]
        let readinessCases: [ReadinessCase]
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

    @Test func everyRoleMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(golden.cases.count == catalog.roles.count * 4)
        for c in golden.cases {
            let drills = try #require(golden.patterns[c.pattern])
            let card = Readiness.reportCard(c.role, drills, in: catalog)
            let label = "\(c.role) \(c.pattern)"
            #expect(Self.same(card.overall, c.overall), "\(label) overall")
            #expect(card.topics.map(\.topic) == c.topics.map(\.topic), "\(label) topics")
            for (g, w) in zip(card.topics, c.topics) {
                let at = "\(label) \(w.topic)"
                #expect(Self.same(g.measure, w.measure), "\(at) measure")
                #expect(g.untested.map(\.number) == w.untested, "\(at) untested")
                #expect(g.practicedQuestions.map(\.number) == w.practicedQuestions, "\(at) practiced")
                #expect(g.low.map(\.number) == w.low, "\(at) low")
                #expect(g.mid.map(\.number) == w.mid, "\(at) mid")
            }
        }
    }

    @Test func readinessMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(golden.readinessCases.count == catalog.roles.count * 4 * 5)
        for c in golden.readinessCases {
            var progress = Progress.State()
            progress.drills = try #require(golden.patterns[c.pattern])
            progress.mocks = try #require(golden.mockSets[c.role]?[c.mocks])
            let r = Readiness.readiness(c.role, progress, in: catalog)
            let label = "\(c.role) \(c.pattern) \(c.mocks)"
            #expect(r.role == c.role, "\(label)")
            #expect(Self.same(r.technical, c.technical), "\(label) technical")
            #expect(r.behavioral.done == c.behavioral.done, "\(label) done")
            #expect(r.behavioral.total == c.behavioral.total, "\(label) total")
            #expect(r.behavioral.milestones == c.behavioral.milestones, "\(label) milestones")
            for kind in Behavioral.MOCKS {
                #expect(r.mocks[kind] == c.mockProgress[kind.rawValue], "\(label) \(kind)")
            }
            #expect(r.ready == c.ready, "\(label) ready")
        }
        // Every way a mock goes is covered, and some role is ready.
        let details = golden.readinessCases.flatMap { $0.mockProgress.values.map(\.detail) }
        for detail in ["Passed", "Not yet"] { #expect(details.contains(detail), "\(detail)") }
        #expect(details.contains { $0.hasPrefix("Too short") })
        #expect(details.contains { $0.hasPrefix("Best ") && $0.hasSuffix("shaky") })
        #expect(golden.readinessCases.contains { $0.ready })
    }

    /// Your Story is the role's always-asked behavioral questions and its "Why [role]?", "Tell me
    /// about yourself" first; the stories and the signature piece stay out of it.
    @Test func yourStoryHoldsTheAlwaysAskedBehavioralQuestions() async throws {
        let catalog = try await ContentStore.shared.content()
        for role in catalog.roles {
            let story = Behavioral.storyQuestions(role, in: catalog)
            #expect(story.first == "BEH-2", "\(role)")
            #expect(Set(story).isDisjoint(with: Behavioral.setQuestions(role, .stories, in: catalog)), "\(role)")
            #expect(story.allSatisfy { catalog.question(number: $0) != nil }, "\(role)")
            #expect(Behavioral.setQuestions(role, .stories, in: catalog).count == 5, "\(role)")
        }
        #expect(Behavioral.storyQuestions(Self.ib, in: catalog) == ["BEH-2", "BEH-1", "BEH-3", "BEH-10", "BEH-11"])
        #expect(Behavioral.MILESTONE_QUESTIONS.allSatisfy { catalog.question(number: $0) != nil })
    }

    // MARK: Goal line (Home.tsx goalText)

    static func measure(done: Bool = false, strength: Double?, more: Int, alwaysLow: Int) -> Readiness.Measure {
        Readiness.Measure(
            level: done ? .managingDirector : .intern, levelIndex: done ? 3 : 0, progress: 0, done: done,
            toGoal: Readiness.ToGoal(more: more, strength: 8.5, needsStrength: true, alwaysLow: alwaysLow),
            goalProgress: 0, practiced: 0, total: 0, coverage: 0, strength: strength
        )
    }

    @Test func goalLineSaysWhatIsLeftInOrderInBands() {
        #expect(Readiness.goalText(Self.measure(done: true, strength: 9, more: 0, alwaysLow: 0))
            == "You’ve reached it. Keep it fresh with a mock interview.")
        #expect(Readiness.goalText(Self.measure(strength: 5.2, more: 12, alwaysLow: 0))
            == "Left: practice 12 more questions · bring your average close to Nailed It (now Shaky).")
        #expect(Readiness.goalText(Self.measure(strength: nil, more: 1, alwaysLow: 1))
            == "Left: practice 1 more question · redo 1 always-asked question still Shaky · bring your average close to Nailed It.")
        #expect(Readiness.goalText(Self.measure(strength: 9, more: 0, alwaysLow: 2))
            == "Left: redo 2 always-asked questions still Shaky.")
    }
}
