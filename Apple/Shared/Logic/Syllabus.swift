import Foundation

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
        syllabi(in: catalog).first { $0.lesson == lessonId }?.items ?? []
    }

    /// A concept by id (for a session opened on it from Focus Areas), with a generic goal when it
    /// isn't in that session's syllabus.
    static func conceptItem(_ id: String, in catalog: Catalog) -> SyllabusItem? {
        guard let title = titles(in: catalog)[id], !title.isEmpty else { return nil }
        return syllabi(in: catalog).lazy.flatMap { $0.items }.first { $0.id == id }
            ?? SyllabusItem(id: id, title: title, goal: "Understand \(title).")
    }

    /// Every concept's title, from every file: a syllabus can borrow a concept from another topic's file.
    private static func titles(in catalog: Catalog) -> [String: String] {
        var out: [String: String] = [:]
        for file in catalog.concepts.keys.sorted() {
            for c in catalog.concepts[file]?.concepts ?? [] { out[c.id] = c.title }
        }
        return out
    }

    /// Every session's syllabus in the web's order: files in name order, each file's sessions in
    /// curriculum order (the order its JSON lists them; decoding loses that order, the curriculum
    /// restores it). A later file's syllabus for a session replaces an earlier one in place, as the
    /// web's object assignment does. The order decides which goal `conceptItem` finds first.
    private static func syllabi(in catalog: Catalog) -> [(lesson: String, items: [SyllabusItem])] {
        let names = titles(in: catalog)
        let lessons = catalog.chapters.flatMap { $0.sections.flatMap { $0.lessons.map(\.id) } }
        let position = Dictionary(lessons.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
        var out: [(lesson: String, items: [SyllabusItem])] = []
        var index: [String: Int] = [:]
        for file in catalog.concepts.keys.sorted() {
            let syllabus = catalog.concepts[file]?.syllabus ?? [:]
            let ordered = syllabus.keys.sorted { a, b in
                let pa = position[a] ?? .max, pb = position[b] ?? .max
                return pa != pb ? pa < pb : a < b
            }
            for lesson in ordered {
                let items = (syllabus[lesson] ?? []).map {
                    SyllabusItem(id: $0.concept, title: names[$0.concept] ?? "", goal: $0.goal)
                }
                if let i = index[lesson] {
                    out[i].items = items
                } else {
                    index[lesson] = out.count
                    out.append((lesson: lesson, items: items))
                }
            }
        }
        return out
    }
}
