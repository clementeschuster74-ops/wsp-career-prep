import Foundation
import Testing
@testable import WSPPrep

/// The question page (src/components/questions/QuestionDetail.tsx and the walk QuestionBank.tsx
/// hands it). The walk is pinned to the web's own code: Apple/scripts/goldens/question-walk.json,
/// written by question-walk.goldens.tsx from QuestionBank's props to QuestionDetail and the
/// addresses its ways out navigate to. The rest ports QuestionDetail.test.tsx's logic: marks one at
/// most, "1 of 2" with Back disabled and Next to the next question, the … menu's order, a note
/// saved then shown, the docked Coach's width rules, and the page's one drill model and its end.
@MainActor
struct QuestionDetailTests {
    struct Golden: Decodable {
        struct Filter: Decodable {
            let key: String
            let label: String
            let removable: Bool
        }

        struct Urls: Decodable {
            let go: String?
            let back: String
            let topic: String
            let `switch`: String?
            let showAll: String?
            let remove: [String?]
        }

        struct Case: Decodable {
            let name: String
            let url: String
            let role: String
            let depth: String
            let progress: WSPPrep.Progress.State
            let list: [String]
            let index: Int
            let scope: String
            let filters: [Filter]
            let controls: Bool
            let topic: String
            let showAll: Bool
            let chapterOf: [String]
            let listFor: [String: [String]]
            let urls: Urls
        }

        let chapters: [String]
        let cases: [Case]
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/question-walk.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    @Test func walksWhatTheWebWalks() async throws {
        let golden = try Self.golden()
        let catalog = try await ContentStore.shared.content()
        // Contents lists the topics in the web's CHAPTERS order.
        #expect(catalog.chapters.map(\.name) == golden.chapters)
        #expect(golden.cases.contains { $0.index < 0 } && golden.cases.contains { $0.index >= 0 })
        for c in golden.cases {
            let target = Routes.target(of: DeepLinks.Location(c.url), in: catalog)
            guard case .question(let number, let view, _)? = target.path.last else {
                Issue.record("\(c.name): \(c.url) opens no question")
                continue
            }
            let found = QuestionWalk(number: number, view: view, role: c.role, depth: c.depth, state: c.progress, catalog: catalog)
            let walk = try #require(found, "\(c.name)")
            #expect(walk.list.map(\.number) == c.list, "\(c.name)")
            #expect((walk.index ?? -1) == c.index, "\(c.name)")
            #expect(walk.scope == c.scope, "\(c.name)")
            #expect(walk.filters.map(\.key) == c.filters.map(\.key), "\(c.name)")
            #expect(walk.filters.map(\.label) == c.filters.map(\.label), "\(c.name)")
            #expect(c.filters.allSatisfy { $0.removable }, "\(c.name)")
            #expect(walk.controls == c.controls, "\(c.name)")
            #expect(walk.topic == c.topic, "\(c.name)")
            #expect(walk.showAll == c.showAll, "\(c.name)")
            #expect(walk.list.map(walk.chapterOf) == c.chapterOf, "\(c.name)")
            for (topic, numbers) in c.listFor {
                #expect(walk.listFor(topic).map(\.number) == numbers, "\(c.name): \(topic)")
            }

            // Each way out lands where the web's does.
            let open = walk.open.number
            if let go = c.urls.go, let index = walk.index {
                let next = walk.list[index + 1 < walk.list.count ? index + 1 : index]
                #expect(Routes.questionsUrl(walk.place(for: next), number: next.number) == go, "\(c.name): next")
            }
            #expect(Routes.questionsUrl(walk.backView) == c.urls.back, "\(c.name): back")
            #expect(Routes.questionsUrl(walk.topicView) == c.urls.topic, "\(c.name): topic")
            if let other = walk.listFor("Valuation").first {
                #expect(Routes.questionsUrl(walk.switchView("Valuation", other), number: other.number) == c.urls.`switch`, "\(c.name): switch")
            } else {
                #expect(c.urls.`switch` == nil, "\(c.name): switch")
            }
            #expect((walk.showAll ? Routes.questionsUrl(walk.showAllView, number: open) : nil) == c.urls.showAll, "\(c.name): show all")
            #expect(walk.filters.count == c.urls.remove.count, "\(c.name): removes")
            for (filter, url) in zip(walk.filters, c.urls.remove) {
                #expect(Routes.questionsUrl(walk.removing(filter.chip), number: open) == url, "\(c.name): remove \(filter.label)")
            }
        }
    }

    @Test func aStudyCardStepsThroughItsList() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let a = try #require(catalog.question(number: "ACC-5"))
        let b = try #require(catalog.question(number: "ACC-6"))
        let set = try store.saveSet(name: "Two", items: [a.id, b.id])
        var view = QuestionView(yours: false)
        view.set = set.id
        let found = QuestionWalk(number: "ACC-5", view: view, role: catalog.roles[0], depth: "focused", state: store.state, catalog: catalog)
        let walk = try #require(found)
        #expect(walk.position == "1 of 2")
        // Back is disabled at the start; Next goes to the second question.
        #expect(walk.neighbor(-1) == nil)
        #expect(walk.neighbor(1)?.number == "ACC-6")
        #expect(walk.scope == "Set: Two")
        #expect(walk.filters.isEmpty && !walk.controls && !walk.showAll)
        // The breadcrumb names the topic; it opens the topic with nothing narrowed.
        #expect(walk.chapterOf(a) == "Accounting")
        #expect(Routes.questionsUrl(walk.topicView) == "/questions?topic=accounting")
    }

