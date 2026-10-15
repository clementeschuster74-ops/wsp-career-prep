import Foundation
import Testing
@testable import WSPPrep

/// src/data/syllabus.test.ts, plus `conceptItem`, whose answers below are the web function's own
/// output on the bundled concepts.
struct SyllabusTests {
    @Test func everySyllabusConceptHasItsTitleIncludingOnesBorrowedFromAnotherTopic() async throws {
        let catalog = try await ContentStore.shared.content()
        #expect(Syllabus.syllabusFor("ind-dj-1", in: catalog).map(\.title).contains("Valuing synergies"))
        let lessons = ["ind-5", "ev-b-3", "lbo-pe-3", "cm-d-1", "val-dcf-5", "fm-3s-1"]
        for lesson in lessons {
            for item in Syllabus.syllabusFor(lesson, in: catalog) {
                #expect(!item.title.isEmpty, "\(item.id)")
            }
        }
    }

    @Test func aSessionWithoutASyllabusHasNoConcepts() async throws {
        let catalog = try await ContentStore.shared.content()
        #expect(Syllabus.syllabusFor("no-such-session", in: catalog).isEmpty)
    }

    @Test func conceptItemTakesTheFirstSessionThatTeachesItInTheWebsOrder() async throws {
        let catalog = try await ContentStore.shared.content()
        // Taught in acc-fs-3, acc-adv-2 and ma-ad-3: the curriculum order, not the ids' order, picks acc-fs-3.
        let goodwill = try #require(Syllabus.conceptItem("goodwill-impairment", in: catalog))
        #expect(goodwill.goal == "Goodwill isn't amortized; it's tested for impairment and written down when the acquired business is worth less than its carrying value.")
        let financing = try #require(Syllabus.conceptItem("financing-bypasses-is", in: catalog))
        #expect(financing.goal == "Raising or repaying debt or equity moves cash and the balance sheet but never touches the income statement; only the interest expense on debt does.")
        #expect(Syllabus.conceptItem("ma-valuing-synergies", in: catalog)?.title == "Valuing synergies")
        #expect(Syllabus.conceptItem("no-such-concept", in: catalog) == nil)
    }

    @Test func aConceptOutsideEverySyllabusGetsAGenericGoal() throws {
        let json = #"""
        {"roles": [], "chapters": [], "priorities": {}, "questions": {}, "tiers": {}, "tags": {}, "placement": [],
         "concepts": {
           "a": {"concepts": [{"id": "x", "title": "Goodwill", "lessons": []}]},
           "b": {"concepts": [], "syllabus": {"s-1": [{"concept": "x", "goal": "Know it."}, {"concept": "y", "goal": "Unknown."}]}}
         }}
        """#
        let catalog = try Catalog(data: Data(json.utf8))
        // Borrowed across files: b's session teaches a's concept under a's title.
        #expect(Syllabus.syllabusFor("s-1", in: catalog) == [
            .init(id: "x", title: "Goodwill", goal: "Know it."),
            .init(id: "y", title: "", goal: "Unknown."),
        ])
        #expect(Syllabus.conceptItem("x", in: catalog)?.goal == "Know it.")
        #expect(Syllabus.conceptItem("y", in: catalog) == nil)

        let lone = try Catalog(data: Data(json.replacingOccurrences(of: #"{"concept": "x", "goal": "Know it."}, "#, with: "").utf8))
        #expect(Syllabus.conceptItem("x", in: lone) == Syllabus.SyllabusItem(id: "x", title: "Goodwill", goal: "Understand Goodwill."))
        // The index is cached per catalog: switching back never reads the other catalog's tables.
        #expect(Syllabus.conceptItem("x", in: catalog)?.goal == "Know it.")
    }
}
