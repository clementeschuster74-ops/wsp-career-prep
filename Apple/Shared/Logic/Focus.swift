import Foundation
import Synchronization

/// Focus Areas (src/data/focus.ts): what to work on, worked out from drill results.
///
/// A question's scored key points are each tagged with the concept they test (the catalog's concept
/// files, one per topic). Missing the same concept across questions means the concept is weak:
/// learn it in the study session that teaches it, then test it with a few of its questions. A
/// question that went badly without a weak concept behind it just needs practice: drill it again.
enum Focus {
    /// A concept with the sessions that teach it (the ones that have it in their syllabus first) and
    /// its topic (`Chapter.name`).
    struct Concept: Hashable, Sendable, Identifiable {
        let id: String
        let title: String
        let lessons: [String]
        let topic: String
    }

    /// One drill's result for a concept.
    struct Evidence: Hashable, Sendable {
        let question: Question
        let at: Double
        let result: Drill.PointResult
        let helped: Bool
    }

    /// What the student's drills say about one of a study session's concepts, for its opening (sent
    /// to the tutor with the web's field names).
    struct ConceptRecord: Codable, Hashable, Sendable {
        enum Standing: String, Codable, CaseIterable, Hashable, Sendable {
            case notDrilled = "not-drilled"
            case solid
            case needsWork = "needs-work"
        }

        struct Slip: Codable, Hashable, Sendable {
            let number: String
            /// The question's latest drill's one-line takeaway, when there is one.
            let takeaway: String?
        }

        let concept: String
        let standing: Standing
        let drilledIn: Int
        /// The questions it slipped in, most recent first.
        let missedIn: [Slip]
    }

    struct WeakConcept: Hashable, Sendable {
        let concept: Concept
        /// Left shaky in a study session.
        let shaky: Bool
        /// Understood in one since the misses (time to test it).
        let learned: Bool
        /// Distinct questions where it fell short, most recent first.
        let missedIn: [Question]
        /// The concept's questions, for practice: the ones it was missed in first.
        let questions: [Question]
    }

    struct PracticeQuestion: Hashable, Sendable {
        enum Source: String, Codable, Hashable, Sendable {
            case drill, you
        }

        /// Where to learn what it missed: a session, opened on a concept.
        struct Learn: Codable, Hashable, Sendable {
            let lesson: String
            let concept: String
        }

        let question: Question
        let source: Source
        let at: Double
        let verdict: Drill.Verdict?
        /// Why it's here: what its latest drill missed, in a sentence (empty when there's no drill).
        let why: String
        /// The session for the first concept that fell short, opened on it.
        let learn: Learn?
    }

    struct Areas: Hashable, Sendable {
        let concepts: [WeakConcept]
        let questions: [PracticeQuestion]
    }

    struct Understood: Hashable, Sendable {
        let understood: Int
        let total: Int
    }

    // MARK: Concepts

    /// Files are named by topic, e.g. accounting.json for Accounting.
    static let TOPIC_FILE: [String: String] = [
        "accounting": "Accounting",
        "ev": "EV / Equity Value / Capital Structure",
        "valuation": "Valuation",
        "ma": "M&A",
        "lbo": "LBO / Sponsors",
        "modeling": "Financial Modeling / Excel Logic",
        "markets": "Corporate Finance / Markets",
        "brainteasers": "Brainteasers",
        "industry": "Industry / Deal Judgment",
        "behavioral": "Behavioral / Practical Judgment",
    ]

    /// Every concept by id (`CONCEPTS`).
    static func CONCEPTS(in catalog: Catalog) -> [String: Concept] {
        index(catalog).concepts
    }

    /// The concept ids in the web's `Object.keys(CONCEPTS)` order: files by name, each file's concepts
    /// as listed. It decides the order of weak concepts that were missed in as many questions.
    static func conceptIDs(in catalog: Catalog) -> [String] {
        index(catalog).order
    }

    /// The concept each scored key point tests (in order). Every question is tagged.
    static func conceptsOf(_ x: Question, in catalog: Catalog) -> [String] {
        catalog.tags[x.number] ?? []
    }

    /// Every question that tests a concept, in the topic's usual order.
    static func questionsFor(_ conceptId: String, in catalog: Catalog) -> [Question] {
        index(catalog).questions[conceptId] ?? []
    }

