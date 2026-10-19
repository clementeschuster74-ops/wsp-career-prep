import SwiftUI

// What a live voice session shows (src/components/shared/LiveVoice.tsx and the Coach start
// screen's transcript). `LiveVoiceStage` is the orb for a screen that gives the room to it (the
// Coach start screen); `LiveVoiceOrb` is the small one in the composer's slot for a conversation
// that stays on screen (the open Chat, a study session); `LiveTranscript` is what was said.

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

/// The small orb for the composer's voice slot. Its state is for VoiceOver too.
struct LiveVoiceOrb: View {
    let voice: LiveVoice

    var body: some View {
        Orb(
            state: voice.status == .connecting ? .thinking : OrbState(voice.orbPhase),
            level: voice.orbPhase == .listening && !voice.muted ? voice.level : 0,
            size: 30
        )
        .accessibilityLabel(LiveVoiceStage.cue(voice, speaker: "Coach"))
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// What was said so far, the student's lines in their bubble and the coach's plain, newest at the
/// bottom (the web's `.coach-voice-transcript`).
struct LiveTranscript: View {
    let turns: [LiveTurn]
    /// It is as tall as what was said, up to this; then it scrolls, its top edge fading.
    var maxHeight: CGFloat = 200

    @State private var contentHeight: CGFloat = 0

    private var shown: [(id: Int, turn: LiveTurn, text: String)] {
        turns.enumerated().compactMap { index, turn in
            let text = LiveVoiceRules.shown(turn.text)
            return text.isEmpty ? nil : (index, turn, text)
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(shown, id: \.id) { line in
                        row(line.turn, line.text).id(line.id)
                    }
                }
                .padding(.vertical, 4)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .frame(height: min(contentHeight, maxHeight))
            .onChange(of: turns.last?.text) {
                if let last = shown.last?.id { proxy.scrollTo(last, anchor: .bottom) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Voice transcript")
    }

    @ViewBuilder private func row(_ turn: LiveTurn, _ text: String) -> some View {
        if turn.role == .user {
            Text(text)
                .textStyle(.body)
                .foregroundStyle(.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.row, in: .rect(cornerRadius: 18))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityLabel("You: \(text)")
        } else {
            Text(text)
                .textStyle(.body)
                .foregroundStyle(.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("Coach: \(text)")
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
