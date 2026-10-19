import Foundation
import Testing
@testable import WSPPrep

/// CoachContext (src/lib/coachContext.ts) against the web code's own text (coach-context.json):
/// a new student in every role and depth, the web test's student, an own question with a current
/// study plan and Mastered marks, the same plan once it no longer applies, and a student with so
/// much saved that the lists shrink. Each case is built from the progress, goals, name, role,
/// depth and time the web was given. Then coachContext.test.ts's two tests, on those inputs.
struct CoachContextTests {
    struct Golden: Decodable {
        struct Goals: Decodable {
            let interviewDate: String?
            let bank: String
            let weeklyGoal: Int
        }
        struct Case: Decodable {
            let name: String
            let role: String
            let depth: String
            let goals: Goals
            let learner: String
            let now: Double
            let progress: Progress.State
            let text: String
        }
        let MAX_CONTEXT: Int
        let cases: [Case]
    }

    static func context(_ c: Golden.Case, in catalog: Catalog) -> String {
        CoachContext.coachContext(
            progress: c.progress,
            goals: GoalsStore.Goals(interviewDate: c.goals.interviewDate, bank: c.goals.bank, weeklyGoal: c.goals.weeklyGoal),
            learner: LearnerStore.Learner(name: c.learner, declined: false),
            role: c.role,
            depth: c.depth,
            now: c.now,
            in: catalog
        )
    }

    static func golden(_ name: String) throws -> Golden.Case {
        let golden = try MetaOrderGoldens.load(Golden.self, "coach-context")
        return try #require(golden.cases.first { $0.name == name })
    }

    static func read(_ text: String) throws -> Progress.Raw {
        try #require(Progress.parse(Data(text.utf8)))
    }

    @Test func textMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "coach-context")
        #expect(golden.MAX_CONTEXT == CoachContext.MAX_CONTEXT)
        #expect(golden.cases.count == Curriculum.ROLES.count * 2 + 4)
        // With and without a plan that applies, and lists cut down to one entry each to fit.
        let parsed = try golden.cases.map { try Self.read($0.text) }
        #expect(parsed.contains { $0["studyPlan"] == .null })
        #expect(parsed.contains { $0["studyPlan"] != .null })
        #expect(parsed.contains { $0["notPracticedYet"]?.arrayValue?.count == 1 })
        for c in golden.cases {
            let text = Self.context(c, in: catalog)
            #expect(text.utf16.count <= CoachContext.MAX_CONTEXT, "\(c.name)")
            #expect(text == c.text, "\(c.name)")
        }
    }

    @Test func aNewStudentGetsNothingInventedButRealUnpracticedQuestions() async throws {
        let catalog = try await ContentStore.shared.content()
        let c = try Self.read(Self.context(try Self.golden("new Investment Banking focused"), in: catalog))
        #expect(c["name"] == .null)
        #expect(c["bank"] == .null)
        #expect(c["interviewDate"] == .null)
        #expect(c["studyPlan"] == .null)
        #expect(c["markedWeak"] == .array([]))
        #expect(c["lowestScores"] == .array([]))
        #expect(c["starred"] == .array([]))
        let notPracticed = try #require(c["notPracticedYet"]?.arrayValue)
        #expect(!notPracticed.isEmpty)
        let number = try #require(notPracticed.first?["number"]?.stringValue)
        #expect(number.wholeMatch(of: /[A-Z]+-\d+/) != nil)
    }

    @Test func weakMarksScoresStarsAndGoalsComeThroughWithinTheCap() async throws {
        let catalog = try await ContentStore.shared.content()
        let text = Self.context(try Self.golden("alex"), in: catalog)
        #expect(text.utf16.count <= CoachContext.MAX_CONTEXT)
        let c = try Self.read(text)
        #expect(c["name"] == .string("Alex"))
        #expect(c["bank"] == .string("Evercore"))
        #expect(c["interviewDate"] == .string("2099-01-15"))
        #expect(c["weeklyGoal"] == .number(30))
        let weak = try #require(c["markedWeak"]?.arrayValue)
        #expect(weak.count == 1)
        #expect(weak.first?["number"] == .string("EV-1"))
        #expect(weak.first?["lastScore"] == .number(5))
        #expect(weak.first?["question"]?.stringValue?.contains("enterprise value") == true)
        let lowest = try #require(c["lowestScores"]?.arrayValue)
        #expect(!lowest.contains { $0["number"] == .string("EV-1") })
        #expect(lowest.count == 1)
        #expect(c["starred"] == .array([.string("EV-1")]))
    }
}
