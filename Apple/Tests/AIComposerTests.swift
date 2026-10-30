import SwiftUI
import Testing
@testable import WSPPrep

/// src/components/shared/AIComposer.test.tsx, ported. The composer's rules are pinned through its
/// static functions (the web asserts them through the DOM); the voice loop (`useConversationVoice`)
/// is driven with a fake recognizer and voice, as the web mocks lib/speech.
@MainActor struct AIComposerTests {
    // MARK: Fakes (the web's vi.hoisted speech and voice)

    @MainActor final class FakeSpeech: ConversationSpeech {
        var listening = false
        var transcript = ""
        var error: String? = nil
        var starts: [String] = []
        var stops = 0
        func start(from: String) { starts.append(from) }
        /// As the real recognizer does, stopping closes the mic at once.
        func stop() {
            stops += 1
            listening = false
        }
        nonisolated func level() -> Double? { nil }
    }

    @MainActor final class FakeVoice: ConversationSpeaker {
        var speaking = false
        var said: [(text: String, onEnd: (@MainActor () -> Void)?)] = []
        var hushes = 0
        func say(_ text: String, onEnd: (@MainActor () -> Void)?) -> Task<Void, Never> {
            said.append((text, onEnd))
            return Task {}
        }
        func hush() { hushes += 1 }
    }

    @MainActor final class Draft {
        var value: String
        init(_ value: String) { self.value = value }
        var binding: Binding<String> { Binding(get: { self.value }, set: { self.value = $0 }) }
    }

    /// The web's VoiceHarness: a draft of "Typed draft" and the reply "Coach reply".
    private func harness() -> (ConversationVoice, FakeSpeech, FakeVoice, Draft) {
        let speech = FakeSpeech(), voice = FakeVoice(), draft = Draft("Typed draft")
        let audio = ConversationVoice(speech: speech, voice: voice)
        audio.draft = draft.binding
        audio.replyChanged("Coach reply")
        return (audio, speech, voice, draft)
    }

    // MARK: Composer

    @Test func keepsVoiceAndSendSeparateAndReturnSends() {
        let composer = AIComposer(
            value: "Keep my draft", onChange: { _ in }, onSend: {}, label: "Message",
            onDictate: {}, onVoice: {},
            actions: [
                ComposerAction(icon: "book", label: "Choose lesson", detail: "From this topic", action: {}),
                ComposerAction(icon: "square", label: "End drill", action: {}),
            ])
        #expect(composer.placeholder == "Ask Coach")
        #expect(AIComposer.placeholder(composer.placeholder, voiceActive: false, dictating: false) == "Ask Coach")
        #expect(AIComposer.controls(dictating: false, voiceActive: false) == .idle)
        #expect(AIComposer.ready(disabled: false, busy: false, sendEmpty: false, value: "Keep my draft"))
        // Dictation and voice are there: no notice when both work.
        #expect(AIComposer.dictationNotice(speechSupported: true) == "")
        #expect(AIComposer.voiceNotice(voiceReady: true) == "")
    }

