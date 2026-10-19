import Foundation
import Testing
@testable import WSPPrep

/// Parity with src/components/report/ReportCard.tsx and its ReportCard.test.tsx: the Progress page's
/// greeting, Your level (level, ladder fills, goal line, gauges), Weak spots, every By topic row and
/// the recommended next step (the rules' first with no AI, the AI's pick with its reason), against
/// the web's rendered page for an empty student, the reviewers' demo progress for several roles and
/// depths, and a student at the goal (Apple/scripts/goldens/report-card.json, written by
/// report-card.goldens.tsx).
struct ReportCardViewTests {
    /// The steps Home's Up next offers (the unfinished items of the current path stage).
    static func upNext(_ role: String, _ progress: Progress.State, in catalog: Catalog) -> [NextStep.Step] {
        let r = Readiness.readiness(role, progress, in: catalog)
        let here = ReadyPath.currentStage(ReadyPath.stages(r, progress.drills))
        return NextStep.candidates(here, here.map { ReadyPath.stageItems($0.id, r, progress.drills, in: catalog) } ?? [], in: catalog)
    }

    struct Golden: Decodable {
        struct Rung: Decodable {
            let label: String
            let current: Bool
            let width: String
        }
        struct Gauge: Decodable {
            let label: String
            let value: String
            let detail: String
        }
        struct Weak: Decodable {
            let note: String
            let rows: [String]
        }
        struct Action: Decodable {
            let label: String
            let name: String
        }
        struct Topic: Decodable {
            let topic: String
            let level: String
            let count: String
            let concepts: String?
            let avg: String?
            let goal: String?
            let action: Action?
            let done: String?
        }
        struct Next: Decodable {
            let texts: [String]
            let button: String
        }
        struct Scenario: Decodable {
            let label: String
            let role: String
            let name: String
            let backup: String
            let greeting: String
            let subline: String
            let level: String
            let ladder: [Rung]
            let goal: String
            let gauges: [Gauge]
            let weak: Weak
            let topicsNote: String
            let topics: [Topic]
            let next: Next
        }
        struct AI: Decodable {
            let pickId: String
            let reason: String
            let ruleTitle: String
            let texts: [String]
            let button: String
        }
        let scenarios: [Scenario]
        let ai: AI
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/report-card.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    @Test func goldensCoverEveryState() throws {
        let golden = try Self.golden()
        let topics = golden.scenarios.flatMap(\.topics)
        // New and returning, every level cell, a dash and a figure, an action and Done, both weak-spot
        // copies, and the goal reached.
        #expect(golden.scenarios.contains { $0.greeting.hasPrefix("Welcome back") })
        #expect(golden.scenarios.contains { !$0.greeting.hasPrefix("Welcome back") })
        #expect(topics.contains { $0.level == "Not graded" })
        #expect(topics.contains { $0.level == "Not tested" })
        #expect(topics.contains { $0.level == "Managing Director" })
        #expect(topics.contains { $0.avg == nil } && topics.contains { $0.avg != nil })
        #expect(topics.contains { $0.action == nil } && topics.contains { $0.action != nil })
        #expect(golden.scenarios.contains { $0.weak.rows.isEmpty } && golden.scenarios.contains { !$0.weak.rows.isEmpty })
        #expect(golden.scenarios.contains { $0.goal.contains("You’ve reached it") })
    }

