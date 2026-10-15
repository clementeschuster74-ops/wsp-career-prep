import SwiftUI

// iPhone (the web at 375 px): nothing moved. The orb, its caption and the status line keep the
// web's order above the composer; the orb's size follows the room the screen leaves (64-180 pt).

/// Voice-mode steps (src/components/shared/VoiceView.tsx): the interviewer talking, the student
/// talking, between turns, or nothing heard.
enum VoicePhase: String, Sendable, CaseIterable {
    case speaking, listening, thinking, missed
}

/// Voice mode above the composer, quiet as a call (X-43, X-44): the orb shows who is talking, the
/// interviewer's line sits under it as a muted caption (for a quiet speaker, a noisy room, or
/// reading along), and one short line covers only what the orb can't (listening, muted, nothing
/// heard, a mic error). VoiceOver hears every change of that line. Mute and End live in the
/// composer below. The orb sits at the bottom of the room it has, just above the caption: on the
/// drill it follows the screen height (64–180 pt); in a fixed-height stage (`fit`, the mock
/// interview) it takes exactly the room left.
struct VoiceView: View {
    private let autoFocus: Bool
    private let fit: Bool
    private let line: String?
    private let phase: VoicePhase
    private let level: Double
    /// Ends the answer from the orb; without it the orb is just a picture.
    private let onDone: (() -> Void)?
    private let muted: Bool
    private let error: String?

    @AccessibilityFocusState private var orbSpoken: Bool
    @FocusState private var orbFocused: Bool
    /// The orb's square: the room its slot has.
    @State private var side: CGFloat = 0
    @State private var captionHeight: CGFloat = 0
    @State private var ends = 0
    /// About 4.5 lines of the caption (web: max-h 4.5lh), growing with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var captionMax = TextStyle.body.size * 6.6
    /// About 64ch of the caption (web: max-w-[64ch]), growing with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var captionWidth = TextStyle.body.size * 35

    init(
        autoFocus: Bool = false,
        fit: Bool = false,
        line: String? = nil,
        phase: VoicePhase,
        level: Double,
        onDone: (() -> Void)? = nil,
        muted: Bool,
        error: String? = nil
    ) {
        self.autoFocus = autoFocus
        self.fit = fit
        self.line = line
        self.phase = phase
        self.level = level
        self.onDone = onDone
        self.muted = muted
        self.error = error
    }

    // MARK: Pure rules (pinned by VoiceViewTests)

    /// The one status line. The mic toggle below is the one way to reopen the mic.
    nonisolated static func cue(phase: VoicePhase, muted: Bool, error: String?) -> String {
        let retry = "Turn the mic on to try again."
        if muted { return "Microphone muted" }
        if let error, !error.isEmpty { return retry }
        return switch phase {
        case .speaking: "Interviewer speaking"
        case .listening: "Listening…"
        case .thinking: "Thinking…"
        case .missed: "Didn’t catch that. \(retry)"
        }
    }

    /// Whether the status line shows on screen; otherwise it is for VoiceOver only, since the orb
    /// already shows speaking and thinking.
    nonisolated static func cueShows(phase: VoicePhase, muted: Bool, error: String?) -> Bool {
        muted || !(error ?? "").isEmpty || phase == .listening || phase == .missed
    }

    // MARK: State

    private var shownError: String? { error.flatMap { $0.isEmpty ? nil : $0 } }
    private var hearing: Bool { phase == .listening && !muted }
    private var canEnd: Bool { hearing && onDone != nil }
    private var cue: String { Self.cue(phase: phase, muted: muted, error: error) }
    private var cueShows: Bool { Self.cueShows(phase: phase, muted: muted, error: error) }

