import Foundation

// GPT-Live voice, the pure parts (src/lib/liveVoice.ts): the vocabulary, the copy, the server's
// events, the gateway's request bodies and its error table. `LiveVoice` (LiveVoice.swift) is the
// session that uses them; the WebRTC itself runs in the bundled page (LiveVoiceWebView.swift).

enum LiveVoiceStatus: String, Sendable {
    case idle, connecting, listening, speaking, thinking, closing, ended, error
}

/// liveVoice.ts `LiveVoiceErrorCode`.
enum LiveVoiceErrorCode: String, Sendable {
    case microphone, notConfigured = "not-configured", busy, limit, network, provider, audio
}

enum LiveVoiceEndReason: Sendable { case user, idle, limit, hidden, replaced }

/// Which instructions the gateway gives GPT-Live (live_voice.py `MODES`).
enum LiveVoiceMode: String, Sendable { case chat, study, mock, resume }

struct LiveTurn: Equatable, Sendable {
    enum Role: String, Sendable { case user, assistant }
    var role: Role
    var text: String
}

struct LiveVoiceError: Equatable, Sendable {
    var code: LiveVoiceErrorCode
    var message: String
}

enum LiveVoiceRules {
    // MARK: Limits (liveVoice.ts:73-91)

    /// Sized for a full mock interview; muted time counts as activity.
    static let MAX_SESSION_SECONDS: Double = 75 * 60
    static let IDLE_SECONDS: Double = 5 * 60
    static let HEADS_UP_SECONDS: Double = 2 * 60
    static let SPEAKING_LEVEL = 0.02
    /// Once speaking, a quieter tail still holds it...
    static let HOLDING_LEVEL = SPEAKING_LEVEL / 2
    /// ...and so does a pause between sentences.
    static let SPEAKING_HOLD: Double = 1.2
    /// A reply is on its way to the speaker: Thinking holds this long, or until the audio starts.
    static let AUDIO_WAIT: Double = 3
    static let TALKING_LEVEL = 0.05
    /// A delegate (the screen's own turn) that never answers must not wedge the conversation.
    static let DELEGATE_SECONDS: Double = 30
    /// A dropped connection gets this long to come back; a session that never starts, this long.
    static let DROPPED_SECONDS: Double = 5
    static let START_SECONDS: Double = 15
    /// How long a graceful close waits for `session.closed`.
    static let CLOSE_SECONDS: Double = 15
    /// A cached "not set up" answer lasts this long.
    static let UNAVAILABLE_SECONDS: Double = 60
    static let MAX_EVENT_BYTES = 65_536
    static let MAX_SDP = 60_000

    // MARK: Copy (liveVoice.ts:56-70, 100-111)

    static let VOICE_UNAVAILABLE = "Voice isn't available right now. You can keep typing."
    static let LEFT_PAGE = "Voice ended because you left the page."
    static let IDLE_NOTE = "Voice ended after 5 minutes of quiet. Start it again any time."
    static let LIMIT_NOTE = "Voice ended at its 75-minute limit. Start it again to keep going."
    static let CLOSED_NOTE = "The voice session ended. Start it again to keep talking."
    static let HEADS_UP = "About 2 minutes left in this voice session"
    static let COULDNT_REACH = "I couldn't reach the coach just now. Please try again."
    static let UNHEARD = "I didn't catch that. Could you say it again?"
    /// "Allow it in the browser" reads "in Settings" here, as Speech's mic errors do.
    static let MICROPHONE = "Microphone access is needed for voice. Allow it in Settings and try again."
    static let DROPPED = "The voice connection dropped. Try again."
    /// "Tap anywhere" stays: the voice stage resumes the sound on a tap.
    static let AUDIO_BLOCKED = "Your device is holding back the coach’s sound. Tap anywhere to turn it on."

