import Foundation

/// src/data/historySearch.ts. The student's history, for the sidebar (and the iPhone Search tab's
/// History) and for search (⌘K, the Search tab): study sessions, mock interviews and Coach chats.
/// The lists run newest first, by last activity. Search finds study sessions by title and their
/// saved conversations by what was said (grouped by session, with a snippet around the first
/// match), mock interviews by their transcripts, and chats by title (FEATURES SR-05, SR-06, SR-07,
/// and SR-08's match rules and 48-character snippets; the highlighting of every word is
/// SearchView's). An empty query finds nothing; search lists recent history from `studyHistory`
/// and `mockHistory` instead.
///
/// Pure logic, no layout: the screens that show these results (Platform/Sidebar.swift,
/// Features/Search/SearchView.swift) carry the iPhone presentation notes.
///
/// Matching works as the web's does, on UTF-16 code units: the text is lowercased with
/// JavaScript's rules (`Utils.toLowerCase`), searched there, and the match's offsets cut the
/// original text, so snippets come out exactly as on the web.
enum HistorySearch {
    /// One row of the sidebar's study or mock history.
    struct HistoryItem: Hashable, Sendable, Identifiable {
        let id: String
        let title: String
        let status: SessionStatus.LessonStatus
        /// Last activity, in milliseconds since 1970.
        let at: Double
    }

    /// The text around a match, split so the match can be highlighted: `…` marks text cut off on
    /// either side.
    struct Snippet: Hashable, Sendable {
        let before: String
        let match: String
        let after: String
    }

    /// A saved study conversation that matches: the message the match is in (its index in
    /// `conversation.messages`, where the session opens) and the text around it.
    struct ConversationHit: Hashable, Sendable, Identifiable {
        let conversation: Progress.Conversation
        let at: Int
        let snippet: Snippet
        var id: String { conversation.id }
    }

    /// A study session that matches by title, by its conversations, or both.
    struct SessionHit: Hashable, Sendable, Identifiable {
        let lesson: Lesson
        /// The session's topic (`Chapter.name`).
        let chapter: String
        let titleMatch: Bool
        /// Most recent first.
        let conversations: [ConversationHit]
        var id: String { lesson.id }
    }

    /// A mock interview whose transcript matches: the round and turn of the first match.
    struct MockHit: Hashable, Sendable, Identifiable {
        let mock: Progress.MockInterview
        let round: Int
        let at: Int
        let snippet: Snippet
        var id: String { mock.id }
    }

    /// The web's `SNIPPET`: characters (UTF-16 code units) kept on each side of a match.
    static let SNIPPET = 48

    /// Every bundled study session with its topic, in curriculum order (the web's `LESSONS`).
    private static func lessons(in catalog: Catalog) -> [(lesson: Lesson, chapter: String)] {
        catalog.chapters.flatMap { chapter in
            chapter.sections.flatMap { section in section.lessons.map { (lesson: $0, chapter: chapter.name) } }
        }
    }

    /// The topic of a study session, nil for an id that isn't one.
    static func chapterOf(_ lessonId: String, in catalog: Catalog) -> String? {
        catalog.chapters.first { $0.sections.contains { $0.lessons.contains { $0.id == lessonId } } }?.name
    }

    /// Study sessions the student has started, by when they last studied them (a concept checked
    /// or a conversation continued).
    static func studyHistory(_ p: Progress.State, in catalog: Catalog) -> [HistoryItem] {
        lessons(in: catalog)
            .compactMap { entry -> HistoryItem? in
                let status = SessionStatus.sessionStatus(entry.lesson, p, in: catalog)
                guard status != .notStarted else { return nil }
                return HistoryItem(
                    id: entry.lesson.id,
                    title: entry.lesson.title,
                    status: status,
                    at: SessionStatus.sessionProgress(entry.lesson.id, p, in: catalog).last
                )
            }
            .stableSorted { $0.at > $1.at }
    }

    /// Mock interviews, by their last answer.
    static func mockHistory(_ p: Progress.State) -> [HistoryItem] {
        Progress.mocksByDate(p).map {
            HistoryItem(id: $0.id, title: Progress.mockTitle($0), status: $0.done ? .complete : .inProgress, at: $0.updatedAt)
        }
    }

    // MARK: Matching

    /// A query as the web reads it: trimmed and lowercased, then split into its words.
    private struct Query {
        let whole: [UInt16]
        let terms: [[UInt16]]

        /// nil when nothing is typed.
        init?(_ raw: String) {
            let query = Utils.toLowerCase(Utils.trim(raw))
            guard !query.isEmpty else { return nil }
            whole = Array(query.utf16)
            terms = query.unicodeScalars
                .split(whereSeparator: Utils.isJSSpace)
                .map { Array(String(String.UnicodeScalarView($0)).utf16) }
        }
    }

