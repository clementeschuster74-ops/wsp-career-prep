import Foundation
import Testing
@testable import WSPPrep

/// src/data/placement.test.ts ("placement test"), plus the web's own outputs for every role, drill
/// pattern and size, and for answered tests (Apple/scripts/goldens/placement.json, written by
/// placement.goldens.ts). The web's "placement labels" cases check src/data/placement/*.json, which
/// the app doesn't bundle (only the quick numbers, `Catalog.placement`); here the bundled numbers
/// are checked against the bank instead. Its "study plan" cases belong to PlanTests.
struct PlacementTests {
    static let role = "Investment Banking"

    static func wrong(_ at: Double) -> Progress.DrillRecord {
        Progress.DrillRecord(
            verdict: .needsWork, at: at,
            attempts: [Progress.Attempt(at: at, verdict: .needsWork, points: [.missed, .missed, .missed])]
        )
    }

    struct Golden: Decodable {
        struct Select: Decodable {
            let role: String
            let pattern: String
            let drills: [String: Progress.DrillRecord]
            let size: Int
            let ids: [String]
        }
        struct Item: Decodable {
            let id: String
            let topic: String
            let result: String?
            let dropped: Bool
        }
        struct Topic: Decodable {
            let topic: String
            let right: Int
            let partly: Int
            let wrong: Int
            let stopped: Bool
        }
        struct Answered: Decodable {
            let test: Progress.Placement
            let drills: [String: Progress.DrillRecord]
            let items: [Item]
            let topics: [Topic]
        }
        let TEST_SIZE: Int
        let results: [String: String]
        let select: [Select]
        let items: [Answered]
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/placement.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    @Test func picks50DifferentQuestionsFromTheRoleListSpreadAcrossItsTopics() async throws {
        let catalog = try await ContentStore.shared.content()
        let ids = Placement.selectTest(Self.role, [:], in: catalog)
        let questions = ids.compactMap { catalog.question(id: $0) }
        #expect(ids.count == Placement.TEST_SIZE)
        #expect(questions.count == ids.count)
        #expect(Set(ids).count == Placement.TEST_SIZE)
        let list = Set(Relevance.yourListFlat(Self.role, in: catalog).map(\.id))
        #expect(ids.allSatisfy { list.contains($0) })
        var perTopic: [String: Int] = [:]
        for x in questions { perTopic[catalog.topic(of: x) ?? "", default: 0] += 1 }
        // At least 2 from every topic, or all it has when it has fewer quick ones on the list
        for t in Relevance.yourList(Self.role, in: catalog) {
            let room = Relevance.listQuestions(t).filter { catalog.placement.contains($0.number) }.count
            if room > 0 { #expect((perTopic[t.topic] ?? 0) >= min(2, room)) }
        }
        // About two thirds always-asked within a topic, or every quick always-asked one it has
        func always(_ x: Question) -> Bool {
            catalog.placement.contains(x.number) && Relevance.tierOf(Self.role, x, in: catalog) == .always
        }
        for t in Relevance.yourList(Self.role, in: catalog) {
            let picked = questions.filter { catalog.topic(of: $0) == t.topic }
            let available = t.always.filter(always).count
            #expect(picked.filter(always).count >= min(available, Int((Double(picked.count) * 2 / 3).rounded())), "\(t.topic)")
        }
        // Topics take turns: the first round asks each topic once.
        #expect(Set(questions.prefix(perTopic.count).compactMap { catalog.topic(of: $0) }).count == perTopic.count)
    }

    @Test func dropsTheRestOfATopicAfterItsFirstTwoAnswersAreBothWrong() async throws {
        let catalog = try await ContentStore.shared.content()
        let ids = Placement.selectTest(Self.role, [:], in: catalog)
        let questions = ids.compactMap { catalog.question(id: $0) }
        let test = Progress.Placement(role: Self.role, items: ids, startedAt: 1, byRules: 0)
        let first = try #require(questions.first)
        let topic = catalog.topic(of: first)
        let mine = questions.filter { catalog.topic(of: $0) == topic }
        try #require(mine.count >= 3)
        let (a, b, rest) = (mine[0], mine[1], mine.dropFirst(2))
        let items = Placement.testItems(test, [a.id: Self.wrong(2), b.id: Self.wrong(3)], in: catalog)
        func of(_ id: String) -> Placement.TestItem? { items.first { $0.question.id == id } }
        #expect(of(a.id)?.result == .wrong)
        #expect(rest.allSatisfy { of($0.id)?.dropped == true })
        #expect(!items.filter { $0.topic != topic }.contains { $0.dropped })
    }

    @Test func everyQuickNumberIsAQuestionInTheBank() async throws {
        let catalog = try await ContentStore.shared.content()
        #expect(!catalog.placement.isEmpty)
        #expect(catalog.placement.filter { catalog.question(number: $0)?.number != $0 }.sorted() == [])
    }

    @Test func matchesTheWebForEveryRolePatternAndSize() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(golden.TEST_SIZE == Placement.TEST_SIZE)
        for v in [Drill.Verdict.ready, .almost, .needsWork] {
            #expect(golden.results[v.rawValue] == Placement.resultOf(v).rawValue)
        }
        #expect(golden.select.count == catalog.roles.count * 3 * 4)
        for c in golden.select {
            #expect(Placement.selectTest(c.role, c.drills, c.size, in: catalog) == c.ids, "\(c.role) \(c.pattern) \(c.size)")
        }
    }

    @Test func matchesTheWebForAnsweredTests() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(golden.items.count == catalog.roles.count)
        for c in golden.items {
            let items = Placement.testItems(c.test, c.drills, in: catalog)
            // Both kinds are present: some topics dropped, some not, and an unknown id left out.
            #expect(c.items.contains { $0.dropped } && c.items.contains { !$0.dropped })
            #expect(c.items.count == c.test.items.count - 1)
            #expect(items.map(\.question.id) == c.items.map(\.id))
            #expect(items.map(\.topic) == c.items.map(\.topic))
            #expect(items.map { $0.result?.rawValue } == c.items.map(\.result))
            #expect(items.map(\.dropped) == c.items.map(\.dropped))
            let topics = Placement.testTopics(items)
            #expect(topics.map(\.topic) == c.topics.map(\.topic))
            #expect(topics.map(\.right) == c.topics.map(\.right))
            #expect(topics.map(\.partly) == c.topics.map(\.partly))
            #expect(topics.map(\.wrong) == c.topics.map(\.wrong))
            #expect(topics.map(\.stopped) == c.topics.map(\.stopped))
        }
    }
}
