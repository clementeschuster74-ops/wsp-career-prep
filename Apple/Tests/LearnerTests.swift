import Foundation
import Testing
@testable import WSPPrep

/// The student model (src/data/learner.ts, learnerSchema.ts): its JSON against the web's own for the
/// students the other goldens were built from (next-step.json's cases, and drill-ai.json /
/// session-ai.json, whose every body carries the model of a new Investment Banking student who has
/// written one note), and the ordered JSON it is written in.
struct LearnerTests {
    /// The model's text read back as a value, to compare with a fixture's (key order aside; the body
    /// text test in NextStepTests pins the order).
    static func value(_ model: OrderedJSON) -> AIReplies.JSONValue {
        try! JSONDecoder().decode(AIReplies.JSONValue.self, from: Data(model.text.utf8))
    }

    /// Whether the model is the golden's, leaving out `conceptsUnderstood`, which follows Focus's
    /// "understood by the latest evidence" rule (focus.ts), a port another owner is landing.
    static func same(_ model: OrderedJSON, _ golden: AIReplies.JSONValue) -> Bool {
        guard case .object(var mine) = value(model), case .object(var web) = golden else { return false }
        mine["conceptsUnderstood"] = nil
        web["conceptsUnderstood"] = nil
        return mine == web
    }

    /// A text with its `conceptsUnderstood` value blanked, for the same reason.
    static func withoutConcepts(_ text: String) -> String {
        text.replacing(#/"conceptsUnderstood":"[^"]*"/#, with: "\"conceptsUnderstood\":\"\"")
    }

    /// The day the AI goldens fix the clock at: 2026-10-15 12:00 UTC.
    static let NOW: Double = 1_792_065_600_000

    /// What drill-ai.json and session-ai.json's students have: a note written just now on
    /// "acc-statements-002" (ACC-21), logged.
    static func noted() -> Progress.State {
        var progress = Progress.State()
        progress.notes["acc-statements-002"] = "Synthetic note: start from net income."
        progress.log = [Progress.Activity(at: NOW, type: .note, id: "acc-statements-002", set: nil)]
        return progress
    }

    /// The learner in the first case's request body of drill-ai.json (under `attempts`) or
    /// session-ai.json.
    static func goldenLearner(_ name: String) throws -> AIReplies.JSONValue {
        let file = try MetaOrderGoldens.load(AIReplies.JSONValue.self, name)
        guard case .object(let top) = file, case .array(let cases)? = top["cases"], case .object(let first)? = cases.first else {
            throw CocoaError(.coderReadCorrupt)
        }
        var body = first["body"]
        if case .array(let attempts)? = first["attempts"], case .object(let attempt)? = attempts.first { body = attempt["body"] }
        guard case .object(let fields)? = body, let learner = fields["learner"] else { throw CocoaError(.coderReadCorrupt) }
        return learner
    }

    @Test func aNewStudentWhoWroteANoteMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let model = Learner.learnerModel(
            role: "Investment Banking", progress: Self.noted(), goals: GoalsStore.DEFAULT, now: Self.NOW, in: catalog
        )
        #expect(Self.same(model, try Self.goldenLearner("drill-ai")))
        // Bands and counts, never scores; nothing that names the student.
        #expect(model.text.contains("\"recent\":[{\"daysAgo\":0,\"did\":\"wrote a note on ACC-21\"}]"))
        #expect(model["name"] == nil)
        #expect(Learner.check(model) != nil)
    }

    @Test func aNewStudentWithNothingSavedMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let model = Learner.learnerModel(
            role: "Investment Banking", progress: Progress.State(), goals: GoalsStore.DEFAULT, now: Self.NOW, in: catalog
        )
        #expect(Self.same(model, try Self.goldenLearner("session-ai")))
    }

    @Test func theKeysComeInTheWebsOrder() async throws {
        let catalog = try await ContentStore.shared.content()
        var goals = GoalsStore.DEFAULT
        goals.bank = "Lazard"
        let model = Learner.learnerModel(role: "Private Equity", progress: Progress.State(), goals: goals, now: Self.NOW, in: catalog)
        guard case .object(let entries) = model else {
            Issue.record("not an object")
            return
        }
        #expect(entries.map(\.key) == [
            "role", "today", "interviewDate", "daysToInterview", "bank", "weeklyGoal", "practicedThisWeek", "questions",
            "level", "average", "ready", "path", "topics", "weakConcepts", "conceptsUnderstood", "study", "mocks",
            "streak", "daysSinceLastPractice", "last7Days", "studyPlan", "placementTest", "recent",
        ])
        #expect(model["bank"] == .string("Lazard"))
    }

    // MARK: Ordered JSON

    @Test func orderedJSONWritesWhatJSONStringifyWrites() {
        let json: OrderedJSON = .obj([
            "b": .int(2),
            "a": .array([.null, .bool(true), .string("tab\t quote\" slash\\ / é 𝄞 \u{01}")]),
        ])
        #expect(json.text == "{\"b\":2,\"a\":[null,true,\"tab\\t quote\\\" slash\\\\ / é 𝄞 \\u0001\"]}")
        #expect(json.length == json.text.utf16.count)
        // An existing key keeps its place when assigned (a spread, then a later key of that name);
        // a new one goes last; nil removes.
        var o = json
        o["b"] = .int(3)
        o["c"] = .null
        #expect(o.text.hasPrefix("{\"b\":3,\"a\":"))
        #expect(o.text.hasSuffix(",\"c\":null}"))
        o["b"] = nil
        #expect(o["b"] == nil)
        #expect(o.text.hasPrefix("{\"a\":"))
    }

    @Test func trimmingKeepsTheFirstEntries() {
        var o: OrderedJSON = .obj(["xs": .array([.int(1), .int(2), .int(3)]), "n": .int(1)])
        Learner.trim(&o, "xs", 2)
        Learner.trim(&o, "missing", 2)
        Learner.trim(&o, "n", 2)
        #expect(o.text == "{\"xs\":[1,2],\"n\":1}")
    }

    /// learnerSchema.ts: a plain JSON object of at most 8,000 characters, nested at most 5 deep.
    @Test func checkLearnerKeepsTheServersLimits() {
        #expect(Learner.check(.obj([:])) != nil)
        #expect(Learner.check(.array([])) == nil)
        #expect(Learner.check(.string("x")) == nil)
        let fits: OrderedJSON = .obj(["s": .string(String(repeating: "x", count: Learner.MAX_LEARNER_CHARS - 8))])
        #expect(fits.length == Learner.MAX_LEARNER_CHARS)
        #expect(Learner.check(fits) != nil)
        #expect(Learner.check(.obj(["s": .string(String(repeating: "x", count: Learner.MAX_LEARNER_CHARS - 7))])) == nil)
        func nested(_ depth: Int) -> OrderedJSON {
            depth == 1 ? .obj([:]) : .obj(["k": nested(depth - 1)])
        }
        #expect(Learner.check(nested(5)) != nil)
        #expect(Learner.check(nested(6)) == nil)
    }
}
