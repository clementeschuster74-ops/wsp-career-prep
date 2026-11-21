import AVFoundation
import Foundation
import Observation
import os
#if os(iOS)
import UIKit
#endif

// GPT-Live voice (src/lib/liveVoice.ts, the `LiveVoice` class and `useLiveComposer`). GPT-Live
// only listens and speaks; DeepSeek answers. In Chat the gateway answers with the Coach's path
// (/coach-api/live/delegate); in a study session or mock interview the screen's own `delegate`
// runs the same turn as a typed message, so spoken and typed turns are one saved conversation.
//
// The WebRTC runs in a hidden web view hosting the bundled live.html (LiveVoiceWebView.swift); no
// WebRTC framework is linked. Everything else is here: the gateway calls (the SDP exchange, so
// the gateway sees no `Origin`), the events, delegation, the quiet timer and the limit.

/// What the session needs from the page that holds the WebRTC (LiveVoiceWebView is the real one).
@MainActor protocol LiveVoiceTransport: AnyObject {
    var onMessage: ((LiveBridgeMessage) -> Void)? { get set }
    /// Opens the mic, builds the offer and reports it as `.offer`.
    func start()
    /// Applies the gateway's answer SDP.
    func answer(_ sdp: String)
    /// Sends one JSON event on the data channel, if it is open.
    func send(_ json: String)
    func setMuted(_ muted: Bool)
    /// Tries the coach's sound again after the page blocked it.
    func resumeAudio()
    /// Releases the microphone, the connection and the page.
    func close()
}

/// The gateway calls. Replaceable in tests.
/// What the session reports to the system log: states and status codes only, never a transcript,
/// an SDP or a key.
enum LiveVoiceLog {
    static let log = Logger(subsystem: "WSPPrep", category: "live-voice")
}

struct LiveGateway: Sendable {
    enum Session: Equatable, Sendable {
        case answer(String)
        case failure(LiveVoiceErrorCode)
    }

    /// GET /api/voice/status: whether this gateway has voice at all.
    var status: @Sendable () async -> Bool
    /// POST /coach-api/live/session (60 of the day's 1,000 admission units).
    var session: @Sendable (_ sdp: String, _ mode: LiveVoiceMode) async -> Session
    /// POST /coach-api/live/delegate (8 units): the Coach's DeepSeek answer from the transcript.
    var delegate: @Sendable (_ transcript: [LiveTurn], _ studentContext: String?) async -> String?

    static let live = LiveGateway(
        status: { await SpeechVoice.Gateway.shared.ready() },
        session: { sdp, mode in
            guard let body = LiveVoiceRules.sessionBody(sdp: sdp, mode: mode),
                  let reply = await APIClient.shared.send(
                      "/coach-api/live/session", method: "POST", body: body, timeout: .seconds(30))
            else { return .failure(.network) }
            LiveVoiceLog.log.info("session reply \(reply.status, privacy: .public)")
            guard (200..<300).contains(reply.status) else {
                return .failure(LiveVoiceRules.serverError(
                    status: reply.status, code: LiveVoiceRules.errorCode(in: reply.data),
                    retryAfter: LiveVoiceRules.retryAfter(in: reply.data)))
            }
            guard let sdp = LiveVoiceRules.answerSDP(in: reply.data) else { return .failure(.provider) }
            return .answer(sdp)
        },
        delegate: { transcript, context in
            guard let body = LiveVoiceRules.delegateBody(transcript: transcript, studentContext: context),
                  let reply = await APIClient.shared.send(
                      "/coach-api/live/delegate", method: "POST", body: body, timeout: .seconds(30)),
                  (200..<300).contains(reply.status)
            else { return nil }
            return LiveVoiceRules.delegateContent(in: reply.data)
        })
}

/// The shared audio session around a live session: play and record, the speaker by default (a
/// phone call, not an earpiece), Bluetooth allowed; what was there before comes back after.
struct LiveAudioSession: Sendable {
    var activate: @MainActor @Sendable () -> Void
    var restore: @MainActor @Sendable () -> Void

