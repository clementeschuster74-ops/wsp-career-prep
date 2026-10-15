import SwiftUI
import Testing
@testable import WSPPrep

/// The open question sits beside the list at regular width and is pushed at compact width, from
/// the same stack, so a size change never loses it.
@MainActor struct RouterTests {
    @Test func questionBesideTheListIsNotPushed() {
        let router = Router()
        router.questionBesideList = true
        router.open(.question(number: "ACC-1", list: QuestionView()))
        #expect(router.besideQuestion == .question(number: "ACC-1", list: QuestionView()))
        #expect(router.path(for: .questions).wrappedValue.isEmpty)

        // Another question takes its place; anything else is pushed over the split.
        router.open(.question(number: "ACC-2", list: QuestionView()))
        #expect(router.paths[.questions] == [.question(number: "ACC-2", list: QuestionView())])
        router.open(.paperLbo)
        #expect(router.path(for: .questions).wrappedValue == [.paperLbo])

        // Back from Paper LBO keeps the question beside the list.
        router.path(for: .questions).wrappedValue = []
        #expect(router.paths[.questions] == [.question(number: "ACC-2", list: QuestionView())])

        // Compact width pushes the same question.
        router.questionBesideList = false
        #expect(router.besideQuestion == nil)
        #expect(router.path(for: .questions).wrappedValue == [.question(number: "ACC-2", list: QuestionView())])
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
