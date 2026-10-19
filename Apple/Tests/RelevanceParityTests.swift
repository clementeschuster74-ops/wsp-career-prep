import Foundation
import Testing
@testable import WSPPrep

/// src/data/relevance.test.ts, plus the web's own outputs for what it doesn't cover: every role's
/// list at both depths, each topic's order, concept tiers and session coverage
/// (Apple/scripts/goldens/relevance.json, written by relevance-matching.goldens.ts).
/// The web test's last case (old tier ids in links) belongs to the routes port.
struct RelevanceParityTests {
    static let ib = "Investment Banking"

    struct Golden: Decodable {
        struct Topic: Decodable, Equatable {
            let topic: String
            let always: [String]
            let usually: [String]
            let sometimes: [String]
        }
        struct List: Decodable {
            let role: String
            let depth: String
            let yourList: [Topic]
            let topicQuestionsFor: [String: [String]]
        }
        struct Coverage: Decodable, Equatable {
            let always: Int
            let usually: Int
            let total: Int
        }
        let lists: [List]
        let conceptTiers: [String: [String: String]]
        let sessionCoverage: [String: [String: Coverage]]
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/relevance.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    @Test func everyQuestionIsRatedForAllSixRoles() async throws {
        let catalog = try await ContentStore.shared.content()
        #expect(catalog.roles.count == 6)
        #expect(catalog.all.count == 1852) // src/data/questionData.test.ts
        // Decoding as AskTier already limits a rating to always, usually, sometimes or never.
        let unrated = catalog.all.flatMap { x in catalog.roles.filter { catalog.tiers[x.number]?[$0] == nil }.map { "\(x.number) \($0)" } }
        #expect(unrated.isEmpty)
        // The opening accounting question is always asked for Investment Banking.
        let acc1 = try #require(catalog.question(number: "ACC-1"))
        #expect(Relevance.askTierOf(Self.ib, acc1, in: catalog) == .always)
    }

    @Test func focusedIsAlwaysAndUsuallyComprehensiveAddsSometimesNeverIsOffEitherWay() async throws {
        let catalog = try await ContentStore.shared.content()
        let wrong = catalog.all.filter { x in
            let t = Relevance.askTierOf(Self.ib, x, in: catalog)
            let focused: Relevance.Tier = t == .always ? .always : t == .usually ? .usually : .other
            let comprehensive: Relevance.Tier = t == .never ? .other : Relevance.Tier(rawValue: t.rawValue)!
            return Relevance.tierOf(Self.ib, "focused", x, in: catalog) != focused
                || Relevance.tierOf(Self.ib, "comprehensive", x, in: catalog) != comprehensive
        }
        #expect(wrong.map(\.number).isEmpty)
    }

    /// relevance.ts: "The student's own questions aren't rated", so an own question (spec §11's
    /// MY-10, with `lesson: ''` as progress.ts `ownQuestions` gives it) is never asked and off every
    /// list. The goldens can't reach this branch: every bank question is rated.
    @Test func ownQuestionsAreNeverAskedForAnyRoleOrDepth() async throws {
        let catalog = try await ContentStore.shared.content()
        let mine = Question(id: "my-two", number: "MY-10", lesson: "", q: "Cash flow", a: "CAPEX and DCF", difficulty: .hard)
        for role in catalog.roles {
            #expect(Relevance.askTierOf(role, mine, in: catalog) == .never)
            #expect(Relevance.tierOf(role, "focused", mine, in: catalog) == .other)
            #expect(Relevance.tierOf(role, "comprehensive", mine, in: catalog) == .other)
        }
    }

    @Test func yourListForInvestmentBankingHas28AlwaysAnd287UsuallyAsked() async throws {
        let catalog = try await ContentStore.shared.content()
        let list = Relevance.yourList(Self.ib, "focused", in: catalog)
        #expect(list.flatMap(\.always).count == 28)
        #expect(list.flatMap(\.usually).count == 287)
        #expect(list.flatMap(\.sometimes).isEmpty)
        #expect(Relevance.yourListFlat(Self.ib, "focused", in: catalog).count == 315)
        // Comprehensive adds the 1,319 sometimes-asked ones.
        #expect(Relevance.yourListFlat(Self.ib, "comprehensive", in: catalog).count == 315 + 1319)
    }

    @Test func listsAndTopicOrderMatchTheWebForEveryRoleAndDepth() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(golden.lists.count == catalog.roles.count * 2)
        let numbers = { (xs: [Question]) in xs.map(\.number) }
        for g in golden.lists {
            let list = Relevance.yourList(g.role, g.depth, in: catalog)
            let topics = list.map {
                Golden.Topic(topic: $0.topic, always: numbers($0.always), usually: numbers($0.usually), sometimes: numbers($0.sometimes))
            }
            #expect(topics == g.yourList, "yourList \(g.role) \(g.depth)")
            let shown = g.yourList.map { $0.always + $0.usually + $0.sometimes }
            #expect(list.map { numbers(Relevance.listQuestions($0)) } == shown, "listQuestions \(g.role) \(g.depth)")
            #expect(numbers(Relevance.yourListFlat(g.role, g.depth, in: catalog)) == shown.flatMap { $0 }, "yourListFlat \(g.role) \(g.depth)")
            #expect(Set(g.topicQuestionsFor.keys) == Set(catalog.chapters.map(\.name)))
            for (topic, expected) in g.topicQuestionsFor {
                #expect(numbers(Relevance.topicQuestionsFor(g.role, g.depth, topic, in: catalog)) == expected, "topicQuestionsFor \(g.role) \(g.depth) \(topic)")
            }
        }
    }

    @Test func conceptTiersAndSessionCoverageMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(Set(golden.conceptTiers.keys) == Set(catalog.roles))
        #expect(Set(golden.sessionCoverage.keys) == Set(catalog.roles))
        for role in catalog.roles {
            #expect(Relevance.conceptTiers(role, in: catalog).mapValues(\.rawValue) == golden.conceptTiers[role], "\(role)")
            let coverage = Relevance.sessionCoverage(role, in: catalog)
                .mapValues { Golden.Coverage(always: $0.always, usually: $0.usually, total: $0.total) }
            #expect(coverage == golden.sessionCoverage[role], "\(role)")
        }
    }
}
