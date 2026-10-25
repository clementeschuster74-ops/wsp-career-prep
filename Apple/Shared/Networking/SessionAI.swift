import Foundation

/// Calls the study-session tutor (server/session.ts) at `/api/session` (src/lib/sessionAI.ts).
/// Returns nil when AI isn't available (no gateway, offline, an error, a malformed or slow reply).
/// SessionView shows that as a failed reply with Retry, and with no gateway doesn't call at all
/// (owner decision 28: no scripted replies). Cancel a call by cancelling its task
/// (the web's `AbortSignal`); `APIClient` drops a reply that arrives after it.
///
/// No view: this is the route family only (SessionView and DrillPanel's inline session call it).
enum SessionAI {
    /// A line of the conversation so far, as the server reads it (`{ from, text }`).
    typealias Turn = Progress.Message

    static let path = "/api/session"
    /// The web's 30-second deadline for every session call (X-53).
    static let deadline: Duration = .seconds(30)

    // MARK: Reply

    /// One concept whose quick check the tutor just finished.
    struct Update: Codable, Hashable, Sendable {
        var concept: String
        var status: Syllabus.SessionStatus
    }

    struct SessionReply: Codable, Hashable, Sendable {
        var reply: String
        /// The concept id the tutor is on after this reply, or "done".
        var current: String
        var updates: [Update]
    }

    // MARK: Request

    struct Lesson: Codable, Hashable, Sendable {
        var title: String
        var intro: String
    }

    /// The drill the session was opened from.
    struct FromDrill: Codable, Hashable, Sendable {
        var number: String
        var q: String
        var score: Double
        var takeaway: String
    }

    /// A question from the bank attached to this turn, and whether the student has seen its answer.
    struct Attached: Codable, Hashable, Sendable {
        var number: String
        var q: String
        var a: String
        var answerShown: Bool
    }

    /// A text file the student attached to this message.
    struct File: Codable, Hashable, Sendable {
        var name: String
        var content: String
    }

    /// The web's `aiSession` body. `current`, `focus` and `fromDrill` always go out (null when
    /// nil), as the web sends them; `onCurrent`, `inline`, `attached`, `files` and `learner` (the
    /// student model, `Learner.learnerModel`, which every AI turn carries) are left out when nil, as
    /// `JSON.stringify` drops `undefined`.
    struct Request: Encodable, Sendable {
        var lesson: Lesson
        var syllabus: [Syllabus.SyllabusItem]
        var status: [String: Syllabus.SessionStatus]
        var current: String?
        var onCurrent: Int?
        var focus: Syllabus.SyllabusItem?
        /// The student's drill record on these concepts.
        var record: [Focus.ConceptRecord]
        var fromDrill: FromDrill?
        var inline: Bool?
        var history: [Turn]
        var text: String
        var attached: Attached?
        var files: [File]?
        var learner: OrderedJSON?

        init(
            lesson: Lesson,
            syllabus: [Syllabus.SyllabusItem],
            status: [String: Syllabus.SessionStatus],
            current: String?,
            onCurrent: Int? = nil,
            focus: Syllabus.SyllabusItem?,
            record: [Focus.ConceptRecord],
            fromDrill: FromDrill?,
            inline: Bool? = nil,
            history: [Turn],
            text: String,
            attached: Attached? = nil,
            files: [File]? = nil,
            learner: OrderedJSON? = nil
        ) {
            self.lesson = lesson
            self.syllabus = syllabus
            self.status = status
            self.current = current
            self.onCurrent = onCurrent
            self.focus = focus
            self.record = record
            self.fromDrill = fromDrill
            self.inline = inline
            self.history = history
            self.text = text
            self.attached = attached
            self.files = files
            self.learner = learner
        }

        /// The concept ids a reply may name: the syllabus, then the focus concept.
        var ids: [String] { syllabus.map(\.id) + (focus.map { [$0.id] } ?? []) }

        /// A syllabus item as the server reads it (`{ id, title, goal }`).
        private struct Item: Encodable {
            let id: String
            let title: String
            let goal: String
            init(_ item: Syllabus.SyllabusItem) {
                id = item.id
                title = item.title
                goal = item.goal
            }
        }

        private enum CodingKeys: String, CodingKey {
            case lesson, syllabus, status, current, onCurrent, focus, record, fromDrill, inline
            case history, text, attached, files, learner
        }

        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(lesson, forKey: .lesson)
            try c.encode(syllabus.map(Item.init), forKey: .syllabus)
            try c.encode(status, forKey: .status)
            // The server requires these keys, so nil goes out as null, not omitted.
            try c.encode(current, forKey: .current)
            try c.encodeIfPresent(onCurrent, forKey: .onCurrent)
            try c.encode(focus.map(Item.init), forKey: .focus)
            try c.encode(record, forKey: .record)
            try c.encode(fromDrill, forKey: .fromDrill)
            try c.encodeIfPresent(inline, forKey: .inline)
            try c.encode(history, forKey: .history)
            try c.encode(text, forKey: .text)
            try c.encodeIfPresent(attached, forKey: .attached)
            try c.encodeIfPresent(files, forKey: .files)
            try c.encodeIfPresent(learner, forKey: .learner)
        }
    }

    // MARK: Call

    /// One tutor turn. The reply may only name the request's concepts (or "done") with a known
    /// status; anything else is nil.
    static func aiSession(_ body: Request, client: APIClient = .shared) async -> SessionReply? {
        let value: AIReplies.JSONValue? = await client.post(path, body, timeout: deadline)
        return accept(value, AIReplies.sessionReply(body.ids))
    }

    /// The typed reply when `value` matches `schema` exactly, else nil (the web's `validReply`
    /// before any caller can use or save it).
    static func accept(_ value: AIReplies.JSONValue?, _ schema: AIReplies.ReplySchema) -> SessionReply? {
        guard let value, AIReplies.validReply(schema, value) else { return nil }
        return AIReplies.decode(SessionReply.self, from: value)
    }
}
