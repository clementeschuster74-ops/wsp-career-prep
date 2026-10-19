import Foundation

/// Weak lessons (src/lib/weakLessons.ts): which study sessions teach the student's current weak
/// spots (concepts missed across drills and mock interviews), by lesson id, with the concepts'
/// titles.
///
/// The web hook loads the question data on demand and returns `{}` until it has; here the catalog is
/// already in memory, so the answer is computed at once. The web's record keeps insertion order
/// (the order Focus Areas ranks the concepts in), which the Weak spots panel, next steps and For you
/// all read in, so this returns an ordered list rather than a dictionary.
enum WeakLessons {
    /// One study session and the titles of the weak concepts it teaches, in Focus Areas order.
    struct Entry: Hashable, Sendable {
        let lesson: String
        let concepts: [String]
    }

    /// `useWeakLessons(progress)`: each weak concept goes under the first session that teaches it;
    /// a concept no session teaches is left out. Sessions appear in the order their first weak
    /// concept does.
    static func useWeakLessons(_ progress: Progress.State, in catalog: Catalog) -> [Entry] {
        var order: [String] = []
        var byLesson: [String: [String]] = [:]
        for c in Focus.focusAreas(progress.drills, [:], progress.sessions, in: catalog).concepts {
            guard let lesson = c.concept.lessons.first, !lesson.isEmpty else { continue }
            if byLesson[lesson] == nil { order.append(lesson) }
            byLesson[lesson, default: []].append(c.concept.title)
        }
        return order.map { Entry(lesson: $0, concepts: byLesson[$0] ?? []) }
    }
}
