import Foundation
import Testing
@testable import WSPPrep

/// The session (src/lib/liveVoice.ts `LiveVoice`) against a fake page, a fake gateway and a clock
/// the test moves: start, the events, delegation, typed turns, the quiet and length limits, a
/// graceful end, and every failure path.
@MainActor @Suite(.serialized)
struct LiveVoiceSessionTests {
    /// The page that holds the WebRTC.
    final class Page: LiveVoiceTransport {
        var onMessage: ((LiveBridgeMessage) -> Void)?
        var started = 0, closed = 0, answers: [String] = [], sent: [[String: Any]] = [], muted: [Bool] = []

        func start() { started += 1 }
        func answer(_ sdp: String) { answers.append(sdp) }
        func send(_ json: String) {
            if let event = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] { sent.append(event) }
        }
        func setMuted(_ muted: Bool) { self.muted.append(muted) }
        func resumeAudio() {}
        func close() { closed += 1 }

        func receive(_ message: LiveBridgeMessage) { onMessage?(message) }
        func event(_ json: String) { receive(.event(json)) }
        func types() -> [String] { sent.compactMap { $0["type"] as? String } }
        func commentary() -> [(id: String?, content: String)] {
            sent.filter { $0["type"] as? String == "session.commentary.append" }
                .map { ($0["delegation_id"] as? String, $0["content"] as? String ?? "") }
        }
    }

    final class Clock { var time = 1000.0 }

    final class Calls: @unchecked Sendable {
        var sessions: [(sdp: String, mode: LiveVoiceMode)] = []
        var delegates: [([LiveTurn], String?)] = []
    }

    struct Rig {
        let voice: LiveVoice
        let page: Page
        let clock: Clock
        let calls: Calls
        var restores: Restores
    }

    final class Restores { var activated = 0, restored = 0 }

    private func rig(
        status: Bool = true,
        session: LiveGateway.Session = .answer("v=0 answer"),
        content: String? = "Because it ignores capex.",
        maxSeconds: Double = LiveVoiceRules.MAX_SESSION_SECONDS
    ) -> Rig {
        let page = Page(), clock = Clock(), calls = Calls(), audio = Restores()
        let gateway = LiveGateway(
            status: { status },
            session: { sdp, mode in
                calls.sessions.append((sdp, mode))
                return session
            },
            delegate: { transcript, context in
                calls.delegates.append((transcript, context))
                return content
            })
        let voice = LiveVoice(
            gateway: gateway,
            audioSession: LiveAudioSession(activate: { audio.activated += 1 }, restore: { audio.restored += 1 }),
            maxSeconds: maxSeconds,
            autoTick: false,
            now: { clock.time },
            transport: { page })
        return Rig(voice: voice, page: page, clock: clock, calls: calls, restores: audio)
    }

    /// Lets the session's tasks run.
    private func settle() async {
        for _ in 0..<20 { await Task.yield() }
        try? await Task.sleep(for: .milliseconds(20))
        for _ in 0..<20 { await Task.yield() }
    }

    /// A started, listening session.
    private func live(_ rig: Rig, mode: LiveVoiceMode = .chat, delegate: LiveVoice.Delegate? = nil) async {
        LiveVoice.forgetUnavailable()
        rig.voice.start(mode: mode, delegate: delegate)
        await settle()
        rig.page.receive(.offer(sdp: "v=0 offer"))
        await settle()
        rig.page.event(#"{"type":"session.started"}"#)
    }

    // MARK: Start

    @Test func startExchangesTheOfferNativelyAndListensOnceStarted() async {
        let r = rig()
        LiveVoice.forgetUnavailable()
        r.voice.start(mode: .study)
        #expect(r.voice.status == .connecting)
        #expect(r.voice.voiceActive)
        #expect(r.voice.statusLine == "Connecting voice…")
        await settle()
        #expect(r.page.started == 1)
        #expect(r.restores.activated == 1)
        r.page.receive(.offer(sdp: "v=0 offer"))
        await settle()
        #expect(r.calls.sessions.map(\.sdp) == ["v=0 offer"])
        #expect(r.calls.sessions.map(\.mode) == [.study])
        #expect(r.page.answers == ["v=0 answer"])
        #expect(r.voice.status == .connecting)
        r.page.event(#"{"type":"session.started"}"#)
        #expect(r.voice.status == .listening)
        #expect(r.voice.statusLine == nil)
        // A second started event changes nothing.
        r.page.event(#"{"type":"session.started"}"#)
        #expect(r.voice.status == .listening)
    }

    @Test func theOpeningLineIsSaidFirst() async {
        let r = rig()
        LiveVoice.forgetUnavailable()
        r.voice.start(mode: .mock, opening: "  Walk me through a DCF.  ")
        await settle()
        r.page.receive(.offer(sdp: "v=0"))
        await settle()
        r.page.event(#"{"type":"session.started"}"#)
        #expect(r.page.commentary().map(\.content) == ["Walk me through a DCF."])
        #expect(r.page.commentary().first?.id == nil)
    }

    @Test func aGatewayWithoutVoiceFailsBeforeTheMicOpens() async {
        let r = rig(status: false)
        LiveVoice.forgetUnavailable()
        r.voice.start(mode: .chat)
        await settle()
        #expect(r.voice.status == .error)
        #expect(r.voice.error == LiveVoiceError(code: .notConfigured, message: "Voice isn't available right now. You can keep typing."))
        #expect(r.voice.statusLine == "Voice isn't available right now. You can keep typing.")
        #expect(r.page.started == 0)
        #expect(!r.voice.voiceActive)
        // Remembered for a minute, then asked again.
        #expect(!r.voice.voiceReady)
        r.clock.time += 61
        #expect(r.voice.voiceReady)
        LiveVoice.forgetUnavailable()
    }

    @Test func theButtonDimsBeforeItIsPressedWhenTheGatewayHasNoVoice() async {
        LiveVoice.forgetUnavailable()
        let without = rig(status: false)
        #expect(without.voice.voiceReady)
        await without.voice.refreshAvailability()
        #expect(!without.voice.voiceReady)
        LiveVoice.forgetUnavailable()
        let with = rig()
        await with.voice.refreshAvailability()
        #expect(with.voice.voiceReady)
    }

    @Test(arguments: [
        (LiveGateway.Session.failure(.busy), "Voice is busy right now. Try again in a few minutes."),
        (.failure(.network), "Couldn't reach voice. Check your connection and try again."),
        (.failure(.provider), "Voice couldn't start. Try again, or keep typing."),
        (.failure(.notConfigured), "Voice isn't available right now. You can keep typing."),
    ])
    func sessionFailuresSayTheWebsWords(session: LiveGateway.Session, words: String) async {
        let r = rig(session: session)
        await live(r)
        #expect(r.voice.status == .error)
        #expect(r.voice.statusLine == words)
        // The mic is let go of.
        #expect(r.page.closed == 1)
        #expect(r.restores.restored == 1)
        LiveVoice.forgetUnavailable()
    }

    @Test func microphoneAndConnectionFailuresEndTheSession() async {
        let denied = rig()
        LiveVoice.forgetUnavailable()
        denied.voice.start(mode: .chat)
        await settle()
        denied.page.receive(.failure(.microphone))
        #expect(denied.voice.status == .error)
        #expect(denied.voice.statusLine == "Microphone access is needed for voice. Allow it in Settings and try again.")
        #expect(denied.page.closed == 1)

        let dropped = rig()
        await live(dropped)
        dropped.page.receive(.connection("failed"))
        #expect(dropped.voice.status == .error)
        #expect(dropped.voice.statusLine == "The voice connection dropped. Try again.")
        #expect(dropped.page.closed == 1)
    }

    @Test func aBlipHealsButAConnectionThatStaysDownDoesNot() async {
        let r = rig()
        await live(r)
        r.page.receive(.connection("disconnected"))
        r.clock.time += 3
        r.voice.tick()
        #expect(r.voice.status == .listening)
        r.page.receive(.connection("connected"))
        r.clock.time += 10
        r.voice.tick()
        #expect(r.voice.status == .listening)
        r.page.receive(.connection("disconnected"))
        r.clock.time += 6
        r.voice.tick()
        #expect(r.voice.status == .error)
        #expect(r.voice.statusLine == "The voice connection dropped. Try again.")
    }

    @Test func aSessionThatNeverStartsGivesUp() async {
        let r = rig()
        LiveVoice.forgetUnavailable()
        r.voice.start(mode: .chat)
        await settle()
        r.page.receive(.offer(sdp: "v=0"))
        await settle()
        r.clock.time += 14
        r.voice.tick()
        #expect(r.voice.status == .connecting)
        r.clock.time += 2
        r.voice.tick()
        #expect(r.voice.status == .error)
        #expect(r.voice.statusLine == "Couldn't reach voice. Check your connection and try again.")
        #expect(r.page.closed == 1)
    }

    // MARK: Transcript and delegation

    @Test func transcriptsGrowFromDeltas() async {
        let r = rig()
        await live(r)
        r.page.event(#"{"type":"session.input_transcript.delta","delta":"What is "}"#)
        r.page.event(#"{"type":"session.input_transcript.delta","delta":"EBITDA?"}"#)
        r.page.event(#"{"type":"session.output_transcript.delta","delta":"Earnings"}"#)
        #expect(r.voice.transcript == [
            LiveTurn(role: .user, text: "What is EBITDA?"),
            LiveTurn(role: .assistant, text: "Earnings"),
        ])
    }

    @Test func chatDelegationAsksTheGatewayWithTheTranscriptAndContext() async {
        let r = rig()
        r.voice.studentContext = { "Weak: LBO" }
        await live(r)
        r.page.event(#"{"type":"session.input_transcript.delta","delta":"Why EBITDA?"}"#)
        r.page.event(#"{"type":"session.delegation.created","delegation":{"id":"d1"}}"#)
        #expect(r.voice.status == .thinking)
        await settle()
        #expect(r.calls.delegates.count == 1)
        #expect(r.calls.delegates.first?.0 == [LiveTurn(role: .user, text: "Why EBITDA?")])
        #expect(r.calls.delegates.first?.1 == "Weak: LBO")
        let said = r.page.commentary()
        #expect(said.count == 1)
        #expect(said.first?.id == "d1")
        #expect(said.first?.content == "Because it ignores capex.")
    }

    @Test func aFailedDelegateGetsTheHonestLine() async {
        let r = rig(content: nil)
        await live(r)
        r.page.event(#"{"type":"session.input_transcript.delta","delta":"hello"}"#)
        r.page.event(#"{"type":"session.delegation.created","delegation":{"id":"d9"}}"#)
        await settle()
        #expect(r.page.commentary().map(\.content) == ["I couldn't reach the coach just now. Please try again."])
    }

    @Test func aScreensDelegateGetsOnlyWhatWasSaidSinceTheLastTurn() async {
        let r = rig()
        var asked: [String] = []
        await live(r, mode: .study) { said in
            asked.append(said)
            return "Good. Next: what drives WACC?"
        }
        r.page.event(#"{"type":"session.input_transcript.delta","delta":"It is the discount rate."}"#)
        r.page.event(#"{"type":"session.delegation.created","delegation":{"id":"a"}}"#)
        await settle()
        r.page.event(#"{"type":"session.output_transcript.delta","delta":"Good."}"#)
        r.page.event(#"{"type":"session.input_transcript.delta","delta":"Cost of capital."}"#)
        r.page.event(#"{"type":"session.delegation.created","delegation":{"id":"b"}}"#)
        await settle()
        #expect(asked == ["It is the discount rate.", "Cost of capital."])
        // The gateway's delegate route is chat's alone.
        #expect(r.calls.delegates.isEmpty)
        #expect(r.page.commentary().map(\.id) == ["a", "b"])
    }

    @Test func aDelegateThatThrowsOrHearsNothingSaysSo() async {
        struct Down: Error {}
        let r = rig()
        await live(r, mode: .mock) { _ in throw Down() }
        r.page.event(#"{"type":"session.input_transcript.delta","delta":"My answer"}"#)
        r.page.event(#"{"type":"session.delegation.created","delegation":{"id":"x"}}"#)
        await settle()
        #expect(r.page.commentary().last?.content == "I couldn't reach the coach just now. Please try again.")
        // A turn with no new words from the candidate.
        r.page.event(#"{"type":"session.delegation.created","delegation":{"id":"y"}}"#)
        await settle()
        #expect(r.page.commentary().last?.content == "I didn't catch that. Could you say it again?")
    }

    @Test func typedTextIsATurnTheVoiceAnswers() async {
        let r = rig()
        var asked: [String] = []
        await live(r, mode: .study) { said in
            asked.append(said)
            return "Right."
        }
        r.voice.sendText("  What about leverage?  ")
        #expect(r.voice.transcript == [LiveTurn(role: .user, text: "What about leverage?")])
        #expect(r.voice.status == .thinking)
        await settle()
        #expect(asked == ["What about leverage?"])
        #expect(r.page.types().contains("session.thinking.append"))
        let thinking = r.page.sent.first { $0["type"] as? String == "session.thinking.append" }
        #expect(thinking?["content"] as? String == "The candidate typed: What about leverage?")
        #expect(r.page.commentary().map(\.content) == ["Right."])
        #expect(r.page.commentary().first?.id == nil)
        // Nothing to say, nothing sent.
        r.voice.sendText("   ")
        #expect(r.voice.transcript.count == 1)
    }

    // MARK: Status from the sound, the quiet timer and the limit

    @Test func theSoundSetsSpeakingAndHoldsItThroughAPause() async {
        let r = rig()
        await live(r)
        r.page.receive(.levels(input: 0, output: 0.3))
        r.voice.tick()
        #expect(r.voice.status == .speaking)
        #expect(r.voice.level == 0.3)
        r.page.receive(.levels(input: 0, output: 0))
        r.clock.time += 1
        r.voice.tick()
        #expect(r.voice.status == .speaking)
        r.clock.time += 0.5
        r.voice.tick()
        #expect(r.voice.status == .listening)
    }

    @Test func fiveMinutesOfQuietEndsVoiceWithItsNote() async {
        let r = rig()
        await live(r)
        r.clock.time += 299
        r.voice.tick()
        #expect(r.voice.status == .listening)
        r.clock.time += 2
        r.voice.tick()
        #expect(r.voice.status == .closing)
        #expect(r.page.types().contains("session.close"))
        r.page.event(#"{"type":"session.closed","usage":{"seconds":300}}"#)
        #expect(r.voice.status == .ended)
        #expect(r.voice.statusLine == "Voice ended after 5 minutes of quiet. Start it again any time.")
        #expect(r.voice.usageSeconds == 300)
        #expect(r.page.closed == 1)
    }

    @Test func talkingOrMutingKeepsTheQuietClockDown() async {
        let r = rig()
        await live(r)
        r.clock.time += 200
        r.page.receive(.levels(input: 0.5, output: 0))
        r.voice.tick()
        r.clock.time += 200
        r.page.receive(.levels(input: 0, output: 0))
        r.voice.tick()
        #expect(r.voice.status == .listening)
        // Muted time counts as activity.
        r.voice.setMuted(true)
        #expect(r.page.muted == [true])
        #expect(r.voice.voiceMicOff)
        r.clock.time += 600
        r.voice.tick()
        #expect(r.voice.status == .listening)
    }

    @Test func theLimitWarnsThenEnds() async {
        let r = rig(maxSeconds: 600)
        await live(r)
        // Keep the quiet timer out of it.
        r.voice.setMuted(true)
        r.clock.time += 470
        r.voice.tick()
        #expect(r.voice.notice == nil)
        r.clock.time += 20
        r.voice.tick()
        #expect(r.voice.notice == "About 2 minutes left in this voice session")
        #expect(r.voice.statusLine == "About 2 minutes left in this voice session")
        r.clock.time += 120
        r.voice.tick()
        #expect(r.voice.status == .closing)
        r.page.event(#"{"type":"session.closed"}"#)
        #expect(r.voice.statusLine == "Voice ended at its 75-minute limit. Start it again to keep going.")
    }

    // MARK: Ending

    @Test func theStudentEndsGracefully() async {
        let r = rig()
        await live(r)
        r.voice.stop()
        #expect(r.voice.status == .closing)
        #expect(r.voice.statusLine == "Ending voice…")
        #expect(r.page.types() == ["session.close"])
        // The channel closing under a closing session finishes it.
        r.page.receive(.channelClosed)
        #expect(r.voice.status == .ended)
        #expect(r.voice.statusLine == nil)
        #expect(r.page.closed == 1)
        #expect(r.restores.restored == 1)
    }

    @Test func aSessionThatNeverConfirmsItsCloseIsReleasedAfter15Seconds() async {
        let r = rig()
        await live(r)
        r.voice.stop()
        r.clock.time += 14
        r.voice.tick()
        #expect(r.voice.status == .closing)
        r.clock.time += 2
        r.voice.tick()
        #expect(r.voice.status == .ended)
        #expect(r.page.closed == 1)
    }

    @Test func leavingTheScreenReleasesTheMicAtOnce() async {
        let r = rig()
        await live(r)
        r.voice.stop(reason: .hidden, now: true)
        #expect(r.voice.status == .ended)
        #expect(r.voice.statusLine == "Voice ended because you left the page.")
        #expect(r.page.closed == 1)
        // Ending again, or ending an ended one, does nothing more.
        r.voice.stop(now: true)
        #expect(r.page.closed == 1)
    }

    @Test func endingWhileConnectingReleasesToo() async {
        let r = rig()
        LiveVoice.forgetUnavailable()
        r.voice.start(mode: .chat)
        await settle()
        r.voice.stop(now: true)
        #expect(r.voice.status == .ended)
        #expect(r.page.closed == 1)
        // A late offer from the page changes nothing.
        r.page.receive(.offer(sdp: "v=0"))
        await settle()
        #expect(r.calls.sessions.isEmpty)
    }

    @Test func theProviderClosingIsAnEndNoteToo() async {
        let r = rig()
        await live(r)
        r.page.event(#"{"type":"session.closed","reason":"server_close"}"#)
        #expect(r.voice.status == .ended)
        #expect(r.voice.closeReason == "server_close")
        #expect(r.voice.statusLine == "The voice session ended. Start it again to keep talking.")
    }

    @Test func aSecondSessionReplacesTheFirst() async {
        let first = rig(), second = rig()
        await live(first)
        #expect(first.voice.status == .listening)
        LiveVoice.forgetUnavailable()
        second.voice.start(mode: .chat)
        #expect(first.voice.status == .closing || first.voice.status == .ended)
        #expect(first.voice.endReason == .replaced)
        await settle()
        second.voice.stop(now: true)
        first.voice.stop(now: true)
    }

    @Test func aBlockedSoundIsSaidAndClearsWhenItPlays() async {
        let r = rig()
        await live(r)
        r.page.receive(.audio(blocked: true))
        #expect(r.voice.blocked == "Your device is holding back the coach’s sound. Tap anywhere to turn it on.")
        // The stage shows it beside the orb; the composer's line does not repeat it.
        #expect(r.voice.statusLine == nil)
        r.page.receive(.audio(blocked: false))
        #expect(r.voice.blocked == nil)
    }
}
