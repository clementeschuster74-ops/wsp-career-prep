import Foundation

/// src/data/sessionStatus.ts. A study session's status and where the student is in it, from what
/// they have done in it (FEATURES S-08), and the library's Status filter options.
enum SessionStatus {
    /// lessons.ts `LessonStatus` (re-exported by curriculum.ts).
    enum LessonStatus: String, Codable, CaseIterable, Hashable, Sendable {
        case notStarted = "not-started"
        case inProgress = "in-progress"
        case complete
    }

    /// A study session's status: done once every concept in its syllabus is understood, in progress
    /// once they've started (a concept checked, or a conversation), otherwise the lesson's own
    /// status. The bundled lessons carry no status of their own: the web gives every one the
    /// default, not started, so that is the fallback here.
    static func sessionStatus(_ lesson: Lesson, _ progress: Progress.State, in catalog: Catalog) -> LessonStatus {
        let items = Syllabus.syllabusFor(lesson.id, in: catalog)
        let marks = progress.sessions[lesson.id] ?? [:]
        let understood = items.filter { marks[$0.id]?.status == .understood }.count
        if !items.isEmpty && understood == items.count { return .complete }
        if !marks.isEmpty || progress.conversations.values.contains(where: { $0.lessonId == lesson.id }) { return .inProgress }
        return .notStarted
    }

    /// `sessionProgress`'s result.
    struct SessionProgress: Hashable, Sendable {
        let syllabus: [Syllabus.SyllabusItem]
        let marks: [String: Progress.SessionMark]
        /// Most recent first.
        let conversations: [Progress.Conversation]
        let understood: Int
        let shaky: Int
        /// The concept it's on: the latest conversation's, else the first not yet understood.
        let current: Syllabus.SyllabusItem?
        /// When they last studied it (ms), 0 when never.
        let last: Double
    }

    /// Where the student is in a session: how many of its concepts are understood or shaky, the
    /// concept it's on (the latest conversation's, else the first not yet understood), and when
    /// they last studied it.
    static func sessionProgress(_ lessonId: String, _ progress: Progress.State, in catalog: Catalog) -> SessionProgress {
        let syllabus = Syllabus.syllabusFor(lessonId, in: catalog)
        let marks = progress.sessions[lessonId] ?? [:]
        let conversations = Progress.conversationsFor(progress, lessonId)
        let count = { (status: Syllabus.SessionStatus) in syllabus.filter { marks[$0.id]?.status == status }.count }
        let latest = conversations.first?.current
        let current = syllabus.first(where: { latest != nil && $0.id == latest })
            ?? syllabus.first(where: { marks[$0.id]?.status != .understood })
        let times = marks.values.map(\.at) + conversations.map(\.updatedAt)
        return SessionProgress(
            syllabus: syllabus,
            marks: marks,
            conversations: conversations,
            understood: count(.understood),
            shaky: count(.shaky),
            current: current,
            last: max(0, times.max() ?? 0)
        )
    }

    /// The library's Status filter (in the Filters menu on All sessions).
    static let SESSION_STATUSES: [QuestionMeta.Option<LessonStatus>] = [
        QuestionMeta.Option(id: .inProgress, label: "In progress"),
        QuestionMeta.Option(id: .notStarted, label: "Not started"),
        QuestionMeta.Option(id: .complete, label: "Done"),
    ]
}
