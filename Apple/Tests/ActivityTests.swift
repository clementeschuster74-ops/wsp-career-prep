import Foundation
import Testing
@testable import WSPPrep

/// src/data/activity.test.ts: the same progress, times and expectations. The web's `'miss'` point
/// isn't a stored value; it scores like `missed` (0), which is used here.
struct ActivityTests {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()

    /// `new Date(2026, 9, 9 - n, hour)`: local time, n calendar days before Friday 2026-10-09.
    static func daysAgo(_ n: Int, hour: Int = 9) -> Double {
        let base = calendar.date(from: DateComponents(year: 2026, month: 10, day: 9, hour: hour))!
        return calendar.date(byAdding: .day, value: -n, to: base)!.timeIntervalSince1970 * 1000
    }

    static let now = daysAgo(0, hour: 12)

    static func fixture(_ catalog: Catalog) throws -> Progress.State {
        let acc1 = try #require(catalog.question(number: "ACC-1"))
        var p = Progress.State()
        p.drills = [
            acc1.id: Progress.DrillRecord(
                verdict: .ready,
                at: daysAgo(0),
                attempts: [
                    Progress.Attempt(at: daysAgo(1), verdict: .almost, points: [.hit, .missed]),
                    Progress.Attempt(at: daysAgo(0), verdict: .ready, points: [.hit, .hit]),
                ]
            ),
            "VAL-2": Progress.DrillRecord(verdict: .almost, at: daysAgo(40)),
        ]
        p.sessions = [acc1.lesson: ["cash-flow": Progress.SessionMark(status: .understood, at: daysAgo(1))]]
        return p
    }

    @Test func countsEveryAnswerAndConceptOnItsDay() async throws {
        let catalog = try await ContentStore.shared.content()
        let days = Activity.activityByDay(try Self.fixture(catalog))
        #expect(days[Activity.dayKey(Self.daysAgo(0))] == Activity.Day(answered: 1, concepts: 0))
        #expect(days[Activity.dayKey(Self.daysAgo(1))] == Activity.Day(answered: 1, concepts: 1))
        #expect(days[Activity.dayKey(Self.daysAgo(40))] == Activity.Day(answered: 1, concepts: 0))
        #expect(Activity.dayKey(Self.daysAgo(0)) == "2026-10-09")
        #expect(Activity.total(days[Activity.dayKey(Self.daysAgo(1))]) == 2)
        #expect(Activity.total(nil) == 0)
    }

    @Test func statsFollowTheRangeAndTheStreakRunsBackFromToday() async throws {
        let catalog = try await ContentStore.shared.content()
        let p = try Self.fixture(catalog)
        let week = Activity.practiceStats(p, 7, now: Self.now)
        #expect(week.answered == 2)
        #expect(week.concepts == 1)
        #expect(week.activeDays == 2)
        #expect(week.streak == 2)
        #expect(week.sinceLast == 0)
        let all = Activity.practiceStats(p, nil, now: Self.now)
        #expect(all.answered == 3)
        #expect(all.concepts == 1)
        // Nothing practiced: no streak, no last practice.
        let none = Activity.practiceStats(Progress.State(), 7, now: Self.now)
        #expect(none.streak == 0 && none.sinceLast == nil && none.activeDays == 0)
    }

    /// A finished mock or daily game is a practice day, and counts toward the stats streak.
    @Test func finishedMocksAndGamesArePracticeDays() async throws {
        let catalog = try await ContentStore.shared.content()
        var p = try Self.fixture(catalog)
        p.mocks = ["m": mock(done: true, updatedAt: Self.daysAgo(2)), "open": mock(done: false, updatedAt: Self.daysAgo(5))]
        p.games = ["order-up:2026-10-06": Progress.GameResult(at: Self.daysAgo(3), solved: true, mistakes: 0)]
        #expect(Activity.practiceDays(p) == ["2026-08-30", "2026-10-06", "2026-10-07", "2026-10-08", "2026-10-09"])
        #expect(Activity.practiceStats(p, 7, now: Self.now).streak == 4)
        #expect(Activity.practiceStats(try Self.fixture(catalog), 7, now: Self.now).streak == 2)
    }

