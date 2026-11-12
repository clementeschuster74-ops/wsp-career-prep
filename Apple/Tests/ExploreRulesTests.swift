import Foundation
import Testing
@testable import WSPPrep

/// What Explore's tiles say: each comes from its store's own values, and an empty store says so.
@MainActor
struct ExploreRulesTests {
    private static let day: Double = 86_400_000

    private func resume(_ id: String, updated: String, kind: String = "") -> JSONValue {
        var fields: [String: JSONValue] = ["id": .string(id), "title": .string("Title \(id)"), "updatedAt": .string(updated)]
        if !kind.isEmpty { fields["kind"] = .string(kind) }
        return .object(fields)
    }

    private func app(_ firm: String, stage: ApplicationStage = .applied, opens: String? = nil, closes: String? = nil) -> JobApplication {
        JobApplication(
            id: firm, firm: firm, program: .sa2028, role: "", stage: stage, opens: opens, closes: closes, lastYear: nil,
            applied: nil, latest: "", locations: "", coverLetter: nil, link: "", notes: "", starred: false, updated: 0
        )
    }

    private func item(_ id: String, done: Bool) -> ReadyPath.Item {
        ReadyPath.Item(id: id, title: id, detail: "", task: "", to: "/path", target: .mock(start: nil), done: done)
    }

    // MARK: Resume Builder

    @Test func noResumeOfTheirOwnAsksForOne() {
        let examples = [resume("demo-1", updated: "2026-10-02T00:00:00Z")]
        #expect(ExploreRules.shownResume([], defaultID: nil) == nil)
        #expect(ExploreRules.shownResume(examples, defaultID: "demo-1") == nil)
        #expect(ExploreRules.noResume == "Upload your resume to check it and tailor it to a job.")
    }

    @Test func oneOwnResumeShowsWhenItWasEdited() throws {
        let mine = resume("r1", updated: "2026-10-01T12:00:00Z")
        let all = [resume("demo-1", updated: "2026-11-01T00:00:00Z"), mine]
        let shown = try #require(ExploreRules.shownResume(all, defaultID: nil))
        #expect(shown.nodeID == "r1")
        #expect(ExploreRules.resumeLines(shown, in: all) == ["Edited Oct 1, 2026"])
    }

    @Test func theDefaultLeadsElseTheLatestEdit() {
        let all = [resume("old", updated: "2026-09-01T00:00:00Z"), resume("new", updated: "2026-10-01T00:00:00Z")]
        #expect(ExploreRules.shownResume(all, defaultID: nil)?.nodeID == "new")
        #expect(ExploreRules.shownResume(all, defaultID: "old")?.nodeID == "old")
        // A default that isn't there any more falls back to the latest.
        #expect(ExploreRules.shownResume(all, defaultID: "gone")?.nodeID == "new")
    }

    @Test func tailoredCopiesAreCountedInWords() {
        let base = resume("r1", updated: "2026-10-01T12:00:00Z")
        let one = [base, resume("t1", updated: "2026-09-01T00:00:00Z", kind: "tailored")]
        let two = one + [resume("t2", updated: "2026-09-02T00:00:00Z", kind: "tailored")]
        #expect(ExploreRules.resumeLines(base, in: one) == ["Edited Oct 1, 2026", "1 tailored for a job"])
        #expect(ExploreRules.resumeLines(base, in: two) == ["Edited Oct 1, 2026", "2 tailored for jobs"])
    }

    // MARK: Applications

    @Test func applicationsCountWhatIsTracked() {
        #expect(ExploreRules.applications(0) == .init(number: nil, words: "No applications yet"))
        #expect(ExploreRules.applications(1) == .init(number: 1, words: "tracked"))
        #expect(ExploreRules.applications(12) == .init(number: 12, words: "tracked"))
    }

    @Test func theNextDateIsTheSoonestAheadAsHomeWritesIt() {
        let now = Progress.now()
        func inDays(_ n: Int) -> String { Activity.dayKey(now + Double(n) * Self.day) }
        #expect(ExploreRules.nextDate([], now: now) == nil)
        // No date ahead: nothing to say.
        #expect(ExploreRules.nextDate([app("Lazard"), app("Evercore", closes: inDays(-3))], now: now) == nil)
        let apps = [
            app("Morgan Stanley", opens: inDays(20)),
            app("Goldman Sachs", closes: inDays(9)),
            // At an interview stage Home shows the stage, not a date.
            app("Centerview", stage: .superday, closes: inDays(2)),
        ]
        #expect(ExploreRules.nextDate(apps, now: now) == "Goldman Sachs · Closes in 9 days")
        #expect(ExploreRules.nextDate([app("Lazard", opens: inDays(1))], now: now) == "Lazard · Opens tomorrow")
    }

    // MARK: Networking

    @Test func contactsCountWithTheRightNoun() {
        #expect(ExploreRules.contacts(0) == .init(number: nil, words: "No contacts yet"))
        #expect(ExploreRules.contacts(1) == .init(number: 1, words: "contact"))
        #expect(ExploreRules.contacts(7) == .init(number: 7, words: "contacts"))
    }

    // MARK: Your path

    @Test func pathAtTheStart() {
        let items = (1...4).map { item("s\($0)", done: false) }
        let steps = ExploreRules.pathSteps(items)
        #expect(steps.line == "0 of 4 steps done")
        #expect(steps.fill == 0)
        let offered = [NextStep.Step(id: "path:s1", title: "Your Story", detail: "", action: .init(label: "Continue", to: "/path"))]
        #expect(ExploreRules.nextStep(offered, pick: nil) == "Next: Your Story")
    }

    @Test func pathMidwayFollowsPathsPick() {
        let items = [item("a", done: true), item("b", done: true), item("c", done: false), item("d", done: false)]
        let steps = ExploreRules.pathSteps(items)
        #expect(steps.line == "2 of 4 steps done")
        #expect(steps.fill == 0.5)
        let offered = ["c", "d"].map { NextStep.Step(id: "path:\($0)", title: "Step \($0)", detail: "", action: .init(label: "Continue", to: "/path")) }
        #expect(ExploreRules.nextStep(offered, pick: "path:d") == "Next: Step d")
        // A pick that isn't offered any more: the first, as Path's Start.
        #expect(ExploreRules.nextStep(offered, pick: "path:z") == "Next: Step c")
        // Every step done: no next.
        #expect(ExploreRules.nextStep([], pick: nil) == nil)
        #expect(ExploreRules.pathSteps([]).fill == 0)
    }

    // MARK: Books

    @Test func booksSayTheBooksPagesWords() {
        #expect(ExploreRules.noBooks == "No books loaded")
    }
}