    #if os(iOS)
    static let live = LiveAudioSession(
        activate: {
            let session = AVAudioSession.sharedInstance()
            if saved == nil { saved = (session.category, session.mode, session.categoryOptions) }
            try? session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try? session.setActive(true)
        },
        restore: {
            let session = AVAudioSession.sharedInstance()
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            if let saved { try? session.setCategory(saved.0, mode: saved.1, options: saved.2) }
            saved = nil
        })
    @MainActor private static var saved: (AVAudioSession.Category, AVAudioSession.Mode, AVAudioSession.CategoryOptions)?
    #else
    static let live = LiveAudioSession(activate: {}, restore: {})
    #endif
}

/// One live voice session (liveVoice.ts `LiveVoice`). A screen owns one
/// (`@State private var live = LiveVoice()`), starts it from the composer's voice button, and
/// shows `LiveVoiceStage` or `LiveVoiceOrb` (LiveVoiceViews.swift). Leaving the screen calls
/// `stop(now: true)`; backgrounding the app and the quiet and length limits end it here.
///
/// One session at a time in the app: starting another ends the first with `.replaced`.
@MainActor @Observable final class LiveVoice {
    /// A screen's own turn: answers what the candidate said (or typed) and returns what the coach
    /// says next (liveVoice.ts `Delegate`). Throwing says the coach couldn't be reached.
    typealias Delegate = @MainActor (_ said: String) async throws -> String

    private(set) var status: LiveVoiceStatus = .idle
    private(set) var muted = false
    private(set) var transcript: [LiveTurn] = []
    private(set) var error: LiveVoiceError?
    /// A heads-up for the status line, e.g. shortly before the hard session cap.
    private(set) var notice: String?
    private(set) var endReason: LiveVoiceEndReason?
    /// From `session.usage.updated`, then `session.closed`: the billed seconds.
    private(set) var usageSeconds: Double?
    private(set) var closeReason: String?
    /// 0-1 for the orb: the microphone while listening, the coach's audio while speaking.
    private(set) var level: Double = 0

    /// Study, mock and resume: the screen's own turn. Without it (chat) the gateway answers.
    @ObservationIgnored var delegate: Delegate?
    /// The student's progress summary for the gateway's answers (`wspCoachContext`).
    @ObservationIgnored var studentContext: @MainActor () -> String? = { nil }

    @ObservationIgnored private let gateway: LiveGateway
    @ObservationIgnored private let audioSession: LiveAudioSession
    @ObservationIgnored private let makeTransport: @MainActor () -> LiveVoiceTransport
    @ObservationIgnored private let now: @MainActor () -> Double
    @ObservationIgnored private let maxSeconds: Double
    @ObservationIgnored private let idleSeconds: Double

    @ObservationIgnored private var transport: LiveVoiceTransport?
    @ObservationIgnored private var mode: LiveVoiceMode = .chat
    @ObservationIgnored private var opening = ""
    /// Bumped by every start and release, so a late reply for an earlier session is dropped.
    @ObservationIgnored private var starts = 0
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var queue: Task<Void, Never>?
    @ObservationIgnored private var requests: Task<Void, Never>?
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    @ObservationIgnored private var inputLevel = 0.0
    @ObservationIgnored private var outputLevel = 0.0
    @ObservationIgnored private var started = false
    @ObservationIgnored private var startedAt = 0.0
    @ObservationIgnored private var lastActivity = 0.0
    @ObservationIgnored private var speakingUntil = 0.0
    @ObservationIgnored private var awaitingUntil = 0.0
    @ObservationIgnored private var pending = 0
    @ObservationIgnored private var startDeadline: Double?
    @ObservationIgnored private var droppedDeadline: Double?
    @ObservationIgnored private var closeDeadline: Double?
    // What of the transcript was already handed to a turn: turns before heardTurn, and the first
    // heardChars characters of heardTurn (later words merge into the same turn).
    @ObservationIgnored private var heardTurn = 0
    @ObservationIgnored private var heardChars = 0

    /// The one live session of the app.
    private static weak var current: LiveVoice?
    /// A recent "voice isn't set up here" answer, so the button doesn't ask again at once.
    private static var unavailableUntil = 0.0
    private var unavailableMarks = 0

