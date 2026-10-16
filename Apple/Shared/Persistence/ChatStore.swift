import Foundation
import Observation
import os

/// The Coach's chats (src/data/coachChats.ts). On the web the embedded Coach keeps its threads in its
/// own IndexedDB and the app only reads them; natively the Coach chat is part of the app, so
/// `ChatStore` holds the threads and the app's lists read `ChatStore.chats`, with the web's listing
/// rules (SH-32, SD-42).
enum CoachChats {
    /// One listed chat, for the sidebar's history, its pinned list and Search.
    struct Chat: Hashable, Sendable, Identifiable {
        let id: String
        let title: String
        /// `updatedAt` in milliseconds since 1970.
        let at: Double
        let pinned: Bool
    }

    /// One turn of a chat, as the Coach sends history to `/coach-api/coach`.
    struct Message: Codable, Hashable, Sendable, Identifiable {
        enum Role: String, Codable, Sendable {
            case user
            case assistant
        }

        var id: String
        var role: Role
        var content: String
    }

    /// Where a branched chat came from, with the Coach's own keys: the chat and reply it branched
    /// at, that chat's title then, and how many of its first messages were copied from it.
    struct BranchOrigin: Codable, Hashable, Sendable {
        var sourceThreadId: String
        var sourceMessageId: String
        var sourceTitle: String
        var inheritedMessageCount: Int
    }

    /// A Coach thread, with the Coach's own record keys (`createdAt` and `updatedAt` are ISO 8601
    /// strings, as the Coach stores them). `questionId` is set on a chat about one bank question.
    /// Encodable only: a saved thread is read by `readThread`, which tolerates missing fields.
    struct Thread: Encodable, Hashable, Sendable, Identifiable {
        var id: String
        var title: String
        var createdAt: String
        var updatedAt: String
        var pinned = false
        var archived = false
        var questionId: String?
        var messages: [Message] = []
        /// Set on a branched chat; left out of the record otherwise, as the Coach writes it.
        var branchOrigin: BranchOrigin?

        /// The fields the listing rules read, as a record.
        var listing: Progress.Raw {
            .object([
                "id": .string(id),
                "title": .string(title),
                "createdAt": .string(createdAt),
                "updatedAt": .string(updatedAt),
                "pinned": .bool(pinned),
                "archived": .bool(archived),
            ])
        }
    }

    /// A chat opened but never used keeps this title and its creation time.
    static let UNTITLED = "New Coach conversation"

    /// The listable chats in the Coach's thread records: titled, not archived, newest first, each
    /// marked pinned when the Coach pinned it.
    static func chatsFrom(_ records: [Progress.Raw]) -> [Chat] {
        records
            .compactMap { r -> Chat? in
                guard let id = r["id"]?.stringValue, let title = r["title"]?.stringValue else { return nil }
                let trimmed = Utils.trim(title)
                guard !trimmed.isEmpty, r["archived"]?.boolValue != true, let at = dateParse(r["updatedAt"]) else {
                    return nil
                }
                if title == UNTITLED && r["createdAt"] == r["updatedAt"] { return nil }
                return Chat(id: id, title: trimmed, at: at, pinned: r["pinned"]?.boolValue == true)
            }
            .stableSorted { $0.at > $1.at }
    }

    /// `Date.parse` for the Coach's ISO 8601 timestamps, in milliseconds; nil where it gives NaN.
    static func dateParse(_ value: Progress.Raw?) -> Double? {
        guard let s = value?.stringValue else { return nil }
        let date = (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(s))
            ?? (try? Date.ISO8601FormatStyle().parse(s))
        return date.map { ($0.timeIntervalSince1970 * 1000).rounded() }
    }

    /// `new Date(ms).toISOString()` for whole milliseconds. The milliseconds are written from `ms`
    /// itself, since formatting `ms / 1000` as a `Date` can come out one millisecond short.
    static func stamp(_ ms: Double) -> String {
        let seconds = (ms / 1000).rounded(.down)
        let whole = Date.ISO8601FormatStyle().format(Date(timeIntervalSince1970: seconds))
        return "\(whole.dropLast()).\(String(format: "%03d", Int(ms - seconds * 1000)))Z"
    }

