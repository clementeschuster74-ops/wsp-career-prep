import Foundation

/// The Report Card (src/data/readiness.ts): how ready the student is for a role, from how they've
/// drilled.
///
/// Readiness rests on the role's always- and usually-asked questions (`Relevance.yourList`, the
/// list Questions opens on), not everything that might come up. Two things are measured on them,
/// and shown separately, because they need different fixes:
///   coverage: how many of those questions they've practiced
///   strength: their average latest score on the ones they've practiced
/// The first levels go by the lower of what the two support, so a few great drills can't look far
/// along, and lots of shaky ones can't either. The top level is stricter: every always-asked
/// question practiced with none under 5 (those are the ones they'll almost certainly get), 90% of
/// the usually-asked ones, a `GOAL_AVERAGE` average, and at Comprehensive depth a quarter of the
/// sometimes-asked ones. Each topic gets its level the same way from its own questions; a topic
/// with only sometimes-asked ones for the role isn't graded. Topics come in the list's order, the
/// same as the Question Bank's topic tabs.
enum Readiness {
    /// Career-ladder labels are tongue-in-cheek; drills still measure practice, not interview
    /// outcomes.
    enum Level: String, Codable, CaseIterable, Hashable, Sendable {
        case intern = "Intern"
        case analyst = "Analyst"
        case associate = "Associate"
        case managingDirector = "Managing Director"
    }

    static let LEVELS: [Level] = Level.allCases
    /// The average the top level takes: the goal for every score.
    static let GOAL_AVERAGE = 8.5

    /// What the levels below the top need (index = level): share of the questions practiced, and
    /// average score.
    private struct Need: Sendable {
        let coverage: Double
        let strength: Double
    }
    private static let NEEDS = [
        Need(coverage: 0, strength: 0),
        Need(coverage: 0.25, strength: 6),
        Need(coverage: 0.6, strength: 7.5),
    ]
    /// The top level's share of the usually-asked questions practiced, and of the sometimes-asked
    /// ones at Comprehensive depth.
    private static let TOP_USUALLY = 0.9
    private static let TOP_EXTRA = 0.25

    /// What's left to the goal, Managing Director, in the order to do it.
    struct ToGoal: Codable, Hashable, Sendable {
        /// Questions still to practice.
        var more: Int
        /// The average to reach (`GOAL_AVERAGE`).
        var strength: Double
        var needsStrength: Bool
        /// Always-asked questions whose latest score is under 5.
        var alwaysLow: Int
        /// Sometimes-asked questions still to practice (Comprehensive depth).
        var extraMore: Int
    }

    /// Coverage and strength over the always- and usually-asked questions, the level they support,
    /// and what's left to the top level.
    struct Measure: Codable, Hashable, Sendable {
        var level: Level
        var levelIndex: Int
        /// How far along the way to the next level, 0 to 1 (the ladder's fill).
        var progress: Double
        var done: Bool
        var toGoal: ToGoal
        /// How close to the goal, 0 to 1.
        var goalProgress: Double
        var practiced: Int
        var total: Int
        var coverage: Double
        /// Average latest score on the practiced ones, to one decimal; nil when none is practiced.
        var strength: Double?
    }

    /// A topic's `Measure` (read through it: `grade.level`) and its questions by state.
    @dynamicMemberLookup
    struct TopicGrade: Hashable, Sendable {
        var measure: Measure
        var topic: String
        /// False when the topic has no always- or usually-asked questions for the role: no level,
        /// just its sometimes-asked ones (how many, and how many practiced).
        var graded: Bool
        var extra: Int
        var extraPracticed: Int
        /// Always- and usually-asked questions not practiced yet, and practiced ones by latest
        /// score: under 5, and 5–7.
        var untested: [Question]
        var practicedQuestions: [Question]
        var low: [Question]
        var mid: [Question]
        /// Sometimes-asked questions (Comprehensive depth) not practiced yet.
        var extraUntested: [Question]

