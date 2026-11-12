import AVFoundation
import Foundation
import Observation
import os
import Speech
import Synchronization

// Speech in and out (src/lib/speech.ts). `SpeechRecognizer` is the web's `useSpeech`: speech-to-text
// through the gateway's OpenAI transcription (Dictation.swift) when the gateway has it set up, else,
// and after one failed transcription in this app session, with the system recognizer (on-device when
// the device supports it). `SpeechVoice` is `useVoice`: the drill's "interviewer" reading a line
// aloud, with OpenAI's voice through the gateway when it has one (live_voice.py), otherwise the
// system voice.

/// Speech-to-text (X-29). A screen owns one (`@State private var speech = SpeechRecognizer()`)
/// and reads `listening`, `transcript` and `error`, and `level()` for the waveform.
///
/// Through the gateway, words arrive a phrase at a time, after each pause. `stop()` closes the mic
/// at once, but the last words are still on their way: `listening` stays true and `transcribing` is
/// true (a screen shows "Transcribing…") until they land in `transcript`, at most `Dictation.FINISH`
/// later. `finish()` is `stop()` that returns the whole answer; `abort()` ends everything now and
/// drops the words still on their way, as does setting `transcript` meanwhile.
@MainActor @Observable final class SpeechRecognizer {
    /// Whether this device has an English recognizer at all (the web's `speechSupported`).
    nonisolated static let speechSupported = SFSpeechRecognizer(locale: Locale(identifier: "en-US")) != nil

    /// The web's error copy, by the web's error names. "Allow it in your browser" reads "in Settings"
    /// here, since there's no browser.
    private nonisolated static let ERRORS: [String: String] = [
        "not-allowed": "Microphone access is blocked. Allow it in Settings, or switch to typing.",
        "service-not-allowed": "Dictation isn’t available here. Switch to typing to answer instead.",
        "no-speech": "Didn’t catch anything. Try again, a little closer to the mic.",
        "network": "Dictation needs a connection. Switch to typing, or try again.",
        "audio-capture": "No microphone found. Connect one, or switch to typing.",
        "transcription": "Couldn’t turn that recording into words. Try again, or switch to typing.",
    ]

    /// Once the gateway can't transcribe here (a transcription failed), the rest of this app session
    /// uses the on-device recognizer (the web's `failed`).
    nonisolated(unsafe) static var gatewayFailed = false

    nonisolated static func message(for key: String) -> String {
        ERRORS[key] ?? "Something went wrong with the mic."
    }

    /// The recognizer's errors under the web's names, so they share its copy and its handling.
    nonisolated static func errorKey(_ error: any Error) -> String {
        let e = error as NSError
        switch (e.domain, e.code) {
        case ("kAFAssistantErrorDomain", 1110): return "no-speech"
        case ("kAFAssistantErrorDomain", 216), ("kLSRErrorDomain", 301): return "aborted"
        case ("kLSRErrorDomain", 201): return "service-not-allowed"
        case (NSURLErrorDomain, _): return "network"
        default: return "\(e.domain) \(e.code)"
        }
    }

    /// The permission answers under the web's names: speech recognition or the microphone turned
    /// off for the app is the browser's blocked mic ("not-allowed", whose copy points to Settings);
    /// recognition a device policy forbids is "service-not-allowed". nil when both are granted.
    nonisolated static func permissionKey(speech: SFSpeechRecognizerAuthorizationStatus, microphone: Bool) -> String? {
        switch speech {
        case .authorized: microphone ? nil : "not-allowed"
        case .denied: "not-allowed"
        default: "service-not-allowed"
        }
    }

    private(set) var listening = false
    /// Stopped, with the last words still being turned into text (`listening` stays true until they land).
    private(set) var transcribing = false
    private var said = ""
    /// What was heard, including the `from` text a start continues. Setting it is the web's
    /// `setTranscript`: words still on their way are dropped.
    var transcript: String {
        get { said }
        set {
            if transcribing { abort() }
            said = newValue
        }
    }
    private(set) var error: String?

    // Whether we still want to be listening. A recognition task ends on its own (silence, or about
    // a minute of talk on the server recognizer); while this is set, a new one picks up where it
    // left off.
    @ObservationIgnored private var wanted = false
    // Text from earlier sessions of this same answer.
    @ObservationIgnored private var kept = ""
    @ObservationIgnored private var live: Live?
    // Bumped by every session, start and stop, so events from a session that's been replaced or
    // stopped (or a permission prompt answered after a stop) are ignored: a late result can't
    // overwrite a newer answer.
    @ObservationIgnored private var session = 0
    // The mic's loudness, written by the audio thread's tap and read by the waveform every frame.
    private nonisolated let meter = MicMeter()
    private let claim = AudioClaim()

