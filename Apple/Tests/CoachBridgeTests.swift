import Foundation
import Testing
@testable import WSPPrep

/// src/lib/coachBridge.ts has no web test; this pins its rules: the 8,000-character request limit
/// measured as the web measures it, the file notices in the web's order, and each request taken
/// exactly once.
@MainActor
struct CoachBridgeTests {
    private typealias File = CoachBridge.CoachFile

    // `JSON.stringify([one]).length` is 61 in the web; with `escaped` it is 80.
    private let one = File(name: "a.txt", type: "text/plain", size: 1, content: "x")
    private let escaped = File(
        name: "n\"\\.md", type: "text/markdown", size: 12, content: "a\nb\u{1}é😀")

    @Test func noFilesIsNeverTooLarge() {
        #expect(!CoachBridge.tooLarge(String(repeating: "x", count: 20_000), []))
    }

    @Test func theLimitCountsTheFilesJSONAndTheTrimmedMessage() {
        #expect(!CoachBridge.tooLarge(String(repeating: "x", count: 7739), [one]))
        #expect(CoachBridge.tooLarge(String(repeating: "x", count: 7740), [one]))
        #expect(!CoachBridge.tooLarge("  \n" + String(repeating: "x", count: 7739) + " \n", [one]))
        // Two files: 121 in the web.
        #expect(!CoachBridge.tooLarge(String(repeating: "x", count: 7679), [one, one]))
        #expect(CoachBridge.tooLarge(String(repeating: "x", count: 7680), [one, one]))
    }

    @Test func escapesAndAstralCharactersCountAsTheWebsJSONDoes() {
        #expect(!CoachBridge.tooLarge(String(repeating: "x", count: 7720), [escaped]))
        #expect(CoachBridge.tooLarge(String(repeating: "x", count: 7721), [escaped]))
    }

    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "CoachBridgeTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func write(_ bytes: Data, _ name: String, in folder: URL) throws -> URL {
        let url = folder.appending(path: name)
        try bytes.write(to: url)
        return url
    }

    @Test func atMostThreeFilesAtATime() async throws {
        let dir = try folder()
        let picked = try (1...2).map { try write(Data("x".utf8), "\($0).txt", in: dir) }
        let result = await CoachBridge.addCoachFiles([one, one], picked: picked, text: "")
        #expect(result == .notice("Attach up to 3 files at a time."))
    }

    @Test func onlyTextFilesUpTo12KB() async throws {
        let dir = try folder()
        let unsupported = CoachBridge.Staged.notice(
            "Supported files are .txt, .md, .csv, and .json up to 12 KB each.")
        let pdf = try write(Data("x".utf8), "notes.pdf", in: dir)
        #expect(await CoachBridge.addCoachFiles([], picked: [pdf], text: "") == unsupported)
        let big = try write(Data(repeating: 0x61, count: 12 * 1024 + 1), "big.txt", in: dir)
        #expect(await CoachBridge.addCoachFiles([], picked: [big], text: "") == unsupported)
        // Exactly 12 KB passes the size check, then is too much for one request.
        let edge = try write(Data(repeating: 0x61, count: 12 * 1024), "EDGE.TXT", in: dir)
        #expect(await CoachBridge.addCoachFiles([], picked: [edge], text: "")
            == .notice(CoachBridge.TOO_LARGE))
    }

    @Test func aMissingFileCantBeRead() async throws {
        let gone = try folder().appending(path: "gone.md")
        #expect(await CoachBridge.addCoachFiles([], picked: [gone], text: "")
            == .notice("Could not read the selected files. Try selecting them again."))
    }

    @Test func filesAreReadAsTextAndAddedAfterTheStagedOnes() async throws {
        let dir = try folder()
        let long = String(repeating: "n", count: 130) + ".csv"
        let bom = try write(Data([0xEF, 0xBB, 0xBF]) + Data("Revenue,EBITDA".utf8), long, in: dir)
        let plain = try write(Data("What is WACC?".utf8), "q.txt", in: dir)
        let result = await CoachBridge.addCoachFiles([one], picked: [bom, plain], text: "Hi")
        guard case .files(let files) = result else { Issue.record("files are added"); return }
        #expect(files.count == 3)
        #expect(files[0] == one)
        #expect(files[1].name == String(long.prefix(120)))
        #expect(files[1].content == "Revenue,EBITDA")
        #expect(files[1].size == 17)
        #expect(files[2] == File(name: "q.txt", type: "text/plain", size: 13, content: "What is WACC?"))
    }

    @Test func openCoachPushesTheChatOnceAndItTakesTheRequestOnce() {
        let router = Router()
        let bridge = CoachBridge(router: router, chats: ChatStore(fileURL: nil))
        bridge.openCoach(.ask(text: "What is WACC?"))
        #expect(router.page == .coach)
        #expect(router.paths[.coach] == [.chat(thread: nil)])
        router.page = .questions
        bridge.openCoach(.question(id: "ACC-12", answerShown: false))
        // The Chat is already open: it is shown again, not pushed again, and the newer request wins.
        #expect(router.page == .coach)
        #expect(router.paths[.coach] == [.chat(thread: nil)])
        #expect(bridge.takeCoachRequest() == .question(id: "ACC-12", answerShown: false))
        #expect(bridge.takeCoachRequest() == nil)
    }

    /// With the Chat already showing, openCoach still counts as navigation, so the iPhone's Search
    /// tab closes onto the Chat (SearchResults.open of a chat).
    @Test func openCoachOnTheChatShowingStillNavigates() {
        let router = Router()
        let bridge = CoachBridge(router: router, chats: ChatStore(fileURL: nil))
        bridge.openCoach()
        let before = router.navigations
        bridge.openCoach(.thread(id: "t1"))
        #expect(router.navigations != before)
        #expect(router.paths[.coach] == [.chat(thread: nil)])
    }

    @Test func aPinIsSavedAtOnceWithoutLeavingTheScreen() {
        let router = Router()
        let chats = ChatStore(fileURL: nil)
        let bridge = CoachBridge(router: router, chats: chats)
        let thread = chats.startThread()
        bridge.openCoach(.thread(id: thread.id))
        router.page = .questions
        bridge.pinCoachChat(thread.id, true)
        #expect(router.page == .questions)
        #expect(chats.thread(thread.id)?.pinned == true)
        // The pin doesn't replace the request the Chat hasn't taken yet.
        #expect(bridge.takeCoachRequest() == .thread(id: thread.id))
        bridge.pinCoachChat(thread.id, false)
        #expect(chats.thread(thread.id)?.pinned == false)
    }
}
