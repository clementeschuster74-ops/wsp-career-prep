import Foundation
import Testing
@testable import WSPPrep

/// src/lib/liveVoice.ts and live_voice.py, the parts that aren't the session: the end notes, the
/// transcript, the server's events as the web handles them, the gateway's bodies and error table,
/// and the messages the bundled page may send.
struct LiveVoiceRulesTests {
    // MARK: Copy

    @Test func endNotesAreTheWebsWords() {
        #expect(LiveVoiceRules.endNote(status: .ended, endReason: .hidden) == "Voice ended because you left the page.")
        #expect(LiveVoiceRules.endNote(status: .ended, endReason: .idle) == "Voice ended after 5 minutes of quiet. Start it again any time.")
        #expect(LiveVoiceRules.endNote(status: .ended, endReason: .limit) == "Voice ended at its 75-minute limit. Start it again to keep going.")
        // Closed by the provider, not by us.
        #expect(LiveVoiceRules.endNote(status: .ended, endReason: nil) == "The voice session ended. Start it again to keep talking.")
        // The student's own end, a replaced session and a session still going say nothing.
        #expect(LiveVoiceRules.endNote(status: .ended, endReason: .user) == nil)
        #expect(LiveVoiceRules.endNote(status: .ended, endReason: .replaced) == nil)
        #expect(LiveVoiceRules.endNote(status: .listening, endReason: .idle) == nil)
        #expect(LiveVoiceRules.VOICE_UNAVAILABLE == "Voice isn't available right now. You can keep typing.")
        #expect(AIComposer.VOICE_UNAVAILABLE == LiveVoiceRules.VOICE_UNAVAILABLE)
    }

    @Test func limitsMatchTheWeb() {
        #expect(LiveVoiceRules.MAX_SESSION_SECONDS == 75 * 60)
        #expect(LiveVoiceRules.IDLE_SECONDS == 5 * 60)
        #expect(LiveVoiceRules.HEADS_UP == "About 2 minutes left in this voice session")
    }

    // MARK: Transcript

    @Test func speechTagsAreNotShown() {
        #expect(LiveVoiceRules.shown("Sure [breath] that works [laughs]  well") == "Sure that works well")
        #expect(LiveVoiceRules.shown("EV [x] is 2x") == "EV is 2x")
        #expect(LiveVoiceRules.shown("  ") == "")
    }

