import Foundation
import Testing
@testable import WSPPrep

/// The mock interview coordinator (src/components/mock/MockCoordinator.tsx): its race test
/// (MockCoordinator.race.test.tsx), and the setup conversation as the web code ran it
/// (Apple/scripts/goldens/mock-coordinator.json): every scenario's thread, open card, coordinator
/// requests and saved interview after each card pick, Skip, Done, Adjust and own-words message, and
/// every suggested interview's opening for each role and record.
@MainActor
struct MockCoordinatorTests {
    // MARK: Fixture

    struct Golden: Decodable {
        struct Option: Decodable, Equatable {
            var label: String
            var tag: String?
            var line: String?
            var disabled: String?
            var pressed: String?
        }

        struct Card: Decodable, Equatable {
            var title: String
            var options: [Option]
            var footer: String?
        }

        struct Block: Decodable, Equatable {
            var student: String?
            var question: String?
            var answer: String?
            var coach: [String]?
        }

        struct Step: Decodable {
            var thread: [Block]
            var card: Card?
            var requests: [AIReplies.JSONValue]
        }

        struct Action: Decodable {
            var pick: Int?
            var toggle: Int?
            var done: Bool?
            var skip: Bool?
            var adjust: Bool?
            var say: String?
            var reply: AIReplies.JSONValue?
        }

        struct Saved: Decodable {
            var role: String
            var setup: Mock.Setup
            var setupTurns: [Progress.SetupTurn]
        }

        struct Scenario: Decodable {
            var name: String
            var role: String
            var backup: String
            var start: String?
            var message: String?
            var first: AIReplies.JSONValue?
            var actions: [Action]
            var steps: [Step]
            var saved: [Saved]
        }

        struct Opening: Decodable {
            var role: String
            var backup: String
            var id: String
            var thread: [Block]
            var card: Card
            var saved: [Saved]
        }

        var scenarios: [Scenario]
        var openings: [Opening]
    }

    /// The coordinator route as the web's transport answers: the queued reply when it passes the
    /// reply check, else nothing. Records each request as sent.
    @MainActor final class FakeCoordinator {
        var replies: [AIReplies.JSONValue?] = []
        var requests: [AIReplies.JSONValue] = []
        var started: [String] = []

        func call(_ request: InterviewAI.CoordinatorRequest<Mock.Setup>) async -> InterviewAI.CoordinatorReply? {
            if let data = try? JSONEncoder().encode(request),
               let value = try? JSONDecoder().decode(AIReplies.JSONValue.self, from: data) {
                requests.append(value)
            }
            let reply = replies.isEmpty ? nil : replies.removeFirst()
            return InterviewAI.accept(reply, AIReplies.coordinatorReply(request.roles, request.topics))
        }
    }

    static func blocks(_ turns: [Progress.SetupTurn]) -> [Golden.Block] {
        SetupThread.blocks(turns).map { block in
            switch block {
            case .student(let text): Golden.Block(student: text)
            case .answered(let question, let answer): Golden.Block(question: question, answer: answer)
            case .coach(let lines): Golden.Block(coach: lines)
            }
        }
    }

    static func card(_ model: MockCoordinatorModel) -> Golden.Card {
        let multi = model.step == .topics
        return Golden.Card(
            title: model.cardTitle,
            options: model.cardOptions.map { o in
                Golden.Option(
                    label: o.label, tag: o.tag, line: o.disabled ?? o.detail, disabled: o.disabled,
                    pressed: multi ? (model.picked.contains(o.id) ? "true" : "false") : nil
                )
            },
            footer: multi ? (model.picked.isEmpty ? "Done (disabled)" : "Done") : model.canSkip ? "Skip" : nil
        )
    }

    static func saved(_ store: ProgressStore) -> [(role: String, setup: Mock.Setup, turns: [Progress.SetupTurn])] {
        store.state.mocks.values.map { (role: $0.role, setup: Mock.Setup($0.setup), turns: $0.setupTurns ?? []) }
    }

    static func expectSaved(_ store: ProgressStore, _ expected: [Golden.Saved], _ name: String) {
        let got = saved(store)
        #expect(got.count == expected.count, "\(name)")
        guard let mine = got.first, let theirs = expected.first else { return }
        #expect(mine.role == theirs.role, "\(name)")
        #expect(mine.setup == theirs.setup, "\(name)")
        #expect(mine.turns == theirs.setupTurns, "\(name)")
    }

    // MARK: Parity

