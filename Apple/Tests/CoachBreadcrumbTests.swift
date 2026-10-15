import Testing
@testable import WSPPrep

/// The system Back that reaches the AI Coach start screen remembers the place, as the web's Back
/// (`openStart`) does; other ways off the stack don't (Breadcrumb.swift).
@MainActor struct CoachBreadcrumbTests {
    @Test func onlyABackPopFromDirectlyAboveTheStartRemembers() {
        // Back from depth 1 to the start screen.
        #expect(CoachBreadcrumbRules.backReachedStart(depth: 1, nowDepth: 0, popsThen: 3, popsNow: 4))
        // Back from deeper lands on a screen below, not the start.
        #expect(!CoachBreadcrumbRules.backReachedStart(depth: 2, nowDepth: 1, popsThen: 3, popsNow: 4))
        // The stack emptied without a Back (the AI Coach tab, a link).
        #expect(!CoachBreadcrumbRules.backReachedStart(depth: 1, nowDepth: 0, popsThen: 3, popsNow: 3))
        // The screen was unbuilt with its path kept (the Mac's hidden destination).
        #expect(!CoachBreadcrumbRules.backReachedStart(depth: 1, nowDepth: 1, popsThen: 3, popsNow: 3))
    }
}
