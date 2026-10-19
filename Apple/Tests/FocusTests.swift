import Foundation
import Testing
@testable import WSPPrep

/// Focus Areas (src/data/focus.ts): src/data/focus.test.ts ported, then the web code's own outputs
/// (Apple/scripts/goldens/focus.json, written by focus.goldens.ts) for the concept table and seeded
/// drill histories over the bundled bank.
struct FocusTests {
    // MARK: focus.test.ts

    /// A drill result where every point is a hit except those testing `miss`.
    final class History {
        let catalog: Catalog
        var clock = 1.0
        var drills: [String: Progress.DrillRecord] = [:]

        init(_ catalog: Catalog) { self.catalog = catalog }

        @discardableResult
        func drill(_ number: String, _ miss: String? = nil, helped: Bool? = nil) throws -> Question {
            let x = try #require(catalog.question(number: number))
            let points: [Drill.PointResult] = Focus.conceptsOf(x, in: catalog).map { $0 == miss ? .missed : .hit }
            let verdict: Drill.Verdict = points.allSatisfy { $0 == .hit } && helped != true ? .ready : .almost
            let attempt = Progress.Attempt(at: clock, verdict: verdict, points: points, helped: helped)
            clock += 1
            let was = drills[x.id]
            drills[x.id] = Progress.DrillRecord(verdict: verdict, at: attempt.at, attempts: (was?.attempts ?? []) + [attempt])
            return x
        }
    }

    @Test func oneMissIsAQuestionToPracticeTheSameConceptMissedInTwoQuestionsIsWeak() async throws {
        let catalog = try await ContentStore.shared.content()
        let h1 = History(catalog)
        try h1.drill("ACC-5", "depreciation-tax-shield")
        let once = Focus.focusAreas(h1.drills, [:], in: catalog)
        #expect(once.concepts.isEmpty)
        #expect(once.questions.map(\.question.number) == ["ACC-5"])
        // The practice row says why it's there and where to learn what it missed
        #expect(once.questions[0].why == "You covered 2 of 3 key points.")
        #expect(once.questions[0].learn?.concept == "depreciation-tax-shield")

        let h2 = History(catalog)
        try h2.drill("ACC-5", "depreciation-tax-shield")
        try h2.drill("ACC-6", "depreciation-tax-shield")
        let twice = Focus.focusAreas(h2.drills, [:], in: catalog)
        #expect(twice.concepts.map(\.concept.title) == ["Depreciation's tax shield"])
        #expect(twice.concepts[0].missedIn.map(\.number) == ["ACC-6", "ACC-5"])
        // Questions that fell short because of the weak concept show under it, not as practice
        #expect(twice.questions.isEmpty)
    }

    @Test func needingToBeTaughtMakesAConceptWeakTwoHitsInARowClearIt() async throws {
        let catalog = try await ContentStore.shared.content()
        let taught = History(catalog)
        try taught.drill("ACC-5", helped: true)
        #expect(!Focus.focusAreas(taught.drills, [:], in: catalog).concepts.isEmpty)

        let cleared = History(catalog)
        try cleared.drill("ACC-5", "depreciation-tax-shield")
        try cleared.drill("ACC-6", "depreciation-tax-shield")
        try cleared.drill("ACC-4")
        try cleared.drill("ACC-5")
        #expect(Focus.focusAreas(cleared.drills, [:], in: catalog).concepts.isEmpty)
    }

    @Test func aQuestionYouAddStaysUntilYouDrillItInterviewReady() async throws {
        let catalog = try await ContentStore.shared.content()
        let x = try #require(catalog.question(number: "ACC-7"))
        let added = Focus.focusAreas([:], [x.id: 100], in: catalog)
        #expect(added.questions.map(\.source) == [.you])
        let passed = History(catalog)
        try passed.drill("ACC-7")
        passed.drills[x.id]?.at = 200
        #expect(Focus.focusAreas(passed.drills, [x.id: 100], in: catalog).questions.isEmpty)
    }

