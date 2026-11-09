import Foundation

enum Difficulty: String, Codable, Sendable, CaseIterable {
    case easy, medium, hard
}

/// How often a question is asked for a role (src/data/askTiers).
enum AskTier: String, Codable, Sendable {
    case always, usually, sometimes, never
}

/// How much a topic matters for a role (curriculum.ts `priorityFor`).
enum Priority: String, Codable, Sendable {
    case high, medium, low, varies
}

/// A question (src/data/questionMeta.ts). Locked content: never edited or invented. The student's
/// own questions ("My questions") use the same shape.
struct Question: Codable, Hashable, Sendable, Identifiable {
    var id: String
    /// Permanent reference like "ACC-12".
    var number: String
    /// The study session that covers it; `lessons` lists more when several do (the first is the main one).
    var lesson: String
    var lessons: [String]?
    var q: String
    var a: String
    /// 3–4 must-say points; a last "Watch out: " point is a trap, not scored.
    var keyPoints: [String]?
    var framework: [String]?
    var coachTip: String?
    var difficulty: Difficulty
    /// Other wordings of the same question.
    var variants: [String]?
    /// Numbers of merged duplicates, so old references still find it.
    var aliases: [String]?
}

struct Lesson: Codable, Hashable, Sendable, Identifiable {
    let id: String
    let title: String
    let intro: String
    /// The web's Phosphor icon name, e.g. "Files".
    let icon: String
}

/// A section of a topic (curriculum.ts), named so it doesn't shadow SwiftUI's `Section`.
struct CurriculumSection: Codable, Hashable, Sendable, Identifiable {
    let id: String
    let title: String
    let color: String
    let lessons: [Lesson]
}

/// An interview topic (curriculum.ts `CHAPTERS`) and its sections.
struct Chapter: Codable, Hashable, Sendable, Identifiable {
    let name: String
    let short: String
    let sections: [CurriculumSection]
    var id: String { name }
}

struct Concept: Codable, Hashable, Sendable {
    let id: String
    let title: String
    let lessons: [String]
}

struct SyllabusItem: Codable, Hashable, Sendable {
    let concept: String
    let goal: String
}

struct ConceptFile: Codable, Sendable {
    let concepts: [Concept]
    let syllabus: [String: [SyllabusItem]]?
}

/// Everything the app reads from src/data, as Apple/scripts/sync-content.sh bundles it, indexed
/// once (src/data/questionCatalog.ts). Immutable, so it's shared freely across threads.
/// The questions merged into another (src/data/merged.json), by id and by number: saved work on an
/// old one moves to the question kept. The file's order is kept, as the web walks it in that order.
struct MergedQuestions: Decodable, Sendable {
    /// Merged question id → the id kept.
    let ids: [(old: String, kept: String)]
    /// Merged question number → the number kept.
    let numbers: [String: String]
    private let keptIds: [String: String]

    static let none = MergedQuestions(ids: [], numbers: [])

    init(ids: [(old: String, kept: String)], numbers: [(old: String, kept: String)]) {
        self.ids = ids
        self.numbers = Dictionary(numbers.map { ($0.old, $0.kept) }, uniquingKeysWith: { _, last in last })
        keptIds = Dictionary(ids.map { ($0.old, $0.kept) }, uniquingKeysWith: { _, last in last })
    }

    private enum Key: String, CodingKey { case ids, numbers }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        func pairs(_ key: Key) throws -> [(old: String, kept: String)] {
            try c.decode([[String]].self, forKey: key).map { (old: $0[0], kept: $0[1]) }
        }
        self.init(ids: try pairs(.ids), numbers: try pairs(.numbers))
    }

    func kept(id: String) -> String? { keptIds[id] }
    func kept(number: String) -> String? { numbers[number] }
}

final class Catalog: Sendable {
    let roles: [String]
    let chapters: [Chapter]
    let priorities: [String: [String: Priority]]
    /// Number → role → rating.
    let tiers: [String: [String: AskTier]]
    let concepts: [String: ConceptFile]
    /// Number → the concept each scored key point tests.
    let tags: [String: [String]]
    /// Numbers of the quick placement items.
    let placement: Set<String>
    let sectionQuestions: [String: [Question]]
    /// Each topic's questions by number (`TOPIC_QUESTIONS`).
    let topicQuestions: [String: [Question]]
    /// Every question, topic by topic.
    let all: [Question]
    /// The daily games' day 1 and Group It puzzles (src/data/games.ts); nil in a fixture without them.
    let games: GamesContent?
    /// Questions merged into another; empty in a fixture without them.
    let merged: MergedQuestions
    private let byID: [String: Question]
    private let byNumber: [String: Question]
    private let topicOfSection: [String: String]

    private struct File: Decodable {
        let roles: [String]
        let chapters: [Chapter]
        let priorities: [String: [String: Priority]]
        let questions: [String: [Question]]
        let tiers: [String: [String: AskTier]]
        let concepts: [String: ConceptFile]
        let tags: [String: [String]]
        let placement: [String]
        let games: GamesContent?
        let merged: MergedQuestions?
    }

    convenience init(contentsOf url: URL) throws {
        try self.init(data: Data(contentsOf: url, options: .mappedIfSafe))
    }

    init(data: Data) throws {
        let file = try JSONDecoder().decode(File.self, from: data)
        roles = file.roles
        chapters = file.chapters
        priorities = file.priorities
        tiers = file.tiers
        concepts = file.concepts
        tags = file.tags
        placement = Set(file.placement)
        games = file.games
        merged = file.merged ?? .none
        sectionQuestions = file.questions
        topicOfSection = Dictionary(uniqueKeysWithValues: file.chapters.flatMap { c in c.sections.map { ($0.id, c.name) } })
        let digits = { (x: Question) in Int(x.number.filter(\.isNumber)) ?? 0 }
        let topics = file.chapters.map { chapter in
            (chapter.name, chapter.sections.flatMap { file.questions[$0.id] ?? [] }.stableSorted { digits($0) < digits($1) })
        }
        topicQuestions = Dictionary(uniqueKeysWithValues: topics)
        all = topics.flatMap(\.1)
        byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        byNumber = Dictionary(
            all.flatMap { x in ([x.number] + (x.aliases ?? [])).map { ($0.lowercased(), x) } },
            uniquingKeysWith: { first, _ in first }
        )
    }

    func question(id: String) -> Question? { byID[id] }
    func question(number: String) -> Question? { byNumber[number.lowercased()] }
    /// The topic a question belongs to, from its section (`chapterOf`).
    func topic(of x: Question) -> String? { topicOfSection[Self.section(of: x)] }
    func section(of x: Question) -> CurriculumSection? {
        let id = Self.section(of: x)
        return chapters.lazy.flatMap(\.sections).first { $0.id == id }
    }

    /// "acc-statements-12" → "acc-statements".
    static func section(of x: Question) -> String {
        guard let dash = x.id.lastIndex(of: "-") else { return x.id }
        let tail = x.id[x.id.index(after: dash)...]
        return !tail.isEmpty && tail.allSatisfy(\.isASCII) && tail.allSatisfy(\.isNumber) ? String(x.id[..<dash]) : x.id
    }
}

extension Catalog {
    /// The bundled bank, for `#Preview` bodies (they run inside the app, where the file is),
    /// decoded once however many previews read it.
    static let preview = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
}
