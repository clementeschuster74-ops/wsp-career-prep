import Foundation
import Testing
@testable import WSPPrep

/// The bundled bank is the locked source: the same questions, IDs and numbers, the same
/// ratings for every role (src/data/questionData.test.ts).
struct ContentTests {
    static let data = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../src/data").standardized

    static func read<T: Decodable>(_ type: T.Type, _ dir: String) throws -> [String: T] {
        let urls = try FileManager.default.contentsOfDirectory(at: data.appending(path: dir), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
        return try Dictionary(uniqueKeysWithValues: urls.map {
            ($0.deletingPathExtension().lastPathComponent, try JSONDecoder().decode(T.self, from: Data(contentsOf: $0)))
        })
    }

    struct SourceQuestion: Decodable { let id: String; let number: String }
    struct Rated: Decodable { let tiers: [String: AskTier] }

    @Test func bundledBankMatchesTheSource() async throws {
        let content = try await ContentStore.shared.content()
        // A reviewed variants/ file replaces its section, keeping the original IDs by number.
        let reviewed = try Self.read([SourceQuestion].self, "variants")
        let source = try Self.read([SourceQuestion].self, "questions").flatMap { section, xs in
            let ids = Dictionary(uniqueKeysWithValues: xs.map { ($0.number, $0.id) })
            return reviewed[section].map { $0.map { SourceQuestion(id: ids[$0.number] ?? $0.id, number: $0.number) } } ?? xs
        }
        #expect(content.all.count == source.count)
        #expect(Set(content.all.map(\.id)).count == source.count)
        #expect(Set(content.all.map { "\($0.id) \($0.number)" }) == Set(source.map { "\($0.id) \($0.number)" }))

        let ratings = try Self.read([String: Rated].self, "askTiers").values.reduce(into: [:]) { $0.merge($1) { a, _ in a } }
        #expect(content.tiers == ratings.mapValues(\.tiers))
    }

    @Test func lookupsFollowNumbersAliasesAndSections() async throws {
        let content = try await ContentStore.shared.content()
        for x in content.all {
            #expect(content.question(id: x.id) == x)
            for n in [x.number] + (x.aliases ?? []) {
                #expect(content.question(number: n.lowercased()) == x)
            }
            #expect(content.topic(of: x) != nil, "\(x.id)")
        }
        #expect(content.chapters.count == 10)
        #expect(content.chapters.flatMap(\.sections).flatMap(\.lessons).count == 107)
    }
}
