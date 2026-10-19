import Foundation
import Testing
@testable import WSPPrep

/// src/lib/routes.ts has no web test, so the address reading and writing are pinned to the web
/// code's own outputs (Apple/scripts/goldens/routes.json, written by routes.goldens.ts). The
/// mapping of links onto destinations is native (App.tsx and each page read their address), so
/// it is checked against what those pages show.
struct RoutesTests {
    struct Golden: Decodable, Sendable {
        struct View: Decodable, Equatable {
            let yours: Bool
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
            yours: view.yours, mine: view.mine, topic: view.topic,
            tiers: view.tiers.map(\.rawValue), q: view.q,
            difficulties: view.difficulties.map(\.rawValue), scores: view.scores.map(\.rawValue),
            tags: view.tags.map(\.rawValue), starred: view.starred, concept: view.concept,
            sort: view.sort.rawValue, set: view.set
        )
    }

    @Test func pathsMatchTheWeb() throws {
        let golden = Self.golden
        #expect(Dictionary(uniqueKeysWithValues: Routes.WebPage.allCases.map { ($0.rawValue, $0.path) }) == golden.PAGE_PATH)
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
        #expect(try await Self.target("/books") == Routes.Target(page: .books))
    }

    @Test func questionLinks() async throws {
        // A bare /questions (and the old Practice tools page) opens on your list.
        #expect(try await Self.target("/questions") == Routes.Target(page: .questions, questionView: QuestionView()))
        #expect(try await Self.target("/practice-tools?tab=x") == Routes.Target(page: .questions, questionView: QuestionView()))

        var all = QuestionView()
        all.yours = false
        all.topic = "Accounting"
        #expect(try await Self.target("/questions?topic=accounting") == Routes.Target(page: .questions, questionView: all))

        // A question opens over the list it steps through, looked up in any case.
        #expect(try await Self.target("/questions/acc-12?topic=accounting&drill=1") == Routes.Target(
            page: .questions, path: [.question(number: "ACC-12", list: all, drill: true)], questionView: all))

        var legacy = QuestionView()
        legacy.tiers = [.always]
        #expect(try await Self.target("/questions?list=yours&tier=must-know&page=4") == Routes.Target(page: .questions, questionView: legacy))

        // Paper LBO is the bank's tab in place, and its list's link is the web's own page.
        let lbo = QuestionView(yours: false, paperLbo: true)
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
        let yours = QuestionView()
        #expect(landed.questionView == yours)
        #expect(router.page == .questions)
        #expect(router.paths[.questions] == [.question(number: "ACC-1", list: yours)])
        #expect(router.questionView == yours)
        #expect(router.paths[.coach] == [.mockHome])

        router.openLink(DeepLinks.Location("/paper-lbo"), in: catalog)
        #expect(router.paths[.questions] == [])
        #expect(router.questionView == QuestionView(yours: false, paperLbo: true))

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
