import Foundation
import Speech
import Synchronization
import Testing
@testable import WSPPrep

/// src/lib/speech.test.ts, against a test gateway instead of a stubbed `fetch`. The deadlines are
/// shortened (the web test uses fake timers), and the system-voice watchdog is zero so the fallback
/// line ends at once, as the web test's missing browser voice does.
@MainActor
struct SpeechTests {
    @Test func aFailedAvailabilityLookupIsRetriedOnTheNextLine() async {
        let status = Calls()
        let gateway = SpeechVoice.Gateway(status: { status.hit(); return false }, audio: { _ in nil })
        let voice = SpeechVoice(gateway: gateway, watchdog: .zero)
        await voice.say("First").value
        await voice.say("Second").value
        #expect(status.count == 2)
        voice.hush()
    }

    @Test func aHangingStatusLookupHasADeadlineAndLeavesTheFallbackUsable() async {
        let gateway = SpeechVoice.Gateway(
            status: { await hang(); return false },
            audio: { _ in nil },
            statusDeadline: .milliseconds(50))
        let voice = SpeechVoice(gateway: gateway, watchdog: .zero)
        let ended = Ended()
        voice.say("Synthetic") { ended.count += 1 }
        #expect(await eventually { ended.count == 1 })
        #expect(ended.count == 1)
        #expect(!voice.speaking)
        voice.hush()
    }

    @Test func aPaidSpeechTimeoutFallsBackAndInvalidatesTheCachedAvailability() async {
        let status = Calls()
        let gateway = SpeechVoice.Gateway(
            status: { status.hit(); return true },
            audio: { _ in await hang(); return nil },
            audioDeadline: .milliseconds(50))
        let voice = SpeechVoice(gateway: gateway, watchdog: .zero)
        let ended = Ended()
        voice.say("Synthetic") { ended.count += 1 }
        #expect(await eventually { ended.count == 1 })
        #expect(!voice.speaking)
        await voice.say("Next line").value
        #expect(status.count == 2)
        voice.hush()
    }

    /// The recognizer's errors map to the web's error names and copy.
    @Test func recognizerErrorsUseTheWebCopy() {
        #expect(SpeechRecognizer.errorKey(NSError(domain: "kAFAssistantErrorDomain", code: 1110)) == "no-speech")
        #expect(SpeechRecognizer.errorKey(NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)) == "network")
        #expect(SpeechRecognizer.errorKey(NSError(domain: "kLSRErrorDomain", code: 301)) == "aborted")
        #expect(SpeechRecognizer.errorKey(NSError(domain: "kLSRErrorDomain", code: 201)) == "service-not-allowed")
        #expect(SpeechRecognizer.message(for: "no-speech") == "Didn’t catch anything. Try again, a little closer to the mic.")
        #expect(SpeechRecognizer.message(for: SpeechRecognizer.errorKey(NSError(domain: "x", code: 1))) == "Something went wrong with the mic.")
    }

    /// Permission turned off for the app is the web's blocked mic, whose copy points to Settings; a
    /// policy that forbids recognition is the unavailable service.
    @Test func permissionAnswersUseTheWebNames() {
        #expect(SpeechRecognizer.permissionKey(speech: .authorized, microphone: true) == nil)
        #expect(SpeechRecognizer.permissionKey(speech: .authorized, microphone: false) == "not-allowed")
        #expect(SpeechRecognizer.permissionKey(speech: .denied, microphone: true) == "not-allowed")
        #expect(SpeechRecognizer.permissionKey(speech: .restricted, microphone: true) == "service-not-allowed")
        #expect(SpeechRecognizer.message(for: "not-allowed") == "Microphone access is blocked. Allow it in Settings, or switch to typing.")
    }

    /// A call or alarm mid-line ends it like a hush: the mic must not open while the call holds the
    /// audio, so `onEnd` never runs, not even once the stopped system voice reports in.
    @Test func anInterruptionEndsTheLineWithoutCallingOnEnd() async {
        let gateway = SpeechVoice.Gateway(status: { false }, audio: { _ in nil })
        let voice = SpeechVoice(gateway: gateway, watchdog: .seconds(60))
        let ended = Ended()
        let line = voice.say("A line the call cuts off") { ended.count += 1 }
        await line.value
        #expect(voice.speaking)
        voice.interrupted()
        #expect(!voice.speaking)
        try? await Task.sleep(for: .milliseconds(300))
        #expect(ended.count == 0)
        voice.hush()
    }

