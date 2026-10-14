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

struct Section: Codable, Hashable, Sendable, Identifiable {
    let id: String
    let title: String
    let color: String
    let lessons: [Lesson]
}

/// An interview topic (curriculum.ts `CHAPTERS`) and its sections.
struct Chapter: Codable, Hashable, Sendable, Identifiable {
    let name: String
    let short: String
    let sections: [Section]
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
    func section(of x: Question) -> Section? {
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

extension Sequence {
    /// Sorts keeping equal elements in their original order, as JavaScript's sort does.
    func stableSorted(by areInIncreasingOrder: (Element, Element) -> Bool) -> [Element] {
        enumerated()
            .sorted { areInIncreasingOrder($0.element, $1.element) || (!areInIncreasingOrder($1.element, $0.element) && $0.offset < $1.offset) }
            .map(\.element)
    }
}
