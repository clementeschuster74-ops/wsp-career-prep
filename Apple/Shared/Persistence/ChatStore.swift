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

    /// A Coach thread, with the Coach's own record keys (`createdAt` and `updatedAt` are ISO 8601
    /// strings, as the Coach stores them). `questionId` is set on a chat about one bank question.
    struct Thread: Codable, Hashable, Sendable, Identifiable {
        var id: String
        var title: String
        var createdAt: String
        var updatedAt: String
        var pinned = false
        var archived = false
        var questionId: String?
        var messages: [Message] = []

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
            messages: (r["messages"]?.arrayValue ?? []).compactMap(readMessage)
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
/// saved after every change to `Application Support/coach-chats.json` as an array of thread records.
/// `chats` changes only when the listed chats do, so lists don't redraw while a reply is saved. A
/// missing file is no chats, and the file is only created by a change. If the file can't be read or
/// written, changes stay in memory for this run and a warning is logged without any chat text.
@MainActor @Observable final class ChatStore {
    static let shared = ChatStore(fileURL: ChatStore.defaultURL)

    nonisolated static let defaultURL: URL = .applicationSupportDirectory.appending(path: "coach-chats.json")

    /// Every thread, oldest first, including archived and untouched ones.
    private(set) var threads: [CoachChats.Thread] = []
    /// The listable chats, newest first.
    private(set) var chats: [CoachChats.Chat] = []
    @ObservationIgnored private var memoryOnly = false
    @ObservationIgnored private var warned = false
    /// nil keeps everything in memory (previews).
    private let url: URL?

    private static let logger = Logger(subsystem: "WSPPrep", category: "chats")

    init(fileURL: URL?) {
        url = fileURL
        load()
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
        save()
    }

    private func save() {
        guard let url, !memoryOnly else { return }
        do {
            let data = try JSONEncoder().encode(threads)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch {
            // After a failed write, keep this run's changes in memory rather than overwrite the file later.
            memoryOnly = true
            unavailable()
        }
    }

    /// Reads the saved file. A missing or empty one is no chats. One that can't be read stays
    /// untouched (changes stay in memory); one that isn't a list of records is moved aside first.
    private func load() {
        guard let url, FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            memoryOnly = true
            unavailable()
            return
        }
        if data.isEmpty { return }
        guard let records = Progress.parse(data)?.arrayValue else {
            let aside = url.deletingPathExtension().appendingPathExtension("unreadable.json")
            do {
                if FileManager.default.fileExists(atPath: aside.path(percentEncoded: false)) {
                    try FileManager.default.removeItem(at: aside)
                }
                try FileManager.default.moveItem(at: url, to: aside)
            } catch {
                memoryOnly = true
            }
            unavailable()
            return
        }
        var seen = Set<String>()
        threads = records.compactMap(CoachChats.readThread).filter { seen.insert($0.id).inserted }
        chats = CoachChats.chatsFrom(threads.map(\.listing))
    }

    private func unavailable() {
        if !warned { Self.logger.warning("Coach chat storage unavailable; changes remain in memory.") }
        warned = true
    }
}
