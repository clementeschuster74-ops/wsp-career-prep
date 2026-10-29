import Foundation

/// The path to ready (src/data/path.ts, from Scott's version, docs/unified-version-plan.md N2): a
/// role's readiness laid out as five stages in a suggested order. Nothing new is measured: the
/// stages split the readiness rule exactly, so every stage done is ready.
///   1. Your Story          the always-asked behavioral questions, and "Why [role]?" (Behavioral)
///   2. Core Technicals     every always-asked question drilled, none Shaky (Technical)
///   3. Depth               90% of the often-asked ones drilled, the average near Nailed It (Technical)
///   4. Behavioral Stories  the four stories and the role's signature piece (Behavioral)
///   5. Mock Interviews     three mocks passed: behavioral, technical, final round (Behavioral)
/// The order is a suggestion: any stage can be worked on, and "you are here" is the first one not
/// done. Results show as bands, never numbers (N7).
///
/// Named `ReadyPath` (the web's `path.ts`) so it doesn't shadow SwiftUI's `Path`.
enum ReadyPath {
    /// Home, where a stage's drills return by default, and Path (`PAGE_PATH`, `PATH_PATH`).
    static let HOME = "/home"
    static let PATH = "/path"

    enum StageId: String, CaseIterable, Hashable, Sendable {
        case story, core, depth, stories, mocks
    }

    static let STAGE_IDS = StageId.allCases

    struct Stage: Hashable, Sendable {
        var id: StageId
        var name: String
        /// The pass bar, in a few words; empty for a stage whose steps say it all.
        var about: String
        var done: Bool
        /// How far along, 0 to 1.
        var fill: Double
        /// Where it stands ("12 of 26 drilled"), in words.
        var status: String
        /// The same count as numbers (the map's "64/117"), and how many of it are Shaky.
        var have: Int
        var total: Int
        var shaky: Int
    }

    private static func drilled(_ x: Question, _ drills: Readiness.Drills) -> Bool {
        Progress.lastScore(drills[x.id]) != nil
    }

    private static func shaky(_ x: Question, _ drills: Readiness.Drills) -> Bool {
        Progress.scoreBandOf(drills[x.id]) == .shaky
    }

    static func stages(_ r: Readiness.Report, _ drills: Readiness.Drills) -> [Stage] {
        func group(_ g: Behavioral.MilestoneGroup) -> [Behavioral.Milestone] { r.behavioral.milestones.filter { $0.group == g } }
        func count(_ ms: [Behavioral.Milestone]) -> Int { ms.filter(\.done).count }
        let always = r.card.topics.flatMap(\.always)
        let usually = r.card.topics.flatMap(\.usually)

        let story = group(.story)
        let stories = group(.stories) + group(.piece)
        let mocks = group(.mock)

        let alwaysDrilled = always.filter { drilled($0, drills) }.count
        let alwaysShaky = always.filter { shaky($0, drills) }.count
        let solid = alwaysDrilled - alwaysShaky

        let needed = Int((Readiness.TOP_USUALLY * Double(usually.count)).rounded(.up))
        let usuallyDrilled = usually.filter { drilled($0, drills) }.count
        let strength = r.technical.strength
        let depthParts: [Double] = [
            needed > 0 ? Double(min(usuallyDrilled, needed)) / Double(needed) : 1,
            usually.isEmpty ? 1 : min(1, (strength ?? 0) / Readiness.GOAL_AVERAGE),
        ]
        func fill(_ have: Int, _ of: Int) -> Double { of > 0 ? Double(have) / Double(of) : 1 }
        func of(_ have: Int, _ need: Int, _ what: String) -> String { "\(have) of \(need) \(what)" }
        return [
            Stage(
                id: .story, name: "Your Story",
                about: "",
                done: count(story) == story.count, fill: fill(count(story), story.count),
                status: of(count(story), story.count, "done"),
                have: count(story), total: story.count, shaky: 0
            ),
            Stage(
                id: .core, name: "Core Technicals",
                about: "None left Shaky",
                done: solid == always.count, fill: fill(solid, always.count),
                status: of(alwaysDrilled, always.count, "drilled") + (alwaysShaky > 0 ? " · \(alwaysShaky) Shaky" : ""),
                have: alwaysDrilled, total: always.count, shaky: alwaysShaky
            ),
            Stage(
                id: .depth, name: "Depth",
                about: "Average near Nailed It",
                done: usuallyDrilled >= needed && (strength ?? 0) >= Readiness.GOAL_AVERAGE,
                fill: depthParts.reduce(0, +) / Double(depthParts.count),
                status: of(min(usuallyDrilled, needed), needed, "drilled")
                    + (strength == nil || usuallyDrilled == 0 ? "" : " · average \(QuestionMeta.bandLabel(strength))"),
                have: min(usuallyDrilled, needed), total: needed, shaky: 0
            ),
            Stage(
                id: .stories, name: "Behavioral Stories",
                about: "",
                done: count(stories) == stories.count, fill: fill(count(stories), stories.count),
                status: of(count(stories), stories.count, "done"),
                have: count(stories), total: stories.count, shaky: 0
            ),
            Stage(
                id: .mocks, name: "Mock Interviews",
                about: "Almost There or better",
                done: count(mocks) == mocks.count, fill: fill(count(mocks), mocks.count),
                status: of(count(mocks), mocks.count, "passed"),
                have: count(mocks), total: mocks.count, shaky: 0
            ),
        ]
    }

