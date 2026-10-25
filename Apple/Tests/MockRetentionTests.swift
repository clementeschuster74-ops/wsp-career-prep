import Testing
@testable import WSPPrep

/// The window's kept mock models (MockRetention), against src/components/mock/ModeRetention.test.tsx
/// at the model level: an unfinished setup comes back under the same key, a pending scoring reply
/// lands once on the one model, and a different key or interview gets a fresh model.
@MainActor
struct MockRetentionTests {
    static let ib = "Investment Banking"

    static func setupModel(_ store: ProgressStore, _ catalog: Catalog, start: String? = nil) -> MockCoordinatorModel {
        MockCoordinatorModel(
            start: start, appRole: ib, progress: store, catalog: catalog,
            coordinator: { _ in nil }, onStart: { _ in })
    }

    /// "an unfinished mock setup is kept while elsewhere, and comes back when setup reopens"
    @Test func anUnfinishedSetupComesBackUnderTheSameKey() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let retention = MockRetention()
        let key = MockRetention.SetupKey(start: nil, message: nil)
        let first = retention.setup(for: key) { Self.setupModel(store, catalog) }
        let technical = try #require(first.cardOptions.first { $0.label == "Technical-heavy" })
        first.pick(technical)
        first.draft = "Keep this while checking progress"
        // Away (Progress, then the AI Coach tab), then openMockSetup().
        first.active = false
        let again = retention.setup(for: key) { Self.setupModel(store, catalog) }
        #expect(again === first)
        #expect(again.draft == "Keep this while checking progress")
        #expect(again.cardTitle == "How challenging should I make it?")

        // A new suggestion or first message is a new setup, and replaces the kept one.
        let suggested = retention.setup(for: .init(start: nil, message: "a quick LBO round")) { Self.setupModel(store, catalog) }
        #expect(suggested !== first)
        let kept = retention.setup(for: key) { Self.setupModel(store, catalog) }
        #expect(kept !== first)

        // Showing an interview (Start, or Jump back in) drops the setup.
        retention.show(runner: "m1")
        let afterInterview = retention.setup(for: key) { Self.setupModel(store, catalog) }
        #expect(afterInterview !== kept)
    }

    /// "pending scoring stays single": Back while the interviewer is thinking, reopen, answer again.
    @Test func aPendingScoringReplyFinishesOnceOnTheOneModel() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let gate = InterviewRunnerTests.Gate()
        let log = InterviewRunnerTests.Log()
        let ai = InterviewRunnerModel.AI(
            answer: { _, _, _, _, _, _, _, _, _ in await log.record("answer"); await gate.wait(); return nil },
            followUp: { _, _, _, _, _, _ in await gate.wait(); return nil },
            summary: { _, _, _, _ in nil }
        )
        let m = Mock.startMock(
            InterviewRunnerTests.setup { $0.mix = .technical; $0.length = .quick }, Self.ib, Mock.Lists(), in: catalog)
        store.saveMock(m)
        let retention = MockRetention()
        let make = { InterviewRunnerModel(id: m.id, progress: store, catalog: catalog, ai: ai) }

        retention.show(runner: m.id)
        let first = retention.runner(for: m.id, make: make)
        let work = try #require(first.send("Submitted once"))
        var spins = 0
        while !gate.waiting, spins < 10_000 {
            await Task.yield()
            spins += 1
        }
        #expect(gate.waiting)

        // Back (or the AI Coach tab) and a new setup, then Jump back in.
        first.active = false
        _ = retention.setup(for: .init(start: nil, message: nil)) { Self.setupModel(store, catalog) }
        retention.show(runner: m.id)
        let again = retention.runner(for: m.id, make: make)
        #expect(again === first)
        again.active = true
        // Still working: the composer stays disabled and a second answer can't run beside it.
        #expect(again.busy)
        #expect(again.send("Answered again") == nil)

        gate.open()
        await work.value
        let saved = try #require(store.mockById(m.id))
        #expect(saved.rounds[0].answers.count == 1)
        #expect(saved.rounds[0].turns.filter { $0.from == .student }.map(\.text) == ["Submitted once"])
        #expect(saved.current != nil)
        #expect(store.state.drills.count == 1)
        #expect(log.kinds == ["answer"])
        #expect(!again.busy)

        // A different interview replaces it once nothing is on its way; a finished one is dropped.
        retention.show(runner: "other")
        let fresh = retention.runner(for: m.id, make: make)
        #expect(fresh !== first)
        retention.finished(m.id)
        let afterResults = retention.runner(for: m.id, make: make)
        #expect(afterResults !== fresh)
    }
}
