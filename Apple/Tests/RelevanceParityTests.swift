import Foundation
import Testing
@testable import WSPPrep

/// src/data/relevance.test.ts, plus the web's own outputs for what it doesn't cover: every role's
/// list, each topic's order, concept tiers and session coverage
/// (Apple/scripts/goldens/relevance.json, written by relevance-matching.goldens.ts).
/// The web test's last case (old tier ids in links) belongs to the routes port.
struct RelevanceParityTests {
    static let ib = "Investment Banking"

    struct Golden: Decodable {
        struct Topic: Decodable, Equatable {
            let topic: String
            let always: [String]
            let usually: [String]
        }
        struct List: Decodable {
            let role: String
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

    /// Only never-asked questions are off the tiers; rarely asked keeps its own tier, outside the list.
    @Test func tierFollowsTheRatingAndInPrepIsAlwaysAndOften() async throws {
        let catalog = try await ContentStore.shared.content()
        let wrong = catalog.all.filter { x in
            let t = Relevance.askTierOf(Self.ib, x, in: catalog)
            let tier: Relevance.Tier = t == .never ? .other : Relevance.Tier(rawValue: t.rawValue)!
            return Relevance.tierOf(Self.ib, x, in: catalog) != tier
                || Relevance.inPrep(Self.ib, x, in: catalog) != (t == .always || t == .usually)
        }
        #expect(wrong.map(\.number).isEmpty)
    }

    /// relevance.ts: "The student's own questions aren't rated", so an own question (spec §11's
    /// MY-10, with `lesson: ''` as progress.ts `ownQuestions` gives it) is never asked and off every
    /// list. The goldens can't reach this branch: every bank question is rated.
    @Test func ownQuestionsAreNeverAskedForAnyRole() async throws {
        let catalog = try await ContentStore.shared.content()
        let mine = Question(id: "my-two", number: "MY-10", lesson: "", q: "Cash flow", a: "CAPEX and DCF", difficulty: .hard)
        for role in catalog.roles {
            #expect(Relevance.askTierOf(role, mine, in: catalog) == .never)
            #expect(Relevance.tierOf(role, mine, in: catalog) == .other)
            #expect(!Relevance.inPrep(role, mine, in: catalog))
        }
    }

    @Test func yourListForInvestmentBankingHas63AlwaysAnd146OftenAsked() async throws {
        let catalog = try await ContentStore.shared.content()
        let list = Relevance.yourList(Self.ib, in: catalog)
        #expect(list.flatMap(\.always).count == 63)
        #expect(list.flatMap(\.usually).count == 146)
        #expect(Relevance.yourListFlat(Self.ib, in: catalog).count == 63 + 146)
    }

    @Test func listsAndTopicOrderMatchTheWebForEveryRole() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(golden.lists.count == catalog.roles.count)
        let numbers = { (xs: [Question]) in xs.map(\.number) }
        for g in golden.lists {
            let list = Relevance.yourList(g.role, in: catalog)
            let topics = list.map {
                Golden.Topic(topic: $0.topic, always: numbers($0.always), usually: numbers($0.usually))
            }
            #expect(topics == g.yourList, "yourList \(g.role)")
            let shown = g.yourList.map { $0.always + $0.usually }
            #expect(list.map { numbers(Relevance.listQuestions($0)) } == shown, "listQuestions \(g.role)")
            #expect(numbers(Relevance.yourListFlat(g.role, in: catalog)) == shown.flatMap { $0 }, "yourListFlat \(g.role)")
            #expect(Set(g.topicQuestionsFor.keys) == Set(catalog.chapters.map(\.name)))
            for (topic, expected) in g.topicQuestionsFor {
                #expect(numbers(Relevance.topicQuestionsFor(g.role, topic, in: catalog)) == expected, "topicQuestionsFor \(g.role) \(topic)")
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
