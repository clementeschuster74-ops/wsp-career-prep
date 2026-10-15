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

    /// One topic's practice in a range (`practiceByTopic`).
    struct TopicPractice: Hashable, Sendable {
        var topic: String
        var total: Int
        var answered: Int
        var concepts: Int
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

    private static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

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

    /// Every practice event: when, what kind, and its topic.
    private struct Event {
        var at: Double
        var kind: Kind
        var topic: String?
    }

    /// `chapterOf({ id })`: the topic of the section an id (minus its trailing `-<digits>`) names.
    private static func topicOf(_ id: String, _ sectionTopic: [String: String]) -> String? {
        var section = Substring(id)
        if let dash = id.lastIndex(of: "-") {
            let tail = id[id.index(after: dash)...]
            if !tail.isEmpty && tail.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }) { section = id[..<dash] }
        }
        return sectionTopic[String(section)]
    }

    private static func events(_ p: Progress.State, in catalog: Catalog) -> [Event] {
        let sectionTopic = Dictionary(
            catalog.chapters.flatMap { c in c.sections.map { ($0.id, c.name) } },
            uniquingKeysWith: { first, _ in first }
        )
        var out: [Event] = []
        for (id, record) in p.drills {
            let topic = topicOf(id, sectionTopic)
            if let attempts = record.attempts, !attempts.isEmpty {
                for a in attempts { out.append(Event(at: a.at, kind: .answered, topic: topic)) }
            } else {
                out.append(Event(at: record.at, kind: .answered, topic: topic))
            }
        }
        for (lessonId, concepts) in p.sessions {
            let topic = Sessions.findLesson(lessonId, in: catalog)?.chapter
            for mark in concepts.values { out.append(Event(at: mark.at, kind: .concepts, topic: topic)) }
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
    static func activityByDay(_ p: Progress.State, in catalog: Catalog) -> [String: Day] {
        byDay(events(p, in: catalog))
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

    /// What was practiced in a range, by topic, most practiced first. Ties follow the curriculum's
    /// topic order (the web keeps first-seen order, which a Swift dictionary doesn't record).
    static func practiceByTopic(
        _ p: Progress.State, _ days: Int?, now: Double = Progress.now(), in catalog: Catalog
    ) -> [TopicPractice] {
        let from = rangeStart(days, now)
        var byTopic: [String: [Event]] = [:]
        for e in events(p, in: catalog) {
            if let topic = e.topic, e.at >= from { byTopic[topic, default: []].append(e) }
        }
        let order = Dictionary(
            catalog.chapters.enumerated().map { ($0.element.name, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )
        return byTopic
            .map { topic, list in
                TopicPractice(topic: topic, total: list.count, answered: count(list, .answered), concepts: count(list, .concepts))
            }
            .sorted { a, b in
                a.total != b.total ? a.total > b.total : (order[a.topic] ?? .max, a.topic) < (order[b.topic] ?? .max, b.topic)
            }
    }

    /// The figures for a range: the last `days` days including today, or everything when nil.
    static func practiceStats(
        _ p: Progress.State, _ days: Int?, now: Double = Progress.now(), in catalog: Catalog
    ) -> Stats {
        let all = events(p, in: catalog)
        let from = rangeStart(days, now)
        let inRange = all.filter { $0.at >= from }
        let practiced = byDay(all)
        // Consecutive days with practice, ending today, or yesterday if today has none yet.
        var streak = 0
        var day = startOfDay(now)
        if practiced[dayKey(day)] == nil { day -= DAY }
        while practiced[dayKey(day)] != nil {
            streak += 1
            day -= DAY
        }
        return Stats(
            answered: count(inRange, .answered),
            concepts: count(inRange, .concepts),
            activeDays: Set(inRange.map { dayKey($0.at) }).count,
            streak: streak,
            sinceLast: all.map(\.at).max().map { jsRound((startOfDay(now) - startOfDay($0)) / DAY) }
        )
    }

    /// Practice so far this week (Sunday to today), the unit of the weekly goal.
    static func practiceThisWeek(_ p: Progress.State, now: Double = Progress.now(), in catalog: Catalog) -> Int {
        let from = startOfWeek(now)
        return events(p, in: catalog).lazy.filter { $0.at >= from }.count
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
                totals[Int(i)] += Double(Drill.outOf10(a.points, a.helped ?? false))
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

    private static let STEPS: [String: Int] = ["ArrowUp": -1, "ArrowDown": 1, "ArrowLeft": -7, "ArrowRight": 7]

    /// The practice grid's keyboard: the day a key moves focus to from day `i`, where days `first`
    /// to `last` (today) are shown. Keys use the web's names ("ArrowUp", "Home", …). Arrows stop at
    /// the edges, Home is the first day shown, End is today; nil for other keys. VoiceOver's
    /// adjustable action uses "ArrowRight" / "ArrowLeft" to move a week.
    static func nextDay(_ key: String, _ i: Int, _ first: Int, _ last: Int) -> Int? {
        if key == "Home" { return first }
        if key == "End" { return last }
        guard let step = STEPS[key] else { return nil }
        let to = i + step
        return to < first ? i : min(last, to)
    }
}
