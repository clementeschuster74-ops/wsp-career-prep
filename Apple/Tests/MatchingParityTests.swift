import Foundation
import Testing
@testable import WSPPrep

/// src/data/matching.ts has no web test, so these compare against the web code's own outputs
/// (Apple/scripts/goldens/matching.json, written by relevance-matching.goldens.ts): typed queries
/// and word-rule edge cases, every lesson and section title, every intro, and every 25th question.
struct MatchingParityTests {
    struct Golden: Decodable {
        struct Words: Decodable {
            let text: String
            let words: [String]
        }
        struct Match: Decodable, Equatable {
            let chapter: String
            let section: String
            let lesson: String
            let score: Int
            let strong: Bool
        }
        struct Query: Decodable {
            let query: String
            /// nil: the default limit.
            let limit: Int?
            let matches: [Match]
        }
        let keywords: [Words]
        let matchLessons: [Query]
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/matching.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    @Test func keywordsMatchTheWeb() throws {
        let golden = try Self.golden()
        #expect(golden.keywords.count > 400)
        for g in golden.keywords {
            #expect(Matching.keywords(g.text) == g.words, "\(g.text)")
        }
    }

    @Test func matchLessonsMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(golden.matchLessons.count > 400)
        #expect(golden.matchLessons.contains { q in q.matches.contains { $0.strong } })
        for g in golden.matchLessons {
            let found = g.limit.map { Matching.matchLessons(g.query, $0, in: catalog) } ?? Matching.matchLessons(g.query, in: catalog)
            let mine = found.map {
                Golden.Match(chapter: $0.chapter, section: $0.section.id, lesson: $0.lesson.id, score: $0.score, strong: $0.strong)
            }
            #expect(mine == g.matches, "\(g.query) limit \(g.limit.map { "\($0)" } ?? "default")")
        }
    }
}
