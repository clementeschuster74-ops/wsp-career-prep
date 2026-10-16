import Foundation
import Testing
@testable import WSPPrep

private typealias Raw = WSPPrep.Progress.Raw

/// CoachChats.chatsFrom against the Coach-chat case of src/data/historySearch.test.ts (same records,
/// same listing), plus the rest of coachChats.ts's rules and ChatStore on a temporary file.
@MainActor
struct ChatStoreTests {
    private func records(_ json: String) throws -> [Raw] {
        try #require(WSPPrep.Progress.parse(Data(json.utf8))?.arrayValue)
    }

    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: "ChatStoreTests-\(UUID().uuidString)")
            .appending(path: "coach-chats.json")
    }

    @Test func listsTitledChatsNewestFirstLeavingOutArchivedAndNeverUsedOnes() throws {
        let chats = CoachChats.chatsFrom(try records(#"""
        [
          {"id":"a","title":"DCF basics","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-02T10:00:00.000Z"},
          {"id":"b","title":"LBO returns","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-03T10:00:00.000Z","pinned":true},
          {"id":"c","title":"Archived one","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-04T10:00:00.000Z","archived":true},
          {"id":"d","title":"New Coach conversation","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-01T10:00:00.000Z"},
          {"id":"e"},
          null
        ]
        """#))
        #expect(chats.map(\.id) == ["b", "a"])
        #expect(chats.map(\.pinned) == [true, false])
        #expect(chats[0].at == 1_791_021_600_000)
    }

    @Test func trimsTitlesAndDropsBlankTitlesAndBadDates() throws {
        let chats = CoachChats.chatsFrom(try records(#"""
        [
          {"id":"a","title":"  Accretion  ","updatedAt":"2026-10-02T10:00:00Z"},
          {"id":"b","title":"   ","updatedAt":"2026-10-02T10:00:00Z"},
          {"id":"c","title":"No date","updatedAt":"yesterday"},
          {"id":"d","title":"New Coach conversation","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-01T11:00:00.000Z"}
        ]
        """#))
        #expect(chats.map(\.title) == ["Accretion", "New Coach conversation"])
    }

    @Test func stampsAsToISOStringAndParsesBack() {
        #expect(CoachChats.stamp(1_791_021_600_123) == "2026-10-03T10:00:00.123Z")
        #expect(CoachChats.stamp(1_791_021_600_000) == "2026-10-03T10:00:00.000Z")
        #expect(CoachChats.dateParse(.string(CoachChats.stamp(1_791_021_600_123))) == 1_791_021_600_123)
    }

    @Test func aStartedChatIsListedOnceUsedAndSurvivesARelaunch() throws {
        let url = temporaryFile()
        let store = ChatStore(fileURL: url)
        #expect(store.chats.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))

        let started = store.startThread(questionId: "ACC-12")
        #expect(store.chats.isEmpty)
        store.update(started.id) {
            $0.title = "Depreciation and cash"
            $0.messages.append(.init(id: "m1", role: .user, content: "What does depreciation do to cash?"))
        }
        store.update(started.id) { $0.pinned = true }
        #expect(store.chats.map(\.title) == ["Depreciation and cash"])
        #expect(store.chats.first?.pinned == true)

        // Used the moment it was opened, with its title unchanged: still listed.
        let quick = store.startThread()
        store.update(quick.id) { $0.messages.append(.init(id: "m2", role: .user, content: "Walk me through a DCF.")) }
        #expect(store.chats.map(\.id).contains(quick.id))

        store.flush()
        let reopened = ChatStore(fileURL: url)
        #expect(reopened.threads == store.threads)
        #expect(reopened.chats == store.chats)
        #expect(reopened.thread(started.id)?.questionId == "ACC-12")
    }

    @Test func archivingHidesDeletedStaysGoneAndEraseEmptiesTheFile() throws {
        let url = temporaryFile()
        let store = ChatStore(fileURL: url)
        let a = store.startThread()
        let b = store.startThread()
        for id in [a.id, b.id] { store.update(id) { $0.title = "Chat \(id)" } }
        #expect(store.chats.count == 2)

        store.update(a.id) { $0.archived = true }
        #expect(store.chats.map(\.id) == [b.id])

        store.delete(b.id)
        store.update(b.id) { $0.title = "A late reply" }
        #expect(store.thread(b.id) == nil)

        store.eraseAll()
        store.flush()
        #expect(store.threads.isEmpty && store.chats.isEmpty)
        #expect(ChatStore(fileURL: url).threads.isEmpty)
    }

    /// The files set aside next to `url` (`coach-chats.unreadable-<ms>.json`).
    private func setAside(next url: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("coach-chats.unreadable-") && $0.pathExtension == "json" }
    }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    @Test func anUnreadableFileIsMovedAsideUnderItsOwnNameAndListsNothing() throws {
        let url = temporaryFile()
        try write("not json", to: url)
        let store = ChatStore(fileURL: url)
        #expect(store.chats.isEmpty)
        #expect(try setAside(next: url).count == 1)
        #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))

        // A second one never replaces the first.
        try write("still not json", to: url)
        _ = ChatStore(fileURL: url)
        let asides = try setAside(next: url)
        #expect(Set(try asides.map { try String(contentsOf: $0, encoding: .utf8) }) == ["not json", "still not json"])
    }

    @Test func aFileWithAThreadOrMessageThatDoesNotReadIsCopiedAsideBeforeTheNextSave() throws {
        let url = temporaryFile()
        let text = #"""
        [{"id":"a","title":"Kept","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-02T10:00:00.000Z",
          "messages":[{"id":"m1","role":"user","content":"Hi"},{"id":"m2","role":"system"}]},
         {"title":"No id"}]
        """#
        try write(text, to: url)
        let store = ChatStore(fileURL: url)
        #expect(store.threads.map(\.id) == ["a"])
        #expect(store.thread("a")?.messages.map(\.id) == ["m1"])
        let asides = try setAside(next: url)
        #expect(asides.count == 1)
        #expect(try String(contentsOf: try #require(asides.first), encoding: .utf8) == text)

        store.update("a") { $0.title = "Renamed" }
        store.flush()
        // Its own file reads whole, so nothing more goes aside.
        #expect(ChatStore(fileURL: url).thread("a")?.title == "Renamed")
        #expect(try setAside(next: url).count == 1)
    }

    /// What was kept is written as soon as the copy is made, so a relaunch with no change in between
    /// reads the file whole and doesn't copy it aside again.
    @Test func aFileWithAThreadThatDoesNotReadIsCopiedAsideOnlyOnce() throws {
        let url = temporaryFile()
        try write(#"[{"id":"a","title":"Kept","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-02T10:00:00.000Z"},{"title":"No id"}]"#, to: url)
        ChatStore(fileURL: url).flush()
        let again = ChatStore(fileURL: url)
        again.flush()
        #expect(try setAside(next: url).count == 1)
        #expect(again.threads.map(\.id) == ["a"])
    }

    /// JavaScript keeps a U+FEFF that starts a string, escaped or not; so does reading a chat.
    @Test func aLeadingByteOrderMarkInAMessageIsKept() throws {
        let url = temporaryFile()
        let thread = #"{"id":"a","title":"Kept","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-02T10:00:00.000Z","messages":"#
        let escaped = #"{"id":"m1","role":"user","content":"\ufeffEscaped"}"#
        let raw = "{\"id\":\"m2\",\"role\":\"assistant\",\"content\":\"\u{FEFF}Raw\"}"
        try write("[\(thread)[\(escaped),\(raw)]}]", to: url)
        let store = ChatStore(fileURL: url)
        #expect(store.thread("a")?.messages.map(\.content) == ["\u{FEFF}Escaped", "\u{FEFF}Raw"])
        #expect(try setAside(next: url).isEmpty)
    }

    /// A branched chat keeps the Coach's `branchOrigin` through a save; a chat that isn't one
    /// writes no such key, so existing files stay the same.
    @Test func aBranchOriginSurvivesASaveAndIsLeftOutWhenUnset() throws {
        let url = temporaryFile()
        try write(#"""
        [{"id":"b","title":"Branch","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-02T10:00:00.000Z",
          "branchOrigin":{"sourceThreadId":"a","sourceMessageId":"m2","sourceTitle":"DCF basics","inheritedMessageCount":2}},
         {"id":"c","title":"Plain","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-02T10:00:00.000Z"}]
        """#, to: url)
        let origin = CoachChats.BranchOrigin(sourceThreadId: "a", sourceMessageId: "m2", sourceTitle: "DCF basics", inheritedMessageCount: 2)
        let store = ChatStore(fileURL: url)
        #expect(store.thread("b")?.branchOrigin == origin)
        store.update("b") { $0.title = "Renamed" }
        store.flush()
        #expect(ChatStore(fileURL: url).thread("b")?.branchOrigin == origin)
        let plain = try JSONEncoder().encode(try #require(store.thread("c")))
        #expect(!String(decoding: plain, as: UTF8.self).contains("branchOrigin"))
    }

    /// One the Coach would refuse is dropped, and the chat still reads; the file is copied aside
    /// first, as for anything else left out.
    @Test func aMalformedBranchOriginIsIgnored() throws {
        let url = temporaryFile()
        try write(#"[{"id":"b","title":"Branch","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-02T10:00:00.000Z","branchOrigin":{"sourceThreadId":"a"}}]"#, to: url)
        #expect(ChatStore(fileURL: url).thread("b")?.branchOrigin == nil)
        #expect(try setAside(next: url).count == 1)

        let bad = [
            #"{"sourceThreadId":"a","sourceMessageId":"m2","sourceTitle":"DCF","inheritedMessageCount":0}"#,
            #"{"sourceThreadId":"a","sourceMessageId":"m2","sourceTitle":"DCF","inheritedMessageCount":1.5}"#,
            #"{"sourceThreadId":"b","sourceMessageId":"m2","sourceTitle":"DCF","inheritedMessageCount":1}"#,
            #"{"sourceThreadId":"a","sourceMessageId":" ","sourceTitle":"DCF","inheritedMessageCount":1}"#,
            #"{"sourceThreadId":"a","sourceMessageId":"m2","sourceTitle":"  ","inheritedMessageCount":1}"#,
            #"{"sourceThreadId":"a","sourceMessageId":"m2","inheritedMessageCount":1}"#,
            #""a""#,
        ]
        for origin in bad {
            let record = try #require(WSPPrep.Progress.parse(Data(#"""
            {"id":"b","title":"Branch","createdAt":"2026-10-01T10:00:00.000Z","updatedAt":"2026-10-02T10:00:00.000Z","branchOrigin":\#(origin)}
            """#.utf8)))
            let thread = try #require(CoachChats.readThread(record), "\(origin)")
            #expect(thread.branchOrigin == nil, "\(origin)")
        }
    }
}