    var body: some View {
        VStack(spacing: 0) {
            slot
                .onGeometryChange(for: CGFloat.self) { proxy in
                    min(proxy.size.width, proxy.size.height)
                } action: { side = $0 }
                .overlay(alignment: .bottom) { orb }
            if let line, !line.isEmpty {
                caption(line)
            }
            status
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .task {
            guard autoFocus else { return }
            orbSpoken = true
            orbFocused = true
        }
        .onChange(of: Spoken(error: shownError, cue: cue)) { old, new in
            let announcement: String
            if let error = new.error, error != old.error {
                announcement = "\(error) \(new.cue)"
            } else if new.cue != old.cue {
                announcement = new.cue
            } else {
                return
            }
            AccessibilityNotification.Announcement(announcement).post()
        }
    }

    /// The orb's room. The drill sizes it to the screen (web: clamp(64px, 22dvh, 180px)) and the
    /// page scrolls when even that doesn't fit; the mock's fixed stage gives it whatever is left,
    /// never under a 44 pt target.
    @ViewBuilder private var slot: some View {
        if fit {
            Color.clear.frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
        } else {
            Color.clear
                .frame(maxWidth: .infinity)
                .containerRelativeFrame(.vertical) { length, _ in min(180, max(64, length * 0.22)) }
        }
    }

    /// The same control in every phase, so focus stays put: it ends the answer while the student
    /// is heard, and is only a picture of the interviewer otherwise.
    private var orb: some View {
        Button {
            guard canEnd, let onDone else { return }
            ends += 1
            onDone()
        } label: {
            Orb(
                state: phase == .speaking ? .speaking : phase == .listening ? .listening : .thinking,
                level: hearing ? level : 0,
                size: max(44, min(180, side))
            )
        }
        .buttonStyle(OrbButtonStyle(active: canEnd))
        .accessibilityLabel(canEnd ? "I’m done answering" : "Interviewer")
        .accessibilityValue(cueShows ? "" : cue)
        .accessibilityRemoveTraits(canEnd ? [] : .isButton)
        .accessibilityAddTraits(canEnd ? [] : .isImage)
        .accessibilityFocused($orbSpoken)
        .focused($orbFocused)
        #if os(iOS)
        .contentShape(.hoverEffect, Circle())
        .hoverEffect(.highlight, isEnabled: canEnd)
        #endif
        #if os(macOS)
        .focusEffectDisabled()
        .overlay {
            // DESIGN.md's ring, as ButtonStyles: 2 pt Progress Green, 3 pt outside, never animated.
            if orbFocused { Circle().strokeBorder(.focus, lineWidth: 2).padding(-5) }
        }
        #endif
        .sensoryFeedback(.impact(weight: .light), trigger: ends)
    }

    /// The interviewer's line: muted, centered, at most 64ch wide, scrolling past about 4.5 lines
    /// (focusable then, so the keyboard can scroll it).
    private func caption(_ line: String) -> some View {
        let scrolls = captionHeight > captionMax
        return ScrollView {
            Text(line)
                .textStyle(.body)
                .lineSpacing(4)
                .foregroundStyle(.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { proxy in proxy.size.height } action: { captionHeight = $0 }
        }
        .id(line)
        .scrollBounceBehavior(.basedOnSize)
        // A caption that fits never takes the drag from the page around it.
        .scrollDisabled(!scrolls)
        .frame(maxWidth: captionWidth)
        .frame(height: min(captionHeight, captionMax))
        .focusable(scrolls)
        .padding(.top, 12)
        .layoutPriority(1)
    }

    /// The error (in red, above) and the cue. The cue keeps its line while it is for VoiceOver
    /// only, so nothing jumps as it shows; each new cue fades in over the last.
    private var status: some View {
        VStack(spacing: 2) {
            if let shownError {
                Text(shownError).foregroundStyle(.levelHard)
            }
            Text(cue)
                .foregroundStyle(Color(phase == .missed && !muted ? Token.inkStrong : Token.muted))
                .id(cue)
                .transition(.asymmetric(insertion: .opacity, removal: .identity))
                .opacity(cueShows ? 1 : 0)
                .accessibilityHidden(!cueShows)
        }
        .textStyle(.label)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
        .motion(Motion.reveal, value: cue)
        .padding(.top, 4)
        .layoutPriority(1)
    }

    private struct Spoken: Equatable {
        var error: String?
        var cue: String
    }
}

/// The orb's press look: a slight dim only while it can end the answer.
private struct OrbButtonStyle: ButtonStyle {
    let active: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Circle())
            .opacity(active && configuration.isPressed ? 0.85 : 1)
    }
}

#Preview("Listening") {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    VoiceView(line: catalog.question(number: "ACC-3")?.q, phase: .listening, level: 0.6, onDone: {}, muted: false)
        .background(.page)
}

#Preview("Mic error, mock stage") {
    VoiceView(fit: true, phase: .listening, level: 0, muted: false, error: SpeechRecognizer.message(for: "not-allowed"))
        .frame(height: 240)
        .background(.page)
}
