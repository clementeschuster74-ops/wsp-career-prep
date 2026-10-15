import Testing
@testable import WSPPrep

/// src/components/mock/MockInterviews.tsx (M-08, M-09): which screen each mock route shows, when it
/// is active, and the setup's one-time hand-over. The rest of MockInterviews.test.tsx drives
/// MockHome and MockCoordinator; those cases are ported with their files.
@MainActor struct MockInterviewsTests {
    @Test func routesPickTheirScreen() {
        #expect(MockInterviewsView.screen(for: .mockSetup()) == .setup(start: nil))
        #expect(MockInterviewsView.screen(for: .mockSetup(start: "technical-screen")) == .setup(start: "technical-screen"))
        // An old ?source= link arrives as a setup on that list (Routes.target).
        #expect(MockInterviewsView.screen(for: .mockSetup(start: "needs-work")) == .setup(start: "needs-work"))
        #expect(MockInterviewsView.screen(for: .mock(id: "m1")) == .interview(id: "m1"))
        #expect(MockInterviewsView.screen(for: .mockHome) == nil)
    }

    /// Kept while elsewhere: inactive under Chat or on another destination, active again on return.
    @Test func activeOnlyAsTheShowingScreen() {
        let router = Router()
        let setup = Route.mockSetup()
        router.open(setup)
        #expect(MockInterviewsView.isCurrent(setup, page: router.page, paths: router.paths))
        router.open(.chat(thread: nil))
        #expect(!MockInterviewsView.isCurrent(setup, page: router.page, paths: router.paths))
        router.paths[.coach]?.removeLast()
        router.select(.questions)
        #expect(!MockInterviewsView.isCurrent(setup, page: router.page, paths: router.paths))
        router.select(.coach)
        #expect(MockInterviewsView.isCurrent(setup, page: router.page, paths: router.paths))
    }

    /// The first message and voice request come on once (the web clears voice from the entry).
    @Test func handOverIsTakenOnce() {
        let router = Router()
        CoachMode.openMockSetup(message: "a quick LBO round", voice: true, router: router)
        let route = Route.mockSetup()
        #expect(router.takeState(CoachMode.MockEntry.self, for: route) == CoachMode.MockEntry(message: "a quick LBO round", voice: true))
        #expect(router.takeState(CoachMode.MockEntry.self, for: route) == nil)
    }
}
