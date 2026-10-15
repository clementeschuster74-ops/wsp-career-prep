import Foundation
import Testing
@testable import WSPPrep

/// ForYou (src/data/forYou.ts) against the web code's outputs (for-you.json): every role, under
/// progress and weak-spot states built from the bundled sessions, at limits 4, 2 and 10, read from
/// the same progress JSON and weak map the web was given.
struct ForYouTests {
    struct Golden: Decodable {
        struct State: Decodable {
            let progress: Progress.State
            let weak: [String: [String]]
        }
        struct Pick: Decodable, Equatable {
            let lesson: String
            let chapter: String
        }
        struct Case: Decodable {
            let role: String
            let name: String
            let limit: Int
            let picks: [Pick]
        }
        let states: [String: State]
        let cases: [Case]
    }

    @Test func picksMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "for-you")
        #expect(golden.cases.count == Curriculum.ROLES.count * golden.states.count * 3)
        // Both full and empty answers are covered.
        #expect(golden.cases.contains { $0.picks.isEmpty })
        #expect(golden.cases.contains { $0.picks.count == $0.limit })
        for c in golden.cases {
            let state = try #require(golden.states[c.name])
            let picks = ForYou.forYouSessions(c.role, state.progress, state.weak, c.limit, in: catalog)
                .map { Golden.Pick(lesson: $0.lesson.id, chapter: $0.chapter) }
            #expect(picks == c.picks, "\(c.role) / \(c.name) / \(c.limit)")
        }
    }

    @Test func entryListMatchesTheRecord() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "for-you")
        let state = try #require(golden.states["mixed"])
        let entries = state.weak.map { WeakLessons.Entry(lesson: $0.key, concepts: $0.value) }
        let fromEntries = ForYou.forYouSessions("Investment Banking", state.progress, entries, in: catalog)
        let fromRecord = ForYou.forYouSessions("Investment Banking", state.progress, state.weak, in: catalog)
        #expect(fromEntries == fromRecord)
        #expect(fromRecord.count == 4)
    }
}
