import SwiftUI

// What a live voice session shows (src/components/shared/LiveVoice.tsx). `LiveVoiceStage` is the
// orb for a screen that gives the room to it (a mock interview); `LiveVoiceOrb` sits above the
// composer of a conversation that stays on screen (the Chat, a study session, the Resume Coach),
// as ChatGPT's voice mode, whose turns are the conversation's own messages.

/// The orb with its one status line, centred in the room it has.
struct LiveVoiceStage: View {
    let voice: LiveVoice
    /// Who is talking: the Coach, or the Interviewer in a mock interview.
    var speaker = "Coach"
    /// What the speaker last said, under the status (a mock's question); the live transcript's
    /// latest line replaces it once there is one.
    var line: String?

    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 150

    var body: some View {
        VStack(spacing: 16) {
            Orb(state: voice.status == .connecting ? .thinking : OrbState(voice.orbPhase), level: voice.level, size: side)
                .accessibilityLabel(Self.cue(voice, speaker: speaker))
            if let blocked = voice.blocked {
                Text(blocked).textStyle(.label).foregroundStyle(.weak)
            }
            Text(Self.cue(voice, speaker: speaker))
                .textStyle(.label)
                .foregroundStyle(.muted)
                .opacity(voice.status == .connecting ? 0 : 1)
            if let caption {
                ScrollView {
                    Text(caption).textStyle(.body).foregroundStyle(.ink).frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollEdgeEffectStyle(.soft, for: .bottom)
                .frame(maxHeight: 150)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
        .contentShape(.rect)
        // The sound a device held back plays on the next touch.
        .onTapGesture { if voice.blocked != nil { voice.resumeAudio() } }
        .onChange(of: Self.cue(voice, speaker: speaker)) { _, cue in
            if !cue.isEmpty { AccessibilityNotification.Announcement(cue).post() }
        }
    }

    private var caption: String? {
        let said = voice.transcript.last { $0.role == .assistant }.map { LiveVoiceRules.shown($0.text) }
        let text = said?.isEmpty == false ? said : line
        return text?.isEmpty == false ? text : nil
    }

    /// The status under the orb (LiveVoiceOrb's `cue` on the web).
    static func cue(_ voice: LiveVoice, speaker: String) -> String {
        if voice.muted { return "Microphone muted" }
        return switch voice.status {
        case .connecting: ""
        case .speaking: "\(speaker) speaking"
        case .listening: "Listening…"
        default: "Thinking…"
        }
    }
}

/// The orb above the composer while voice is on (ChatGPT's voice mode: the conversation stays on
/// screen above it). Its state is for VoiceOver too; a sound the device held back plays on a tap.
struct LiveVoiceOrb: View {
    let voice: LiveVoice

    /// ChatGPT's orb is about a quarter of the phone's width; it grows a little with the text size.
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 88

    private var cue: String { LiveVoiceStage.cue(voice, speaker: "Coach") }

    var body: some View {
        VStack(spacing: 8) {
            Orb(
                state: voice.status == .connecting ? .thinking : OrbState(voice.orbPhase),
                level: voice.orbPhase == .listening && !voice.muted ? voice.level : 0,
                size: min(side, 132)
            )
            .accessibilityLabel(cue)
            .accessibilityAddTraits(.updatesFrequently)
            if let blocked = voice.blocked {
                Text(blocked)
                    .textStyle(.label)
                    .foregroundStyle(.weak)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .contentShape(.rect)
        .onTapGesture { if voice.blocked != nil { voice.resumeAudio() } }
        .onChange(of: cue) { _, cue in
            if !cue.isEmpty { AccessibilityNotification.Announcement(cue).post() }
        }
    }
}

extension OrbState {
    /// The orb's state for a voice phase (`missed` is a drill's, never a live session's).
    init(_ phase: VoicePhase) {
        self = switch phase {
        case .speaking: .speaking
        case .listening: .listening
        case .thinking, .missed: .thinking
        }
    }
}
