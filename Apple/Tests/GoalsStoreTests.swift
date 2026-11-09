import Foundation
import Testing
@testable import WSPPrep

/// GoalsStore against src/lib/goals.ts, which has no web test: these pin the web code's own outputs
/// for the saved-value checks (P-30), saving under the web's key and JSON, and the interview line
/// (P-25). Each store test uses its own UserDefaults suite, never the real one. Times are built where
/// the test runs, as the web reads them in the browser's time zone.
@MainActor
struct GoalsStoreTests {
    /// Runs `body` with a throwaway UserDefaults suite, removed when it ends.
    private func withSuite(_ body: (UserDefaults) throws -> Void) rethrows {
        let name = "GoalsStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    /// Milliseconds since 1970 at a local time on 2026-10-14.
    private func now(hour: Int = 12) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.date(from: DateComponents(year: 2026, month: 10, day: 14, hour: hour))!
        return date.timeIntervalSince1970 * 1000
    }

    @Test func defaultsWhenNothingIsSaved() {
        withSuite { defaults in
            let store = GoalsStore(defaults: defaults)
            #expect(store.goals == GoalsStore.Goals(interviewDate: nil, bank: "", weeklyGoal: 20))
            #expect(GoalsStore.MAX_BANK == 60)
            #expect(GoalsStore.WEEKLY_GOALS == [5, 10, 15, 20, 25, 30, 40, 50])
        }
    }

