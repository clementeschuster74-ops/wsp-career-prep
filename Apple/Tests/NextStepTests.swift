import Foundation
import Testing
@testable import WSPPrep

/// NextStep (src/data/nextStep.ts) and the path it reads (src/data/path.ts) against the web code's
/// outputs (next-step.json, written by Apple/scripts/goldens/next-step.goldens.ts): for the same
/// progress, goals, role and time the web was given, each role's stages and their checklists (with
/// the addresses they open), the student model, the request body with its cache-key hash, and each
/// topic's next step; then the AI pick's checks and cache against a scripted gateway. The goldens
/// are dated at noon UTC, so local days match in most time zones.
struct NextStepTests {
    struct Golden: Decodable {
        struct Goals: Decodable {
            let interviewDate: String?
            let bank: String
            let weeklyGoal: Int
        }
        struct Topic: Decodable {
            let topic: String
            let action: NextStep.Action?
            let coach: NextStep.Action?
        }
        struct Stage: Decodable, Equatable {
            let id: String
            let name: String
            let about: String
            let done: Bool
            let fill: Double
            let status: String
        }
        struct Item: Decodable, Equatable {
            let id: String
            let title: String
            let detail: String
            let task: String
            let to: String
            let done: Bool
        }
        struct Case: Decodable {
            let name: String
            let role: String
            let goals: Goals
            let now: Double
            let progress: Progress.State
            let stage: String?
            let stages: [Stage]
            let items: [String: [Item]]
            let steps: [NextStep.Step]
            let learner: AIReplies.JSONValue
            let body: String
            let topics: [Topic]
        }
        struct Hash: Decodable {
            let text: String
            let hash: String
        }
        let cases: [Case]
        let hashes: [Hash]
    }

    private static func golden() throws -> Golden { try MetaOrderGoldens.load(Golden.self, "next-step") }

    static func goals(_ g: Golden.Goals) -> GoalsStore.Goals {
        GoalsStore.Goals(interviewDate: g.interviewDate, bank: g.bank, weeklyGoal: g.weeklyGoal)
    }

    @Test func stagesItemsLearnerAndBodyMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        for c in golden.cases {
            let r = Readiness.readiness(c.role, c.progress, in: catalog)
            let stages = ReadyPath.stages(r, c.progress.drills)
            #expect(stages.map { Golden.Stage(id: $0.id.rawValue, name: $0.name, about: $0.about, done: $0.done, fill: $0.fill, status: $0.status) } == c.stages, "\(c.name)")
            let here = ReadyPath.currentStage(stages)
            #expect(here?.id.rawValue == c.stage, "\(c.name)")
            for stage in ReadyPath.STAGE_IDS {
                let items = ReadyPath.stageItems(stage, r, c.progress.drills, in: catalog)
                #expect(
                    items.map { Golden.Item(id: $0.id, title: $0.title, detail: $0.detail, task: $0.task, to: $0.to, done: $0.done) } == c.items[stage.rawValue],
                    "\(c.name) \(stage)"
                )
            }
            // Up next's candidates: the unfinished items of the current stage, a Core or Depth row
            // named by its set (the generator offers the bare topic).
            let items = here.map { ReadyPath.stageItems($0.id, r, c.progress.drills, in: catalog) } ?? []
            let steps = NextStep.candidates(here, items, in: catalog)
            #expect(steps.map(\.id) == c.steps.map(\.id), "\(c.name)")
            #expect(steps.map(\.detail) == c.steps.map(\.detail), "\(c.name)")
            #expect(steps.map(\.action.to) == c.steps.map(\.action.to), "\(c.name)")
            if let here, here.id != .core, here.id != .depth {
                #expect(steps == c.steps, "\(c.name)")
            }