    @Test func deltasMergeIntoTheSameSpeakersTurn() {
        var turns = LiveVoiceRules.appendDelta([], role: .user, delta: "Why")
        turns = LiveVoiceRules.appendDelta(turns, role: .user, delta: " EBITDA?")
        turns = LiveVoiceRules.appendDelta(turns, role: .assistant, delta: "Because")
        turns = LiveVoiceRules.appendDelta(turns, role: .user, delta: "ok")
        #expect(turns == [
            LiveTurn(role: .user, text: "Why EBITDA?"),
            LiveTurn(role: .assistant, text: "Because"),
            LiveTurn(role: .user, text: "ok"),
        ])
    }

    // MARK: Gateway bodies and errors

    @Test func sessionBodyCarriesTheOfferAndMode() throws {
        let body = try #require(LiveVoiceRules.sessionBody(sdp: "v=0\r\n", mode: .mock))
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: String])
        #expect(json == ["sdp": "v=0\r\n", "mode": "mock"])
    }

    @Test func delegateBodyKeepsTheLast40TurnsAndTheContext() throws {
        let turns = (0..<55).map { LiveTurn(role: $0.isMultiple(of: 2) ? .user : .assistant, text: "t\($0)") }
        let body = try #require(LiveVoiceRules.delegateBody(transcript: turns, studentContext: "Weak: LBO"))
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let sent = try #require(json["transcript"] as? [[String: String]])
        #expect(sent.count == 40)
        #expect(sent.first == ["role": "assistant", "text": "t15"])
        #expect(sent.last == ["role": "user", "text": "t54"])
        #expect(json["studentContext"] as? String == "Weak: LBO")
        let bare = try #require(LiveVoiceRules.delegateBody(transcript: [], studentContext: nil))
        let bareJSON = try #require(JSONSerialization.jsonObject(with: bare) as? [String: Any])
        #expect(bareJSON["studentContext"] == nil)
        // live_voice.py takes at most 4,000 characters a turn.
        let long = try #require(LiveVoiceRules.delegateBody(transcript: [LiveTurn(role: .user, text: String(repeating: "a", count: 5000))], studentContext: nil))
        let longJSON = try #require(JSONSerialization.jsonObject(with: long) as? [String: Any])
        #expect(((longJSON["transcript"] as? [[String: String]])?.first?["text"])?.count == 4000)
    }

    @Test func serverErrorsMapToTheWebsCodes() {
        #expect(LiveVoiceRules.serverError(status: 503, code: "VOICE_NOT_CONFIGURED") == .notConfigured)
        #expect(LiveVoiceRules.serverError(status: 401, code: "VOICE_ACCESS") == .notConfigured)
        #expect(LiveVoiceRules.serverError(status: 429, code: "VOICE_QUOTA") == .notConfigured)
        #expect(LiveVoiceRules.serverError(status: 429, code: "VOICE_BUSY") == .busy)
        #expect(LiveVoiceRules.serverError(status: 503, code: "VOICE_NETWORK") == .network)
        #expect(LiveVoiceRules.serverError(status: 502, code: "VOICE_PROVIDER") == .provider)
        // No known code: no voice behind the gateway, the admission limit, else the provider.
        #expect(LiveVoiceRules.serverError(status: 404, code: nil) == .notConfigured)
        #expect(LiveVoiceRules.serverError(status: 401, code: nil) == .notConfigured)
        #expect(LiveVoiceRules.serverError(status: 429, code: nil) == .busy)
        // The day's allowance used up waits until tomorrow; a busy moment, a minute.
        #expect(LiveVoiceRules.serverError(status: 429, code: nil, retryAfter: 60) == .busy)
        #expect(LiveVoiceRules.serverError(status: 429, code: nil, retryAfter: 34866) == .limit)
        #expect(LiveVoiceRules.retryAfter(in: Data(#"{"error":"rate_limited","retryAfter":34866}"#.utf8)) == 34866)
        #expect(LiveVoiceRules.serverError(status: 500, code: nil) == .provider)
        #expect(LiveVoiceRules.message(for: .busy) == "Voice is busy right now. Try again in a few minutes.")
        #expect(LiveVoiceRules.message(for: .network) == "Couldn't reach voice. Check your connection and try again.")
        #expect(LiveVoiceRules.message(for: .provider) == "Voice couldn't start. Try again, or keep typing.")
        #expect(LiveVoiceRules.message(for: .notConfigured) == "Voice isn't available right now. You can keep typing.")
    }

    @Test func gatewayRepliesAreRead() {
        let error = Data(#"{"error":{"code":"VOICE_BUSY","message":"x"},"requestId":"r"}"#.utf8)
        #expect(LiveVoiceRules.errorCode(in: error) == "VOICE_BUSY")
        #expect(LiveVoiceRules.errorCode(in: Data("nope".utf8)) == nil)
        let session = Data(#"{"session":{"id":"s"},"transport":{"type":"webrtc","sdp":"v=0 answer"}}"#.utf8)
        #expect(LiveVoiceRules.answerSDP(in: session) == "v=0 answer")
        #expect(LiveVoiceRules.answerSDP(in: Data(#"{"transport":{"sdp":"  "}}"#.utf8)) == nil)
        #expect(LiveVoiceRules.answerSDP(in: Data(#"{"transport":{"sdp":5}}"#.utf8)) == nil)
        #expect(LiveVoiceRules.delegateContent(in: Data(#"{"status":"answered","content":"Hello"}"#.utf8)) == "Hello")
        #expect(LiveVoiceRules.delegateContent(in: Data(#"{"status":"error"}"#.utf8)) == nil)
    }

    // MARK: Server events (liveVoice.ts onEvent)

    @Test func eventsAreParsedAsTheWebHandlesThem() {
        #expect(LiveEvent.parse(#"{"type":"session.started","session":{"id":"s"}}"#) == .started)
        #expect(LiveEvent.parse(#"{"type":"session.input_transcript.delta","delta":"why "}"#) == .inputDelta("why "))
        #expect(LiveEvent.parse(#"{"type":"session.output_transcript.delta","delta":"Because"}"#) == .outputDelta("Because"))
        #expect(LiveEvent.parse(#"{"type":"session.delegation.created","delegation":{"id":"d1"}}"#) == .delegation(id: "d1"))
        #expect(LiveEvent.parse(#"{"type":"session.usage.updated","usage":{"seconds":12.5}}"#) == .usage(seconds: 12.5))
        #expect(LiveEvent.parse(#"{"type":"session.closed","usage":{"seconds":30},"reason":"client_close"}"#) == .closed(seconds: 30, reason: "client_close"))
        #expect(LiveEvent.parse(#"{"type":"session.closed"}"#) == .closed(seconds: nil, reason: nil))
        // A provider diagnostic is not learner content.
        #expect(LiveEvent.parse(#"{"type":"error","error":{"message":"secret"}}"#) == .ignored)
        #expect(LiveEvent.parse(#"{"type":"session.something.new"}"#) == .ignored)
    }

    @Test func malformedEventsAreDropped() {
        #expect(LiveEvent.parse("not json") == nil)
        #expect(LiveEvent.parse("[1,2]") == nil)
        #expect(LiveEvent.parse(#"{"type":"session.input_transcript.delta","delta":5}"#) == nil)
        #expect(LiveEvent.parse(#"{"type":"session.input_transcript.delta","delta":"\#(String(repeating: "a", count: 16_001))"}"#) == nil)
        #expect(LiveEvent.parse(#"{"type":"session.delegation.created","delegation":{"id":""}}"#) == nil)
        #expect(LiveEvent.parse(#"{"type":"session.delegation.created","delegation":{"id":"\#(String(repeating: "a", count: 201))"}}"#) == nil)
        #expect(LiveEvent.parse(#"{"type":"session.usage.updated","usage":{"seconds":-1}}"#) == .ignored)
        // The web drops a reason over 200 characters but still closes.
        #expect(LiveEvent.parse(#"{"type":"session.closed","reason":"\#(String(repeating: "a", count: 201))"}"#) == .closed(seconds: nil, reason: nil))
        #expect(LiveEvent.parse(String(repeating: " ", count: 65_537)) == nil)
    }

    // MARK: The page's messages

    @Test func onlyKnownPageMessagesPass() {
        #expect(LiveBridgeMessage.parse(["t": "ready"]) == .ready)
        #expect(LiveBridgeMessage.parse(["t": "offer", "sdp": "v=0"]) == .offer(sdp: "v=0"))
        #expect(LiveBridgeMessage.parse(["t": "event", "data": "{}"]) == .event("{}"))
        #expect(LiveBridgeMessage.parse(["t": "levels", "input": 0.4, "output": 2.0]) == .levels(input: 0.4, output: 1))
        #expect(LiveBridgeMessage.parse(["t": "connection", "state": "failed"]) == .connection("failed"))
        #expect(LiveBridgeMessage.parse(["t": "channelClosed"]) == .channelClosed)
        #expect(LiveBridgeMessage.parse(["t": "failure", "code": "microphone"]) == .failure(.microphone))
        #expect(LiveBridgeMessage.parse(["t": "audio", "blocked": true]) == .audio(blocked: true))

        #expect(LiveBridgeMessage.parse("ready") == nil)
        #expect(LiveBridgeMessage.parse(["t": "evil"]) == nil)
        #expect(LiveBridgeMessage.parse(["t": "offer", "sdp": ""]) == nil)
        #expect(LiveBridgeMessage.parse(["t": "offer", "sdp": 3]) == nil)
        #expect(LiveBridgeMessage.parse(["t": "offer", "sdp": String(repeating: "a", count: 60_001)]) == nil)
        #expect(LiveBridgeMessage.parse(["t": "connection", "state": "exploded"]) == nil)
        #expect(LiveBridgeMessage.parse(["t": "failure", "code": "audio"]) == nil)
        #expect(LiveBridgeMessage.parse(["t": "levels", "input": "loud", "output": 0]) == nil)
    }
}
