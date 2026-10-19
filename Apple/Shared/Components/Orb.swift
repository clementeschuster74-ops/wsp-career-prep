import SwiftUI

// iPhone (the web at 375 px): nothing moved; its size comes from VoiceView, which follows the
// screen's height as the web's phone layout does.

/// The voice-mode "interviewer" (src/components/questions/Orb.tsx + Orb.css): a blue sphere lit
/// from the top, with soft white clouds drifting through it and one slow breathing loop (X-65).
/// `level` (0–1) swells it while the student's words are arriving. The state sets how far it
/// breathes (eased over the state change) and `OrbPace` sets how fast, so switching state never
/// restarts the loops. Under Reduce Motion it stands still, as on the web.
///
/// It reads as one element to VoiceOver ("Interviewer speaking", "Listening", "Thinking"); a caller
/// that wraps it in a button (VoiceView) or hides it (the AI Coach composer) overrides that.
struct Orb: View {
    let state: OrbState
    var level: Double = 0
    /// Points; VoiceView sizes it to the room it has.
    var size: CGFloat = 180

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pace: OrbPace

    init(state: OrbState, level: Double = 0, size: CGFloat = 180) {
        self.state = state
        self.level = level
        self.size = size
        _pace = State(initialValue: OrbPace(state))
    }

    var body: some View {
        let side = max(0, size)
        TimelineView(.animation(paused: reduceMotion)) { context in
            let time = reduceMotion ? (orb: 0.0, clouds: 0.0) : pace.time(at: context.date)
            sphere(side: side, time: time)
        }
        // Scoped, so only the swell eases (web: 300ms transform transition), never the loops.
        .animation(Motion.resolved(Motion.morph, reduceMotion: reduceMotion)) { content in
            content.scaleEffect(CGFloat(Self.swell(level: level)))
        }
        .onChange(of: state) { _, new in pace.pace(new) }
        .accessibilityElement()
        // No image trait here: inside VoiceView's button it would leak into the button's traits
        // (in HTML a button's children are presentational); VoiceView adds it when the orb is
        // only a picture.
        .accessibilityLabel(Text(Self.label(state)))
    }

    /// The sphere and its clouds at one moment of the loops (base-speed seconds).
    private func sphere(side: CGFloat, time: (orb: Double, clouds: Double)) -> some View {
        let look = Self.look(state)
        return ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        stops: OrbArt.sphere,
                        center: OrbArt.light,
                        startRadius: 0,
                        endRadius: side * OrbArt.reach
                    )
                    .shadow(.inner(color: OrbArt.glow, radius: 20, x: 0, y: -18))
                )
            ForEach(Self.clouds.indices, id: \.self) { index in
                cloud(Self.clouds[index], side: side, drift: Self.drift(at: time.clouds, period: Self.clouds[index].period))
            }
        }
        .frame(width: side, height: side)
        .clipShape(Circle())
        // One layer, as CSS opacity makes one: thinking's 0.85 dims the finished orb, not the sphere
        // and each cloud on their own (which would let the clouds over-brighten through it).
        .compositingGroup()
        // Only a state change moves these (web: 300ms transitions on --orb-base, --orb-swell and
        // opacity); the breath's own position comes from the clock every frame.
        .animation(Motion.resolved(Motion.morph, reduceMotion: reduceMotion)) { content in
            content
                .modifier(Breath(base: look.base, swell: look.swell, t: Self.breath(at: time.orb)))
                .opacity(look.opacity)
        }
    }

    private func cloud(_ cloud: Cloud, side: CGFloat, drift: Double) -> some View {
        let width = CGFloat(cloud.width) * side
        let height = CGFloat(cloud.height) * side
        return Rectangle()
            .fill(
                EllipticalGradient(
                    colors: [OrbArt.cloud.opacity(0.9), OrbArt.cloud.opacity(0)],
                    center: .center,
                    startRadiusFraction: 0,
                    endRadiusFraction: 0.5
                )
            )
            .frame(width: width, height: height)
            .blur(radius: 6)
            .rotationEffect(.degrees(cloud.degrees * drift))
            .offset(x: CGFloat(cloud.dx * drift) * width, y: CGFloat(cloud.dy * drift) * height)
            .position(x: CGFloat(cloud.x + cloud.width / 2) * side, y: CGFloat(cloud.y + cloud.height / 2) * side)
    }

    // MARK: Pure rules (pinned by OrbTests)

    /// What VoiceOver hears when the orb stands alone (the web's `aria-label`).
    nonisolated static func label(_ state: OrbState) -> String {
        switch state {
        case .speaking: "Interviewer speaking"
        case .listening: "Listening"
        case .thinking: "Thinking"
        }
    }

    /// How far each state breathes and how bright it is: scale runs from `base` to `base + swell`
    /// (the web's `--orb-base`, `--orb-swell`); thinking dims to 0.85.
    nonisolated static func look(_ state: OrbState) -> (base: Double, swell: Double, opacity: Double) {
        switch state {
        case .speaking: (1, 0.05, 1)
        case .listening: (0.98, 0.03, 1)
        case .thinking: (0.98, 0.03, 0.85)
        }
    }

    /// The mic level's swell (web: `scale(1 + level * 0.07)`).
    nonisolated static func swell(level: Double) -> Double { 1 + level * 0.07 }

    /// The breathing loop's position, 0 (rest) to 1 (full) and back every 3.2 s at base speed. A
    /// cosine wave stands in for the web's two ease-in-out halves; it starts and ends at rest.
    nonisolated static func breath(at seconds: Double) -> Double {
        drift(at: seconds, period: 3.2)
    }

    /// A there-and-back loop of `period` seconds: 0 at the start, 1 halfway, 0 again at the end.
    /// The third cloud runs the first's path in reverse on the web; the path is symmetric, so it
    /// reads the same forward.
    nonisolated static func drift(at seconds: Double, period: Double) -> Double {
        guard period > 0 else { return 0 }
        return (1 - cos(2 * .pi * seconds / period)) / 2
    }

    /// One cloud: its box as fractions of the orb (top-left corner, web `left`/`top`, with `right`
    /// and `bottom` turned into them), its loop's period, and where it is halfway through that loop
    /// (offset as fractions of its own box, as CSS translate percentages are, and a turn in degrees).
    struct Cloud: Equatable, Sendable {
        let x: Double
        let y: Double
        let width: Double
        let height: Double
        let period: Double
        let dx: Double
        let dy: Double
        let degrees: Double
    }

    /// The web's `.orb-cloud-a`, `-b` and `-c`, on the `orb-drift-a` / `orb-drift-b` paths.
    nonisolated static let clouds: [Cloud] = [
        Cloud(x: -0.10, y: 0.50, width: 0.75, height: 0.45, period: 9, dx: 0.14, dy: -0.12, degrees: 12),
        Cloud(x: 1 - 0.60 + 0.12, y: 0.35, width: 0.60, height: 0.55, period: 11, dx: -0.16, dy: 0.10, degrees: -10),
        Cloud(x: 0.25, y: 1 - 0.30 + 0.08, width: 0.55, height: 0.30, period: 13, dx: 0.14, dy: -0.12, degrees: 12),
    ]
}