    static func message(for code: LiveVoiceErrorCode) -> String {
        switch code {
        case .notConfigured: VOICE_UNAVAILABLE
        case .busy: "Voice is busy right now. Try again in a few minutes."
        case .limit: "Voice has reached today's limit. It starts again tomorrow. You can keep typing."
        case .network: "Couldn't reach voice. Check your connection and try again."
        case .provider: "Voice couldn't start. Try again, or keep typing."
        case .microphone: MICROPHONE
        case .audio: AUDIO_BLOCKED
        }
    }

    /// Why voice ended, when the student didn't end it: said once it has, so it never just vanishes.
    static func endNote(status: LiveVoiceStatus, endReason: LiveVoiceEndReason?) -> String? {
        guard status == .ended else { return nil }
        switch endReason {
        case .hidden: return LEFT_PAGE
        case .idle: return IDLE_NOTE
        case .limit: return LIMIT_NOTE
        // Closed by the provider, not by us.
        case nil: return CLOSED_NOTE
        case .user, .replaced: return nil
        }
    }

    // MARK: Transcript

    /// A transcript turn as shown: without the speech tags GPT-Live writes ("[breath]", "[laughs]").
    static func shown(_ text: String) -> String {
        text.replacing(#/\[[a-zA-Z ]+\]/#, with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    static func appendDelta(_ turns: [LiveTurn], role: LiveTurn.Role, delta: String) -> [LiveTurn] {
        var turns = turns
        if let last = turns.last, last.role == role {
            turns[turns.count - 1].text += delta
        } else {
            turns.append(LiveTurn(role: role, text: delta))
        }
        return turns
    }

    // MARK: Gateway (live_voice.py)

    /// POST /coach-api/live/session.
    static func sessionBody(sdp: String, mode: LiveVoiceMode) -> Data? {
        try? JSONSerialization.data(withJSONObject: ["sdp": sdp, "mode": mode.rawValue])
    }

    /// POST /coach-api/live/delegate: the last 40 turns and the student's progress summary
    /// (live_voice.py `_turns` takes at most 40, 4,000 characters each; coach_request keeps a
    /// context of up to 3,000).
    static func delegateBody(transcript: [LiveTurn], studentContext: String?) -> Data? {
        var body: [String: Any] = [
            "transcript": transcript.suffix(40).map { ["role": $0.role.rawValue, "text": String($0.text.prefix(4000))] }
        ]
        if let studentContext { body["studentContext"] = studentContext }
        return try? JSONSerialization.data(withJSONObject: body)
    }

    /// The gateway's error codes (liveVoice.ts SERVER_ERRORS); a missing, rejected or used-up key
    /// all mean voice can't run on this server. Without a known code: 404 and 401/403 mean there is
    /// no voice behind this gateway for this student, 429 is the admission limit, else the provider.
    /// A 429 that says to wait longer than `LIMIT_SECONDS` is the day's allowance used up
    /// (server.py `admit`: Retry-After runs to tomorrow), not a busy moment.
    static let LIMIT_SECONDS = 900

    /// The gateway's `retryAfter` (seconds) in an admission error's body.
    static func retryAfter(in data: Data) -> Int? {
        ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["retryAfter"] as? Int
    }

    static func serverError(status: Int, code: String?, retryAfter: Int? = nil) -> LiveVoiceErrorCode {
        switch code {
        case "VOICE_NOT_CONFIGURED", "VOICE_ACCESS", "VOICE_QUOTA": return .notConfigured
        case "VOICE_BUSY": return .busy
        case "VOICE_NETWORK": return .network
        default: break
        }
        switch status {
        case 404, 401, 403: return .notConfigured
        case 429: return (retryAfter ?? 0) > LIMIT_SECONDS ? .limit : .busy
        default: return .provider
        }
    }

    /// The error code in `{error:{code,message}}`.
    static func errorCode(in body: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let error = json["error"] as? [String: Any]
        else { return nil }
        return error["code"] as? String
    }

    /// The answer SDP in a session reply `{session:{id}, transport:{type, sdp}}`.
    static func answerSDP(in body: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let transport = json["transport"] as? [String: Any],
              let sdp = transport["sdp"] as? String,
              !sdp.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, sdp.count <= MAX_SDP
        else { return nil }
        return sdp
    }

    /// The text of a delegate reply `{status, content}`.
    static func delegateContent(in body: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let content = json["content"] as? String, content.count <= 65_536
        else { return nil }
        return content
    }
}

// MARK: - The server's events (liveVoice.ts onEvent)

enum LiveEvent: Equatable, Sendable {
    case started
    case inputDelta(String)
    case outputDelta(String)
    case delegation(id: String)
    case usage(seconds: Double)
    case closed(seconds: Double?, reason: String?)
    /// Anything else, `error` included: provider diagnostics aren't learner content.
    case ignored

