import Foundation
import Testing
@testable import WSPPrep

/// src/data/sessions.ts has no web test, so these pin the web code's own outputs on the bundled
/// curriculum (run through vitest when this was written).
struct SessionsTests {
    @Test func matchingLessonsMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let expected: [String: [String]] = [
            "EBITDA": ["acc-fsa-1", "val-rel-3", "lbo-pe-4"],
            "  ebitda  ": ["acc-fsa-1", "val-rel-3", "lbo-pe-4"],
            "Equity Value": ["ev-b-1", "ev-b-2", "ev-b-3", "ev-b-4"],
            "taxes": ["acc-adv-1", "ma-ad-5"],
            "deferred tax": ["acc-adv-1", "ma-ad-5"],
            "DCF": ["val-dcf-1", "val-dcf-5", "val-dcf-6"],
            "Accretion": ["ma-ad-1", "ma-ad-2", "ma-ad-3", "ma-ad-4", "ma-ad-5", "ma-ad-6"],
            "xyzzy": [],
            "": [],
            "   ": [],
        ]
        for (query, ids) in expected {
            #expect(Sessions.matchingLessons(query, in: catalog).map(\.id) == ids, "\(query)")
        }
    }

    @Test func findLessonFindsItsTopicAndSection() async throws {
        let catalog = try await ContentStore.shared.content()
        let found = try #require(Sessions.findLesson("acc-fsa-1", in: catalog))
        #expect(found.chapter == "Accounting")
        #expect(found.section.id == "acc-analysis")
        #expect(found.lesson.title == "Margins, EBITDA & Non-Recurring Items")
        #expect(Sessions.findLesson("nope", in: catalog) == nil)
    }

    @Test func aLessonOpensWithNoScriptedLines() async throws {
        let catalog = try await ContentStore.shared.content()
        let generic = Sessions.openSession(.lesson(lessonId: "acc-fs-1"), in: catalog)
        #expect(generic == Sessions.Opening(title: "The Three Financial Statements", messages: []))
        // The web seeds a student line here; natively the tutor writes the opening (owner decision 28)
        let seeded = Sessions.openSession(.lesson(lessonId: "acc-fsa-1"), in: catalog)
        #expect(seeded == Sessions.Opening(title: "Margins, EBITDA & Non-Recurring Items", messages: []))

        let missing = Sessions.openSession(.lesson(lessonId: "nope"), in: catalog)
        #expect(missing == Sessions.Opening(title: "", messages: []))
    }

    /// The tutor's reply when the AI can't be reached: said plainly, never a stock reply.
    @Test func tutorOfflineIsTheWebs() {
        #expect(Sessions.TUTOR_OFFLINE == "I can't reach the AI tutor right now, so I can't respond to that yet. Send it again in a moment.")
    }
}