    @Test func studySessionsFeedInShakyMakesAConceptWeakUnderstoodAfterMissesMeansTestIt() async throws {
        let catalog = try await ContentStore.shared.content()
        let shaky = Focus.focusAreas([:], [:], ["acc-fs-3": ["depreciation-tax-shield": .init(status: .shaky, at: 50)]], in: catalog)
        #expect(shaky.concepts.map(\.concept.id) == ["depreciation-tax-shield"])
        #expect(shaky.concepts.map(\.shaky) == [true])

        let misses = History(catalog)
        try misses.drill("ACC-5", "depreciation-tax-shield")
        try misses.drill("ACC-6", "depreciation-tax-shield")
        let learned = Focus.focusAreas(
            misses.drills, [:], ["acc-fs-3": ["depreciation-tax-shield": .init(status: .understood, at: 10_000)]], in: catalog
        )
        // Still listed until a drill proves it, but marked as learned
        #expect(learned.concepts.first?.learned == true)
        #expect(learned.concepts.first?.shaky == false)
    }

    @Test func aTopicsConceptsCountAsUnderstoodFromAStudySessionOrFromCleanDrills() async throws {
        let catalog = try await ContentStore.shared.content()
        let syllabus = Syllabus.syllabusFor("acc-fs-1", in: catalog).map(\.id)
        #expect(Focus.conceptsUnderstood("acc-fs-1", [:], [:], in: catalog) == .init(understood: 0, total: syllabus.count))

        // Understood in the session's quick check
        let studied = ["acc-fs-1": [syllabus[0]: Progress.SessionMark(status: .understood, at: 1)]]
        #expect(Focus.conceptsUnderstood("acc-fs-1", [:], studied, in: catalog).understood == 1)

        // A clean answer covers the concepts it tests that this topic teaches
        let acc1 = try #require(catalog.question(number: "ACC-1"))
        let tested = Focus.conceptsOf(acc1, in: catalog).filter { syllabus.contains($0) }
        #expect(tested.count > 1)
        let clean = History(catalog)
        try clean.drill("ACC-1")
        #expect(Focus.conceptsUnderstood("acc-fs-1", clean.drills, [:], in: catalog).understood == Set(tested).count)
        // A miss leaves that concept out
        let missed = History(catalog)
        try missed.drill("ACC-1", tested[0])
        #expect(Focus.conceptsUnderstood("acc-fs-1", missed.drills, [:], in: catalog).understood == Set(tested).count - 1)
    }

