import Foundation

/// Practice over time (src/data/activity.ts), from the timestamps already saved with progress: every
/// question answered (drills, and mock interview answers, which are saved as drill attempts) and
/// every study concept worked through. Days are local calendar days. Times are milliseconds since
/// 1970, as the web stores them; day arithmetic keeps the web's fixed 24-hour steps.
enum Activity {
    struct Day: Hashable, Sendable {
        var answered = 0
        var concepts = 0
    }

    /// The figures for a range (`practiceStats`).
    struct Stats: Hashable, Sendable {
        var answered: Int
        var concepts: Int
        var activeDays: Int
        var streak: Int
        /// Whole days since the last practice of any kind, or nil if there's none.
        var sinceLast: Double?
    }

    /// One week of the score trend (`scoreByWeek`).
    struct Week: Hashable, Sendable {
        var start: Double
        var answers: Int
        var average: Double?
    }

    static let DAY: Double = 86_400_000

    /// Built once (it was built on every call, once per attempt per pass); the time zone follows the
    /// device's as it changes.
    private static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .autoupdatingCurrent
        return c
    }()

    private static func date(_ t: Double) -> Date { Date(timeIntervalSince1970: t / 1000) }

    /// `Math.round`: halves go up, also for negative numbers.
    private static func jsRound(_ x: Double) -> Double { (x + 0.5).rounded(.down) }

    /// "2026-10-09", the local calendar day of `t`.
    static func dayKey(_ t: Double) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date(t))
        let pad = { (n: Int) in n < 10 ? "0\(n)" : "\(n)" }
        return "\(c.year ?? 0)-\(pad(c.month ?? 0))-\(pad(c.day ?? 0))"
    }

    static func startOfDay(_ t: Double) -> Double {
        calendar.startOfDay(for: date(t)).timeIntervalSince1970 * 1000
    }

    /// Sunday of `t`'s week, at midnight (the web's `startOfDay(t) - getDay() * DAY`).
    private static func startOfWeek(_ t: Double) -> Double {
        let weekday = calendar.component(.weekday, from: date(t)) - 1  // Sunday is 1 in Calendar.
        return startOfDay(t) - Double(weekday) * DAY
    }

    // MARK: Events

    private enum Kind { case answered, concepts }

    /// Every practice event: when, and what kind.
    private struct Event {
        var at: Double
        var kind: Kind
    }

    private static func events(_ p: Progress.State) -> [Event] {
        var out: [Event] = []
        for record in p.drills.values {
            if let attempts = record.attempts, !attempts.isEmpty {
                for a in attempts { out.append(Event(at: a.at, kind: .answered)) }
            } else {
                out.append(Event(at: record.at, kind: .answered))
            }
        }
        for concepts in p.sessions.values {
            for mark in concepts.values { out.append(Event(at: mark.at, kind: .concepts)) }
        }
        return out
    }

    private static func count(_ list: [Event], _ kind: Kind) -> Int { list.lazy.filter { $0.kind == kind }.count }

    private static func rangeStart(_ days: Int?, _ now: Double) -> Double {
        guard let days else { return -.infinity }
        return startOfDay(now) - Double(days - 1) * DAY
    }

    // MARK: Readers

    /// Answers and concepts on each local day, keyed by `dayKey`.
    static func activityByDay(_ p: Progress.State) -> [String: Day] {
        byDay(events(p))
    }

    private static func byDay(_ events: [Event]) -> [String: Day] {
        var days: [String: Day] = [:]
        for e in events {
            switch e.kind {
            case .answered: days[dayKey(e.at), default: Day()].answered += 1
            case .concepts: days[dayKey(e.at), default: Day()].concepts += 1
            }
        }
        return days
    }

    static func total(_ d: Day?) -> Int { d.map { $0.answered + $0.concepts } ?? 0 }

    /// Days with any practice, for streaks: answers, study checks, a finished mock interview or a
    /// finished daily game, as `dayKey`s.
    static func practiceDays(_ p: Progress.State) -> Set<String> {
        var days = Set(activityByDay(p).keys)
        for m in p.mocks.values where m.done { days.insert(dayKey(m.updatedAt)) }
        for g in p.games.values { days.insert(dayKey(g.at)) }
        return days
    }

    /// The `dayKey` of the calendar day before `key` (YYYY-MM-DD); nil for a key that isn't one.
    private static func dayBefore(_ key: String) -> String? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        // Noon, so no daylight-saving gap can land on another day.
        let noon = DateComponents(year: parts[0], month: parts[1], day: parts[2] - 1, hour: 12)
        return calendar.date(from: noon).map { dayKey($0.timeIntervalSince1970 * 1000) }
    }

    /// Consecutive days with practice: the current run (ending today, or yesterday while today has
    /// none yet, so a streak isn't shown as broken in the morning) and the longest ever. Days are
    /// counted on the calendar, so a daylight-saving change can't skip or repeat one.
    static func streaks(_ days: Set<String>, now: Double = Progress.now()) -> (current: Int, longest: Int) {
        let cal = calendar
        let today = cal.startOfDay(for: date(now))
        func back(_ n: Int) -> String { dayKey(cal.date(byAdding: .day, value: -n, to: today)!.timeIntervalSince1970 * 1000) }
        var current = 0
        var n = days.contains(back(0)) ? 0 : 1
        while days.contains(back(n)) {
            current += 1
            n += 1
        }
        // Days after today don't count (saved data can't be ahead of now).
        var longest = 0
        var run = 0
        var prev = ""
        for key in days.filter({ $0 <= back(0) }).sorted() {
            run = prev == dayBefore(key) ? run + 1 : 1
            longest = max(longest, run)
            prev = key
        }
        return (current, max(longest, current))
    }

    /// The figures for a range: the last `days` days including today, or everything when nil.
    static func practiceStats(_ p: Progress.State, _ days: Int?, now: Double = Progress.now()) -> Stats {
        let all = events(p)
        let from = rangeStart(days, now)
        let inRange = all.filter { $0.at >= from }
        return Stats(
            answered: count(inRange, .answered),
            concepts: count(inRange, .concepts),
            activeDays: Set(inRange.map { dayKey($0.at) }).count,
            streak: streaks(practiceDays(p), now: now).current,
            sinceLast: all.map(\.at).max().map { jsRound((startOfDay(now) - startOfDay($0)) / DAY) }
        )
    }

    /// Practice so far this week (Sunday to today), the unit of the weekly goal.
    static func practiceThisWeek(_ p: Progress.State, now: Double = Progress.now()) -> Int {
        let from = startOfWeek(now)
        return events(p).lazy.filter { $0.at >= from }.count
    }

    /// Average drill score (out of 10) for each of the last `weeks` weeks, oldest first, with how
    /// many scored answers it rests on; nil for a week without any. Mock interview answers count too.
    static func scoreByWeek(_ p: Progress.State, _ weeks: Int = 12, now: Double = Progress.now()) -> [Week] {
        guard weeks > 0 else { return [] }
        let first = startOfWeek(now) - Double(weeks - 1) * 7 * DAY
        var totals = [Double](repeating: 0, count: weeks)
        var answers = [Int](repeating: 0, count: weeks)
        for record in p.drills.values {
            for a in record.attempts ?? [] {
                // Rounded: a daylight-saving change makes some weeks an hour long or short.
                let i = jsRound((startOfWeek(a.at) - first) / (7 * DAY))
                guard i >= 0, i < Double(weeks), !a.points.isEmpty else { continue }
                totals[Int(i)] += Double(Drill.outOf10(a.points, a.helped ?? false, a.delivery, a.hinted ?? false))
                answers[Int(i)] += 1
            }
        }
        return (0..<weeks).map { i in
            Week(
                start: first + Double(i) * 7 * DAY,
                answers: answers[i],
                average: answers[i] > 0 ? totals[i] / Double(answers[i]) : nil
            )
        }
    }
}