    // MARK: Standing

    /// How a concept went in one attempt: needing to be taught counts as missing everything.
    private static func resultFor(_ x: Question, _ a: Progress.Attempt, _ conceptId: String, in catalog: Catalog) -> Drill.PointResult? {
        guard let i = conceptsOf(x, in: catalog).firstIndex(of: conceptId) else { return nil }
        // An attempt moved from a merged question scored that question's key points (focus.ts:68-74).
        if a.from != nil { return nil }
        if a.helped == true { return .missed }
        return a.points.indices.contains(i) ? a.points[i] : nil
    }

    private struct ConceptState {
        let missedIn: [Question]
        let weak: Bool
        let shaky: Bool
        let learned: Bool
        let drilledIn: Int
        /// Yes or no, by the latest evidence (focus.ts:81-115).
        let understood: Bool
    }

    /// A concept is weak when it fell short in two or more different questions (one miss is just
    /// that answer, a question to practice), or when they needed it taught. Two hits in a row clear
    /// it, which a concept drill of a few questions gives; misses before that point no longer count.
    /// Study sessions add to that: a concept left shaky in a session's quick check (since it was last
    /// cleared) is weak too, and one understood in a session after the misses is "learned": ready
    /// to be tested, which only a drill can confirm.
    /// Understood is yes or no, by the latest evidence: understood once its point was hit in a drill
    /// or it was understood in a study session, and no longer once it's missed, needed teaching or
    /// left shaky after that. A single question is enough: points are graded per concept.
    private static func conceptState(
        _ conceptId: String,
        _ drills: [String: Progress.DrillRecord],
        _ study: Progress.SessionMark?,
        in catalog: Catalog
    ) -> ConceptState {
        let evidence = questionsFor(conceptId, in: catalog)
            .flatMap { x in
                (drills[x.id]?.attempts ?? []).compactMap { a in
                    resultFor(x, a, conceptId, in: catalog).map {
                        Evidence(question: x, at: a.at, result: $0, helped: a.helped == true)
                    }
                }
            }
            .stableSorted { $0.at < $1.at }
        var since = 0
        for i in evidence.indices where i > 0 && evidence[i].result == .hit && evidence[i - 1].result == .hit {
            since = i + 1
        }
        let clearedAt = since > 0 ? evidence[since - 1].at : 0
        let open = evidence[since...].filter { $0.result != .hit }
        var seen = Set<String>()
        let missedIn = open.map(\.question).filter { seen.insert($0.id).inserted }
        let shaky = study.map { $0.status == .shaky && $0.at > clearedAt } ?? false
        let weak = missedIn.count >= 2 || open.contains { $0.helped } || shaky
        let lastMiss = open.last?.at ?? 0
        let learned = study.map { $0.status == .understood && $0.at > lastMiss } ?? false
        let drilledIn = Set(evidence.map(\.question.id)).count
        let last = evidence.last
        let understood: Bool
        if let study, last.map({ study.at > $0.at }) ?? true {
            understood = study.status == .understood
        } else {
            understood = last?.result == .hit
        }
        return ConceptState(
            missedIn: missedIn, weak: weak, shaky: shaky, learned: learned, drilledIn: drilledIn, understood: understood
        )
    }

    /// What the student's drills say about each of a study session's concepts, for its opening: not
    /// drilled yet, solid (drilled, nothing missed since it last cleared), or needing work (with the
    /// questions it slipped in, each with its drill's one-line takeaway when there is one).
    static func conceptRecords(_ ids: [String], _ drills: [String: Progress.DrillRecord], in catalog: Catalog) -> [ConceptRecord] {
        ids.map { id in
            let s = conceptState(id, drills, nil, in: catalog)
            return ConceptRecord(
                concept: id,
                standing: s.drilledIn == 0 ? .notDrilled : s.missedIn.isEmpty ? .solid : .needsWork,
                drilledIn: s.drilledIn,
                missedIn: s.missedIn.reversed().map {
                    ConceptRecord.Slip(number: $0.number, takeaway: drills[$0.id]?.attempts?.last?.takeaway)
                }
            )
        }
    }

