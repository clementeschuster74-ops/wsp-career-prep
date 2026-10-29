import Foundation

/// Home's recommended next step (src/data/nextStep.ts). The steps the student can take now are the
/// unfinished items of the path stage they're on (`ReadyPath`), the first being the rules' pick.
/// When the gateway has a key, DeepSeek picks one of them from the student model
/// (`Learner.learnerModel`, server/nextStep.ts, `/api/plan/next`) and says why.
///
/// Pure logic, no view: Home's Up next card and each topic's next-step button draw these.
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

    /// `a.localeCompare(b, undefined, { numeric: true }) < 0` for question numbers ("ACC-2" before
    /// "ACC-10"), as QuestionOrder compares them.
    private static func numericOrder(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: .numeric) == .orderedAscending
    }

    // MARK: A topic's next step

    /// A topic's next step. By topic opens the Question Bank filtered to those questions; the next
    /// step (`coach`) opens the first of them with the Coach drilling it. nil when the topic is at
    /// the goal ("Done").
    static func topicAction(_ t: Readiness.TopicGrade, coach: Bool = false) -> Action? {
        let g = t.toGoal
        if t.done { return nil }
        func drill(_ label: String, _ reason: String, _ questions: [Question], _ patch: (inout QuestionView) -> Void) -> Action {
            let first = coach ? questions.stableSorted { numericOrder($0.number, $1.number) }.first : nil
            var view = ALL
            view.tiers = [.always, .usually]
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
        // often-asked questions.
        // 1. Practice the always- and often-asked questions not done yet.
        if g.more > 0 {
            return drill(
                "Practice",
                "\(g.more) always- or often-asked \(questions(g.more)) left to practice.",
                t.untested
            ) { $0.scores = [QuestionMeta.ScoreBand.none] }
        }
        // 2. Raise the average, Shaky first. With nothing Shaky or Almost There left, every
        // practiced question is Nailed It, so the average is already at the goal.
        if g.needsStrength {
            if !t.low.isEmpty {
                return drill(
                    "Redo \(t.low.count) Shaky",
                    "\(t.low.count) \(questions(t.low.count)) still Shaky. Redo them to raise your average.",
                    t.low
                ) { $0.scores = [.shaky] }
            }
            if !t.mid.isEmpty {
                return drill(
                    "Redo \(t.mid.count) Almost There",
                    "\(t.mid.count) \(questions(t.mid.count)) Almost There. Redo them to nail them.",
                    t.mid
                ) { $0.scores = [.almost] }
            }
        }
        return nil
    }

    /// The steps Up next offers (Home.tsx `UpNext`): the unfinished items of the stage the student
    /// is on, the first being the rules' pick. A Core or Depth row is named by its set ("Core
    /// Valuation"); anything else by its title. nil stage (every stage done) offers none. To open a
    /// step, find its item by `id` ("path:" + the item's id).
    static func candidates(_ stage: ReadyPath.Stage?, _ items: [ReadyPath.Item], in catalog: Catalog) -> [Step] {
        guard let stage else { return [] }
        return items.filter { !$0.done }.map { x in
            let named = (stage.id == .core || stage.id == .depth) && x.id != "depth:average"
            return Step(
                id: "path:\(x.id)",
                title: named ? DrillOrder.setName(x.title, stage.id == .core ? .always : .usually, in: catalog) : x.title,
                detail: x.task,
                action: Action(label: "Continue", to: x.to)
            )
        }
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

    /// Each list the AI picks from keeps its own cache: Up next's under `CACHE`, a second list
    /// (Home's resume row, its other steps) under `CACHE` and the list's name.
    static func cacheKey(_ list: String?) -> String { list.map { "\(CACHE):\($0)" } ?? CACHE }

    /// Where the cache lives: the app's own defaults, or a named suite (tests). A name, not a
    /// `UserDefaults`, crosses into the async call.
    private static func defaults(_ suite: String?) -> UserDefaults {
        suite.flatMap { UserDefaults(suiteName: $0) } ?? StoreFiles.defaults
    }

    /// What the AI is asked, as JSON text: the steps (id, title, detail) and the student model.
    /// Also the cache's key.
    static func requestBody(_ steps: [Step], _ learner: OrderedJSON) -> String {
        OrderedJSON.obj([
            "candidates": .array(steps.map {
                .obj(["id": .string($0.id), "title": .string($0.title), "detail": .string($0.detail)])
            }),
            "learner": learner,
        ]).text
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
    static func cachedPick(_ body: String, list: String? = nil, now: Double = Progress.now(), suite: String? = nil) -> Cached? {
        guard let text = defaults(suite).string(forKey: cacheKey(list)),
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
    static func askNextStep(_ body: String, list: String? = nil, client: APIClient = .shared, suite: String? = nil) async -> Pick? {
        if let hit = cachedPick(body, list: list, suite: suite) { return hit.pick }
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
            defaults(suite).set(String(decoding: data, as: UTF8.self), forKey: cacheKey(list))
        }
        return pick
    }
}
