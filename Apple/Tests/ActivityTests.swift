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
        let days = Activity.activityByDay(try Self.fixture(catalog), in: catalog)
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
        let week = Activity.practiceStats(p, 7, now: Self.now, in: catalog)
        #expect(week.answered == 2)
        #expect(week.concepts == 1)
        #expect(week.activeDays == 2)
        #expect(week.streak == 2)
        #expect(week.sinceLast == 0)
        let all = Activity.practiceStats(p, nil, now: Self.now, in: catalog)
        #expect(all.answered == 3)
        #expect(all.concepts == 1)
        // Nothing practiced: no streak, no last practice.
        let none = Activity.practiceStats(Progress.State(), 7, now: Self.now, in: catalog)
        #expect(none.streak == 0 && none.sinceLast == nil && none.activeDays == 0)
    }

    @Test func practiceByTopicMostPracticedFirst() async throws {
        let catalog = try await ContentStore.shared.content()
        let p = try Self.fixture(catalog)
        #expect(
            Activity.practiceByTopic(p, 7, now: Self.now, in: catalog)
                == [Activity.TopicPractice(topic: "Accounting", total: 3, answered: 2, concepts: 1)]
        )
    }

    @Test func thisWeekCountsFromSundayAndTheScoreTrendAveragesEachWeek() async throws {
        let catalog = try await ContentStore.shared.content()
        let p = try Self.fixture(catalog)
        // 2026-10-09 is a Friday, so both recent days (Thursday, Friday) fall in this week.
        #expect(Activity.practiceThisWeek(p, now: Self.now, in: catalog) == 3)
        let weeks = Activity.scoreByWeek(p, 12, now: Self.now)
        #expect(weeks.count == 12)
        #expect(weeks.last?.answers == 2)
        #expect(weeks.last?.average == 7.5)
        #expect(weeks[10].answers == 0)
        #expect(weeks[10].average == nil)
    }

    // A narrow card shows days 182 to 363 (26 weeks), today being 363.
    @Test func practiceGridKeysStayWithinTheDaysShown() {
        #expect(Activity.nextDay("ArrowLeft", 185, 182, 363) == 185)  // the oldest week shown: no further
        #expect(Activity.nextDay("ArrowLeft", 196, 182, 363) == 189)
        #expect(Activity.nextDay("ArrowUp", 182, 182, 363) == 182)
        #expect(Activity.nextDay("ArrowRight", 360, 182, 363) == 363)  // past today: today
        #expect(Activity.nextDay("ArrowDown", 363, 182, 363) == 363)
        #expect(Activity.nextDay("Home", 300, 182, 363) == 182)
        #expect(Activity.nextDay("End", 200, 182, 363) == 363)
        #expect(Activity.nextDay("a", 200, 182, 363) == nil)
    }
}