    /// The latest study-session result for each concept, across sessions. A later result wins; at the
    /// same millisecond the web keeps the one its stored order reaches first, which a dictionary
    /// doesn't keep, so sessions are read in id order.
    private static func latestStudy(_ sessions: [String: [String: Progress.SessionMark]]) -> [String: Progress.SessionMark] {
        var latest: [String: Progress.SessionMark] = [:]
        for lesson in sessions.keys.sorted() {
            for (id, r) in sessions[lesson] ?? [:] where latest[id].map({ r.at > $0.at }) ?? true {
                latest[id] = r
            }
        }
        return latest
    }

    /// How many of a topic's concepts (its study sessions' syllabi) the student understands, for
    /// Progress's topic rows (see `conceptState`). Either kind of practice moves it. Several sessions (a whole topic) count a concept
    /// taught in more than one once.
    static func conceptsUnderstood(
        _ lessonIds: [String],
        _ drills: [String: Progress.DrillRecord],
        _ sessions: [String: [String: Progress.SessionMark]],
        in catalog: Catalog
    ) -> Understood {
        let study = latestStudy(sessions)
        var seen = Set<String>()
        let ids = lessonIds.flatMap { Syllabus.syllabusFor($0, in: catalog).map(\.id) }.filter { seen.insert($0).inserted }
        let understood = ids.filter { conceptState($0, drills, study[$0], in: catalog).understood }.count
        return Understood(understood: understood, total: ids.count)
    }

    /// One study session's concepts understood.
    static func conceptsUnderstood(
        _ lessonId: String,
        _ drills: [String: Progress.DrillRecord],
        _ sessions: [String: [String: Progress.SessionMark]],
        in catalog: Catalog
    ) -> Understood {
        conceptsUnderstood([lessonId], drills, sessions, in: catalog)
    }

    // MARK: Focus Areas

    /// The concepts an attempt fell short on (all of them when it had to be taught).
    private static func missedIn(_ x: Question, _ a: Progress.Attempt, in catalog: Catalog) -> [String] {
        a.from != nil ? [] : conceptsOf(x, in: catalog).enumerated()
            .filter { i, _ in a.helped == true || !a.points.indices.contains(i) || a.points[i] != .hit }
            .map(\.element)
    }