    @Test func unsupportedVoiceReportsCapabilityWhileKeepingTheTextPath() {
        #expect(AIComposer.voiceNotice(voiceReady: false) == "Voice isn't available right now. You can keep typing.")
        #expect(AIComposer.status(error: nil, notice: AIComposer.voiceNotice(voiceReady: false), recording: false)
            .hasPrefix("Voice isn't available right now"))
        #expect(AIComposer.dictationNotice(speechSupported: false) == "Dictation is unavailable on this device. You can keep typing.")
        #expect(AIComposer.ready(disabled: false, busy: false, sendEmpty: false, value: "Draft stays"))
    }

    @Test func voiceOnKeepsThePillAndTypingStillSends() {
        // Mute and End take the place of dictate, voice and send, even while the mic is open.
        #expect(AIComposer.controls(dictating: false, voiceActive: true) == .voice)
        #expect(AIComposer.controls(dictating: true, voiceActive: true) == .voice)
        #expect(AIComposer.status(error: nil, notice: "", recording: false) == "")
        #expect(AIComposer.ready(disabled: false, busy: false, sendEmpty: false, value: "Typed while talking"))
    }

    @Test func eachModeCanNameWhatTheComposerIsFor() {
        let composer = AIComposer(
            value: "", onChange: { _ in }, onSend: {}, label: "Your response",
            placeholder: "Answer in your own words", onDictate: {}, onVoice: {}, actions: [])
        #expect(composer.label == "Your response")
        #expect(composer.placeholder == "Answer in your own words")
        #expect(!AIComposer.ready(disabled: false, busy: false, sendEmpty: false, value: ""))
        #expect(!AIComposer.ready(disabled: false, busy: false, sendEmpty: false, value: "  \n"))
        // An attachment can go without words, but never while busy or disabled.
        #expect(AIComposer.ready(disabled: false, busy: false, sendEmpty: true, value: ""))
        #expect(!AIComposer.ready(disabled: false, busy: true, sendEmpty: true, value: "Words"))
        #expect(!AIComposer.ready(disabled: true, busy: false, sendEmpty: false, value: "Words"))
        #expect(composer.actions.isEmpty)
    }

    @Test func dictatingItIsARecorder() {
        #expect(AIComposer.controls(dictating: true, voiceActive: false) == .recorder)
        #expect(AIComposer.status(error: nil, notice: "", recording: true) == "Listening")
        // "Listening" is for VoiceOver only; an error or notice shows.
        #expect(AIComposer.quietStatus(error: nil, notice: "", recording: true))
        #expect(AIComposer.status(error: "Mic failed", notice: "", recording: true) == "Mic failed")
        #expect(!AIComposer.quietStatus(error: "Mic failed", notice: "", recording: true))
        #expect(!AIComposer.quietStatus(error: "", notice: "Nope", recording: true))
        #expect(AIComposer.quietStatus(error: "", notice: "", recording: true))
        // Send sends what was heard; with nothing heard yet it just stops.
        #expect(AIComposer.recorderSend(value: "Draft and more") == .send)
        #expect(AIComposer.recorderSend(value: "") == .stop)
        #expect(AIComposer.recorderSend(value: " ") == .stop)
    }

    @Test func attachQuestionRow() {
        let row = ComposerAction.attachQuestion {}
        #expect(row.label == "Attach question")
        #expect(row.detail == "Choose from Questions")
        #expect(ComposerAction.addFiles {}.label == "Add files")
    }

    @Test func typingDotsFadeInTurn() {
        #expect(abs(Typing.opacity(dot: 0, at: 0) - 0.3) < 1e-9)
        #expect(abs(Typing.opacity(dot: 0, at: 0.6) - 1) < 1e-9)
        #expect(abs(Typing.opacity(dot: 1, at: 0.8) - 1) < 1e-9)
        #expect(abs(Typing.opacity(dot: 2, at: 1.0) - 1) < 1e-9)
    }

    // MARK: Voice loop

    @Test func voiceIsOptInMuteTurnsOffOnlyTheMicAndLatePlaybackIsBlocked() throws {
        let (audio, speech, voice, draft) = harness()
        #expect(speech.starts.isEmpty)
        #expect(voice.said.isEmpty)
        audio.onVoice()
        #expect(audio.voiceActive)
        let afterPlayback = try #require(voice.said.first?.onEnd)
        #expect(voice.said.first?.text == "Coach reply")
        audio.onMuteVoice()
        #expect(audio.voiceMicOff)
        #expect(voice.hushes == 0)
        afterPlayback()
        #expect(speech.starts.isEmpty)
        audio.onMuteVoice()
        #expect(speech.starts == ["Typed draft"])
        speech.listening = true
        speech.transcript = "Typed draft plus dictated words"
        audio.remember()
        audio.onEndVoice()
        let starts = speech.starts.count
        afterPlayback()
        #expect(speech.starts.count == starts)
        #expect(draft.value == "Typed draft plus dictated words")
        #expect(!audio.voiceActive)
        audio.onVoice()
        let afterRestart = try #require(voice.said.last?.onEnd)
        afterPlayback()
        #expect(speech.starts.count == starts)
        audio.deactivate()
        afterRestart()
        #expect(speech.starts.count == starts)
        #expect(voice.hushes > 0)
    }

    @Test func withVoiceOnAPauseSendsAndTypingTakesOverFromTheMic() throws {
        let (audio, speech, voice, draft) = harness()
        audio.onVoice()
        let afterPlayback = try #require(voice.said.first?.onEnd)
        afterPlayback()
        #expect(speech.starts == ["Typed draft"])
        speech.listening = true
        speech.transcript = "Spoken answer"
        audio.remember()
        let shown = speech.listening ? speech.transcript : draft.value
        #expect(shown == "Spoken answer")
        #expect(AIComposer.placeholder("Ask Coach", voiceActive: audio.voiceActive, dictating: speech.listening) == "Listening… pause to send")
        // A pause of PAUSE_TO_SEND sends the spoken words.
        #expect(AIComposer.PAUSE_TO_SEND == .milliseconds(3500))
        #expect(AIComposer.sendsOnPause(voiceActive: audio.voiceActive, voiceMicOff: audio.voiceMicOff, dictating: speech.listening, value: shown))
        let stops = speech.stops
        audio.onChange("Spoken answer, typed")
        #expect(speech.stops > stops)
        #expect(draft.value == "Spoken answer, typed")
        // Typing closed the mic: the toggle says so, and pressing it opens the mic again.
        #expect(audio.voiceMicOff)
        #expect(!AIComposer.sendsOnPause(voiceActive: true, voiceMicOff: audio.voiceMicOff, dictating: speech.listening, value: draft.value))
        #expect(AIComposer.placeholder("Ask Coach", voiceActive: audio.voiceActive, dictating: speech.listening) == "Type")
        speech.starts.removeAll()
        audio.onMuteVoice()
        #expect(speech.starts == ["Spoken answer, typed"])
        #expect(AIComposer.ready(disabled: false, busy: false, sendEmpty: false, value: draft.value))
    }

    @Test func plainDictationNeverSendsAndBeforeSendClearsTheMic() {
        let (audio, speech, voice, _) = harness()
        // Voice off: dictation fills the field but a pause never sends it.
        #expect(!AIComposer.sendsOnPause(voiceActive: false, voiceMicOff: false, dictating: true, value: "Words"))
        audio.onDictate()
        #expect(speech.starts == ["Typed draft"])
        #expect(voice.hushes == 1)
        speech.listening = true
        speech.transcript = "Typed draft and more"
        audio.beforeSend()
        #expect(!speech.listening)
        #expect(speech.transcript == "")
        #expect(voice.hushes == 2)
    }

    /// Composer v2's end slot (`.surface`): Talk while there is nothing to send and no reply to
    /// stop, then Send, then Stop; the `.filled` pill keeps Talk beside Send.
    @Test func theSurfaceComposersEndSlotIsTalkSendOrStop() {
        #expect(AIComposer.talksInSendSlot(style: .surface, voice: true, stopping: false, ready: false))
        #expect(!AIComposer.talksInSendSlot(style: .surface, voice: true, stopping: false, ready: true))
        #expect(!AIComposer.talksInSendSlot(style: .surface, voice: true, stopping: true, ready: false))
        #expect(!AIComposer.talksInSendSlot(style: .surface, voice: false, stopping: false, ready: false))
        #expect(!AIComposer.talksInSendSlot(style: .filled, voice: true, stopping: false, ready: false))
    }

    /// The field grows to min(192 px, 25% of the visible height), as the web's max-height: 24 px
    /// lines inside its 10 px padding, at least one.
    @Test func fieldCapFollowsTheVisibleHeight() {
        #expect(AIComposer.maxLines(viewport: 812, line: 24) == 7)
        #expect(AIComposer.maxLines(viewport: 0, line: 24) == 7)
        #expect(AIComposer.maxLines(viewport: 375, line: 24) == 3)
        #expect(AIComposer.maxLines(viewport: 812, line: 48) == 3)
        #expect(AIComposer.maxLines(viewport: 60, line: 24) == 1)
    }
}
