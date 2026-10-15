import Foundation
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
