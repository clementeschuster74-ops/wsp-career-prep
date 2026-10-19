import Foundation

/// src/lib/coachContext.ts (C-45). What the AI Coach knows about the student, sent with each Coach
/// chat request (the Chat reads it for every turn; `CoachAPI` sends it as `studentContext`) so
/// "quiz a weak area" or "build a prep plan" starts from their real data: the student model
/// (`Learner.learnerModel`: goals, level, the path, topics in the role's priority order, recent
/// practice), plus their name and bank, the study plan's current week, and the questions behind
/// their weak spots, each with its number and wording so the Coach can ask it. Only what is saved;
/// empty lists mean nothing yet. JSON, at most `MAX_CONTEXT` UTF-16 units (JavaScript's `length`).
///
/// No view: nothing here is laid out, on iPhone or elsewhere.
///
/// The text is the web's `JSON.stringify` output byte for byte: keys in the web's order, no spaces,
/// the web's string escapes. One difference the platform forces: the web walks keyed records
/// (marks, stars, drills) in the order their keys were first saved, which a Swift dictionary
/// doesn't keep, so they are walked in id order, as `Focus` walks drills.
enum CoachContext {
    static let MAX_CONTEXT = 3000

    /// `coachContext(now)`: the web reads its module stores; here the caller hands over the same
    /// values (ProgressStore, GoalsStore, LearnerStore, RoleStore).
    static func coachContext(
        progress: Progress.State,
        goals: GoalsStore.Goals,
        learner: LearnerStore.Learner,
        role: String,
        now: Double = Progress.now(),
        in catalog: Catalog
    ) -> String {
        let drills = progress.drills
        let score = { (id: String) in Progress.lastScore(drills[id]) }
        let card = Readiness.reportCard(role, drills, in: catalog)
        let concepts = Focus.focusAreas(drills, [:], progress.sessions, in: catalog).concepts
        let tagged = { (tag: QuestionMeta.Tag) in progress.tags.keys.filter { progress.tags[$0] == tag }.sorted() }
        let weak = tagged(.weak)
        let weakSet = Set(weak)
        // `questionsByIds`: bank questions, else the student's own; ids that are neither drop out.
        let questions = { (ids: [String]) in
            ids.compactMap { catalog.question(id: $0) ?? progress.mine[$0].map(Progress.asQuestion) }
        }
        let plan = Plan.planApplies(progress.plan, role, goals.interviewDate, now: now) ? progress.plan : nil

        var facts: OrderedJSON = .obj([
            "name": .optional(learner.name.isEmpty ? nil : learner.name),
            "bank": .optional(goals.bank.isEmpty ? nil : goals.bank),
        ])
        if case .object(let model) = Learner.learnerModel(role: role, progress: progress, goals: goals, now: now, in: catalog) {
            for entry in model { facts[entry.key] = entry.value }
        }
        // The model's own plan line and weak concepts, replaced by these fuller ones.
        facts["studyPlan"] = plan.map { plan in
            let week = Plan.planWeek(plan, now: now)
            return .obj([
                "week": .string("\(week + 1) of \(plan.weeks.count)"),
                "focus": .string(plan.weeks[week].focus),
                "thisWeek": .array(Plan.weekItems(plan, week, progress, in: catalog).map { i in
                    .object([
                        .init(key: i.kind.rawValue, value: .string(i.kind == .session ? (Sessions.findLesson(i.id, in: catalog)?.lesson.title ?? i.id) : i.id)),
                        .init(key: "done", value: .bool(i.done)),
                    ])
                }),
            ])
        } ?? .null
        facts["markedWeak"] = .array(questions(weak).map { asked($0, score($0.id), in: catalog) })
        facts["weakConcepts"] = .array(concepts.map { c in
            .obj([
                "concept": .string(c.concept.title),
                "topic": .string(c.concept.topic),
                "missedIn": .array(c.missedIn.map { .string($0.number) }),
            ])
        })
        facts["lowestScores"] = .array(
            questions(drills.keys.sorted())
                .filter { !weakSet.contains($0.id) && QuestionMeta.bandOf(score($0.id).map(Double.init)) != .nailed }
                .stableSorted { (score($0.id) ?? 0) < (score($1.id) ?? 0) }
                .map { asked($0, score($0.id), in: catalog) }
        )
        // Always-asked questions for this role not practiced yet, two per topic, by priority.
        facts["notPracticedYet"] = .array(card.topics.flatMap { t in
            t.untested.filter { Relevance.askTierOf(role, $0, in: catalog) == .always }.prefix(2)
        }.map { asked($0, nil, in: catalog) })
        facts["starred"] = .array(questions(progress.starred.keys.sorted()).map { .string($0.number) })
        facts["mastered"] = .array(questions(tagged(.mastered)).map { .string($0.number) })

        // To fit: lists shrink together down to 3 entries, then the least useful facts go, then
        // lists shrink to their first entries, so the Coach always gets complete JSON.
        func shrink(_ count: Int) -> () -> Void {
            { for key in LISTS { Learner.trim(&facts, key, count) } }
        }
        let steps: [() -> Void] = [8, 7, 6, 5, 4, 3].map(shrink)
            + DROP.map { key in { facts[key] = nil } }
            + [shrink(2), shrink(1)]
        for step in steps {
            if facts.length <= MAX_CONTEXT { break }
            step()
        }
        return Progress.slice(facts.text, MAX_CONTEXT)
    }

    /// The lists that shrink, in the web's order.
    static let LISTS = [
        "recent", "notPracticedYet", "lowestScores", "markedWeak", "weakConcepts", "starred", "mastered",
        "placementTopics",
    ]

    /// The facts that go, least useful first, once the lists are down to 3.
    static let DROP = ["placementTopics", "conceptsUnderstood", "last7Days", "study", "mastered", "starred"]

    /// A question as the Coach can ask it: number, topic, wording (cut to 90 characters) and, when
    /// it has one, how its latest drill went.
    private static func asked(_ x: Question, _ score: Int?, in catalog: Catalog) -> OrderedJSON {
        var f: [OrderedJSON.Entry] = [
            .init(key: "number", value: .string(x.number)),
            .init(key: "topic", value: .string(catalog.topic(of: x) ?? "own question")),
            .init(key: "question", value: .string(x.q.utf16.count > 90 ? Progress.slice(x.q, 89) + "…" : x.q)),
        ]
        if let score { f.append(.init(key: "lastDrill", value: .string(QuestionMeta.bandLabel(Double(score))))) }
        return .object(f)
    }
}
