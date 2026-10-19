import Foundation

/// src/data/nextStep.ts: Progress's recommended next step (FEATURES P-18 to P-23, P-62). Every step
/// the student can take from here right now, best first by the rules below; the first is the
/// rule-based pick. When the gateway has a key, DeepSeek picks one of them from the facts of their
/// practice (server/nextStep.ts, `/api/plan/next`), and says why.
///
/// Pure logic, no view: the Recommended next step panel and each topic's next-step button are drawn
/// by `ReportCardView` (iPhone: the topic's button trails its row; iPad and Mac: its own column, as
/// the web at Laptop L).
///
/// The web reads its records in insertion order; here keyed records are read in id order (ties in
/// time broken by id), which is the order the parity goldens write them in.
enum NextStep {
    /// Every question, no filters (the web's `ALL`, also "All questions" rather than Your list).
    static let ALL: QuestionView = {
        var view = QuestionView()
        view.yours = false
        return view
    }()

    struct Action: Codable, Hashable, Sendable {
        var label: String
        /// An in-app address (Routes), opened with `Router.openLink`.
        var to: String
        var reason: String?
    }

    struct Step: Codable, Hashable, Sendable {
        var id: String
        var title: String
        var detail: String
        var action: Action
    }

    private static let DAY: Double = 86_400_000

    // MARK: The rules