    /// The stage to work on now: the first one not done, or none once ready.
    static func currentStage(_ xs: [Stage]) -> Stage? {
        xs.first { !$0.done }
    }

    /// Where the whole path stands, in words, by how many stages are done (Scott's, 2026-10-23).
    static let STANDING = [
        "Just getting started", "Off to a good start", "Building momentum", "Getting there", "Almost ready", "Interview ready",
    ]
    static func standing(_ xs: [Stage]) -> String { STANDING[min(STANDING.count - 1, xs.filter(\.done).count)] }

    /// Where an item opens: a sealed drill that picks up where it left off, or a mock interview
    /// (the suggested interview's id, or Mock interviews' own page without one).
    enum Target: Hashable, Sendable {
        case drill(DrillLink)
        case mock(start: String?)
    }

    /// An item on a stage's checklist: what it is, where it stands (`detail`, the checklist's right
    /// side), what's left to do on it in words (`task`, for Up next: "Redo your 3 Shaky
    /// questions"), where it opens (`target`, and `to`, the web's address for it), and whether it's
    /// done.
    struct Item: Hashable, Sendable {
        var id: String
        var title: String
        var detail: String
        var task: String
        var to: String
        var target: Target
        var done: Bool
        /// A single question's band, shown as its icon where there's room for no words.
        var band: QuestionMeta.ScoreBand? = nil
        /// The questions still to get right, by number: what a mock on it asks (Home's next step).
        /// None for a mock interview.
        var numbers: [String] = []
    }

