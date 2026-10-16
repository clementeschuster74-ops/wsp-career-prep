import Foundation
import Testing
@testable import WSPPrep

/// SearchResults (src/components/search/SearchDialog.tsx) against the web dialog's own rendering
/// (search-dialog.json, written by Apple/scripts/goldens/search-dialog.goldens.tsx): for real
/// lessons, saved conversations, mock interviews and Coach chats, each query's groups and counts,
/// every row's icon, highlighted title, topic or role, date, highlighted snippet and what it opens,
/// the empty states, the announcement, and what Enter opens. The arrow keys are the system
/// selection list's on iPad and Mac (SR-09), so the golden's key moves aren't replayed. Time zone
/// UTC, locale en-US, as the golden was rendered.
struct SearchViewTests {
    struct Golden: Decodable {
        struct Chat: Decodable {
            let id: String
            let title: String
            let at: Double
            let pinned: Bool
        }
        struct Row: Decodable {
            let kind: String
            let title: [[Progress.Raw]]?
            let meta: String?
            let date: String?
            let snippet: [[Progress.Raw]]?
            let selected: Bool
            let opens: [[Progress.Raw]]
        }
        struct GroupCase: Decodable {
            let label: String
            let count: String?
            let rows: [Row]
        }
        struct Case: Decodable {
            let label: String
            let query: String
            let groups: [GroupCase]
            let empty: [String]?
            let live: String
        }
        struct Dated: Decodable {
            let at: Double
            let text: String?
        }
        let now: Double
        let state: Progress.State
        let chats: [Chat]
        let cases: [Case]
        let dates: [Dated]
    }

    private static let utc = TimeZone(identifier: "UTC")!
    private static let en = Locale(identifier: "en_US")

    /// A web callback's arguments as the row's target.
    private func target(_ call: [Progress.Raw]) -> SearchResults.Target? {
        let s = call.map(\.stringValue)
        guard let kind = s.first ?? nil, s.count > 1, let id = s[1] else { return nil }
        switch kind {
        case "session": return .session(lesson: id)
        case "conversation":
            guard s.count > 3, let conversation = s[2], let at = call[3].numberValue else { return nil }
            return .conversation(lesson: id, id: conversation, at: Int(at))
        case "mock": return .mock(id: id)
        case "chat": return .chat(id: id)
        default: return nil
        }
    }

    private func parts(_ parts: [SearchResults.Part]) -> [[Progress.Raw]] {
        parts.map { [.string($0.text), .bool($0.mark)] }
    }

    @Test func resultsMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "search-dialog")
        let chats = golden.chats.map { CoachChats.Chat(id: $0.id, title: $0.title, at: $0.at, pinned: $0.pinned) }
        #expect(golden.cases.count > 10)
        #expect(golden.cases.contains { !$0.groups.isEmpty } && golden.cases.contains { $0.empty != nil })
        for c in golden.cases {
            let label = "\(c.label) \(c.query)"
            let withData = c.label == "history"
            let groups = SearchResults.groups(
                c.query, withData ? golden.state : Progress.State(), withData ? chats : [], in: catalog
            )
            let q = SearchResults.query(c.query)
            let rows = groups.flatMap(\.rows)
            // The Search key opens the row the list marks current, the first.
            let first = SearchResults.firstTarget(
                c.query, withData ? golden.state : Progress.State(), withData ? chats : [], in: catalog
            )
            #expect(first == rows.first?.target, "\(label)")
            #expect(groups.map(\.label) == c.groups.map(\.label), "\(label)")
            for (group, gold) in zip(groups, c.groups) {
                #expect((q.isEmpty ? nil : String(group.rows.count)) == gold.count, "\(label) \(group.label)")
                #expect(group.rows.count == gold.rows.count, "\(label) \(group.label)")
                for (row, r) in zip(group.rows, gold.rows) {
                    let name = "\(label) \(row.id)"
                    #expect(row.kind.rawValue == r.kind, "\(name)")
                    #expect(parts(SearchResults.marked(row.title, q)) == r.title, "\(name)")
                    #expect(row.meta == r.meta, "\(name)")
                    let date = row.at.flatMap { $0 == 0 ? nil : SearchResults.shortDate($0, now: golden.now, timeZone: Self.utc, locale: Self.en) }
                    #expect(date == r.date, "\(name)")
                    #expect(row.snippet.map { parts(SearchResults.marked($0, q)) } == r.snippet, "\(name)")
                    let opened: [SearchResults.Target?] = [row.target]
                    #expect(r.opens.map(target) == opened, "\(name)")
                }
            }
            // The first row is current; nothing is listed when the web shows its empty text.
            #expect(c.groups.flatMap(\.rows).firstIndex(where: \.selected) == (rows.isEmpty ? nil : 0), "\(label)")
            let empty = SearchResults.empty(c.query)
            #expect((rows.isEmpty ? [empty.title, empty.detail] : nil) == c.empty, "\(label)")
            #expect(SearchResults.announcement(c.query, count: rows.count) == c.live, "\(label)")
        }
    }

    @Test func datesMatchTheWeb() throws {
        let golden = try MetaOrderGoldens.load(Golden.self, "search-dialog")
        #expect(golden.dates.count > 5)
        for d in golden.dates {
            #expect(SearchResults.shortDate(d.at, now: golden.now, timeZone: Self.utc, locale: Self.en) == d.text, "\(d.at)")
        }
    }

    /// The snippet keeps at most 24 characters before the match, cut at "…" and trimmed.
    @Test func snippetKeepsTheMatchInView() {
        let short = HistorySearch.Snippet(before: "Walk me through ", match: "DCF", after: ".")
        #expect(SearchResults.snippet(short) == "Walk me through DCF.")
        let long = HistorySearch.Snippet(before: "…a long opening sentence and then    more words ", match: "cash", after: " flow")
        #expect(SearchResults.snippet(long) == "…and then    more words cash flow")
    }

    /// The iPhone row's second line: the kind, then the topic or role and the date when there are.
    @Test func phoneLineNamesTheKind() {
        let now: Double = 1_792_000_000_000
        let study = SearchResults.Row(
            key: "l1", kind: .study, title: "The Three Financial Statements", meta: "Accounting",
            at: now, snippet: nil, target: .session(lesson: "l1"))
        #expect(SearchResults.phoneLine(study, now: now, timeZone: Self.utc, locale: Self.en) == "Study session · Accounting · Today")
        let chat = SearchResults.Row(key: "c1", kind: .chat, title: "DCF", meta: nil, at: 0, snippet: nil, target: .chat(id: "c1"))
        #expect(SearchResults.phoneLine(chat, now: now, timeZone: Self.utc, locale: Self.en) == "Chat")
    }
}
