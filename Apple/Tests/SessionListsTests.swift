import Foundation
import Testing
@testable import WSPPrep

/// Sessions' lists (src/components/coach/SessionLists.tsx) against what the web rendered
/// (Apple/scripts/goldens/session-lists.json, written by session-lists.goldens.tsx): the AI Coach
/// start screen's list for Study and Mock interview (title, where See all goes, each row's icon,
/// title, meta, green or not, and what it opens), Study's search, and the study library's overview
/// (Pick up where you left off before and after Show all, For you, Finished, empty lines), for real
/// roles and progress states, in this time zone.
struct SessionListsTests {
    struct Golden: Decodable {
        struct RowOut: Decodable {
            let icon: String
            let title: String
            let meta: String?
            let suggestion: Bool
            let opens: [String]
        }
        struct SeeAllOut: Decodable {
            let text: String
            let opens: [String]
        }
        struct ListOut: Decodable {
            let title: String
            let seeAll: SeeAllOut?
            let rows: [RowOut]
            let empty: String?
        }
        struct InProgress: Decodable {
            let badge: String
            let title: String
            let next: String
            let progress: String
            let width: String
            let when: String
            let opens: [String]
        }
        struct ToggleOut: Decodable {
            let text: String
            let expanded: String?
        }
        struct CardOut: Decodable {
            let title: String
            let concepts: String
            let intro: String
            let opens: [String]
        }
        struct FinishedOut: Decodable {
            let label: String?
            let title: String
            let meta: String
            let action: String
            let spoken: String
            let opens: [String]
        }
        struct SectionOut: Decodable {
            let title: String
            let aside: String?
            let empty: String?
            let inProgress: [InProgress]
            let toggle: ToggleOut?
            let cards: [CardOut]
            let finished: [FinishedOut]
        }
        struct OverviewOut: Decodable {
            let before: [SectionOut]
            let after: [SectionOut]?
        }
        struct Block: Decodable {
            let name: String
            let role: String
            let study: ListOut
            let mock: ListOut
            let mockQuery: ListOut
            let overview: OverviewOut
        }
        struct Search: Decodable {
            let query: String
            let list: ListOut
        }
        let now: Double
        let states: [String: Progress.State]
        let lists: [String: [Block]]
        let searches: [Search]
    }

    /// The web's path for a screen these lists open.
    private static func path(_ route: Route) -> String {
        switch route {
        case .studySession(let lesson, nil, nil, nil, nil): "/sessions/\(lesson)"
        case .mock(let id): "/mock-interviews/\(id)"
        case .studyLibrary(nil, nil, ""): "/sessions"
        case .mockHome: "/mock-interviews"
        default: "\(route)"
        }
    }

    private static func opens(_ target: SessionLists.Target) -> [String] {
        switch target {
        case .lesson(let id): ["lesson", id]
        case .route(let route): ["goTo", path(route)]
        case .mockSetup(let id): ["mockSetup", id]
        }
    }

    private static func check(_ list: SessionLists.Shortlist, _ web: Golden.ListOut, _ label: String) {
        #expect(list.title == web.title, "\(label)")
        #expect(list.seeAll.map(path) == web.seeAll?.opens.last, "\(label)")
        #expect(web.seeAll.map { $0.text == "See all" && $0.opens.first == "goTo" } ?? true, "\(label)")
        #expect(list.empty == web.empty, "\(label)")
        #expect(list.rows.count == web.rows.count, "\(label)")
        for (row, w) in zip(list.rows, web.rows) {
            #expect(row.kind.rawValue == w.icon, "\(label) \(w.title)")
            #expect(row.title == w.title, "\(label)")
            #expect(row.meta == w.meta, "\(label) \(w.title)")
            #expect(row.suggestion == w.suggestion, "\(label) \(w.title)")
            #expect(opens(row.target) == w.opens, "\(label) \(w.title)")
        }
    }

    private static func check(
        _ sections: [Golden.SectionOut], _ overview: SessionLists.Overview, all: Bool, now: Double,
        in catalog: Catalog, _ label: String
    ) {
        #expect(sections.map(\.title) == [SessionLists.PICK_UP, SessionLists.FOR_YOU, SessionLists.FINISHED], "\(label)")
        guard sections.count == 3 else { return }
        let (pick, forYou, finished) = (sections[0], sections[1], sections[2])

        let items = overview.inProgress
        #expect(pick.aside == SessionLists.aside(items.count), "\(label)")
        #expect(pick.empty == (items.isEmpty ? SessionLists.PICK_UP_EMPTY : nil), "\(label)")
        let shown = all ? items : Array(items.prefix(SessionLists.SHOWN))
        #expect(shown.count == pick.inProgress.count, "\(label)")
        for (item, w) in zip(shown, pick.inProgress) {
            #expect(SessionLists.badge(item.kind) == w.badge, "\(label) \(w.title)")
            #expect(item.title == w.title, "\(label)")
            #expect(item.next == w.next, "\(label) \(w.title)")
            #expect(item.progress == w.progress, "\(label) \(w.title)")
            let width = Double(w.width.dropLast()) ?? -1
            #expect(abs(item.share * 100 - width) < 1e-9, "\(label) \(w.title)")
            #expect(Utils.relativeDay(item.at, now) == w.when, "\(label) \(w.title)")
            #expect(["goTo", path(item.to)] == w.opens, "\(label) \(w.title)")
        }
        #expect(
            pick.toggle?.text == (items.count > SessionLists.SHOWN ? SessionLists.toggle(all: all, count: items.count) : nil),
            "\(label)")

