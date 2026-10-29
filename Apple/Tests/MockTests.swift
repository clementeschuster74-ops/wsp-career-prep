import Foundation
import Testing
@testable import WSPPrep

/// Mock interviews (src/data/mock.ts): src/data/mock.test.ts ported, then the web code's own
/// outputs (Apple/scripts/goldens/mock.json, written by mock.goldens.ts) for the setup's words,
/// every source's questions, interview pools, seeded weighted picks, the next question of seeded
/// interviews, adaptive difficulty and score formatting, over the bundled bank and every role.
struct MockTests {
    static let ib = "Investment Banking"
    static let empty = Mock.Lists()

    // MARK: mock.test.ts

    @Test func aFixedListIsTheWholePoolEachQuestionOnceBehavioralFirstNeverToppedUp() async throws {
        let catalog = try await ContentStore.shared.content()
        let numbers = ["VAL-3", "ACC-1", "BEH-1", "ACC-6"]
        let setup = Mock.listSetup(.init(name: "Valuation drills", numbers: numbers))
        #expect(setup.count == 4 && setup.whole == true && setup.difficulty == .adaptive && setup.mix == .full)
        let p = Mock.interviewPool(setup, Self.ib, Self.empty, in: catalog)
        #expect(p.pool.map(\.number).sorted() == numbers.sorted())
        #expect(p.toppedUp == 0)

        var m = Mock.startMock(setup, Self.ib, Self.empty, in: catalog)
        var asked = [try #require(m.current).number]
        #expect(asked == ["BEH-1"])
        for _ in 1..<numbers.count {
            m.rounds[0].answers.append(.init(number: m.current!.number, asked: "q", score: 5, takeaway: ""))
            let next = try #require(Mock.nextQuestion(m, Self.ib, Self.empty, in: catalog))
            m.current = .init(number: next.question.number, asked: next.asked, followUp: false)
            asked.append(next.question.number)
        }
        #expect(asked.sorted() == numbers.sorted())
        m.rounds[0].answers.append(.init(number: m.current!.number, asked: "q", score: 5, takeaway: ""))
        #expect(Mock.nextQuestion(m, Self.ib, Self.empty, in: catalog) == nil)
        // The record keeps the list, so its title is the list's name.
        #expect(Progress.mockTitle(m) == "Valuation drills")
    }

    @Test func aFixedListIsNamedAndOneLongerThanAMockCanAskSaysHowMuchOfItIs() async throws {
        let catalog = try await ContentStore.shared.content()
        let short = Mock.listSetup(.init(name: "Valuation drills", numbers: ["VAL-3", "ACC-1"]))
        #expect(Mock.setupSentence(short, Self.ib) == "“Valuation drills” for Investment Banking, all 2 questions, adaptive difficulty")
        #expect(Mock.setupLine(short) == "Valuation drills · Adaptive · All 2")
        let numbers = (catalog.topicQuestions["Accounting"] ?? []).prefix(Mock.MAX_COUNT + 5).map(\.number)
        let long = Mock.listSetup(.init(name: "Everything", numbers: Array(numbers)))
        #expect(long.count == Mock.MAX_COUNT && long.whole == false)
        #expect(Mock.setupSentence(long, Self.ib).contains("\(Mock.MAX_COUNT) of its \(numbers.count) questions"))
    }

    @Test func aListLinkKeepsKnownBankQuestionsOnceAndNamesItself() async throws {
        let catalog = try await ContentStore.shared.content()
        let list = try #require(Mock.listOf(name: "  Your Story  ", numbers: ["BEH-1", "BEH-1", "MY-1", "NOPE", "BEH-2"], in: catalog))
        #expect(list == .init(name: "Your Story", numbers: ["BEH-1", "BEH-2"]))
        #expect(Mock.listOf(name: "", numbers: ["BEH-1"], in: catalog)?.name == "Your questions")
        #expect(Mock.listOf(name: "x", numbers: ["NOPE", ""], in: catalog) == nil)
    }


    @Test func aFullInterviewOpensOnABehavioralQuestionThenAsksTechnicalOnes() async throws {
        let catalog = try await ContentStore.shared.content()
        let m = Mock.startMock(Mock.DEFAULT_SETUP, Self.ib, Self.empty, in: catalog)
        let current = try #require(m.current)
        let first = try #require(catalog.question(number: current.number))
        #expect(Mock.topicOf(first, in: catalog) == Mock.BEHAVIORAL)
        #expect(m.rounds[0].turns[0].text.hasPrefix("Hi, thanks for coming in."))

        let pool = Mock.interviewPool(Mock.DEFAULT_SETUP, Self.ib, Self.empty, in: catalog).pool
        let next = try #require(Mock.pickNext(
            pool: pool, used: [], role: Self.ib, target: .medium, mix: .full, slot: 1, perRound: 15, in: catalog
        ))
        #expect(Mock.topicOf(next, in: catalog) != Mock.BEHAVIORAL)
    }

    @Test func aListThatRunsShortTopsUpFromYourListItsOwnQuestionsFirst() async throws {
        let catalog = try await ContentStore.shared.content()
        let acc5 = try #require(catalog.question(number: "ACC-5"))
        let lists = Mock.Lists(starred: [acc5.id: true])
        var setup = Mock.DEFAULT_SETUP
        setup.mix = .technical
        setup.source = .starred
        #expect(Mock.sourceQuestions(.starred, Self.ib, lists, in: catalog).count == 1)
        let p = Mock.interviewPool(setup, Self.ib, lists, in: catalog)
        #expect(p.toppedUp == 14)
        #expect(p.pool.count > 15)
        let first = Mock.pickNext(
            pool: p.pool, used: [], role: Self.ib, target: .medium, mix: .technical, slot: 0, perRound: 15,
            preferred: Set(p.own.map(\.id)), in: catalog
        )
        #expect(first?.number == "ACC-5")
    }

    @Test func interviewsDrawFromTheRolesListEverythingOnItAndAlwaysAskedOnesNotTried() async throws {
        let catalog = try await ContentStore.shared.content()
        let listed = Mock.sourceQuestions(.all, Self.ib, Self.empty, in: catalog)
        #expect(listed.count > 100)
        #expect(listed.allSatisfy { Relevance.tierOf(Self.ib, $0, in: catalog) != .other })
        let notTried = Mock.sourceQuestions(.notTried, Self.ib, Self.empty, in: catalog)
        #expect(notTried.count == listed.filter { Relevance.tierOf(Self.ib, $0, in: catalog) == .always }.count)

        // A topic with a short list for the role tops up from the rest of the bank
        var short = Mock.DEFAULT_SETUP
        short.mix = .technical
        short.topics = ["Brainteasers"]
        let p = Mock.interviewPool(short, Self.ib, Self.empty, in: catalog)
        #expect(p.own.count < 15)
        #expect(p.pool.count >= 15)
    }

    @Test func adaptiveDifficultyStepsUpAfterAStrongAnswerAndDownAfterAWeakOne() {
        #expect(Mock.nextTarget(.adaptive, .medium, 9) == .hard)
        #expect(Mock.nextTarget(.adaptive, .medium, 3) == .easy)
        #expect(Mock.nextTarget(.adaptive, .medium, 6) == .medium)
        #expect(Mock.nextTarget(.standard, .easy, 10) == .easy)
    }

    // MARK: Goldens

    struct Golden: Decodable {
        struct Words: Decodable {
            struct Length: Decodable { let label: String; let detail: String }
            struct Shape: Decodable { let rounds: Int; let perRound: Int }
            let setup: Mock.Setup
            let role: String
            let line: String
            let sentence: String
            let length: Length
            let shape: Shape
            /// The format's seconds an answer, when the setup has one.
            let seconds: Int?
        }
        struct Source: Decodable {
            let role: String
            let source: Mock.Source
            let list: Int
            let topics: [String]?
            let questions: String
        }
        struct Pool: Decodable {
            let role: String
            let setup: Mock.Setup
            let list: Int
            let pool: String
            let toppedUp: Int
            let own: String
        }
        struct Pick: Decodable {
            let role: String
            let pool: Int
            let used: String
            let target: Mock.Target
            let mix: Mock.Mix
            let slot: Int
            let perRound: Int
            let preferred: String?
            let seed: Int
            let picked: Int?
        }
        struct Interview: Decodable {
            let mock: Progress.MockInterview
            let list: Int
            let seed: Int
            let opening: [String]
            let next: Int?
        }
        struct Target: Decodable {
            let difficulty: Mock.Difficulty
            let current: Mock.Target
            let score: Double
            let next: Mock.Target
        }
        struct Score: Decodable {
            let scores: [Double]?
            let average: Double?
            let score: Double?
            let text: String
        }
        struct Lists: Decodable {
            let drills: [String: Progress.DrillRecord]
            let starred: [String: Bool]
        }
        let bank: String
        let roles: [String]
        let lists: [Lists]
        let startTargets: [String: Mock.Target]
        let words: [Words]
        let sources: [Source]
        let pools: [Pool]
        let picks: [Pick]
        let interviews: [Interview]
        let targets: [Target]
        let scores: [Score]
    }

    static func golden() throws -> Golden { try MetaOrderGoldens.load(Golden.self, "mock") }

    /// mulberry32, as the goldens script seeds its picks.
    static func rng(_ seed: Int) -> () -> Double {
        var s = UInt32(truncatingIfNeeded: seed)
        return {
            s = s &+ 0x6d2b79f5
            var t = (s ^ (s >> 15)) &* (1 | s)
            t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
            return Double(t ^ (t >> 14)) / 4_294_967_296
        }
    }

    /// The bank in the goldens' order (every topic's questions in topic order), and its indexes.
    static func bank(_ catalog: Catalog) -> [Question] {
        catalog.chapters.flatMap { catalog.topicQuestions[$0.name] ?? [] }
    }

    static func indexes(_ s: String) -> [Int] { s.split(separator: " ").map { Int($0)! } }

    static func ix(_ xs: [Question], _ index: [String: Int]) -> String {
        xs.map { String(index[$0.id]!) }.joined(separator: " ")
    }

    static func lists(_ g: Golden, _ i: Int) -> Mock.Lists {
        Mock.Lists(drills: g.lists[i].drills, starred: g.lists[i].starred)
    }

    @Test func theBankAndRolesAreTheGoldens() async throws {
        let catalog = try await ContentStore.shared.content()
        let g = try Self.golden()
        #expect(Self.bank(catalog).map(\.number).joined(separator: " ") == g.bank)
        #expect(g.roles == Curriculum.ROLES)
        #expect(g.lists.count == 4)
        #expect(g.lists[0].drills.isEmpty && !g.lists[1].drills.isEmpty)
        for d in Mock.Difficulty.allCases {
            #expect(Mock.startTarget(d) == g.startTargets[d.rawValue])
        }
    }

    @Test func theSetupInWordsMatchesTheWeb() throws {
        let g = try Self.golden()
        #expect(g.words.count > 900)
        for w in g.words {
            if let seconds = w.seconds { #expect(Mock.answerSeconds(w.setup) == seconds) }
            #expect(Mock.setupLine(w.setup) == w.line)
            #expect(Mock.setupSentence(w.setup, w.role) == w.sentence)
            let length = Mock.lengthLabel(w.setup)
            #expect(length.label == w.length.label && length.detail == w.length.detail, "\(w.setup)")
            let shape = Mock.shapeOf(w.setup)
            #expect(shape.rounds == w.shape.rounds && shape.perRound == w.shape.perRound, "\(w.setup)")
        }
    }

    @Test func everySourcesQuestionsMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let g = try Self.golden()
        let index = Dictionary(uniqueKeysWithValues: Self.bank(catalog).enumerated().map { ($1.id, $0) })
        // Both sources with questions and empty ones (a disabled option, M-16).
        #expect(g.sources.contains { $0.questions.isEmpty } && g.sources.contains { !$0.questions.isEmpty })
        for s in g.sources {
            let got = Mock.sourceQuestions(s.source, s.role, Self.lists(g, s.list), s.topics, in: catalog)
            #expect(Self.ix(got, index) == s.questions, "\(s.role) \(s.source) \(s.list) \(s.topics ?? [])")
        }
    }

    @Test func interviewPoolsMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let g = try Self.golden()
        let index = Dictionary(uniqueKeysWithValues: Self.bank(catalog).enumerated().map { ($1.id, $0) })
        #expect(g.pools.contains { $0.toppedUp > 0 } && g.pools.contains { $0.toppedUp == 0 })
        for p in g.pools {
            let got = Mock.interviewPool(p.setup, p.role, Self.lists(g, p.list), in: catalog)
            #expect(Self.ix(got.pool, index) == p.pool, "\(p.role) \(p.setup)")
            #expect(Self.ix(got.own, index) == p.own, "\(p.role) \(p.setup)")
            #expect(got.toppedUp == p.toppedUp, "\(p.role) \(p.setup)")
        }
    }

    @Test func seededPicksMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let g = try Self.golden()
        let bank = Self.bank(catalog)
        let ids = { (s: String) in Set(Self.indexes(s).map { bank[$0].id }) }
        for p in g.picks {
            let pool = Self.indexes(g.pools[p.pool].pool).map { bank[$0] }
            let x = Mock.pickNext(
                pool: pool, used: ids(p.used), role: p.role, target: p.target, mix: p.mix, slot: p.slot,
                perRound: p.perRound, preferred: p.preferred.map(ids), random: Self.rng(p.seed), in: catalog
            )
            #expect(x?.id == p.picked.map { bank[$0].id }, "seed \(p.seed)")
        }
    }

    @Test func theNextQuestionOfAnInterviewMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let g = try Self.golden()
        let bank = Self.bank(catalog)
        #expect(g.interviews.contains { $0.next == nil } && g.interviews.contains { $0.next != nil })
        for i in g.interviews {
            let lists = Self.lists(g, i.list)
            #expect(i.mock.rounds.indices.map { Mock.roundOpening(i.mock, $0) } == i.opening, "\(i.mock.id)")
            let next = Mock.nextQuestion(i.mock, i.mock.role, lists, random: Self.rng(i.seed), in: catalog)
            #expect(next?.question.id == i.next.map { bank[$0].id }, "\(i.mock.id)")
            // The wording is random on both sides: one of the question's, never the one asked last.
            if let next {
                let wordings = [next.question.q] + (next.question.variants ?? [])
                #expect(wordings.contains(next.asked))
                if wordings.count > 1, let last = lists.drills[next.question.id]?.asked?.last {
                    #expect(next.asked != last)
                }
            }
        }
    }

    @Test func adaptiveDifficultyMatchesTheWeb() throws {
        let g = try Self.golden()
        for t in g.targets {
            #expect(Mock.nextTarget(t.difficulty, t.current, t.score) == t.next, "\(t.difficulty) \(t.current) \(t.score)")
        }
    }

    @Test func scoresReadAsTheWebsDo() throws {
        let g = try Self.golden()
        for s in g.scores {
            if let scores = s.scores {
                #expect(Mock.average(scores) == s.average, "\(scores)")
                #expect(Mock.outOf(Mock.average(scores)) == s.text, "\(scores)")
            } else {
                #expect(Mock.outOf(s.score) == s.text, "\(s.score ?? -1)")
            }
        }
    }

    @Test func aStartedMockIsARecordTheStoreKeeps() async throws {
        let catalog = try await ContentStore.shared.content()
        var setup = Mock.DEFAULT_SETUP
        setup.length = .superday
        setup.count = 23
        setup.whole = true
        let m = Mock.startMock(setup, Self.ib, Self.empty, in: catalog)
        #expect(m.target == "medium" && !m.done && m.rounds.count == 1)
        #expect(Mock.Setup(m.setup) == setup)
        #expect(Progress.checked(m) == m)
        let current = try #require(m.current)
        #expect(m.rounds[0].turns[0].text == "Hi, thanks for coming in. Let's get started. \(current.asked)")
    }

    @Test func aFormatAsksItsScriptAndEditingASettingMakesItAStandardInterview() async throws {
        let catalog = try await ContentStore.shared.content()
        var setup = Mock.DEFAULT_SETUP
        setup.mix = .behavioral
        setup.format = .coffeeChat
        setup.count = 4
        #expect(Mock.answerSeconds(setup) == 90 && Mock.answerSeconds(Mock.DEFAULT_SETUP) == 120)
        let m = Mock.startMock(setup, Self.ib, Self.empty, in: catalog)
        #expect(m.rounds[0].turns[0].text.hasPrefix(Mock.FORMATS[.coffeeChat]!.opening))
        #expect(m.current?.number == "BEH-2" && m.current?.at == m.startedAt)
        #expect(Mock.Setup(m.setup).format == .coffeeChat)
        var edited = setup
        edited.difficulty = .advanced
        #expect(MockCoordinatorModel.edited(edited, setup).format == nil)
        #expect(MockCoordinatorModel.edited(setup, setup).format == .coffeeChat)
    }

    @Test func aLegacyDifficultyReadsAsStandard() {
        let stored = Progress.MockInterview.Setup(
            mix: "full", topics: [], source: "all", difficulty: "mixed", length: "interview", count: nil, whole: nil
        )
        #expect(Mock.Setup(stored).difficulty == .standard)
        #expect(Mock.Setup(stored).stored.difficulty == "standard")
    }
}