    /// A saved thread, or nil when it lacks what a thread needs. Messages that don't read are dropped.
    static func readThread(_ r: Progress.Raw) -> Thread? {
        guard let id = r["id"]?.stringValue, let title = r["title"]?.stringValue,
              let createdAt = r["createdAt"]?.stringValue, let updatedAt = r["updatedAt"]?.stringValue
        else { return nil }
        return Thread(
            id: id, title: title, createdAt: createdAt, updatedAt: updatedAt,
            pinned: r["pinned"]?.boolValue == true,
            archived: r["archived"]?.boolValue == true,
            questionId: r["questionId"]?.stringValue,
            messages: (r["messages"]?.arrayValue ?? []).compactMap(readMessage),
            branchOrigin: r["branchOrigin"].flatMap { readBranchOrigin($0, thread: id) }
        )
    }

    /// A branch origin as the Coach accepts one (its storage's `Og`): ids of 1 to 256 UTF-16 units
    /// that aren't blank or an object key JavaScript reserves, a title that isn't blank, a whole
    /// number of inherited messages from 1 up, and not the thread itself. nil otherwise, so the
    /// chat still reads without its "Branched from" line.
    static func readBranchOrigin(_ r: Progress.Raw, thread: String) -> BranchOrigin? {
        func id(_ key: String) -> String? {
            guard let s = r[key]?.stringValue, !Utils.trim(s).isEmpty, s.utf16.count <= 256,
                  !["__proto__", "constructor", "prototype"].contains(s)
            else { return nil }
            return s
        }
        guard let source = id("sourceThreadId"), source != thread, let message = id("sourceMessageId"),
              let title = r["sourceTitle"]?.stringValue, !Utils.trim(title).isEmpty,
              let count = r["inheritedMessageCount"]?.numberValue,
              count >= 1, count <= 9_007_199_254_740_991, count == count.rounded()
        else { return nil }
        return BranchOrigin(
            sourceThreadId: source, sourceMessageId: message, sourceTitle: title, inheritedMessageCount: Int(count)
        )
    }

    static func readMessage(_ r: Progress.Raw) -> Message? {
        guard let id = r["id"]?.stringValue,
              let role = r["role"]?.stringValue.flatMap(Message.Role.init(rawValue:)),
              let content = r["content"]?.stringValue
        else { return nil }
        return Message(id: id, role: role, content: content)
    }
}

/// The Coach's threads, one copy for the whole app (so every window lists the same chats, SH-31),
/// saved after every change to `coach-chats.json` in the app's folder of Application Support, as an
/// array of thread records. The file is written on a background queue that keeps only the latest
/// save; `flush()` (called by the shell when the scene goes inactive) finishes it. `chats` changes
/// only when the listed chats do, so lists don't redraw while a reply is saved. A missing file is no
/// chats, and the file is only created by a change. If the file can't be read or written, changes
/// stay in memory for this run and a warning is logged without any chat text.
@MainActor @Observable final class ChatStore {
    static let shared = ChatStore(fileURL: ChatStore.defaultURL)

    nonisolated static let defaultURL: URL = StoreFiles.folder.appending(path: "coach-chats.json")

    /// Every thread, oldest first, including archived and untouched ones.
    private(set) var threads: [CoachChats.Thread] = []
    /// The listable chats, newest first.
    private(set) var chats: [CoachChats.Chat] = []
    /// nil keeps everything in memory: previews, or a file this run can't safely write.
    private let writer: StoreWriter<[CoachChats.Thread]>?

    private nonisolated static let logger = Logger(subsystem: "WSPPrep", category: "chats")
    private nonisolated static let warning = "Coach chat storage unavailable; changes remain in memory."

    init(fileURL: URL?) {
        guard let fileURL else {
            writer = nil
            return
        }
        let loaded = Self.load(fileURL)
        threads = loaded.threads
        chats = CoachChats.chatsFrom(loaded.threads.map(\.listing))
        writer = loaded.writable
            ? StoreWriter<[CoachChats.Thread]>(url: fileURL, logger: Self.logger, warning: Self.warning) { threads in
                try? JSONEncoder().encode(threads)
            }
            : nil
        // Once a file's left-out threads or messages are copied aside, what was kept is written at
        // once, so the next launch reads it whole instead of copying it aside again.
        if loaded.copied { writer?.save(threads) }
    }

