import Foundation

/// Achievements (src/data/badges.ts): milestones worked out from what the app already saves. Each
/// check is a pure function of progress and the role; a badge is recorded the first time its check
/// passes (`ProgressStore.awardBadges`, with `newlyEarned`) and never taken back. Badges reward
/// habits and progress; they never feed readiness.
enum Badges {
    /// A badge's outline kind is the emblem's (`BadgeArt.Kind`, the web's `BadgeKind`).
    typealias Kind = BadgeArt.Kind

    /// Whether a badge is earned now, and where the student stands toward a count badge.
    struct Check: Hashable, Sendable {
        var earned: Bool
        var have: Int?
        var need: Int?
    }

    /// What a check reads, worked out once for all the badges: the progress, the role's readiness,
    /// the days with practice and the scored attempts.
    struct Context: Sendable {
        var progress: Progress.State
        var now: Double
        var ready: Readiness.Report
        var days: Set<String>
        /// Every scored attempt, oldest first per question, out of 10 (`attempts`).
        var scores: [[Int]]
    }

    struct Badge: Sendable {
        var id: String
        var name: String
        /// How it's earned, in a line.
        var detail: String
        var kind: Kind
        var check: @Sendable (Context) -> Check
    }

    /// A badge with where it stands: earned (checked now, or recorded earlier: an earned badge
    /// stays earned), when it was recorded, and progress toward a count badge.
    struct Status: Hashable, Sendable, Identifiable {
        var id: String
        var name: String
        var detail: String
        var kind: Kind
        var earned: Bool
        var have: Int?
        var need: Int?
        var at: Double?
    }

    /// Every scored attempt, oldest first per question, with its score out of 10.
    private static func attempts(_ p: Progress.State) -> [[Int]] {
        p.drills.keys.sorted().map { id in
            (p.drills[id]?.attempts ?? []).filter { !$0.points.isEmpty }
                .map { Drill.outOf10($0.points, $0.helped ?? false, $0.delivery, $0.hinted ?? false) }
        }
    }

    /// How many concepts the student last showed they understand in a study session's quick check,
    /// across sessions.
    private static func understoodConcepts(_ p: Progress.State) -> Int {
        var latest: [String: Progress.SessionMark] = [:]
        for lesson in p.sessions.keys.sorted() {
            for (id, v) in p.sessions[lesson] ?? [:] where latest[id].map({ v.at > $0.at }) ?? true {
                latest[id] = v
            }
        }
        return latest.values.filter { $0.status == .understood }.count
    }

    private static func count(_ have: Int, _ need: Int) -> Check {
        Check(earned: have >= need, have: min(have, need), need: need)
    }

    private static let ROLE_SHORT: [String: String] = [
        "Investment Banking": "IB",
        "Private Equity": "PE",
        "Restructuring": "RX",
        "Hedge Fund / Equity Research": "HF / ER",
        "Corporate FP&A": "FP&A",
        "Sales & Trading": "S&T",
    ]

    /// Lowercase letters, with every other run a dash and none at the ends.
    private static func slug(_ s: String) -> String {
        var out = ""
        var dash = false
        for c in s.lowercased() {
            if c.isASCII && c.isLetter {
                if dash && !out.isEmpty { out.append("-") }
                dash = false
                out.append(c)
            } else {
                dash = true
            }
        }
        return out
    }

    /// A category's name on its achievement: short enough to read at a glance.
    private static let CATEGORY_NAME: [String: String] = [
        "Accounting": "Accounting",
        "EV / Equity Value / Capital Structure": "EV",
        "Valuation": "Valuation",
        "M&A": "M&A",
        "LBO / Sponsors": "LBO",
        "Financial Modeling / Excel Logic": "Modeling",
        "Corporate Finance / Markets": "Corp Fin",
        "Brainteasers": "Brainteasers",
        "Industry / Deal Judgment": "Industry",
        "Behavioral / Practical Judgment": "Behavioral",
    ]

