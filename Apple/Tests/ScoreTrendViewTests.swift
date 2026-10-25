import Foundation
import Testing
@testable import WSPPrep

/// ScoreTrend.tsx has no web test; its rendered card is pinned through
/// Apple/scripts/goldens/score-trend.json (written by score-trend.goldens.tsx in jsdom, in UTC): for
/// an empty student and for the reviewers' demo progress on the day it was made and 40 and 90 days
/// later, the weeks scoreByWeek gave the card and what it rendered from them: the empty copy, each
/// column's accessible name, bar height and stagger, the axis labels, the live line, and where the
/// arrow keys, Home and End (and a hover) move the selection.
@MainActor
struct ScoreTrendViewTests {
    struct Golden: Decodable {
        let timeZone: String
        let scenarios: [Scenario]
        let fixed: [Fixed]
    }

    struct Scenario: Decodable {
        let label: String
        let weeks: [WeekRow]
        let emptyText: String?
        let columns: [Column]
        let axis: [String]
        let live: String?
        let keys: [Key]
        let hover: Hover?
    }

    struct WeekRow: Decodable {
        let start: Double
        let answers: Int
        let average: Double?
    }

    struct Column: Decodable {
        let label: String
        let height: String?
        let stagger: Int?
    }

    struct Key: Decodable {
        let key: String
        let from: Int
        let selected: Int
        let live: String
    }

    struct Hover: Decodable {
        let index: Int
        let live: String
        let selected: Int
    }

    struct Fixed: Decodable {
        let x: Double
        let text: String
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/score-trend.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    @Test func matchesTheWebsRenderedCard() throws {
        let golden = try Self.golden()
        let zone = try #require(TimeZone(identifier: golden.timeZone))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        #expect(golden.scenarios.count == 4)

        for s in golden.scenarios {
            let weeks = s.weeks.map { Activity.Week(start: $0.start, answers: $0.answers, average: $0.average) }
            #expect(weeks.count == ScoreTrendRules.WEEKS, "\(s.label)")
            guard ScoreTrendRules.hasScores(weeks) else {
                #expect(s.emptyText == ScoreTrendRules.EMPTY, "\(s.label)")
                #expect(s.columns.isEmpty && s.live == nil)
                continue
            }
            #expect(s.emptyText == nil, "\(s.label)")
            #expect(s.columns.count == weeks.count)
            for (i, column) in s.columns.enumerated() {
                #expect(ScoreTrendRules.describe(weeks, i, calendar: calendar) == column.label, "\(s.label) week \(i)")
                if let average = weeks[i].average {
                    let height = try #require(column.height)
                    #expect(Double(height.dropLast()) == ScoreTrendRules.barPercent(average), "\(s.label) week \(i)")
                    #expect(column.stagger == ScoreTrendRules.stagger(weeks, i), "\(s.label) week \(i)")
                } else {
                    #expect(column.height == nil && column.stagger == nil, "\(s.label) week \(i)")
                }
            }
            #expect((0..<weeks.count).map { ScoreTrendRules.axisLabel(weeks, $0, calendar: calendar) } == s.axis, "\(s.label)")
            // The line starts on this week.
            #expect(s.live == ScoreTrendRules.describe(weeks, ScoreTrendRules.LAST, calendar: calendar))
            for k in s.keys {
                let selected = ScoreTrendRules.target(k.key, from: k.from) ?? k.from
                #expect(selected == k.selected, "\(s.label) \(k.key) from \(k.from)")
                #expect(ScoreTrendRules.describe(weeks, selected, calendar: calendar) == k.live, "\(s.label) \(k.key)")
            }
            // A hover shows its week and leaves the selection where it was.
            let hover = try #require(s.hover)
            #expect(ScoreTrendRules.describe(weeks, hover.index, calendar: calendar) == hover.live)
            #expect(hover.selected == ScoreTrendRules.LAST)
        }
    }

    @Test func goldensCoverEveryState() throws {
        let scenarios = try Self.golden().scenarios
        #expect(scenarios.contains { $0.emptyText != nil })
        #expect(scenarios.contains { $0.emptyText == nil })
        let labels = scenarios.flatMap { $0.columns.map(\.label) }
        #expect(labels.contains { $0.hasPrefix("This week:") && $0.contains("on average across") })
        #expect(labels.contains { $0 == "This week: no scored drills" })
        #expect(labels.contains { $0.hasPrefix("Week of") && $0.contains("on average across") })
        #expect(labels.contains { $0.hasPrefix("Week of") && $0.hasSuffix("no scored drills") })
        let keys = scenarios.flatMap(\.keys)
        #expect(keys.contains { $0.key == "ArrowLeft" && $0.from == 0 && $0.selected == 0 })
        #expect(keys.contains { $0.key == "ArrowRight" && $0.from == ScoreTrendRules.LAST && $0.selected == ScoreTrendRules.LAST })
        #expect(keys.contains { $0.key == "Tab" })
    }

    /// `toFixed(1)` as the web's runtime gives it, exact ties (odd quarters) included.
    @Test func averagesRoundAsTheWebDoes() throws {
        for f in try Self.golden().fixed {
            #expect(Mock.toFixed1(f.x) == f.text, "\(f.x)")
        }
    }

    @Test func barsKeepAVisibleMinimum() {
        #expect(ScoreTrendRules.barPercent(0) == 2)
        #expect(ScoreTrendRules.barPercent(0.1) == 2)
        #expect(ScoreTrendRules.barPercent(10) == 100)
        #expect(ScoreTrendRules.plural(1, "answer") == "1 answer")
        #expect(ScoreTrendRules.clamp(-3) == 0)
        #expect(ScoreTrendRules.clamp(40) == ScoreTrendRules.LAST)
    }
}
