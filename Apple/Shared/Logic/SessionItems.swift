import Foundation

/// src/data/sessionItems.ts (FEATURES M-54). The AI Coach's Sessions, study and mock together: what's
/// in progress (newest first) and what's finished, each with where it stands and where it opens.
///
/// Layout: none. This is logic; SessionListsView (Features/Study) owns the iPhone and iPad/Mac
/// presentation of these lists, so nothing moves here.
enum SessionItems {
    enum Kind: String, Codable, CaseIterable, Hashable, Sendable {
        case study
        case mock
    }

    /// sessionItems.ts `SessionItem`: one session or mock still under way.
    struct SessionItem: Hashable, Sendable, Identifiable {
        let kind: Kind
        let id: String
        let title: String
        /// The next step: "Next: <concept>" or "Question 4 of 11".
        let next: String
        /// "2 of 10 understood" / "3 of 11 answered", and the share done.
        let progress: String
        let share: Double
        let at: Double
        /// Where it opens (the web's `to`: /sessions/<lesson> or /mock-interviews/<id>).
        let to: Route
    }

    /// sessionItems.ts `FinishedItem`: one finished session or mock.
    struct FinishedItem: Hashable, Sendable, Identifiable {
        let kind: Kind
        let id: String
        let title: String
        /// "8.3/10 · Oct 6" for a mock, "Oct 5" for a study session.
        let meta: String
        /// What opening it does, in words: "See feedback", "Open", "Review 2 shaky concepts".
        let action: String
        /// Shaky concepts left to review (a study session's).
        let shaky: Int
        let at: Double
        let to: Route
    }

    /// Every study session in the curriculum, topic by topic (the web's `LESSONS`).
    static func lessons(in catalog: Catalog) -> [Lesson] {
        catalog.chapters.flatMap { $0.sections.flatMap(\.lessons) }
    }

    /// sessionItems.ts `LESSON_COUNT`.
    static func LESSON_COUNT(in catalog: Catalog) -> Int { lessons(in: catalog).count }

    /// Both lists for the role, each newest first (ties keep study before mock, as pushed). `now`
    /// is when "Today" is, as relativeDay's default.
    static func sessionItems(
        _ progress: Progress.State, _ role: String, now: Double = Progress.now(), in catalog: Catalog
    ) -> (inProgress: [SessionItem], finished: [FinishedItem]) {
        var inProgress: [SessionItem] = []
        var finished: [FinishedItem] = []
        for lesson in lessons(in: catalog) {
            let status = SessionStatus.sessionStatus(lesson, progress, in: catalog)
            if status == .notStarted { continue }
            let p = SessionStatus.sessionProgress(lesson.id, progress, in: catalog)
            let to = Route.studySession(lesson: lesson.id)
            if status == .inProgress {
                inProgress.append(SessionItem(
                    kind: .study, id: lesson.id, title: lesson.title,
                    next: p.current.map { "Next: \($0.title)" } ?? "All concepts checked",
                    progress: "\(p.understood) of \(p.syllabus.count) understood",
                    share: Double(p.understood) / Double(max(p.syllabus.count, 1)),
                    at: p.last, to: to
                ))
            } else {
                finished.append(FinishedItem(
                    kind: .study, id: lesson.id, title: lesson.title,
                    meta: Utils.relativeDay(p.last, now),
                    action: p.shaky > 0 ? "Review \(p.shaky) shaky concept\(p.shaky == 1 ? "" : "s")" : "Open",
                    shaky: p.shaky,
                    at: p.last, to: to
                ))
            }
        }
        for m in Progress.mocksByDate(progress) where m.role == role {
            let answers = m.rounds.flatMap(\.answers)
            let total = totalQuestions(m.setup)
            let title = Progress.mockTitle(m)
            let to = Route.mock(id: m.id)
            if !m.done {
                inProgress.append(SessionItem(
                    kind: .mock, id: m.id, title: title,
                    next: "Question \(min(answers.count + 1, total)) of \(total)",
                    progress: "\(answers.count) of \(total) answered",
                    share: Double(answers.count) / Double(total),
                    at: m.updatedAt, to: to
                ))
            } else {
                let avg = Mock.average(answers.map(\.score))
                finished.append(FinishedItem(
                    kind: .mock, id: m.id, title: title,
                    meta: "\(avg.map { "\(Mock.outOf($0)) · " } ?? "")\(Utils.relativeDay(m.updatedAt, now))",
                    action: "See feedback",
                    shaky: 0,
                    at: m.updatedAt, to: to
                ))
            }
        }
        return (inProgress.stableSorted { $0.at > $1.at }, finished.stableSorted { $0.at > $1.at })
    }

    /// How many questions a mock asks in all (mock.ts `shapeOf`: rounds × per round), through the
    /// app's own stored-setup reading (`Mock.Setup(_:)`). A stored length the web doesn't know throws
    /// on the web and blanks the whole list; here it reads as the default setup's length instead.
    static func totalQuestions(_ setup: Progress.MockInterview.Setup) -> Int {
        let shape = Mock.shapeOf(Mock.Setup(setup))
        return shape.rounds * shape.perRound
    }
}
