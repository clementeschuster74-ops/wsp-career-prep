import Foundation
import Testing
@testable import WSPPrep

/// Weak lessons (src/lib/weakLessons.ts): the web hook's own answers
/// (Apple/scripts/goldens/weak-lessons.json, written by weak-lessons.goldens.ts) for an empty history
/// and the seeded drill and study histories of focus.json, order included.
struct WeakLessonsTests {
    struct Golden: Decodable {
        /// One `Object.entries` pair: `[lessonId, conceptTitles]`.
        struct Pair: Decodable, Equatable {
            let lesson: String
            let concepts: [String]

            init(from decoder: any Decoder) throws {
                var c = try decoder.unkeyedContainer()
                lesson = try c.decode(String.self)
                concepts = try c.decode([String].self)
            }

            init(_ e: WeakLessons.Entry) {
                lesson = e.lesson
                concepts = e.concepts
            }
        }

        struct Scenario: Decodable {
            let drills: [String: Progress.DrillRecord]
            let sessions: [String: [String: Progress.SessionMark]]
            let weak: [Pair]
        }

        let scenarios: [Scenario]
    }

    @Test func matchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "weak-lessons")
        #expect(golden.scenarios.count > 1)
        for (n, s) in golden.scenarios.enumerated() {
            var state = Progress.State()
            state.drills = s.drills
            state.sessions = s.sessions
            let mine = WeakLessons.useWeakLessons(state, in: catalog).map(Golden.Pair.init)
            #expect(mine == s.weak, "scenario \(n)")
        }
    }
}
