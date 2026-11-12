import AVFoundation
import Foundation
import Synchronization

// Dictation through the gateway (src/lib/openaiVoice.ts `OpenAIRecognition`): the microphone is
// recorded as AAC in an M4A container, cut into a piece at each pause, each piece that held speech is
// sent to the gateway's `/api/voice/transcribe` (OpenAI's transcription; the key stays on the
// server), and the words are joined in order. `SpeechRecognizer` runs it and falls back to the
// on-device recognizer once a transcription fails in this app session.

enum Dictation {
    static let path = "/api/voice/transcribe"
    /// A pause this long after speech ends a piece.
    static let PAUSE: Double = 0.8
    /// A piece never runs longer (a noisy room never pauses).
    static let PIECE: Double = 60
    /// One recording, as the gateway's two-minute cap; a longer dictation carries on in a new one.
    static let TOTAL: Double = 120
    /// The input level that counts as talking (the Orb's talking level, liveVoice.ts).
    static let TALKING = 0.05
    /// The gateway takes 1,000 bytes to 4 MiB of audio per piece.
    static let MIN_BYTES = 1_000
    static let deadline: Duration = .seconds(30)
    /// The longest a stop waits for the last words (a gateway that never answers).
    static let FINISH: Duration = .seconds(35)

    /// Whether the piece being recorded is over: speech was heard in it, and the talker has paused or
    /// the piece has run its length. A piece with no speech in it keeps going.
    static func shouldCut(now: Double, spoke: Double?, lastVoice: Double, pieceStart: Double) -> Bool {
        spoke != nil && (now - lastVoice > PAUSE || now - pieceStart > PIECE)
    }

    /// The words of `pieces`, in order, one space between.
    static func join(_ pieces: [String]) -> String {
        pieces.joined(separator: " ")
    }

    private struct Reply: Decodable, Sendable {
        let text: String
    }

    /// The words in a recording, or nil when the gateway couldn't transcribe it.
    static func transcribe(_ audio: Data, via client: APIClient = .shared) async -> String? {
        let reply: Reply? = await client.post(path, ["audio": audio.base64EncodedString()], timeout: deadline)
        return reply?.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// The pieces being transcribed: one at a time, in the order they were recorded, so the words join in
/// order however long each takes. A failure ends it for good: the words still pending are dropped.
@MainActor final class DictationQueue {
    private let transcribe: @Sendable (Data) async -> String?
    private var tasks: [Task<Void, Never>] = []
    /// A failure or an abort ended it: nothing more will land.
    private(set) var stopped = false
    /// What each piece said, in order.
    private(set) var words: [String] = []
    /// All the words so far, each time a piece lands.
    var onText: @MainActor (String) -> Void = { _ in }
    /// A piece couldn't be transcribed (called once).
    var onFailure: @MainActor () -> Void = {}

    init(transcribe: @escaping @Sendable (Data) async -> String? = { await Dictation.transcribe($0) }) {
        self.transcribe = transcribe
    }

    /// Queues one piece; one too short to hold words is dropped. A piece that says nothing adds nothing.
    func add(_ audio: Data) {
        guard !stopped, audio.count >= Dictation.MIN_BYTES else { return }
        let previous = tasks.last
        let transcribe = self.transcribe
        tasks.append(Task { [weak self] in
            await previous?.value
            guard let self, !self.stopped, !Task.isCancelled else { return }
            let text = await transcribe(audio)
            guard !self.stopped, !Task.isCancelled else { return }
            guard let text else {
                self.stopped = true
                return self.onFailure()
            }
            guard !text.isEmpty else { return }
            self.words.append(text)
            self.onText(Dictation.join(self.words))
        })
    }

    /// Returns once every queued piece has landed (or failed).
    func drain() async {
        await tasks.last?.value
    }

    /// Drops the pieces still pending; their words never arrive.
    func abort() {
        stopped = true
        for task in tasks { task.cancel() }
    }
}

/// One recording through the gateway: the microphone as pieces, cut at pauses and queued for
/// transcription. Events come back on the main actor.
@MainActor final class GatewayDictation {
    enum StartError: Error { case noMicrophone }

    let queue: DictationQueue
    private(set) var engine: AVAudioEngine?
    private let meter: MicMeter
    private let writer = PieceWriter()
    private let onEnd: @MainActor () -> Void
    private var format: AVAudioFormat?
    private var ticker: Task<Void, Never>?
    private var began = 0.0
    private var recording = false

    /// - Parameters:
    ///   - onText: all the words so far, each time a piece lands.
    ///   - onFailure: a transcription failed; the recording is already closed and no more words come.
    ///   - onEnd: after `stop()`, once the last words have landed.
    init(
        meter: MicMeter,
        transcribe: @escaping @Sendable (Data) async -> String? = { await Dictation.transcribe($0) },
        onText: @escaping @MainActor (String) -> Void,
        onFailure: @escaping @MainActor () -> Void,
        onEnd: @escaping @MainActor () -> Void
    ) {
        self.meter = meter
        self.onEnd = onEnd
        queue = DictationQueue(transcribe: transcribe)
        queue.onText = onText
        queue.onFailure = { [weak self] in
            self?.close()
            self?.writer.discard()
            onFailure()
        }
    }

    isolated deinit { abort() }

    /// Opens the microphone. Throws when there is none to use.
    func start() throws(StartError) {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        // No microphone (or none we may use) reports an empty format; a tap on it would crash.
        guard format.sampleRate > 0, (1...2).contains(format.channelCount), writer.begin(format: format) else {
            throw .noMicrophone
        }
        let meter = self.meter, writer = self.writer
        meter.listen(true)
        input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.tap(meter: meter, writer: writer))
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            meter.listen(false)
            writer.discard()
            throw .noMicrophone
        }
        self.engine = engine
        self.format = format
        began = ProcessInfo.processInfo.systemUptime
        recording = true
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                self?.tick()
            }
        }
    }

    /// The microphone's tap, which runs on the audio thread. Made outside the main actor: a closure
    /// written in `start()` is isolated to it, and the runtime's isolation check then stops the app
    /// on the first buffer (crash of 2026-11-11, `_swift_task_checkIsolatedSwift`).
    private nonisolated static func tap(meter: MicMeter, writer: PieceWriter) -> AVAudioNodeTapBlock {
        { buffer, _ in
            guard let samples = buffer.floatChannelData else { return }
            let level = Waveform.rms(UnsafeBufferPointer(start: samples[0], count: Int(buffer.frameLength)))
            meter.hear(level)
            writer.hear(buffer, level: level)
        }
    }

    /// Closes the microphone now; `onEnd` follows once the last piece's words have landed.
    func stop() {
        guard recording else { return }
        close()
        cutPiece(startNext: false)
        Task { [weak self] in
            await self?.queue.drain()
            guard let self, !self.queue.stopped else { return }
            self.onEnd()
        }
    }

    /// Closes the microphone and drops everything not yet transcribed.
    func abort() {
        close()
        writer.discard()
        queue.abort()
    }

    private func tick() {
        guard recording else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if now - began > Dictation.TOTAL { return stop() }
        let piece = writer.snapshot()
        if Dictation.shouldCut(now: now, spoke: piece.spoke, lastVoice: piece.lastVoice, pieceStart: piece.start) {
            cutPiece(startNext: true)
        }
    }

    /// Ends the piece being recorded and queues it when it held speech.
    private func cutPiece(startNext: Bool) {
        guard let piece = writer.cut(next: startNext ? format : nil) else { return }
        defer { try? FileManager.default.removeItem(at: piece.url) }
        if piece.heard, let audio = try? Data(contentsOf: piece.url) { queue.add(audio) }
    }

    /// Stops the engine and the clock; the piece in hand is still there to cut.
    private func close() {
        guard recording else { return }
        recording = false
        ticker?.cancel()
        ticker = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        meter.listen(false)
    }
}