    @ObservationIgnored private var remote: Remote?
    // Callers waiting in `finish()` for the last words.
    @ObservationIgnored private var waiters: [CheckedContinuation<String, Never>] = []
    @ObservationIgnored private var cap: Task<Void, Never>?

    private struct Live {
        let recognizer: SFSpeechRecognizer
        let engine: AVAudioEngine
        let request: SFSpeechAudioBufferRecognitionRequest
        let task: SFSpeechRecognitionTask
        let observers: [any NSObjectProtocol]
    }

    /// A recording through the gateway.
    private struct Remote {
        let dictation: GatewayDictation
        let observers: [any NSObjectProtocol]
    }

    isolated deinit {
        wanted = false
        detach()
        claim.release()
    }

    /// The mic's level right now (`Waveform.rms` of the latest buffer), nil when not listening. Safe
    /// to read from any thread, every frame.
    nonisolated func level() -> Double? { meter.level }

    /// Starts listening, continuing `from` (text already in the answer box).
    func start(from: String = "") {
        guard Self.speechSupported else { return }
        detach()
        cap?.cancel()
        transcribing = false
        resumeWaiters()
        error = nil
        wanted = true
        kept = from.isEmpty ? "" : "\(Self.trim(from)) "
        said = from
        listening = true
        session += 1
        let ticket = session
        Task { [weak self] in
            // The gateway's transcription needs only the microphone; the on-device recognizer, speech
            // recognition too.
            let viaGateway = await Self.viaGateway()
            let problem = await Native.permissionProblem(speech: !viaGateway)
            guard let self, self.session == ticket, self.wanted else { return }
            if let problem {
                self.fail(problem)
            } else if viaGateway {
                self.beginGateway()
            } else {
                self.begin()
            }
        }
    }

    /// Whether this start goes through the gateway: it has OpenAI's voice and no transcription has
    /// failed in this app session. `/api/voice/status` is asked once and remembered (SpeechVoice).
    static func viaGateway(ready: () async -> Bool = { await SpeechVoice.Gateway.shared.ready() }) async -> Bool {
        guard !gatewayFailed else { return false }
        return await ready()
    }

    /// Ends listening. On-device, whatever was heard so far stays in `transcript`. Through the
    /// gateway the mic closes now, and the words still on their way land in `transcript` before
    /// `listening` turns false (see `finish()`).
    func stop() {
        wanted = false
        if let remote {
            guard !transcribing else { return }
            transcribing = true
            remote.dictation.stop()
            let ticket = session
            cap = Task { [weak self] in
                try? await Task.sleep(for: Dictation.FINISH)
                guard !Task.isCancelled, let self, self.session == ticket else { return }
                self.remote?.dictation.abort()
                self.complete()
            }
            return
        }
        session += 1
        detach()
        cap?.cancel()
        transcribing = false
        listening = false
        claim.release()
        resumeWaiters()
    }

    /// `stop()` that waits for the last words and returns the whole answer.
    @discardableResult
    func finish() async -> String {
        stop()
        guard transcribing else { return said }
        return await withCheckedContinuation { waiters.append($0) }
    }

    /// Ends listening now and drops the words still on their way.
    func abort() {
        wanted = false
        session += 1
        detach()
        cap?.cancel()
        transcribing = false
        listening = false
        claim.release()
        resumeWaiters()
    }

    private func resumeWaiters() {
        let waiting = waiters
        waiters = []
        for waiter in waiting { waiter.resume(returning: said) }
    }

    // MARK: Through the gateway

    private func beginGateway() {
        guard Native.activateRecording() else { return fail("audio-capture") }
        claim.take()
        session += 1
        let id = session
        let dictation = GatewayDictation(
            meter: meter,
            onText: { [weak self] text in self?.gatewayText(text, in: id) },
            onFailure: { [weak self] in self?.gatewayFailed(in: id) },
            onEnd: { [weak self] in self?.gatewayEnded(in: id) })
        do {
            try dictation.start()
        } catch {
            return fail("audio-capture")
        }
        guard let engine = dictation.engine else { return fail("audio-capture") }
        remote = Remote(dictation: dictation, observers: observe(engine, id))
    }

