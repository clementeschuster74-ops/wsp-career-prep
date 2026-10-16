import Foundation
import Testing
@testable import WSPPrep

/// NextStep (src/data/nextStep.ts) against the web code's outputs (next-step.json, written by
/// Apple/scripts/goldens/next-step.goldens.ts) and src/data/nextStep.test.ts: every rule step, each
/// topic's next step, the learner summary and the request body for the same progress, weak spots,
/// goals, role, depth and time the web was given; the cache key's hash; and the AI pick's checks and
/// cache against a scripted gateway. The goldens are dated at noon UTC, so local days match in most
/// time zones.
struct NextStepTests {
    struct Golden: Decodable {
        struct Goals: Decodable {
            let interviewDate: String?
            let bank: String
            let weeklyGoal: Int
        }
        struct Weak: Decodable {
            let lesson: String
            let concepts: [String]
        }
        struct Topic: Decodable {
            let topic: String
            let action: NextStep.Action?
            let coach: NextStep.Action?
        }
        struct Case: Decodable {
            let name: String
            let role: String
            let depth: String
            let goals: Goals
            let now: Double
            let weak: [Weak]
            let progress: Progress.State
            let steps: [NextStep.Step]
            let learner: NextStep.Summary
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

    /// The web's text with the native fix to the interview-day placement step (web-fixes.md).
    private static func fixed(_ web: String) -> String {
        web.replacingOccurrences(of: "the 0 days to your interview", with: "today's interview")
    }

    @Test func stepsSummaryAndBodyMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        for c in golden.cases {
            let goals = GoalsStore.Goals(interviewDate: c.goals.interviewDate, bank: c.goals.bank, weeklyGoal: c.goals.weeklyGoal)
            let weak = c.weak.map { WeakLessons.Entry(lesson: $0.lesson, concepts: $0.concepts) }
            let card = Readiness.reportCard(c.role, c.depth, c.progress.drills, in: catalog)
            let steps = NextStep.nextSteps(card, c.progress, c.role, goals, weak, now: c.now, in: catalog)
            #expect(steps == c.steps.map { var s = $0; s.detail = Self.fixed(s.detail); return s }, "\(c.name)")
            let learner = NextStep.learnerSummary(card, c.progress, c.role, goals, weak, now: c.now, in: catalog)
            #expect(learner == c.learner, "\(c.name)")
            // The same JSON as the web's body (key order aside).
            let body = NextStep.requestBody(steps, learner)
            #expect(Progress.parse(Data(body.utf8)) == Progress.parse(Data(Self.fixed(c.body).utf8)), "\(c.name)")
            #expect(card.topics.map(\.topic) == c.topics.map(\.topic), "\(c.name)")
            for (t, w) in zip(card.topics, c.topics) {
                #expect(NextStep.topicAction(t, c.progress.drills) == w.action, "\(c.name) \(t.topic)")
                #expect(NextStep.topicAction(t, c.progress.drills, coach: true) == w.coach, "\(c.name) \(t.topic)")
            }
            // nextStep.test.ts: every step routable, ids unique, the closing mock interview present.
            #expect(Set(steps.map(\.id)).count == steps.count, "\(c.name)")
            #expect(steps.allSatisfy { $0.action.to.hasPrefix("/") }, "\(c.name)")
            #expect(steps.contains { $0.id == "mock:new" }, "\(c.name)")
        }
        // Every rule and every topic step is covered.
        let ids = golden.cases.flatMap { $0.steps.map(\.id) }
        for prefix in ["mock:mock-", "study:", "placement", "plan:", "topic:", "mock:new", "weak:", "tagged:weak", "set:"] {
            #expect(ids.contains { $0.hasPrefix(prefix) }, "\(prefix)")
        }
        let labels = golden.cases.flatMap { $0.topics.map { $0.action?.label ?? "Done" } }
        for label in ["Practice", "Redo 1 under 5", "Raise to 8.5+", "Done"] {
            #expect(labels.contains(label), "\(label)")
        }
        #expect(labels.contains { $0.hasSuffix("scored 5–7") })
        #expect(golden.cases.flatMap(\.topics).contains { $0.action?.reason?.contains("sometimes-asked") == true })
    }

    /// nextStep.test.ts: a new student's first step is a topic's drill and the last is a mock
    /// interview; with an interview date ahead and no test yet, the placement test comes first; the
    /// web test's student gets the weak spot's session, the question marked Weak and the set holding
    /// it after the mock interview, and the same first step.
    @Test func theRulesOrder() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        let byName = Dictionary(uniqueKeysWithValues: golden.cases.map { ($0.name, $0) })
        let fresh = try #require(byName["new Investment Banking focused"])
        let first = try #require(fresh.steps.first)
        #expect(first.id.hasPrefix("topic:"))
        #expect(first.action.label == "Start drill")
        #expect(fresh.steps.last?.id == "mock:new")
        #expect(byName["date in 30"]?.steps.first?.id == "placement")
        #expect(byName["date passed"]?.steps.contains { $0.id == "placement" } == false)

        let web = try #require(byName["web test"])
        let ids = web.steps.map(\.id)
        let mock = try #require(ids.firstIndex(of: "mock:new"))
        let lesson = try #require(catalog.question(id: "acc-statements-001")).lesson
        #expect(Array(ids[(mock + 1)...]) == ["weak:\(lesson)", "tagged:weak", "set:set-a"])
        #expect(web.steps.first == first)
    }