    /// Active days and the time since the last practice count every practice day, as the streak
    /// does (the web's activity.test.ts): days saved as they happened, a finished mock, a daily game;
    /// days after today don't count yet.
    @Test func activeDaysCountEveryPracticeDay() {
        var p = Progress.State()
        p.mocks = ["m": mock(done: true, updatedAt: Self.daysAgo(2))]
        p.games = ["order-up:2026-10-06": Progress.GameResult(at: Self.daysAgo(3), solved: true, mistakes: 0)]
        p.days = ["2026-10-08": true, "2026-10-02": true, "2026-10-10": true, "2026-10-20": true]
        let week = Activity.practiceStats(p, 7, now: Self.now)  // From the 3rd: the 6th to the 8th.
        #expect(week.activeDays == 3 && week.streak == 3 && week.sinceLast == 1)
        #expect(Activity.practiceStats(p, nil, now: Self.now).activeDays == 4)
        let later = Self.daysAgo(-3, hour: 12)  // The 12th: the 10th has come, nothing since.
        let on = Activity.practiceStats(p, 7, now: later)
        #expect(on.activeDays == 4 && on.streak == 0 && on.sinceLast == 2)
    }

    private func mock(done: Bool, updatedAt: Double) -> Progress.MockInterview {
        Progress.MockInterview(
            id: "m", role: "Investment Banking",
            setup: .init(mix: "full", topics: [], source: "all", difficulty: "mixed", length: "quick"),
            startedAt: updatedAt, updatedAt: updatedAt, done: done, target: "medium", rounds: []
        )
    }

    private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Double {
        Self.calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!.timeIntervalSince1970 * 1000
    }

    @Test func streaksRunBackFromTodayOrYesterdayAndKeepTheLongest() {
        let days: Set<String> = ["2026-10-01", "2026-10-05", "2026-10-06", "2026-10-07", "2026-10-09"]
        // Today has none yet: the run ends yesterday.
        #expect(Activity.streaks(days, now: at(2026, 10, 8, 9)) == (current: 3, longest: 3))
        // Today has one, but yesterday didn't.
        #expect(Activity.streaks(days, now: at(2026, 10, 9, 9)) == (current: 1, longest: 3))
        // A gap of more than a day breaks it.
        #expect(Activity.streaks(days, now: at(2026, 10, 12, 9)) == (current: 0, longest: 3))
        // Days after today don't count.
        #expect(Activity.streaks(["2026-10-10", "2026-10-11"], now: Self.now) == (current: 0, longest: 0))
        #expect(Activity.streaks([], now: Self.now) == (current: 0, longest: 0))
    }

    /// Calendar days, so a clock change or just-after-midnight can't skip or repeat one.
    @Test func streaksCountCalendarDaysAcrossMidnightAndClockChanges() {
        let fall: Set<String> = ["2026-10-31", "2026-11-01", "2026-11-02"]
        #expect(Activity.streaks(fall, now: at(2026, 11, 2, 0, 30)).current == 3)
        let spring: Set<String> = ["2026-03-07", "2026-03-08", "2026-03-09"]
        #expect(Activity.streaks(spring, now: at(2026, 3, 9, 0, 30)) == (current: 3, longest: 3))
        // 23:59 the day before is yesterday at 00:01: the run still counts, ending yesterday.
        #expect(Activity.streaks(["2026-10-07", "2026-10-08"], now: at(2026, 10, 9, 0, 1)) == (current: 2, longest: 2))
    }

    /// activity.test.ts "a week in a row earns a streak freeze, and a missed day spends it".
    @Test func aWeekInARowEarnsAFreezeAndAMissedDaySpendsIt() {
        func run(_ from: Int, _ n: Int) -> [String] {
            (0..<n).map { Activity.dayKey(at(2026, 10, from + $0, 9)) }
        }
        let days = Set(run(1, 7) + run(9, 2))
        let now = at(2026, 10, 10, 12)
        let state = Activity.streakState(days, now: now)
        #expect(state.current == 9 && state.longest == 9 && state.freezes == 0 && state.toNext == 5)
        #expect(state.frozen == ["2026-10-08"])
        // Two missed days with one freeze: the second breaks it.
        #expect(Activity.streakState(Set(run(1, 7) + run(10, 1)), now: now).current == 1)
        // At most two held, and none to earn while holding them.
        let full = Activity.streakState(Set(run(1, 21)), now: at(2026, 10, 21, 12))
        #expect(full.freezes == 2 && full.toNext == 0)
        // Plain runs (the daily puzzle) never freeze.
        #expect(Activity.streaks(days, now: now, freeze: false) == (current: 2, longest: 7))
    }

    @Test func thisWeekCountsFromSundayAndTheScoreTrendAveragesEachWeek() async throws {
        let catalog = try await ContentStore.shared.content()
        let p = try Self.fixture(catalog)
        // 2026-10-09 is a Friday, so both recent days (Thursday, Friday) fall in this week.
        #expect(Activity.practiceThisWeek(p, now: Self.now) == 3)
        let weeks = Activity.scoreByWeek(p, 12, now: Self.now)
        #expect(weeks.count == 12)
        #expect(weeks.last?.answers == 2)
        #expect(weeks.last?.average == 7.5)
        #expect(weeks[10].answers == 0)
        #expect(weeks[10].average == nil)
    }
}