    /// The rules' order: unfinished work first (the latest mock interview or study session, then the
    /// placement test), then the study plan's next item, or the placement test once there's an
    /// interview date to plan for; then each topic's step toward the goal, then a mock interview
    /// (first once every topic is at the goal); then the other things worth doing: the study
    /// sessions for weak spots, the questions marked Weak, and the newest study sets.
    static func nextSteps(
        _ card: Readiness.ReportCard,
        _ progress: Progress.State,
        _ role: String,
        _ goals: GoalsStore.Goals,
        _ weak: [WeakLessons.Entry] = [],
        now: Double = Progress.now(),
        in catalog: Catalog
    ) -> [Step] {
        var steps: [Step] = []
        let mock = Progress.mocksByDate(progress).first { !$0.done }
        let study = progress.conversations.values
            .sorted { $0.updatedAt != $1.updatedAt ? $0.updatedAt > $1.updatedAt : $0.id < $1.id }
            .lazy
            .compactMap { c -> (c: Progress.Conversation, lesson: Lesson)? in
                Sessions.findLesson(c.lessonId, in: catalog).map { (c: c, lesson: $0.lesson) }
            }
            .first { SessionStatus.sessionStatus($0.lesson, progress, in: catalog) == .inProgress }

        var mockStep: [Step] = []
        if let mock {
            mockStep.append(Step(
                id: "mock:\(mock.id)",
                title: "Finish your mock interview: \(Progress.mockTitle(mock))",
                detail: "Pick up at the question you were on.",
                action: Action(label: "Resume", to: "\(Routes.WebPage.mockInterviews.path)/\(mock.id)")
            ))
        }
        var studyStep: [Step] = []
        if let study {
            let lesson = study.lesson
            let conversation = Progress.conversationsFor(progress, lesson.id).first?.id ?? study.c.id
            studyStep.append(Step(
                id: "study:\(lesson.id)",
                title: "Finish your study session: \(lesson.title)",
                detail: "Continue the conversation where you left it.",
                action: Action(
                    label: "Continue",
                    to: "\(Routes.WebPage.coaching.path)/\(lesson.id)?c=\(encodeURIComponent(conversation))"
                )
            ))
        }
        let mockFirst = mock.map { m in study.map { m.updatedAt >= $0.c.updatedAt } ?? true } ?? false
        steps += mockFirst ? mockStep + studyStep : studyStep + mockStep

        let test = progress.placement?.role == role ? progress.placement : nil
        if let test, (test.finishedAt ?? 0) == 0 {
            let items = Placement.testItems(test, progress.drills, in: catalog)
            let answered = items.filter { $0.result != nil }.count
            let asked = items.filter { !$0.dropped }.count
            steps.append(answered > 0
                ? Step(
                    id: "placement",
                    title: "Finish your placement test",
                    detail: "\(answered) of \(asked) answered. Pick up where you stopped.",
                    action: Action(label: "Resume", to: Routes.TEST_PATH)
                )
                : Step(
                    id: "placement",
                    title: "Take the placement test",
                    detail: "\(asked) questions from your \(role) list, about an hour.",
                    action: Action(label: "Start", to: Routes.TEST_PATH)
                ))
        }
        if Plan.planApplies(progress.plan, role, goals.interviewDate, now: now), let plan = progress.plan,
           let item = Plan.nextPlanItem(plan, progress, now: now, in: catalog) {
            let detail = "From your plan, week \(item.week + 1) of \(plan.weeks.count)."
            if item.kind == .question, let x = catalog.question(number: item.id) {
                steps.append(Step(
                    id: "plan:\(x.number)",
                    title: x.q,
                    detail: "\(x.number) · \(detail)",
                    action: Action(label: "Start drill", to: "\(Routes.WebPage.questionBank.path)/\(x.number)?drill=1")
                ))
            } else if item.kind == .session, let lesson = Sessions.findLesson(item.id, in: catalog)?.lesson {
                steps.append(Step(
                    id: "plan:\(lesson.id)",
                    title: "Study: \(lesson.title)",
                    detail: detail,
                    action: Action(label: "Study it", to: "\(Routes.WebPage.coaching.path)/\(lesson.id)")
                ))
            }
        }
        let days = goals.interviewDate.map { GoalsStore.daysUntil($0, now) } ?? -1
        if test == nil && days >= 0 {
            // The web says "the 0 days to your interview" on the day itself (web-fixes.md).
            let span = days == 0 ? "today's interview" : "the \(days == 1 ? "day" : "\(days) days") to your interview"
            steps.append(Step(
                id: "placement",
                title: "Take the placement test",
                detail: "\(Placement.TEST_SIZE) questions from your \(role) list, about an hour. Your plan for \(span) is built from it.",
                action: Action(label: "Start", to: Routes.TEST_PATH)
            ))
        }

        for t in card.topics {
            guard let action = topicAction(t, progress.drills, coach: true) else { continue }
            var start = action
            start.label = "Start drill"
            steps.append(Step(
                id: "topic:\(t.topic)",
                title: "Practice \(t.topic)",
                detail: action.reason ?? action.label,
                action: start
            ))
        }
        let atGoal = !steps.contains { $0.id.hasPrefix("topic:") }
        steps.append(Step(
            id: "mock:new",
            title: "Run a mock interview",
            detail: atGoal
                ? "Every topic on your list is at the goal. Test it under interview conditions."
                : "Answer questions under interview conditions, with a scored report at the end.",
            action: Action(label: "Start", to: "\(Routes.WebPage.mockInterviews.path)/new")
        ))

        for entry in weak {
            guard let lesson = Sessions.findLesson(entry.lesson, in: catalog)?.lesson,
                  !steps.contains(where: { $0.id.hasSuffix(":\(entry.lesson)") })
            else { continue }
            steps.append(Step(
                id: "weak:\(entry.lesson)",
                title: "Study: \(lesson.title)",
                detail: "Missed on more than one question: \(entry.concepts.joined(separator: ", ")).",
                action: Action(label: "Study it", to: "\(Routes.WebPage.coaching.path)/\(entry.lesson)")
            ))
        }
        let marked = progress.tags.keys.sorted()
            .filter { progress.tags[$0] == .weak }
            .compactMap { questionOf($0, progress, in: catalog) }
            .stableSorted { numericOrder($0.number, $1.number) }
        if let first = marked.first {
            var view = ALL
            view.tags = [.weak]
            steps.append(Step(
                id: "tagged:weak",
                title: "Redo the \(marked.count == 1 ? "question" : "\(marked.count) questions") you marked Weak",
                detail: marked.prefix(3).map(\.number).joined(separator: ", ") + (marked.count > 3 ? "…" : ""),
                action: Action(label: "Start drill", to: Routes.questionsUrl(view, number: first.number, drill: true))
            ))
        }
        for set in Progress.setsByDate(progress).filter({ !$0.items.isEmpty }).prefix(3) {
            steps.append(Step(
                id: "set:\(set.id)",
                title: "Work through your set: \(set.name)",
                detail: "\(set.items.count) \(set.items.count == 1 ? "question" : "questions"), in your order.",
                action: Action(label: "Open set", to: Routes.setsUrl(set.id))
            ))
        }
        return steps
    }