    private func gatewayText(_ text: String, in id: Int) {
        guard id == session, remote != nil else { return }
        said = kept + Self.trim(text)
    }

    /// A transcription failed: this app session dictates on-device from now on, and this one says so.
    private func gatewayFailed(in id: Int) {
        guard id == session, remote != nil else { return }
        Self.gatewayFailed = true
        wanted = false
        error = Self.message(for: "transcription")
        complete()
    }

    /// The recording ended and its last words landed (stopped, the two-minute cap, or the audio
    /// changed). While we still want to listen, a new recording picks up where this one left off.
    private func gatewayEnded(in id: Int) {
        guard id == session, let remote else { return }
        if wanted {
            detachRemote()
            kept = said.isEmpty ? "" : "\(Self.trim(said)) "
            return beginGateway()
        }
        // Nothing said at all, as the on-device recognizer reports it.
        if remote.dictation.queue.words.isEmpty { error = Self.message(for: "no-speech") }
        complete()
    }

    /// Listening is over. The words landed before this, and `listening` turns false a beat later, so
    /// a screen that copies `transcript` while it is listening sees the last words first.
    private func complete() {
        cap?.cancel()
        let ticket = session
        detachRemote()
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(100))
            guard let self, self.session == ticket else { return }
            self.transcribing = false
            self.listening = false
            self.claim.release()
            self.resumeWaiters()
        }
    }

    private func detachRemote() {
        meter.listen(false)
        guard let remote else { return }
        self.remote = nil
        for observer in remote.observers { NotificationCenter.default.removeObserver(observer) }
        remote.dictation.abort()
    }

    private func begin() {
        // The web's recognizer reports an unreachable service as "network".
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")), recognizer.isAvailable else {
            return fail("network")
        }
        guard Native.activateRecording() else { return fail("audio-capture") }
        claim.take()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        request.addsPunctuation = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        // No microphone (or none we may use) reports an empty format; a tap on it would crash.
        guard format.sampleRate > 0, format.channelCount > 0 else { return fail("audio-capture") }
        meter.listen(true)
        Native.feed(input, format: format, into: request, meter: meter)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            meter.listen(false)
            return fail("audio-capture")
        }
        session += 1
        let id = session
        let task = Native.recognize(recognizer, request) { [weak self] heard in self?.heard(heard, in: id) }
        live = Live(recognizer: recognizer, engine: engine, request: request, task: task, observers: observe(engine, id))
    }

    /// The audio can be taken away mid-answer: the engine stops when its input changes (a headset
    /// plugged in or out, a new sample rate), and on iPhone and iPad a call or alarm interrupts the
    /// session. A changed input rebuilds through the normal end path, picking up where it was; an
    /// interruption ends listening, keeping what was heard, so nothing stays "listening" on a mic
    /// that's gone. Nothing restarts during the interruption; the student starts again after it.
    private func observe(_ engine: AVAudioEngine, _ id: Int) -> [any NSObjectProtocol] {
        var observers = [
            Native.observe(.AVAudioEngineConfigurationChange, object: engine) { [weak self] _ in
                self?.audioLost(in: id, interrupted: false)
            },
        ]
        #if os(iOS)
        observers.append(Native.observe(AVAudioSession.interruptionNotification, key: AVAudioSessionInterruptionTypeKey) { [weak self] type in
            guard type == AVAudioSession.InterruptionType.began.rawValue else { return }
            self?.audioLost(in: id, interrupted: true)
        })
        observers.append(Native.observe(AVAudioSession.routeChangeNotification, key: AVAudioSessionRouteChangeReasonKey) { [weak self] reason in
            let device: [AVAudioSession.RouteChangeReason] = [.oldDeviceUnavailable, .newDeviceAvailable]
            guard let reason, device.map(\.rawValue).contains(reason) else { return }
            self?.audioLost(in: id, interrupted: false)
        })
        #endif
        return observers
    }

    private func audioLost(in id: Int, interrupted: Bool) {
        guard id == session else { return }
        if interrupted { wanted = false }
        if let remote {
            // What was recorded is still transcribed; the end follows the last words.
            if !transcribing { remote.dictation.stop() }
            return
        }
        guard live != nil else { return }
        ended()
    }

    private func heard(_ heard: Heard, in id: Int) {
        guard id == session, live != nil else { return }
        if let text = heard.text { self.said = kept + Self.trim(text) }
        if let key = heard.error {
            // Silence ends a session; that's handled by restarting, not an error.
            if key == "aborted" || (key == "no-speech" && wanted) { return ended() }
            return fail(key)
        }
        if heard.isFinal { ended() }
    }

    private func fail(_ key: String) {
        wanted = false
        error = Self.message(for: key)
        ended()
    }

    // The web's `onend`: a session finished; carry on in a new one while we still want to listen.
    private func ended() {
        detach()
        if wanted {
            kept = said.isEmpty ? "" : "\(Self.trim(said)) "
            begin()
            return
        }
        listening = false
        claim.release()
    }

    private func detach() {
        meter.listen(false)
        detachRemote()
        guard let live else { return }
        self.live = nil
        for observer in live.observers { NotificationCenter.default.removeObserver(observer) }
        live.task.cancel()
        live.request.endAudio()
        live.engine.stop()
        live.engine.inputNode.removeTap(onBus: 0)
    }

    private nonisolated static func trim(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Reading text aloud (X-34). A screen owns one (`@State private var voice = SpeechVoice()`).
@MainActor @Observable final class SpeechVoice {
    /// The system voice is always there natively (the web's `voiceSupported`).
    nonisolated static let voiceSupported = true

    /// The gateway's `VOICE_*` error codes (live_voice.py), for diagnostics only: any failure falls
    /// back to the system voice, whatever its code.
    enum Failure: String, Sendable, CaseIterable {
        case notConfigured = "VOICE_NOT_CONFIGURED", access = "VOICE_ACCESS", quota = "VOICE_QUOTA"
        case busy = "VOICE_BUSY", network = "VOICE_NETWORK", provider = "VOICE_PROVIDER", request = "VOICE_REQUEST"

        private struct Body: Decodable { struct Detail: Decodable { let code: String }; let error: Detail }

        /// The code in an error reply `{error:{code,message},requestId}`.
        static func code(in body: Data) -> Failure? {
            (try? JSONDecoder().decode(Body.self, from: body)).flatMap { Failure(rawValue: $0.error.code) }
        }
    }

    /// What the gateway accepts to speak: whitespace collapsed to single spaces, at most 2,000
    /// characters (live_voice.py `MAX_SPEECH_TEXT`).
    nonisolated static func spokenText(_ text: String) -> String {
        String(String.UnicodeScalarView(text.split(whereSeparator: \.isWhitespace).joined(separator: " ").unicodeScalars.prefix(2_000)))
    }

    private nonisolated static let log = Logger(subsystem: "WSPPrep", category: "voice")

    /// Whether the gateway's voice is ready, and the calls that use it. Successful availability is
    /// shared for the app session; a failure is asked again on the next spoken line.
    @MainActor final class Gateway {
        static let shared = Gateway(
            status: {
                let reply: VoiceStatus? = await APIClient.shared.get("/api/voice/status", timeout: .seconds(5))
                return reply?.voice == true
            },
            audio: { text in
                guard let reply = await APIClient.shared.send(
                    "/api/voice", method: "POST", body: try? JSONEncoder().encode(["text": text]), timeout: .seconds(25))
                else { return nil }
                guard (200..<300).contains(reply.status) else {
                    SpeechVoice.log.info("voice failed: \(Failure.code(in: reply.data)?.rawValue ?? "\(reply.status)", privacy: .public)")
                    return nil
                }
                return reply.data
            })

        private let status: @Sendable () async -> Bool
        private let audio: @Sendable (String) async -> Data?
        private let statusDeadline: Duration
        private let audioDeadline: Duration
        private var check: Task<Bool, Never>?

        nonisolated init(
            status: @escaping @Sendable () async -> Bool,
            audio: @escaping @Sendable (String) async -> Data?,
            statusDeadline: Duration = .seconds(5),
            audioDeadline: Duration = .seconds(25)
        ) {
            self.status = status
            self.audio = audio
            self.statusDeadline = statusDeadline
            self.audioDeadline = audioDeadline
        }

        /// A hanging lookup counts as not ready after its deadline.
        func ready() async -> Bool {
            if let check { return await check.value }
            let status = self.status, limit = statusDeadline
            let check = Task { () async -> Bool in
                let ok = await Native.deadline(limit) { () async -> Bool? in await status() }
                return ok ?? false
            }
            self.check = check
            let ok = await check.value
            if !ok, self.check == check { self.check = nil }
            return ok
        }

        /// MP3 audio for `text` (cleaned up by `spokenText`), or nil on any failure or after its deadline.
        func speech(_ text: String) async -> Data? {
            let audio = self.audio, spoken = SpeechVoice.spokenText(text)
            guard !spoken.isEmpty else { return nil }
            return await Native.deadline(audioDeadline) { () async -> Data? in await audio(spoken) }
        }

        func invalidate() { check = nil }
    }

    private(set) var speaking = false

    private let gateway: Gateway
    private let watchdogDelay: Duration
    private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var events: SynthesizerEvents? = nil
    // The line being fetched or played as audio, so a newer line (or hush) can cut it off cleanly.
    @ObservationIgnored private var current: Job? = nil
    // The line the system voice is speaking.
    @ObservationIgnored private var line: Line? = nil
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    private let claim = AudioClaim()

    @MainActor private final class Job {
        let onEnd: (@MainActor () -> Void)?
        var task: Task<Void, Never>?
        var player: AVAudioPlayer?
        var playerEvents: PlayerEvents?
        init(onEnd: (@MainActor () -> Void)?) { self.onEnd = onEnd }
    }

    @MainActor private final class Line {
        let utterance: AVSpeechUtterance
        let onEnd: (@MainActor () -> Void)?
        var watchdog: Task<Void, Never>?
        var id: ObjectIdentifier { ObjectIdentifier(utterance) }
        init(utterance: AVSpeechUtterance, onEnd: (@MainActor () -> Void)?) {
            self.utterance = utterance
            self.onEnd = onEnd
        }
    }

    /// `watchdog`: how long the system voice may take to start before the line carries on without it.
    init(gateway: Gateway = .shared, watchdog: Duration = .milliseconds(2500)) {
        self.gateway = gateway
        self.watchdogDelay = watchdog
        let events = SynthesizerEvents { [weak self] event, id in self?.synthesizerEvent(event, id) }
        self.events = events
        synthesizer.delegate = events
        #if os(iOS)
        // A call or alarm cuts the line off: it ends as a hush does, and the mic doesn't open while
        // the call holds the audio. A player can stop when its headphones go without reporting it,
        // so that line is finished here and the mic still opens after it.
        observers = [
            Native.observe(AVAudioSession.interruptionNotification, key: AVAudioSessionInterruptionTypeKey) { [weak self] type in
                guard type == AVAudioSession.InterruptionType.began.rawValue else { return }
                self?.interrupted()
            },
            Native.observe(AVAudioSession.routeChangeNotification, key: AVAudioSessionRouteChangeReasonKey) { [weak self] reason in
                guard reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
                self?.routeChanged()
            },
        ]
        #endif
    }

    isolated deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        stopCurrent()
        cancelSystem()
        claim.release()
    }

    /// Calls `onEnd` when done, so the mic can open next. A cancelled line never calls it. The
    /// returned task finishes once the line is playing (or handed to the system voice).
    @discardableResult
    func say(_ text: String, onEnd: (@MainActor () -> Void)? = nil) -> Task<Void, Never> {
        stopCurrent()
        cancelSystem()
        let job = Job(onEnd: onEnd)
        current = job
        speaking = true
        // The task holds the voice only between awaits, so a screen that goes away mid-fetch is
        // released (its deinit cancels the line) instead of speaking later.
        let gateway = self.gateway
        let task = Task { [weak self] in
            if await gateway.ready() {
                guard self?.current === job else { return }
                let audio = await gateway.speech(text)
                if Task.isCancelled { return }
                if let audio {
                    if let self, self.current === job { self.play(audio, job, fallback: text) }
                    return
                }
                // Anything else (network, server, deadline): fall back to the system voice.
                gateway.invalidate()
            }
            guard let self, self.current === job else { return }
            self.current = nil
            self.systemSay(text, job.onEnd)
        }
        job.task = task
        return task
    }

    func hush() {
        stopCurrent()
        cancelSystem()
        speaking = false
        claim.release()
    }

    /// An audio interruption (a call, an alarm) ends the line like a cancel: no `onEnd`, nothing
    /// resumes after it. Internal so tests can interrupt without posting a system notification.
    func interrupted() {
        guard current != nil || line != nil else { return }
        hush()
    }

    private func routeChanged() {
        if let job = current, let player = job.player, !player.isPlaying { finishAudio(job) }
    }

    private func play(_ audio: Data, _ job: Job, fallback text: String) {
        Native.preparePlayback()
        claim.take()
        // Audio that won't decode: the system voice reads the line instead.
        guard let player = try? AVAudioPlayer(data: audio) else {
            guard current === job else { return }
            current = nil
            return systemSay(text, job.onEnd)
        }
        // Weak, since the job keeps these events alive: a strong capture would leak every line.
        let events = PlayerEvents { [weak self, weak job] in
            if let job { self?.finishAudio(job) }
        }
        player.delegate = events
        job.player = player
        job.playerEvents = events
        if !player.play() { finishAudio(job) }
    }

    private func finishAudio(_ job: Job) {
        guard current === job else { return }
        stopCurrent()
        speaking = false
        // Handed back before onEnd, which may start the next line or the mic and claim it again.
        claim.release()
        job.onEnd?()
    }

    private func stopCurrent() {
        guard let job = current else { return }
        current = nil
        job.task?.cancel()
        job.player?.stop()
    }

    private func systemSay(_ text: String, _ onEnd: (@MainActor () -> Void)?) {
        Native.preparePlayback()
        claim.take()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 1.02
        let line = Line(utterance: utterance, onEnd: onEnd)
        self.line = line
        // The voice can fail to start without saying so. If it hasn't started soon, carry on
        // without it (the line is on screen), so the mic still opens.
        let delay = watchdogDelay
        line.watchdog = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self, self.line === line else { return }
            self.synthesizer.stopSpeaking(at: .immediate)
            self.finish(line)
        }
        synthesizer.speak(utterance)
    }

    private func synthesizerEvent(_ event: SynthesizerEvents.Event, _ id: ObjectIdentifier) {
        guard let line, line.id == id else { return }
        switch event {
        case .start: line.watchdog?.cancel()
        case .finish: finish(line)
        // Cancelled (replay, mute, leaving, an interruption): don't treat it as finished.
        case .cancel:
            line.watchdog?.cancel()
            self.line = nil
            speaking = false
            claim.release()
        }
    }

    private func finish(_ line: Line) {
        guard self.line === line else { return }
        line.watchdog?.cancel()
        self.line = nil
        speaking = false
        claim.release()
        line.onEnd?()
    }

    // The web's `speechSynthesis.cancel()`. The line is dropped first, so its cancel event is ignored
    // and can't mark a newer line as finished.
    private func cancelSystem() {
        line?.watchdog?.cancel()
        line = nil
        synthesizer.stopSpeaking(at: .immediate)
    }
}