    /// nextStep.test.ts: the learner summary is made of saved facts, newest first.
    /// The placement step names the days left: today's interview, the day, or the N days.
    @Test func thePlacementStepNamesTheDaysLeft() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        for (name, span) in ["date in 0": "today's interview", "date in 1": "the day to your interview", "date in 30": "the 30 days to your interview"] {
            let c = try #require(golden.cases.first { $0.name == name })
            let goals = GoalsStore.Goals(interviewDate: c.goals.interviewDate, bank: c.goals.bank, weeklyGoal: c.goals.weeklyGoal)
            let card = Readiness.reportCard(c.role, c.depth, c.progress.drills, in: catalog)
            let weak = c.weak.map { WeakLessons.Entry(lesson: $0.lesson, concepts: $0.concepts) }
            let steps = NextStep.nextSteps(card, c.progress, c.role, goals, weak, now: c.now, in: catalog)
            let detail = try #require(steps.first { $0.id == "placement" }?.detail)
            #expect(detail.hasSuffix("Your plan for \(span) is built from it."), "\(name)")
        }
    }

    @Test func theLearnerSummaryIsSavedFactsNewestFirst() async throws {
        let catalog = try await ContentStore.shared.content()
        let id = "acc-statements-001"
        let number = try #require(catalog.question(id: id)).number
        var progress = Progress.State()
        progress.starred[id] = true
        progress.log = [Progress.Activity(at: 1_000, type: .star, id: id, set: nil)]
        progress.drills[id] = Progress.DrillRecord(
            verdict: .almost, at: 2_000, asked: nil,
            attempts: [Progress.Attempt(at: 2_000, verdict: .almost, points: [.hit, .missed], helped: nil, wording: nil, takeaway: nil)]
        )
        let role = "Investment Banking"
        let card = Readiness.reportCard(role, "focused", progress.drills, in: catalog)
        let s = NextStep.learnerSummary(card, progress, role, GoalsStore.DEFAULT, now: 3_000, in: catalog)
        #expect(s.recent.map(\.did) == ["answered \(number) (Accounting), scored 5/10", "starred \(number)"])
        #expect(s.role == role)
        #expect(s.interviewDate == nil)
        #expect(s.placementTest == "not taken")
        // Written with the web's nulls, not left out.
        let raw = Progress.raw(s)
        #expect(raw["interviewDate"] == .null)
        #expect(raw["daysToInterview"] == .null)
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

    private struct Learner: Encodable {
        let role: String
        var more: Int?
    }

    private static func steps() async throws -> [NextStep.Step] {
        let catalog = try await ContentStore.shared.content()
        let card = Readiness.reportCard("Investment Banking", "focused", [:], in: catalog)
        return NextStep.nextSteps(card, Progress.State(), "Investment Banking", GoalsStore.DEFAULT, in: catalog)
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
        let body = NextStep.requestBody(offered, Learner(role: "Investment Banking"))
        let server = Server([(Self.reply(offered[1].id, "Why."), 200), (Self.reply("made-up", "Why."), 200)])
        let client = Self.client(server)
        let pick = NextStep.Pick(id: offered[1].id, reason: "Why.")
        #expect(await NextStep.askNextStep(body, client: client, suite: suite) == pick)
        #expect(await NextStep.askNextStep(body, client: client, suite: suite) == pick)
        #expect(await server.calls == 1)

        // A changed request asks again; an id that wasn't offered is no pick.
        let other = NextStep.requestBody(offered, Learner(role: "Investment Banking", more: 1))
        #expect(await NextStep.askNextStep(other, client: client, suite: suite) == nil)
        #expect(await server.calls == 2)

        // No key (503): no pick, and it isn't asked again right away.
        let third = NextStep.requestBody(offered, Learner(role: "Investment Banking", more: 2))
        let down = Server([("{}", 503)])
        #expect(await NextStep.askNextStep(third, client: Self.client(down), suite: suite) == nil)
        #expect(await NextStep.askNextStep(third, client: Self.client(down), suite: suite) == nil)
        #expect(await down.calls == 1)

        // A blank reason, or one that isn't text, is no pick; a long one is cut to 300.
        let blank = Server([(Self.reply(offered[0].id, "   "), 200)])
        let fourth = NextStep.requestBody(offered, Learner(role: "Investment Banking", more: 3))
        #expect(await NextStep.askNextStep(fourth, client: Self.client(blank), suite: suite) == nil)
        let number = Server([("{\"id\":\"\(offered[0].id)\",\"reason\":42}", 200)])
        let fifth = NextStep.requestBody(offered, Learner(role: "Investment Banking", more: 4))
        #expect(await NextStep.askNextStep(fifth, client: Self.client(number), suite: suite) == nil)
        let long = Server([(Self.reply(offered[0].id, "  " + String(repeating: "x", count: 400)), 200)])
        let sixth = NextStep.requestBody(offered, Learner(role: "Investment Banking", more: 5))
        #expect(await NextStep.askNextStep(sixth, client: Self.client(long), suite: suite)?.reason == String(repeating: "x", count: 300))
    }

    /// nextStep.test.ts: corrupt or future-dated cached picks are rejected instead of bypassing the
    /// reply's checks.
    @Test func corruptOrFutureCachedPicksAreRejected() async throws {
        let suite = Self.suite()
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let defaults = try #require(UserDefaults(suiteName: suite))
        let offered = try await Self.steps()
        let body = NextStep.requestBody(offered, Learner(role: "Investment Banking"))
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
        let body = NextStep.requestBody(offered, Learner(role: "Investment Banking"))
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
