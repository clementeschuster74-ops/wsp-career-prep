import Foundation
import Testing
@testable import WSPPrep

/// Dictation through the gateway (src/lib/openaiVoice.ts `OpenAIRecognition`): when a piece is cut,
/// what the transcription request looks like, and how the words of several pieces join. The
/// microphone itself isn't exercised.
@MainActor
struct DictationTests {
    private static let piece = Data(repeating: 7, count: Dictation.MIN_BYTES)

    /// A transcriber that answers by the first byte of the piece, each after its own delay.
    private static func transcriber(_ answers: [UInt8: (words: String?, delay: Int)]) -> @Sendable (Data) async -> String? {
        { audio in
            guard let answer = answers[audio[0]] else { return nil }
            try? await Task.sleep(for: .milliseconds(answer.delay))
            return answer.words
        }
    }

    private static func audio(_ tag: UInt8) -> Data {
        var data = piece
        data[0] = tag
        return data
    }

    @Test func aPieceEndsAtAPauseAfterSpeechOrAtSixtySeconds() {
        // Nothing said yet: the piece keeps going, however long the silence.
        #expect(!Dictation.shouldCut(now: 100, spoke: nil, lastVoice: 0, pieceStart: 0))
        // Speech, then not yet 800 ms of quiet.
        #expect(!Dictation.shouldCut(now: 10.7, spoke: 10, lastVoice: 10.0, pieceStart: 9))
        #expect(Dictation.shouldCut(now: 10.9, spoke: 10, lastVoice: 10.0, pieceStart: 9))
        // Talking without a pause is cut at 60 s.
        #expect(!Dictation.shouldCut(now: 59, spoke: 1, lastVoice: 58.99, pieceStart: 0))
        #expect(Dictation.shouldCut(now: 61, spoke: 1, lastVoice: 60.99, pieceStart: 0))
    }

    @Test func wordsJoinInTheOrderThePiecesWereRecordedWhateverTheirSpeed() async {
        let seen = Words()
        let queue = DictationQueue(transcribe: Self.transcriber([1: ("first", 80), 2: ("second", 0), 3: ("third", 20)]))
        queue.onText = { seen.all.append($0) }
        queue.add(Self.audio(1))
        queue.add(Self.audio(2))
        queue.add(Self.audio(3))
        await queue.drain()
        #expect(seen.all == ["first", "first second", "first second third"])
        #expect(queue.words == ["first", "second", "third"])
        #expect(Dictation.join(queue.words) == "first second third")
    }

    @Test func aPieceThatSaysNothingOrIsTooShortAddsNothing() async {
        let queue = DictationQueue(transcribe: Self.transcriber([1: ("", 0), 2: ("kept", 0)]))
        queue.add(Self.audio(1))
        queue.add(Data(repeating: 2, count: Dictation.MIN_BYTES - 1))
        queue.add(Self.audio(2))
        await queue.drain()
        #expect(queue.words == ["kept"])
    }

    @Test func aFailureEndsTheQueueOnceAndDropsTheLaterPieces() async {
        let failures = Words()
        let queue = DictationQueue(transcribe: Self.transcriber([1: ("ok", 0), 3: ("never", 0)]))
        queue.onFailure = { failures.all.append("failed") }
        queue.add(Self.audio(1))
        queue.add(Self.audio(2))
        queue.add(Self.audio(3))
        await queue.drain()
        #expect(queue.words == ["ok"])
        #expect(failures.all == ["failed"])
        #expect(queue.stopped)
        queue.add(Self.audio(1))
        await queue.drain()
        #expect(queue.words == ["ok"])
    }

    @Test func abortDropsTheWordsStillOnTheirWay() async {
        let seen = Words()
        let queue = DictationQueue(transcribe: Self.transcriber([1: ("late", 200)]))
        queue.onText = { seen.all.append($0) }
        queue.add(Self.audio(1))
        queue.abort()
        await queue.drain()
        try? await Task.sleep(for: .milliseconds(300))
        #expect(seen.all.isEmpty && queue.words.isEmpty)
    }

    @Test func theRequestIsOneBase64PieceToTheTranscribeRoute() async throws {
        let recorder = Recorder()
        let client = APIClient(base: { URL(string: "http://127.0.0.1:18996")! }, ownerKey: { _ in nil }, transport: { request, _ in
            await recorder.add(request)
            return (Data(#"{"text":"  walk me through a DCF \n"}"#.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }, login: { _ in nil })
        let audio = Data([0, 0, 0, 0x20, 0x66, 0x74, 0x79, 0x70]) + Self.piece
        let text = await Dictation.transcribe(audio, via: client)
        #expect(text == "walk me through a DCF")

        let request = try #require(await recorder.requests.first)
        #expect(request.url?.path() == "/api/voice/transcribe")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "Origin") == nil)
        #expect(request.timeoutInterval == 30)
        let sent = try #require(request.httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: sent) as? [String: String])
        #expect(Set(body.keys) == ["audio"])
        #expect(Data(base64Encoded: try #require(body["audio"])) == audio)
        // An M4A piece, as the gateway sniffs it: `ftyp` at bytes 4 to 8.
        #expect(Array(audio[4..<8]) == Array("ftyp".utf8))
    }

    @Test func aFailedTranscriptionRequestIsNilNotEmptyText() async {
        for status in [400, 401, 429, 503] {
            let client = APIClient(base: { URL(string: "http://127.0.0.1:18996")! }, ownerKey: { _ in nil }, transport: { request, _ in
                (Data(#"{"error":{"code":"VOICE_QUOTA"}}"#.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
            }, login: { _ in nil })
            #expect(await Dictation.transcribe(Self.piece, via: client) == nil, "\(status)")
        }
    }

    actor Recorder {
        var requests: [URLRequest] = []
        func add(_ request: URLRequest) { requests.append(request) }
    }

    @MainActor final class Words {
        var all: [String] = []
    }
}
