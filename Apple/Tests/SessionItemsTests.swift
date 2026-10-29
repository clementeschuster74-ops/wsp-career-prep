import Foundation
import Testing
@testable import WSPPrep

/// SessionItems (src/data/sessionItems.ts) against the web code's outputs (session-items.json): the
/// in-progress and finished lists for study sessions of the bundled curriculum and mock interviews
/// of every length, for two real roles, read from the same progress JSON the web was given.
struct SessionItemsTests {
    struct Golden: Decodable {
        struct Item: Decodable {
            let kind: String
            let id: String
            let title: String
            let next: String?
            let progress: String?
            let share: Double?
            let meta: String?
            let action: String?
            let shaky: Int?
            let at: Double
            let to: String
        }
        struct Block: Decodable {
            let name: String
            let role: String
            let inProgress: [Item]
            let finished: [Item]
        }
        let now: Double
        let LESSON_COUNT: Int
        let states: [String: Progress.State]
        let lists: [String: [Block]]
    }

    /// The web's `to` for a route these lists open.
    private func path(_ route: Route) -> String {
        switch route {
        case .studySession(let lesson, nil, nil, nil, nil): "/sessions/\(lesson)"
        case .mock(let id): "/mock-interviews/\(id)"
        default: "\(route)"
        }
    }

    @Test(.enabled(if: Wave1Goldens.zoneCovered, "the goldens cover this time zone"))
    func listsMatchTheWebInThisTimeZone() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "session-items")
        let blocks = try #require(Wave1Goldens.zone(golden.lists))
        #expect(blocks.count == 8)
        for block in blocks {
            let label = "\(block.name) \(block.role)"
            let progress = try #require(golden.states[block.name], "\(label)")
            let lists = SessionItems.sessionItems(progress, block.role, now: golden.now, in: catalog)
            #expect(lists.inProgress.count == block.inProgress.count, "\(label)")
            #expect(lists.finished.count == block.finished.count, "\(label)")
            for (item, web) in zip(lists.inProgress, block.inProgress) {
                #expect(item.kind.rawValue == web.kind, "\(label) \(web.id)")
                #expect(item.id == web.id, "\(label)")
                #expect(item.title == web.title, "\(label) \(web.id)")
                #expect(item.next == web.next, "\(label) \(web.id)")
                #expect(item.progress == web.progress, "\(label) \(web.id)")
                #expect(item.share == web.share, "\(label) \(web.id)")
                #expect(item.at == web.at, "\(label) \(web.id)")
                #expect(path(item.to) == web.to, "\(label) \(web.id)")
            }
            for (item, web) in zip(lists.finished, block.finished) {
                #expect(item.kind.rawValue == web.kind, "\(label) \(web.id)")
                #expect(item.id == web.id, "\(label)")
                #expect(item.title == web.title, "\(label) \(web.id)")
                #expect(item.meta == web.meta, "\(label) \(web.id)")
                #expect(item.action == web.action, "\(label) \(web.id)")
                #expect(item.shaky == web.shaky, "\(label) \(web.id)")
                #expect(item.at == web.at, "\(label) \(web.id)")
                #expect(path(item.to) == web.to, "\(label) \(web.id)")
            }
        }
    }

    @Test func lessonCountMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "session-items")
        #expect(SessionItems.LESSON_COUNT(in: catalog) == golden.LESSON_COUNT)
    }

    /// A stored length the web doesn't know (it throws there) counts as the default's; a set count
    /// is one round of that many.
    @Test func unknownLengthFallsBackToTheDefault() {
        let setup = { (length: String, count: Double?) in
            Progress.MockInterview.Setup(
                mix: "full", topics: [], source: "all", difficulty: "adaptive", length: length, count: count, whole: nil
            )
        }
        #expect(SessionItems.totalQuestions(setup("marathon", nil)) == SessionItems.totalQuestions(setup("interview", nil)))
        #expect(SessionItems.totalQuestions(setup("superday", nil)) == 24)
        #expect(SessionItems.totalQuestions(setup("quick", 23)) == 23)
        #expect(SessionItems.totalQuestions(setup("quick", 0)) == 8)
    }
}