    /// Everything a stage is made of, as a checklist that adds up to it, in the role's order:
    ///   Your Story          its questions
    ///   Core Technicals     a category each, its always-asked questions
    ///   Depth               a category each, its often-asked questions, then the average
    ///   Behavioral Stories  the four stories and the signature piece, a question each
    ///   Mock Interviews     the three mocks to pass (`mockStart` names the suggested interview for
    ///                       each kind, which opens at its setup)
    /// Each opens exactly what it counts, as a sealed drill that picks up where it left off and
    /// returns to `home`, the page it was opened from (Home, or Your path).
    static func stageItems(
        _ stage: StageId,
        _ r: Readiness.Report,
        _ drills: Readiness.Drills,
        mockStart: [Behavioral.MockKind: String] = [:],
        home: String = HOME,
        in catalog: Catalog
    ) -> [Item] {
        func group(_ g: Behavioral.MilestoneGroup) -> [Behavioral.Milestone] { r.behavioral.milestones.filter { $0.group == g } }
        func band(_ x: Question) -> QuestionMeta.ScoreBand { Progress.scoreBandOf(drills[x.id]) }
        func qs(_ k: Int) -> String { "\(k) \(k == 1 ? "question" : "questions")" }
        func drill(_ set: DrillSet, _ number: String) -> (to: String, target: Target) {
            let link = DrillLink(set: set, number: number, from: home)
            return (link.url, .drill(link))
        }
        func question(_ m: Behavioral.Milestone) -> Item {
            let number = m.number ?? ""
            let score = Progress.lastScore(drills[catalog.question(number: number)?.id ?? ""]).map(Double.init)
            let open = drill(m.group == .story ? .story : .stories, number)
            return Item(
                id: m.id, title: m.name, detail: QuestionMeta.bandLabel(score),
                // Done once it's Nailed It
                task: score == nil ? "Answer it for the first time" : "Get it to Nailed It (last time: \(QuestionMeta.bandLabel(score)))",
                to: open.to, target: open.target, done: m.done,
                band: QuestionMeta.bandOf(score), numbers: m.done ? [] : [number]
            )
        }
        switch stage {
        case .story:
            return group(.story).map(question)
        case .stories:
            return (group(.stories) + group(.piece)).map(question)
        case .core:
            return r.card.topics.flatMap { t -> [Item] in
                let always = t.always
                guard let start = DrillOrder.tierStart(always, drills) else { return [] }
                let fresh = always.filter { band($0) == .none }.count
                let shaky = always.filter { band($0) == .shaky }.count
                let drilled = always.count - fresh
                let open = drill(.core(topic: t.topic), start.number)
                return [
                    Item(
                        id: "core:\(t.topic)", title: t.topic,
                        detail: "\(drilled) of \(always.count)" + (shaky > 0 ? " · \(shaky) Shaky" : ""),
                        // Done once every one is drilled and none is Shaky
                        task: drilled == 0
                            ? "Drill its \(qs(always.count))"
                            : fresh > 0
                                ? "Drill the \(fresh) left" + (shaky > 0 ? ", then redo \(shaky) Shaky" : "")
                                : "Redo your \(shaky) Shaky \(shaky == 1 ? "question" : "questions")",
                        to: open.to, target: open.target, done: fresh == 0 && shaky == 0,
                        numbers: always.filter { band($0) == .none || band($0) == .shaky }.map(\.number)
                    )
                ]
            }
        case .depth:
            // The stage counts its questions across categories and averages them all, with the
            // average a row of its own. A category's row is done once it has its share drilled (or
            // the stage has enough overall) and its own average is near Nailed It (or the overall
            // one is): so a Shaky category isn't ticked while the average still holds you back, and
            // every row done is the stage done.
            let all = r.card.topics.flatMap(\.usually)
            let enough = all.filter { Progress.lastScore(drills[$0.id]) != nil }.count
                >= Int((Readiness.TOP_USUALLY * Double(all.count)).rounded(.up))
            let strength = r.technical.strength
            let strong = (strength ?? 0) >= Readiness.GOAL_AVERAGE
            let rows: [(item: Item, average: Double)] = r.card.topics.filter { !$0.usually.isEmpty }.compactMap { t in
                let usually = t.usually
                let scores = usually.compactMap { Progress.lastScore(drills[$0.id]) }
                let needed = Int((Readiness.TOP_USUALLY * Double(usually.count)).rounded(.up))
                let average = scores.isEmpty ? 0 : Double(scores.reduce(0, +)) / Double(scores.count)
                let more = needed - scores.count
                let covered = more <= 0 || enough
                guard let start = DrillOrder.tierStart(usually, drills) else { return nil }
                let open = drill(.depth(topic: t.topic), start.number)
                let item = Item(
                    id: "depth:\(t.topic)", title: t.topic,
                    detail: "\(scores.count) of \(usually.count)" + (scores.isEmpty ? "" : " · \(QuestionMeta.bandLabel(average))"),
                    task: scores.isEmpty
                        ? "Drill \(needed) of its \(qs(usually.count))"
                        : covered
                            ? "Bring its average near Nailed It (now \(QuestionMeta.bandLabel(average)))"
                            : "Drill \(more) more",
                    to: open.to, target: open.target,
                    done: covered && (average >= Readiness.GOAL_AVERAGE || strong),
                    numbers: usually.filter { band($0) != .nailed }.map(\.number)
                )
                return (item, average)
            }
            guard var weakest = rows.first else { return [] }
            // The category furthest from Nailed It is where to raise the average
            for row in rows where row.average < weakest.average { weakest = row }
            return rows.map(\.item) + [
                Item(
                    id: "depth:average", title: "Your average", detail: QuestionMeta.bandLabel(strength),
                    task: "Bring your average near Nailed It" + (strength.map { " (now \(QuestionMeta.bandLabel($0)))" } ?? ""),
                    to: weakest.item.to, target: weakest.item.target, done: strong,
                    numbers: weakest.item.numbers
                )
            ]
        case .mocks:
            return group(.mock).map { m in
                let start = m.mock.flatMap { mockStart[$0] }
                return Item(
                    id: m.id, title: m.name, detail: m.detail,
                    // Done once passed
                    task: m.detail == "Not yet"
                        ? "Take one and pass it"
                        : m.detail.hasPrefix("Too short")
                            ? "Retake it and answer at least \(Behavioral.PASS.min)"
                            : "Retake it (best so far: \(m.detail.hasPrefix("Best ") ? String(m.detail.dropFirst(5)) : m.detail))",
                    to: start.map { "\(Routes.WebPage.mockInterviews.path)/new?start=\($0)" } ?? Routes.WebPage.mockInterviews.path,
                    target: .mock(start: start), done: m.done
                )
            }
        }
    }
}
