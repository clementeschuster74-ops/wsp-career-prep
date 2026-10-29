import Foundation
import Testing
@testable import WSPPrep

/// Drill scoring and coaching as src/data/drill.ts does them. The first four tests are
/// drill.test.ts; the rest pin the module's other outputs to what the web code returns for the same
/// inputs (run against the bundled ACC-5).
struct DrillTests {
    static func acc5() async throws -> Question {
        let catalog = try await ContentStore.shared.content()
        return try #require(catalog.question(number: "ACC-5"))
    }

    static let fullAnswer =
        "Depreciation lowers net income but is not a cash outflow. The cash went out earlier as capex "
        + "in investing. Its only cash effect is the tax shield: D&A times the tax rate."
    static let thinAnswer = "Depreciation lowers net income but is not a cash outflow."
    static let watchOut = #"Watch out: don't say depreciation "creates" cash"#

    // MARK: drill.test.ts

    @Test func hintsComeFromTheFrameworkOrTheFirstTwoKeyPoints() async throws {
        var x = try await Self.acc5()
        x.framework = ["Net income.", "Add back D&A", "Working capital"]
        #expect(Drill.hintsFor(x) == ["Build it in 3 steps. Start with: Net income.", "Next step: Add back D&A."])
        x.framework = nil
        x.keyPoints = ["Watch out: not cash", "It is non-cash.", "Tax shield", "Third"]
        #expect(Drill.hintsFor(x) == ["Make sure you cover this: It is non-cash.", "And this: Tax shield."])
        x.keyPoints = nil
        #expect(Drill.hintsFor(x).isEmpty)
        for t in ["hint", "Hint?", "can I get a hint", "give me a hint please", "any hints"] { #expect(Drill.wantsHint(t)) }
        #expect(!Drill.wantsHint("the hint is in the tax shield"))
    }

    @Test func aHintCapsTheScoreAtAlmostThere() async throws {
        #expect(Drill.outOf10([.hit, .hit], false, nil, true) == 9)
        #expect(Drill.outOf10([.hit, .missed], false, nil, true) == 5)
        let x = try await Self.acc5()
        #expect(Drill.markHinted(Drill.scoreAnswer(x, "x")).hinted == true)
        let full = Drill.scoreAnswer(x, Self.fullAnswer)
        #expect(full.verdict == .ready)
        #expect(Drill.markHinted(full).verdict == .almost)
    }

    @Test func aKeyPointIsCoveredWhenTheAnswerUsesMostOfItsMainTerms() {
        let point = "Depreciation lowers net income but isn’t a cash outflow"
        #expect(Drill.scorePoint(point, "Depreciation lowers net income, but there is no cash outflow") == .hit)
        #expect(Drill.scorePoint(point, "It reduces net income") == .partial)
        #expect(Drill.scorePoint(point, "Because of accounting rules") == .missed)
    }

    @Test func fullReadsStrongThinReadsPartialNonAnswerReadsNonAnswer() async throws {
        let acc5 = try await Self.acc5()
        let full = Drill.scoreAnswer(acc5, Self.fullAnswer)
        #expect(full.verdict == .ready)
        #expect(Drill.qualityOf(full, "x") == .strong)
        let thin = Drill.scoreAnswer(acc5, Self.thinAnswer)
        #expect(Drill.qualityOf(thin, "Depreciation lowers net income") == .partial)
        #expect(Drill.qualityOf(Drill.scoreAnswer(acc5, "idk"), "idk") == .nonAnswer)
    }

    @Test func shortNonAnswersCountAsStuckRealAttemptsDoNot() {
        for t in ["I don't know", "idk", "no idea", "Pass", "I'm stuck", "not sure"] {
            #expect(Drill.isStuck(t), "\(t)")
        }
        for t in [
            "I'm not sure, but I think it's because depreciation is non-cash and gets added back",
            "It reduces net income",
        ] {
            #expect(!Drill.isStuck(t), "\(t)")
        }
    }

    @Test func drillsPickAnyWordingAtRandomNeverTheOneAskedLast() async throws {
        let acc5 = try await Self.acc5()
        let all = [acc5.q] + (acc5.variants ?? [])
        #expect(all.count > 1)
        var seen = Set<String>()
        for _ in 0..<400 { seen.insert(Drill.pickWording(acc5)) }
        // Every wording comes up, the main one included
        #expect(seen.sorted() == all.sorted())
        for _ in 0..<100 { #expect(Drill.pickWording(acc5, [], acc5.q) != acc5.q) }
        for _ in 0..<100 { #expect(Drill.pickWording(acc5, [acc5.q, all[1]]) != all[1]) }
    }

    // MARK: Web outputs for the same inputs

    @Test func keywordsDropTheTrapPrefixStopWordsAndShortWords() async throws {
        let acc5 = try await Self.acc5()
        #expect((acc5.keyPoints ?? []).map(Drill.keywordsOf) == [
            ["depreciation", "lower", "net", "income", "isn", "cash", "outflow"],
            ["cash", "went", "earlier", "capex", "investing"],
            ["cash", "effect", "tax", "shield", "d&a", "rate"],
            ["don", "say", "depreciation", "create", "cash"],
        ])
        #expect(Drill.keywordsOf("WATCH OUT: Don’t mix EV/EBITDA & P/E multiples—use 10% vs $5 ETFs")
            == ["don", "mix", "ebitda", "multiple", "use", "10%", "etf"])
        #expect(Drill.scorePoint("", "x") == .hit)
        #expect(Drill.isWatchOut(Self.watchOut))
        #expect(Drill.isWatchOut("watch OUT:x"))
        #expect(!Drill.isWatchOut("Watch out"))
        #expect(!Drill.isWatchOut(" Watch out: x"))
    }

