import Foundation
import Testing
@testable import WSPPrep

/// src/data/sessions.ts has no web test, so these pin the web code's own outputs on the bundled
/// curriculum (run through vitest when this was written). Message and custom-session ids come from
/// launch-wide counters, so only their shape and uniqueness are checked.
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

    @Test func titleFromTopicMatchesTheWeb() {
        let cases: [(String, String)] = [
            ("  why is EBITDA used???  ", "Why is EBITDA used"),
            ("what is a DCF.", "What is a DCF"),
            ("é", "É"),
            ("hello?!.", "Hello"),
            ("?", ""),
            (String(repeating: "a", count: 80), "A" + String(repeating: "a", count: 66) + "…"),
            (String(repeating: "word ", count: 20), "Word word word word word word word word word word word word word wo…"),
            ("ß test", "SS test"),
            ("\u{10428}x", "\u{10428}x"),
            (String(repeating: "x", count: 66) + "   yyyyyy", "X" + String(repeating: "x", count: 65) + "…"),
        ]
        for (topic, title) in cases {
            #expect(Sessions.titleFromTopic(topic) == title, "\(topic)")
        }
    }

    @Test func customSessionAndPlanMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let a = Sessions.newCustomSession("  how do deferred taxes work with depreciation?  ", "Accounting")
        let b = Sessions.newCustomSession("DCF", "Valuation")
        #expect(a.id.hasPrefix("custom-") && b.id.hasPrefix("custom-") && a.id != b.id)
        #expect(a.title == "How do deferred taxes work with depreciation")
        #expect(a.topic == "how do deferred taxes work with depreciation?")
        #expect(a.chapter == "Accounting")

        let plan = Sessions.planFor(a, in: catalog)
        #expect(plan.title == a.title)
        #expect(plan.steps == [
            "Pin down the core idea behind your question",
            "Work through a concrete example together",
            "Apply it to a real-world scenario and check your understanding",
        ])
        #expect(plan.related == [
            .init(lessonId: "acc-adv-1", title: "Taxes: DTLs, DTAs & NOLs", section: "Advanced Accounting"),
            .init(lessonId: "ma-ad-5", title: "Taxes in M&A", section: "Accretion/Dilution Modeling"),
        ])

        let opening = Sessions.openSession(.custom(session: a, fresh: true), in: catalog)
        #expect(opening.title == a.title)
        #expect(opening.plan == plan)
        #expect(opening.messages.map(\.from) == [.coach])
        #expect(opening.messages.map(\.text) == [
            "Let's get into it. To start, tell me what you already know about this and where it stops making sense for you.",
        ])
    }

    @Test func openSessionMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let generic = Sessions.openSession(.lesson(lessonId: "acc-fs-1"), in: catalog)
        #expect(generic.title == "The Three Financial Statements")
        #expect(generic.plan == nil)
        #expect(generic.messages.map(\.from) == [.coach])
        #expect(generic.messages.map(\.text) == [
            "Hey there! Let's dive into The Three Financial Statements. Before we get into it, what do you already know about this topic, and which part feels least clear?",
        ])

        let seeded = Sessions.openSession(.lesson(lessonId: "acc-fsa-1"), in: catalog)
        #expect(seeded.title == "Margins, EBITDA & Non-Recurring Items")
        #expect(seeded.messages.map(\.from) == [.coach, .student, .coach])
        #expect(seeded.messages[1].text == "it's a better proxy for cashflow")
        #expect(seeded.messages.allSatisfy { $0.id.hasPrefix("m") })
        #expect(Set(seeded.messages.map(\.id)).count == 3)

        let missing = Sessions.openSession(.lesson(lessonId: "nope"), in: catalog)
        #expect(missing == Sessions.Opening(title: "", messages: [], plan: nil))
    }

    @Test func coachReplyCyclesThroughFour() {
        let replies = (0..<6).map(Sessions.coachReply)
        #expect(replies[0] == "Good start. Can you walk me through a quick example to show how that works in practice?")
        #expect(replies[1] == "That's part of it. What would change if the company had a lot more debt?")
        #expect(replies[2] == "Nice. Now flip it around: when would that reasoning break down?")
        #expect(replies[3] == "Exactly. How would you explain that to a colleague in two sentences?")
        #expect(replies[4] == replies[0] && replies[5] == replies[1])
    }
}
