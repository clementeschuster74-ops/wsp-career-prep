import Foundation
import SwiftUI
import Testing
@testable import WSPPrep

/// The Drills tab (src/components/questions/Drills.tsx) pinned to the web page's own rendering
/// (Apple/scripts/goldens/drills.json, written by drills.goldens.tsx): for a few progress states and
/// roles, each category's name, the words on its Core and Depth lines, the button on each (its
/// accessibility name, its text and whether it is the primary one), Redo Shaky, how many primary
/// buttons the page has, and an opened category's topics.
struct DrillsTests {
    struct Golden: Decodable {
        struct Button: Decodable {
            let label: String
            let text: String
            let primary: Bool
        }
        struct Topic: Decodable {
            let title: String
            let concepts: String?
            let study: Button
            let more: String
        }
        struct Category: Decodable {
            let heading: String
            let title: String?
            let lines: [String]
            let sets: [Button?]
            let redo: Button?
            let open: Bool
            let topics: [Topic]?
            let fold: String?
        }
        struct Case: Decodable {
            let name: String
            let url: String
            let role: String
            let progress: Progress.Raw
            let categories: [Category]
            let primaries: Int
        }
        let cases: [Case]
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/drills.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    @Test func drillsMatchTheWebPage() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(golden.cases.contains { $0.primaries == 0 } && golden.cases.contains { $0.primaries == 1 })
        for c in golden.cases {
            let p = Progress.read(c.progress, topics: Set(catalog.chapters.map(\.name)))
            let view = try #require(Routes.target(of: DeepLinks.Location(c.url), in: catalog).questionView, Comment(rawValue: c.name))
            #expect(QuestionBank.tab(of: view) == .drills, "\(c.name): tab")
            let here = DrillsPage.here(view)
            let categories = DrillsPage.categories(c.role, p.drills, from: here, in: catalog)
            #expect(categories.map(\.short) == c.categories.map(\.heading), "\(c.name): categories")
            // One primary button on the page at most: the next step of the first category with one.
            let primaries = categories.reduce(0) { n, k in
                n + k.sets.filter(\.primary).count + (k.redoPrimary && k.redo > 0 ? 1 : 0)
            }
            #expect(primaries == c.primaries, "\(c.name): primary buttons")

            for (category, web) in zip(categories, c.categories) {
                let at = "\(c.name): \(web.heading)"
                let lines = category.sets.map { s in
                    s.total == 0 ? "\(s.word) None for \(c.role)"
                        : "\(s.word) \(s.progress)" + (s.shaky > 0 ? " · \(s.shaky) Shaky" : "")
                }
                #expect(lines == web.lines, "\(at): lines")
                for (set, button) in zip(category.sets, web.sets) {
                    #expect((set.link != nil) == (button != nil), "\(at): \(set.name) button")
                    if let button {
                        #expect(set.buttonLabel == button.label, "\(at): label")
                        #expect(set.verb == button.text, "\(at): verb")
                        #expect(set.primary == button.primary, "\(at): primary")
                    }
                }
                #expect((category.redo > 0) == (web.redo != nil), "\(at): redo")
                if let redo = web.redo {
                    #expect(category.redoLabel == redo.label, "\(at): redo label")
                    #expect(category.redoPrimary == redo.primary, "\(at): redo primary")
                }

                // An opened category's topics, most asked first, and the fold of the rarely asked.
                #expect((DrillsPage.opened(view) == category.topic) == web.open, "\(at): open")
                guard web.open, let topics = web.topics else { continue }
                let rows = DrillsPage.topicRows(c.role, category.topic, p.drills, p.sessions, from: here, in: catalog)
                #expect(rows.main.map(\.lesson.title) == topics.map(\.title), "\(at): topics")
                for (row, topic) in zip(rows.main, topics) {
                    #expect(row.buttonLabel == topic.study.label, "\(at): study")
                    #expect(row.verb == topic.study.text, "\(at): study verb")
                    #expect((row.total > 0 ? "Concepts Understood\(row.understood) of \(row.total)" : nil) == topic.concepts, "\(at): concepts")
                }
                let fold = rows.rare.isEmpty ? nil : "Less common for \(c.role) (\(rows.rare.count))"
                #expect(fold == web.fold, "\(at): fold")
            }
        }
    }

    /// A set's button opens its drill where it picks up, returning to the Drills tab as it is.
    @Test func aSetOpensItsSealedDrill() async throws {
        let catalog = try await ContentStore.shared.content()
        let role = Curriculum.ROLES[0]
        let drills: [String: Progress.DrillRecord] = [:]
        let here = DrillsPage.here(QuestionView())
        #expect(here == "/questions?list=drills")
        let core = try #require(DrillsPage.categories(role, drills, from: here, in: catalog).first?.sets.first)
        let first = DrillOrder.setQuestions(role, "Accounting", .always, in: catalog)[0]
        #expect(core.link == DrillLink(set: .core(topic: "Accounting"), number: first.number, from: here))
        #expect(core.link?.url == DrillOrder.drillSetUrl(.core(topic: "Accounting"), first.number, from: here))
        // Study by topic opens a category, kept in the view so a drill returns to it open.
        var opened = DrillsPage.toggled(QuestionView(), "Valuation")
        #expect(Routes.questionsUrl(opened) == "/questions?list=drills&topic=valuation")
        #expect(DrillsPage.here(opened) == "/questions?list=drills&topic=valuation")
        opened = DrillsPage.toggled(opened, "Valuation")
        #expect(Routes.questionsUrl(opened) == "/questions?list=drills")
        opened = DrillsPage.toggled(DrillsPage.toggled(QuestionView(), "Valuation"), "Accounting")
        #expect(DrillsPage.opened(opened) == "Accounting")
    }
}
