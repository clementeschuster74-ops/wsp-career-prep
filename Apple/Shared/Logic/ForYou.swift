import Foundation

/// src/data/forYou.ts (FEATURES C-25). The few study sessions to concentrate on, ahead of the whole
/// library: ones teaching the student's weak spots, ones they've started, then unstarted ones that
/// teach the most of their list (see Relevance.sessionCoverage). The cards don't say which kind
/// they are. Pure logic: the "For you" rows themselves are drawn by Features/Study/SessionListsView.
enum ForYou {
    /// One suggested session and the topic (`Chapter.name`) it belongs to.
    struct Pick: Hashable, Sendable {
        let lesson: Lesson
        let chapter: String
    }

    /// Every session of the curriculum with its topic, in curriculum order (the web's `ALL`).
    static func all(in catalog: Catalog) -> [Pick] {
        catalog.chapters.flatMap { chapter in
            chapter.sections.flatMap { section in section.lessons.map { Pick(lesson: $0, chapter: chapter.name) } }
        }
    }

    /// `forYouSessions(role, progress, weak, limit)`. `weak` is the web's `useWeakLessons` record:
    /// lesson id to the titles of the weak concepts it teaches.
    static func forYouSessions(
        _ role: String,
        _ progress: Progress.State,
        _ weak: [String: [String]],
        _ limit: Int = 4,
        in catalog: Catalog
    ) -> [Pick] {
        let all = Self.all(in: catalog)
        let status = { (l: Lesson) in SessionStatus.sessionStatus(l, progress, in: catalog) }
        // Candidates of each kind, in order: teaches your weak spots (the most first), started and
        // not done (as each card's status shows it), then not started and teaching the most of your
        // list: the largest share of its syllabus on the list (always-asked concepts counting
        // double), then the most.
        let weakCount = { (id: String) in weak[id]?.count ?? 0 }
        let weakOnes = all.filter { weakCount($0.lesson.id) > 0 }
            .stableSorted { weakCount($0.lesson.id) > weakCount($1.lesson.id) }
        let continuing = all.filter { status($0.lesson) == .inProgress }
        let coverage = Relevance.sessionCoverage(role, in: catalog)
        let points = { (id: String) -> Double in
            Double(2 * (coverage[id]?.always ?? 0) + (coverage[id]?.usually ?? 0))
        }
        // Listed sessions are in `coverage`, which only holds sessions with a non-empty syllabus.
        let share = { (id: String) -> Double in points(id) / Double(2 * (coverage[id]?.total ?? 0)) }
        let listed = all.filter { coverage[$0.lesson.id] != nil && status($0.lesson) == .notStarted }
            .stableSorted { a, b in
                let (sa, sb) = (share(a.lesson.id), share(b.lesson.id))
                return sa != sb ? sa > sb : points(a.lesson.id) > points(b.lesson.id)
            }
        // Each kind gets a share (2 weak, 1 continue, 1 from your list), then spare slots go in that
        // order.
        var picks: [Pick] = []
        let add = { (p: Pick) in
            if picks.count < limit && !picks.contains(where: { $0.lesson.id == p.lesson.id }) { picks.append(p) }
        }
        weakOnes.prefix(2).forEach(add)
        continuing.prefix(1).forEach(add)
        listed.prefix(1).forEach(add)
        (weakOnes + continuing + listed).forEach(add)
        return picks
    }

    /// The same, from `WeakLessons.useWeakLessons`'s ordered list (only the counts matter here).
    static func forYouSessions(
        _ role: String,
        _ progress: Progress.State,
        _ weak: [WeakLessons.Entry],
        _ limit: Int = 4,
        in catalog: Catalog
    ) -> [Pick] {
        let byLesson = Dictionary(weak.map { ($0.lesson, $0.concepts) }, uniquingKeysWith: { first, _ in first })
        return forYouSessions(role, progress, byLesson, limit, in: catalog)
    }
}
