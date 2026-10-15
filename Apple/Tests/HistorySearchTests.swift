import Foundation
import Testing
@testable import WSPPrep

private typealias P = WSPPrep.Progress

/// HistorySearch (src/data/historySearch.ts): the cases of src/data/historySearch.test.ts, then the
/// web code's own outputs (history-search.json) for chapterOf over every bundled session, the
/// sidebar's study and mock history, and search over conversations, mock transcripts, session
/// titles and Coach chat titles, read from the same progress and chat records the web was given.
struct HistorySearchTests {
    // MARK: historySearch.test.ts

    /// The test file's `saved`: two conversations, in acc-fs-3 and acc-fs-1.
    private func saved() throws -> [String: P.Conversation] {
        let json = #"""
        {
          "a": {"id":"a","lessonId":"acc-fs-3","startedAt":2,"updatedAt":2,"origin":{"kind":"session"},
                "messages":[{"from":"coach","text":"What does depreciation do to cash?"},
                            {"from":"student","text":"Goodwill is tested for impairment, not amortized."}],
                "current":null,"covered":[]},
          "b": {"id":"b","lessonId":"acc-fs-1","startedAt":1,"updatedAt":1,"origin":{"kind":"session"},
                "messages":[{"from":"coach","text":"Walk me through the three statements."},
                            {"from":"student","text":"Net income flows down."}],
                "current":null,"covered":[]}
        }
        """#
        return try JSONDecoder().decode([String: P.Conversation].self, from: Data(json.utf8))
    }

    @Test func matchesConversationsByWhatWasSaidGroupedUnderTheirSessionWithASnippet() async throws {
        let catalog = try await ContentStore.shared.content()
        let conversations = try saved()
        let hits = HistorySearch.searchHistory("impairment", conversations, in: catalog)
        let hit = try #require(hits.first)
        #expect(hit.lesson.id == "acc-fs-3")
        #expect(hit.conversations.count == 1)
        #expect(hit.conversations[0].at == 1)
        #expect(hit.conversations[0].snippet.match == "impairment")
    }

    @Test func matchesSessionTitlesAndEveryWordOfAQueryAnywhereInAMessage() async throws {
        let catalog = try await ContentStore.shared.content()
        let conversations = try saved()
        #expect(HistorySearch.searchHistory("three financial", conversations, in: catalog).contains { $0.titleMatch })
        // Words out of order still match.
        let hit = try #require(HistorySearch.searchHistory("amortized goodwill", conversations, in: catalog).first)
        #expect(hit.conversations.first?.conversation.id == "a")
    }

    @Test func findsNothingWithNothingTyped() async throws {
        let catalog = try await ContentStore.shared.content()
        let conversations = try saved()
        #expect(HistorySearch.searchHistory("  ", conversations, in: catalog).isEmpty)
    }

    /// The chat listing half of this case is ChatStoreTests'; this is its search.
    @Test func searchesCoachChatsByTitle() throws {
        let records = try #require(P.parse(Data(#"""
        [
          {"id":"a","title":"DCF basics","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-02T10:00:00.000Z"},
          {"id":"b","title":"LBO returns","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-03T10:00:00.000Z","pinned":true},
          {"id":"c","title":"Archived one","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-04T10:00:00.000Z","archived":true},
          {"id":"d","title":"New Coach conversation","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-01T10:00:00.000Z"},
          {"id":"e"},
          null
        ]
        """#.utf8))?.arrayValue)
        let chats = CoachChats.chatsFrom(records)
        #expect(HistorySearch.searchChats("dcf", chats).map(\.title) == ["DCF basics"])
        #expect(HistorySearch.searchChats("", chats).isEmpty)
    }

    // MARK: Goldens from the web code

    struct Golden: Decodable {
        struct Chapter: Decodable {
            let id: String
            let chapter: String?
        }
        struct Item: Decodable {
            let id: String
            let title: String
            let status: String
            let at: Double
        }
        struct ConversationHit: Decodable {
            let id: String
            let at: Int
            let snippet: [String]
        }
        struct SessionHit: Decodable {
            let lesson: String
            let chapter: String
            let titleMatch: Bool
            let conversations: [ConversationHit]
        }
        struct MockHit: Decodable {
            let id: String
            let round: Int
            let at: Int
            let snippet: [String]
        }
        struct Query: Decodable {
            let query: String
            let sessions: [SessionHit]
            let mocks: [MockHit]
            let chats: [String]
        }
        let chapterOf: [Chapter]
        let progress: P.State
        let records: [P.Raw]
        let studyHistory: [Item]
        let mockHistory: [Item]
        let queries: [Query]
    }

    private func golden() throws -> Golden {
        try MetaOrderGoldens.load(Golden.self, "history-search")
    }

    private func parts(_ s: HistorySearch.Snippet) -> [String] {
        [s.before, s.match, s.after]
    }

    @Test func chapterOfMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try golden()
        #expect(golden.chapterOf.count > 100)
        for c in golden.chapterOf {
            #expect(HistorySearch.chapterOf(c.id, in: catalog) == c.chapter, "\(c.id)")
        }
    }

    @Test func studyAndMockHistoryMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try golden()
        // The progress must have survived decoding, or the comparison proves nothing.
        #expect(golden.progress.conversations.count == 10)
        #expect(golden.progress.sessions.count == 6)
        #expect(golden.progress.mocks.count == 3)
        let study = HistorySearch.studyHistory(golden.progress, in: catalog)
        #expect(study.map(\.id) == golden.studyHistory.map(\.id))
        #expect(study.map(\.title) == golden.studyHistory.map(\.title))
        #expect(study.map(\.status.rawValue) == golden.studyHistory.map(\.status))
        #expect(study.map(\.at) == golden.studyHistory.map(\.at))
        let mocks = HistorySearch.mockHistory(golden.progress)
        #expect(mocks.map(\.id) == golden.mockHistory.map(\.id))
        #expect(mocks.map(\.title) == golden.mockHistory.map(\.title))
        #expect(mocks.map(\.status.rawValue) == golden.mockHistory.map(\.status))
        #expect(mocks.map(\.at) == golden.mockHistory.map(\.at))
    }

    @Test func searchMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try golden()
        let chats = CoachChats.chatsFrom(golden.records)
        // Both found and not-found queries, so a search that finds nothing can't pass.
        #expect(golden.queries.contains { !$0.sessions.isEmpty } && golden.queries.contains { $0.sessions.isEmpty })
        #expect(golden.queries.contains { !$0.mocks.isEmpty } && golden.queries.contains { !$0.chats.isEmpty })
        for q in golden.queries {
            let label = "query \(q.query.debugDescription)"
            let sessions = HistorySearch.searchHistory(q.query, golden.progress.conversations, in: catalog)
            #expect(sessions.map(\.lesson.id) == q.sessions.map(\.lesson), "\(label)")
            #expect(sessions.map(\.chapter) == q.sessions.map(\.chapter), "\(label)")
            #expect(sessions.map(\.titleMatch) == q.sessions.map(\.titleMatch), "\(label)")
            for (hit, want) in zip(sessions, q.sessions) {
                #expect(hit.conversations.map(\.conversation.id) == want.conversations.map(\.id), "\(label) \(want.lesson)")
                #expect(hit.conversations.map(\.at) == want.conversations.map(\.at), "\(label) \(want.lesson)")
                #expect(hit.conversations.map { parts($0.snippet) } == want.conversations.map(\.snippet), "\(label) \(want.lesson)")
            }
            let mocks = HistorySearch.searchMocks(q.query, golden.progress.mocks)
            #expect(mocks.map(\.mock.id) == q.mocks.map(\.id), "\(label)")
            #expect(mocks.map(\.round) == q.mocks.map(\.round), "\(label)")
            #expect(mocks.map(\.at) == q.mocks.map(\.at), "\(label)")
            #expect(mocks.map { parts($0.snippet) } == q.mocks.map(\.snippet), "\(label)")
            #expect(HistorySearch.searchChats(q.query, chats).map(\.id) == q.chats, "\(label)")
        }
    }
}
