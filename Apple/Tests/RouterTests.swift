import SwiftUI
import Testing
@testable import WSPPrep

/// Each destination keeps its own stack, and selecting the current destination again goes back to
/// its root (src/lib/lastPlace.ts).
@MainActor struct RouterTests {
    @Test func eachDestinationKeepsItsStack() {
        let router = Router()
        let question = Route.question(number: "ACC-1", list: QuestionView())
        let next = Route.question(number: "ACC-2", list: QuestionView())
        router.open(question)
        router.open(next)
        router.open(.chat)
        #expect(router.page == .coach)
        router.select(.questions)
        #expect(router.path(for: .questions).wrappedValue == [question, next])
        router.path(for: .questions).wrappedValue = [question]
        #expect(router.paths[.questions] == [question])
        router.select(.questions)
        #expect(router.paths[.questions] == [])
        #expect(router.paths[.coach] == [.chat])
    }

    /// The web's navigate does nothing for the address already showing; with state it always
    /// navigates.
    @Test func openingTheTopScreenAgainOnlySelectsIt() {
        let router = Router()
        let chat = Route.chat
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

    /// Replacing the top screen changes only that entry; the screens under it stay as they were.
    @Test func replaceChangesOnlyTheTop() {
        let router = Router()
        let library = Route.studyLibrary(topic: nil, status: nil, q: "")
        router.open(library)
        router.open(.studySession(lesson: "acc-fs-1"))
        router.replace(with: .studySession(lesson: "acc-fs-1", conversation: "c1"))
        #expect(router.paths[.coach] == [library, .studySession(lesson: "acc-fs-1", conversation: "c1")])
        router.paths[.progress] = []
        router.replaceTop(with: .placementTest(new: true))
        #expect(router.paths[.progress] == [.placementTest(new: true)])
    }

    /// Switching conversations in a study session, then New conversation, keeps one session screen
    /// on the stack, so Back goes straight to the library (native spec N15).
    @Test func switchingConversationsKeepsOneSessionScreen() {
        let router = Router()
        let library = Route.studyLibrary(topic: nil, status: nil, q: "")
        router.open(library)
        router.open(.studySession(lesson: "acc-fs-1", conversation: "c1"))
        router.replace(with: .studySession(lesson: "acc-fs-1", conversation: "c2"))
        router.replace(with: .studySession(lesson: "acc-fs-1", conversation: "new"))
        #expect(router.paths[.coach] == [library, .studySession(lesson: "acc-fs-1", conversation: "new")])
    }

    /// A screen that moves on by itself (the question page's Next, the library's filters) is
    /// remembered without touching its stack, only while it is the top screen.
    @Test func replaceInPlaceLeavesTheStackAlone() {
        let router = Router()
        let first = Route.question(number: "ACC-1", list: QuestionView())
        let next = Route.question(number: "ACC-2", list: QuestionView())
        router.open(first)
        router.replaceInPlace(first, with: next)
        #expect(router.paths[.questions] == [first])
        #expect(router.shownPaths[.questions] == [next])
        // Back to the first question: nothing left to remember.
        router.replaceInPlace(first, with: first)
        #expect(router.inPlace.isEmpty)
        // A pushed screen over it, or a pop, ends the move.
        router.replaceInPlace(first, with: next)
        let other = Route.question(number: "ACC-3", list: QuestionView())
        router.open(other)
        #expect(router.shownPaths[.questions] == [first, other])
        #expect(router.inPlace.isEmpty)
        // Only the top screen can move in place.
        router.replaceInPlace(first, with: next)
        #expect(router.inPlace.isEmpty)
    }

    /// A link to the route a screen was pushed with, after that screen moved on in place, keeps the
    /// stack and rebuilds the screen; a link that changes the stack needs no rebuild.
    @Test func aLinkBackToThePushedRouteRebuildsTheScreen() throws {
        let router = Router()
        let link = DeepLinks.Location("/questions/ACC-1")
        router.openLink(link, in: .empty)
        let pushed = try #require(router.paths[.questions]?.last)
        router.replaceInPlace(pushed, with: .question(number: "ACC-2", list: QuestionView()))
        router.openLink(link, in: .empty)
        #expect(router.shownPaths[.questions] == [pushed])
        #expect(router.rebuilds[pushed] == 1)
        router.replaceInPlace(pushed, with: .question(number: "ACC-2", list: QuestionView()))
        router.openLink(DeepLinks.Location("/questions"), in: .empty)
        #expect(router.rebuilds[pushed] == 1)
    }

    /// The plan's dialog belongs to Progress: going anywhere else closes it.
    @Test func leavingProgressClosesThePlan() {
        let router = Router()
        router.showsPlan = true
        router.page = .progress
        #expect(router.showsPlan)
        router.goToPage(.questions)
        #expect(!router.showsPlan)
    }

    /// Every navigation counts, the screen already showing too (the iPhone shell closes Search and
    /// More on it, as the web's search dialog always closes onto its target); a system Back
    /// through the stack's binding doesn't.
    @Test func everyNavigationCountsButNotASystemBack() {
        let router = Router()
        let chat = Route.chat
        let steps: [() -> Void] = [
            { router.open(chat) },
            { router.open(chat) },  // already the top screen
            { router.replace(with: chat) },
            { router.push(.mockHome) },
            { router.replaceTop(with: .mockHome) },
            { CoachMode.goToStart(router) },
            { CoachMode.goToStart(router) },  // already on the start
            { _ = router.openLink(DeepLinks.Location("/questions"), in: .empty) },
            { router.goToPage(.questions) },
            { router.open(.question(number: "ACC-1", list: QuestionView())) },
        ]
        for (index, step) in steps.enumerated() {
            let before = router.navigations
            step()
            #expect(router.navigations != before, "step \(index)")
        }

        let before = router.navigations
        router.path(for: .questions).wrappedValue = []
        #expect(router.paths[.questions] == [])
        #expect(router.navigations == before)
    }

    /// A system Back onto the AI Coach start screen, from any depth (its long-press list), leaves
    /// it on the place and type of the screen above it, as the web's Back (`openStart`) does. One
    /// level down, the AI Coach tab (`goToStart`) and another destination's Back leave them.
    @Test func aBackOntoTheCoachStartRemembersThePlace() throws {
        let name = "RouterTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let router = Router(defaults: defaults)
        let saved = { [defaults.string(forKey: "coach-tab"), defaults.string(forKey: "coach-session-type")] }

        router.open(.mockHome)
        router.push(.mock(id: "m1"))
        router.path(for: .coach).wrappedValue = [.mockHome]
        #expect(saved() == [nil, nil])
        router.push(.mock(id: "m1"))
        router.path(for: .coach).wrappedValue = []
        #expect(saved() == ["sessions", "mock"])

        router.open(.chat)
        CoachMode.goToStart(router)
        router.open(.question(number: "ACC-1", list: QuestionView()))
        router.path(for: .questions).wrappedValue = []
        #expect(saved() == ["sessions", "mock"])

        router.open(.chat)
        router.path(for: .coach).wrappedValue = []
        #expect(saved() == ["chat", "mock"])
    }

    /// iPad and the Mac rebuild a destination they come back to (AppShell's `RegularShell`), so the
    /// question page's Next must be in its stack by then; iPhone keeps the screen, so its stack is
    /// left alone.
    @Test func comingBackReopensTheQuestionShownWhereTheScreenIsRebuilt() {
        let router = Router()
        let first = Route.question(number: "ACC-1", list: QuestionView())
        let next = Route.question(number: "ACC-2", list: QuestionView())
        router.open(first)
        router.replaceInPlace(first, with: next)
        router.goToPage(.progress)
        router.goToPage(.questions)
        #expect(router.paths[.questions] == [Router.rebuildsHiddenPages ? next : first])
        #expect(router.shownPaths[.questions] == [next])
    }

    /// On iPad and the Mac the stack of a destination being left, for another one or for Search,
    /// writes an empty path as it goes; only the destination showing can go back.
    @Test func onlyTheDestinationShowingGoesBack() {
        let router = Router()
        let question = Route.question(number: "ACC-1", list: QuestionView())
        router.open(question)
        router.goToPage(.progress)
        router.path(for: .questions).wrappedValue = []
        #expect(router.paths[.questions] == [question])
        router.goToPage(.questions)
        router.searchShown = true
        router.path(for: .questions).wrappedValue = []
        #expect(router.paths[.questions] == [question])
        router.searchShown = false
        router.path(for: .questions).wrappedValue = []
        #expect(router.paths[.questions] == [])
    }
}
