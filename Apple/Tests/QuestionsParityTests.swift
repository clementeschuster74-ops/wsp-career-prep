import Foundation
import Testing
@testable import WSPPrep

/// The Question Bank's search matches as src/data/questions.ts does. Mirrors questionData.test.ts
/// (each topic's queries, and edited own questions) and the search half of questionOrder.test.ts
/// (the bank plus two own questions), against the web code's own results
/// (Apple/scripts/goldens/search.json, written by search-lastscore.goldens.ts).
struct QuestionsParityTests {
    struct Golden: Decodable {
        struct Haystack: Decodable {
            let id: String
            /// UTF-16 code units, as JavaScript counts.
            let length: Int
            let fnv: UInt32
        }
        struct Topic: Decodable {
            let topic: String
            /// The topic's questions, section by section in curriculum order.
            let ids: [String]
            /// Per query, the positions in `ids` that match.
            let matches: [[Int]]
        }
        struct CorpusQuery: Decodable {
            let query: String
            /// The query as the search box passes it on: trimmed and normalized.
            let q: String
            /// Positions in `corpus`.
            let matches: [Int]
        }
        let haystacks: [Haystack]
        let queries: [String]
        let topics: [Topic]
        let own: [Question]
        /// Every bank question topic by topic, then the two own questions, by id.
        let corpus: [String]
        let corpusQueries: [CorpusQuery]
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/search.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    /// The golden's FNV-1a over UTF-16 code units.
    static func fnv(_ text: String) -> UInt32 {
        var h: UInt32 = 2_166_136_261
        for unit in text.utf16 { h = (h ^ UInt32(unit)) &* 16_777_619 }
        return h
    }

    /// The search box's query: `normalize(query.trim())`.
    static func query(_ text: String) -> String {
        Utils.normalize(Utils.trim(text))
    }

    /// Every bank question's search text (number, wordings, answer, normalized) is the web's.
    @Test func searchTextMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        try #require(catalog.all.map(\.id) == golden.haystacks.map(\.id))
        for (x, g) in zip(catalog.all, golden.haystacks) {
            let text = Questions.searchText(x)
            #expect(text.utf16.count == g.length && Self.fnv(text) == g.fnv, "\(x.number)")
        }
    }

    /// questionData.test.ts: each topic's matches for every query, in source order.
    @Test func topicSearchesMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        try #require(golden.topics.map(\.topic) == catalog.chapters.map(\.name))
        for (chapter, g) in zip(catalog.chapters, golden.topics) {
            let list = chapter.sections.flatMap { catalog.sectionQuestions[$0.id] ?? [] }
            try #require(list.map(\.id) == g.ids, "\(chapter.name)")
            for (query, expected) in zip(golden.queries, g.matches) {
                let q = Self.query(query)
                let actual = list.indices.filter { Questions.matchesSearch(list[$0], q) }
                #expect(actual == expected, "\(chapter.name): \(query.debugDescription)")
            }
        }
    }

    /// questionOrder.test.ts's search: the bank and two own questions, one with no topic.
    @Test func corpusSearchesMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        let corpus = catalog.all + golden.own
        try #require(corpus.map(\.id) == golden.corpus)
        for g in golden.corpusQueries {
            let q = Self.query(g.query)
            #expect(Array(q.unicodeScalars) == Array(g.q.unicodeScalars), "\(g.query.debugDescription)")
            let actual = corpus.indices.filter { Questions.matchesSearch(corpus[$0], g.q) }
            #expect(actual == g.matches, "\(g.query.debugDescription)")
        }
    }

    /// questionData.test.ts: "edited own questions never reuse old search text".
    @Test func editedOwnQuestionsNeverReuseOldSearchText() {
        let x = Question(id: "mine-synthetic", number: "MY-1", lesson: "", q: "First prompt", a: "First answer", difficulty: .easy)
        #expect(Questions.matchesSearch(x, "first"))
        var edited = x
        edited.q = "Second prompt"
        edited.a = "Second answer"
        #expect(!Questions.matchesSearch(edited, "first"))
        #expect(Questions.matchesSearch(edited, "second"))
    }

    /// Byte matching, as JavaScript's `includes`: "e" is found inside a decomposed "é" (which
    /// `String.contains` would refuse), and an empty query matches everything.
    @Test func matchesCodeUnitsNotCharacters() {
        let x = Question(id: "my-1", number: "MY-1", lesson: "", q: "Cafe\u{301} valuation", a: "", difficulty: .easy)
        #expect(Questions.matchesSearch(x, "cafe"))
        #expect(!Questions.matchesSearch(x, "caf\u{E9}"))
        #expect(Questions.matchesSearch(x, ""))
        #expect(Questions.wordingsOf(x) == ["Cafe\u{301} valuation"])
    }
}
