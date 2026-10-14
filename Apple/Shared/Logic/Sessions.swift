import Foundation
import Synchronization

/// Study sessions (src/data/sessions.ts): finding a lesson, building a custom session from what the
/// student typed, and the scripted conversation the session falls back to when the AI tutor can't be
/// reached (S-18): a seeded or generic opener, then four coach replies in turn.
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

    /// The plan the coach drafts at the start of a custom session.
    struct SessionPlan: Codable, Hashable, Sendable {
        struct Related: Codable, Hashable, Sendable {
            var lessonId: String
            var title: String
            /// The section's title.
            var section: String
        }

        var title: String
        var steps: [String]
        var related: [Related]
    }

    /// A session the student built themselves. Lives in memory only.
    struct CustomSession: Codable, Hashable, Sendable, Identifiable {
        var id: String
        var title: String
        var topic: String
        /// The topic's name, as `Chapter.name`.
        var chapter: String
    }

    /// A session is either a curriculum lesson or a custom topic from "Build your own session".
    /// `fresh` means it was just built, so the chat plays the short "building" step first.
    enum SessionRef: Codable, Hashable, Sendable {
        case lesson(lessonId: String)
        case custom(session: CustomSession, fresh: Bool)
    }

    /// `findLesson`'s result.
    struct Found: Hashable, Sendable {
        /// The topic's name, as `Chapter.name`.
        var chapter: String
        var section: Section
        var lesson: Lesson
    }

    /// `openSession`'s result.
    struct Opening: Hashable, Sendable {
        var title: String
        var messages: [Message]
        var plan: SessionPlan?
    }

    // The web's module counters `nextId` and `customCount`, safe to bump from any thread.
    private static let nextId = Mutex(0)
    private static let customCount = Mutex(0)

    static func message(_ from: Message.From, _ text: String) -> Message {
        let n = nextId.withLock { count in
            count += 1
            return count
        }
        return Message(id: "m\(n)", from: from, text: text)
    }

    /// Seeded to match the design mock for this lesson; everything else gets a generic opener.
    private static let seededOpeners: [String: [(Message.From, String)]] = [
        // Margins, EBITDA & Non-Recurring Items
        "acc-fsa-1": [
            (
                .coach,
                "Hey there! Let's dive right in: When bankers and investors talk about EBITDA, why do you think they prefer it over net income as a profitability metric?"
            ),
            (.student, "it's a better proxy for cashflow"),
            (
                .coach,
                "Right, EBITDA is often seen as a proxy for cash flow because it excludes non-cash expenses like depreciation and amortization. But let's push on that a bit. Why do you think it's important to focus on cash flow in the first place? What does EBITDA help us understand about a business that net income might not?"
            ),
        ],
    ]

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

    /// A readable session title from whatever the student typed: trimmed, trailing "?", "." and "!"
    /// dropped, first letter capitalized, and cut to 67 UTF-16 units plus "…" past 70, as the web
    /// counts length.
    static func titleFromTopic(_ topic: String) -> String {
        var t = Utils.trim(topic).unicodeScalars
        while let last = t.last, last == "?" || last == "." || last == "!" { t.removeLast() }
        // `charAt(0).toUpperCase() + slice(1)`: `charAt(0)` is one UTF-16 unit, so a first character
        // outside the Basic Multilingual Plane stays as typed.
        var title = String(t)
        if let first = t.first, first.value <= 0xFFFF {
            title = String(Character(first)).uppercased() + String(t.dropFirst())
        }
        guard title.utf16.count > 70 else { return title }
        // `slice(0, 67)`, ending on a whole scalar where the web would split a surrogate pair.
        var units = 0
        let head = title.unicodeScalars.prefix { scalar in
            units += UTF16.width(scalar)
            return units <= 67
        }
        // `trimEnd()`: the title never starts with white space, so a full trim only trims the end.
        return Utils.trim(String(head)) + "…"
    }

    static func newCustomSession(_ topic: String, _ chapter: String) -> CustomSession {
        let n = customCount.withLock { count in
            count += 1
            return count
        }
        return CustomSession(id: "custom-\(n)", title: titleFromTopic(topic), topic: Utils.trim(topic), chapter: chapter)
    }

    static func planFor(_ session: CustomSession, in catalog: Catalog) -> SessionPlan {
        SessionPlan(
            title: session.title,
            steps: [
                "Pin down the core idea behind your question",
                "Work through a concrete example together",
                "Apply it to a real-world scenario and check your understanding",
            ],
            related: Matching.matchLessons(session.topic, 2, in: catalog).map {
                SessionPlan.Related(lessonId: $0.lesson.id, title: $0.lesson.title, section: $0.section.title)
            }
        )
    }

    /// A lesson that no longer exists opens with no title and no messages.
    static func openSession(_ ref: SessionRef, in catalog: Catalog) -> Opening {
        switch ref {
        case let .custom(session, _):
            return Opening(
                title: session.title,
                messages: [
                    message(
                        .coach,
                        "Let's get into it. To start, tell me what you already know about this and where it stops making sense for you."
                    ),
                ],
                plan: planFor(session, in: catalog)
            )
        case let .lesson(lessonId):
            guard let found = findLesson(lessonId, in: catalog) else { return Opening(title: "", messages: [], plan: nil) }
            let messages = seededOpeners[lessonId].map { seeded in seeded.map { message($0.0, $0.1) } } ?? [
                message(
                    .coach,
                    "Hey there! Let's dive into \(found.lesson.title). Before we get into it, what do you already know about this topic, and which part feels least clear?"
                ),
            ]
            return Opening(title: found.lesson.title, messages: messages, plan: nil)
        }
    }

    private static let replies = [
        "Good start. Can you walk me through a quick example to show how that works in practice?",
        "That's part of it. What would change if the company had a lot more debt?",
        "Nice. Now flip it around: when would that reasoning break down?",
        "Exactly. How would you explain that to a colleague in two sentences?",
    ]

    /// The scripted coach reply for the student's `turn`th answer (from 0), cycling through four.
    static func coachReply(_ turn: Int) -> String { replies[turn % replies.count] }
}
