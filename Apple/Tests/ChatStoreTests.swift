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
        #expect(store.threads.isEmpty && store.chats.isEmpty)
        #expect(ChatStore(fileURL: url).threads.isEmpty)
    }

    @Test func anUnreadableFileIsMovedAsideAndListsNothing() throws {
        let url = temporaryFile()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        let store = ChatStore(fileURL: url)
        #expect(store.chats.isEmpty)
        let aside = url.deletingPathExtension().appendingPathExtension("unreadable.json")
        #expect(FileManager.default.fileExists(atPath: aside.path(percentEncoded: false)))
    }
}
