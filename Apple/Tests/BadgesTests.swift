import Foundation
import Testing
@testable import WSPPrep

/// Badges (src/data/badges.ts) against the web code's outputs (badges.json, written by
/// Apple/scripts/goldens/badges.goldens.ts): every badge of Investment Banking and Private Equity
/// with whether it is earned, when it was recorded and the progress toward a count, plus the ids
/// `newlyEarned` reports, over progress states that reach each rule. Then badges.test.ts's rules the
/// states can't show.
struct BadgesTests {
    struct Row: Decodable, Equatable {
        let id: String
        let name: String
        let detail: String
        let kind: String
        let earned: Bool
        let have: Int?
        let need: Int?
        let at: Double?
    }

    struct Case: Decodable {
        let state: String
        let role: String
        let now: Double
        let progress: Progress.State
        let statuses: [Row]
        let newlyEarned: [String]
    }

    private struct Golden: Decodable {
        let cases: [Case]
    }

    private static func golden() throws -> [Case] {
        try MetaOrderGoldens.load(Golden.self, "badges").cases
    }

    static func rows(_ statuses: [Badges.Status]) -> [Row] {
        statuses.map {
            Row(id: $0.id, name: $0.name, detail: $0.detail, kind: $0.kind.rawValue, earned: $0.earned, have: $0.have, need: $0.need, at: $0.at)
        }
    }

    @Test func statusesAndNewlyEarnedMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let cases = try Self.golden()
        #expect(cases.count == 38)
        for c in cases {
            let label = "\(c.state) / \(c.role)"
            let statuses = Badges.badgeStatus(c.progress, c.role, now: c.now, in: catalog)
            #expect(Self.rows(statuses) == c.statuses, "\(label)")
            #expect(Badges.newlyEarned(c.progress, c.role, now: c.now, in: catalog) == c.newlyEarned, "\(label)")
        }
        // Every rule fires somewhere among the states.
        let earned = Set(cases.flatMap { $0.statuses.filter(\.earned).map(\.id) })
        for id in ["first-drill", "first-nailed", "first-study", "first-mock", "technical-half-ib", "technical-ready-ib", "ready-ib",
                   "category-accounting", "nailed-10", "nailed-50", "comeback", "concepts-10", "streak-3", "streak-7", "streak-14",
                   "superday", "flawless-mock", "first-game", "perfect-puzzle", "daily-puzzler", "games-25", "nailed-150"] {
            #expect(earned.contains(id), "\(id)")
        }
        // Progress toward a count: 60 nailed is 60 of 150.
        let sixty = try #require(cases.first { $0.state == "nailed 60" && $0.role == "Investment Banking" })
        let toward = try #require(sixty.statuses.first { $0.id == "nailed-150" })
        #expect(!toward.earned && toward.have == 60 && toward.need == 150)
    }

    /// Investment Banking lists 26: 4 firsts, 3 for the role, 5 categories, 14 counts, streaks,
    /// mocks and games. The ids and kinds are the emblems' (badge-art.json draws every one).
    @Test func theListIsTheWebsAndEveryBadgeHasAnEmblem() async throws {
        let catalog = try await ContentStore.shared.content()
        let list = Badges.badgesFor("Investment Banking", in: catalog)
        #expect(list.count == 26)
        #expect(Set(list.map(\.id)).count == 26)
        #expect(list.prefix(4).map(\.id) == ["first-drill", "first-nailed", "first-study", "first-mock"])
        #expect(list[4...6].map(\.id) == ["technical-half-ib", "technical-ready-ib", "ready-ib"])
        #expect(list.map(\.kind).filter { $0 == .category }.count == 5)
        struct Art: Decodable {
            let id: String
            let kind: String
        }
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/badge-art.json").standardized
        let art = try JSONDecoder().decode([Art].self, from: Data(contentsOf: url))
        let kinds = Dictionary(art.map { ($0.id, $0.kind) }, uniquingKeysWith: { first, _ in first })
        for role in catalog.roles {
            for b in Badges.badgesFor(role, in: catalog) {
                #expect(kinds[b.id] == b.kind.rawValue, "\(role) \(b.id)")
            }
        }
    }

    /// An earned badge of another role stays listed, and a recorded badge reads as earned with its
    /// time even when its check no longer passes; one not earned by anyone isn't listed.
    @Test func earnedBadgesStayAndOtherRolesAreHidden() async throws {
        let catalog = try await ContentStore.shared.content()
        let mine = Badges.badgesFor("Investment Banking", in: catalog).map(\.id)
        #expect(!mine.contains("ready-pe"))
        var progress = Progress.State()
        progress.badges["ready-pe"] = Progress.Badge(at: 5)
        progress.badges["first-drill"] = Progress.Badge(at: 8)
        let status = Badges.badgeStatus(progress, "Investment Banking", now: 0, in: catalog)
        #expect(status.first { $0.id == "ready-pe" }?.earned == true)
        #expect(status.first { $0.id == "first-drill" }?.at == 8)
        #expect(Badges.newlyEarned(progress, "Investment Banking", now: 0, in: catalog).isEmpty)
    }
}