    /// Writes any save still on its way. The shell calls it when the scene goes inactive or to the
    /// background, so nothing is lost when the app is suspended or quit.
    func flush() {
        writer?.flush()
    }

    func thread(_ id: String) -> CoachChats.Thread? {
        threads.first { $0.id == id }
    }

    /// Opens a new chat ("New Coach conversation", created and updated now), saved but not listed
    /// until it's used.
    @discardableResult
    func startThread(questionId: String? = nil) -> CoachChats.Thread {
        let now = CoachChats.stamp(Progress.now())
        let thread = CoachChats.Thread(
            id: UUID().uuidString.lowercased(), title: CoachChats.UNTITLED,
            createdAt: now, updatedAt: now, questionId: questionId
        )
        commit(threads + [thread])
        return thread
    }

    /// Changes a thread as it is now (a pin made elsewhere while a reply was on its way is kept). A
    /// new title or messages is activity, stamped now as `updatedAt`; pinning and archiving aren't.
    /// Its id and creation time never change. A deleted or erased thread stays gone. Save a reply
    /// once it's complete, not while it streams.
    func update(_ id: String, _ change: (inout CoachChats.Thread) -> Void) {
        guard let i = threads.firstIndex(where: { $0.id == id }) else { return }
        let was = threads[i]
        var next = was
        change(&next)
        next.id = was.id
        next.createdAt = was.createdAt
        // At least a millisecond after the last change, so a chat used the moment it was opened
        // isn't taken for an untouched one.
        let last = CoachChats.dateParse(.string(was.updatedAt)) ?? 0
        next.updatedAt = next.title != was.title || next.messages != was.messages
            ? CoachChats.stamp(max(Progress.now(), last + 1)) : was.updatedAt
        guard next != was else { return }
        var all = threads
        all[i] = next
        commit(all)
    }

    func delete(_ id: String) {
        guard thread(id) != nil else { return }
        commit(threads.filter { $0.id != id })
    }

    /// Erases every chat at once: nothing is listed from this moment on.
    func eraseAll() {
        commit([])
    }

    // MARK: Saving

    private func commit(_ next: [CoachChats.Thread]) {
        threads = next
        let listed = CoachChats.chatsFrom(next.map(\.listing))
        if listed != chats { chats = listed }
        writer?.save(next)
    }

    private struct Loaded {
        var threads: [CoachChats.Thread] = []
        var writable = true
        /// Copied aside for threads or messages that didn't read; the store then writes what it kept.
        var copied = false
    }

    /// Reads the saved file. A missing or empty one is no chats. One that can't be read stays
    /// untouched and this run stays in memory. One that isn't a list of records is moved aside
    /// first, and one with a thread or message that doesn't read (or a repeated thread) is copied
    /// aside, each under its own name, so the next save never loses the only copy.
    private static func load(_ url: URL) -> Loaded {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return Loaded() }
        guard let data = try? Data(contentsOf: url) else {
            Self.logger.warning("\(Self.warning, privacy: .public)")
            return Loaded(writable: false)
        }
        if data.isEmpty { return Loaded() }
        guard let records = Progress.parse(data)?.arrayValue else {
            let moved = StoreFiles.setAside(url, keepingOriginal: false)
            Self.logger.warning("\(Self.warning, privacy: .public)")
            return Loaded(writable: moved)
        }
        var seen = Set<String>()
        var threads: [CoachChats.Thread] = []
        var dropped = false
        for record in records {
            guard let thread = CoachChats.readThread(record), seen.insert(thread.id).inserted else {
                dropped = true
                continue
            }
            let messages = record["messages"]
            if thread.messages.count != (messages?.arrayValue?.count ?? 0) || (messages != nil && messages?.arrayValue == nil) {
                dropped = true
            }
            // A branch origin that doesn't read is left out too, so the file is copied aside first.
            if record["branchOrigin"] != nil && thread.branchOrigin == nil { dropped = true }
            threads.append(thread)
        }
        guard dropped else { return Loaded(threads: threads) }
        let copied = StoreFiles.setAside(url, keepingOriginal: true)
        if !copied { Self.logger.warning("\(Self.warning, privacy: .public)") }
        return Loaded(threads: threads, writable: copied, copied: copied)
    }
}
