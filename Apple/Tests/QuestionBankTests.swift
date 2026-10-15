import Foundation
import Testing
@testable import WSPPrep

/// The Question Bank's list (src/components/questions/QuestionBank.tsx) pinned to the web page's
/// own rendering (Apple/scripts/goldens/question-bank.json, written by question-bank.goldens.tsx):
/// for each address and set of marks, the selected view tab, the topic chips and counts, every
/// question shown in order, All questions' search headings, the empty message and its buttons, the
/// Filters chips, the search box's name, My questions' line, and where each control goes (view
/// tabs, a topic, All topics, a row's Open, typing and clearing a search, the empty state's
/// buttons). The web pages its list (500 a page in the goldens); natively it's one list, so the
/// first 500 and the total are compared. Also the list's kept place (Q-28).
struct QuestionBankTests {
    struct Golden: Decodable {
        let cases: [Case]
    }

    struct Case: Decodable {
        struct Topic: Decodable {
            let label: String
            let count: Int?
            let selected: Bool
        }
        struct Heading: Decodable {
            let chapter: String
            let heading: String?
            let count: String?
            let noMatches: Bool
            let alsoIn: Bool
        }
        struct EmptyOut: Decodable {
            let text: String
            let buttons: [String]
        }
        let name: String
        let url: String
        let role: String
        let depth: String
        let progress: Progress.Raw
        let tab: String?
        let topics: [Topic]
        let rows: [String]
        let total: Int
        let sections: [Heading]
        let empty: EmptyOut?
        let chips: [String]
        let search: String?
        let mineLine: String?
        let mineEmpty: Bool
        let leads: [String: String]
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/question-bank.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    @Test func listsMatchTheWebPage() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(golden.cases.count == 25)
        // Both kinds of case are there: lists with questions and empty ones.
        #expect(golden.cases.contains { !$0.rows.isEmpty })
        #expect(golden.cases.contains { $0.empty != nil })

        for c in golden.cases {
            let p = Progress.read(c.progress, topics: Set(catalog.chapters.map(\.name)))
            let view = try #require(Routes.target(of: DeepLinks.Location(c.url), in: catalog).questionView, "\(c.name)")
            let lists = QuestionBank.lists(view, c.role, c.depth, p, in: catalog)
            let scope = lists.scope

            #expect(scope.tab.label == c.tab, "\(c.name): tab")

            // Topic chips: Your list's topics then All topics; All questions' every topic.
            var topics: [Case.Topic] = []
            switch scope.tab {
            case .yours:
                topics = lists.topics.map { Case.Topic(label: $0, count: lists.counts[$0], selected: $0 == scope.listTopic) }
                topics.append(Case.Topic(label: "All topics", count: lists.allCount, selected: scope.listTopic == nil))
            case .all:
                topics = lists.topics.map { Case.Topic(label: $0, count: lists.counts[$0], selected: $0 == scope.chapter) }
            default:
                break
            }
            #expect(topics.map(\.label) == c.topics.map(\.label), "\(c.name): topics")
            #expect(topics.map(\.count) == c.topics.map(\.count), "\(c.name): topic counts")
            #expect(topics.map(\.selected) == c.topics.map(\.selected), "\(c.name): selected topic")

            // The questions, in order.
            #expect(lists.questions.prefix(c.rows.count).map(\.number) == c.rows, "\(c.name): rows")
            #expect(lists.questions.count == c.total, "\(c.name): total")

            // All questions' sections, with a search's headings and labels.
            if scope.tab == .all {
                #expect(lists.groups.map(\.chapter) == c.sections.map(\.chapter), "\(c.name): sections")
                let headings = lists.groups.map { g -> String? in g.heading ? g.chapter : nil }
                let counts = lists.groups.map { g -> String? in g.heading ? QuestionBank.countLabel(g.questions.count) : nil }
                #expect(headings == c.sections.map(\.heading), "\(c.name): headings")
                #expect(counts == c.sections.map(\.count), "\(c.name): counts")
                #expect(lists.groups.map(\.noMatches) == c.sections.map(\.noMatches), "\(c.name): no matches")
                #expect(lists.groups.map(\.alsoIn) == c.sections.map(\.alsoIn), "\(c.name): also in")
            } else {
                #expect(c.sections.isEmpty, "\(c.name): sections")
            }

            // The empty state.
            let listView = scope.tab == .yours || scope.tab == .all
            if let empty = c.empty {
                #expect(listView && lists.questions.isEmpty, "\(c.name): empty")
                let e = QuestionBank.empty(view, scope, p, in: catalog)
                #expect(e.text == empty.text, "\(c.name): empty text")
                let buttons = (e.searchAll ? ["Search all questions"] : []) + (e.clearFilters ? ["Clear filters"] : [])
                #expect(buttons == empty.buttons, "\(c.name): empty buttons")
            } else {
                #expect(!listView || !lists.questions.isEmpty, "\(c.name): not empty")
            }

            let chips = listView ? QuestionBank.menuChips(view, in: catalog).map(\.label) : []
            #expect(chips == c.chips, "\(c.name): chips")
            let search: String? = scope.tab == .yours ? "Search your list" : scope.tab == .all ? "Search all questions" : nil
            #expect(search == c.search, "\(c.name): search label")
            let mineLine: String? = scope.tab == .mine && !lists.own.isEmpty ? QuestionBank.mineLine(lists.own.count) : nil
            #expect(mineLine == c.mineLine, "\(c.name): mine line")
            #expect((scope.tab == .mine && lists.own.isEmpty) == c.mineEmpty, "\(c.name): mine empty")

            // Where each control goes.
            for (key, expected) in c.leads {
                let got: String?
                switch key {
                case _ where key.hasPrefix("tab:"):
                    let tab = try #require(QuestionBank.ViewTab.allCases.first { "tab:\($0.label)" == key }, "\(c.name): \(key)")
                    if !QuestionBank.tabActs(tab, selected: scope.tab, view) {
                        got = c.url
                    } else {
                        let next = QuestionBank.tabView(tab, view, scope)
                        // Paper LBO is the bank's tab in place; its link is the web's own page.
                        got = next.paperLbo == true ? "/paper-lbo" : Routes.questionsUrl(next)
                    }
                case "open":
                    let first = try #require(lists.questions.first, "\(c.name): open")
                    got = Routes.questionsUrl(QuestionBank.openView(first, view, scope, p, in: catalog), number: first.number)
                case "topic":
                    got = Routes.questionsUrl(QuestionBank.updated(view, scope) { $0.topic = lists.topics[1] })
                case "allTopics":
                    got = Routes.questionsUrl(QuestionBank.updated(view, scope) { $0.topic = "all" })
                case "type", "clear":
                    let typed = QuestionBank.search(view, scope, "cash", searchedFrom: nil)
                    if key == "type" {
                        got = Routes.questionsUrl(typed.view)
                    } else {
                        let next = QuestionBank.scope(typed.view, c.role, c.depth, in: catalog)
                        got = Routes.questionsUrl(QuestionBank.search(typed.view, next, "", searchedFrom: typed.searchedFrom).view)
                    }
                case "empty:Search all questions":
                    got = Routes.questionsUrl(QuestionBank.searchAll(view, scope))
                case "empty:Clear filters":
                    got = Routes.questionsUrl(QuestionBank.clearFilters(view, scope, in: catalog))
                default:
                    got = nil
                }
                #expect(got == expected, "\(c.name): \(key)")
            }
        }
    }