    /// Forgets a remembered "not set up" answer (tests).
    static func forgetUnavailable() { unavailableUntil = 0 }

    init(
        gateway: LiveGateway = .live,
        audioSession: LiveAudioSession = .live,
        maxSeconds: Double = LiveVoiceRules.MAX_SESSION_SECONDS,
        idleSeconds: Double = LiveVoiceRules.IDLE_SECONDS,
        autoTick: Bool = true,
        now: @escaping @MainActor () -> Double = { ProcessInfo.processInfo.systemUptime },
        transport: @escaping @MainActor () -> LiveVoiceTransport = { LiveVoiceWebView() }
    ) {
        self.gateway = gateway
        self.audioSession = audioSession
        self.maxSeconds = maxSeconds
        self.idleSeconds = idleSeconds
        self.autoTick = autoTick
        self.now = now
        self.makeTransport = transport
    }

    @ObservationIgnored private let autoTick: Bool

    isolated deinit { release() }

    // MARK: What the screen shows

    private static let LIVE: Set<LiveVoiceStatus> = [.listening, .speaking, .thinking]

    private var live: Bool { Self.LIVE.contains(status) }

    /// Voice is on (the composer shows Mute and End): connecting through closing.
    var voiceActive: Bool { live || status == .connecting || status == .closing }

    /// Muted and live (the composer's Mute shows pressed).
    var voiceMicOff: Bool { voiceActive && muted }

    /// The orb's state (liveVoice.ts `orbState`).
    var orbPhase: VoicePhase {
        switch status {
        case .speaking: .speaking
        case .listening: .listening
        default: .thinking
        }
    }

    /// The composer's status line (useLiveComposer's `status`): the error (the blocked-sound one is
    /// shown by the stage), else the time notice, else why voice ended, else connecting or ending.
    var statusLine: String? {
        if let error, error.code != .audio { return error.message }
        if let notice { return notice }
        if let note = LiveVoiceRules.endNote(status: status, endReason: endReason) { return note }
        return switch status {
        case .connecting: "Connecting voice…"
        case .closing: "Ending voice…"
        default: nil
        }
    }

    /// The blocked-sound notice, for a screen with no stage to show it.
    var blocked: String? { error?.code == .audio ? error?.message : nil }

    /// Whether the button should offer voice now: false for a minute after the gateway said it
    /// can't run it (liveVoice.ts `voiceUnavailable`).
    var voiceReady: Bool {
        _ = unavailableMarks // observed: the button redraws when voice is marked unavailable
        return now() >= Self.unavailableUntil
    }

    /// Asks the gateway whether it has voice (GET /api/voice/status), so a button for a gateway
    /// with none shows dimmed before it is pressed (the web's `markVoice`). A session in progress
    /// is left alone.
    func refreshAvailability() async {
        guard !voiceActive else { return }
        if await gateway.status() == false { markUnavailable() }
    }

    private func markUnavailable() {
        Self.unavailableUntil = now() + LiveVoiceRules.UNAVAILABLE_SECONDS
        unavailableMarks += 1
    }

