import Foundation
import SwiftUI
import Testing
@testable import WSPPrep

/// src/lib/routes.ts has no web test, so the address reading and writing are pinned to the web
/// code's own outputs (Apple/scripts/goldens/routes.json, written by routes.goldens.ts). The
/// mapping of links onto destinations is native (App.tsx and each page read their address), so
/// it is checked against what those pages show.
struct RoutesTests {
    struct Golden: Decodable, Sendable {
        struct DrillSetShape: Decodable, Equatable {
            let kind: String
            let topic: String?
            let lesson: String?
        }
        struct Teasers: Decodable, Equatable {
            let game: String?
            let day: String?
            let week: String?
        }
        struct View: Decodable, Equatable {
            let yours: Bool
            let teasers: Teasers?
            let mine: Bool
            let topic: String?
            let tiers: [String]
            let q: String
            let difficulties: [String]
            let scores: [String]
            let tags: [String]
            let starred: Bool
            let concept: String?
            let sort: String
            let set: String?
            let drillSet: DrillSetShape?
            let from: String?
            let outside: Bool
        }
        struct ViewCase: Decodable {
            let query: String
            let view: View
            let url: String
            let question: String
            let drill: String
        }
        struct PageCase: Decodable {
            let path: String
            let page: String
        }
        struct SubpathCase: Decodable {
            let path: String
            let page: String
            let sub: String?
        }
        struct SlugCase: Decodable {
            let slug: String?
            let topic: String?
        }
        struct TopicCase: Decodable {
            let topic: String
            let slug: String
        }
        struct SetCase: Decodable {
            let set: String
            let number: String?
            let url: String
        }
        let PAGE_PATH: [String: String]
        let TEST_PATH: String
        let PLAN_PATH: String
        let views: [ViewCase]
        let pages: [PageCase]
        let subpaths: [SubpathCase]
        let slugs: [SlugCase]
        let topics: [TopicCase]
        let sets: [SetCase]
    }

    static let golden: Golden = {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/routes.json").standardized
        // A missing or broken fixture fails every test that reads it.
        return try! JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }()

    static func shape(_ view: QuestionView) -> Golden.View {
        Golden.View(
            yours: view.yours,
            teasers: view.teasers.map { Golden.Teasers(game: $0.game, day: $0.day, week: $0.week) },
            mine: view.mine, topic: view.topic,
            tiers: view.tiers.map(\.rawValue), q: view.q,
            difficulties: view.difficulties.map(\.rawValue), scores: view.scores.map(\.rawValue),
            tags: view.tags.map(\.rawValue), starred: view.starred, concept: view.concept,
            sort: view.sort.rawValue, set: view.set,
            drillSet: view.drillSet.map { set in
                let parts = set.param.components(separatedBy: ":")
                return Golden.DrillSetShape(
                    kind: set.kind, topic: set.topic,
                    lesson: parts.count > 2 ? parts[2] : nil)
            },
            from: view.from, outside: view.outside == true
        )
    }

