import Foundation

/// Readiness (src/data/readiness.ts): how ready the student is for a role, from how they've
/// drilled (Home's level).
///
/// Readiness rests on the role's always- and often-asked questions (`Relevance.yourList`, the list
/// Questions opens on), not everything that might come up. Two things are measured on them, and
/// shown separately, because they need different fixes:
///   coverage: how many of those questions they've practiced
///   strength: their average latest score on the ones they've practiced
/// The first levels go by the lower of what the two support, so a few great drills can't look far
/// along, and lots of shaky ones can't either. The top level is stricter: every always-asked
/// question practiced with none Shaky, 90% of the often-asked ones, and a `GOAL_AVERAGE` average.
/// Each topic gets its level the same way from its own questions. Rarely-asked questions are extra
/// practice and don't count. Students see bands, never these numbers. Topics come in the list's
/// order, the same as the Question Bank's topic tabs. This measures Technical only: Behavioral
/// questions count toward the Behavioral milestones instead.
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
    /// The top level's share of the often-asked questions practiced.
    static let TOP_USUALLY = 0.9

    /// What's left to the goal, Managing Director, in the order to do it.
    struct ToGoal: Codable, Hashable, Sendable {
        /// Questions still to practice.
        var more: Int
        /// The average to reach (`GOAL_AVERAGE`).
        var strength: Double
        var needsStrength: Bool
        /// Always-asked questions still Shaky on the latest try.
        var alwaysLow: Int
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
        /// The topic's always- and often-asked questions (the list topic it grades).
        var always: [Question]
        var usually: [Question]
        /// Always- and often-asked questions not practiced yet, and practiced ones by latest
        /// band: Shaky, and Almost There.
        var untested: [Question]
        var practicedQuestions: [Question]
        var low: [Question]
        var mid: [Question]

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

    /// Shaky on the latest try: the questions to redo first.
    private static func isLow(_ x: Question, _ drills: Drills) -> Bool {
        QuestionMeta.bandOf(score(x, drills).map(Double.init)) == .shaky
    }

    /// Coverage and strength over the always- and usually-asked questions, the level they support,
    /// and what's left to the top level.
    static func measure(_ always: [Question], _ usually: [Question], _ drills: Drills) -> Measure {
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
        // What the top level takes in practice: every always-asked question and 90% of the
        // often-asked.
        let topNeeded = always.count + usuallyNeeded
        let topPracticed = alwaysPracticed + min(usuallyPracticed, usuallyNeeded)
        let topShare = topNeeded > 0 ? Double(topPracticed) / Double(topNeeded) : 1
        let top = !core.isEmpty
            && topPracticed == topNeeded
            && alwaysLow == 0
            && average >= GOAL_AVERAGE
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
        // redo the always-asked ones still Shaky and raise the average.
        let toGoal = ToGoal(
            more: topNeeded - topPracticed,
            strength: GOAL_AVERAGE,
            needsStrength: !core.isEmpty && (average < GOAL_AVERAGE || alwaysLow > 0),
            alwaysLow: alwaysLow
        )
        let done = level == LEVELS.count - 1
        // How close to the goal, 0 to 1: its parts weighed equally.
        var parts: [Double] = []
        if !core.isEmpty {
            parts += [topShare, min(1, average / GOAL_AVERAGE) * (alwaysLow > 0 ? 0.9 : 1)]
        }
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
            measure: measure(t.always, t.usually, drills),
            topic: t.topic,
            always: t.always,
            usually: t.usually,
            untested: core.filter { score($0, drills) == nil },
            practicedQuestions: practicedIn(core, drills),
            low: core.filter { isLow($0, drills) },
            mid: core.filter { QuestionMeta.bandOf(score($0, drills).map(Double.init)) == .almost }
        )
    }

    /// Every technical topic on the role's list, in the list's order, and all of them together.
    /// Behavioral is left out: it's measured by milestones, not by this.
    static func reportCard(_ role: String, _ drills: Drills, in catalog: Catalog) -> ReportCard {
        let technical = Curriculum.technicalChaptersFor(role, in: catalog)
        let list = Relevance.yourList(role, in: catalog).filter { technical.contains($0.topic) }
        let overall = measure(list.flatMap(\.always), list.flatMap(\.usually), drills)
        return ReportCard(overall: overall, topics: list.map { topicGrade($0, drills) })
    }

    /// A role's readiness (src/data/readiness.ts `readiness`, decided in docs/unified-version-plan.md
    /// N3): Technical, the level students see (Managing Director is ready), plus the Behavioral
    /// milestones and the three mocks to pass. Ready means Technical at the top and every milestone
    /// done.
    struct Report: Hashable, Sendable {
        struct BehavioralStatus: Hashable, Sendable {
            var milestones: [Behavioral.Milestone]
            var done: Int
            var total: Int
        }

        var role: String
        var card: ReportCard
        var technical: Measure
        var behavioral: BehavioralStatus
        var mocks: [Behavioral.MockKind: Behavioral.MockProgress]
        var ready: Bool
    }

    static func readiness(_ role: String, _ progress: Progress.State, in catalog: Catalog) -> Report {
        let card = reportCard(role, progress.drills, in: catalog)
        let list = Behavioral.milestones(role, progress, in: catalog)
        let behavioral = Report.BehavioralStatus(milestones: list, done: list.filter(\.done).count, total: list.count)
        return Report(
            role: role,
            card: card,
            technical: card.overall,
            behavioral: behavioral,
            mocks: Dictionary(uniqueKeysWithValues: Behavioral.MOCKS.map { ($0, Behavioral.mockProgress(role, progress, $0, in: catalog)) }),
            ready: card.overall.done && behavioral.done == behavioral.total
        )
    }

    /// How many more of the always- and often-asked questions to practice for the next level (Home's
    /// "18 to Associate"); 0 at the top, or when only the average holds it back.
    static func questionsToNext(_ m: Measure) -> Int {
        if m.done { return 0 }
        if m.levelIndex == NEEDS.count - 1 { return m.toGoal.more }
        return max(0, Int((NEEDS[m.levelIndex + 1].coverage * Double(m.total)).rounded(.up)) - m.practiced)
    }

    /// What's left to reach the goal, in the order to do it (src/components/home/Home.tsx
    /// `goalText`), e.g. "Left: practice 12 more questions · bring your average close to Nailed It
    /// (now Shaky)."
    static func goalText(_ m: Measure) -> String {
        if m.done { return "You’ve reached it. Keep it fresh with a mock interview." }
        let g = m.toGoal
        func n(_ k: Int, _ what: String) -> String { "\(k) \(what)\(k == 1 ? "" : "s")" }
        var parts: [String] = []
        if g.more > 0 { parts.append("practice \(n(g.more, "more question"))") }
        if g.alwaysLow > 0 { parts.append("redo \(n(g.alwaysLow, "always-asked question")) still Shaky") }
        if (m.strength ?? 0) < g.strength {
            let now = m.strength.map { " (now \(QuestionMeta.bandLabel($0)))" } ?? ""
            parts.append("bring your average close to Nailed It\(now)")
        }
        return "Left: \(parts.joined(separator: " · "))."
    }
}