    /// Only categories that matter for a role count: 15 or more always- or usually-asked questions
    /// (the rule for a category's mock interview).
    private static let MIN_CATEGORY = 15

    /// The badges for a role in the order shown: the fixed ones, three readiness badges (Technical
    /// halfway, Technical ready, ready for the role), a Ready badge for each category on its list,
    /// then the counts, streaks, mocks and games. Readiness and category badges earned under another
    /// role stay listed (the student changed role): badges are kept once earned.
    static func badgesFor(_ role: String, _ progress: Progress.State? = nil, in catalog: Catalog) -> [Badge] {
        func kept(_ b: Badge) -> Bool { progress?.badges[b.id] != nil }
        // A badge for a role or category that isn't the current one is listed only once earned.
        func listed(_ b: Badge, _ current: Bool) -> [Badge] {
            if current { return [b] }
            guard kept(b) else { return [] }
            var earned = b
            earned.check = { _ in Check(earned: true) }
            return [earned]
        }
        let fixed = [
            Badge(id: "first-drill", name: "First Drill", detail: "Drill your first question.", kind: .first) {
                Check(earned: $0.scores.contains { !$0.isEmpty })
            },
            Badge(id: "first-nailed", name: "First Nailed It", detail: "Nail a question: every key point, well built.", kind: .first) {
                Check(earned: $0.scores.contains { $0.contains(10) })
            },
            Badge(id: "first-study", name: "First Study Session", detail: "Work through a concept in a study session.", kind: .first) {
                Check(earned: $0.progress.sessions.values.contains { !$0.isEmpty })
            },
            Badge(id: "first-mock", name: "First Mock Interview", detail: "Finish a mock interview.", kind: .first) {
                Check(earned: $0.progress.mocks.values.contains(where: \.done))
            },
        ]
        let levels = Curriculum.ROLES.flatMap { r -> [Badge] in
            let short = ROLE_SHORT[r] ?? r
            let id = slug(short)
            return [
                Badge(
                    id: "technical-half-\(id)", name: "\(short) Technical 50%",
                    detail: "Get halfway to Managing Director in Technical for \(r).", kind: .level
                ) { Check(earned: $0.ready.technical.goalProgress >= 0.5) },
                Badge(
                    id: "technical-ready-\(id)", name: "\(short) Technical Ready",
                    detail: "Reach Managing Director in Technical for \(r).", kind: .level
                ) { Check(earned: $0.ready.technical.done) },
                Badge(
                    id: "ready-\(id)", name: "Ready for \(short)",
                    detail: "Be ready for \(r): Technical at Managing Director and every Behavioral milestone done.", kind: .level
                ) { Check(earned: $0.ready.ready) },
            ].flatMap { listed($0, r == role) }
        }
        // Behavioral is measured by its milestones, not by Technical, so it has no category badge.
        let onList = Dictionary(
            Relevance.yourList(role, in: catalog).map { ($0.topic, $0.always.count + $0.usually.count) },
            uniquingKeysWith: { first, _ in first }
        )
        let categories = Curriculum.technicalChaptersFor(role, in: catalog).flatMap { c in
            listed(
                Badge(
                    id: "category-\(slug(c))", name: "\(CATEGORY_NAME[c] ?? c) Ready",
                    detail: "Reach Managing Director on \(c).", kind: .category
                ) { ctx in Check(earned: ctx.ready.card.topics.contains { $0.topic == c && $0.done }) },
                (onList[c] ?? 0) >= MIN_CATEGORY
            )
        }
        var rest: [Badge] = [10, 50, 150].map { n in
            Badge(id: "nailed-\(n)", name: "Nailed \(n)", detail: "Nail \(n) different questions.", kind: .nailed) {
                count($0.scores.filter { $0.contains(10) }.count, n)
            }
        }
        rest += [
            Badge(id: "comeback", name: "Shaky to Nailed", detail: "Nail a question you were Shaky on before.", kind: .nailed) {
                Check(earned: $0.scores.contains { scores in
                    guard let shaky = scores.firstIndex(where: { QuestionMeta.bandOf(Double($0)) == .shaky }) else { return false }
                    return scores[(shaky + 1)...].contains(10)
                })
            },
            Badge(id: "concepts-10", name: "10 Concepts Learned", detail: "Show you understand 10 concepts in study sessions.", kind: .learning) {
                count(understoodConcepts($0.progress), 10)
            },
        ]
        rest += [3, 7, 14].map { n in
            Badge(id: "streak-\(n)", name: "\(n)-Day Streak", detail: "Drill, study, interview or play \(n) days in a row.", kind: .streak) {
                count(Activity.streaks($0.days, now: $0.now).longest, n)
            }
        }
        rest += [
            // The final-round mock: the Superday for Investment Banking, the Advanced Interview elsewhere
            Badge(id: "superday", name: "Superday Survivor", detail: "Finish a Superday mock interview.", kind: .mock) {
                Check(earned: $0.progress.mocks.values.contains { $0.done && Behavioral.mockKindOf($0) == .final })
            },
            Badge(id: "flawless-mock", name: "Flawless Mock", detail: "Nail every answer in a mock interview of 4 or more questions.", kind: .mock) {
                Check(earned: $0.progress.mocks.values.contains { m in
                    let answers = m.rounds.flatMap(\.answers)
                    return m.done && answers.count >= 4 && answers.allSatisfy { $0.score == 10 }
                })
            },
            // The daily games
            Badge(id: "first-game", name: "First Brain Teaser", detail: "Finish a daily brain teaser.", kind: .game) {
                Check(earned: !$0.progress.games.isEmpty)
            },
            Badge(id: "perfect-puzzle", name: "Perfect Puzzle", detail: "Solve a daily brain teaser with no mistakes.", kind: .game) {
                Check(earned: $0.progress.games.values.contains { $0.solved && $0.mistakes == 0 })
            },
            Badge(id: "daily-puzzler", name: "7-Day Puzzler", detail: "Play a daily brain teaser 7 days in a row.", kind: .game) {
                count(Activity.streaks(Set($0.progress.games.keys.map { String($0.suffix(10)) }), now: $0.now, freeze: false).longest, 7)
            },
            Badge(id: "games-25", name: "25 Brain Teasers", detail: "Finish 25 daily brain teasers.", kind: .game) {
                count($0.progress.games.count, 25)
            },
        ]
        return fixed + levels + categories + rest
    }

