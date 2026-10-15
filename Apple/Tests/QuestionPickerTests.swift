import Foundation
import Testing
@testable import WSPPrep

/// The question chooser matches src/components/session/QuestionPicker.tsx: for a study session or
/// the whole bank, a search and a topic and difficulty, the live count line, the numbers of the rows
/// shown (at most 50) and the empty message. The web's rendered chooser wrote the goldens
/// (Apple/scripts/goldens/question-picker.goldens.tsx); the web file has no tests of its own.
struct QuestionPickerTests {
    struct Golden: Decodable {
        struct Case: Decodable, CustomStringConvertible {
            let lessonId: String?
            let query: String?
            let topic: String?
            let difficulty: Difficulty?
            let status: String
            let numbers: [String]
            let empty: String?

            var description: String {
                "lesson \(lessonId ?? "-") query \(query ?? "-") topic \(topic ?? "-") difficulty \(difficulty?.rawValue ?? "-")"
            }
        }
        let total: Int
        let cases: [Case]
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/question-picker.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    @Test func chooserMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(catalog.all.count == golden.total)
        // Both sides are covered: cases with rows and cases with the empty message.
        #expect(golden.cases.contains { $0.empty != nil })
        #expect(golden.cases.contains { !$0.numbers.isEmpty })
        for c in golden.cases {
            let result = QuestionChooser.choose(
                query: c.query ?? "",
                topic: c.topic,
                difficulty: c.difficulty,
                lessonId: c.lessonId,
                in: catalog
            )
            #expect(result.status == c.status, "\(c)")
            #expect(result.shown.map(\.number) == c.numbers, "\(c)")
            #expect(result.empty == c.empty, "\(c)")
        }
    }

    /// The cached search text the view passes gives the same rows as computing it each time.
    @Test func cachedSearchTextMatches() async throws {
        let catalog = try await ContentStore.shared.content()
        let index = Dictionary(catalog.all.map { ($0.id, Questions.searchText($0)) }, uniquingKeysWith: { first, _ in first })
        let plain = QuestionChooser.choose(query: "wacc", topic: nil, difficulty: nil, lessonId: nil, in: catalog)
        let cached = QuestionChooser.choose(query: "wacc", topic: nil, difficulty: nil, lessonId: nil, in: catalog) {
            index[$0.id] ?? Questions.searchText($0)
        }
        #expect(plain == cached)
    }
}