    @Test func rulesScoreEachMustSayPointAndKeepTheTrapAside() async throws {
        let acc5 = try await Self.acc5()
        let full = Drill.scoreAnswer(acc5, Self.fullAnswer)
        #expect(full.points.map(\.result) == [.hit, .hit, .hit])
        #expect(full.points.map(\.point) == Array((acc5.keyPoints ?? []).prefix(3)))
        #expect(full.watchOut == Self.watchOut)
        #expect(full.by == .rules)
        #expect(full.trapped == nil && full.helped == nil && full.takeaway == nil && full.missed == nil)
        let thin = Drill.scoreAnswer(acc5, Self.thinAnswer)
        #expect(thin.points.map(\.result) == [.hit, .missed, .missed])
        #expect(thin.verdict == .needsWork)

        let helped = Drill.markHelped(Drill.scoreAnswer(acc5, Self.fullAnswer))
        #expect(helped.helped == true && helped.verdict == .needsWork)
        #expect(helped.points == full.points)
    }

    @Test func aiScoresNeedOneResultPerMustSayPoint() async throws {
        let acc5 = try await Self.acc5()
        #expect(Drill.scoreFromAI(acc5, results: [.hit, .partial], notes: [], fellIntoTrap: false) == nil)

        let short = try #require(Drill.scoreFromAI(
            acc5, results: [.hit, .partial, .missed], notes: ["a", "b"], fellIntoTrap: true, takeaway: "", missed: []
        ))
        #expect(short.points.map(\.note) == ["a", "b", nil])
        #expect(short.trapped == true && short.verdict == .almost && short.by == .ai)
        #expect(short.watchOut == Self.watchOut)
        #expect(short.takeaway == nil && short.missed == nil)

        let full = try #require(Drill.scoreFromAI(
            acc5, results: [.hit, .hit, .partial], notes: ["a", "b", "c"], fellIntoTrap: false, takeaway: "T", missed: ["m"]
        ))
        #expect(full.points.map(\.result) == [.hit, .hit, .partial])
        #expect(full.trapped == false && full.verdict == .almost)
        #expect(full.takeaway == "T" && full.missed == ["m"])
    }

    @Test func verdictThresholds() {
        let cases: [([Drill.PointResult], Drill.Verdict)] = [
            ([], .ready),
            ([.hit], .ready),
            ([.partial], .almost),
            ([.hit, .hit, .hit, .hit, .hit, .hit, .partial], .ready),
            ([.hit, .hit, .hit, .partial, .partial, .missed], .almost),
            ([.hit, .missed], .almost),
            ([.partial, .missed, .missed], .needsWork),
        ]
        for (results, verdict) in cases {
            #expect(Drill.verdictOf(results) == verdict, "\(results.map(\.rawValue))")
        }
    }

    @Test func retryAndStuckFollowTheWebPatterns() {
        let retry = ["Again please", "Can I retry?", "one more", "ONE MORE time", "another go", "gains again", "regain", "redone", "one  more"]
        #expect(retry.map(Drill.wantsRetry) == [true, true, true, true, true, true, false, false, false])
        let stuck = [
            "I don't know", "idk", "no idea", "Pass", "I'm stuck", "not sure", "I really dont know", "i do not know",
            "IDK!", "passive", "bypass", "skip it", "one two three four five six seven idk",
            "one two three four five six seven eight idk", "I’m stuck", "",
        ]
        #expect(stuck.map(Drill.isStuck) == [
            true, true, true, true, true, true, true, true, true, false, false, true, true, false, true, false,
        ])
    }

    @Test func relevanceIsTheShareOfWordsAboutTheQuestion() async throws {
        let acc5 = try await Self.acc5()
        #expect(Drill.relevance(acc5, "What is the tax shield on depreciation?") == 1)
        #expect(Drill.relevance(acc5, "What should I wear to the interview?") == 0)
        #expect(Drill.relevance(acc5, "") == 1)
    }

    @Test func coachTurnsExplainRedirectThenHandOff() async throws {
        let acc5 = try await Self.acc5()
        let thin = Drill.scoreAnswer(acc5, Self.thinAnswer)
        let first = "Depreciation reduces net income but doesn't involve any cash outflow in the period; the cash was spent when the asset was purchased and recorded as capex."
        #expect(Drill.coachTurn(acc5, thin, "What is the tax shield on depreciation?", 0) == .init(
            kind: .explain,
            text: "The piece to land here: Its only cash effect is the tax shield: D&A × tax rate. \(first) Want to try the full answer again?"
        ))
        let capex = Drill.CoachTurn(
            kind: .explain,
            text: "The piece to land here: The cash went out earlier, as capex, in investing. \(first) Want to try the full answer again?"
        )
        #expect(Drill.coachTurn(acc5, thin, "Why does capex matter for investing cash?", 0) == capex)
        // Saying nothing is on topic: the first missed point.
        #expect(Drill.coachTurn(acc5, thin, "", 1) == capex)
        #expect(Drill.coachTurn(acc5, thin, "What should I wear to the interview?", 0) == .init(
            kind: .redirect,
            text: "Let's keep this to answering the question well. Is there a part of the answer you'd like to work on?"
        ))
        #expect(Drill.coachTurn(acc5, thin, "What should I wear to the interview?", 1) == .init(
            kind: .handoff,
            text: "We're getting past this one question. I'm here to help you answer it well, but a study session is the place to dig into the bigger topic."
        ))

        let bare = Question(id: "t", number: "T-1", lesson: "l", q: "Q", a: "Only one sentence", keyPoints: [], difficulty: .easy)
        #expect(Drill.coachTurn(bare, Drill.scoreAnswer(bare, ""), "sentence", 0) == .init(
            kind: .explain, text: "Only one sentence Want to try the full answer again?"
        ))
    }

    @Test func explanationSaysTheKeyPointsPlainly() async throws {
        let acc5 = try await Self.acc5()
        #expect(Drill.explainFromKeyPoints(acc5)
            == "Depreciation lowers net income but isn't a cash outflow. The cash went out earlier, as capex, in investing. Its only cash effect is the tax shield: D&A × tax rate.")
        let bare = Question(id: "t", number: "T-1", lesson: "l", q: "Q", a: "A", difficulty: .easy)
        #expect(Drill.explainFromKeyPoints(bare) == ".")
    }

    @Test func scoresRoundTripWithTheWebKeys() throws {
        let score = Drill.DrillScore(
            points: [.init(point: "p", result: .partial)], watchOut: nil, verdict: .needsWork, by: .rules, helped: true
        )
        let json = try #require(String(data: JSONEncoder().encode(score), encoding: .utf8))
        #expect(json.contains(#""verdict":"needs-work""#) && json.contains(#""by":"rules""#) && !json.contains("note"))
        #expect(try JSONDecoder().decode(Drill.DrillScore.self, from: Data(json.utf8)) == score)
    }
}