/// The breath's scale. `base` and `swell` ease to a new state's values while `t` keeps following
/// the loop every frame, so a state change never jumps or restarts the breath.
private struct Breath: ViewModifier, Animatable {
    var base: Double
    var swell: Double
    let t: Double

    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(base, swell) }
        set {
            base = newValue.first
            swell = newValue.second
        }
    }

    func body(content: Content) -> some View {
        content.scaleEffect(CGFloat(base + t * swell))
    }
}

/// Orb.css's artwork colors: `--orb-1`…`--orb-4` of src/index.css, the brand cyan deep where it is
/// lit to pale at the rim, deeper in dark mode.
@MainActor private enum OrbArt {
    static let sphere: [Gradient.Stop] = [
        .init(color: Color(light: 0x06709e, dark: 0x0a89c4), location: 0),
        .init(color: Color(light: 0x0a89c4, dark: 0x2fa6df), location: 0.38),
        .init(color: Color(light: 0x5cc0ee, dark: 0x86d3f7), location: 0.70),
        .init(color: Color(light: 0xe3f1f8, dark: 0xcfeefc), location: 1),
    ]
    /// The light sits at 50% 18%.
    static let light = UnitPoint(x: 0.5, y: 0.18)
    /// The gradient's radius over the orb's side: CSS `circle` reaches the farthest corner.
    static let reach: CGFloat = (0.5 * 0.5 + 0.82 * 0.82).squareRoot()
    /// The inset white glow at the bottom (web: `inset 0 -18px 40px rgb(255 255 255 / 0.35)`).
    static let glow = rgb(0xffffff).opacity(0.35)
    static let cloud = rgb(0xffffff)

    private static func rgb(_ hex: UInt32) -> Color {
        Color(.sRGB, red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255, blue: Double(hex & 0xff) / 255)
    }
}

#Preview("States") {
    HStack(spacing: 24) {
        ForEach(OrbState.allCases, id: \.self) { state in
            VStack(spacing: 8) {
                Orb(state: state, size: 96)
                Text(Orb.label(state))
                    .textStyle(.label)
                    .foregroundStyle(.muted)
            }
        }
    }
    .padding(24)
    .background(.page)
}

#Preview("Small, swelling") {
    Orb(state: .listening, level: 0.8, size: 44)
        .padding(24)
        .background(.page)
}