    @Test func understoodFollowsTheLatestEvidenceAndMovedAttemptsGiveNoConceptCredit() async throws {
        let catalog = try await ContentStore.shared.content()
        let syllabus = Syllabus.syllabusFor("acc-fs-1", in: catalog).map(\.id)
        let acc1 = try #require(catalog.question(number: "ACC-1"))
        let tested = try #require(Focus.conceptsOf(acc1, in: catalog).first { syllabus.contains($0) })
        let studied = { (status: Syllabus.SessionStatus, at: Double) in
            ["acc-fs-1": [tested: Progress.SessionMark(status: status, at: at)]]
        }
        // A session's "understood" counts, and a later miss undoes it
        let covered = Set(Focus.conceptsOf(acc1, in: catalog).filter { syllabus.contains($0) })
        let none = History(catalog)
        #expect(Focus.conceptsUnderstood("acc-fs-1", none.drills, studied(.understood, 1), in: catalog).understood == 1)
        let later = History(catalog)
        try later.drill("ACC-1", tested)
        #expect(Focus.conceptsUnderstood("acc-fs-1", later.drills, studied(.understood, 0.5), in: catalog).understood == covered.count - 1)
        // A later "understood" mark outranks the earlier miss; a later shaky mark undoes a hit
        #expect(Focus.conceptsUnderstood("acc-fs-1", later.drills, studied(.understood, 99), in: catalog).understood == covered.count)
        let hit = History(catalog)
        try hit.drill("ACC-1")
        #expect(Focus.conceptsUnderstood("acc-fs-1", hit.drills, studied(.shaky, 99), in: catalog).understood
            == covered.count - 1)
        // A drill moved from a merged question neither counts for the concept nor lists it as missed
        let moved = History(catalog)
        try moved.drill("ACC-1", tested)
        for id in moved.drills.keys { moved.drills[id]!.attempts![0].from = "acc-merged-001" }
        #expect(Focus.conceptsUnderstood("acc-fs-1", moved.drills, [:], in: catalog).understood == 0)
        #expect(Focus.conceptRecords([tested], moved.drills, in: catalog).first?.standing == .notDrilled)
    }

    // MARK: Goldens

    struct Golden: Decodable {
        struct Concept: Decodable {
            let id: String
            let title: String
            let lessons: [String]
            let topic: String
        }

        struct Weak: Decodable, Equatable {
            let id: String
            let shaky: Bool
            let learned: Bool
            let missedIn: [String]
            let questions: [String]
            let drillSet: [String]
        }

        struct Practice: Decodable, Equatable {
            let number: String
            let source: String
            let at: Double
            let verdict: String?
            let why: String
            let learn: Focus.PracticeQuestion.Learn?
        }

        struct Areas: Decodable {
            let concepts: [Weak]
            let questions: [Practice]
        }

        struct Records: Decodable {
            let ids: [String]
            let records: [Focus.ConceptRecord]
        }

        struct Understood: Decodable {
            let lessons: [String]
            let understood: Int
            let total: Int
        }

        struct Scenario: Decodable {
            let drills: [String: Progress.DrillRecord]
            let focus: [String: Double]
            let sessions: [String: [String: Progress.SessionMark]]
            let focusAreas: Areas
            let conceptRecords: Records
            let understood: [Understood]
        }

        let concepts: [Concept]
        let questionsFor: [String: String]
        let scenarios: [Scenario]
    }

    static func golden() throws -> Golden {
        try MetaOrderGoldens.load(Golden.self, "focus")
    }

    @Test func conceptTableMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(Focus.conceptIDs(in: catalog) == golden.concepts.map(\.id))
        let table = Focus.CONCEPTS(in: catalog)
        for c in golden.concepts {
            let mine = table[c.id]
            #expect(mine?.title == c.title, "\(c.id)")
            #expect(mine?.lessons == c.lessons, "\(c.id)")
            #expect(mine?.topic == c.topic, "\(c.id)")
        }
        for (id, numbers) in golden.questionsFor {
            #expect(Focus.questionsFor(id, in: catalog).map(\.number).joined(separator: " ") == numbers, "\(id)")
        }
    }

    @Test func focusAreasRecordsAndUnderstoodMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(golden.scenarios.count > 0)
        for (n, s) in golden.scenarios.enumerated() {
            let areas = Focus.focusAreas(s.drills, s.focus, s.sessions, in: catalog)
            let weak = areas.concepts.map {
                Golden.Weak(
                    id: $0.concept.id, shaky: $0.shaky, learned: $0.learned, missedIn: $0.missedIn.map(\.number),
                    questions: $0.questions.map(\.number), drillSet: Focus.conceptDrillSet($0).map(\.number)
                )
            }
            #expect(weak == s.focusAreas.concepts, "scenario \(n)")
            let practice = areas.questions.map {
                Golden.Practice(
                    number: $0.question.number, source: $0.source.rawValue, at: $0.at, verdict: $0.verdict?.rawValue,
                    why: $0.why, learn: $0.learn
                )
            }
            #expect(practice == s.focusAreas.questions, "scenario \(n)")
            #expect(Focus.conceptRecords(s.conceptRecords.ids, s.drills, in: catalog) == s.conceptRecords.records, "scenario \(n)")
            for u in s.understood {
                let mine = Focus.conceptsUnderstood(u.lessons, s.drills, s.sessions, in: catalog)
                #expect(mine == .init(understood: u.understood, total: u.total), "scenario \(n) \(u.lessons)")
            }
        }
    }

    /// The "why" line keeps the takeaway's first clause as one sentence, as the web's regex does.
    @Test func whyLineEndsTheFirstClauseWithOnePeriod() {
        #expect(Focus.whyLine("Missed the tax shield: depreciation lowers taxes.") == "Missed the tax shield.")
        #expect(Focus.whyLine("Close, but no bridge,") == "Close, but no bridge.")
        #expect(Focus.whyLine("No terminal value..") == "No terminal value..")
        #expect(Focus.whyLine("Left out the rate.\u{00a0}\u{3000}") == "Left out the rate.")
        #expect(Focus.whyLine("") == ".")
    }
}
