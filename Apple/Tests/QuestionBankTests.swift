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
/// first 500 and the total are compared. Also the footer about the questions outside the role, the
/// tag on them once shown, and the list's kept place (Q-28).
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
        struct Note: Decodable {
            let text: String
            let button: String
        }
        let name: String
        let url: String
        let role: String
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
        let outsideNote: Note?
        let tagged: [String]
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
        // Both kinds of case are there: lists with questions and empty ones, and the footer.
        #expect(golden.cases.contains { !$0.rows.isEmpty })
        #expect(golden.cases.contains { $0.empty != nil })
        #expect(golden.cases.contains { $0.outsideNote?.button == "Show Them" })
        #expect(golden.cases.contains { $0.outsideNote?.button == "Hide Them" })

        for c in golden.cases {
            let p = Progress.read(c.progress, topics: Set(catalog.chapters.map(\.name)))
            let view = try #require(Routes.target(of: DeepLinks.Location(c.url), in: catalog).questionView, "\(c.name)")
            let lists = QuestionBank.lists(view, c.role, p, in: catalog)
            let scope = lists.scope

            #expect(scope.tab.label == c.tab, "\(c.name): tab")

            // Topic tabs: every topic in the role's order by short name, with how many questions the
            // filters and search leave in it.
            var topics: [Case.Topic] = []
            if scope.tab == .all {
                topics = lists.topics.map {
                    Case.Topic(label: Curriculum.short($0, in: catalog), count: lists.counts[$0], selected: $0 == scope.chapter)
                }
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
                // (Drills' opened category is a section on the web's page, and not a list.)
                #expect(scope.tab == .drills || c.sections.isEmpty, "\(c.name): sections")
            }

            // The empty state, whose one button is Clear filters.
            let listView = scope.tab == .all
            if let empty = c.empty {
                #expect(listView && lists.questions.isEmpty, "\(c.name): empty")
                let e = QuestionBank.empty(view, scope, p, in: catalog)
                #expect(e.text == empty.text, "\(c.name): empty text")
                #expect(empty.buttons == ["Clear filters"], "\(c.name): empty buttons")
            } else {
                #expect(!listView || !lists.questions.isEmpty, "\(c.name): not empty")
            }

            let chips = listView ? QuestionBank.menuChips(view, in: catalog).map(\.label) : []
            #expect(chips == c.chips, "\(c.name): chips")
            let search: String? = scope.tab == .all ? "Search all questions" : nil
            #expect(search == c.search, "\(c.name): search label")
            let mineLine: String? = scope.tab == .mine && !lists.own.isEmpty ? QuestionBank.mineLine(lists.own.count) : nil
            #expect(mineLine == c.mineLine, "\(c.name): mine line")
            #expect((scope.tab == .mine && lists.own.isEmpty) == c.mineEmpty, "\(c.name): mine empty")

            // What the role leaves out: the footer and the tag on the shown ones.
            let note = listView ? QuestionBank.outsideNote(view, hidden: lists.hidden, role: c.role) : nil
            #expect(note?.text == c.outsideNote?.text, "\(c.name): outside note")
            #expect(note?.button == c.outsideNote?.button, "\(c.name): outside button")
            let tagged = lists.questions.prefix(c.rows.count)
                .filter { QuestionBank.notAskedTag($0, view, c.role, in: catalog) != nil }.map(\.number)
            #expect(tagged == c.tagged, "\(c.name): not asked tag")
            if let tag = lists.questions.lazy.compactMap({ QuestionBank.notAskedTag($0, view, c.role, in: catalog) }).first {
                #expect(tag == "Not asked for \(c.role)", "\(c.name): tag text")
            }

            // Where each control goes.
            for (key, expected) in c.leads {
                let got: String?
                switch key {
                case _ where key.hasPrefix("tab:"):
                    let tab = try #require(QuestionBank.ViewTab.allCases.first { "tab:\($0.label)" == key }, "\(c.name): \(key)")
                    if !QuestionBank.tabActs(tab, selected: scope.tab, view) {
                        // Nothing to do here: the web's address for the tab is the screen already showing.
                        let there = Routes.target(of: DeepLinks.Location(expected), in: catalog).questionView
                        got = there.map(QuestionBank.tab(of:)) == tab ? expected : c.url
                    } else {
                        got = Routes.questionsUrl(QuestionBank.tabView(tab, view, scope))
                    }
                case "open":
                    let first = try #require(lists.questions.first, "\(c.name): open")
                    got = Routes.questionsUrl(QuestionBank.openView(first, view, scope, p, in: catalog), number: first.number)
                case "topic":
                    got = Routes.questionsUrl(QuestionBank.updated(view, scope) { $0.topic = lists.topics[1] })
                case "type", "clear":
                    let typed = QuestionBank.search(view, scope, "cash")
                    got = Routes.questionsUrl(key == "type" ? typed : QuestionBank.search(typed, QuestionBank.scope(typed), ""))
                case "outside":
                    got = Routes.questionsUrl(QuestionBank.updated(view, scope) { $0.outside = view.outside == true ? nil : true })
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

    /// The tabs, in the web's order, with the short names phones show.
    @Test func tabsAreInTheWebsOrderWithShortNames() {
        let tabs = QuestionBank.ViewTab.allCases
        #expect(tabs.map(\.label) == ["Drills", "All questions", "My questions", "Sets", "Paper LBO", "Brain Teasers"])
        #expect(tabs.map { $0.short ?? $0.label } == ["Drills", "All", "Mine", "Sets", "LBO", "Teasers"])
        // Each tab's view is the tab it names, and a bare view is Drills.
        let role = Curriculum.ROLES[0]
        for tab in tabs {
            let view = QuestionBank.tabView(tab, QuestionView(), QuestionBank.scope(QuestionView()))
            #expect(QuestionBank.tab(of: view) == tab, "\(tab)")
            #expect(QuestionBank.scope(view).tab == tab, "\(tab) \(role)")
        }
        // All questions on a topic, with or without a filter, is All; a question opened from
        // Drills or Teasers belongs to it.
        #expect(QuestionBank.tab(of: QuestionView(topic: "Valuation")) == .all)
        #expect(QuestionBank.tab(of: QuestionView(q: "wacc")) == .all)
        #expect(QuestionBank.tab(of: QuestionView(teasers: TeasersView())) == .teasers)
        #expect(QuestionBank.tabView(.drills, QuestionView(topic: "Valuation"), QuestionBank.scope(QuestionView())).topic == nil)
    }

    /// Paper LBO is the bank's tab in place (`view.paperLbo`): selected on it, and every other
    /// tab leaves it, All questions fresh on the default topic, as from the web's /paper-lbo.
    @Test func paperLboIsATabInPlace() async throws {
        let searching = QuestionView(q: "cash")
        let lbo = QuestionBank.tabView(.lbo, searching, QuestionBank.scope(searching))
        let scope = QuestionBank.scope(lbo)
        #expect(scope.tab == .lbo)
        #expect(!QuestionBank.tabActs(.lbo, selected: scope.tab, lbo))
        for tab in QuestionBank.ViewTab.allCases where tab != .lbo {
            #expect(QuestionBank.tabView(tab, lbo, scope).paperLbo == nil, "\(tab)")
        }
        #expect(QuestionBank.tabView(.all, lbo, scope) == QuestionView(topic: scope.chapter))
    }

    /// Pressing the tab showing does nothing, except where it goes back to the tab's start.
    @Test func aTabGoesBackToItsStart() {
        var inSet = QuestionView(set: "s-1")
        #expect(QuestionBank.tabActs(.sets, selected: .sets, inSet))
        inSet.set = ""
        #expect(!QuestionBank.tabActs(.sets, selected: .sets, inSet))
        var drills = QuestionView(topic: "Valuation")
        drills.drills = true
        #expect(QuestionBank.tabActs(.drills, selected: .drills, drills))
        #expect(!QuestionBank.tabActs(.drills, selected: .drills, QuestionView()))
        #expect(QuestionBank.tabActs(.teasers, selected: .teasers, QuestionView(teasers: TeasersView(game: "group-it", day: "2026-10-16"))))
        #expect(!QuestionBank.tabActs(.teasers, selected: .teasers, QuestionView(teasers: TeasersView())))
        #expect(QuestionBank.tabActs(.mine, selected: .drills, QuestionView()))
    }

    /// The menu's pieces as QuestionBank.tsx builds them: every facet is multi-select.
    @Test func filterRules() {
        #expect(QuestionMeta.LIST_TIERS.map(\.id) == [.always, .usually, .sometimes])
        #expect(QuestionMeta.LIST_TIERS.map(\.label) == ["Always asked", "Often asked", "Rarely asked"])
        var view = QuestionView(topic: "Accounting")
        QuestionBank.toggling("tiers", "usually", in: &view)
        QuestionBank.toggling("tiers", "always", in: &view)
        // Options add up, in the facet's usual order, as the address reads them back.
        #expect(view.tiers == [.always, .usually])
        QuestionBank.toggling("tiers", "usually", in: &view)
        #expect(view.tiers == [.always])
        QuestionBank.toggling("tiers", "always", in: &view)
        #expect(view.tiers.isEmpty)
        QuestionBank.toggling("difficulties", "hard", in: &view)
        QuestionBank.toggling("difficulties", "easy", in: &view)
        #expect(view.difficulties == [.easy, .hard])
        QuestionBank.toggling("scores", "nailed", in: &view)
        QuestionBank.toggling("scores", "none", in: &view)
        #expect(view.scores == [.none, .nailed])
        #expect(QuestionBank.toggleTag(.weak, in: [.mastered]) == [.mastered, .weak])
        #expect(QuestionBank.toggleTag(.mastered, in: [.mastered, .weak]) == [.weak])
        view.difficulties = [.hard]
        view.scores = [.shaky]
        view.sort = .scoreAsc
        QuestionBank.removing("hard", in: &view)
        QuestionBank.removing("score-shaky", in: &view)
        QuestionBank.removing("sort", in: &view)
        #expect(view.difficulties.isEmpty && view.scores.isEmpty && view.sort == .number)
    }

    /// The footer about what the role never asks (QuestionBank.tsx:895-925), in the web's words.
    @Test func theFooterAboutQuestionsOutsideTheRole() {
        let role = "Private Equity"
        var view = QuestionView(topic: "Valuation")
        #expect(QuestionBank.outsideNote(view, hidden: 0, role: role) == nil)
        #expect(QuestionBank.outsideNote(view, hidden: 1, role: role)
            == .init(text: "1 question outside your role is hidden.", button: "Show Them"))
        #expect(QuestionBank.outsideNote(view, hidden: 12, role: role)
            == .init(text: "12 questions outside your role are hidden.", button: "Show Them"))
        view.q = "wacc"
        #expect(QuestionBank.outsideNote(view, hidden: 1, role: role)
            == .init(text: "1 more match outside your role.", button: "Show Them"))
        #expect(QuestionBank.outsideNote(view, hidden: 54, role: role)
            == .init(text: "54 more matches outside your role.", button: "Show Them"))
        view.outside = true
        #expect(QuestionBank.outsideNote(view, hidden: 0, role: role)
            == .init(text: "Showing questions outside your role too, tagged “Not asked for Private Equity”.", button: "Hide Them"))
    }

    /// Set names a sealed drill's header and Finish dialog carry (QuestionBank.tsx:1066-1085).
    @Test func sealedDrillNames() async throws {
        let catalog = try await ContentStore.shared.content()
        let name = { (set: DrillSet) in QuestionBank.sealedName(set, in: catalog) }
        #expect(name(.core(topic: "Valuation")) == "Core Valuation")
        #expect(name(.depth(topic: "M&A")) == "Depth M&A")
        #expect(name(.redo(topic: "EV / Equity Value / Capital Structure")) == "Redo Shaky EV & Cap Structure")
        let lesson = try #require(catalog.chapters.first { $0.name == "LBO / Sponsors" }?.sections.first?.lessons.first)
        #expect(name(.lesson(topic: "LBO / Sponsors", lesson: lesson.id)) == lesson.title)
        #expect(name(.extra(topic: "LBO / Sponsors", lesson: lesson.id)) == "Extra Practice: \(lesson.title)")
        #expect(name(.starred) == "Starred Questions")
        #expect(name(.story) == "Your Story")
        #expect(name(.stories) == "Behavioral Stories")
    }
}