/// The audio thread's side of a recording: writes the microphone to the piece's file and notes when
/// someone is talking. Everything it holds is behind one lock, since the tap and the clock share it.
private final class PieceWriter: @unchecked Sendable {
    struct Piece {
        let url: URL
        let heard: Bool
    }

    struct Snapshot {
        var spoke: Double?
        var lastVoice = 0.0
        var start = 0.0
    }

    private struct Current {
        var file: AVAudioFile?
        var url: URL
        var heard = false
        var snapshot: Snapshot
    }

    private let state = Mutex<Current?>(nil)

    private static func settings(for format: AVAudioFormat) -> [String: Any] {
        [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
        ]
    }

    private static func make(for format: AVAudioFormat) -> Current? {
        let url = FileManager.default.temporaryDirectory.appending(path: "dictation-\(UUID().uuidString).m4a")
        guard let file = try? AVAudioFile(
            forWriting: url, settings: settings(for: format),
            commonFormat: format.commonFormat, interleaved: format.isInterleaved)
        else { return nil }
        return Current(file: file, url: url, snapshot: Snapshot(start: ProcessInfo.processInfo.systemUptime))
    }

    /// Opens the first piece. False when the file can't be made.
    func begin(format: AVAudioFormat) -> Bool {
        guard let first = Self.make(for: format) else { return false }
        state.withLock { $0 = first }
        return true
    }

    /// The tap: writes `buffer` to the piece and notes the level.
    func hear(_ buffer: AVAudioPCMBuffer, level: Double) {
        let now = ProcessInfo.processInfo.systemUptime
        state.withLock { current in
            guard var piece = current else { return }
            try? piece.file?.write(from: buffer)
            if level > Dictation.TALKING {
                piece.heard = true
                piece.snapshot.spoke = piece.snapshot.spoke ?? now
                piece.snapshot.lastVoice = now
            }
            current = piece
        }
    }

    func snapshot() -> Snapshot {
        state.withLock { $0?.snapshot ?? Snapshot() }
    }

    /// Closes the piece being written (its file is complete once this returns) and, with a `format`,
    /// opens the next. The closed piece is nil when there was none.
    func cut(next format: AVAudioFormat?) -> Piece? {
        let fresh = format.flatMap { Self.make(for: $0) }
        let old = state.withLock { current -> Current? in
            let old = current
            current = fresh
            return old
        }
        guard var old else { return nil }
        // Releasing the file is what finishes it on disk.
        old.file = nil
        return Piece(url: old.url, heard: old.heard)
    }

    /// Drops the piece being written, and its file.
    func discard() {
        guard let piece = cut(next: nil) else { return }
        try? FileManager.default.removeItem(at: piece.url)
    }
}