// MARK: - Framework glue, kept off the main actor where the frameworks call back on their own threads.

private struct VoiceStatus: Decodable, Sendable {
    let voice: Bool
}

private struct Heard: Sendable {
    let text: String?
    let isFinal: Bool
    let error: String?
}

private enum Native {
    /// nil when both the speech-recognition and microphone permissions are granted, else the web's
    /// error name.
    @concurrent static func permissionProblem(speech needsSpeech: Bool = true) async -> String? {
        guard needsSpeech else {
            return await AVAudioApplication.requestRecordPermission() ? nil : "not-allowed"
        }
        let speech = await withCheckedContinuation { (done: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0) }
        }
        guard speech == .authorized else { return SpeechRecognizer.permissionKey(speech: speech, microphone: false) }
        let microphone = await AVAudioApplication.requestRecordPermission()
        return SpeechRecognizer.permissionKey(speech: speech, microphone: microphone)
    }

    /// Readies the audio session for recording (iOS; the Mac has none). False when it refuses.
    static func activateRecording() -> Bool {
        #if os(iOS)
        do {
            let audio = AVAudioSession.sharedInstance()
            // Hands-free Bluetooth carries a headset's mic; A2DP lets spoken lines play in full
            // quality on a headset that has it.
            try audio.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP])
            try audio.setActive(true)
        } catch {
            return false
        }
        #endif
        return true
    }

    /// Feeds the microphone into the request, and its loudness into `meter`. The tap runs on the
    /// audio thread, so this is outside the main actor: a closure made on it would carry its
    /// isolation check and stop the app on the first buffer.
    nonisolated static func feed(_ input: AVAudioInputNode, format: AVAudioFormat, into request: SFSpeechAudioBufferRecognitionRequest, meter: MicMeter) {
        nonisolated(unsafe) let target = request
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            target.append(buffer)
            guard let samples = buffer.floatChannelData else { return }
            meter.hear(Waveform.rms(UnsafeBufferPointer(start: samples[0], count: Int(buffer.frameLength))))
        }
    }

    /// Calls `handle` on the main actor each time `name` is posted (by `object`, or by anyone when
    /// nil), with the notification's `key` entry from its userInfo when it's a number.
    static func observe(
        _ name: Notification.Name,
        object: AnyObject? = nil,
        key: String? = nil,
        _ handle: @escaping @MainActor @Sendable (UInt?) -> Void
    ) -> any NSObjectProtocol {
        NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { note in
            let value = key.flatMap { (note.userInfo?[$0] as? NSNumber)?.uintValue }
            MainActor.assumeIsolated { handle(value) }
        }
    }

    static func recognize(
        _ recognizer: SFSpeechRecognizer,
        _ request: SFSpeechAudioBufferRecognitionRequest,
        deliver: @escaping @MainActor @Sendable (Heard) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            let heard = Heard(
                text: result?.bestTranscription.formattedString,
                isFinal: result?.isFinal ?? false,
                error: error.map { SpeechRecognizer.errorKey($0) })
            Task { @MainActor in deliver(heard) }
        }
    }

    /// `work`'s result, or nil once `limit` passes (`work` is then cancelled).
    static func deadline<T: Sendable>(_ limit: Duration, _ work: @escaping @Sendable () async -> T?) async -> T? {
        await withTaskGroup(of: T?.self) { group in
            group.addTask { await work() }
            group.addTask {
                try? await Task.sleep(for: limit)
                return nil
            }
            defer { group.cancelAll() }
            return await group.next() ?? nil
        }
    }

    /// Spoken lines play through the speaker even with the ring switch off, without breaking a
    /// recording session the recognizer set up.
    static func preparePlayback() {
        #if os(iOS)
        let audio = AVAudioSession.sharedInstance()
        if audio.category != .playAndRecord { try? audio.setCategory(.playback, mode: .spokenAudio) }
        try? audio.setActive(true)
        #endif
    }
}

