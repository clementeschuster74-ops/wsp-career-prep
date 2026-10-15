import Foundation
import Testing
@testable import WSPPrep

/// src/components/report/Practice.test.tsx, plus Practice.tsx's rendered output pinned through
/// Apple/scripts/goldens/practice.json (written by practice.goldens.tsx in jsdom, in UTC): for an
/// empty student and for the reviewers' demo progress on the day it was made and 3, 20 and 400 days
/// later, each range's figures, topic rows and empty copy, and the year grid's accessible names,
/// shades and month labels, computed here from activity.ts's own figures, topics and days.
@MainActor
struct PracticeViewTests {
    // MARK: Practice.test.tsx

    /// "a day's label shows only once the pointer settles on it; focus shows it at once"
    @Test func dayLabelWaitsForThePointerButNotForFocus() async {
        let tip = PracticeTip(settle: .milliseconds(50))
        tip.show(0, wait: true)
        let first = tip.pending
        #expect(tip.shown == nil)
        // A new square restarts the wait: the first square's wait never shows its label.
        tip.show(1, wait: true)
        await first?.value
        #expect(tip.shown == nil)
        await tip.pending?.value
        #expect(tip.shown == 1)
        // Leaving the grid hides it at once.
        tip.show(nil)
        #expect(tip.shown == nil)
        // Keyboard focus doesn't wait.
        tip.show(2)
        #expect(tip.shown == 2)
        #expect(PracticeRules.HOVER_SETTLE == .milliseconds(350))
    }

    /// "the range and view come back with the history entry": natively SceneStorage keeps them as
    /// an Int (0 for All time) and the view's raw value; a fresh scene is 30 days, Overview.
    @Test func rangeAndViewRestore() {
        #expect(PracticeRules.restore(range: 30) == 30)
        #expect(PracticeRules.restore(range: 7) == 7)
        #expect(PracticeRules.restore(range: 0) == nil)
        #expect(PracticeRules.restore(range: 12) == 30)
        #expect(PracticeRules.restore(panel: "topics") == .topics)
        #expect(PracticeRules.restore(panel: "overview") == .overview)
        #expect(PracticeRules.restore(panel: "") == .overview)
        #expect(PracticeRules.RANGES.map(\.label) == ["7 days", "30 days", "All time"])
    }

    // MARK: Rules the goldens can't reach