    @Test func theStudentsMarksAreOneAtMost() throws {
        let store = ProgressStore(fileURL: nil)
        store.toggleTag("acc-x-1", .mastered)
        #expect(store.state.tags["acc-x-1"] == .mastered)
        store.toggleTag("acc-x-1", .weak)
        #expect(store.state.tags["acc-x-1"] == .weak)
        store.toggleTag("acc-x-1", .weak)
        #expect(store.state.tags["acc-x-1"] == nil)
    }

    /// The iPhone card's pull to star: only from the end, and only past 64 pt.
    @Test func aPullStarsOnlyFromTheEndAndPast64() {
        #expect(StarPull.atEnd(0))
        #expect(StarPull.atEnd(-0.5))
        #expect(!StarPull.atEnd(-40))
        #expect(!StarPull.stars(fromEnd: StarPull.atEnd(-300), released: 120))
        #expect(!StarPull.stars(fromEnd: true, released: 64))
        #expect(StarPull.stars(fromEnd: StarPull.atEnd(0), released: 65))
    }

    /// The iPhone deck's edge note: only a swipe released more than 32 pt past an end.
    @Test func aSwipePastAnEndNamesThatEnd() {
        #expect(DeckNote.edge(beforeFirst: 40, pastLast: -900) == .first)
        #expect(DeckNote.edge(beforeFirst: -900, pastLast: 40) == .last)
        #expect(DeckNote.edge(beforeFirst: 32, pastLast: -300) == nil)
        #expect(DeckNote.edge(beforeFirst: -120, pastLast: -180) == nil)
    }

    @Test func theMoreMenuOffersNoteSetThenReport() {
        #expect(QuestionMoreAction.actions(own: false).map { $0.label(hasNote: false) } == ["Leave a note", "Add to set…", "Report a problem"])
        #expect(QuestionMoreAction.actions(own: true).map { $0.label(hasNote: false) } == ["Leave a note", "Add to set…", "Edit question", "Delete question"])
    }

    @Test func aNoteIsSavedThenShownAndTheMenuOffersToEditIt() {
        let store = ProgressStore(fileURL: nil)
        store.setNote("acc-x-1", "Use EBITDA margin")
        #expect(store.noteOf("acc-x-1") == "Use EBITDA margin")
        let hasNote = !(store.noteOf("acc-x-1") ?? "").isEmpty
        #expect(QuestionMoreAction.actions(own: false).first?.label(hasNote: hasNote) == "Edit your note")
        // Saving it blank removes it.
        store.setNote("acc-x-1", "   ")
        #expect(store.noteOf("acc-x-1") == nil)
    }

    @Test func theDockedCoachResizesWithinItsLimits() {
        // From 340, ← widens it 16; End is 60% of the window; nothing below 340.
        #expect(CoachWidth.fit(340 + 16, window: 1024) == 356)
        #expect(CoachWidth.maxWidth(1024) == (1024 * 0.6).rounded())
        #expect(CoachWidth.fit(5000, window: 1024) == 614)
        #expect(CoachWidth.fit(100, window: 1024) == 340)
        // The default is 30% of the window between 340 and 440; a remembered width under 340 is ignored.
        #expect(CoachWidth.shown(saved: nil, window: 1440) == 432)
        #expect(CoachWidth.shown(saved: nil, window: 2000) == 440)
        #expect(CoachWidth.shown(saved: 300, window: 1000) == 340)
        #expect(CoachWidth.shown(saved: 900, window: 1000) == 600)
    }

    /// The page's one drill model: a new one for each question, ended when the drill closes, and
    /// kept through anything else, so moving between the dock and the cover keeps the conversation.
    @Test func theDrillKeepsItsModelUntilTheQuestionChangesOrItCloses() {
        #expect(DrillSlot.change(model: nil, open: true, question: "acc-1") == .make)
        #expect(DrillSlot.change(model: "acc-1", open: true, question: "acc-1") == .keep)
        #expect(DrillSlot.change(model: "acc-1", open: true, question: "acc-2") == .make)
        #expect(DrillSlot.change(model: "acc-1", open: false, question: "acc-1") == .end)
        #expect(DrillSlot.change(model: nil, open: false, question: "acc-1") == .keep)
    }

    /// The page's state going (the page left for good, not just under the drill's cover) ends its
    /// drill: the interviewer's voice stops.
    @Test func theDrillEndsWithThePageState() async throws {
        let (catalog, x) = try await DrillPanelTests.acc5()
        let h = DrillPanelTests.Harness(catalog: catalog)
        defer { h.clean() }
        var holder: DrillHolder? = DrillHolder()
        holder?.model = h.model(x, .chat)
        h.voice.speaking = true
        await Task.yield()
        #expect(h.voice.speaking)
        holder = nil
        for _ in 0..<1_000 where h.voice.speaking { await Task.yield() }
        #expect(!h.voice.speaking)
    }
}
