import Foundation
import Testing
@testable import WSPPrep

/// src/lib/lastPlace.ts has no test of its own (App.test.tsx covers one path), so `goToPage` is
/// pinned to the web code's own outputs (Apple/scripts/goldens/last-place.json, written by
/// last-place.goldens.ts): each scenario opens addresses and clicks sidebar items, and after each
/// click the window must show the screen the web's landing address names.
@MainActor struct LastPlaceTests {
    struct Step: Decodable {
        let open: String?
        let click: String?
        let landed: String?
    }

    static func golden() throws -> [[Step]] {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/last-place.json").standardized
        return try JSONDecoder().decode([[Step]].self, from: Data(contentsOf: url))
    }

    @Test func sidebarClicksLandWhereTheWebDoes() async throws {
        let catalog = try await ContentStore.shared.content()
        let scenarios = try Self.golden()
        #expect(scenarios.count == 8)
        for (n, steps) in scenarios.enumerated() {
            let router = Router()
            for step in steps {
                if let open = step.open {
                    router.openLink(DeepLinks.Location(open), in: catalog)
                    continue
                }
                let raw = try #require(step.click)
                let page = try #require(Page(rawValue: raw))
                let landed = try #require(step.landed)
                router.goToPage(page)
                let target = Routes.target(of: DeepLinks.Location(landed), in: catalog)
                #expect(router.page == target.page, "scenario \(n), click \(raw)")
                #expect(router.paths[target.page, default: []] == target.path, "scenario \(n), click \(raw) → \(landed)")
                if let view = target.questionView {
                    #expect(router.questionView == view, "scenario \(n), click \(raw) → \(landed)")
                }
            }
        }
    }

    /// The drill is dropped from every screen of the stack coming back, and the other destinations'
    /// stacks are left alone.
    @Test func comingBackClosesTheDrillOnly() {
        let router = Router()
        let list = QuestionView(topic: "Accounting")
        router.open(.question(number: "ACC-1", list: list))
        router.open(.question(number: "ACC-2", list: list, drill: true))
        router.open(.chat(thread: nil))
        router.goToPage(.progress)
        router.goToPage(.questions)
        #expect(router.page == .questions)
        #expect(router.paths[.questions] == [.question(number: "ACC-1", list: list), .question(number: "ACC-2", list: list)])
        #expect(router.paths[.coach] == [.chat(thread: nil)])
    }

    /// A question page that moved on with Next while its drill ran reopens on the question it
    /// showed, with the drill closed.
    @Test func comingBackKeepsTheQuestionMovedTo() {
        let router = Router()
        let pushed = Route.question(number: "ACC-1", list: QuestionView(), drill: true)
        router.open(pushed)
        router.replaceInPlace(pushed, with: .question(number: "ACC-2", list: QuestionView(), drill: true))
        router.goToPage(.progress)
        router.goToPage(.questions)
        #expect(router.paths[.questions] == [.question(number: "ACC-2", list: QuestionView())])
    }

    /// Only going to a destination's top level scrolls it up, and only in that window.
    @Test func onlyTheTopLevelScrollsToTheTop() {
        let router = Router()
        let other = Router()
        // Counts are shared by every window, so compare with what was there before.
        let count = { (page: Page, router: Router) in ScrollToTop.shared.count(page, in: router) }
        let questions = count(.questions, router), coach = count(.coach, router)
        let otherQuestions = count(.questions, other), otherCoach = count(.coach, other)
        router.goToPage(.questions)
        #expect(count(.questions, router) == questions)
        router.goToPage(.questions)
        #expect(count(.questions, router) == questions + 1)
        router.goToPage(.coach)
        router.goToPage(.coach)
        #expect(count(.coach, router) == coach + 2)
        #expect(count(.questions, other) == otherQuestions)
        #expect(count(.coach, other) == otherCoach)
    }
}