    @Test func scenariosMatchTheWeb() async throws {
        let golden = try MetaOrderGoldens.load(Golden.self, "mock-coordinator")
        let catalog = try await ContentStore.shared.content()
        #expect(!golden.scenarios.isEmpty)
        // Both ends: interviews started, and a setup that never got there.
        #expect(golden.scenarios.contains { !$0.saved.isEmpty })
        #expect(golden.scenarios.contains { $0.saved.isEmpty })
        for s in golden.scenarios {
            let store = ProgressStore(fileURL: nil)
            try store.restoreBackup(s.backup, in: catalog)
            let fake = FakeCoordinator()
            if s.message != nil { fake.replies.append(s.first) }
            let model = MockCoordinatorModel(
                start: s.start, appRole: s.role, progress: store, catalog: catalog,
                coordinator: { await fake.call($0) }, onStart: { fake.started.append($0) }
            )
            // The start screen's hand-off runs once, with or without a message (the web's sentFirst).
            if model.takeFirst(), let message = s.message { await model.say(message) }
            #expect(!model.takeFirst())
            for (i, step) in s.steps.enumerated() {
                if i > 0 {
                    let a = s.actions[i - 1]
                    fake.requests = []
                    if let n = a.pick {
                        model.pick(model.cardOptions[n])
                    } else if let n = a.toggle {
                        model.toggle(model.cardOptions[n].id)
                    } else if a.done == true {
                        model.doneTopics()
                    } else if a.skip == true {
                        model.skip()
                    } else if a.adjust == true {
                        model.adjust()
                    } else if let say = a.say {
                        fake.replies.append(a.reply)
                        await model.say(say)
                    }
                }
                #expect(Self.blocks(model.turns) == step.thread, "\(s.name), step \(i)")
                #expect(fake.requests == step.requests, "\(s.name), step \(i)")
                if let card = step.card {
                    #expect(fake.started.isEmpty, "\(s.name), step \(i)")
                    #expect(Self.card(model) == card, "\(s.name), step \(i)")
                } else {
                    #expect(fake.started.count == 1, "\(s.name), step \(i)")
                }
            }
            Self.expectSaved(store, s.saved, s.name)
            if let id = fake.started.first { #expect(store.state.mocks[id] != nil, "\(s.name)") }
        }
    }

    @Test func suggestedInterviewsOpenAsOnTheWeb() async throws {
        let golden = try MetaOrderGoldens.load(Golden.self, "mock-coordinator")
        let catalog = try await ContentStore.shared.content()
        #expect(Set(golden.openings.map(\.role)) == Set(Curriculum.ROLES))
        #expect(golden.openings.contains { $0.saved.isEmpty })
        #expect(golden.openings.contains { !$0.saved.isEmpty })
        for o in golden.openings {
            let store = ProgressStore(fileURL: nil)
            try store.restoreBackup(o.backup, in: catalog)
            let fake = FakeCoordinator()
            let model = MockCoordinatorModel(
                start: o.id, appRole: o.role, progress: store, catalog: catalog,
                coordinator: { await fake.call($0) }, onStart: { fake.started.append($0) }
            )
            #expect(Self.blocks(model.turns) == o.thread, "\(o.role) \(o.id)")
            #expect(Self.card(model) == o.card, "\(o.role) \(o.id)")
            model.pick(model.cardOptions[0])
            Self.expectSaved(store, o.saved, "\(o.role) \(o.id)")
        }
    }

    // MARK: Race safety (MockCoordinator.race.test.tsx, M-31)

    /// A coordinator call that answers only when the test says.
    @MainActor final class Pending {
        var waiting: CheckedContinuation<InterviewAI.CoordinatorReply?, Never>?

        func call(_ request: InterviewAI.CoordinatorRequest<Mock.Setup>) async -> InterviewAI.CoordinatorReply? {
            await withCheckedContinuation { waiting = $0 }
        }

        func waitForCall() async {
            for _ in 0..<1_000 where waiting == nil { await Task.yield() }
        }

        func finish(_ reply: InterviewAI.CoordinatorReply?) {
            let c = waiting
            waiting = nil
            c?.resume(returning: reply)
        }
    }

    static func startNow(_ text: String) -> InterviewAI.CoordinatorReply {
        InterviewAI.CoordinatorReply(
            role: "unchanged", mix: "technical", topics_changed: false, topics: [], difficulty: "adaptive",
            length: "quick", source: "all", all_of_list: false, start: true, reply: text, note: ""
        )
    }

    static func says(_ turns: [Progress.SetupTurn], _ text: String) -> Bool {
        let data = (try? JSONEncoder().encode(turns)) ?? Data()
        return String(decoding: data, as: UTF8.self).contains(text)
    }

    @Test func aFixedListOpensOnItsConfirmationKeepsItThroughDifficultyAndDropsItOnLength() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        var started: [String] = []
        let list = Mock.List(name: "Valuation drills", numbers: ["VAL-3", "ACC-1"])
        let model = MockCoordinatorModel(
            start: nil, list: list, appRole: "Investment Banking", progress: store, catalog: catalog,
            onStart: { started.append($0) }
        )
        #expect(model.step == .confirm)
        #expect(Self.says(model.turns, "Here’s your interview: “Valuation drills” for Investment Banking, all 2 questions, adaptive difficulty."))
        func pick(_ id: String) { model.pick(model.cardOptions.first { $0.id == id }!) }
        pick("adjust"); pick("difficulty"); pick("standard")
        #expect(model.setup.list == list && model.setup.count == 2 && model.setup.difficulty == .standard)
        pick("adjust"); pick("length"); pick("quick")
        #expect(model.setup.list == nil && model.setup.count == nil && model.setup.whole == nil)
        pick("start")
        #expect(started.count == 1)
        // A list kept to the start is the saved interview's own.
        let fresh = MockCoordinatorModel(
            start: nil, list: list, appRole: "Investment Banking", progress: store, catalog: catalog,
            onStart: { started.append($0) }
        )
        fresh.pick(fresh.cardOptions.first { $0.id == "start" }!)
        let id = try #require(started.last)
        let saved = try #require(store.mockById(id))
        #expect(saved.setup.list == list && Progress.mockTitle(saved) == "Valuation drills")
    }

