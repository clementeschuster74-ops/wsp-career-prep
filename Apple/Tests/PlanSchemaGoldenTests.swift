import Foundation
import Testing
@testable import WSPPrep

/// PlanSchema (src/data/planSchema.ts) against the web code's outputs (wave1-planschema.json): the
/// week count across month, year and two-digit-year roll-overs, `checkRequest` on a request built
/// from the bank with one field broken at a time, and `checkPlan` on plans that break each rule.
/// Requests are type-correct, since Swift builds them as `PlanRequest`.
struct PlanSchemaGoldenTests {
    struct Golden: Decodable {
        struct Request: Decodable {
            let name: String
            /// The fields this case changes in `request`.
            let patch: [String: AIReplies.JSONValue]
            let ok: Bool
        }
        struct Plan: Decodable {
            let name: String
            let plan: WSPPrep.Progress.Raw?
            let ok: Bool
        }
        struct Edge: Decodable {
            let today: String
            let interviewDate: String
            let plan: WSPPrep.Progress.Raw
            let ok: Bool
        }
        let WEEKLY_GOALS: [Int]
        /// [today, interviewDate, weeks].
        let weeksUntil: [[AIReplies.JSONValue]]
        let request: [String: AIReplies.JSONValue]
        let requests: [Request]
        let plans: [Plan]
        let edgeWeeks: [Edge]
    }

    static func request(_ fields: [String: AIReplies.JSONValue]) -> PlanSchema.PlanRequest? {
        try? JSONDecoder().decode(PlanSchema.PlanRequest.self, from: JSONEncoder().encode(AIReplies.JSONValue.object(fields)))
    }

    @Test func weeksUntilMatchesTheWeb() throws {
        let golden = try Wave1Goldens.load(Golden.self, "planschema")
        #expect(PlanSchema.WEEKLY_GOALS == golden.WEEKLY_GOALS)
        for row in golden.weeksUntil {
            guard case .string(let today) = row[0], case .string(let interview) = row[1], case .number(let weeks) = row[2] else {
                Issue.record("bad row \(row)")
                continue
            }
            #expect(PlanSchema.weeksUntil(today, interview) == Int(weeks), "\(today) → \(interview)")
        }
    }

    @Test func checkRequestMatchesTheWeb() throws {
        let golden = try Wave1Goldens.load(Golden.self, "planschema")
        #expect(golden.requests.count > 30)
        for c in golden.requests {
            let req = Self.request(golden.request.merging(c.patch) { _, new in new })
            #expect((req.flatMap(PlanSchema.checkRequest) != nil) == c.ok, "\(c.name)")
        }
    }

    @Test func checkPlanMatchesTheWeb() throws {
        let golden = try Wave1Goldens.load(Golden.self, "planschema")
        let base = try #require(Self.request(golden.request))
        #expect(PlanSchema.checkRequest(base) != nil)
        for c in golden.plans {
            #expect((PlanSchema.checkPlan(c.plan ?? .null, base) != nil) == c.ok, "\(c.name)")
        }
        for e in golden.edgeWeeks {
            var req = base
            req.today = e.today
            req.interviewDate = e.interviewDate
            #expect((PlanSchema.checkPlan(e.plan, req) != nil) == e.ok, "\(e.today) → \(e.interviewDate)")
        }
    }
}
