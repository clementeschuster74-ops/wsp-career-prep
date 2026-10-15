import Foundation
import Testing
@testable import WSPPrep

/// src/lib/router.test.js: routes, queries and entry state survive in both address forms (a web
/// address, and the single-file build's `#/path`). The test's second case (sidebar restores the
/// destination) belongs to lastPlace.ts and is ported with LastPlace.swift.
struct DeepLinksTests {
    @Test(arguments: [
        "file:///tmp/Interview%20Prep.html#/questions/ACC-1?topic=accounting",
        "https://example.test/questions/ACC-1?topic=accounting",
        "https://example.test/#/questions/ACC-1?topic=accounting",
    ])
    func preservesRoutesAndQueries(link: String) throws {
        let at = DeepLinks.location(from: try #require(URL(string: link)))
        #expect(at.path == "/questions/ACC-1")
        #expect(at.get("topic") == "accounting")
    }

    @Test(arguments: [
        "file:///tmp/Interview%20Prep.html#/sessions/acc-fs-1?c=saved",
        "https://example.test/sessions/acc-fs-1?c=saved",
    ])
    func preservesASessionLink(link: String) throws {
        let at = DeepLinks.location(from: try #require(URL(string: link)))
        #expect(at.path == "/sessions/acc-fs-1")
        #expect(at.get("c") == "saved")
    }

    /// The web's file mode: an empty hash is Progress; an https anchor isn't a route.
    @Test func linksWithoutARoute() throws {
        #expect(DeepLinks.location(from: try #require(URL(string: "file:///tmp/Interview%20Prep.html"))).path == "/progress")
        #expect(DeepLinks.location(from: try #require(URL(string: "https://example.test/questions#top"))).path == "/questions")
        #expect(DeepLinks.location(from: try #require(URL(string: "https://example.test"))).path == "/")
    }

    @Test func customSchemeReadsItsHostAsThePage() throws {
        let at = DeepLinks.location(from: try #require(URL(string: "wallstreetprep://questions/ACC-12?list=yours")))
        #expect(at.path == "/questions/ACC-12")
        #expect(at.get("list") == "yours")
    }

    /// URLSearchParams decoding: "+" is a space, escapes decode, the first of a repeated name wins,
    /// a bare name is present with an empty value, the path keeps its escapes.
    @Test func queryDecodesLikeURLSearchParams() {
        let at = DeepLinks.Location("/questions/MY%201?q=terminal+value&concept=a%2Fb&tag=weak&tag=mastered&plan")
        #expect(at.path == "/questions/MY%201")
        #expect(at.get("q") == "terminal value")
        #expect(at.get("concept") == "a/b")
        #expect(at.get("tag") == "weak")
        #expect(at.has("plan"))
        #expect(at.get("plan") == "")
        #expect(at.get("missing") == nil)
        #expect(!at.has("missing"))
        #expect(DeepLinks.Location("progress").path == "/progress")
        #expect(DeepLinks.Location("/progress?plan#x").has("plan"))
    }

    /// URLSearchParams decodes each valid `%XX` on its own: a bad escape stays as written and
    /// doesn't stop the others; "+" is a space but `%2B` is a plus; bytes read as UTF-8, with
    /// U+FFFD for a broken sequence.
    @Test func eachEscapeDecodesOnItsOwn() {
        let at = DeepLinks.Location("/x?a=a%2Fb%zz&b=100%&c=%2B+1&d=caf%C3%A9&e=%E9t%C3&f%3D=%")
        #expect(at.get("a") == "a/b%zz")
        #expect(at.get("b") == "100%")
        #expect(at.get("c") == "+ 1")
        #expect(at.get("d") == "café")
        #expect(at.get("e") == "\u{FFFD}t\u{FFFD}")
        #expect(at.get("f=") == "%")
    }

    /// Payloads belong to the window's router: another window's never sees them.
    @Test @MainActor func entryStatesStayWithTheirWindow() {
        let first = Router()
        let second = Router()
        let chat = Route.chat(thread: nil)
        first.open(chat, state: "What is WACC?")
        second.open(chat)
        #expect(second.takeState(String.self, for: chat) == nil)
        second.dropStaleStates()
        #expect(first.takeState(String.self, for: chat) == "What is WACC?")
    }

    /// navigate(…, { state }) then historyState(), and a replace after it.
    @Test @MainActor func entryStateIsReadOnce() {
        let router = Router()
        let question = Route.question(number: "ACC-1", list: QuestionView())
        router.open(question, state: ["fromList": true])
        #expect(router.page == .questions)
        #expect(router.paths[.questions] == [question])
        #expect(router.takeState(Int.self, for: question) == nil)
        #expect(router.takeState([String: Bool].self, for: question) == ["fromList": true])
        #expect(router.takeState([String: Bool].self, for: question) == nil)

        let session = Route.studySession(lesson: "acc-fs-1", conversation: "saved")
        router.replace(with: session)
        #expect(router.page == .coach)
        #expect(router.paths[.coach] == [session])
        #expect(router.takeState([String: Bool].self, for: session) == nil)
    }

    /// A payload stays while its screen is on a stack and goes once the screen is popped, so a
    /// later visit doesn't resend it.
    @Test @MainActor func statesOffEveryStackAreDropped() {
        let router = Router()
        let session = Route.studySession(lesson: "acc-fs-1", conversation: "new")
        router.open(session, state: "What is EBITDA?")
        router.dropStaleStates()
        #expect(router.takeState(String.self, for: session) == "What is EBITDA?")

        router.replace(with: session, state: "Walk me through a DCF.")
        #expect(router.paths[.coach] == [session])
        router.paths[.coach] = []
        router.dropStaleStates()
        #expect(router.takeState(String.self, for: session) == nil)
    }

    /// A window's place round-trips through scene storage, without a running drill.
    @Test @MainActor func placeRestoresWithoutTheDrill() throws {
        let router = Router()
        var view = QuestionView()
        view.topic = "Accounting"
        view.q = "deferred"
        router.questionView = view
        router.open(.question(number: "ACC-3", list: view, drill: true))
        router.open(.studySession(lesson: "acc-fs-1", from: "ACC-3"))

        let place = try #require(DeepLinks.Place(DeepLinks.Place(router).data))
        let restored = Router()
        place.apply(to: restored)
        #expect(restored.page == .coach)
        #expect(restored.paths[.questions] == [Route.question(number: "ACC-3", list: view)])
        #expect(restored.paths[.coach] == [Route.studySession(lesson: "acc-fs-1", from: "ACC-3")])
        #expect(restored.questionView == view)
        #expect(DeepLinks.Place(Data("not json".utf8)) == nil)
        #expect(DeepLinks.Place(nil) == nil)
    }

    /// A question page that moved on with Next (`replaceInPlace`) is saved as the question it
    /// shows, while its stack keeps the pushed one so the screen isn't rebuilt.
    @Test @MainActor func placeKeepsTheQuestionShownNow() throws {
        let router = Router()
        let pushed = Route.question(number: "ACC-1", list: QuestionView())
        let shown = Route.question(number: "ACC-2", list: QuestionView())
        router.open(pushed)
        router.replaceInPlace(pushed, with: shown)
        #expect(router.paths[.questions] == [pushed])

        let place = try #require(DeepLinks.Place(DeepLinks.Place(router).data))
        let restored = Router()
        place.apply(to: restored)
        #expect(restored.paths[.questions] == [shown])
    }
}
