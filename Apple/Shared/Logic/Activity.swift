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

    /// Sunday of `t`'s week, at midnight (the web's `startOfWeek`).
    private static func startOfWeek(_ t: Double) -> Double {
        let weekday = calendar.component(.weekday, from: date(t)) - 1  // Sunday is 1 in Calendar.
        let today = calendar.startOfDay(for: date(t))
        // On the calendar, so a daylight-saving week starts at midnight too, not an hour off.
        return (calendar.date(byAdding: .day, value: -weekday, to: today) ?? today).timeIntervalSince1970 * 1000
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

    /// Where the last `days` calendar days, today included, begin; counted on the calendar, as the
    /// web's, so a daylight-saving change can't make the range an hour short or long.
    private static func rangeStart(_ days: Int?, _ now: Double) -> Double {
        guard let days else { return -.infinity }
        let today = calendar.startOfDay(for: date(now))
        return (calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today).timeIntervalSince1970 * 1000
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
        var days = Set(activityByDay(p).keys).union(p.days.keys)  // `days` outlasts pruned attempts.
        for m in p.mocks.values where m.done { days.insert(dayKey(m.updatedAt)) }
        for g in p.games.values { days.insert(dayKey(g.at)) }
        return days
    }

    /// The run so far and the streak freezes (`streakState`).
    struct Streak: Hashable, Sendable {
        var current: Int
        var longest: Int
        /// Freezes held, 0 to `FREEZE_MAX`.
        var freezes: Int
        /// Missed days a freeze covered, as `dayKey`s.
        var frozen: Set<String>
        /// More days in a row to earn the next freeze; 0 while holding the most.
        var toNext: Int
    }

    /// Every `FREEZE_EVERY` days in a row earn a freeze, up to `FREEZE_MAX` held.
    static let FREEZE_EVERY = 7
    static let FREEZE_MAX = 2

    /// Consecutive days with practice: the current run (today counts once practiced; until then the
    /// run stands, so a streak isn't shown as broken in the morning) and the longest ever. Days are
    /// counted on the calendar, so a daylight-saving change can't skip or repeat one. Streak freezes
    /// repair a break on their own: a missed day spends one and the run carries on over it (that
    /// day adds nothing). All of it is worked out from the practice days, so nothing more is saved.
    /// `freeze` false counts plain runs (the daily puzzle).
    static func streakState(_ days: Set<String>, now: Double = Progress.now(), freeze: Bool = true) -> Streak {
        let cal = calendar
        let today = cal.startOfDay(for: date(now))
        let todayKey = dayKey(now)
        var state = Streak(current: 0, longest: 0, freezes: 0, frozen: [], toNext: 0)
        var earning = 0
        // Days after today don't count (saved data can't be ahead of now).
        if let first = days.filter({ $0 <= todayKey }).min() {
            let parts = first.split(separator: "-").compactMap { Int($0) }
            // Noon, so no daylight-saving gap can land on another day.
            var day = cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) ?? today
            while true {
                let key = dayKey(day.timeIntervalSince1970 * 1000)
                if key > todayKey { break }
                if days.contains(key) {
                    state.current += 1
                    state.longest = max(state.longest, state.current)
                    if freeze {
                        earning += 1
                        if earning == FREEZE_EVERY {
                            earning = 0
                            state.freezes = min(FREEZE_MAX, state.freezes + 1)
                        }
                    }
                } else if key == todayKey {
                    // Today isn't over: the run stands until it is.
                } else if state.current > 0 && state.freezes > 0 {
                    state.freezes -= 1
                    state.frozen.insert(key)
                } else {
                    state.current = 0
                    earning = 0
                }
                day = cal.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)
            }
        }
        state.toNext = freeze && state.freezes < FREEZE_MAX ? FREEZE_EVERY - earning : 0
        return state
    }

    /// The run and the longest, freezes counted (`streaks`).
    static func streaks(_ days: Set<String>, now: Double = Progress.now(), freeze: Bool = true) -> (current: Int, longest: Int) {
        let s = streakState(days, now: now, freeze: freeze)
        return (s.current, s.longest)
    }

    /// The figures for a range: the last `days` days including today, or everything when nil. The
    /// days practiced (and so the streak and the time since the last) are counted as practiceDays
    /// counts them, as on the web, so every place that shows them agrees.
    static func practiceStats(_ p: Progress.State, _ days: Int?, now: Double = Progress.now()) -> Stats {
        let from = rangeStart(days, now)
        let inRange = events(p).filter { $0.at >= from }
        let active = practiceDays(p)
        let today = dayKey(now)
        let practiced = active.filter { $0 <= today }  // Saved data can't be ahead of now.
        let first = days == nil ? "" : dayKey(from)
        return Stats(
            answered: count(inRange, .answered),
            concepts: count(inRange, .concepts),
            activeDays: practiced.filter { $0 >= first }.count,
            streak: streaks(active, now: now).current,
            sinceLast: practiced.max().map { jsRound((startOfDay(now) - keyStart($0)) / DAY) }
        )
    }

    /// Local midnight of a `dayKey` (the web's `new Date(y, m - 1, d)`).
    private static func keyStart(_ key: String) -> Double {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        let day = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        return (day ?? date(0)).timeIntervalSince1970 * 1000
    }

    /// Practice so far this week (Sunday to today), the unit of the weekly goal.
    static func practiceThisWeek(_ p: Progress.State, now: Double = Progress.now()) -> Int {
        let from = startOfWeek(now)
        return events(p).lazy.filter { $0.at >= from }.count
    }

    /// This week's practice a day at a time, Sunday to Saturday (days still ahead are 0).
    static func weekByDay(_ p: Progress.State, now: Double = Progress.now()) -> [Int] {
        let days = activityByDay(p)
        let sunday = date(startOfWeek(now))
        return (0..<7).map { i in
            let day = calendar.date(byAdding: .day, value: i, to: sunday) ?? sunday
            return total(days[dayKey(day.timeIntervalSince1970 * 1000)])
        }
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
