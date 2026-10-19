import Foundation
import Testing
@testable import WSPPrep

/// Every role's suggested interviews match src/data/mockCatalog.ts `catalogFor`, as the web code
/// returned them (Apple/scripts/goldens/mock-catalog.json).
struct MockCatalogTests {
    struct Golden: Decodable {
        struct Setup: Decodable, Equatable {
            var mix: String?
            var topics: [String]?
            var source: String?
            var difficulty: String?
            var length: String?
            var count: Int?
            var whole: Bool?
            var format: String?
        }
        struct Interview: Decodable, Equatable {
            var id: String
            var title: String
            var time: String
            var detail: String
            var setup: Setup
            var more: Bool?
        }
        let roles: [String]
        let catalog: [String: [Interview]]
    }

    static func golden(_ c: MockCatalog.CatalogInterview) -> Golden.Interview {
        let s = c.setup
        return Golden.Interview(
            id: c.id, title: c.title, time: c.time, detail: c.detail,
            setup: Golden.Setup(
                mix: s.mix?.rawValue, topics: s.topics, source: s.source?.rawValue,
                difficulty: s.difficulty?.rawValue, length: s.length?.rawValue,
                count: s.count, whole: s.whole, format: s.format?.rawValue
            ),
            more: c.more ? true : nil
        )
    }

    @Test func everyRoleMatchesTheWeb() throws {
        let golden = try MetaOrderGoldens.load(Golden.self, "mock-catalog")
        #expect(golden.roles == Curriculum.ROLES)
        for role in golden.roles {
            let expected = try #require(golden.catalog[role])
            #expect(!expected.isEmpty)
            #expect(MockCatalog.catalogFor(role).map(Self.golden) == expected, "\(role)")
        }
    }

    @Test func unknownRoleHasNoInterviews() {
        #expect(MockCatalog.catalogFor("Consulting").isEmpty)
    }
}
