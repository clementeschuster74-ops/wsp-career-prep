import Foundation
import Testing
@testable import WSPPrep

/// The drill's flow (src/components/questions/DrillPanel.tsx) against its four web tests, on the
/// bundled ACC-5 with the same inputs and expected outputs: DrillPanel.ai.test.tsx (AI coaching,
/// the fragment nudge), DrillPanel.stuck.test.tsx (the rules flow for "I don't know"),
/// DrillPanel.storage.test.tsx (late results after a reset or a deleted own question, in the drill
/// and in the in-place study session) and DrillPanel.test.tsx (voice mode). The web fakes `fetch`
/// and the browser's mic and voice; here the model takes fake AI calls, a fake recognizer and a
/// fake voice. DOM assertions (roles, focus) become the model's state: "Drill result" is a result
/// message, the orb's "Listening" image is `phase == .listening`.
@MainActor struct DrillPanelTests {
    // MARK: Fakes

    @MainActor final class FakeSpeech: ConversationSpeech {
        var listening = false
        var transcript = ""
        var error: String?
        var starts = 0

        func start(from: String) {
            starts += 1
            listening = true
            transcript = from
        }

        func stop() { listening = false }
        func level() -> Double? { nil }
    }

    @MainActor final class FakeVoice: ConversationSpeaker {
        var speaking = false
        var spoken: [String] = []
        var ends: [(@MainActor () -> Void)?] = []

        func say(_ text: String, onEnd: (@MainActor () -> Void)?) -> Task<Void, Never> {
            spoken.append(text)
            ends.append(onEnd)
            speaking = true
            return Task {}
        }

        func hush() { speaking = false }

        /// The line `i` finishes playing.
        func finish(_ i: Int) {
            speaking = false
            ends[i]?()
        }
    }

    /// A reply that waits until the test lets it through (the web's `pending()`).
    @MainActor final class Gate<T: Sendable> {
        private var waiters: [CheckedContinuation<T, Never>] = []
        private(set) var calls = 0

        func wait() async -> T {
            calls += 1
            return await withCheckedContinuation { waiters.append($0) }
        }

        func open(_ value: T) {
            let waiting = waiters
            waiters = []
            for w in waiting { w.resume(returning: value) }
        }
    }

    @MainActor final class Recorder<T> {
        private(set) var items: [T] = []
        func add(_ item: T) { items.append(item) }
    }

    @MainActor struct Harness {
        let catalog: Catalog
        let progress = ProgressStore(fileURL: nil)
        let drafts = DraftStore(defaults: nil)
        let speech = FakeSpeech()
        let voice = FakeVoice()
        let suite = "DrillPanelTests-\(UUID().uuidString)"
        var ai = DrillPanelTests.offline()

        var defaults: UserDefaults { UserDefaults(suiteName: suite)! }

        func model(_ x: Question, _ mode: DrillMode) -> DrillPanelModel {
            DrillPanelModel(
                question: x, startMode: mode, catalog: catalog, progress: progress, drafts: drafts,
                speech: speech, voice: voice, ai: ai, defaults: defaults, voiceAvailable: true)
        }

        func clean() { UserDefaults().removePersistentDomain(forName: suite) }
    }

    /// No AI here (every call fails, the Coach doesn't answer), so this is the rule-based flow, as
    /// the web's test setup.
    static func offline() -> DrillPanelModel.AI {
        DrillPanelModel.AI(
            attempt: { _, _ in nil }, chat: { _, _, _, _ in nil }, explain: { _, _ in nil }, study: { _ in nil },
            reach: { false })
    }