        subscript<T>(dynamicMember keyPath: KeyPath<Measure, T>) -> T { measure[keyPath: keyPath] }
    }

    struct ReportCard: Hashable, Sendable {
        var overall: Measure
        var topics: [TopicGrade]
    }

    typealias Drills = [String: Progress.DrillRecord]

    /// `Math.round(n * 10) / 10`; n is never negative here, where away-from-zero is JavaScript's
    /// round-half-up.
    private static func round1(_ n: Double) -> Double {
        (n * 10).rounded(.toNearestOrAwayFromZero) / 10
    }

    private static func score(_ x: Question, _ drills: Drills) -> Int? {
        Progress.lastScore(drills[x.id])
    }

    private static func practicedIn(_ xs: [Question], _ drills: Drills) -> [Question] {
        xs.filter { score($0, drills) != nil }
    }

    /// Under 5 on the latest try: the questions to redo first.
    private static func isLow(_ x: Question, _ drills: Drills) -> Bool {
        (score(x, drills) ?? 10) < 5
    }

    /// Coverage and strength over the always- and usually-asked questions, the level they support,
    /// and what's left to the top level (which `extra`, the sometimes-asked ones at Comprehensive
    /// depth, also counts toward).
    static func measure(_ always: [Question], _ usually: [Question], _ extra: [Question], _ drills: Drills) -> Measure {
        let core = always + usually
        let scores = core.compactMap { score($0, drills) }
        let practiced = scores.count
        let coverage = core.isEmpty ? 0 : Double(practiced) / Double(core.count)
        let strength: Double? = practiced > 0 ? round1(Double(scores.reduce(0, +)) / Double(practiced)) : nil
        let average = strength ?? 0
        let alwaysPracticed = practicedIn(always, drills).count
        let alwaysLow = always.filter { isLow($0, drills) }.count
        let usuallyPracticed = practicedIn(usually, drills).count
        let usuallyNeeded = Int((TOP_USUALLY * Double(usually.count)).rounded(.up))
        let extraPracticed = practicedIn(extra, drills).count
        let extraNeeded = Int((TOP_EXTRA * Double(extra.count)).rounded(.up))
        // What the top level takes in practice: every always-asked question and 90% of the
        // usually-asked.
        let topNeeded = always.count + usuallyNeeded
        let topPracticed = alwaysPracticed + min(usuallyPracticed, usuallyNeeded)
        let topShare = topNeeded > 0 ? Double(topPracticed) / Double(topNeeded) : 1
        let top = !core.isEmpty
            && topPracticed == topNeeded
            && alwaysLow == 0
            && average >= GOAL_AVERAGE
            && extraPracticed >= extraNeeded
        var level = 0
        for i in 1..<NEEDS.count {
            if coverage >= NEEDS[i].coverage && average >= NEEDS[i].strength { level = i } else { break }
        }
        if level == NEEDS.count - 1 && top { level = LEVELS.count - 1 }
        // How far along the way to the next level they are (the ladder's fill): the lesser of the
        // practice and strength progress, since the slower one is what holds them back.
        func along(_ value: Double, _ from: Double, _ to: Double) -> Double {
            to > from ? min(1, max(0, (value - from) / (to - from))) : 1
        }
        let progress: Double =
            if level == LEVELS.count - 1 {
                1
            } else if level == NEEDS.count - 1 {
                min(topShare, along(average, NEEDS[level].strength, GOAL_AVERAGE))
            } else {
                min(
                    along(coverage, NEEDS[level].coverage, NEEDS[level + 1].coverage),
                    along(average, level > 0 ? NEEDS[level].strength : 0, NEEDS[level + 1].strength)
                )
            }
        // The goal is the top level, Managing Director; the others are milestones on the way.
        // What's left to reach it, in the order to do it: practice the questions still needed,
        // redo the always-asked ones under 5 and raise the average, then (at Comprehensive depth)
        // practice some sometimes-asked ones.
        let toGoal = ToGoal(
            more: topNeeded - topPracticed,
            strength: GOAL_AVERAGE,
            needsStrength: !core.isEmpty && (average < GOAL_AVERAGE || alwaysLow > 0),
            alwaysLow: alwaysLow,
            extraMore: max(0, extraNeeded - extraPracticed)
        )
        let done = level == LEVELS.count - 1
        // How close to the goal, 0 to 1: its parts weighed equally (the extra only when there is
        // one). A topic with only sometimes-asked questions (not graded) only has that part.
        let extraProgress = extraNeeded > 0 ? min(1, Double(extraPracticed) / Double(extraNeeded)) : 1
        var parts: [Double] = []
        if !core.isEmpty {
            parts += [topShare, min(1, average / GOAL_AVERAGE) * (alwaysLow > 0 ? 0.9 : 1)]
        }
        if extraNeeded > 0 { parts.append(extraProgress) }
        let goalProgress = done ? 1 : parts.reduce(0, +) / Double(max(parts.count, 1))
        return Measure(
            level: LEVELS[level],
            levelIndex: level,
            progress: progress,
            done: done,
            toGoal: toGoal,
            goalProgress: goalProgress,
            practiced: practiced,
            total: core.count,
            coverage: coverage,
            strength: strength
        )
    }