    /// One data-channel message; nil when it isn't an event object or breaks the web's limits.
    static func parse(_ text: String) -> LiveEvent? {
        guard text.utf8.count <= LiveVoiceRules.MAX_EVENT_BYTES,
              let data = text.data(using: .utf8),
              let event = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return nil }
        var seconds: Double?
        if let usage = event["usage"] as? [String: Any], let value = usage["seconds"] as? Double,
           value.isFinite, value >= 0 {
            seconds = value
        }
        switch event["type"] as? String {
        case "session.started":
            return .started
        case "session.input_transcript.delta", "session.output_transcript.delta":
            guard let delta = event["delta"] as? String, delta.utf16.count <= 16_000 else { return nil }
            return event["type"] as? String == "session.input_transcript.delta" ? .inputDelta(delta) : .outputDelta(delta)
        case "session.delegation.created":
            guard let delegation = event["delegation"] as? [String: Any],
                  let id = delegation["id"] as? String, !id.isEmpty, id.utf16.count <= 200
            else { return nil }
            return .delegation(id: id)
        case "session.usage.updated":
            return seconds.map { .usage(seconds: $0) } ?? .ignored
        case "session.closed":
            let reason = (event["reason"] as? String).flatMap { $0.utf16.count <= 200 ? $0 : nil }
            return .closed(seconds: seconds, reason: reason)
        default:
            return .ignored
        }
    }
}

// MARK: - The page's messages (live.html)

/// What the bundled page tells the app. `parse` takes the raw `postMessage` body and returns nil
/// for anything that isn't exactly one of these shapes.
enum LiveBridgeMessage: Equatable, Sendable {
    case ready
    case offer(sdp: String)
    case event(String)
    case levels(input: Double, output: Double)
    case connection(String)
    case channelClosed
    case failure(LiveVoiceErrorCode)
    case audio(blocked: Bool)

    static let CONNECTION_STATES: Set<String> = ["new", "connecting", "connected", "disconnected", "failed", "closed"]

    static func parse(_ body: Any) -> LiveBridgeMessage? {
        guard let message = body as? [String: Any], let kind = message["t"] as? String else { return nil }
        func number(_ key: String) -> Double? {
            (message[key] as? NSNumber).map(\.doubleValue).flatMap { $0.isFinite ? min(1, max(0, $0)) : nil }
        }
        switch kind {
        case "ready": return .ready
        case "offer":
            guard let sdp = message["sdp"] as? String,
                  !sdp.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  sdp.count <= LiveVoiceRules.MAX_SDP
            else { return nil }
            return .offer(sdp: sdp)
        case "event":
            guard let data = message["data"] as? String, data.utf8.count <= LiveVoiceRules.MAX_EVENT_BYTES else { return nil }
            return .event(data)
        case "levels":
            guard let input = number("input"), let output = number("output") else { return nil }
            return .levels(input: input, output: output)
        case "connection":
            guard let state = message["state"] as? String, CONNECTION_STATES.contains(state) else { return nil }
            return .connection(state)
        case "channelClosed": return .channelClosed
        case "failure":
            switch message["code"] as? String {
            case "microphone": return .failure(.microphone)
            case "network": return .failure(.network)
            case "provider": return .failure(.provider)
            default: return nil
            }
        case "audio":
            guard let blocked = message["blocked"] as? Bool else { return nil }
            return .audio(blocked: blocked)
        default: return nil
        }
    }
}
