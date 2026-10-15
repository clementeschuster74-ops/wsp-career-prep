import Foundation

/// Simple keyword matching between what a student types and the curriculum (src/data/matching.ts):
/// count the distinct meaningful words shared with a lesson's title (worth double) and intro.
enum Matching {
    private static let STOPWORDS: Set<String> = Set(
        ("a an and are as at be but by can do does for from how i if in into is it its me my of on or "
            + "our so than that the their them then there these they this to up us was we what when where "
            + "which who why will with would you your want wanted need learn know understand about explain "
            + "tell help between vs versus get work works")
            .split(separator: " ")
            .map(String.init)
    )

    /// Lowercase words, minus stopwords, with plurals folded ("taxes" -> "tax", "multiples" -> "multiple").
    static func keywords(_ text: String) -> [String] {
        // `/[a-z0-9&\/]+/g` after `toLowerCase()`: runs of ASCII scalars, so a letter like "é" or a
        // combining mark ends a word, as in JavaScript.
        var words: [String] = []
        var word = String.UnicodeScalarView()
        for scalar in text.lowercased().unicodeScalars {
            switch scalar.value {
            case 0x61...0x7A, 0x30...0x39, 0x26, 0x2F: word.append(scalar)
            default:
                if !word.isEmpty { words.append(String(word)) }
                word = String.UnicodeScalarView()
            }
        }
        if !word.isEmpty { words.append(String(word)) }

        var seen = Set<String>()
        return words
            .filter { $0.count > 1 && !STOPWORDS.contains($0) }
            .map { (w: String) -> String in
                if w.hasSuffix("xes") || w.hasSuffix("ses") || w.hasSuffix("shes") || w.hasSuffix("ches") {
                    String(w.dropLast(2))
                } else if w.count > 3 && w.hasSuffix("s") {
                    String(w.dropLast())
                } else {
                    w
                }
            }
            .filter { seen.insert($0).inserted }
    }

    struct LessonMatch: Hashable, Sendable {
        /// The topic's name, as `Chapter.name`.
        var chapter: String
        var section: CurriculumSection
        var lesson: Lesson
        var score: Int
        /// Most of what they typed is covered by this lesson (enough to ask before building a custom one).
        var strong: Bool
    }

    static func matchLessons(_ query: String, _ limit: Int = 3, in catalog: Catalog) -> [LessonMatch] {
        let q = keywords(query)
        if q.count < 2 { return [] }
        var matches: [LessonMatch] = []
        for chapter in catalog.chapters {
            for section in chapter.sections {
                for lesson in section.lessons {
                    let title = Set(keywords("\(lesson.title) \(section.title)"))
                    let intro = Set(keywords(lesson.intro))
                    var hits = 0
                    var titleHits = 0
                    var score = 0
                    for w in q {
                        if title.contains(w) {
                            hits += 1
                            titleHits += 1
                            score += 2
                        } else if intro.contains(w) {
                            hits += 1
                            score += 1
                        }
                    }
                    if hits >= 2 {
                        matches.append(LessonMatch(
                            chapter: chapter.name,
                            section: section,
                            lesson: lesson,
                            score: score,
                            strong: Double(hits) / Double(q.count) >= 0.6 && (hits >= 3 || titleHits >= 2)
                        ))
                    }
                }
            }
        }
        let sorted = matches.stableSorted { $0.score > $1.score }
        // `slice(0, limit)`: a negative limit counts back from the end.
        return Array(sorted.prefix(limit < 0 ? max(0, sorted.count + limit) : limit))
    }
}
