import AVFoundation
import Foundation
import Observation
import Speech

// Speech in and out (src/lib/speech.ts). `SpeechRecognizer` is the web's `useSpeech`: live
// speech-to-text with the system recognizer (on-device when the device supports it).
// `SpeechVoice` is `useVoice`: the drill's "interviewer" reading a line aloud, with the ElevenLabs
// voice when the gateway has it set up (server/voice.ts), otherwise the system voice.

/// Live speech-to-text (X-29). A screen owns one (`@State private var speech = SpeechRecognizer()`)
/// and reads `listening`, `transcript` and `error`.
@MainActor @Observable final class SpeechRecognizer {
    /// Whether this device has an English recognizer at all (the web's `speechSupported`).
    nonisolated static let speechSupported = SFSpeechRecognizer(locale: Locale(identifier: "en-US")) != nil

    /// The web's error copy, by the web's error names. "Allow it in your browser" reads "in Settings"
    /// here, since there's no browser.
    private nonisolated static let ERRORS: [String: String] = [
        "not-allowed": "Microphone access is blocked. Allow it in Settings, or switch to typing.",
        "service-not-allowed": "Speech recognition isn’t available here. Switch to typing to answer instead.",
        "no-speech": "Didn’t catch anything. Try again, a little closer to the mic.",
        "network": "Speech recognition needs a connection. Switch to typing, or try again.",
    ]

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

    private(set) var listening = false
    /// What was heard, including the `from` text a start continues. Setting it is the web's
    /// `setTranscript`.
    var transcript = ""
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

    private struct Live {
        let recognizer: SFSpeechRecognizer
        let engine: AVAudioEngine
        let request: SFSpeechAudioBufferRecognitionRequest
        let task: SFSpeechRecognitionTask
    }

    isolated deinit {
        wanted = false
        detach()
    }

    /// Starts listening, continuing `from` (text already in the answer box).
    func start(from: String = "") {
        guard Self.speechSupported else { return }
        detach()
        error = nil
        wanted = true
        kept = from.isEmpty ? "" : "\(Self.trim(from)) "
        transcript = from
        listening = true
        session += 1
        let ticket = session
        Task { [weak self] in
            let problem = await Native.permissionProblem()
            guard let self, self.session == ticket, self.wanted else { return }
            if let problem { self.fail(problem) } else { self.begin() }
        }
    }

    /// Ends listening now; whatever was heard so far stays in `transcript`.
    func stop() {
        wanted = false
        session += 1
        detach()
        listening = false
    }

    private func begin() {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")), recognizer.isAvailable else {
            return fail("service-not-allowed")
        }
        #if os(iOS)
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP])
            try audio.setActive(true)
        } catch {
            return fail("audio-capture")
        }
        #endif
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
        Native.feed(input, format: format, into: request)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            return fail("audio-capture")
        }
        session += 1
        let id = session
        let task = Native.recognize(recognizer, request) { [weak self] heard in self?.heard(heard, in: id) }
        live = Live(recognizer: recognizer, engine: engine, request: request, task: task)
    }

    private func heard(_ heard: Heard, in id: Int) {
        guard id == session, live != nil else { return }
        if let text = heard.text { transcript = kept + Self.trim(text) }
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
            kept = transcript.isEmpty ? "" : "\(Self.trim(transcript)) "
            begin()
            return
        }
        listening = false
    }

    private func detach() {
        guard let live else { return }
        self.live = nil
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

    /// Whether the ElevenLabs voice is ready, and the calls that use it. Successful availability is
    /// shared; transient failures are retried on the next spoken line.
    @MainActor final class Gateway {
        static let shared = Gateway(
            status: {
                let reply: VoiceStatus? = await APIClient.shared.get("/api/voice/status", timeout: .seconds(5))
                return reply?.voice == true
            },
            audio: { text in
                await APIClient.shared.postData("/api/voice", ["text": text], timeout: .seconds(25))
            })

        private let status: @Sendable () async -> Bool
        private let audio: @Sendable (String) async -> Data?
        private let statusDeadline: Duration
        private let audioDeadline: Duration
        private var check: Task<Bool, Never>?

        init(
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

        /// The web's `elevenLabs()`: a hanging lookup counts as not ready after its deadline.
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

        /// MP3 audio for `text`, or nil on any failure or after its deadline.
        func speech(_ text: String) async -> Data? {
            let audio = self.audio
            return await Native.deadline(audioDeadline) { () async -> Data? in await audio(text) }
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
    }

    isolated deinit {
        stopCurrent()
        cancelSystem()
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
                    if let self, self.current === job { self.play(audio, job) }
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
    }

    private func play(_ audio: Data, _ job: Job) {
        Native.preparePlayback()
        // Audio that won't decode or play: the line is on screen; carry on so the mic still opens.
        guard let player = try? AVAudioPlayer(data: audio) else { return finishAudio(job) }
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
        }
    }

    private func finish(_ line: Line) {
        guard self.line === line else { return }
        line.watchdog?.cancel()
        self.line = nil
        speaking = false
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
    @concurrent static func permissionProblem() async -> String? {
        let speech = await withCheckedContinuation { (done: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0) }
        }
        guard speech == .authorized else { return "service-not-allowed" }
        return await AVAudioApplication.requestRecordPermission() ? nil : "not-allowed"
    }

    /// Feeds the microphone into the request. The tap runs on the audio thread.
    static func feed(_ input: AVAudioInputNode, format: AVAudioFormat, into request: SFSpeechAudioBufferRecognitionRequest) {
        nonisolated(unsafe) let target = request
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in target.append(buffer) }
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