    /// Waits for `condition` on the main actor, polling as the web's embedded Coach does; throws
    /// when `seconds` pass first or the task is cancelled. For a screen's delegate that has to
    /// wait for its own reply to finish.
    static func wait(seconds: Double, until condition: @MainActor () -> Bool) async throws {
        let end = ProcessInfo.processInfo.systemUptime + seconds
        while !condition() {
            guard ProcessInfo.processInfo.systemUptime < end else { throw CancellationError() }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    // MARK: Start and stop

    /// Starts a session. `opening` is a line to say first (the question on the table).
    func start(
        mode: LiveVoiceMode,
        opening: String = "",
        delegate: Delegate? = nil
    ) {
        guard !live, status != .connecting, status != .closing else { return }
        if let other = Self.current, other !== self { other.stop(reason: .replaced) }
        Self.current = self
        self.mode = mode
        self.delegate = delegate ?? self.delegate
        self.opening = opening.trimmingCharacters(in: .whitespacesAndNewlines)
        heardTurn = 0
        heardChars = 0
        starts += 1
        let mine = starts
        status = .connecting
        muted = false
        transcript = []
        error = nil
        notice = nil
        endReason = nil
        usageSeconds = nil
        closeReason = nil
        started = false
        startDeadline = nil
        droppedDeadline = nil
        closeDeadline = nil
        pending = 0
        level = 0
        startTicker()
        observeApp()
        requests = Task { [weak self] in
            // The status route first: a gateway with no voice says so before the mic opens.
            guard let self, await gateway.status() else {
                self?.fail(.notConfigured, ifStart: mine, remember: true)
                return
            }
            guard self.starts == mine else { return }
            audioSession.activate()
            let page = makeTransport()
            page.onMessage = { [weak self] message in self?.receive(message, start: mine) }
            transport = page
            // The student may sit on the microphone prompt; a page that never reports anything at
            // all fails like a lost network.
            startDeadline = now() + 120
            page.start()
        }
    }

    /// Ends the session: gracefully (`session.close`, then everything stays open until
    /// `session.closed`), or at once with `now` (leaving the screen cannot wait for the last event).
    func stop(reason: LiveVoiceEndReason = .user, now immediately: Bool = false) {
        guard status != .ended, status != .error, status != .idle else { return }
        endReason = reason
        guard live else { return finish() }
        status = .closing
        send("session.close")
        if immediately { return finish() }
        closeDeadline = now() + LiveVoiceRules.CLOSE_SECONDS
    }

    func setMuted(_ muted: Bool) {
        transport?.setMuted(muted)
        self.muted = muted
    }

    func resumeAudio() { transport?.resumeAudio() }

    /// Typed text while voice is on: with client delegation it goes straight to our backend, and the
    /// answer comes back as speakable commentary.
    func sendText(_ text: String) {
        let typed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1500))
        guard !typed.isEmpty, live else { return }
        transcript.append(LiveTurn(role: .user, text: typed))
        send("session.thinking.append", ["delegation_id": NSNull(), "content": "The candidate typed: \(typed)"])
        markHeard()
        answer(delegationId: nil, typed: typed)
    }

    // MARK: Messages from the page

    private func receive(_ message: LiveBridgeMessage, start mine: Int) {
        guard starts == mine, status != .ended, status != .error else { return }
        switch message {
        case .connection(let state): LiveVoiceLog.log.info("page connection \(state, privacy: .public)")
        case .failure(let code): LiveVoiceLog.log.info("page failure \(code.rawValue, privacy: .public)")
        case .offer: LiveVoiceLog.log.info("page offer")
        case .ready: LiveVoiceLog.log.info("page ready")
        case .channelClosed: LiveVoiceLog.log.info("page channel closed")
        case .audio(let blocked): LiveVoiceLog.log.info("page audio blocked \(blocked, privacy: .public)")
        case .event, .levels: break
        }
        switch message {
        case .ready, .audio(blocked: false):
            if error?.code == .audio { error = nil }
        case .offer(let sdp):
            requests = Task { [weak self] in
                guard let self else { return }
                let reply = await gateway.session(sdp, mode)
                guard starts == mine, transport != nil else { return }
                switch reply {
                case .answer(let answer):
                    // session.started should follow within seconds; never leave "Connecting…" up forever.
                    startDeadline = now() + LiveVoiceRules.START_SECONDS
                    transport?.answer(answer)
                case .failure(let code):
                    fail(code, ifStart: mine, remember: code == .notConfigured)
                }
            }
        case .event(let text):
            if let event = LiveEvent.parse(text) { onEvent(event) }
        case .levels(let input, let output):
            inputLevel = input
            outputLevel = output
        case .connection(let state):
            droppedDeadline = nil
            if state == "failed" {
                fail(.network, message: LiveVoiceRules.DROPPED, ifStart: mine)
            } else if state == "disconnected" {
                // A blip (a network switch) often heals itself; a connection that stays down does not.
                droppedDeadline = now() + LiveVoiceRules.DROPPED_SECONDS
            }
        case .channelClosed:
            // Closing on our own end is expected; closing under a live session is a lost connection.
            if status == .closing { finish() } else { fail(.network, message: LiveVoiceRules.DROPPED, ifStart: mine) }
        case .failure(let code):
            fail(code, ifStart: mine, remember: false)
        case .audio(blocked: true):
            error = LiveVoiceError(code: .audio, message: LiveVoiceRules.AUDIO_BLOCKED)
        }
    }

