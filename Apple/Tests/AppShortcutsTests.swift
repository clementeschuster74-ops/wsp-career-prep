import Foundation
import Testing
@testable import WSPPrep

/// A Shortcut opens the app through an in-app address, as a link would.
@Suite(.serialized) @MainActor struct AppShortcutsTests {
    @Test func openQuestionOpensItsQuestion() async throws {
        let intent = OpenQuestionIntent()
        intent.number = " ACC-12\n"
        _ = try await intent.perform()
        #expect(QuickActions.shared.take() == SpotlightIndex.link(for: "ACC-12"))
    }

    @Test func startMockInterviewOpensTheSetup() async throws {
        _ = try await StartMockInterviewIntent().perform()
        #expect(QuickActions.shared.take()?.path == "/mock-interviews/new")
    }
}
