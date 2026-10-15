import Foundation
import Testing
@testable import WSPPrep

/// `weeksUntil`, `checkRequest` and `checkPlan` keep src/data/planSchema.ts's rules. Every expected
/// value was produced by running the web file on the same inputs. `Progress` is written
/// `WSPPrep.Progress` because Foundation has one too.
struct PlanSchemaTests {
    typealias Request = PlanSchema.PlanRequest
    typealias Week = PlanSchema.PlanWeek
    typealias Reply = PlanSchema.PlanReply

    let req = Request(
        role: "Investment Banking", today: "2026-10-09", interviewDate: "2026-10-23", bank: "", weeklyGoal: 10,
        topics: [.init(topic: "Accounting", right: 1, partly: 0, wrong: 1, stopped: false)],
        questions: [
            .init(number: "ACC-1", topic: "Accounting", tier: .always, difficulty: .easy, test: nil, score: nil),
            .init(number: "ACC-2", topic: "Accounting", tier: .usually, difficulty: .medium, test: .wrong, score: 3),
            .init(number: "ACC-3", topic: "Accounting", tier: .usually, difficulty: .hard, test: nil, score: nil),
        ],
        sessions: [.init(id: "accounting-basics-1", title: "Accounting basics", topic: "Accounting", weak: ["Revenue recognition"])]
    )

    func week(_ questions: [String], _ sessions: [String] = []) -> Week {
        Week(focus: "Accounting", sessions: sessions, questions: questions)
    }

    func accepts(_ weeks: [Week], summary: String = "Two weeks.", _ r: Request? = nil) -> Bool {
        PlanSchema.checkPlan(Reply(summary: summary, weeks: weeks), r ?? req) != nil
    }

    @Test func weeksUntil() {
        let w = PlanSchema.weeksUntil
        #expect(w("2026-10-09", "2026-10-09") == 1)
        #expect(w("2026-10-09", "2026-10-10") == 1)
        #expect(w("2026-10-09", "2026-10-16") == 1)
        #expect(w("2026-10-09", "2026-10-17") == 2)
        #expect(w("2026-10-09", "2026-11-13") == 5)
        #expect(w("2026-10-09", "2027-06-01") == 12)
        #expect(w("2026-10-09", "2026-10-01") == 1)
        #expect(w("2026-02-28", "2026-03-01") == 1)
        // JavaScript's Date.UTC rolls day 32 and month 13 over, and reads years 0–99 as 1900–1999.
        #expect(w("2026-01-25", "2026-01-32") == 1)
        #expect(w("2026-12-31", "2026-13-08") == 2)
        #expect(w("0026-01-01", "1926-01-08") == 1)
    }

    @Test func checkRequest() {
        func ok(_ change: (inout Request) -> Void) -> Bool {
            var r = req
            change(&r)
            return PlanSchema.checkRequest(r) != nil
        }
        #expect(PlanSchema.checkRequest(req) == req)
        #expect(!ok { $0.interviewDate = "2026-10-08" })
        #expect(ok { $0.interviewDate = "2028-10-08" })
        #expect(!ok { $0.interviewDate = "2028-10-09" })
        #expect(!ok { $0.weeklyGoal = 15 })
        #expect(!ok { $0.bank = "Goldman " })
        #expect(!ok { $0.role = "" })
        // The web's trim strips U+FEFF, so a role starting with one is untrimmed.
        #expect(!ok { $0.role = "\u{FEFF}IB" })
        #expect(!ok { $0.today = "2026-1-09" })
        #expect(ok { $0.interviewDate = "2026-10-32" })
        #expect(!ok { $0.questions[0].number = "acc-1" })
        #expect(!ok { $0.questions[0].number = "ACC-12345" })
        #expect(!ok { $0.questions[0].score = 11 })
        #expect(!ok { $0.sessions[0].id = "accounting-basics" })
        #expect(ok { $0.sessions[0].id = "a-1" })
        #expect(!ok { $0.topics[0].right = 101 })
    }

    @Test func sendsNullForMissingTestAndScore() throws {
        let json = try JSONEncoder().encode(req.questions[0])
        let raw = try #require(WSPPrep.Progress.parse(json))
        #expect(raw["test"] == WSPPrep.Progress.Raw.null)
        #expect(raw["score"] == WSPPrep.Progress.Raw.null)
    }

    @Test func checkPlan() throws {
        let plan = [week(["ACC-1", "ACC-2"], ["accounting-basics-1"]), week(["ACC-3"])]
        #expect(PlanSchema.checkPlan(Reply(summary: "Two weeks.", weeks: plan), req) == Reply(summary: "Two weeks.", weeks: plan))
        #expect(!accepts(Array(plan.dropFirst())))
        #expect(!accepts([week(["ACC-9"]), week([])]))
        #expect(!accepts([week(["ACC-1", "ACC-1"]), week([])]))
        // A usually-asked question in a week before an always-asked or missed one (the same week is fine).
        #expect(!accepts([week(["ACC-3"]), week(["ACC-1", "ACC-2"])]))
        #expect(!accepts([week(["ACC-1", "ACC-3"]), week(["ACC-2"])]))
        // Nothing to do; study sessions alone are enough.
        #expect(!accepts([week([]), week([])]))
        #expect(accepts([week([], ["accounting-basics-1"]), week([])]))
        #expect(accepts([week(["ACC-1", "ACC-2", "ACC-3"], ["accounting-basics-1"]), week([])]))
        #expect(!accepts(plan, summary: " Two weeks."))
        #expect(!accepts([Week(focus: String(repeating: "x", count: 81), sessions: [], questions: ["ACC-1"]), week([])]))
        #expect(!accepts([week(Array(repeating: "ACC-1", count: 11)), week([])]))

        // An extra key.
        let extra = #"{"summary":"Two weeks.","extra":true,"weeks":[{"focus":"Accounting","sessions":[],"questions":["ACC-1"]},{"focus":"Accounting","sessions":[],"questions":[]}]}"#
        let raw = try #require(WSPPrep.Progress.parse(Data(extra.utf8)))
        #expect(PlanSchema.checkPlan(raw, req) == nil)
    }

    @Test func weekWithinGoal() {
        let numbers = (1...11).map { "ACC-\($0)" }
        let r = Request(
            role: "Investment Banking", today: "2026-10-09", interviewDate: "2026-10-09", bank: "", weeklyGoal: 10,
            topics: [],
            questions: numbers.map { .init(number: $0, topic: "Accounting", tier: .always, difficulty: .easy, test: nil, score: nil) },
            sessions: [.init(id: "accounting-basics-1", title: "Accounting basics", topic: "Accounting", weak: [])]
        )
        let ten = Array(numbers.prefix(10))
        #expect(!accepts([week(ten, ["accounting-basics-1"])], summary: "One week.", r))
        #expect(accepts([week(ten)], summary: "One week.", r))
    }
}
