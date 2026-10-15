import Foundation
import Testing
@testable import WSPPrep

/// Syllabus (src/data/syllabus.ts) against the web code's outputs (wave1-syllabus.json): every
/// session's concepts in order with their titles and goals, and `conceptItem` for every concept
/// taught in several sessions (where the web's order picks the goal) plus a sample of the rest.
/// Titles and goals are compared by hash.
struct SyllabusGoldenTests {
    struct Golden: Decodable {
        struct Session: Decodable {
            let id: String
            let concepts: [String]
            /// FNV of the titles, then the goals, each joined by newlines.
            let titles: UInt32
            let goals: UInt32
        }
        struct Item: Decodable {
            struct Found: Decodable {
                let id: String
                let title: String
                let goal: UInt32
            }
            let id: String
            let item: Found?
        }
        let syllabi: [Session]
        let conceptItem: [Item]
    }

    @Test func syllabiMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Wave1Goldens.load(Golden.self, "syllabus")
        #expect(golden.syllabi.count > 100)
        for s in golden.syllabi {
            let items = Syllabus.syllabusFor(s.id, in: catalog)
            #expect(items.map(\.id) == s.concepts, "\(s.id)")
            #expect(Wave1Goldens.fnv(items.map(\.title).joined(separator: "\n")) == s.titles, "\(s.id)")
            #expect(Wave1Goldens.fnv(items.map(\.goal).joined(separator: "\n")) == s.goals, "\(s.id)")
        }
    }

    @Test func conceptItemsMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Wave1Goldens.load(Golden.self, "syllabus")
        #expect(golden.conceptItem.count > 80)
        for c in golden.conceptItem {
            let item = Syllabus.conceptItem(c.id, in: catalog)
            #expect(item?.id == c.item?.id, "\(c.id)")
            #expect(item?.title == c.item?.title, "\(c.id)")
            #expect(item.map { Wave1Goldens.fnv($0.goal) } == c.item?.goal, "\(c.id)")
        }
    }
}
