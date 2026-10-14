import Testing
@testable import WSPPrep

/// The voice view's status line (src/components/shared/VoiceView.tsx:39-51, 93-99). The web file
/// has no test of its own; these pin its rules: muted outranks an error, an error outranks the
/// phase, an empty error counts as none, and speaking and thinking are for VoiceOver only.
struct VoiceViewTests {
    @Test func cueFollowsThePhase() {
        #expect(VoiceView.cue(phase: .speaking, muted: false, error: nil) == "Interviewer speaking")
        #expect(VoiceView.cue(phase: .listening, muted: false, error: nil) == "Listening…")
        #expect(VoiceView.cue(phase: .thinking, muted: false, error: nil) == "Thinking…")
        #expect(VoiceView.cue(phase: .missed, muted: false, error: nil) == "Didn’t catch that. Turn the mic on to try again.")
    }

    @Test func mutedOutranksErrorAndErrorOutranksPhase() {
        for phase in VoicePhase.allCases {
            #expect(VoiceView.cue(phase: phase, muted: true, error: "Mic failed") == "Microphone muted")
            #expect(VoiceView.cue(phase: phase, muted: false, error: "Mic failed") == "Turn the mic on to try again.")
            #expect(VoiceView.cue(phase: phase, muted: false, error: "") == VoiceView.cue(phase: phase, muted: false, error: nil))
        }
    }

    @Test func speakingAndThinkingCuesAreForVoiceOverOnly() {
        #expect(!VoiceView.cueShows(phase: .speaking, muted: false, error: nil))
        #expect(!VoiceView.cueShows(phase: .thinking, muted: false, error: ""))
        #expect(VoiceView.cueShows(phase: .listening, muted: false, error: nil))
        #expect(VoiceView.cueShows(phase: .missed, muted: false, error: nil))
        #expect(VoiceView.cueShows(phase: .speaking, muted: true, error: nil))
        #expect(VoiceView.cueShows(phase: .thinking, muted: false, error: "Mic failed"))
    }
}