            let model = Learner.learnerModel(role: c.role, progress: c.progress, goals: Self.goals(c.goals), now: c.now, in: catalog)
            // `conceptsUnderstood` follows Focus (focus.ts: understood by the latest evidence), which
            // another port owns; everything else is compared whole.
            #expect(LearnerTests.same(model, c.learner), "\(c.name)")
            #expect(Learner.check(model) != nil, "\(c.name)")
            // The text is the web's, key order and all: the cache key hashes it.
            #expect(
                LearnerTests.withoutConcepts(NextStep.requestBody(c.steps, model)) == LearnerTests.withoutConcepts(c.body),
                "\(c.name)"
            )

            #expect(r.card.topics.map(\.topic) == c.topics.map(\.topic), "\(c.name)")
            for (t, w) in zip(r.card.topics, c.topics) {
                #expect(NextStep.topicAction(t) == w.action, "\(c.name) \(t.topic)")
                #expect(NextStep.topicAction(t, coach: true) == w.coach, "\(c.name) \(t.topic)")
            }
        }
        // Every stage is Up next's stage in some case, and the closing state (all done) has none.
        #expect(Set(golden.cases.compactMap(\.stage)) == ["story", "core"])
        let labels = golden.cases.flatMap { $0.topics.map { $0.action?.label ?? "Done" } }
        for label in ["Practice", "Done"] { #expect(labels.contains(label), "\(label)") }
        #expect(labels.contains { $0.hasPrefix("Redo ") && $0.hasSuffix("Shaky") })
        #expect(labels.contains { $0.hasPrefix("Redo ") && $0.hasSuffix("Almost There") })
    }

    /// Home.tsx `UpNext`: a Core or Depth row is named by its set; the average row and every other
    /// stage's rows keep their title. No stage (every stage done) offers none.
    @Test func coreAndDepthRowsAreNamedBySet() async throws {
        let catalog = try await ContentStore.shared.content()
        let c = try #require(try Self.golden().cases.first { $0.stage == "core" })
        let r = Readiness.readiness(c.role, c.progress, in: catalog)
        let stage = try #require(ReadyPath.currentStage(ReadyPath.stages(r, c.progress.drills)))
        let items = ReadyPath.stageItems(stage.id, r, c.progress.drills, in: catalog)
        let steps = NextStep.candidates(stage, items, in: catalog)
        #expect(!steps.isEmpty)
        #expect(steps.allSatisfy { $0.title.hasPrefix("Core ") })
        #expect(steps.first?.id == "path:core:\(items.first { !$0.done }!.title)")
        #expect(NextStep.candidates(nil, items, in: catalog).isEmpty)
        let depth = ReadyPath.stageItems(.depth, r, c.progress.drills, in: catalog)
        let named = NextStep.candidates(ReadyPath.Stage(id: .depth, name: "Depth", about: "", done: false, fill: 0, status: ""), depth, in: catalog)
        #expect(!named.isEmpty)
        #expect(named.allSatisfy { $0.id == "path:depth:average" ? $0.title == "Your average" : $0.title.hasPrefix("Depth ") })
    }

    @Test func theCacheKeyHashMatchesTheWeb() throws {
        for h in try Self.golden().hashes {
            #expect(NextStep.hash(h.text) == h.hash, "\(h.text.prefix(40))")
        }
    }

    // MARK: The AI's pick

    private static let gateway = URL(string: "http://127.0.0.1:18991")!

    /// A scripted gateway: replies in turn (the last one repeats), counting the calls.
    private actor Server {
        private var replies: [(String, Int)]
        private(set) var calls = 0
        init(_ replies: [(String, Int)]) { self.replies = replies }
        func next() -> (String, Int) {
            calls += 1
            return replies.count > 1 ? replies.removeFirst() : replies[0]
        }
    }

    private static func client(_ server: Server) -> APIClient {
        APIClient(base: { Self.gateway }, ownerKey: { _ in nil }, transport: { request, _ in
            let (text, status) = await server.next()
            return (Data(text.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        })
    }

    /// A stand-in student model: only the request body's text matters to the cache.
    private static func learner(_ more: Int? = nil) -> OrderedJSON {
        .obj(["role": .string("Investment Banking"), "more": .optional(more)])
    }

    /// The steps Up next offers a new Investment Banking student: the unfinished items of Your Story.
    private static func steps() async throws -> [NextStep.Step] {
        let c = try #require(try golden().cases.first { $0.name == "new Investment Banking" })
        return c.steps
    }

    private static func suite() -> String { "NextStepTests-\(UUID().uuidString)" }

    private static func reply(_ id: String, _ reason: String) -> String {
        "{\"id\":\"\(id)\",\"reason\":\"\(reason)\"}"
    }

    /// nextStep.test.ts: the AI's pick is kept only if it names an offered step, and is cached.
    @Test func thePickIsKeptOnlyIfOfferedAndIsCached() async throws {
        let suite = Self.suite()
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let offered = try await Self.steps()
        let body = NextStep.requestBody(offered, Self.learner())
        let server = Server([(Self.reply(offered[1].id, "Why."), 200), (Self.reply("made-up", "Why."), 200)])
        let client = Self.client(server)
        let pick = NextStep.Pick(id: offered[1].id, reason: "Why.")
        #expect(await NextStep.askNextStep(body, client: client, suite: suite) == pick)
        #expect(await NextStep.askNextStep(body, client: client, suite: suite) == pick)
        #expect(await server.calls == 1)

        // A changed request asks again; an id that wasn't offered is no pick.
        let other = NextStep.requestBody(offered, Self.learner(1))
        #expect(await NextStep.askNextStep(other, client: client, suite: suite) == nil)
        #expect(await server.calls == 2)

        // No key (503): no pick, and it isn't asked again right away.
        let third = NextStep.requestBody(offered, Self.learner(2))
        let down = Server([("{}", 503)])
        #expect(await NextStep.askNextStep(third, client: Self.client(down), suite: suite) == nil)
        #expect(await NextStep.askNextStep(third, client: Self.client(down), suite: suite) == nil)
        #expect(await down.calls == 1)

        // A blank reason, or one that isn't text, is no pick; a long one is cut to 300.
        let blank = Server([(Self.reply(offered[0].id, "   "), 200)])
        let fourth = NextStep.requestBody(offered, Self.learner(3))
        #expect(await NextStep.askNextStep(fourth, client: Self.client(blank), suite: suite) == nil)
        let number = Server([("{\"id\":\"\(offered[0].id)\",\"reason\":42}", 200)])
        let fifth = NextStep.requestBody(offered, Self.learner(4))
        #expect(await NextStep.askNextStep(fifth, client: Self.client(number), suite: suite) == nil)
        let long = Server([(Self.reply(offered[0].id, "  " + String(repeating: "x", count: 400)), 200)])
        let sixth = NextStep.requestBody(offered, Self.learner(5))
        #expect(await NextStep.askNextStep(sixth, client: Self.client(long), suite: suite)?.reason == String(repeating: "x", count: 300))
    }

    /// nextStep.test.ts: corrupt or future-dated cached picks are rejected instead of bypassing the
    /// reply's checks.
    @Test func corruptOrFutureCachedPicksAreRejected() async throws {
        let suite = Self.suite()
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let defaults = try #require(UserDefaults(suiteName: suite))
        let offered = try await Self.steps()
        let body = NextStep.requestBody(offered, Self.learner())
        let key = NextStep.hash(body)
        let server = Server([("{}", 503)])
        let picks = [
            "{\"id\":\"\(offered[0].id)\",\"reason\":42}",
            "{\"id\":\"invented\",\"reason\":\"Why.\"}",
            "[]",
            "{\"id\":\"\(offered[0].id)\",\"reason\":\"Why.\"}",
        ]
        for pick in picks {
            let at = Progress.now() + 100_000
            defaults.set("{\"key\":\"\(key)\",\"at\":\(Int(at)),\"pick\":\(pick)}", forKey: NextStep.CACHE)
            #expect(await NextStep.askNextStep(body, client: Self.client(server), suite: suite) == nil)
        }
        #expect(await server.calls == 4)
    }

    /// A pick is kept a day, no pick ten minutes; a missing pick or another request's key is no hit.
    @Test func cachedPicksAge() throws {
        let suite = Self.suite()
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let defaults = try #require(UserDefaults(suiteName: suite))
        let body = "{\"candidates\":[{\"id\":\"mock:new\",\"title\":\"t\",\"detail\":\"d\"}],\"learner\":{}}"
        let key = NextStep.hash(body)
        let save = { (pick: String, key: String) in
            defaults.set("{\"key\":\"\(key)\",\"at\":1000000,\"pick\":\(pick)}", forKey: NextStep.CACHE)
        }
        let day = 86_400_000.0
        save("{\"id\":\"mock:new\",\"reason\":\"Why.\"}", key)
        #expect(NextStep.cachedPick(body, now: 1_000_000 + day - 1, suite: suite)?.pick == NextStep.Pick(id: "mock:new", reason: "Why."))
        #expect(NextStep.cachedPick(body, now: 1_000_000 + day, suite: suite) == nil)
        save("null", key)
        let hit = try #require(NextStep.cachedPick(body, now: 1_000_000 + 599_999, suite: suite))
        #expect(hit.pick == nil)
        #expect(NextStep.cachedPick(body, now: 1_000_000 + 600_000, suite: suite) == nil)
        defaults.set("{\"key\":\"\(key)\",\"at\":1000000}", forKey: NextStep.CACHE)
        #expect(NextStep.cachedPick(body, now: 1_000_001, suite: suite) == nil)
        save("null", "other")
        #expect(NextStep.cachedPick(body, now: 1_000_001, suite: suite) == nil)
        defaults.set("not json", forKey: NextStep.CACHE)
        #expect(NextStep.cachedPick(body, now: 1_000_001, suite: suite) == nil)
    }

    /// Holds the gateway's reply until the test opens it.
    private actor Gate {
        private var entered = false
        private var waiting: CheckedContinuation<Void, Never>?
        private var held: CheckedContinuation<Void, Never>?
        private var opened = false

        func enter() async {
            entered = true
            waiting?.resume()
            waiting = nil
            if opened { return }
            await withCheckedContinuation { held = $0 }
        }

        func waitUntilEntered() async {
            if entered { return }
            await withCheckedContinuation { waiting = $0 }
        }

        func open() {
            opened = true
            held?.resume()
            held = nil
        }
    }

    /// A call whose screen went away (its task cancelled) returns no pick and caches nothing, even
    /// when the gateway's reply arrives afterwards.
    @Test func aCancelledAskCachesNothing() async throws {
        let suite = Self.suite()
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let offered = try await Self.steps()
        let body = NextStep.requestBody(offered, Self.learner())
        let gate = Gate()
        let reply = Self.reply(offered[0].id, "Why.")
        let client = APIClient(base: { Self.gateway }, ownerKey: { _ in nil }, transport: { request, _ in
            await gate.enter()
            return (Data(reply.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        })
        let task = Task { await NextStep.askNextStep(body, client: client, suite: suite) }
        await gate.waitUntilEntered()
        task.cancel()
        await gate.open()
        #expect(await task.value == nil)
        #expect(NextStep.cachedPick(body, suite: suite) == nil)
    }
}