    private func onEvent(_ event: LiveEvent) {
        switch event {
        case .started, .closed, .delegation: LiveVoiceLog.log.info("event \(String(describing: event).prefix(12), privacy: .public)")
        default: break
        }
        switch event {
        case .started:
            guard !started else { return }
            started = true
            startDeadline = nil
            startedAt = now()
            lastActivity = startedAt
            status = .listening
            if !opening.isEmpty {
                send("session.commentary.append", ["delegation_id": NSNull(), "content": opening])
                awaitingUntil = now() + LiveVoiceRules.AUDIO_WAIT
            }
        case .inputDelta(let delta):
            lastActivity = now()
            transcript = LiveVoiceRules.appendDelta(transcript, role: .user, delta: delta)
        case .outputDelta(let delta):
            lastActivity = now()
            transcript = LiveVoiceRules.appendDelta(transcript, role: .assistant, delta: delta)
        case .delegation(let id):
            answer(delegationId: id)
        case .usage(let seconds):
            usageSeconds = seconds
        case .closed(let seconds, let reason):
            usageSeconds = seconds
            closeReason = reason
            finish()
        case .ignored:
            break
        }
    }

    // MARK: Delegation (liveVoice.ts:449-480)

    /// Answers one delegated (or typed) turn and returns it as commentary. Turns run one at a time,
    /// in order, so a conversation's state is never raced.
    private func answer(delegationId: String?, typed: String? = nil) {
        let generation = starts
        pending += 1
        lastActivity = now()
        if live { status = .thinking }
        // Study and mock take what was said now, before later words or typing can join it.
        let said = delegate != nil ? (typed ?? heard()) : ""
        let previous = queue
        queue = Task { [weak self] in
            await previous?.value
            guard let self, starts == generation else { return }
            var content = LiveVoiceRules.COULDNT_REACH
            if let reply = await (delegate != nil ? relay(said) : ask()), !reply.isEmpty { content = reply }
            guard starts == generation else { return }
            pending -= 1
            lastActivity = now()
            // Until the reply's audio starts, the coach is still thinking, not waiting on the student.
            awaitingUntil = now() + LiveVoiceRules.AUDIO_WAIT
            send("session.commentary.append", ["delegation_id": delegationId ?? NSNull(), "content": content])
        }
    }

    /// Chat: the gateway answers from the transcript with the Coach's DeepSeek path.
    private func ask() async -> String? {
        let context = studentContext()
        return await gateway.delegate(Array(transcript.suffix(40)), context)
    }

