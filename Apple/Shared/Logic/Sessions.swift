import Foundation
import Synchronization

/// Study sessions (src/data/sessions.ts): finding a lesson. A study session, and the drill's study step, use none of the web's scripted
/// fallback (S-18): no lesson opener, seeded line or canned coach reply; with no AI they show "not
/// connected" (owner decision 28).
enum Sessions {
    struct Message: Codable, Hashable, Sendable, Identifiable {
        enum From: String, Codable, CaseIterable, Sendable {
            case coach
            case student
        }

        /// Unique for this launch ("m1", "m2", …); the transcript's identity, never stored.
        var id: String
        var from: From
        var text: String
    }

    /// A session is a curriculum lesson.
    enum SessionRef: Codable, Hashable, Sendable {
        case lesson(lessonId: String)
    }

    /// `findLesson`'s result.
    struct Found: Hashable, Sendable {
        /// The topic's name, as `Chapter.name`.
        var chapter: String
        var section: CurriculumSection
        var lesson: Lesson
    }

    /// `openSession`'s result.
    struct Opening: Hashable, Sendable {
        var title: String
        var messages: [Message]
    }

    /// The tutor's reply when the AI can't be reached: said plainly, never a stock reply that
    /// ignores what the student wrote.
    static let TUTOR_OFFLINE =
        "I can't reach the AI tutor right now, so I can't respond to that yet. Send it again in a moment."

    // The web's module counter `nextId`, safe to bump from any thread.
    private static let nextId = Mutex(0)

    static func message(_ from: Message.From, _ text: String) -> Message {
        let n = nextId.withLock { count in
            count += 1
            return count
        }
        return Message(id: "m\(n)", from: from, text: text)
    }

    /// Study sessions matching a search, as the library's search matches: title matches first, then
    /// the intro or section name. Compares bytes after `normalize`, as JavaScript's `includes`
    /// compares code units (see `Questions.matchesSearch`).
    static func matchingLessons(_ query: String, in catalog: Catalog) -> [Lesson] {
        let q = Utils.normalize(Utils.trim(query))
        if q.isEmpty { return [] }
        let all = catalog.chapters.flatMap { chapter in
            chapter.sections.flatMap { section in section.lessons.map { (lesson: $0, section: section) } }
        }
        func hit(_ text: String) -> Bool { Utils.normalize(text).utf8.firstRange(of: q.utf8) != nil }
        let byTitle = all.filter { hit($0.lesson.title) }
        let byIntro = all.filter { !hit($0.lesson.title) && hit("\($0.lesson.intro) \($0.section.title)") }
        return (byTitle + byIntro).map(\.lesson)
    }

    static func findLesson(_ lessonId: String, in catalog: Catalog) -> Found? {
        for chapter in catalog.chapters {
            for section in chapter.sections {
                if let lesson = section.lessons.first(where: { $0.id == lessonId }) {
                    return Found(chapter: chapter.name, section: section, lesson: lesson)
                }
            }
        }
        return nil
    }

    /// A lesson opens with no messages (the tutor writes the opening); one that no longer exists
    /// also has no title.
    static func openSession(_ ref: SessionRef, in catalog: Catalog) -> Opening {
        switch ref {
        case let .lesson(lessonId):
            return Opening(title: findLesson(lessonId, in: catalog)?.lesson.title ?? "", messages: [])
        }
    }
}