    /// Each badge for the role, in order, with whether it's earned (checked now, or recorded earlier:
    /// an earned badge stays earned), when it was recorded, and progress toward a count badge.
    static func badgeStatus(
        _ progress: Progress.State, _ role: String, now: Double = Progress.now(), ready: Readiness.Report? = nil, in catalog: Catalog
    ) -> [Status] {
        let ctx = Context(
            progress: progress, now: now,
            ready: ready ?? Readiness.readiness(role, progress, in: catalog),
            days: Activity.practiceDays(progress),
            scores: attempts(progress)
        )
        return badgesFor(role, progress, in: catalog).map { b in
            let c = b.check(ctx)
            let at = progress.badges[b.id]?.at
            return Status(
                id: b.id, name: b.name, detail: b.detail, kind: b.kind,
                earned: c.earned || at != nil, have: c.have, need: c.need, at: at
            )
        }
    }

    /// The ids of badges whose check passes now but aren't recorded yet: record them with
    /// `ProgressStore.awardBadges`. An existing student's first open earns everything already
    /// behind them.
    static func newlyEarned(_ progress: Progress.State, _ role: String, now: Double = Progress.now(), in catalog: Catalog) -> [String] {
        badgeStatus(progress, role, now: now, in: catalog).filter { $0.earned && $0.at == nil }.map(\.id)
    }
}