    /// ...or the screen's own turn, whose reply is what voice says (30 s at most).
    private func relay(_ said: String) async -> String? {
        guard !said.isEmpty else { return LiveVoiceRules.UNHEARD }
        guard let delegate else { return nil }
        let reply: String? = await withTaskGroup(of: String?.self) { group in
            group.addTask { try? await delegate(said) }
            group.addTask {
                try? await Task.sleep(for: .seconds(LiveVoiceRules.DELEGATE_SECONDS))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        return reply.map { String($0.prefix(1800)) }
    }

    /// Study and mock: what the candidate said since the last turn.
    private func heard() -> String {
        let said = transcript.enumerated()
            .compactMap { index, turn -> String? in
                guard turn.role == .user, index >= heardTurn else { return nil }
                let skip = index == heardTurn ? heardChars : 0
                return String(turn.text.dropFirst(skip)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        markHeard()
        return said
    }

    private func markHeard() {
        heardTurn = max(0, transcript.count - 1)
        heardChars = transcript.last?.text.count ?? 0
    }

    // MARK: Clock (liveVoice.ts tick)

    private func startTicker() {
        ticker?.cancel()
        guard autoTick else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                self?.tick()
            }
        }
    }

    /// One step of the clock: the connection deadlines, the orb's level, speaking and thinking
    /// (from the sound's level), the heads-up, and the quiet and length limits. Tests call it
    /// with their own `now`.
    func tick() {
        let time = now()
        if let deadline = startDeadline, time >= deadline, status == .connecting {
            return fail(.network, ifStart: starts, remember: false)
        }
        if let deadline = droppedDeadline, time >= deadline {
            return fail(.network, message: LiveVoiceRules.DROPPED, ifStart: starts)
        }
        if let deadline = closeDeadline, time >= deadline { return finish() }
        guard started, live || status == .closing else { return }
        let speakingNow = status == .speaking
        if outputLevel > (speakingNow ? LiveVoiceRules.HOLDING_LEVEL : LiveVoiceRules.SPEAKING_LEVEL) {
            speakingUntil = time + LiveVoiceRules.SPEAKING_HOLD
            awaitingUntil = 0 // the reply's audio has started
        }
        let speaking = time < speakingUntil
        if speaking || pending > 0 || muted || inputLevel > LiveVoiceRules.TALKING_LEVEL { lastActivity = time }
        guard status != .closing else { return }
        if time - startedAt > maxSeconds { return stop(reason: .limit) }
        if notice == nil, time - startedAt > maxSeconds - LiveVoiceRules.HEADS_UP_SECONDS {
            notice = LiveVoiceRules.HEADS_UP
        }
        if time - lastActivity > idleSeconds { return stop(reason: .idle) }
        let next: LiveVoiceStatus = speaking ? .speaking : (pending > 0 || time < awaitingUntil ? .thinking : .listening)
        if live, next != status { status = next }
        // The orb: the microphone while listening, the coach's audio while speaking.
        let shownLevel = status == .speaking ? outputLevel : (status == .listening && !muted ? inputLevel : 0)
        if abs(shownLevel - level) > 0.01 || shownLevel == 0 { level = shownLevel }
    }

    // MARK: Sending

    private func send(_ type: String, _ fields: [String: Any] = [:]) {
        var event: [String: Any] = ["type": type, "event_id": "wsp_\(UUID().uuidString.lowercased())"]
        event.merge(fields) { $1 }
        guard let data = try? JSONSerialization.data(withJSONObject: event),
              let json = String(data: data, encoding: .utf8)
        else { return }
        transport?.send(json)
    }

    // MARK: Ending

    private func fail(_ code: LiveVoiceErrorCode, message: String? = nil, ifStart mine: Int, remember: Bool = false) {
        guard starts == mine, status != .ended else { return }
        if remember || code == .notConfigured { markUnavailable() }
        release()
        status = .error
        error = LiveVoiceError(code: code, message: message ?? LiveVoiceRules.message(for: code))
    }

    private func finish() {
        release()
        status = .ended
        // The time notice and a blocked-sound notice belong to the session that just ended.
        notice = nil
        if error?.code == .audio { error = nil }
    }

    /// Lets go of everything: the microphone first.
    private func release() {
        starts += 1
        ticker?.cancel()
        ticker = nil
        queue?.cancel()
        queue = nil
        requests?.cancel()
        requests = nil
        startDeadline = nil
        droppedDeadline = nil
        closeDeadline = nil
        awaitingUntil = 0
        pending = 0
        inputLevel = 0
        outputLevel = 0
        level = 0
        started = false
        let page = transport
        transport = nil
        page?.onMessage = nil
        page?.close()
        if page != nil { audioSession.restore() }
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
        if Self.current === self { Self.current = nil }
    }

    /// Leaving or hiding the app ends the session (the web's pagehide and visibilitychange); a
    /// phone call or Siri taking the audio is a lost connection.
    private func observeApp() {
        #if os(iOS)
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.stop(reason: .hidden, now: true) }
            },
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
                let began = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
                MainActor.assumeIsolated {
                    guard let self, began else { return }
                    self.fail(.network, message: LiveVoiceRules.DROPPED, ifStart: self.starts)
                }
            },
        ]
        #endif
    }
}