    /// `String.prototype.indexOf` on UTF-16 code units.
    private static func indexOf(_ needle: [UInt16], in haystack: [UInt16]) -> Int? {
        guard !needle.isEmpty else { return 0 }
        guard needle.count <= haystack.count else { return nil }
        for start in 0...(haystack.count - needle.count) where haystack[start] == needle[0] {
            if haystack[start..<(start + needle.count)].elementsEqual(needle) { return start }
        }
        return nil
    }

    /// The first place the query matches `text`: the whole query if it appears as typed, otherwise
    /// every word somewhere in the text (matched at the first word found).
    private static func findMatch(_ text: String, _ query: Query) -> (start: Int, length: Int)? {
        let lower = Array(Utils.toLowerCase(text).utf16)
        if let whole = indexOf(query.whole, in: lower) { return (whole, query.whole.count) }
        guard query.terms.count >= 2, query.terms.allSatisfy({ indexOf($0, in: lower) != nil }),
              let start = indexOf(query.terms[0], in: lower)
        else { return nil }
        return (start, query.terms[0].count)
    }

    /// `String.prototype.slice(from, to)` on UTF-16 code units, clamped as JavaScript clamps it.
    private static func slice(_ units: [UInt16], _ from: Int, _ to: Int) -> String {
        let a = min(max(from, 0), units.count)
        let b = min(max(to, 0), units.count)
        return a < b ? String(decoding: units[a..<b], as: UTF16.self) : ""
    }

    private static func snippetOf(_ text: String, _ start: Int, _ length: Int) -> Snippet {
        let units = Array(text.utf16)
        let from = max(0, start - SNIPPET)
        let to = min(units.count, start + length + SNIPPET)
        return Snippet(
            before: (from > 0 ? "…" : "") + slice(units, from, start),
            match: slice(units, start, start + length),
            after: slice(units, start + length, to) + (to < units.count ? "…" : "")
        )
    }

    // MARK: Search

    /// Study sessions whose title or saved conversations match: sessions with matching
    /// conversations first (most recent), then title-only matches, each in curriculum order.
    static func searchHistory(
        _ rawQuery: String,
        _ conversations: [String: Progress.Conversation],
        in catalog: Catalog
    ) -> [SessionHit] {
        guard let query = Query(rawQuery) else { return [] }
        // Newest first; the web keeps equal times in saved order, which a dictionary doesn't have,
        // so ties go by id as `Progress.conversationsFor` orders them.
        let byLesson = Dictionary(grouping: conversations.values.sorted {
            $0.updatedAt != $1.updatedAt ? $0.updatedAt > $1.updatedAt : $0.id < $1.id
        }, by: \.lessonId)
        var hits: [SessionHit] = []
        for (lesson, chapter) in lessons(in: catalog) {
            let titleMatch = findMatch(lesson.title, query) != nil
            var matches: [ConversationHit] = []
            for c in byLesson[lesson.id] ?? [] {
                for (i, m) in c.messages.enumerated() {
                    if let match = findMatch(m.text, query) {
                        matches.append(ConversationHit(conversation: c, at: i, snippet: snippetOf(m.text, match.start, match.length)))
                        break
                    }
                }
            }
            if titleMatch || !matches.isEmpty {
                hits.append(SessionHit(lesson: lesson, chapter: chapter, titleMatch: titleMatch, conversations: matches))
            }
        }
        let latest = { (h: SessionHit) in h.conversations.first?.conversation.updatedAt ?? 0 }
        return hits.stableSorted { latest($0) > latest($1) }
    }

    /// Mock interviews whose transcripts match, most recent first, each with a snippet.
    static func searchMocks(_ rawQuery: String, _ mocks: [String: Progress.MockInterview]) -> [MockHit] {
        guard let query = Query(rawQuery) else { return [] }
        // Ties by id, as `Progress.mocksByDate` orders them.
        let all = mocks.values.sorted { $0.updatedAt != $1.updatedAt ? $0.updatedAt > $1.updatedAt : $0.id < $1.id }
        var hits: [MockHit] = []
        for m in all {
            found: for (r, round) in m.rounds.enumerated() {
                for (i, t) in round.turns.enumerated() {
                    if let match = findMatch(t.text, query) {
                        hits.append(MockHit(mock: m, round: r, at: i, snippet: snippetOf(t.text, match.start, match.length)))
                        break found
                    }
                }
            }
        }
        return hits
    }

    /// Coach chats whose title matches (they're already newest first).
    static func searchChats(_ rawQuery: String, _ chats: [CoachChats.Chat]) -> [CoachChats.Chat] {
        guard let query = Query(rawQuery) else { return [] }
        return chats.filter { findMatch($0.title, query) != nil }
    }
}
