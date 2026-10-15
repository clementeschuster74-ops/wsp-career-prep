import Foundation
import Testing
@testable import WSPPrep

/// The pure parts of GoalsStore (src/lib/goals.ts) and LearnerStore (src/lib/learner.ts) against
/// the web code's outputs (wave1-stores.json): saved values as the web's `load()` reads them at
/// import, the days to the interview and its line around daylight-saving and month roll-overs in
/// the zone the test runs in, and names cleaned and split into characters. Nothing here touches
/// UserDefaults.
struct StoresGoldenTests {
    struct Golden: Decodable {
        struct Goals: Decodable {
            struct Read: Decodable {
                let interviewDate: String?
                let bank: String
                let weeklyGoal: Int
            }
            let text: String?
            let goals: Read
        }
        struct Learner: Decodable {
            let text: String?
            let learner: LearnerStore.Learner
        }
        let MAX_BANK: Int
        let NAME_MAX: Int
        let goals: [Goals]
        /// Time zone → [date, bank, now, daysUntil, interviewLine].
        let interview: [String: [[AIReplies.JSONValue]]]
        /// [name, cleaned].
        let cleanName: [[String]]
        /// [text, [grapheme]].
        let graphemes: [[AIReplies.JSONValue]]
        let learners: [Learner]
    }

    @Test func savedGoalsReadAsOnTheWeb() throws {
        let golden = try Wave1Goldens.load(Golden.self, "stores")
        #expect(GoalsStore.MAX_BANK == golden.MAX_BANK)
        #expect(GoalsStore.WEEKLY_GOALS == PlanSchema.WEEKLY_GOALS)
        #expect(golden.goals.count > 15)
        for g in golden.goals {
            let read = GoalsStore.read(g.text)
            #expect(read.interviewDate == g.goals.interviewDate, "\(g.text.debugDescription)")
            #expect(Wave1Goldens.same(read.bank, g.goals.bank), "\(g.text.debugDescription)")
            #expect(read.weeklyGoal == g.goals.weeklyGoal, "\(g.text.debugDescription)")
        }
    }

    @Test(.enabled(if: Wave1Goldens.zoneCovered, "the goldens cover this time zone"))
    func interviewDaysAndLineMatchTheWebInThisTimeZone() throws {
        let golden = try Wave1Goldens.load(Golden.self, "stores")
        let rows = try #require(Wave1Goldens.zone(golden.interview))
        #expect(rows.count > 50)
        for row in rows {
            guard case .string(let date) = row[0], case .string(let bank) = row[1], case .number(let now) = row[2],
                  case .number(let days) = row[3], case .string(let line) = row[4]
            else {
                Issue.record("bad row \(row)")
                continue
            }
            #expect(GoalsStore.daysUntil(date, now) == Int(days), "\(date) at \(now)")
            #expect(GoalsStore.interviewLine(date, bank, now) == line, "\(date) at \(now)")
        }
    }

    @Test func namesCleanAndSplitAsOnTheWeb() throws {
        let golden = try Wave1Goldens.load(Golden.self, "stores")
        #expect(LearnerStore.NAME_MAX == golden.NAME_MAX)
        for pair in golden.cleanName {
            #expect(Wave1Goldens.same(LearnerStore.cleanName(pair[0]), pair[1]), "\(pair[0].debugDescription)")
        }
        for row in golden.graphemes {
            guard case .string(let text) = row[0], case .array(let parts) = row[1] else {
                Issue.record("bad row \(row)")
                continue
            }
            let web = parts.compactMap { part -> String? in if case .string(let s) = part { s } else { nil } }
            #expect(Wave1Goldens.same(LearnerStore.graphemes(text), web), "\(text.debugDescription)")
        }
    }

    /// The store's `load()`: a saved value that doesn't decode is no name, not declined.
    @Test func savedLearnersReadAsOnTheWeb() throws {
        let golden = try Wave1Goldens.load(Golden.self, "stores")
        #expect(golden.learners.count > 10)
        for g in golden.learners {
            let read = g.text.flatMap { try? JSONDecoder().decode(LearnerStore.Learner.self, from: Data($0.utf8)) }
                ?? LearnerStore.Learner(name: "", declined: false)
            #expect(Wave1Goldens.same(read.name, g.learner.name) && read.declined == g.learner.declined, "\(g.text.debugDescription)")
        }
    }
}