    static func acc5() async throws -> (Catalog, Question) {
        let catalog = try await ContentStore.shared.content()
        return (catalog, try #require(catalog.question(number: "ACC-5")))
    }

    /// Lets the drill's tasks run until `condition` holds.
    func until(_ condition: () -> Bool) async {
        for _ in 0..<10_000 {
            if condition() { return }
            await Task.yield()
        }
    }

    func say(_ m: DrillPanelModel, _ text: String) async {
        m.setDraft(text)
        await m.send()?.value
    }

    static let scored = DrillAI.AIAttempt(
        quality: .strong, results: [.hit, .hit, .hit], notes: ["", "", ""], fell_into_trap: false,
        takeaway: "", missed: [], reply: "Synthetic completed score")

    // MARK: DrillPanel.hint.test.tsx

    @Test func aHintComesFromTheQuestionAndCapsTheResultAtAlmostThere() async throws {
        let (catalog, x) = try await Self.acc5()
        var h = Harness(catalog: catalog)
        defer { h.clean() }
        h.ai.attempt = { _, _ in Self.scored }
        let m = h.model(x, .chat)
        await say(m, "hint")
        #expect(m.messages.last?.text == Drill.hintsFor(x).first)
        m.hintNow()
        m.hintNow()
        #expect(m.messages.last?.text == Drill.NO_MORE_HINTS)
        await say(m, DrillTests.fullAnswer)
        let saved = try #require(h.progress.state.drills[x.id]?.attempts?.last)
        #expect(saved.hinted == true)
        #expect(Progress.lastScore(h.progress.state.drills[x.id]) == 9)
    }

    @Test func answeringWithTheAnswerOnScreenCountsAsHelped() async throws {
        let (catalog, x) = try await Self.acc5()
        var h = Harness(catalog: catalog)
        defer { h.clean() }
        h.ai.attempt = { _, _ in Self.scored }
        let m = h.model(x, .chat)
        m.answerShown = true
        await say(m, DrillTests.fullAnswer)
        #expect(h.progress.state.drills[x.id]?.attempts?.last?.helped == true)
        #expect(m.messages.last?.text == "Synthetic completed score")
    }

    // MARK: DrillPanel.ai.test.tsx

    @Test func withAICoachesOneRetryInItsOwnWordsThenScoresAndDebriefs() async throws {
        let (catalog, x) = try await Self.acc5()
        var h = Harness(catalog: catalog)
        defer { h.clean() }
        let calls = Recorder<DrillAI.AttemptTurn>()
        h.ai.attempt = { _, turn in
            calls.add(turn)
            return turn.attempt == .first
                ? DrillAI.AIAttempt(
                    quality: .partial, results: [.hit, .missed, .partial],
                    notes: ["You nailed the non-cash point.", "No mention of capex.", "Tax shield only hinted."],
                    fell_into_trap: true, takeaway: "", missed: [],
                    reply: "Right, it cuts net income without cash leaving. Think about when the cash left. Try it once more.")
                : DrillAI.AIAttempt(
                    quality: .strong, results: [.hit, .hit, .hit],
                    notes: ["Clear.", "Now you placed it in investing.", "Tax shield covered."],
                    fell_into_trap: false, takeaway: "", missed: [],
                    reply: "Much better. You added where the cash went. Keep the tax shield line crisp.")
        }
        let m = h.model(x, .chat)
        await say(m, "It is non-cash, so you add it back.")
        // The AI's coaching, not the stock line
        #expect(m.messages.last?.text.contains("Think about when the cash left. Try it once more.") == true)

        await say(m, "Non-cash, the cash went out as capex, and it saves taxes.")
        let result = try #require(m.messages.last)
        #expect(result.from == .result)
        // The debrief is part of the result, and a full score needs no stronger version
        #expect(result.text == "Much better. You added where the cash went. Keep the tax shield line crisp.")
        let score = try #require(result.score)
        #expect(DrillResultCard.ten(score) == 10)
        #expect(score.first == 5)
        #expect(score.by == .ai)

        // One interviewer across the drill: each call sees the conversation so far, and the retry is final
        #expect(calls.items.map { [$0.attempt.rawValue, $0.`final` ? 1 : 0] } == [[1, 0], [2, 1]])
        #expect(calls.items[1].history.count > 2)
    }

    @Test func aRetryThatOnlyGivesAPieceIsAskedOnceMoreForTheWholeAnswer() async throws {
        let (catalog, x) = try await Self.acc5()
        var h = Harness(catalog: catalog)
        defer { h.clean() }
        let seen = Recorder<DrillAI.AttemptTurn>()
        h.ai.attempt = { _, turn in
            seen.add(turn)
            if turn.attempt == .first {
                return DrillAI.AIAttempt(
                    quality: .partial, results: [.hit, .missed, .missed], notes: ["Right.", "No capex.", "No tax shield."],
                    fell_into_trap: false, takeaway: "", missed: [],
                    reply: "Good start. Think about when the cash left. Give me the whole answer again.")
            }
            if turn.nudged != true {
                return DrillAI.AIAttempt(
                    quality: .fragment, results: [.missed, .hit, .missed], notes: ["", "", ""],
                    fell_into_trap: false, takeaway: "", missed: [],
                    reply: "That’s one piece. Give me the full answer from the top.")
            }
            return DrillAI.AIAttempt(
                quality: .strong, results: [.hit, .hit, .hit], notes: ["Clear.", "Capex placed.", "Tax shield covered."],
                fell_into_trap: false, takeaway: "", missed: [], reply: "That’s the whole answer, nicely put together.")
        }
        let m = h.model(x, .chat)
        await say(m, "It is non-cash, so you add it back.")
        #expect(m.messages.last?.text.contains("Give me the whole answer again.") == true)
        await say(m, "The cash went out as capex.")
        #expect(m.messages.last?.text.contains("Give me the full answer from the top.") == true)
        #expect(!m.messages.contains { $0.from == .result })

        await say(m, "Non-cash, the cash went out as capex, and it saves taxes.")
        let score = try #require(m.messages.last?.score)
        #expect(DrillResultCard.ten(score) == 10)
        #expect(seen.items.map { "\($0.attempt.rawValue) \($0.nudged == true)" } == ["1 false", "2 false", "2 true"])
    }

    // MARK: DrillPanel.stuck.test.tsx

    @Test func iDontKnowIsAskedAgainThenTaughtThenScoredHonestly() async throws {
        let (catalog, x) = try await Self.acc5()
        let h = Harness(catalog: catalog)
        defer { h.clean() }
        let m = h.model(x, .chat)

        // The drill opened with one of the question's wordings (picked at random)
        let wordings = [x.q] + (x.variants ?? [])
        let first = m.messages[0].text
        #expect(wordings.contains(first))

        // First "I don't know": not scored; the question is asked again, in a different wording
        await say(m, "I don't know")
        let lead = "No problem, let’s try that again. "
        let again = try #require(m.messages.last?.text)
        #expect(again.hasPrefix(lead))
        let reasked = String(again.dropFirst(lead.count))
        #expect(wordings.contains(reasked))
        #expect(reasked != first)
        #expect(!m.messages.contains { $0.from == .result })

        // Still stuck: a short explanation, then asked to say it back
        await say(m, "no idea")
        #expect(m.messages.last?.text.hasSuffix("Now give me the answer in your own words.") == true)

        // Saying it back is scored with no follow-up, and counts as Needs work
        await say(
            m,
            "Depreciation lowers net income but is not a cash outflow; the cash went out earlier as capex in investing; its only cash effect is the tax shield.")
        let score = try #require(m.messages.last?.score)
        #expect((0...4).contains(DrillResultCard.ten(score)))
        #expect(score.helped == true)
        // Saved as Needs work, so Focus Areas can bring it back
        #expect(h.progress.state.drills[x.id]?.verdict == .needsWork)
    }

    // MARK: DrillPanel.storage.test.tsx

    @Test func aResetDuringScoringWinsOverALateResultWhileAFreshTurnStillWorks() async throws {
        let (catalog, x) = try await Self.acc5()
        var h = Harness(catalog: catalog)
        defer { h.clean() }
        let reply = Gate<DrillAI.AIAttempt?>()
        h.ai.attempt = { _, _ in
            if reply.calls == 0 { return await reply.wait() }
            return Self.scored
        }
        let m = h.model(x, .chat)
        m.setDraft("Synthetic first answer")
        let late = m.send()
        await until { reply.calls == 1 }
        #expect(reply.calls == 1)
        h.progress.resetProgress()
        reply.open(Self.scored)
        await late?.value
        #expect(h.progress.state.drills.isEmpty)
        #expect(!m.messages.contains { $0.from == .result })

        await say(m, "Synthetic fresh answer")
        #expect(m.messages.contains { $0.from == .result })
        #expect(h.progress.state.drills.count == 1)
    }

    @Test func deletingAnOwnQuestionDuringScoringDoesNotRecreateItsDrillHistory() async throws {
        let (catalog, _) = try await Self.acc5()
        var h = Harness(catalog: catalog)
        defer { h.clean() }
        let mine = try h.progress.saveMine(
            WSPPrep.Progress.MineDraft(
                id: nil, q: "Synthetic question", a: "Synthetic answer", keyPoints: ["A", "B", "C"], difficulty: .easy,
                topic: nil),
            in: catalog)
        let own = try #require(h.progress.ownQuestion(mine.id))
        let reply = Gate<DrillAI.AIAttempt?>()
        h.ai.attempt = { _, _ in await reply.wait() }
        let m = h.model(own, .chat)
        m.setDraft("Synthetic answer")
        let late = m.send()
        await until { reply.calls == 1 }
        h.progress.deleteMine(mine.id)
        reply.open(Self.scored)
        await late?.value
        #expect(h.progress.state.mine[mine.id] == nil)
        #expect(h.progress.state.drills[mine.id] == nil)
        #expect(!m.messages.contains { $0.from == .result })
    }

    @Test(arguments: [false, true])
    func aResetDuringStudyExcludesOldWorkAndPermitsAFreshTurn(established: Bool) async throws {
        let (catalog, x) = try await Self.acc5()
        var h = Harness(catalog: catalog)
        defer { h.clean() }
        h.ai.attempt = { _, _ in Self.scored }
        let pending = Gate<SessionAI.SessionReply?>()
        let fresh = Gate<SessionAI.SessionReply?>()
        let requests = Recorder<SessionAI.Request>()
        let priorCalls = established ? 2 : 1
        h.ai.reach = { true }
        h.ai.study = { body in
            requests.add(body)
            let n = requests.items.count
            if established && n == 1 {
                return SessionAI.SessionReply(
                    reply: "Synthetic earlier study", current: "earlier",
                    updates: [SessionAI.Update(concept: "earlier", status: .understood)])
            }
            if n == priorCalls { return await pending.wait() }
            return await fresh.wait()
        }
        let m = h.model(x, .chat)
        await say(m, "Synthetic answer")
        var late = m.becomeStudy()
        if established {
            await late?.value
            #expect(m.messages.contains { $0.text.contains("Synthetic earlier study") })
            m.setDraft("Synthetic earlier turn")
            late = m.send()
        }
        await until { requests.items.count == priorCalls }
        #expect(requests.items.count == priorCalls)
        // A study conversation is saved once the tutor's opening lands, not while it's on its way.
        #expect(h.progress.state.conversations.count == (established ? 1 : 0))
        let previousId = h.progress.state.conversations.keys.first

        h.progress.resetProgress()
        pending.open(
            SessionAI.SessionReply(
                reply: "Synthetic late study", current: "done",
                updates: [SessionAI.Update(concept: "synthetic", status: .understood)]))
        await late?.value
        #expect(h.progress.state.sessions.isEmpty)
        #expect(h.progress.state.conversations.isEmpty)
        #expect(!m.messages.contains { $0.text.contains("Synthetic late study") })

        m.setDraft("Synthetic fresh study turn")
        let turn = m.send()
        await until { requests.items.count == priorCalls + 1 }
        #expect(requests.items.count == priorCalls + 1)
        let sent = try #require(requests.items.last)
        #expect(sent.text == "Synthetic fresh study turn")
        #expect(sent.current == nil)
        #expect(sent.history.isEmpty)
        #expect(sent.fromDrill == nil)
        #expect(sent.status.isEmpty)
        let conversation = try #require(h.progress.state.conversations.values.first)
        #expect(conversation.id != previousId)
        #expect(conversation.messages == [WSPPrep.Progress.Message(from: .student, text: "Synthetic fresh study turn")])
        #expect(conversation.current == nil)
        #expect(conversation.covered.isEmpty)
        #expect(m.messages.contains { $0.text == "Synthetic answer" })
        if established { #expect(m.messages.contains { $0.text.contains("Synthetic earlier study") }) }

        fresh.open(
            SessionAI.SessionReply(
                reply: "Synthetic fresh study reply", current: "fresh",
                updates: [SessionAI.Update(concept: "fresh", status: .understood)]))
        await turn?.value
        #expect(m.messages.last?.text == "Synthetic fresh study reply")
        let saved = Array(h.progress.state.conversations.values)
        #expect(saved.count == 1)
        #expect(
            saved.first?.messages == [
                WSPPrep.Progress.Message(from: .student, text: "Synthetic fresh study turn"),
                WSPPrep.Progress.Message(from: .coach, text: "Synthetic fresh study reply"),
            ])
        #expect(saved.first?.covered == ["fresh"])
        #expect(saved.first?.current == "fresh")
        #expect(h.progress.state.sessions.values.first?.mapValues(\.status) == ["fresh": .understood])
        #expect(h.progress.state.drills.isEmpty)
    }

    // MARK: The study step without AI (owner decision 28)

    /// The Coach doesn't answer: the step shows not connected, nothing is started or saved, and
    /// the drill goes on with its own rules. Reconnect checks again.
    @Test func studyWithTheCoachNotConnectedStartsAndSavesNothing() async throws {
        let (catalog, x) = try await Self.acc5()
        var h = Harness(catalog: catalog)
        defer { h.clean() }
        h.ai.attempt = { _, _ in Self.scored }
        let studied = Recorder<SessionAI.Request>()
        h.ai.study = { body in
            studied.add(body)
            return nil
        }
        let m = h.model(x, .chat)
        await say(m, "Synthetic answer")
        let before = m.messages
        await m.becomeStudy()?.value
        #expect(m.studyUnavailable)
        #expect(!m.stage.isStudy)
        #expect(!m.busy)
        #expect(m.messages == before)
        #expect(studied.items.isEmpty)
        #expect(h.progress.state.conversations.isEmpty)
        #expect(h.progress.state.sessions.isEmpty)

        // The student carries on with the drill: the state goes, the drill answers as before.
        await say(m, "Synthetic follow-up")
        #expect(!m.studyUnavailable)
        #expect(!m.stage.isStudy)
        #expect(m.messages.last?.from != .student)
        #expect(h.progress.state.conversations.isEmpty)
    }

    /// Connected, a tutor call that fails shows Retry response (no canned reply), which sends the
    /// same turn again; the student's line stays saved as it was.
    @Test func aFailedStudyReplyOffersRetryWithTheSameTurn() async throws {
        let (catalog, x) = try await Self.acc5()
        var h = Harness(catalog: catalog)
        defer { h.clean() }
        h.ai.attempt = { _, _ in Self.scored }
        h.ai.reach = { true }
        // Every other call fails: the opening, its retry, a student turn, its retry.
        let requests = Recorder<SessionAI.Request>()
        h.ai.study = { body in
            requests.add(body)
            return requests.items.count.isMultiple(of: 2)
                ? SessionAI.SessionReply(reply: "Synthetic tutor reply", current: "c1", updates: []) : nil
        }
        let m = h.model(x, .chat)
        await say(m, "Synthetic answer")

        // The opening fails: Retry, no coach line, and no conversation saved (nothing in History
        // or Search); it's saved once the opening lands.
        let count = m.messages.count
        await m.becomeStudy()?.value
        #expect(m.stage.isStudy)
        #expect(m.studyFailed)
        #expect(m.messages.count == count)
        #expect(h.progress.state.conversations.isEmpty)
        await m.retryStudy()?.value
        #expect(!m.studyFailed)
        #expect(h.progress.state.conversations.count == 1)
        #expect(requests.items.count == 2)
        #expect(requests.items[1].text.isEmpty)
        #expect(m.messages.last?.text.hasSuffix("Synthetic tutor reply") == true)
        #expect(m.messages.last?.text.hasPrefix("OK, this question is covered in our") == true)

        // A student turn fails: their line is saved, Retry sends the same words.
        await say(m, "Synthetic study question")
        #expect(m.studyFailed)
        #expect(m.messages.last?.text == "Synthetic study question")
        let saved = try #require(h.progress.state.conversations.values.first)
        #expect(saved.messages.last == WSPPrep.Progress.Message(from: .student, text: "Synthetic study question"))
        await m.retryStudy()?.value
        #expect(!m.studyFailed)
        #expect(requests.items.last?.text == "Synthetic study question")
        #expect(m.messages.last?.text == "Synthetic tutor reply")
        #expect(h.progress.state.conversations.values.first?.messages.last == WSPPrep.Progress.Message(from: .coach, text: "Synthetic tutor reply"))
    }

    // MARK: DrillPanel.test.tsx (voice)

    @Test func voiceModeAskedAloudWordsHiddenWhileTalkingThenTheTranscriptInChat() async throws {
        let (catalog, x) = try await Self.acc5()
        let h = Harness(catalog: catalog)
        defer { h.clean() }
        let m = h.model(x, .voice)
        m.begin()

        // The interviewer asks, then listens. It opens with one of the question's wordings.
        let wordings = [x.q] + (x.variants ?? [])
        #expect(h.voice.spoken.count == 1)
        #expect(wordings.contains(h.voice.spoken[0]))
        h.voice.finish(0)
        #expect(m.phase == .listening)
        #expect(h.speech.starts == 1)
        // The student's words don't show while they talk
        h.speech.transcript = "Depreciation lowers net income but is not a cash outflow"
        #expect(!m.messages.contains { $0.text.contains("is not a cash outflow") })

        // Tapping the orb (or pausing) ends the turn; it goes straight to the interviewer
        await m.endTurn()

        // Short of strong: coaching is spoken, then the mic opens for one more full attempt
        #expect(h.voice.spoken.count == 2)
        h.voice.finish(1)
        #expect(h.speech.starts == 2)
        h.speech.transcript =
            "Depreciation lowers net income but is not a cash outflow, and the cash went out earlier as capex in investing"
        await m.endTurn()

        // Results are for reading: back in the chat, with the whole exchange transcribed
        #expect(m.showing == .chat)
        #expect(m.messages.contains { $0.from == .result })
        #expect(m.messages.contains { $0.from == .student && $0.text == "Depreciation lowers net income but is not a cash outflow" })
        #expect(h.voice.spoken.last == "Here’s how you did.")

        // Try again goes back to voice mode and asks out loud, since they'd been talking
        m.retry()
        #expect(h.voice.spoken.last?.hasPrefix("Sure. From the top:") == true)
        #expect(m.showing == .voice)
        #expect(m.phase == .speaking)
    }

    /// The web's second voice test is mostly the recognizer's (Chrome's auto-stop, late results from
    /// an old session: SpeechTests). The drill's part: each answer starts from an empty transcript,
    /// so the follow-up turn holds only what was said in it.
    @Test func eachVoiceTurnHoldsOnlyItsOwnWords() async throws {
        let (catalog, x) = try await Self.acc5()
        let h = Harness(catalog: catalog)
        defer { h.clean() }
        let m = h.model(x, .voice)
        m.begin()
        h.voice.finish(0)
        h.speech.transcript = "Depreciation lowers net income but is not a cash outflow"
        await m.endTurn()
        h.voice.finish(1)
        #expect(h.speech.transcript.isEmpty)
        h.speech.transcript = "The cash went out earlier as capex in investing"
        await m.endTurn()
        #expect(m.messages.contains { $0.from == .result })
        let said = m.messages.filter { $0.from == .student }.map(\.text)
        #expect(said == ["Depreciation lowers net income but is not a cash outflow", "The cash went out earlier as capex in investing"])
    }

    @Test func anAnswerTypedWhileTheInterviewerIsSpeakingStopsThatLineFromOpeningTheMic() async throws {
        let (catalog, x) = try await Self.acc5()
        var h = Harness(catalog: catalog)
        defer { h.clean() }
        // The interviewer's reply waits until the test lets it through
        let reply = Gate<DrillAI.AIAttempt?>()
        h.ai.attempt = { _, _ in await reply.wait() }
        let m = h.model(x, .voice)
        m.begin()
        #expect(h.voice.spoken.count == 1)
        // The question shows as a caption under the orb
        #expect(m.lastLine == h.voice.spoken[0])
        m.setDraft("Depreciation lowers net income but is not a cash outflow")
        m.sendInVoice()
        await until { reply.calls == 1 }
        // The first line ends late, while the interviewer is still thinking: the mic stays closed
        h.voice.finish(0)
        #expect(h.speech.starts == 0)
        #expect(m.phase != .listening)
        // It opens after the interviewer's reply instead
        reply.open(nil)
        await until { h.voice.spoken.count == 2 }
        #expect(h.voice.spoken.count == 2)
        h.voice.finish(1)
        #expect(h.speech.starts == 1)
    }

    // MARK: Native: an audio interruption

    /// A call or alarm ends listening (the recognizer keeps the words): the mic shows off, the pause
    /// doesn't send the words on its own, and the mic toggle opens it again with them.
    @Test func anInterruptionLeavesTheMicOffUntilTheStudentTurnsItOn() async throws {
        let (catalog, x) = try await Self.acc5()
        let h = Harness(catalog: catalog)
        defer { h.clean() }
        let m = h.model(x, .voice)
        m.begin()
        h.voice.finish(0)
        h.speech.transcript = "Depreciation lowers net income"
        #expect(m.pauseEndsTurn)
        h.speech.stop()
        #expect(m.micOff)
        #expect(!m.pauseEndsTurn)
        m.toggleMute()
        #expect(h.speech.starts == 2)
        #expect(h.speech.transcript == "Depreciation lowers net income")
        #expect(m.phase == .listening)
    }

    // MARK: The result card

    @Test func resultOptionsFollowTheScoreAndWhatTheDrillOffers() {
        #expect(
            DrillResultCard.options(study: false, next: false)
                == [DrillResultCard.Option(label: "Try again", icon: "arrow.counterclockwise")])
        #expect(
            DrillResultCard.options(study: true, next: true).map(\.label)
                == ["Try again", "Study the concepts", "Next question"])
        #expect(DrillResultCard.options(study: false, next: true).map(\.label) == ["Try again", "Next question"])
    }

    @Test func whatYouMissedIsTheAIsSentencesOrTheShortKeyPoints() async throws {
        let (_, x) = try await Self.acc5()
        let rules = Drill.scoreAnswer(x, "Depreciation lowers net income but is not a cash outflow")
        #expect(DrillResultCard.missed(rules) == rules.points.filter { $0.result != .hit }.map(\.point))
        #expect(rules.by == .rules)
        var ai = try #require(
            Drill.scoreFromAI(x, results: [.hit, .missed, .hit], notes: [], fellIntoTrap: false, missed: ["No capex."]))
        #expect(DrillResultCard.missed(ai) == ["No capex."])
        ai.helped = true
        #expect(DrillResultCard.ten(ai) == 4)
    }

    @Test func theResultIsABandWithTheWebsCopyForHelpAndDelivery() async throws {
        let (_, x) = try await Self.acc5()
        let all = try #require(
            Drill.scoreFromAI(x, results: [.hit, .hit, .hit], notes: [], fellIntoTrap: false))
        #expect(DrillResultCard.band(all) == .nailed)
        // A delivery fail caps a full mark at Almost There; a pass leaves it.
        #expect(DrillResultCard.band(all, delivery: .fail) == .almost)
        #expect(DrillResultCard.band(all, delivery: .pass) == .nailed)
        var helped = all
        helped.helped = true
        #expect(DrillResultCard.band(helped, delivery: .pass) == .shaky)
        #expect(DrillResultCard.HELPED == "Since you needed help on this one, it counts as Shaky for now. Drill it again later to raise it.")
        #expect(DrillResultCard.deliveryTitle(.pass) == "Well built")
        #expect(DrillResultCard.deliveryTitle(.fail) == "How you built it")
        #expect(DrillResultCard.capped(helped)?.label == "Needed help")
        var hinted = Drill.markHinted(all)
        #expect(DrillResultCard.band(hinted) == .almost)
        #expect(DrillResultCard.capped(hinted)?.rule == DrillResultCard.HINTED)
        hinted.hinted = nil
        #expect(DrillResultCard.capped(hinted) == nil)
    }

    @Test func theSavedDeliveryStandsInForTheNewestResultOnly() async throws {
        let (catalog, x) = try await Self.acc5()
        var h = Harness(catalog: catalog)
        defer { h.clean() }
        h.ai.attempt = { _, _ in Self.scored }
        let m = h.model(x, .chat)
        await say(m, "Depreciation lowers net income but is not a cash outflow and capex is in investing")
        let result = try #require(m.messages.last { $0.from == .result })
        // Nothing saved a delivery verdict: the card scores on content alone.
        #expect(m.delivery(for: result.id) == nil)
        #expect(m.resultFeedback == .success)
        #expect(m.delivery(for: result.id + 1) == nil)
    }

    // MARK: Dictation without lost words

    /// Gateway dictation: after Stop, the last words are still on their way and land with `finish()`.
    @MainActor final class LateSpeech: DictatingSpeech {
        var listening = false
        var transcript = ""
        var error: String?
        private(set) var transcribing = false
        var aborted = 0
        var late = " and the cash went out earlier as capex"

        func start(from: String) {
            listening = true
            transcript = from
        }

        func stop() { transcribing = true }

        func finish() async -> String {
            stop()
            await Task.yield()
            transcript += late
            transcribing = false
            listening = false
            return transcript
        }

        func abort() {
            aborted += 1
            transcribing = false
            listening = false
        }

        func level() -> Double? { nil }
    }

    @Test func stoppingDictationWaitsForTheLastWordsAndSendingKeepsThem() async throws {
        let (catalog, x) = try await Self.acc5()
        let h = Harness(catalog: catalog)
        defer { h.clean() }
        let late = LateSpeech()
        let m = DrillPanelModel(
            question: x, startMode: .chat, catalog: catalog, progress: h.progress, drafts: h.drafts,
            speech: late, voice: h.voice, ai: h.ai, defaults: h.defaults, voiceAvailable: true)
        m.toggleDictate()
        #expect(m.dictating)
        late.transcript = "Depreciation lowers net income"
        // Stop: the words in flight land in the box before dictation ends.
        m.toggleDictate()
        await until { !m.dictating }
        #expect(m.draft == "Depreciation lowers net income and the cash went out earlier as capex")
        #expect(late.aborted == 0)

        // Sending mid-dictation sends the whole answer, last words included.
        m.toggleDictate()
        late.transcript = "Depreciation is non-cash"
        await m.send()?.value
        #expect(m.messages.contains { $0.from == .student && $0.text == "Depreciation is non-cash and the cash went out earlier as capex" })
    }

    @Test func cancellingDictationDropsTheWordsEvenOnesOnTheirWay() async throws {
        let (catalog, x) = try await Self.acc5()
        let h = Harness(catalog: catalog)
        defer { h.clean() }
        let late = LateSpeech()
        let m = DrillPanelModel(
            question: x, startMode: .chat, catalog: catalog, progress: h.progress, drafts: h.drafts,
            speech: late, voice: h.voice, ai: h.ai, defaults: h.defaults, voiceAvailable: true)
        m.setDraft("Before")
        m.toggleDictate()
        late.transcript = "Before and more"
        m.toggleDictate()
        m.cancelDictate()
        for _ in 0..<50 { await Task.yield() }
        #expect(!m.dictating)
        #expect(late.aborted == 1)
        // The stopped dictation's late words never reach the box.
        #expect(m.draft == "Before")
    }
}