    @Test func readsAValidSavedValue() {
        withSuite { defaults in
            defaults.set(#"{"interviewDate":"2026-11-02","bank":"Goldman Sachs","weeklyGoal":50}"#, forKey: "goals")
            #expect(GoalsStore(defaults: defaults).goals == .init(interviewDate: "2026-11-02", bank: "Goldman Sachs", weeklyGoal: 50))
        }
    }

    @Test func checksEachSavedFieldAsTheWebDoes() {
        let cases: [(String?, GoalsStore.Goals)] = [
            (nil, .init(interviewDate: nil, bank: "", weeklyGoal: 20)),
            ("not json", .init(interviewDate: nil, bank: "", weeklyGoal: 20)),
            ("null", .init(interviewDate: nil, bank: "", weeklyGoal: 20)),
            ("[1,2]", .init(interviewDate: nil, bank: "", weeklyGoal: 20)),
            (#"{"interviewDate":"next week","bank":5,"weeklyGoal":35}"#, .init(interviewDate: nil, bank: "", weeklyGoal: 20)),
            (#"{"interviewDate":"2026-1-5","weeklyGoal":"30"}"#, .init(interviewDate: nil, bank: "", weeklyGoal: 20)),
            (#"{"interviewDate":"2026-10-14\n","weeklyGoal":true}"#, .init(interviewDate: nil, bank: "", weeklyGoal: 20)),
            (#"{"interviewDate":"２０２６-10-14"}"#, .init(interviewDate: nil, bank: "", weeklyGoal: 20)),
            // A real calendar day, as the web's isDay (src/data/dayKey.ts).
            (#"{"interviewDate":"2026-13-45","weeklyGoal":10.0}"#, .init(interviewDate: nil, bank: "", weeklyGoal: 10)),
            (#"{"interviewDate":"2026-02-29"}"#, .init(interviewDate: nil, bank: "", weeklyGoal: 20)),
            (#"{"interviewDate":"2028-02-29"}"#, .init(interviewDate: "2028-02-29", bank: "", weeklyGoal: 20)),
            (#"{"interviewDate":null,"bank":"  Evercore \n","weeklyGoal":30}"#, .init(interviewDate: nil, bank: "Evercore", weeklyGoal: 30)),
            (
                #"{"bank":" \#(String(repeating: "B", count: 70)) "}"#,
                .init(interviewDate: nil, bank: String(repeating: "B", count: 60), weeklyGoal: 20)
            ),
        ]
        for (text, expected) in cases {
            #expect(GoalsStore.read(text) == expected, "\(text ?? "nil")")
        }
    }

    @Test func savesTheWebJSONUnderTheWebKeyAndReadsItBack() throws {
        try withSuite { defaults in
            let store = GoalsStore(defaults: defaults)
            store.setGoals(.init(interviewDate: "2026-11-02", bank: "J.P. Morgan / Chase", weeklyGoal: 30))
            let text = try #require(defaults.string(forKey: "goals"))
            let json = try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
            #expect(json["interviewDate"] as? String == "2026-11-02")
            #expect(json["bank"] as? String == "J.P. Morgan / Chase")
            #expect(json["weeklyGoal"] as? Int == 30)
            #expect(GoalsStore(defaults: defaults).goals == store.goals)

            store.setGoals(.init(interviewDate: nil, bank: "", weeklyGoal: 10))
            let cleared = try #require(defaults.string(forKey: "goals"))
            #expect(cleared.contains(#""interviewDate":null"#))
            #expect(GoalsStore(defaults: defaults).goals == .init(interviewDate: nil, bank: "", weeklyGoal: 10))
        }
    }

    /// The web stores `next` as given; only reading it back checks it.
    @Test func setGoalsStoresWhatItIsGiven() throws {
        try withSuite { defaults in
            let store = GoalsStore(defaults: defaults)
            store.setGoals(.init(interviewDate: "2026-11-02", bank: "  Evercore ", weeklyGoal: 35))
            #expect(store.goals == .init(interviewDate: "2026-11-02", bank: "  Evercore ", weeklyGoal: 35))
            let text = try #require(defaults.string(forKey: "goals"))
            let json = try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
            #expect(json["bank"] as? String == "  Evercore ")
            #expect(json["weeklyGoal"] as? Int == 35)
            #expect(GoalsStore(defaults: defaults).goals == .init(interviewDate: "2026-11-02", bank: "Evercore", weeklyGoal: 20))
        }
    }

    @Test func goalsApplyWithoutStorage() {
        let store = GoalsStore(defaults: nil)
        store.setGoals(.init(interviewDate: "2026-12-01", bank: "Lazard", weeklyGoal: 50))
        #expect(store.goals == .init(interviewDate: "2026-12-01", bank: "Lazard", weeklyGoal: 50))
    }

    @Test func daysUntilCountsWholeLocalDays() {
        for hour in [0, 12, 23] {
            let at = now(hour: hour)
            #expect(GoalsStore.daysUntil("2026-10-14", at) == 0)
            #expect(GoalsStore.daysUntil("2026-10-15", at) == 1)
            #expect(GoalsStore.daysUntil("2026-10-13", at) == -1)
            #expect(GoalsStore.daysUntil("2026-11-02", at) == 19)
            #expect(GoalsStore.daysUntil("2027-01-05", at) == 83)
            // new Date(2026, 9, 32) rolls over to Nov 1.
            #expect(GoalsStore.daysUntil("2026-10-32", at) == 18)
            // new Date(50, 0, 1) is Jan 1, 1950.
            #expect(GoalsStore.daysUntil("0050-01-01", at) == -28045)
        }
    }

    @Test func interviewLineMatchesTheWeb() {
        let at = now()
        #expect(GoalsStore.interviewLine("2026-10-20", "Goldman Sachs", at) == "Interview at Goldman Sachs in 6 days · Tue, Oct 20")
        #expect(GoalsStore.interviewLine("2026-10-20", "", at) == "Interview in 6 days · Tue, Oct 20")
        #expect(GoalsStore.interviewLine("2026-10-15", "Lazard", at) == "Interview at Lazard tomorrow · Thu, Oct 15")
        #expect(GoalsStore.interviewLine("2026-10-15", "", at) == "Interview tomorrow · Thu, Oct 15")
        #expect(GoalsStore.interviewLine("2026-10-14", "Lazard", at) == "Interview today. Good luck.")
        #expect(GoalsStore.interviewLine("2026-10-13", "Lazard", at) == "Your interview on Tue, Oct 13 has passed. Update the date.")
        #expect(GoalsStore.interviewLine("2027-01-05", "", at) == "Interview in 83 days · Tue, Jan 5")
        #expect(GoalsStore.interviewLine("0050-01-01", "", at) == "Your interview on Sun, Jan 1 has passed. Update the date.")
    }

    /// The day at the end of Home's road.
    @Test func interviewDayIsShort() {
        #expect(GoalsStore.interviewDay("2026-10-31") == "Oct 31")
        #expect(GoalsStore.interviewDay("2027-01-05") == "Jan 5")
        // new Date(2026, 9, 32) rolls over to Nov 1, as the countdown reads it.
        #expect(GoalsStore.interviewDay("2026-10-32") == "Nov 1")
    }
}
