import Foundation
import Testing
@testable import WSPPrep

/// src/components/report/Dashboard.tsx has no web test; this pins its logic to what the web
/// component renders (Apple/scripts/goldens/dashboard.json, written by dashboard.goldens.tsx in
/// jsdom): the Mock interviews card's completed count, the latest mock's relative date, title and
/// average (one decimal, ties away from zero, or "—"), the intro with none finished, and the start
/// or resume button, for real mock setups; and the meter's fill width. Times are noon UTC, so the
/// local day is the same for any test machine from UTC-11 to UTC+11.
struct DashboardTests {
    struct Golden: Decodable {
        struct Spec: Decodable {
            let id: String
            let ago: Double
            let done: Bool
            let mix: String
            let topics: [String]
            let length: String
            let scores: [[Double]]
        }
        struct Case: Decodable {
            let name: String
            let mocks: [Spec]
            let completed: String?
            let latestLine: String?
            let title: String?
            let score: String?
            let intro: String?
            let button: String
        }
        struct BarCase: Decodable {
            let value: Double
            let width: String
        }
        let now: Double
        let day: Double
        let summaries: [Case]
        let bars: [BarCase]
    }

    private let golden: Golden

    init() throws {
        golden = try MetaOrderGoldens.load(Golden.self, "dashboard")
    }

    private func state(_ specs: [Golden.Spec]) -> Progress.State {
        var p = Progress.State()
        for s in specs {
            let updated = golden.now - s.ago * golden.day
            p.mocks[s.id] = Progress.MockInterview(
                id: s.id,
                role: "Investment Banking",
                setup: .init(mix: s.mix, topics: s.topics, source: "list", difficulty: "adaptive", length: s.length),
                startedAt: updated - 3_600_000,
                updatedAt: updated,
                done: s.done,
                target: "standard",
                rounds: s.scores.map { r in
                    .init(turns: [], answers: r.enumerated().map { i, score in
                        .init(number: "ACC-\(i + 1)", asked: "Q", score: score, takeaway: "T")
                    })
                }
            )
        }
        return p
    }

    @Test func mockSummaryMatchesTheWeb() {
        #expect(golden.summaries.contains { $0.latestLine == nil })
        #expect(golden.summaries.contains { $0.latestLine != nil })
        for g in golden.summaries {
            let s = DashboardRules.summary(state(g.mocks), now: golden.now)
            #expect(s.completed == g.completed, "\(g.name)")
            #expect(s.latest?.line == g.latestLine, "\(g.name)")
            #expect(s.latest?.title == g.title, "\(g.name)")
            #expect(s.latest?.score == g.score, "\(g.name)")
            #expect((s.latest == nil ? DashboardRules.MOCK_INTRO : nil) == g.intro, "\(g.name)")
            #expect(s.button == g.button, "\(g.name)")
        }
    }

    @Test func meterFillMatchesTheWeb() {
        for g in golden.bars {
            #expect("\(DashboardRules.fill(g.value))%" == g.width, "\(g.value)")
        }
    }

    /// The date field reads and writes the stored day with the Welcome's helpers.
    @Test func dateFieldRoundTripsTheStoredDay() {
        for key in ["2026-10-15", "2027-01-01", "2026-03-08"] {
            let date = Welcome.day(key)
            #expect(date.map(Welcome.dayText) == key)
        }
        #expect(Welcome.day("") == nil)
    }
}
