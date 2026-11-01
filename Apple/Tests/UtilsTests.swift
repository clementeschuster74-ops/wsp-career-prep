import Foundation
import Testing
@testable import WSPPrep

/// src/lib/utils.test.ts, plus `relativeDay` pinned against the web's rules. `normalize`,
/// `toLowerCase` and `trim` are in UtilsParityTests.
struct UtilsTests {
    /// Milliseconds since 1970 for a local wall-clock time, as `new Date(y, m - 1, d, h).getTime()`.
    private func local(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
        return date.timeIntervalSince1970 * 1000
    }

    /// `includes` is JavaScript's: bytes, so a composed "é" doesn't match a decomposed one.
    @Test func includesComparesBytes() {
        #expect(Utils.includes("ev/ebitda multiple", "ebitda"))
        #expect(Utils.includes("ebitda", "ebitda"))
        #expect(!Utils.includes("ebitd", "ebitda"))
        #expect(Utils.includes("anything", ""))
        #expect(Utils.includes("", ""))
        #expect(!Utils.includes("", "a"))
        #expect(!Utils.includes("caf\u{E9}", "cafe\u{301}"))
        #expect(Utils.includes("le caf\u{E9} ouvert", "caf\u{E9}"))
    }

    @Test func midSentenceTitlesKeepAcronymsInCapitals() {
        #expect(Utils.midSentence("DCF strengths and weaknesses") == "DCF strengths and weaknesses")
        #expect(Utils.midSentence("Free cash flow and EV/EBITDA") == "free cash flow and EV/EBITDA")
        #expect(Utils.midSentence("M&A accretion") == "M&A accretion")
    }

    @Test func midSentenceKeepsTheSpacingAndCountsOnlyAsciiCapitals() {
        #expect(Utils.midSentence("Free  cash\tFlow") == "free  cash\tflow")
        #expect(Utils.midSentence("  Leading and trailing ") == "  leading and trailing ")
        // One capital lowercases; "É" isn't A-Z, so "ÉV" has one.
        #expect(Utils.midSentence("LBO Model ÉV") == "LBO model év")
        #expect(Utils.midSentence("") == "")
    }

    @Test func daysUntilAnInterviewDate() {
        let now = local(2026, 10, 9, 15)
        #expect(GoalsStore.daysUntil("2026-10-09", now) == 0)
        #expect(GoalsStore.daysUntil("2026-10-31", now) == 22)
        #expect(GoalsStore.daysUntil("2026-10-01", now) == -8)
    }

    @Test func relativeDayCountsLocalDays() {
        let now = local(2026, 10, 9, 15)
        #expect(Utils.relativeDay(local(2026, 10, 9, 0, 1), now) == "Today")
        #expect(Utils.relativeDay(local(2026, 10, 9, 23), now) == "Today")
        #expect(Utils.relativeDay(local(2026, 10, 12, 9), now) == "Today")
        #expect(Utils.relativeDay(local(2026, 10, 8, 23, 59), now) == "Yesterday")
        #expect(Utils.relativeDay(local(2026, 10, 8, 0), now) == "Yesterday")
        #expect(Utils.relativeDay(local(2026, 10, 6, 12), now) == "3 days ago")
        #expect(Utils.relativeDay(local(2026, 10, 3, 12), now) == "6 days ago")
        #expect(Utils.relativeDay(local(2026, 10, 2, 12), now) == "Oct 2")
        #expect(Utils.relativeDay(local(2026, 1, 5, 8), now) == "Jan 5")
        #expect(Utils.relativeDay(local(2025, 9, 30, 8), now) == "Sep 30")
    }

    /// Across the autumn clock change (a 25-hour day where it applies), still whole days.
    @Test func relativeDayCountsAcrossDaylightSaving() {
        let now = local(2026, 11, 3, 9)
        #expect(Utils.relativeDay(local(2026, 11, 2, 9), now) == "Yesterday")
        #expect(Utils.relativeDay(local(2026, 10, 31, 9), now) == "3 days ago")
        #expect(Utils.relativeDay(local(2026, 10, 27, 9), now) == "Oct 27")
    }
}
