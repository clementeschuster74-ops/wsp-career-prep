import Foundation
import os

/// Coach's saved chats on this device (resume-builder/app/app.js `coachArchive`,
/// `serializeCoachArchive`; coach-storage.mjs): one archive per resume in the web's version 2
/// shape (`{version, activeId, chats}`), all in resume-coach-chats.json beside the library. A file
/// that can't be read is set aside, untouched, and chats start empty.
@MainActor
final class ResumeChatStore {
    static let shared = ResumeChatStore(folder: StoreFiles.folder)

    /// coach-storage.mjs's limit on one resume's archive, in characters.
    static let limit = 1_500_000

    private var archives: [String: JSONValue] = [:]
    private let writer: StoreWriter<JSONValue>?

    private nonisolated static let logger = Logger(subsystem: "WSPPrep", category: "resume-chats")

    /// `folder` nil keeps the chats in memory (tests).
    init(folder: URL?) {
        let url = folder?.appending(path: "resume-coach-chats.json")
        writer = url.map {
            StoreWriter(url: $0, logger: Self.logger, warning: "Coach chat storage unavailable; chats remain in memory.") { $0.encoded() }
        }
        guard let url, FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        if let saved = (try? Data(contentsOf: url)).flatMap(JSONValue.decoded)?.fields {
            archives = saved
        } else {
            _ = StoreFiles.setAside(url, keepingOriginal: false)
        }
    }

    func archive(_ resumeID: String) -> JSONValue? { archives[resumeID] }

    func save(_ resumeID: String, _ archive: JSONValue) {
        archives[resumeID] = archive
        writer?.save(.object(archives))
    }

    /// Writes any save still on its way (the shell's scene-phase flush).
    func flush() { writer?.flush() }

    /// Delete resume removes its chats too.
    func remove(_ resumeID: String) {
        guard archives[resumeID] != nil else { return }
        archives[resumeID] = nil
        writer?.save(.object(archives))
    }
}

extension ResumeCoach {
    /// One saved conversation (`newCoachConversation`), with the web's fields this app doesn't use
    /// kept as they were.
    struct Chat: Identifiable, Equatable {
        var id: String
        var createdAt: String
        var updatedAt: String
        var title: String?
        var messages: [Message]
        var draft: String
        var extra: [String: JSONValue] = [:]

        @MainActor static func new() -> Chat {
            let now = ResumeLibrary.now()
            return Chat(id: ResumeLibrary.uid("chat"), createdAt: now, updatedAt: now, title: nil, messages: [], draft: "")
        }

        /// A saved chat, or nil when it breaks the web's rules (`coachArchive`'s checks).
        @MainActor init?(_ json: JSONValue) {
            guard var fields = json.fields, let id = fields["id"]?.textValue, let draft = fields["draft"]?.textValue,
                  let list = fields["messages"]?.items
            else { return nil }
            let messages = list.compactMap { Message($0) }
            guard messages.count == list.count else { return nil }
            let now = ResumeLibrary.now()
            self.init(id: id, createdAt: fields["createdAt"]?.textValue ?? now, updatedAt: fields["updatedAt"]?.textValue ?? now,
                      title: fields["title"]?.textValue, messages: messages, draft: draft)
            for key in ["id", "createdAt", "updatedAt", "title", "messages", "draft", "status", "retryApplyAutomatically"] {
                fields[key] = nil
            }
            extra = fields
        }

        init(id: String, createdAt: String, updatedAt: String, title: String?, messages: [Message], draft: String) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.title = title
            self.messages = messages
            self.draft = draft
        }

        var stored: JSONValue {
            var fields = extra
            fields["id"] = .string(id)
            fields["createdAt"] = .string(createdAt)
            fields["updatedAt"] = .string(updatedAt)
            if let title { fields["title"] = .string(title) }
            fields["messages"] = .array(messages.map(\.stored))
            fields["draft"] = .string(draft)
            return .object(fields)
        }

        /// `coachConversationTitle`: its name, else its first message cut at a word, else "New chat".
        var displayTitle: String {
            if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, title.count <= 60 { return title }
            let text = (messages.first { $0.role == "user" }?.content ?? "")
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !text.isEmpty else { return "New chat" }
            guard text.count > 48 else { return text }
            let cut = String(text.prefix(48))
            let word = cut.range(of: "\\s+\\S*$", options: .regularExpression).map { String(cut[..<$0.lowerBound]) } ?? cut
            return "\(word)…"
        }
    }

    /// A resume's saved chats as `coachArchive` reads them.
    enum Saved: Equatable {
        /// None saved, or the history was deleted.
        case empty
        /// Saved chats that break the web's rules, left as they are.
        case unreadable
        case chats([Chat], activeID: String)
    }

    static func saved(_ archive: JSONValue?) -> Saved {
        guard let archive else { return .empty }
        if archive["deleted"]?.flagValue == true { return .empty }
        guard archive["version"]?.integerValue == 2, let list = archive["chats"]?.items, !list.isEmpty else { return .unreadable }
        let chats = list.compactMap { Chat($0) }
        guard chats.count == list.count, Set(chats.map(\.id)).count == chats.count else { return .unreadable }
        let active = archive.text("activeId")
        return .chats(chats, activeID: chats.contains { $0.id == active } ? active : chats[0].id)
    }
}

extension ResumeCoach.Message {
    private static let known = ["role", "content", "focus", "context", "proposal", "excludedChanges", "applied",
                                "appliedChangeIds", "appliedRevision", "appliedChange", "reviewRejected"]

    /// A saved message: a user or assistant message with text content.
    init?(_ json: JSONValue) {
        guard let role = json["role"]?.textValue, role == "user" || role == "assistant",
              let content = json["content"]?.textValue
        else { return nil }
        self.init(role: role, content: content, focus: json["focus"], context: json["context"], proposal: json["proposal"])
        excluded = (json["excludedChanges"]?.items ?? []).compactMap(\.textValue)
        applied = json["applied"]?.flagValue == true
        appliedChangeIDs = (json["appliedChangeIds"]?.items ?? []).compactMap(\.textValue)
        appliedRevision = json["appliedRevision"]?.integerValue
        appliedChange = json["appliedChange"]
        reviewRejected = json["reviewRejected"]?.flagValue == true
        var rest = json.fields ?? [:]
        for key in Self.known { rest[key] = nil }
        extra = rest
    }

    /// The message as the web saves it.
    var stored: JSONValue {
        var fields = extra
        fields["role"] = .string(role)
        fields["content"] = .string(content)
        if let focus { fields["focus"] = focus }
        if let context { fields["context"] = context }
        if let proposal {
            fields["proposal"] = proposal
            fields["excludedChanges"] = .array(excluded.map(JSONValue.string))
        }
        if applied {
            fields["applied"] = .bool(true)
            fields["appliedChangeIds"] = .array(appliedChangeIDs.map(JSONValue.string))
            if let appliedRevision { fields["appliedRevision"] = .number(Double(appliedRevision)) }
            if let appliedChange { fields["appliedChange"] = appliedChange }
        }
        if reviewRejected { fields["reviewRejected"] = .bool(true) }
        return .object(fields)
    }
}
