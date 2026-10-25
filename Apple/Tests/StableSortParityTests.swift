import Foundation
import Testing
@testable import WSPPrep

/// The goldens the web code wrote for these parity tests (Apple/scripts/goldens/meta-order.goldens.ts).
enum MetaOrderGoldens {
    static func load<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        let url = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../scripts/goldens/\(name).json").standardized
        return try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }
}

/// `stableSorted` orders like JavaScript's `Array.prototype.sort`: equal keys keep their order.
struct StableSortParityTests {
    struct Golden: Decodable {
        let keys: [Int]
        let ascending: [Int]
        let descending: [Int]
    }

    @Test func matchesJavaScriptSort() throws {
        let golden = try MetaOrderGoldens.load(Golden.self, "stableSort")
        let indexed = Array(golden.keys.enumerated())
        #expect(indexed.stableSorted { $0.element < $1.element }.map { $0.offset } == golden.ascending)
        #expect(indexed.stableSorted { $0.element > $1.element }.map { $0.offset } == golden.descending)
    }

    @Test func keepsEqualElementsInOrder() {
        let words = ["bb", "a", "cc", "d", "ee", "f"]
        #expect(words.stableSorted { $0.count < $1.count } == ["a", "d", "f", "bb", "cc", "ee"])
        #expect(words.stableSorted { _, _ in false } == words)
        #expect([Int]().stableSorted(by: <) == [])
    }
}
