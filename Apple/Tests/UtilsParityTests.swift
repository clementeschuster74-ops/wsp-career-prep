import Foundation
import Testing
@testable import WSPPrep

/// `normalize` (src/lib/utils.ts) has no web test of its own, so these compare against the web
/// code's outputs (Apple/scripts/goldens/normalize.json, written by search-lastscore.goldens.ts):
/// the web tests' queries, word-rule and Unicode edge cases, and every bank word that ends in an s
/// or holds a non-ASCII character. `lower` and `trimmed` are JavaScript's `toLowerCase` and `trim`.
struct UtilsParityTests {
    struct Golden: Decodable {
        struct Case: Decodable {
            let text: String
            let lower: String
            let normalized: String
            let trimmed: String
        }
        let cases: [Case]
        /// [word, normalized] pairs.
        let words: [[String]]
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/normalize.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    /// Spec §11's examples.
    @Test func specExamples() {
        let examples = ["ETFs": "etf", "Swaps": "swap", "is": "is", "class": "clas", "Équity": "équity", "$100": "$100"]
        for (text, normalized) in examples {
            #expect(Utils.normalize(text) == normalized, "\(text)")
        }
    }

    @Test func casesMatchTheWeb() throws {
        let golden = try Self.golden()
        #expect(golden.cases.count >= 100)
        for g in golden.cases {
            // Code units, not characters: Swift's == treats composed and decomposed accents as equal.
            #expect(Array(Utils.toLowerCase(g.text).unicodeScalars) == Array(g.lower.unicodeScalars), "\(g.text.debugDescription)")
            #expect(Array(Utils.normalize(g.text).unicodeScalars) == Array(g.normalized.unicodeScalars), "\(g.text.debugDescription)")
            #expect(Array(Utils.trim(g.text).unicodeScalars) == Array(g.trimmed.unicodeScalars), "\(g.text.debugDescription)")
        }
    }

    @Test func bankWordsMatchTheWeb() throws {
        let golden = try Self.golden()
        #expect(golden.words.count > 3000)
        for pair in golden.words {
            #expect(Array(Utils.normalize(pair[0]).unicodeScalars) == Array(pair[1].unicodeScalars), "\(pair[0].debugDescription)")
        }
    }
}
