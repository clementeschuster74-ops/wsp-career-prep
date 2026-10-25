import Foundation
import Synchronization

/// src/data/syllabus.ts. Study session syllabi: the concepts each session teaches, in teaching order,
/// with what the student should understand by the end of each. Read from the catalog's concept
/// files without touching any questions.
enum Syllabus {
    /// How one concept went in a session's quick check.
    enum SessionStatus: String, Codable, CaseIterable, Hashable, Sendable {
        case understood, shaky
    }

    struct SyllabusItem: Hashable, Sendable, Identifiable {
        let id: String
        let title: String
        let goal: String
    }

    /// A session's concepts in order (every session has a syllabus).
    static func syllabusFor(_ lessonId: String, in catalog: Catalog) -> [SyllabusItem] {
        index(catalog).syllabi[lessonId] ?? []
    }

    /// A concept by id (for a session opened on it from Focus Areas), with a generic goal when it
    /// isn't in that session's syllabus.
    static func conceptItem(_ id: String, in catalog: Catalog) -> SyllabusItem? {
        let tables = index(catalog)
        guard let title = tables.titles[id], !title.isEmpty else { return nil }
        return tables.firstItem[id] ?? SyllabusItem(id: id, title: title, goal: "Understand \(title).")
    }

    /// The web builds its tables once at import; here once per catalog (lists ask for every session's
    /// count in one render). The entry holds its catalog, so a new catalog never hits a stale index.
    private struct Index: Sendable {
        let titles: [String: String]
        let syllabi: [String: [SyllabusItem]]
        /// Each concept's first item across the syllabi in the web's order (`conceptItem`'s `find`).
        let firstItem: [String: SyllabusItem]
    }

    private static let cache = Mutex<(catalog: Catalog, index: Index)?>(nil)

    private static func index(_ catalog: Catalog) -> Index {
        if let hit = cache.withLock({ entry in entry.flatMap { $0.catalog === catalog ? $0.index : nil } }) {
            return hit
        }
        let built = build(catalog)
        cache.withLock { $0 = (catalog, built) }
        return built
    }

    /// Titles first, from every file: a syllabus can borrow a concept from another topic's file.
    /// Then every session's syllabus in the web's order: files in name order, each file's sessions in
    /// curriculum order (the order its JSON lists them; decoding loses that order, the curriculum
    /// restores it). A later file's syllabus for a session replaces an earlier one in place, as the
    /// web's object assignment does. The order decides which goal `conceptItem` finds first.
    private static func build(_ catalog: Catalog) -> Index {
        let files = catalog.concepts.keys.sorted()
        var titles: [String: String] = [:]
        for file in files {
            for c in catalog.concepts[file]?.concepts ?? [] { titles[c.id] = c.title }
        }
        let lessons = catalog.chapters.flatMap { $0.sections.flatMap { $0.lessons.map(\.id) } }
        let position = Dictionary(lessons.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
        var order: [String] = []
        var syllabi: [String: [SyllabusItem]] = [:]
        for file in files {
            let syllabus = catalog.concepts[file]?.syllabus ?? [:]
            let ordered = syllabus.keys.sorted { a, b in
                let pa = position[a] ?? .max, pb = position[b] ?? .max
                return pa != pb ? pa < pb : a < b
            }
            for lesson in ordered {
                if syllabi[lesson] == nil { order.append(lesson) }
                syllabi[lesson] = (syllabus[lesson] ?? []).map {
                    SyllabusItem(id: $0.concept, title: titles[$0.concept] ?? "", goal: $0.goal)
                }
            }
        }
        var firstItem: [String: SyllabusItem] = [:]
        for lesson in order {
            for item in syllabi[lesson] ?? [] where firstItem[item.id] == nil { firstItem[item.id] = item }
        }
        return Index(titles: titles, syllabi: syllabi, firstItem: firstItem)
    }
}
