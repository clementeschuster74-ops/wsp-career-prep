import Foundation
import Testing
@testable import WSPPrep

/// The Mock Interviews page's suggestions match src/components/mock/suggestions.ts, as the web code
/// returned them (Apple/scripts/goldens/mock-suggestions.json, written by
/// mock-suggestions.goldens.ts): how long setups run, and every role's suggestions for an empty
/// record, seeded drill histories over the bundled bank and edge counts.
struct MockSuggestionsTests {
    struct Golden: Decodable {
        struct Lists: Decodable {
            let drills: [String: Progress.DrillRecord]
            let starred: [String: Bool]
        }
        struct Time: Decodable {
            let setup: Mock.Setup
            let time: String
        }
        struct Case: Decodable {
            let role: String
            let list: Int
            let counts: [String: Int]
            let suggestions: [MockSuggestions.Suggestion]
        }
        let roles: [String]
        let lists: [Lists]
        let times: [Time]
        let cases: [Case]
    }

    @Test func timesMatchTheWeb() throws {
        let golden = try MetaOrderGoldens.load(Golden.self, "mock-suggestions")
        #expect(!golden.times.isEmpty)
        for t in golden.times {
            #expect(MockSuggestions.timeOf(t.setup) == t.time, "\(t.setup)")
        }
    }

    @Test func everyRoleAndRecordMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "mock-suggestions")
        #expect(golden.roles == Curriculum.ROLES)
        // Both kinds of case are in the set: a tune-up and none, the not-tried fallback and none.
        let ids = golden.cases.map { Set($0.suggestions.map(\.id)) }
        #expect(ids.contains { $0.contains("tune-up") } && ids.contains { !$0.contains("tune-up") })
        #expect(ids.contains { $0.contains("not-tried") } && ids.contains { !$0.contains("not-tried") })
        for c in golden.cases {
            let lists = golden.lists[c.list]
            let got = MockSuggestions.suggestionsFor(c.role, { c.counts[$0.rawValue] ?? 0 }, lists.drills, in: catalog)
            #expect(got == c.suggestions, "\(c.role) list \(c.list) counts \(c.counts)")
        }
    }

    /// The counts the web passes (sourceQuestions(s, role, lists).length) come out the same natively,
    /// so the page builds the same suggestions from the student's record.
    @Test func sourceCountsMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "mock-suggestions")
        // The first case for each role and list holds its real counts; edge cases follow it.
        var seen = Set<String>()
        for c in golden.cases where seen.insert("\(c.role)|\(c.list)").inserted {
            let l = golden.lists[c.list]
            let lists = Mock.Lists(drills: l.drills, starred: l.starred)
            for s in Mock.Source.allCases {
                #expect(Mock.sourceQuestions(s, c.role, lists, in: catalog).count == c.counts[s.rawValue], "\(c.role) \(s)")
            }
        }
    }
}