    /// A bank question, else the student's own (`questionById(id) ?? ownQuestion(id)`).
    private static func questionOf(_ id: String, _ progress: Progress.State, in catalog: Catalog) -> Question? {
        catalog.question(id: id) ?? progress.mine[id].map(Progress.asQuestion)
    }

    /// `a.localeCompare(b, undefined, { numeric: true }) < 0` for question numbers ("ACC-2" before
    /// "ACC-10"), as QuestionOrder compares them.
    private static func numericOrder(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: .numeric) == .orderedAscending
    }

    // MARK: A topic's next step

    /// A topic's next step (P-62). By topic opens the Question Bank filtered to those questions; the
    /// next step (`coach`) opens the first of them with the Coach drilling it. nil when the topic is
    /// at the goal ("Done").
    static func topicAction(_ t: Readiness.TopicGrade, _ drills: Readiness.Drills, coach: Bool = false) -> Action? {
        let g = t.toGoal
        if t.done { return nil }
        func drill(_ label: String, _ reason: String, _ questions: [Question], _ patch: (inout QuestionView) -> Void) -> Action {
            let first = coach ? questions.stableSorted { numericOrder($0.number, $1.number) }.first : nil
            var view = ALL
            view.yours = true
            view.topic = t.topic
            patch(&view)
            return Action(
                label: label,
                to: first.map { Routes.questionsUrl(view, number: $0.number, drill: true) } ?? Routes.questionsUrl(view),
                reason: reason
            )
        }
        let questions = { (n: Int) in n == 1 ? "question" : "questions" }
        // Steps 1 and 2 need no Frequency filter: the topic on Your list is its always- and
        // usually-asked questions (at Comprehensive depth its sometimes-asked ones too, after them).
        // 1. Practice the always- and usually-asked questions not done yet.
        if g.more > 0 {
            return drill(
                "Practice",
                "\(g.more) always- or usually-asked \(questions(g.more)) left to practice.",
                t.untested
            ) { $0.scores = [QuestionMeta.ScoreBand.none] }
        }
        // 2. Raise the average, worst first.
        if g.needsStrength {
            if !t.low.isEmpty {
                return drill(
                    "Redo \(t.low.count) under 5",
                    "\(t.low.count) \(questions(t.low.count)) scored under 5. Redo them to raise your average.",
                    t.low
                ) { $0.scores = [.low] }
            }
            if !t.mid.isEmpty {
                return drill(
                    "Redo \(t.mid.count) scored 5–7",
                    "\(t.mid.count) \(questions(t.mid.count)) scored 5–7. Redo them to raise your average.",
                    t.mid
                ) { $0.scores = [.middle] }
            }
            // Everything's 8+ but the average is short: the lowest-scoring one first.
            let lowest = t.practicedQuestions.stableSorted {
                (Progress.lastScore(drills[$0.id]) ?? 0) < (Progress.lastScore(drills[$1.id]) ?? 0)
            }
            var view = ALL
            view.yours = true
            view.topic = t.topic
            return Action(
                label: "Raise to \(jsNumber(g.strength))+",
                to: Routes.questionsUrl(view, number: coach ? lowest.first?.number : nil, drill: true),
                reason: "Your average is under \(jsNumber(g.strength)). Start with your lowest score."
            )
        }
        // 3. At Comprehensive depth, some of the sometimes-asked ones.
        if g.extraMore > 0 {
            return drill(
                "Practice",
                "\(g.extraMore) sometimes-asked \(questions(g.extraMore)) left to practice.",
                t.extraUntested
            ) {
                $0.tiers = [.sometimes]
                $0.scores = [QuestionMeta.ScoreBand.none]
            }
        }
        return nil
    }

    /// A number as JavaScript writes it in a template: 8.5 is "8.5", 8 is "8".
    private static func jsNumber(_ x: Double) -> String {
        x == x.rounded() && abs(x) < 1e15 ? String(Int(x)) : "\(x)"
    }

    // MARK: What the AI is told

    /// `learnerSummary`'s result, with the web's keys in the web's order; a missing value is `null`.
    struct Summary: Codable, Hashable, Sendable {
        struct Week: Codable, Hashable, Sendable {
            var answered: Int
            var conceptsStudied: Int
            var activeDays: Int
        }

        struct Topic: Codable, Hashable, Sendable {
            var topic: String
            var level: String
            var practiced: String
            var average: Double?

            func encode(to encoder: any Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(topic, forKey: .topic)
                try c.encode(level, forKey: .level)
                try c.encode(practiced, forKey: .practiced)
                try c.encode(average, forKey: .average)
            }
        }

        struct Recent: Codable, Hashable, Sendable {
            var daysAgo: Int
            var did: String
        }

        var role: String
        var today: String
        var interviewDate: String?
        var daysToInterview: Int?
        var weeklyGoal: Int
        var practicedThisWeek: Int
        var last7Days: Week
        var streakDays: Int
        var daysSinceLastPractice: Int?
        var level: String
        var listPracticed: String
        var averageScore: Double?
        var topics: [Topic]
        var weakSpots: [String]
        var placementTest: String
        var recent: [Recent]

        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(role, forKey: .role)
            try c.encode(today, forKey: .today)
            try c.encode(interviewDate, forKey: .interviewDate)
            try c.encode(daysToInterview, forKey: .daysToInterview)
            try c.encode(weeklyGoal, forKey: .weeklyGoal)
            try c.encode(practicedThisWeek, forKey: .practicedThisWeek)
            try c.encode(last7Days, forKey: .last7Days)
            try c.encode(streakDays, forKey: .streakDays)
            try c.encode(daysSinceLastPractice, forKey: .daysSinceLastPractice)
            try c.encode(level, forKey: .level)
            try c.encode(listPracticed, forKey: .listPracticed)
            try c.encode(averageScore, forKey: .averageScore)
            try c.encode(topics, forKey: .topics)
            try c.encode(weakSpots, forKey: .weakSpots)
            try c.encode(placementTest, forKey: .placementTest)
            try c.encode(recent, forKey: .recent)
        }
    }

    private static let LOGGED: [Progress.ActivityType: String] = [
        .star: "starred",
        .unstar: "unstarred",
        .mastered: "marked Mastered",
        .weak: "marked Weak",
        .untag: "cleared the tag on",
        .note: "wrote a note on",
        .reveal: "read the answer to",
        .setAdd: "added to a set",
        .setRemove: "removed from a set",
        .setDelete: "deleted a set",
        .mineDelete: "deleted their own question",
    ]

    /// The facts the AI picks from, all taken from what's saved: goals, level, each topic, recent
    /// practice, weak spots, and the last 20 things done (drills with their scores, study, mocks,
    /// and the logged actions), newest first.
    static func learnerSummary(
        _ card: Readiness.ReportCard,
        _ progress: Progress.State,
        _ role: String,
        _ goals: GoalsStore.Goals,
        _ weak: [WeakLessons.Entry] = [],
        now: Double = Progress.now(),
        in catalog: Catalog
    ) -> Summary {
        let number = { (id: String) in questionOf(id, progress, in: catalog)?.number ?? id }
        let sectionTopic = Dictionary(
            catalog.chapters.flatMap { c in c.sections.map { ($0.id, c.name) } },
            uniquingKeysWith: { first, _ in first }
        )
        var events: [(at: Double, did: String)] = []
        for (id, r) in progress.drills.sorted(by: { $0.key < $1.key }) {
            for a in r.attempts ?? [] {
                var one = r
                one.attempts = [a]
                let scored = a.points.isEmpty ? "" : ", scored \(Progress.lastScore(one) ?? 0)/10"
                events.append((a.at, "answered \(number(id)) (\(topicOf(id, sectionTopic) ?? "own question"))\(scored)"))
            }
        }
        for (lessonId, concepts) in progress.sessions.sorted(by: { $0.key < $1.key }) {
            let title = Sessions.findLesson(lessonId, in: catalog)?.lesson.title ?? lessonId
            for (_, c) in concepts.sorted(by: { $0.key < $1.key }) {
                events.append((c.at, "studied \(title): \(c.status.rawValue)"))
            }
        }
        for m in progress.mocks.values.sorted(by: { $0.id < $1.id }) {
            events.append((m.updatedAt, "\(m.done ? "finished" : "left unfinished") a mock interview (\(Progress.mockTitle(m)))"))
        }
        for e in progress.log {
            events.append((e.at, Utils.trim("\(LOGGED[e.type] ?? "") \(e.type == .setDelete ? "" : number(e.id))")))
        }
        let week = Activity.practiceStats(progress, 7, now: now, in: catalog)
        let placement = progress.placement
        return Summary(
            role: role,
            today: Activity.dayKey(now),
            interviewDate: goals.interviewDate,
            daysToInterview: goals.interviewDate.map { GoalsStore.daysUntil($0, now) },
            weeklyGoal: goals.weeklyGoal,
            practicedThisWeek: Activity.practiceThisWeek(progress, now: now, in: catalog),
            last7Days: Summary.Week(answered: week.answered, conceptsStudied: week.concepts, activeDays: week.activeDays),
            streakDays: week.streak,
            daysSinceLastPractice: week.sinceLast.map { Int($0) },
            level: card.overall.level.rawValue,
            listPracticed: "\(card.overall.practiced) of \(card.overall.total)",
            averageScore: card.overall.strength.map(fixed1),
            topics: card.topics.map { t in
                Summary.Topic(
                    topic: t.topic,
                    level: t.graded ? (t.practiced > 0 ? t.level.rawValue : "not tested") : "not graded",
                    practiced: t.graded
                        ? "\(t.practiced) of \(t.total) always- or usually-asked"
                        : "\(t.extraPracticed) of \(t.extra) sometimes-asked",
                    average: t.graded ? t.strength.map(fixed1) : nil
                )
            },
            weakSpots: Array(weak.flatMap(\.concepts).prefix(10)),
            placementTest: placement?.role != role
                ? "not taken"
                : (placement?.finishedAt ?? 0) != 0 ? "finished" : "in progress",
            recent: events
                .stableSorted { $0.at > $1.at }
                .prefix(20)
                .map { Summary.Recent(daysAgo: Int(((now - $0.at) / DAY).rounded(.down)), did: $0.did) }
        )
    }

    /// `chapterOf({ id })`: the topic of the section an id (minus its trailing `-<digits>`) names.
    private static func topicOf(_ id: String, _ sectionTopic: [String: String]) -> String? {
        var section = Substring(id)
        if let dash = id.lastIndex(of: "-") {
            let tail = id[id.index(after: dash)...]
            if !tail.isEmpty && tail.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }) { section = id[..<dash] }
        }
        return sectionTopic[String(section)]
    }

    /// `+x.toFixed(1)`.
    private static func fixed1(_ x: Double) -> Double {
        Double(String(format: "%.1f", x)) ?? x
    }

    // MARK: The AI's pick

    /// The AI's pick: one of the steps offered, and why.
    struct Pick: Codable, Hashable, Sendable {
        var id: String
        var reason: String
    }

    /// A cached answer for one request: nil `pick` means the AI wasn't available (the rule-based step).
    struct Cached: Hashable, Sendable {
        var key: String
        var at: Double
        var pick: Pick?
    }

    /// The AI's pick for these steps and facts, kept on this device under a hash of the request
    /// (UserDefaults, the web's key): reused for a day while it stays the same (ten minutes when the
    /// AI wasn't available), asked again once it changes.
    static let CACHE = "next-step-ai"

    /// Where the cache lives: the app's own defaults, or a named suite (tests). A name, not a
    /// `UserDefaults`, crosses into the async call.
    private static func defaults(_ suite: String?) -> UserDefaults {
        suite.flatMap { UserDefaults(suiteName: $0) } ?? StoreFiles.defaults
    }

    private struct Candidate: Encodable {
        let id: String
        let title: String
        let detail: String
    }

    private struct Request<Learner: Encodable>: Encodable {
        let candidates: [Candidate]
        let learner: Learner
    }

    /// What the AI is asked, as JSON text: the steps (id, title, detail) and the learner's facts.
    /// Also the cache's key.
    static func requestBody(_ steps: [Step], _ learner: some Encodable) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let request = Request(candidates: steps.map { Candidate(id: $0.id, title: $0.title, detail: $0.detail) }, learner: learner)
        guard let data = try? encoder.encode(request) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// The web's cache-key hash: FNV-1a over each code point's first UTF-16 unit, in base 36.
    static func hash(_ s: String) -> String {
        var h: UInt32 = 2_166_136_261
        for scalar in s.unicodeScalars {
            h = (h ^ UInt32(scalar.utf16[scalar.utf16.startIndex])) &* 16_777_619
        }
        return String(h, radix: 36)
    }

    /// The cached pick for this request, when it's fresh and well formed: the same request, dated
    /// neither in the future nor too long ago, and either no pick or one naming an offered step with
    /// a reason of 1 to 300 characters. Anything else is no hit, so the gateway is asked again and
    /// its reply checked (P-20).
    static func cachedPick(_ body: String, now: Double = Progress.now(), suite: String? = nil) -> Cached? {
        guard let text = defaults(suite).string(forKey: CACHE),
              let c = Progress.parse(Data(text.utf8)),
              let key = c["key"]?.stringValue, key == hash(body),
              let at = c["at"]?.numberValue, at >= 0, at <= now,
              let saved = c["pick"],
              let request = Progress.parse(Data(body.utf8))
        else { return nil }
        let pick: Pick?
        if case .null = saved {
            pick = nil
        } else {
            guard let id = saved["id"]?.stringValue,
                  let reason = saved["reason"]?.stringValue,
                  !Utils.trim(reason).isEmpty, reason.utf16.count <= 300,
                  let offered = request["candidates"]?.arrayValue,
                  offered.contains(where: { $0["id"]?.stringValue == id })
            else { return nil }
            pick = Pick(id: id, reason: reason)
        }
        return now - at < (pick != nil ? DAY : 600_000) ? Cached(key: key, at: at, pick: pick) : nil
    }

    /// `/api/plan/next`'s reply; anything that isn't a string is no pick.
    private struct Reply: Decodable, Sendable {
        let id: Progress.Raw?
        let reason: Progress.Raw?
    }

    /// The request body as it was written, sent as JSON.
    private struct JSONBody: Encodable, Sendable {
        let raw: Progress.Raw

        func encode(to encoder: any Encoder) throws {
            var c = encoder.singleValueContainer()
            switch raw {
            case .null: try c.encodeNil()
            case .bool(let b): try c.encode(b)
            case .number(let n): try c.encode(n)
            case .string(let s): try c.encode(s)
            case .array(let a): try c.encode(a.map(JSONBody.init(raw:)))
            case .object(let o): try c.encode(o.mapValues(JSONBody.init(raw:)))
            }
        }
    }

    private struct CacheEntry: Encodable {
        let key: String
        let at: Double
        let pick: Pick?

        private enum CodingKeys: String, CodingKey {
            case key, at, pick
        }

        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(key, forKey: .key)
            try c.encode(at, forKey: .at)
            try c.encode(pick, forKey: .pick)
        }
    }

    /// Asks the gateway (a `requestBody`), keeping a reply only if it names one of the steps offered,
    /// with a reason (P-18). No gateway, no key, offline, too slow (30 s) or an invalid reply: no
    /// pick, and the rule-based step stays (P-19); that is cached for ten minutes too. A call whose
    /// task is cancelled (the screen went away) caches nothing.
    static func askNextStep(_ body: String, client: APIClient = .shared, suite: String? = nil) async -> Pick? {
        if let hit = cachedPick(body, suite: suite) { return hit.pick }
        var pick: Pick?
        if let request = Progress.parse(Data(body.utf8)) {
            let reply: Reply? = await client.post("/api/plan/next", JSONBody(raw: request), timeout: .seconds(30))
            let reason = reply?.reason?.stringValue.map { Progress.slice(Utils.trim($0), 300) } ?? ""
            let offered = request["candidates"]?.arrayValue ?? []
            if !reason.isEmpty, let id = reply?.id?.stringValue, offered.contains(where: { $0["id"]?.stringValue == id }) {
                pick = Pick(id: id, reason: reason)
            }
        }
        if Task.isCancelled { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        if let data = try? encoder.encode(CacheEntry(key: hash(body), at: Progress.now(), pick: pick)) {
            defaults(suite).set(String(decoding: data, as: UTF8.self), forKey: CACHE)
        }
        return pick
    }

    // MARK: Addresses

    private static let URI_COMPONENT = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()"
    )

    /// `encodeURIComponent`.
    private static func encodeURIComponent(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: URI_COMPONENT) ?? s
    }
}
