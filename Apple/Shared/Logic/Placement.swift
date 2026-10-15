import Foundation

/// The placement test (src/data/placement.ts, docs/CURRENT_STATE.md): about 50 questions from the
/// role's list, one answer each, scored like a drill. Only questions labelled as quick placement
/// items are used (`Catalog.placement`): answerable aloud in about 2 minutes and scored on their
/// key points. Pure logic, no UI: PlacementTestView and StudyPlanView present it.
enum Placement {
    static let TEST_SIZE = 50
    /// The countdown on each question: a pace, never a cut-off.
    static let SECONDS_PER_QUESTION = 90

    typealias Drills = [String: Progress.DrillRecord]

    /// A drill verdict as a test result: ready is right, almost is partly right, the rest wrong.
    static func resultOf(_ v: Drill.Verdict) -> PlanSchema.TestResult {
        v == .ready ? .right : v == .almost ? .partly : .wrong
    }

    private static func rank(_ d: Difficulty) -> Int {
        switch d {
        case .easy: 0
        case .medium: 1
        case .hard: 2
        }
    }

    private static let SPREAD: [Difficulty] = [.easy, .medium, .hard, .medium]

    /// `n` of a pool, one at a time: questions not drilled yet first, then the difficulty next in
    /// the easy, medium, hard spread, then ones testing a concept no earlier pick tests; ties by
    /// number (the pool's order: the first best wins).
    private static func pick(
        _ pool: [Question], _ n: Int, _ drills: Drills, _ tested: inout Set<String>, in catalog: Catalog
    ) -> [Question] {
        var left = pool
        var out: [Question] = []
        while out.count < n, !left.isEmpty {
            let want = SPREAD[out.count % SPREAD.count]
            func value(_ x: Question) -> Int {
                (Progress.lastScore(drills[x.id]) == nil ? 4 : 0)
                    + (x.difficulty == want ? 2 : 0)
                    + (Focus.conceptsOf(x, in: catalog).contains { !tested.contains($0) } ? 1 : 0)
            }
            var best = 0
            var bestValue = value(left[0])
            for i in left.indices.dropFirst() {
                let v = value(left[i])
                if v > bestValue { best = i; bestValue = v }
            }
            let chosen = left.remove(at: best)
            out.append(chosen)
            tested.formUnion(Focus.conceptsOf(chosen, in: catalog))
        }
        return out
    }

    /// The test for a role, as question ids in the order asked: each topic's share in proportion to
    /// its list (always-asked counted double), at least 2; about two thirds always-asked within a
    /// topic. Topics take turns, easier questions first within each. The same progress always gives
    /// the same test.
    static func selectTest(_ role: String, _ drills: Drills, _ size: Int = TEST_SIZE, in catalog: Catalog) -> [String] {
        let isQuick = { (x: Question) in catalog.placement.contains(x.number) }
        let topics = Relevance.yourList(role, "focused", in: catalog)
            .map { (must: $0.always.filter(isQuick), extra: $0.usually.filter(isQuick)) }
            .filter { $0.must.count + $0.extra.count > 0 }
        let room = topics.map { $0.must.count + $0.extra.count }
        let weight = topics.map { 2 * $0.must.count + $0.extra.count }
        let total = weight.reduce(0, +)
        var quota = room.map { min(2, $0) }
        // Same floating-point operations, in the same order, as the web's gap.
        func gap(_ i: Int) -> Double { Double(weight[i]) / Double(total) * Double(size) - Double(quota[i]) }
        var left = size - quota.reduce(0, +)
        while left > 0 {
            // The topic furthest below its fair share that still has questions.
            var best = -1
            for i in topics.indices where quota[i] < room[i] && (best < 0 || gap(i) > gap(best)) {
                best = i
            }
            if best < 0 { break }
            quota[best] += 1
            left -= 1
        }
        var tested = Set<String>()
        var perTopic: [[Question]] = []
        for (i, t) in topics.enumerated() {
            let twoThirds = Int((Double(quota[i] * 2) / 3).rounded(.toNearestOrAwayFromZero))
            let must = min(t.must.count, max(quota[i] - t.extra.count, twoThirds))
            let chosen = pick(t.must, must, drills, &tested, in: catalog)
                + pick(t.extra, quota[i] - must, drills, &tested, in: catalog)
            perTopic.append(chosen.stableSorted { rank($0.difficulty) < rank($1.difficulty) })
        }
        var order: [String] = []
        var round = 0
        while perTopic.contains(where: { round < $0.count }) {
            for list in perTopic where round < list.count { order.append(list[round].id) }
            round += 1
        }
        return order
    }

    struct TestItem: Hashable, Sendable {
        var question: Question
        var topic: String
        /// How its answer went, once it's scored (the first drill since the test started).
        var result: PlanSchema.TestResult?
        /// Dropped: the topic's first two answers were both wrong, so it needs studying, not more
        /// testing.
        var dropped: Bool
    }

    /// The test's questions with their results. Ids the bank doesn't have are left out.
    static func testItems(_ test: Progress.Placement, _ drills: Drills, in catalog: Catalog) -> [TestItem] {
        let items: [TestItem] = test.items.compactMap { id in
            guard let question = catalog.question(id: id), let topic = catalog.topic(of: question) else { return nil }
            let answer = drills[id]?.attempts?.first { $0.at >= test.startedAt }
            return TestItem(question: question, topic: topic, result: answer.map { resultOf($0.verdict) }, dropped: false)
        }
        let stopped = Set(uniqueTopics(items).filter { topic in
            let mine = items.filter { $0.topic == topic }
            return mine.count >= 2 && mine[0].result == .wrong && mine[1].result == .wrong
        })
        return items.map { item in
            var out = item
            out.dropped = item.result == nil && stopped.contains(item.topic)
            return out
        }
    }

    /// One topic's tally on the test.
    struct TestTopic: Hashable, Sendable {
        var topic: String
        var right: Int
        var partly: Int
        var wrong: Int
        var stopped: Bool
    }

    /// Right, partly right and wrong for each topic, in the test's order, and whether it stopped early.
    static func testTopics(_ items: [TestItem]) -> [TestTopic] {
        uniqueTopics(items).map { topic in
            let mine = items.filter { $0.topic == topic }
            func n(_ r: PlanSchema.TestResult) -> Int { mine.filter { $0.result == r }.count }
            return TestTopic(
                topic: topic, right: n(.right), partly: n(.partly), wrong: n(.wrong),
                stopped: mine.contains { $0.dropped }
            )
        }
    }

    /// Topics in first-seen order (`[...new Set(items.map((i) => i.topic))]`).
    private static func uniqueTopics(_ items: [TestItem]) -> [String] {
        var seen = Set<String>()
        return items.map(\.topic).filter { seen.insert($0).inserted }
    }
}