    @Test func pathsMatchTheWeb() throws {
        let golden = Self.golden
        // The owner's command center is the web's only; the app has no such page.
        #expect(Dictionary(uniqueKeysWithValues: Routes.WebPage.allCases.map { ($0.rawValue, $0.path) })
            == golden.PAGE_PATH.filter { $0.key != "command-center" })
        #expect(Routes.TEST_PATH == golden.TEST_PATH)
        #expect(Routes.PLAN_PATH == golden.PLAN_PATH)
        for c in golden.pages {
            #expect(Routes.pageOf(c.path).rawValue == c.page, "\(c.path)")
        }
        for c in golden.subpaths {
            let page = try #require(Routes.WebPage(rawValue: c.page))
            #expect(Routes.subpath(c.path, page) == c.sub, "\(c.path)")
        }
    }

    @Test func topicSlugsMatchTheWeb() async throws {
        for c in Self.golden.slugs {
            #expect(Routes.topicFromSlug(c.slug) == c.topic, "\(c.slug ?? "nil")")
        }
        for c in Self.golden.topics {
            #expect(Routes.topicSlug(c.topic) == c.slug, "\(c.topic)")
        }
        // Every bundled topic has a slug.
        let catalog = try await ContentStore.shared.content()
        #expect(catalog.chapters.allSatisfy { Routes.topicSlug($0.name) != nil })
    }

    /// Legacy tiers, multi-value links, defaults and the list kinds read as the web reads them,
    /// and write back the web's URL; `?page=` is ignored.
    @Test(arguments: RoutesTests.golden.views.indices)
    func questionViewMatchesTheWeb(index: Int) {
        let c = Self.golden.views[index]
        let view = Routes.readQuestionView(DeepLinks.Location("/questions?" + c.query))
        #expect(Self.shape(view) == c.view, "\(c.query)")
        #expect(Routes.questionsUrl(view) == c.url, "\(c.query)")
        #expect(Routes.questionsUrl(view, number: "ACC-12") == c.question, "\(c.query)")
        #expect(Routes.questionsUrl(view, number: "ACC-12", drill: true) == c.drill, "\(c.query)")
        // What the app writes reads back to the same address.
        #expect(Routes.questionsUrl(Routes.readQuestionView(DeepLinks.Location(c.url))) == c.url, "\(c.query)")
    }

    /// Older links name number ranges; each reads as the band holding most of it.
    @Test func legacyScoreRangesReadAsBands() {
        let read = { (score: String) in Routes.readQuestionView(DeepLinks.Location("/questions?score=" + score)).scores }
        #expect(read("0-4") == [.shaky])
        #expect(read("5-7") == [.shaky])
        #expect(read("8-10") == [.almost])
        #expect(read("nailed") == [.nailed])
        #expect(read("none") == [QuestionMeta.ScoreBand.none])
        #expect(read("9-9").isEmpty)
    }

    @Test func setsUrlMatchesTheWeb() {
        for c in Self.golden.sets {
            #expect(Routes.setsUrl(c.set, number: c.number) == c.url, "\(c.set)")
        }
        // An empty number is no question, as the web tests it for truth.
        #expect(Routes.setsUrl("", number: "") == "/questions?list=sets")
        #expect(Routes.questionsUrl(QuestionView(), number: "", drill: true) == "/questions")
    }

    // MARK: Links onto destinations

    static func target(_ href: String) async throws -> Routes.Target {
        Routes.target(of: DeepLinks.Location(href), in: try await ContentStore.shared.content())
    }

    @Test func progressLinks() async throws {
        #expect(try await Self.target("/") == Routes.Target(page: .progress))
        #expect(try await Self.target("/nope") == Routes.Target(page: .progress))
        #expect(try await Self.target("/report-card") == Routes.Target(page: .progress))
        #expect(try await Self.target("/focus-areas") == Routes.Target(page: .progress))
        #expect(try await Self.target("/progress?plan") == Routes.Target(page: .progress, plan: true))
        #expect(try await Self.target("/progress/test") == Routes.Target(page: .progress, path: [.placementTest()]))
        #expect(try await Self.target("/progress/test?plan") == Routes.Target(page: .progress, path: [.placementTest()]))
        // PlacementTest.tsx's `params.has('new')`: StudyPlan's Retake the test, the results' Start again.
        #expect(try await Self.target("/progress/test?new") == Routes.Target(page: .progress, path: [.placementTest(new: true)]))
        #expect(try await Self.target("/resume-builder") == Routes.Target(page: .resume))
        #expect(try await Self.target("/networking") == Routes.Target(page: .networking))
        #expect(try await Self.target("/applications") == Routes.Target(page: .applications, applicationsView: .init()))
        #expect(try await Self.target("/books") == Routes.Target(page: .books))
    }

    @Test func questionLinks() async throws {
        // A bare /questions (and the old Practice tools page) is All questions.
        #expect(try await Self.target("/questions") == Routes.Target(page: .questions, questionView: QuestionView()))
        #expect(try await Self.target("/practice-tools?tab=x") == Routes.Target(page: .questions, questionView: QuestionView()))
        #expect(QuestionBank.tab(of: QuestionView()) == .all)

        // An old Drills link is All questions too, and keeps its topic.
        var drills = QuestionView()
        drills.topic = "Valuation"
        #expect(try await Self.target("/questions?list=drills&topic=valuation") == Routes.Target(page: .questions, questionView: drills))
        #expect(try await Self.target("/questions?list=drills") == Routes.Target(page: .questions, questionView: QuestionView()))
        #expect(QuestionBank.tab(of: drills) == .all)

        var all = QuestionView()
        all.topic = "Accounting"
        #expect(try await Self.target("/questions?topic=accounting") == Routes.Target(page: .questions, questionView: all))
        #expect(QuestionBank.tab(of: all) == .all)

        // A question opens over the list it steps through, looked up in any case.
        #expect(try await Self.target("/questions/acc-12?topic=accounting&drill=1") == Routes.Target(
            page: .questions, path: [.question(number: "ACC-12", list: all, drill: true)], questionView: all))

        // The old Your list link is All questions on Always and Often asked; must-know and
        // essential are those tiers' old names.
        var legacy = QuestionView()
        legacy.tiers = [.always, .usually]
        #expect(try await Self.target("/questions?list=yours&page=4") == Routes.Target(page: .questions, questionView: legacy))
        legacy.tiers = [.always]
        #expect(try await Self.target("/questions?list=yours&tier=must-know") == Routes.Target(page: .questions, questionView: legacy))
        #expect(QuestionBank.tab(of: legacy) == .all)

        // Paper LBO is the bank's tab in place, and its list's link is the web's own page.
        let lbo = QuestionView(paperLbo: true)
        #expect(try await Self.target("/paper-lbo") == Routes.Target(page: .questions, questionView: lbo))
        #expect(Routes.questionsUrl(lbo) == "/paper-lbo")

        // A set is its own screen over the Sets tab, and a question in it opens over that screen.
        let sets = StudySets.setView("")
        #expect(try await Self.target("/questions?list=sets") == Routes.Target(page: .questions, questionView: sets))
        #expect(try await Self.target("/questions?list=set&set=s-1") == Routes.Target(
            page: .questions, path: [.studySet(id: "s-1")], questionView: sets))
        #expect(try await Self.target("/questions/acc-1?list=set&set=s-1") == Routes.Target(
            page: .questions, path: [.studySet(id: "s-1"), .question(number: "ACC-1", list: StudySets.setView("s-1"))],
            questionView: sets))
    }

    /// Brain Teasers is a tab; where it is (game, day, week) is in the address, and an unknown game
    /// reads as the week.
    @Test func teasersLinks() async throws {
        var week = QuestionView()
        week.teasers = TeasersView()
        #expect(try await Self.target("/questions?list=teasers") == Routes.Target(page: .questions, questionView: week))
        #expect(QuestionBank.tab(of: week) == .teasers)

        var day = QuestionView()
        day.teasers = TeasersView(game: "order-up", day: "2026-10-16", week: "2026-10-12")
        let url = "/questions?list=teasers&game=order-up&day=2026-10-16&week=2026-10-12"
        #expect(try await Self.target(url) == Routes.Target(page: .questions, questionView: day))
        #expect(Routes.questionsUrl(day) == url)
        #expect(try await Self.target("/questions?list=teasers&game=bogus").questionView?.teasers == TeasersView())
        // The Drill this question link: the question under an empty view, its drill started.
        #expect(TeasersTab<EmptyView>.drillUrl("ACC-5") == "/questions/ACC-5?drill=1")
    }

    /// A sealed drill link (what Home builds with `DrillLink.url`) opens the question over the list,
    /// leaving the list as it is; `from` must be an app path.
    @Test func sealedDrillLinks() async throws {
        let link = DrillLink(set: .core(topic: "Accounting"), number: "ACC-5", from: "/home/path")
        #expect(link.url == "/questions/ACC-5?set=core%3Aaccounting&from=%2Fhome%2Fpath&drill=1")
        let target = try await Self.target(link.url)
        var view = QuestionView()
        view.topic = "Accounting"
        view.drillSet = .core(topic: "Accounting")
        view.from = "/home/path"
        #expect(target == Routes.Target(
            page: .questions, path: [.question(number: "ACC-5", list: view, drill: true)], questionView: nil))
        // It reads back to the address that opened it.
        #expect(Routes.questionsUrl(view, number: "ACC-5", drill: true) == link.url)

        // Every kind round-trips through the address.
        let sets: [DrillSet] = [
            .core(topic: "Accounting"), .depth(topic: "M&A"),
            .lesson(topic: "LBO / Sponsors", lesson: "lbo-1"),
            .starred, .story, .stories,
        ]
        for set in sets {
            #expect(DrillSet.parse(set.param) == set, "\(set.param)")
            let url = DrillOrder.drillSetUrl(set, "ACC-5", from: DrillOrder.QUESTIONS_URL)
            let read = Routes.readQuestionView(DeepLinks.Location(url))
            #expect(read.drillSet == set, "\(url)")
            #expect(read.from == DrillOrder.QUESTIONS_URL, "\(url)")
            #expect(Routes.questionsUrl(read, number: "ACC-5", drill: true) == url, "\(url)")
        }
        for bad in ["story:accounting", "core", "core:accounting:lbo-1", "lesson:lbo", "extra:lbo", "redo:valuation", "extra:lbo:lbo-1", "bogus", ""] {
            #expect(DrillSet.parse(bad) == nil, "\(bad)")
        }
    }

    /// `from` is where Back and Finish go, so it can't be a way out of the app.
    @Test func fromIsAnAppPath() {
        let read = { (from: String) -> String? in
            Routes.readQuestionView(DeepLinks.Location("/questions/ACC-5?set=core:accounting&from=" + from)).from
        }
        #expect(read("%2Fhome") == "/home")
        #expect(read("%2Fquestions%3Flist%3Dmine") == "/questions?list=mine")
        #expect(read("%2F%2Fevil.test") == nil)
        #expect(read("%2F%5Cevil.test") == nil)
        #expect(read("%2F%09%2Fevil.test") == nil)
        #expect(read("%2Fa%0Ab") == nil)
        #expect(read("%2Fa%0D%0Ab") == nil)
        #expect(read("https%3A%2F%2Fevil.test") == nil)
        #expect(read("home") == nil)
        #expect(read("") == nil)
    }

    /// A place saved before the new fields decodes (a saved route must still restore), and the
    /// new fields survive a save.
    @MainActor @Test func savedRoutesStillDecode() throws {
        let old = #"""
        {"question":{"number":"ACC-1","list":{"yours":true,"mine":false,"topic":"Accounting","tiers":["always"],"q":"","difficulties":[],"scores":[],"tags":["weak"],"starred":false,"sort":"number"},"drill":false}}
        """#
        let route = try JSONDecoder().decode(Route.self, from: Data(old.utf8))
        guard case .question(let number, let list, let drill) = route else {
            Issue.record("not a question")
            return
        }
        #expect(number == "ACC-1" && !drill)
        #expect(list.topic == "Accounting" && list.tiers == [.always] && list.tags == [.weak])
        #expect(list.teasers == nil && list.outside == nil && list.drillSet == nil && list.from == nil)

        var sealed = QuestionView()
        sealed.topic = "Valuation"
        sealed.drillSet = .core(topic: "Valuation")
        sealed.from = "/questions"
        sealed.teasers = TeasersView(game: "group-it", day: "2026-10-16")
        sealed.outside = true
        let saved = Route.question(number: "VAL-2", list: sealed)
        #expect(try JSONDecoder().decode(Route.self, from: JSONEncoder().encode(saved)) == saved)
        // A saved place decodes whole, old or new.
        let router = Router()
        router.page = .questions
        router.paths[.questions] = [saved]
        router.questionView = sealed
        let place = try #require(DeepLinks.Place(DeepLinks.Place(router).data))
        #expect(place.paths[.questions] == [saved])
        #expect(place.questionView == sealed)
    }

    @Test func coachLinks() async throws {
        #expect(try await Self.target("/coach") == Routes.Target(page: .coach))
        #expect(try await Self.target("/ask") == Routes.Target(page: .coach, path: [.chat]))
        #expect(try await Self.target("/sessions/acc-fsa-1?from=ACC-1&c=saved&m=3&focus=margins") == Routes.Target(
            page: .coach,
            path: [.studySession(lesson: "acc-fsa-1", from: "ACC-1", conversation: "saved", focus: "margins", at: 3)]))
        #expect(try await Self.target("/sessions/acc-fsa-1?m=x") == Routes.Target(
            page: .coach, path: [.studySession(lesson: "acc-fsa-1")]))
        // An unknown session shows the library; an older show= link is its status.
        #expect(try await Self.target("/sessions/nope?topic=valuation&show=in-progress&q=dcf") == Routes.Target(
            page: .coach, path: [.studyLibrary(topic: "Valuation", status: "in-progress", q: "dcf")]))
        #expect(try await Self.target("/sessions?topic=all&status=bogus") == Routes.Target(
            page: .coach, path: [.studyLibrary(topic: nil, status: nil, q: "")]))
    }

    @Test func mockLinks() async throws {
        #expect(try await Self.target("/mock-interviews") == Routes.Target(page: .coach, path: [.mockHome]))
        #expect(try await Self.target("/mock-interviews?source=bogus") == Routes.Target(page: .coach, path: [.mockHome]))
        #expect(try await Self.target("/mock-interviews?source=needs-work") == Routes.Target(page: .coach, path: [.mockSetup(start: "needs-work")]))
        #expect(try await Self.target("/mock-interviews/new") == Routes.Target(page: .coach, path: [.mockSetup(start: nil)]))
        #expect(try await Self.target("/mock-interviews/new?start=s-1") == Routes.Target(page: .coach, path: [.mockSetup(start: "s-1")]))
        #expect(try await Self.target("/mock-interviews/new?name=Your+Story&q=BEH-1,BEH-2,MY-1") == Routes.Target(
            page: .coach, path: [.mockSetup(list: .init(name: "Your Story", numbers: ["BEH-1", "BEH-2"]))]))
        #expect(try await Self.target("/mock-interviews/m-1") == Routes.Target(page: .coach, path: [.mock(id: "m-1")]))
    }

    /// A link replaces its destination's stack and leaves the others, and the list only changes
    /// when the link names one.
    @MainActor @Test func openLinkMovesTheRouter() async throws {
        let catalog = try await ContentStore.shared.content()
        let router = Router()
        router.paths[.coach] = [.mockHome]
        router.paths[.questions] = [.question(number: "ACC-2", list: QuestionView())]
        router.questionView.q = "ebitda"

        let landed = router.openLink(DeepLinks.Location("/questions/ACC-1?list=yours"), in: catalog)
        var yours = QuestionView()
        yours.tiers = [.always, .usually]
        #expect(landed.questionView == yours)
        #expect(router.page == .questions)
        #expect(router.paths[.questions] == [.question(number: "ACC-1", list: yours)])
        #expect(router.questionView == yours)
        #expect(router.paths[.coach] == [.mockHome])

        // A sealed drill link opens the question and leaves the list behind it as it is.
        let link = DrillLink(set: .depth(topic: "M&A"), number: "MA-3", from: DrillOrder.QUESTIONS_URL)
        router.openLink(DeepLinks.Location(link.url), in: catalog)
        guard case .question(let number, let list, true)? = router.paths[.questions]?.last else {
            Issue.record("no sealed drill: \(String(describing: router.paths[.questions]))")
            return
        }
        #expect(number == "MA-3" && list.drillSet == .depth(topic: "M&A") && list.from == DrillOrder.QUESTIONS_URL)
        #expect(router.questionView == yours)
        // Back to where it began is a link too.
        router.paths[.questions] = []
        router.openLink(DeepLinks.Location(DrillOrder.QUESTIONS_URL), in: catalog)
        #expect(router.paths[.questions] == [])
        #expect(QuestionBank.tab(of: router.questionView) == .all)

        router.openLink(DeepLinks.Location("/paper-lbo"), in: catalog)
        #expect(router.paths[.questions] == [])
        #expect(router.questionView == QuestionView(paperLbo: true))

        #expect(router.openLink(DeepLinks.Location("/progress?plan"), in: catalog).plan)
        #expect(router.page == .progress)
        #expect(router.paths[.progress]?.isEmpty == true)
        #expect(router.showsPlan)
        // Any other address closes the plan, as leaving /progress?plan does on the web.
        router.openLink(DeepLinks.Location("/progress"), in: catalog)
        #expect(!router.showsPlan)
        router.openLink(DeepLinks.Location("/progress?plan"), in: catalog)
        router.openLink(DeepLinks.Location("/books"), in: catalog)
        #expect(!router.showsPlan)
        #expect(router.page == .books)
    }
}