    @Test func shadeSteps() {
        let steps = [0: 0, 1: 1, 2: 1, 3: 2, 5: 2, 6: 3, 9: 3, 10: 4, 40: 4]
        for (n, step) in steps { #expect(PracticeRules.shade(n) == step, "\(n)") }
    }

    @Test func weeksAndSquaresFollowTheCardWidth() {
        #expect(PracticeRules.weeksShown(width: 303) == 13)
        #expect(PracticeRules.weeksShown(width: 430) == 13)
        #expect(PracticeRules.weeksShown(width: 431) == 26)
        #expect(PracticeRules.weeksShown(width: 820) == 26)
        #expect(PracticeRules.weeksShown(width: 1056) == 52)
        let expected: CGFloat = (303 - 40) / 13 - 3
        #expect(abs(PracticeRules.cellSize(width: 303, weeks: 13) - expected) < 1e-9)
        #expect(PracticeRules.cellSize(width: 200, weeks: 13) == 10)
        #expect(PracticeRules.cellSize(width: 2000, weeks: 52) == 22)
    }

    @Test func pointsFindTheirDay() {
        // 13 weeks of 10pt squares: x = 0 is the first week shown, squares start under the month row.
        let first = (PracticeRules.WEEKS - 13) * 7
        #expect(PracticeRules.index(at: CGPoint(x: 5, y: 24), cell: 10, weeks: 13, lastIndex: 363) == first)
        #expect(PracticeRules.index(at: CGPoint(x: 18, y: 24 + 13), cell: 10, weeks: 13, lastIndex: 363) == first + 8)
        #expect(PracticeRules.index(at: CGPoint(x: 11, y: 24), cell: 10, weeks: 13, lastIndex: 363) == nil)  // gap
        #expect(PracticeRules.index(at: CGPoint(x: 5, y: 8), cell: 10, weeks: 13, lastIndex: 363) == nil)  // months
        #expect(PracticeRules.index(at: CGPoint(x: 12 * 13 + 5, y: 24 + 6 * 13), cell: 10, weeks: 13, lastIndex: 360) == nil)  // after today
    }

    // MARK: Goldens

    struct Golden: Decodable {
        let timeZone: String
        let scenarios: [Scenario]
    }

    struct Scenario: Decodable {
        let label: String
        let now: Double
        let days: [DayRow]
        let ranges: [RangeCase]
    }

    struct DayRow: Decodable {
        let key: String
        let answered: Int
        let concepts: Int
    }

    struct Stats: Decodable {
        let answered: Int
        let concepts: Int
        let activeDays: Int
        let streak: Int
        let sinceLast: Double?
    }

    struct Topic: Decodable {
        let topic: String
        let total: Int
        let answered: Int
        let concepts: Int
    }

    struct Figure: Decodable {
        let label: String
        let value: String
    }

    struct TopicRow: Decodable, Equatable {
        let name: String
        let detail: String
        let percent: String
    }

    struct GridOut: Decodable {
        let labels: [String]
        let shades: [Int]
        let months: [String]
    }

    struct RangeCase: Decodable {
        let range: Int?
        let stats: Stats
        let byTopic: [Topic]
        let emptyText: String?
        let figures: [Figure]
        let topics: [TopicRow]?
        let topicsEmpty: String?
        let grid: GridOut
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/practice.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    @Test func matchesTheWebsRenderedCard() throws {
        let golden = try Self.golden()
        let zone = try #require(TimeZone(identifier: golden.timeZone))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        #expect(golden.scenarios.count == 5)

        for s in golden.scenarios {
            let days = Dictionary(uniqueKeysWithValues: s.days.map { ($0.key, Activity.Day(answered: $0.answered, concepts: $0.concepts)) })
            let grid = PracticeRules.grid(today: Date(timeIntervalSince1970: s.now / 1000), calendar: calendar)
            for r in s.ranges {
                let where_ = "\(s.label), range \(r.range.map(String.init) ?? "all")"
                // The empty card: its copy, and no figures or tabs.
                if days.isEmpty {
                    #expect(r.emptyText == PracticeRules.EMPTY, "\(where_)")
                    #expect(r.figures.isEmpty)
                } else {
                    #expect(r.emptyText == nil)
                    let stats = Activity.Stats(
                        answered: r.stats.answered, concepts: r.stats.concepts, activeDays: r.stats.activeDays,
                        streak: r.stats.streak, sinceLast: r.stats.sinceLast
                    )
                    let figures = PracticeRules.figures(stats)
                    #expect(figures.map(\.label) == r.figures.map(\.label), "\(where_)")
                    #expect(figures.map(\.value) == r.figures.map(\.value), "\(where_)")
                    let topics = r.byTopic.map {
                        Activity.TopicPractice(topic: $0.topic, total: $0.total, answered: $0.answered, concepts: $0.concepts)
                    }
                    if let rows = r.topics {
                        let sum = topics.reduce(0) { $0 + $1.total }
                        let ours = topics.map {
                            TopicRow(
                                name: $0.topic,
                                detail: PracticeRules.topicDetail($0),
                                percent: PracticeRules.percent(Double($0.total) / Double(sum))
                            )
                        }
                        #expect(ours == rows, "\(where_)")
                    } else {
                        #expect(topics.isEmpty)
                        #expect(r.topicsEmpty == PracticeRules.topicsEmpty(r.range), "\(where_)")
                    }
                }
                // The grid: one named, shaded day for every day up to today, and the months.
                #expect(r.grid.labels.count == grid.lastIndex + 1, "\(where_)")
                for (i, label) in r.grid.labels.enumerated() {
                    let day = days[PracticeRules.dayKey(grid.cells[i], calendar: calendar)]
                    #expect(PracticeRules.describe(grid.cells[i], day, calendar: calendar) == label, "\(where_) day \(i)")
                    #expect(PracticeRules.shade(Activity.total(day)) == r.grid.shades[i], "\(where_) day \(i)")
                }
                let months = (0..<PracticeRules.WEEKS).map { PracticeRules.month(weekStart: grid.cells[$0 * 7], calendar: calendar) }
                #expect(months == r.grid.months, "\(where_)")
            }
        }
    }

    @Test func goldensCoverEveryState() throws {
        let ranges = try Self.golden().scenarios.flatMap(\.ranges)
        #expect(ranges.contains { $0.emptyText != nil })
        #expect(ranges.contains { $0.figures.last?.label == "Streak" })
        #expect(ranges.contains { $0.figures.last?.label == "Last practice" })
        #expect(ranges.contains { $0.topicsEmpty == "No practice in the last 7 days." })
        #expect(ranges.contains { $0.topicsEmpty == "No practice in the last 30 days." })
        #expect(ranges.contains { ($0.topics ?? []).contains { $0.detail.contains(" · ") } })
        #expect(Set(ranges.flatMap(\.grid.shades)) == [0, 1, 2, 3, 4])
    }

    @Test func tipAndTopicsEmptyCopy() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let day = Date(timeIntervalSince1970: 1_792_065_600)  // Thu 2026-10-15 12:00 UTC
        #expect(PracticeRules.tip(day, 3, calendar: calendar) == "Oct 15 — 3")
        #expect(PracticeRules.topicsEmpty(nil) == "No practice yet.")
    }
}
