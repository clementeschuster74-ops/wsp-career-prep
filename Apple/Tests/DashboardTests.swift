import Foundation
import Testing
@testable import WSPPrep

/// src/components/report/Dashboard.tsx's meter, pinned to what the web renders
/// (Apple/scripts/goldens/dashboard.json, written by dashboard.goldens.tsx in jsdom): the fill width
/// for values in and out of range. The Mock interviews card that once sat here is Home's own now
/// (HomeViewTests).
struct DashboardTests {
    struct Golden: Decodable {
        struct BarCase: Decodable {
            let value: Double
            let width: String
        }
        let bars: [BarCase]
    }

    private let golden: Golden

    init() throws {
        golden = try MetaOrderGoldens.load(Golden.self, "dashboard")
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