    /// Q-28: the list goes back to the row that was at its top, if it still shows it.
    @Test func theListKeepsItsPlace() {
        let ids = ["ACC-1", "ACC-2", "ACC-3", "ACC-4"].map { $0.lowercased() }
        // Rows come and go in any order; the first shown one in list order is the top.
        #expect(QuestionBank.topVisible(ids, ["acc-4", "acc-3", "acc-2"]) == "acc-2")
        #expect(QuestionBank.topVisible(ids, []) == nil)
        #expect(QuestionBank.topVisible(ids, ["val-1"]) == nil)
        #expect(QuestionBank.restoreTarget(saved: "acc-3", ids: ids) == "acc-3")
        // Nothing kept, or a row the list no longer shows (a filter changed it): start at the top.
        #expect(QuestionBank.restoreTarget(saved: "", ids: ids) == nil)
        #expect(QuestionBank.restoreTarget(saved: "val-1", ids: ids) == nil)
        // The header still on screen keeps the list at its top, as the view saves it.
        let top = QuestionBank.topVisible([QuestionBank.topID] + ids, [QuestionBank.topID, "acc-1"])
        #expect(top == QuestionBank.topID)
        #expect(QuestionBank.restoreTarget(saved: top ?? "", ids: ids) == nil)
    }

    /// Paper LBO is the bank's fifth tab in place (`view.paperLbo`): selected on it, and every other
    /// tab leaves it, All questions fresh on the default topic, as from the web's /paper-lbo.
    @Test func paperLboIsATabInPlace() async throws {
        let catalog = try await ContentStore.shared.content()
        let role = Curriculum.ROLES[0]
        let searching = QuestionView(yours: false, q: "cash")
        let lbo = QuestionBank.tabView(.lbo, searching, QuestionBank.scope(searching, role, "focused", in: catalog))
        let scope = QuestionBank.scope(lbo, role, "focused", in: catalog)
        #expect(scope.tab == .lbo)
        #expect(!QuestionBank.tabActs(.lbo, selected: scope.tab, lbo))
        for tab in QuestionBank.ViewTab.allCases where tab != .lbo {
            #expect(QuestionBank.tabView(tab, lbo, scope).paperLbo == nil, "\(tab)")
        }
        #expect(QuestionBank.tabView(.all, lbo, scope) == QuestionView(yours: false, topic: scope.chapter))
    }

    /// The menu's pieces as QuestionBank.tsx builds them.
    @Test func filterRules() {
        #expect(QuestionBank.tierOptions("focused").map(\.id) == [.always, .usually])
        #expect(QuestionBank.tierOptions("comprehensive").map(\.id) == [.always, .usually, .sometimes])
        var view = QuestionView(yours: false, topic: "Accounting")
        QuestionBank.toggling("tiers", "always", in: &view)
        #expect(view.tiers == [.always])
        QuestionBank.toggling("tiers", "usually", in: &view)
        #expect(view.tiers == [.usually])
        QuestionBank.toggling("tiers", "usually", in: &view)
        #expect(view.tiers.isEmpty)
        #expect(QuestionBank.toggleTag(.weak, in: [.mastered]) == [.mastered, .weak])
        #expect(QuestionBank.toggleTag(.mastered, in: [.mastered, .weak]) == [.weak])
        view.difficulties = [.hard]
        view.scores = [.low]
        view.sort = .scoreAsc
        QuestionBank.removing("hard", in: &view)
        QuestionBank.removing("score-0-4", in: &view)
        QuestionBank.removing("sort", in: &view)
        #expect(view.difficulties.isEmpty && view.scores.isEmpty && view.sort == .number)
    }
}