    @Test func matchesTheWebsRenderedPage() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        for s in golden.scenarios {
            let at = s.label
            let progress = try Progress.readBackup(s.backup, in: catalog).progress
            let card = Readiness.reportCard(s.role, progress.drills, in: catalog)
            let weak = WeakLessons.useWeakLessons(progress, in: catalog)
            let returning = ReportCardRules.returning(progress)
            let first = ReportCardRules.firstName(Student.studentName(s.name))

            // The greeting.
            #expect(ReportCardRules.greeting(returning: returning, first: first) == s.greeting, "\(at)")
            #expect(ReportCardRules.subline(returning: returning) == s.subline, "\(at)")

            // Your level.
            let m = card.overall
            #expect(m.level.rawValue == s.level, "\(at)")
            #expect(Readiness.LEVELS.map(\.rawValue) == s.ladder.map(\.label), "\(at)")
            for (i, rung) in s.ladder.enumerated() {
                #expect("\(ReportCardRules.ladderFill(i, index: m.levelIndex, progress: m.progress))%" == rung.width, "\(at) rung \(i)")
                #expect((i == m.levelIndex) == rung.current, "\(at) rung \(i)")
            }
            #expect(ReportCardRules.goalLine(m) == s.goal, "\(at)")
            #expect(s.gauges.map(\.label) == ["Coverage", "Strength"])
            #expect(ReportCardRules.coverage(m) == s.gauges[0].value, "\(at)")
            #expect(ReportCardRules.coverageDetail(m) == s.gauges[0].detail, "\(at)")
            #expect(ReportCardRules.strength(m) == s.gauges[1].value, "\(at)")
            #expect(ReportCardRules.STRENGTH_DETAIL == s.gauges[1].detail, "\(at)")

            // Weak spots.
            #expect(ReportCardRules.weakNote(any: !weak.isEmpty) == s.weak.note, "\(at)")
            #expect(weak.map { $0.concepts.joined(separator: " · ") } == s.weak.rows, "\(at)")

            // By topic.
            #expect(ReportCardRules.topicsNote == s.topicsNote)
            #expect(card.topics.map(\.topic) == s.topics.map(\.topic), "\(at)")
            for (t, w) in zip(card.topics, s.topics) {
                let row = "\(at) \(w.topic)"
                #expect(ReportCardRules.levelText(t).text == w.level, "\(row)")
                #expect(ReportCardRules.countText(t) == w.count, "\(row)")
                #expect(ReportCardRules.conceptsText(ReportCardRules.concepts(t.topic, progress, in: catalog)) == w.concepts, "\(row)")
                #expect(ReportCardRules.average(t) == w.avg, "\(row)")
                #expect((ReportCardRules.started(t) ? ReportCardRules.toGoal(t) : nil) == w.goal, "\(row)")
                let action = NextStep.topicAction(t)
                #expect(action?.label == w.action?.label, "\(row)")
                #expect(action.map { "\($0.label): \(t.topic)" } == w.action?.name, "\(row)")
                #expect((action == nil ? "Done" : nil) == w.done, "\(row)")
            }

            // Without the AI, the rules' first step, with no reason.
            let steps = Self.upNext(s.role, progress, in: catalog)
            let chosen = try #require(ReportCardRules.recommended(steps, pickId: nil, reason: nil))
            #expect(chosen.reason == nil)
            #expect([chosen.step.title, chosen.step.detail] == s.next.texts, "\(at)")
            #expect(chosen.step.action.label == s.next.button, "\(at)")
        }
    }

    /// ReportCard.test.tsx: the rule-based step until the AI answers, then the AI's pick with its
    /// reason under it.
    @Test func theAIsPickReplacesTheRulesStep() async throws {
        let catalog = try await ContentStore.shared.content()
        let ai = try Self.golden().ai
        let progress = Progress.State()
        let card = Readiness.reportCard("Investment Banking", progress.drills, in: catalog)
        let weak = WeakLessons.useWeakLessons(progress, in: catalog)
        let steps = Self.upNext("Investment Banking", progress, in: catalog)

        let rule = try #require(ReportCardRules.recommended(steps, pickId: nil, reason: nil))
        #expect(rule.step.title == ai.ruleTitle)

        let picked = try #require(ReportCardRules.recommended(steps, pickId: ai.pickId, reason: ai.reason))
        #expect(picked.reason == ai.reason)
        #expect([picked.step.title, picked.step.detail, "\(ai.reason) · Picked by AI"] == ai.texts)
        #expect(picked.step.action.label == ai.button)

        // A pick that names no offered step, or comes without a reason, leaves the rules' step.
        #expect(ReportCardRules.recommended(steps, pickId: "nope", reason: ai.reason)?.step.id == steps.first?.id)
        #expect(ReportCardRules.recommended(steps, pickId: ai.pickId, reason: nil)?.reason == nil)
    }

    @Test func firstNameIsTheTextBeforeTheFirstSpace() {
        #expect(ReportCardRules.firstName("Mary Ann Lee") == "Mary")
        #expect(ReportCardRules.firstName("Cher") == "Cher")
        #expect(ReportCardRules.firstName("") == "")
    }
}
