import Foundation
import Testing
@testable import WSPPrep

/// src/components/coach/CoachStart.test.tsx, the parts that aren't DOM: what sending does in each
/// mode (the same messages, files and attached questions as the web tests, the real bank), the
/// starters' messages, the placeholder, the composer's name and its + menu per mode.
@MainActor
struct CoachStartTests {
    private func file(_ name: String, _ type: String, _ content: String) -> CoachBridge.CoachFile {
        CoachBridge.CoachFile(name: name, type: type, size: content.utf8.count, content: content)
    }

    // MARK: Chat

    @Test func chatStartersAndSendGoToTheCoach() async throws {
        let catalog = try await ContentStore.shared.content()
        #expect(CoachStartView.prepPlan("Investment Banking") == "Build a Investment Banking interview preparation plan.")
        #expect(CoachMode.ask.placeholder == "Ask Coach")
        #expect("\(CoachMode.ask.name) message" == "Chat message")
        #expect(
            CoachStartView.outcome(mode: .ask, text: "Why does EBITDA ignore capex?", files: [], attached: nil, in: catalog)
                == .coach(.ask(text: "Why does EBITDA ignore capex?")))
        let menu = CoachStartView.menu(.ask, addFiles: {}, attach: {}, browse: {})
        #expect(menu.map(\.label) == ["Add files", "Attach question"])
        #expect(menu.map(\.detail).last == "Choose from Questions")
    }

    @Test func anAttachedQuestionSentAloneOpensTheCoachAboutIt() async throws {
        let catalog = try await ContentStore.shared.content()
        let hard = try #require(catalog.topicQuestions["Valuation"]).filter { $0.difficulty == .hard }
        let question = try #require(hard.first)
        let attached = CoachMode.Attached(question: question, open: true, shown: true)
        #expect(CoachStartView.placeholder(.ask, attached: true) == "Ask about this question")
        #expect(
            CoachStartView.outcome(mode: .ask, text: "", files: [], attached: attached, in: catalog)
                == .coach(.question(id: question.id, answerShown: true)))
        // With words, the question goes as their first line (C-09).
        #expect(
            CoachStartView.outcome(mode: .ask, text: "Explain this", files: [], attached: attached, in: catalog)
                == .coach(.ask(text: "\(question.number) · \(question.q)\n\nExplain this")))
    }

    @Test func chatSendsAddedFilesWithinTheCoachLimits() async throws {
        let catalog = try await ContentStore.shared.content()
        let notes = file("notes.txt", "text/plain", "Revenue grew 12%.")
        #expect(notes.size == 17)
        #expect(
            CoachStartView.outcome(mode: .ask, text: "Summarize my notes", files: [notes], attached: nil, in: catalog)
                == .coach(.ask(text: "Summarize my notes", files: [notes])))
        let big = file("big.txt", "text/plain", String(repeating: "a", count: 8000))
        #expect(
            CoachStartView.outcome(mode: .ask, text: "Summarize", files: [big], attached: nil, in: catalog)
                == .notice(CoachBridge.TOO_LARGE))
    }

    // MARK: Study

    @Test func studyOpensTheBestMatchOrAsksTheCoach() async throws {
        let catalog = try await ContentStore.shared.content()
        let best = try #require(Sessions.matchingLessons("terminal value", in: catalog).first)
        #expect(best.title.hasPrefix("Terminal Value"))
        #expect(
            CoachStartView.outcome(mode: .study, text: "terminal value", files: [], attached: nil, in: catalog)
                == .lesson(best.id))
        // No session matches: the Coach answers it.
        #expect(
            CoachStartView.outcome(mode: .study, text: "qqqq", files: [], attached: nil, in: catalog)
                == .coach(.ask(text: "qqqq")))
        #expect(
            CoachStartView.outcome(mode: .study, text: "", files: [], attached: nil, in: catalog)
                == .notice("Type a topic to study, or pick a session above."))
    }

    @Test func studyOpensTheSessionOnTheMessageAndFiles() async throws {
        let catalog = try await ContentStore.shared.content()
        let notes = file("notes.md", "text/markdown", "Gordon growth vs exit multiple.")
        let best = try #require(Sessions.matchingLessons("Terminal value", in: catalog).first)
        #expect(
            CoachStartView.outcome(mode: .study, text: "Terminal value", files: [notes], attached: nil, in: catalog)
                == .study(lesson: best.id, message: "Terminal value", files: [notes], attached: nil))
    }

    @Test func studyOpensTheAttachedQuestionsSession() async throws {
        let catalog = try await ContentStore.shared.content()
        let question = try #require(catalog.topicQuestions["Valuation"]?.first)
        let attached = CoachMode.Attached(question: question, open: false, shown: false)
        #expect(CoachStartView.placeholder(.study, attached: true) == "Ask about this question")
        #expect(
            CoachStartView.outcome(mode: .study, text: "Explain this", files: [], attached: attached, in: catalog)
                == .study(lesson: question.lesson, message: "Explain this", files: [], attached: attached))
    }

    // MARK: Mock interview

    @Test func mockStartsSetupWithTheMessage() async throws {
        let catalog = try await ContentStore.shared.content()
        #expect(CoachStartView.placeholder(.mock, attached: true) == "Describe the mock you want")
        #expect(
            CoachStartView.outcome(mode: .mock, text: "A quick LBO round", files: [], attached: nil, in: catalog)
                == .mockSetup(message: "A quick LBO round"))
        #expect(CoachStartView.menu(.mock, addFiles: {}, attach: {}, browse: {}).map(\.label) == ["Browse all interviews"])
        #expect(CoachStartView.menu(.study, addFiles: {}, attach: {}, browse: {}).map(\.label) == ["Add files", "Attach question"])
    }

    // MARK: Layout

    /// The starters sit just above the composer (`margin-top: auto`): the gap takes what the screen
    /// has left, and none when the greeting and starters don't fit (the screen scrolls).
    @Test func startersSitJustAboveTheComposer() {
        #expect(CoachStartView.gap(viewport: 700, above: 60 + CoachStartView.introTop + 120, actions: 160) == 328)
        #expect(CoachStartView.gap(viewport: 300, above: 200, actions: 160) == 0)
        #expect(CoachStartView.gap(viewport: 0, above: 0, actions: 0) == 0)
    }
}
