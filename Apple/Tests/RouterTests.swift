import SwiftUI
import Testing
@testable import WSPPrep

/// Each destination keeps its own stack, and selecting the current destination again goes back to
/// its root (src/lib/lastPlace.ts).
@MainActor struct RouterTests {
    @Test func eachDestinationKeepsItsStack() {
        let router = Router()
        let question = Route.question(number: "ACC-1", list: QuestionView())
        router.open(question)
        router.open(.paperLbo)
        router.open(.chat(thread: nil))
        #expect(router.page == .coach)
        router.select(.questions)
        #expect(router.path(for: .questions).wrappedValue == [question, .paperLbo])
        router.path(for: .questions).wrappedValue = [question]
        #expect(router.paths[.questions] == [question])
        router.select(.questions)
        #expect(router.paths[.questions] == [])
        #expect(router.paths[.coach] == [.chat(thread: nil)])
    }

    /// The web's navigate does nothing for the address already showing; with state it always
    /// navigates.
    @Test func openingTheTopScreenAgainOnlySelectsIt() {
        let router = Router()
        let chat = Route.chat(thread: nil)
        router.open(chat)
        router.select(.questions)
        router.open(chat)
        #expect(router.page == .coach)
        #expect(router.paths[.coach] == [chat])
        router.replace(with: chat)
        #expect(router.paths[.coach] == [chat])
        router.open(chat, state: "What is WACC?")
        #expect(router.paths[.coach] == [chat, chat])
        router.replace(with: chat, state: "Walk me through a DCF.")
        #expect(router.paths[.coach] == [chat, chat])
        #expect(router.takeState(String.self, for: chat) == "Walk me through a DCF.")
    }
}