    /// The takeaway's first clause as a sentence: drills scored before takeaways were short may carry
    /// the fix after a colon or semicolon (`split(/[:;]/)[0].replace(/[.,]?\s*$/, '.')`).
    static func whyLine(_ takeaway: String) -> String {
        var scalars = Array(takeaway.unicodeScalars.prefix { $0 != ":" && $0 != ";" })
        while let last = scalars.last, Utils.isJSSpace(last) { scalars.removeLast() }
        if let last = scalars.last, last == "." || last == "," { scalars.removeLast() }
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars)
        return String(view) + "."
    }

    /// Why a question needs practice, in words (the coach's one-line takeaway when the AI scored it),
    /// and the one place to learn what it missed.
    private static func diagnosis(_ x: Question, _ a: Progress.Attempt, in catalog: Catalog) -> (why: String, learn: PracticeQuestion.Learn?) {
        let hits = a.points.filter { $0 == .hit }.count
        let why = a.takeaway.map(whyLine)
            ?? (a.helped == true
                ? "You needed this one taught before you could answer it."
                : "You covered \(hits) of \(a.points.count) key points.")
        let concepts = CONCEPTS(in: catalog)
        let concept = missedIn(x, a, in: catalog).lazy.compactMap { concepts[$0] }.first { !$0.lessons.isEmpty }
        return (why, concept.map { PracticeQuestion.Learn(lesson: $0.lessons[0], concept: $0.id) })
    }

    /// Weak concepts, most-missed first, and the questions to practice, latest first. A question to
    /// practice: its latest drill fell short, but not because of a weak concept (those show under
    /// the concept); or the student added it and hasn't drilled it to a 9 or 10 since. Drills and
    /// added questions are read in id order (a dictionary keeps no order); the sort by time decides
    /// the order shown.
    static func focusAreas(
        _ drills: [String: Progress.DrillRecord],
        _ focus: [String: Double],
        _ sessions: [String: [String: Progress.SessionMark]] = [:],
        in catalog: Catalog
    ) -> Areas {
        let study = latestStudy(sessions)
        let table = index(catalog)
        var concepts: [WeakConcept] = []
        for id in table.order {
            guard let concept = table.concepts[id] else { continue }
            let s = conceptState(id, drills, study[id], in: catalog)
            guard s.weak else { continue }
            let missed: [Question] = s.missedIn.reversed()
            let missedIDs = Set(missed.map(\.id))
            let rest = questionsFor(id, in: catalog).filter { !missedIDs.contains($0.id) }
            concepts.append(WeakConcept(concept: concept, shaky: s.shaky, learned: s.learned, missedIn: missed, questions: missed + rest))
        }
        concepts = concepts.stableSorted { $0.missedIn.count > $1.missedIn.count }
        let weakIds = Set(concepts.map(\.concept.id))

        var questions: [PracticeQuestion] = []
        for id in drills.keys.sorted() {
            guard let record = drills[id], let x = catalog.question(id: id), let last = record.attempts?.last,
                  last.verdict != .ready, (focus[id] ?? 0) == 0
            else { continue }
            if missedIn(x, last, in: catalog).contains(where: { weakIds.contains($0) }) { continue }
            let d = diagnosis(x, last, in: catalog)
            questions.append(PracticeQuestion(question: x, source: .drill, at: last.at, verdict: last.verdict, why: d.why, learn: d.learn))
        }
        for id in focus.keys.sorted() {
            guard let at = focus[id], let x = catalog.question(id: id) else { continue }
            let record = drills[id]
            if let record, record.at > at, record.verdict == .ready { continue }
            var why = "", learn: PracticeQuestion.Learn? = nil
            if let last = record?.attempts?.last, last.verdict != .ready { (why, learn) = diagnosis(x, last, in: catalog) }
            questions.append(PracticeQuestion(question: x, source: .you, at: at, verdict: record?.verdict, why: why, learn: learn))
        }
        return Areas(concepts: concepts, questions: questions.stableSorted { $0.at > $1.at })
    }

    /// A short concept test: a few different questions that test it, the ones missed most recently
    /// first, so passing shows understanding rather than one memorized answer.
    static func conceptDrillSet(_ c: WeakConcept, _ size: Int = 3) -> [Question] {
        size >= 0 ? Array(c.questions.prefix(size)) : Array(c.questions.dropLast(-size))
    }

    // MARK: Tables

    /// The web builds `CONCEPTS` and scans the bank for each concept's questions at import; here once
    /// per catalog. The entry holds its catalog, so a new catalog never hits a stale index.
    private struct Index: Sendable {
        let concepts: [String: Concept]
        let order: [String]
        let questions: [String: [Question]]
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

    /// Files in name order (the web's), each file's concepts as listed. Sessions that actually teach a
    /// concept (it's in their syllabus) come first, so "Learn it" opens the session built for it
    /// rather than one that only touches on it. A syllabus's sessions are read in curriculum order,
    /// the order the concept files list them (decoding loses it; Syllabus restores it the same way).
    private static func build(_ catalog: Catalog) -> Index {
        let curriculum = catalog.chapters.flatMap { $0.sections.flatMap { $0.lessons.map(\.id) } }
        let position = Dictionary(curriculum.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
        var concepts: [String: Concept] = [:]
        var order: [String] = []
        for name in catalog.concepts.keys.sorted() {
            guard let topic = TOPIC_FILE[name], let file = catalog.concepts[name] else { continue }
            let syllabus = file.syllabus ?? [:]
            let sessions = syllabus.keys.sorted { a, b in
                let pa = position[a] ?? .max, pb = position[b] ?? .max
                return pa != pb ? pa < pb : a < b
            }
            for c in file.concepts {
                let taught = sessions.filter { lesson in syllabus[lesson]?.contains { $0.concept == c.id } ?? false }
                var seen = Set<String>()
                let lessons = (taught + c.lessons).filter { seen.insert($0).inserted }
                if concepts[c.id] == nil { order.append(c.id) }
                concepts[c.id] = Concept(id: c.id, title: c.title, lessons: lessons, topic: topic)
            }
        }
        // Every tagged concept, declared or not, as the web's scan finds any id.
        var questions: [String: [Question]] = [:]
        for x in catalog.all {
            for id in Set(catalog.tags[x.number] ?? []) {
                questions[id, default: []].append(x)
            }
        }
        return Index(concepts: concepts, order: order, questions: questions)
    }
}