    @Test func resetPreventsAPendingSetupFromCreatingAnInterview() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let pending = Pending()
        var started: [String] = []
        let model = MockCoordinatorModel(
            start: nil, appRole: "Investment Banking", progress: store, catalog: catalog,
            coordinator: { await pending.call($0) }, onStart: { started.append($0) }
        )
        let first = Task { await model.say("Start now") }
        await pending.waitForCall()
        #expect(pending.waiting != nil)
        store.resetProgress()
        pending.finish(Self.startNow("Synthetic late reply."))
        await first.value
        #expect(store.state.mocks.isEmpty)
        #expect(started.isEmpty)
        #expect(!Self.says(model.turns, "Synthetic late reply."))
        #expect(!model.busy)

        let second = Task { await model.say("Fresh setup") }
        await pending.waitForCall()
        pending.finish(Self.startNow("Fresh setup ready."))
        await second.value
        let saved = Array(store.state.mocks.values)
        #expect(saved.count == 1)
        #expect(started == saved.map(\.id))
        #expect(!Self.says(saved.first?.setupTurns ?? [], "Start now"))
    }

    @Test func aReplyResolvedWhileAwayAsksInsteadOfStarting() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let pending = Pending()
        var started: [String] = []
        let model = MockCoordinatorModel(
            start: nil, appRole: "Investment Banking", progress: store, catalog: catalog,
            coordinator: { await pending.call($0) }, onStart: { started.append($0) }
        )
        let call = Task { await model.say("Start now") }
        await pending.waitForCall()
        model.active = false
        pending.finish(Self.startNow("Ready when you are."))
        await call.value
        #expect(store.state.mocks.isEmpty)
        #expect(started.isEmpty)
        #expect(model.step == .confirm)
        // Away, nothing new is sent.
        await model.say("Hello?")
        #expect(pending.waiting == nil)
        #expect(!Self.says(model.turns, "Hello?"))
    }

    // MARK: Rules

    @Test func nextStepAsksTheFirstUndecidedSetting() {
        typealias M = MockCoordinatorModel
        #expect(M.nextStep([], false) == .role)
        #expect(M.nextStep([.role], true) == .mix)
        #expect(M.nextStep([.role, .mix], true) == .topics)
        #expect(M.nextStep([.role, .mix], false) == .difficulty)
        #expect(M.nextStep([.role, .mix, .difficulty], true) == .topics)
        #expect(M.nextStep([.role, .mix, .topics, .difficulty], true) == .confirm)
    }

    // MARK: The confirmation card (Figma 61)

    @Test func theConfirmationCardNamesAndSizesAFormatInterview() {
        var setup = Mock.DEFAULT_SETUP
        setup.format = .coffeeChat
        setup.count = 4
        setup.difficulty = .standard
        let s = MockCoordinatorModel.summary(
            setup, "Investment Banking", available: nil, title: "Coffee chat", line: "", sentence: false, note: nil)
        #expect(s.title == "Coffee chat")
        #expect(s.meta == "4 questions · about 10 min · 90 s an answer")
        #expect(s.lines == ["Feedback comes at the end."])
        #expect(s.facts.map(\.value) == ["4", "10", "90 s"])
        #expect(s.facts.map(\.unit) == ["questions", "min", "per answer"])
    }

    @Test func aCustomConfirmationKeepsTheWholeSetupAndWhatTheCoordinatorSaid() {
        let s = MockCoordinatorModel.summary(
            Mock.DEFAULT_SETUP, "Investment Banking", available: nil, title: nil, line: "Adaptive it is.", sentence: true,
            note: nil)
        #expect(s.title == "Full interview")
        #expect(s.meta.hasSuffix("adaptive difficulty"))
        #expect(s.lines.first == "Adaptive it is.")
        #expect(s.lines.last == "Feedback comes at the end.")
        #expect(s.lines.contains { $0.hasPrefix("A full Investment Banking interview") })
    }
}