        #expect(forYou.empty == (overview.forYou.isEmpty ? SessionLists.FOR_YOU_EMPTY : nil), "\(label)")
        #expect(overview.forYou.count == forYou.cards.count, "\(label)")
        for (lesson, w) in zip(overview.forYou, forYou.cards) {
            #expect(lesson.title == w.title, "\(label)")
            #expect(SessionLists.concepts(lesson.id, in: catalog) == w.concepts, "\(label) \(w.title)")
            #expect(lesson.intro == w.intro, "\(label) \(w.title)")
            #expect(["lesson", lesson.id] == w.opens, "\(label) \(w.title)")
        }

        #expect(finished.empty == (overview.finished.isEmpty ? SessionLists.FINISHED_EMPTY : nil), "\(label)")
        #expect(overview.finished.count == finished.finished.count, "\(label)")
        for (item, w) in zip(overview.finished, finished.finished) {
            #expect(w.label == "Finished", "\(label)")
            #expect(item.title == w.title, "\(label)")
            #expect(item.meta == w.meta, "\(label) \(w.title)")
            #expect(item.action == w.action, "\(label) \(w.title)")
            #expect("\(item.action): \(item.title)" == w.spoken, "\(label) \(w.title)")
            #expect(["goTo", path(item.to)] == w.opens, "\(label) \(w.title)")
        }
    }

    @Test(.enabled(if: Wave1Goldens.zoneCovered, "the goldens cover this time zone"))
    func listsMatchTheWebInThisTimeZone() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "session-lists")
        let blocks = try #require(Wave1Goldens.zone(golden.lists))
        #expect(blocks.count == 6)
        for block in blocks {
            let label = "\(block.name) \(block.role)"
            let progress = try #require(golden.states[block.name], "\(label)")
            let now = golden.now
            Self.check(SessionLists.jumpBackIn(.study, "", progress, block.role, now: now, in: catalog), block.study, "\(label) study")
            Self.check(SessionLists.jumpBackIn(.mock, "", progress, block.role, now: now, in: catalog), block.mock, "\(label) mock")
            // A query is ignored outside Study.
            Self.check(
                SessionLists.jumpBackIn(.mock, "accounting", progress, block.role, now: now, in: catalog),
                block.mockQuery, "\(label) mock query")

            let overview = SessionLists.overview(progress, block.role, now: now, in: catalog)
            Self.check(block.overview.before, overview, all: false, now: now, in: catalog, "\(label) overview")
            #expect((block.overview.after != nil) == (overview.inProgress.count > SessionLists.SHOWN), "\(label)")
            if let after = block.overview.after {
                Self.check(after, overview, all: true, now: now, in: catalog, "\(label) show all")
            }
        }
    }

    @Test func studySearchMatchesTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "session-lists")
        #expect(golden.searches.count == 6)
        // Both outcomes are covered: matches and the no-match line.
        #expect(golden.searches.contains { $0.list.empty != nil })
        #expect(golden.searches.contains { !$0.list.rows.isEmpty })
        let progress = try #require(golden.states["empty"])
        for search in golden.searches {
            let list = SessionLists.jumpBackIn(.study, search.query, progress, "Investment Banking", in: catalog)
            Self.check(list, search.list, "search \(search.query)")
        }
    }

    @Test func goldensCoverEveryList() throws {
        let golden = try MetaOrderGoldens.load(Golden.self, "session-lists")
        let blocks = try #require(golden.lists["UTC"])
        // Each title, every target kind and both overview states appear, so a list the web shows
        // isn't left untested.
        let titles = Set(blocks.flatMap { [$0.study.title, $0.mock.title] })
        #expect(titles == ["For you", "A good place to start", "Jump back in"])
        let opens = Set(blocks.flatMap { ($0.study.rows + $0.mock.rows).compactMap(\.opens.first) })
        #expect(opens == ["lesson", "goTo", "mockSetup"])
        #expect(blocks.contains { $0.overview.after != nil })
        #expect(blocks.contains { !($0.overview.before.last?.finished.isEmpty ?? true) })
        #expect(blocks.contains { $0.overview.before.first?.empty != nil })
    }
}