    static func topicGrade(_ t: Relevance.ListTopic, _ drills: Drills) -> TopicGrade {
        // Always-asked first, so its next step starts with them
        let core = t.always + t.usually
        return TopicGrade(
            measure: measure(t.always, t.usually, t.sometimes, drills),
            topic: t.topic,
            graded: !core.isEmpty,
            extra: t.sometimes.count,
            extraPracticed: practicedIn(t.sometimes, drills).count,
            untested: core.filter { score($0, drills) == nil },
            practicedQuestions: practicedIn(core, drills),
            low: core.filter { isLow($0, drills) },
            mid: core.filter { x in
                guard let n = score(x, drills) else { return false }
                return n >= 5 && n <= 7
            },
            extraUntested: t.sometimes.filter { score($0, drills) == nil }
        )
    }

    /// Every topic on the role's list at the student's depth, in the list's order, and all of them
    /// together.
    static func reportCard(_ role: String, _ depth: String, _ drills: Drills, in catalog: Catalog) -> ReportCard {
        let list = Relevance.yourList(role, depth, in: catalog)
        let overall = measure(
            list.flatMap(\.always),
            list.flatMap(\.usually),
            list.flatMap(\.sometimes),
            drills
        )
        return ReportCard(overall: overall, topics: list.map { topicGrade($0, drills) })
    }

    /// The line under the ladder (src/components/report/ReportCard.tsx `goalText`): what's left to
    /// reach the goal, in the order to do it, e.g. "Left: practice 12 more questions · raise your
    /// average to 8.5 (now 5.2)."
    static func goalText(_ m: Measure) -> String {
        if m.done { return "You’ve reached it. Keep it fresh with a mock interview." }
        let g = m.toGoal
        func n(_ k: Int, _ what: String) -> String { "\(k) \(what)\(k == 1 ? "" : "s")" }
        var parts: [String] = []
        if g.more > 0 { parts.append("practice \(n(g.more, "more question"))") }
        if g.alwaysLow > 0 { parts.append("redo \(n(g.alwaysLow, "always-asked question")) scored under 5") }
        if (m.strength ?? 0) < g.strength {
            // g.strength is GOAL_AVERAGE, 8.5, which Swift and JavaScript both print as "8.5".
            let now = m.strength.map { " (now \(String(format: "%.1f", $0)))" } ?? ""
            parts.append("raise your average to \(g.strength)\(now)")
        }
        if g.extraMore > 0 { parts.append("practice \(n(g.extraMore, "sometimes-asked question"))") }
        return "Left: \(parts.joined(separator: " · "))."
    }
}
