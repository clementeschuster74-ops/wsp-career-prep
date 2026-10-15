import Foundation
import Testing
@testable import WSPPrep

/// SessionStatus (src/data/sessionStatus.ts) against the web code's outputs (session-status.json):
/// every bundled session under ten progress states built from its own syllabus, read from the same
/// progress JSON the web was given.
struct SessionStatusTests {
    struct Golden: Decodable {
        struct Option: Decodable {
            let id: String
            let label: String
        }
        struct Case: Decodable {
            let lesson: String
            let name: String
            let progress: Progress.State
            let status: String
            let syllabus: [String]
            let marks: [String]
            let conversations: [String]
            let understood: Int
            let shaky: Int
            let current: String?
            let last: Double
        }
        let lessonStatuses: [String]
        let SESSION_STATUSES: [Option]
        let cases: [Case]
    }

    @Test func statusAndProgressMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "session-status")
        let lessons = Dictionary(
            catalog.chapters.flatMap { $0.sections.flatMap(\.lessons) }.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        #expect(golden.cases.count > 1000)
        for c in golden.cases {
            let label = "\(c.lesson) \(c.name)"
            let lesson = try #require(lessons[c.lesson], "\(label)")
            #expect(SessionStatus.sessionStatus(lesson, c.progress, in: catalog).rawValue == c.status, "\(label)")
            let p = SessionStatus.sessionProgress(c.lesson, c.progress, in: catalog)
            #expect(p.syllabus.map(\.id) == c.syllabus, "\(label)")
            #expect(p.marks.keys.sorted() == c.marks, "\(label)")
            #expect(p.conversations.map(\.id) == c.conversations, "\(label)")
            #expect(p.understood == c.understood, "\(label)")
            #expect(p.shaky == c.shaky, "\(label)")
            #expect(p.current?.id == c.current, "\(label)")
            #expect(p.last == c.last, "\(label)")
        }
    }

    /// The web never gives a lesson a status of its own, so not started is the fallback.
    @Test func lessonsHaveNoStatusOfTheirOwn() throws {
        let golden = try MetaOrderGoldens.load(Golden.self, "session-status")
        #expect(golden.lessonStatuses == [SessionStatus.LessonStatus.notStarted.rawValue])
    }

    @Test func filterOptionsMatchTheWeb() throws {
        let golden = try MetaOrderGoldens.load(Golden.self, "session-status")
        #expect(SessionStatus.SESSION_STATUSES.map(\.id.rawValue) == golden.SESSION_STATUSES.map(\.id))
        #expect(SessionStatus.SESSION_STATUSES.map(\.label) == golden.SESSION_STATUSES.map(\.label))
        #expect(Set(SessionStatus.SESSION_STATUSES.map(\.id)) == Set(SessionStatus.LessonStatus.allCases))
    }
}
