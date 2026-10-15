import Foundation
import Testing
@testable import WSPPrep

/// What every wave 1 golden test shares: the fixtures that Apple/scripts/goldens/wave1.goldens.ts
/// writes from the web code itself (`npx vitest run --config Apple/scripts/goldens/wave1.vitest.config.ts`).
enum Wave1Goldens {
    static func load<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        try MetaOrderGoldens.load(type, "wave1-\(name)")
    }

    /// Code units, not characters: Swift's == treats composed and decomposed accents as equal.
    static func same(_ a: String, _ b: String) -> Bool {
        Array(a.unicodeScalars) == Array(b.unicodeScalars)
    }

    static func same(_ a: [String], _ b: [String]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { same($0, $1) }
    }

    /// The generator's FNV-1a over UTF-16 code units, so a long text is checked without storing it.
    static func fnv(_ s: String) -> UInt32 {
        var h: UInt32 = 2_166_136_261
        for u in s.utf16 { h = (h ^ UInt32(u)) &* 16_777_619 }
        return h
    }

    /// The block written for the time zone the test runs in. Date rules read the student's zone,
    /// as the web reads the browser's, so the generator writes one block per common zone.
    static func zone<T>(_ blocks: [String: T]) -> T? {
        blocks[TimeZone.current.identifier]
    }

    /// Whether the generator wrote this zone (its `ZONES`). Tests of local dates are skipped, not
    /// failed, elsewhere: add the zone there and rerun the generator.
    static let zoneCovered: Bool = {
        guard let golden = try? Wave1Goldens.load(ZoneKeys.self, "utils") else { return false }
        return golden.relativeDay.keys.contains(TimeZone.current.identifier)
    }()

    private struct ZoneKeys: Decodable {
        let relativeDay: [String: WSPPrep.Progress.Raw]
    }
}

/// `midSentence` and `relativeDay` (src/lib/utils.ts) against the web code's outputs
/// (wave1-utils.json): edge strings, every third session title, and days around daylight-saving
/// changes. `normalize`, `toLowerCase` and `trim` are UtilsParityTests'.
struct UtilsGoldenTests {
    struct Golden: Decodable {
        /// [text, midSentence(text)].
        let midSentence: [[String]]
        /// Time zone → [t, now, relativeDay(t, now)].
        let relativeDay: [String: [[WSPPrep.Progress.Raw]]]
    }

    @Test func midSentenceMatchesTheWeb() throws {
        let golden = try Wave1Goldens.load(Golden.self, "utils")
        #expect(golden.midSentence.count > 50)
        for pair in golden.midSentence {
            #expect(Wave1Goldens.same(Utils.midSentence(pair[0]), pair[1]), "\(pair[0].debugDescription)")
        }
    }

    @Test(.enabled(if: Wave1Goldens.zoneCovered, "the goldens cover this time zone"))
    func relativeDayMatchesTheWebInThisTimeZone() throws {
        let golden = try Wave1Goldens.load(Golden.self, "utils")
        let rows = try #require(Wave1Goldens.zone(golden.relativeDay))
        #expect(rows.count > 100)
        for row in rows {
            let t = try #require(row[0].numberValue), now = try #require(row[1].numberValue)
            #expect(Utils.relativeDay(t, now) == row[2].stringValue, "t \(t) now \(now)")
        }
    }
}