/// The mic's latest level, shared by the audio thread's tap (writer) and the waveform (reader).
/// Writes are ignored while not listening, so a buffer that lands after a stop can't leave a level.
/// Internal for tests.
final class MicMeter: Sendable {
    private let state = Mutex<(on: Bool, level: Double?)>((false, nil))

    var level: Double? { state.withLock { $0.level } }

    func listen(_ on: Bool) { state.withLock { $0 = (on, nil) } }

    func hear(_ level: Double) {
        state.withLock { if $0.on { $0.level = level } }
    }
}

/// Who is using the shared audio session. Once nothing in the app listens or speaks it's handed
/// back, so music the student paused for the drill resumes. The hand-back waits a second, so a line
/// that ends and opens the mic keeps the session instead of letting music blip in between.
@MainActor private final class AudioClaim {
    private static var holders = 0
    #if os(iOS)
    private static var handBack: Task<Void, Never>?
    #endif
    private var held = false

    nonisolated init() {}

    func take() {
        guard !held else { return }
        held = true
        Self.holders += 1
        #if os(iOS)
        Self.handBack?.cancel()
        Self.handBack = nil
        #endif
    }

    func release() {
        guard held else { return }
        held = false
        Self.holders -= 1
        #if os(iOS)
        guard Self.holders == 0 else { return }
        Self.handBack?.cancel()
        Self.handBack = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, Self.holders == 0 else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        #endif
    }
}

private final class SynthesizerEvents: NSObject, AVSpeechSynthesizerDelegate {
    enum Event: Sendable { case start, finish, cancel }

    private let handle: @MainActor @Sendable (Event, ObjectIdentifier) -> Void

    init(handle: @escaping @MainActor @Sendable (Event, ObjectIdentifier) -> Void) {
        self.handle = handle
        super.init()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        send(.start, utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        send(.finish, utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        send(.cancel, utterance)
    }

    private func send(_ event: Event, _ utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance), handle = self.handle
        Task { @MainActor in handle(event, id) }
    }
}

private final class PlayerEvents: NSObject, AVAudioPlayerDelegate {
    private let done: @MainActor @Sendable () -> Void

    init(done: @escaping @MainActor @Sendable () -> Void) {
        self.done = done
        super.init()
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { hop() }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) { hop() }

    private func hop() {
        let done = self.done
        Task { @MainActor in done() }
    }
}