    /// A buffer that lands while not listening (before a start, after a stop) leaves no level, so
    /// the waveform falls back to the recognizer's words; while listening the latest one is read.
    @Test func theMicLevelOnlyHoldsWhileListening() {
        let meter = MicMeter()
        meter.hear(0.5)
        #expect(meter.level == nil)
        meter.listen(true)
        meter.hear(0.5)
        #expect(meter.level == 0.5)
        meter.listen(false)
        #expect(meter.level == nil)
        meter.hear(0.7)
        #expect(meter.level == nil)
        #expect(SpeechRecognizer().level() == nil)
    }
}

private final class Calls: Sendable {
    private let calls = Mutex(0)
    func hit() { calls.withLock { $0 += 1 } }
    var count: Int { calls.withLock { $0 } }
}

@MainActor private final class Ended {
    var count = 0
}

/// A request that never answers, until it's cancelled (the web test's fetch that only rejects on abort).
private func hang() async {
    try? await Task.sleep(for: .seconds(3600))
}

@MainActor private func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<500 where !condition() {
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}

/// Spoken lines through the gateway (live_voice.py `speak`): the text the gateway takes, its error
/// codes, and the system voice on any failure.
@MainActor
struct SpokenLineTests {
    @Test func theGatewayGetsOneLineOfAtMost2000Characters() async {
        #expect(SpeechVoice.spokenText("  Walk me\n\n through\t a   DCF.  ") == "Walk me through a DCF.")
        #expect(SpeechVoice.spokenText(String(repeating: "word ", count: 1_000)).count == 2_000)
        #expect(SpeechVoice.spokenText(String(repeating: "😀", count: 2_500)).unicodeScalars.count == 2_000)
        #expect(SpeechVoice.spokenText(" \n ") == "")

        let heard = HeardText()
        let gateway = SpeechVoice.Gateway(status: { true }, audio: { text in heard.add(text); return Data([1]) })
        _ = await gateway.speech("  a \n b  ")
        #expect(await gateway.speech("  \n ") == nil)
        #expect(heard.all == ["a b"])
    }

    @Test func theGatewaysVoiceErrorCodesAreRead() {
        func body(_ code: String) -> Data { Data(#"{"error":{"code":"\#(code)","message":"x"},"requestId":"r"}"#.utf8) }
        for failure in SpeechVoice.Failure.allCases {
            #expect(SpeechVoice.Failure.code(in: body(failure.rawValue)) == failure)
        }
        #expect(SpeechVoice.Failure.code(in: body("VOICE_QUOTA")) == .quota)
        #expect(SpeechVoice.Failure.code(in: body("SOMETHING_ELSE")) == nil)
        #expect(SpeechVoice.Failure.code(in: Data("not json".utf8)) == nil)
    }

    @Test func audioThatWontPlayFallsBackToTheSystemVoice() async {
        let gateway = SpeechVoice.Gateway(status: { true }, audio: { _ in Data("not audio".utf8) })
        let voice = SpeechVoice(gateway: gateway, watchdog: .zero)
        var ended = 0
        voice.say("Synthetic") { ended += 1 }
        for _ in 0..<500 where ended == 0 { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(ended == 1)
        voice.hush()
    }

    @Test func oneFailedTranscriptionSendsTheRestOfTheSessionOnDevice() async {
        defer { SpeechRecognizer.gatewayFailed = false }
        #expect(await SpeechRecognizer.viaGateway(ready: { true }))
        #expect(await !SpeechRecognizer.viaGateway(ready: { false }))
        SpeechRecognizer.gatewayFailed = true
        #expect(await !SpeechRecognizer.viaGateway(ready: { Issue.record("asked the gateway after a failure"); return true }))
    }

    @Test func dictationErrorsUseTheWebCopy() {
        #expect(SpeechRecognizer.message(for: "transcription") == "Couldn’t turn that recording into words. Try again, or switch to typing.")
        #expect(SpeechRecognizer.message(for: "audio-capture") == "No microphone found. Connect one, or switch to typing.")
        #expect(SpeechRecognizer.message(for: "service-not-allowed") == "Dictation isn’t available here. Switch to typing to answer instead.")
        #expect(SpeechRecognizer.message(for: "network") == "Dictation needs a connection. Switch to typing, or try again.")
    }
}

private final class HeardText: Sendable {
    private let texts = Mutex<[String]>([])
    func add(_ text: String) { texts.withLock { $0.append(text) } }
    var all: [String] { texts.withLock { $0 } }
}
