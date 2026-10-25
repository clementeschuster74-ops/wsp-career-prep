import SwiftUI

// The recorder's waveform (src/lib/waveform.ts), as in ChatGPT, drawn every frame. From the first
// frame the whole bar is faint dots: the moments not recorded yet. Each moment the mic hears then
// enters at the right edge and slides left at a steady pace (100pt a second), in strong contrast to
// the faint dots and staying so: a dot where it was quiet, a rounded bar as tall as it was loud
// where someone spoke. Without the mic's level it follows the recognizer instead: bars while words
// are coming in. Under Reduce Motion it steps instead of gliding. The dots still to come are Muted,
// faintly; the recorded marks Ink, so both themes come from the tokens.

/// The waveform's pacing and geometry, kept apart from drawing so it can be pinned by tests.
enum Waveform {
    static let SLOT = 6.0 // pt from one mark to the next
    static let MOMENT = 60.0 // ms each mark stands for: 100pt a second
    static let LINE = 2.5 // a mark's width; a dot is a mark with no height
    static let QUIET = 0.12 // below this level a moment is a dot
    static let REST = 0.45 // the opacity of the dots still to come (Muted)
    static let SAID = 0.9 // and of the recorded marks (Ink)
    static let EDGE = 16.0 // pt over which marks fade out at the left edge, so none is cut off

    /// The web's `rms` (src/lib/liveVoice.ts): a buffer's loudness, 0 to 1. `SpeechRecognizer`'s mic
    /// tap computes it on the audio thread; its `level()` returns the latest.
    static func rms<Samples: Collection>(_ samples: Samples) -> Double where Samples.Element == Float {
        guard !samples.isEmpty else { return 0 }
        var sum = 0.0
        for sample in samples { sum += Double(sample) * Double(sample) }
        return min(1, (sum / Double(samples.count)).squareRoot() * 4)
    }

    /// The level a frame hears: the mic's (`rms`, nil when there is none), else bars for 350ms after
    /// the recognizer last brought words (`sinceHeard` ms ago), else quiet. `random` is 0 to 1.
    static func level(rms: Double?, sinceHeard: Double, random: Double) -> Double {
        if let rms { return rms.squareRoot() }
        return sinceHeard < 350 ? 0.3 + 0.5 * random : 0
    }

    /// One mark: a rounded bar `half` above and below the middle, or a dot when `half` is 0.
    struct Mark: Equatable, Sendable {
        var x: Double
        var half: Double
        /// Recorded (Ink), or still to come (Muted).
        var said: Bool
        var opacity: Double
    }

    /// The moments heard so far, a level for each, and the one still being heard.
    struct Tape: Sendable {
        private(set) var levels: [Double] = []
        private(set) var peak = 0.0
        private(set) var last: Double

        init(now: Double) { last = now }

        /// Takes this frame's level. A late frame fills the moments it missed with what it hears now,
        /// not silence.
        mutating func hear(_ level: Double, at now: Double) {
            peak = max(peak, level)
            while now - last >= Waveform.MOMENT {
                levels.append(peak)
                peak = level
                last += Waveform.MOMENT
            }
        }

        /// The marks across a bar `width` by `height`, right to left: the moment still being heard
        /// sliding in at the right edge, then the earlier ones, then the dots still to come. Drops the
        /// moments that have slid off the left.
        mutating func marks(width w: Double, height h: Double, at now: Double, glide: Bool) -> [Mark] {
            let shift = glide ? (now - last) / Waveform.MOMENT * Waveform.SLOT : 0
            let count = max(0, Int((w / Waveform.SLOT).rounded(.up))) + 1
            if levels.count > count { levels.removeFirst(levels.count - count) }
            let mid = h / 2
            // The loudest bar is about three quarters of the bar, as in ChatGPT, its rounded ends well
            // inside it.
            let tallest = min(h * 0.38, mid - Waveform.LINE / 2 - 1)
            var marks: [Mark] = []
            for i in -1..<count {
                let x = w - Waveform.SLOT / 2 - Double(i) * Waveform.SLOT - shift
                if x < Waveform.LINE / 2 { break }
                if x > w - Waveform.LINE / 2 { continue }
                let said = i < levels.count
                let v = i < 0 ? peak : said ? levels[levels.count - 1 - i] : 0
                let half = v < Waveform.QUIET ? 0 : min(tallest, max(2, v * tallest))
                let fade = min(1, x / Waveform.EDGE)
                marks.append(Mark(x: x, half: half, said: said, opacity: (said ? Waveform.SAID : Waveform.REST) * fade))
            }
            return marks
        }
    }
}

/// The recorder's waveform (X-28), shown while dictating in place of the field. `heard` is the
/// recognizer's words so far: while they keep changing it shows bars, standing in for the mic's
/// level. `level` reads the mic's `Waveform.rms` each frame, nil when there is none: pass
/// `{ speech.level() }` from the composer's `SpeechRecognizer`. It is hidden from VoiceOver; the
/// composer says "Listening".
struct WaveformView: View {
    var heard: String
    var level: @MainActor () -> Double? = { nil }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reel = Reel()

    /// Explicit, because the private `reel` would make the memberwise init file-private.
    init(heard: String, level: @escaping @MainActor () -> Double? = { nil }) {
        self.heard = heard
        self.level = level
    }

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { timeline in
                let marks = reel.frame(
                    at: Self.ms(timeline.date), size: geo.size, rms: level(), glide: !reduceMotion)
                Canvas { context, size in
                    let mid = size.height / 2
                    let round = StrokeStyle(lineWidth: Waveform.LINE, lineCap: .round)
                    for mark in marks {
                        context.opacity = mark.opacity
                        let shading = GraphicsContext.Shading.color(mark.said ? Color.ink : Color.muted)
                        if mark.half != 0 {
                            var bar = Path()
                            bar.move(to: CGPoint(x: mark.x, y: mid - mark.half))
                            bar.addLine(to: CGPoint(x: mark.x, y: mid + mark.half))
                            context.stroke(bar, with: shading, style: round)
                        } else {
                            let r = Waveform.LINE / 2
                            context.fill(Path(ellipseIn: CGRect(x: mark.x - r, y: mid - r, width: Waveform.LINE, height: Waveform.LINE)), with: shading)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
        .accessibilityHidden(true)
        // When the last words came, as the composer's `useWaveform` keeps it.
        .onChange(of: heard, initial: true) { _, words in
            if !words.isEmpty { reel.heardAt = Self.ms(Date.now) }
        }
    }

    private static func ms(_ date: Date) -> Double { date.timeIntervalSinceReferenceDate * 1000 }

    /// The tape between frames. Not observed: the timeline redraws every frame on its own.
    @MainActor private final class Reel {
        var heardAt = -Double.infinity
        private var tape: Waveform.Tape?

        func frame(at now: Double, size: CGSize, rms: Double?, glide: Bool) -> [Waveform.Mark] {
            var tape = self.tape ?? Waveform.Tape(now: now)
            tape.hear(Waveform.level(rms: rms, sinceHeard: now - heardAt, random: .random(in: 0..<1)), at: now)
            let marks = tape.marks(width: size.width, height: size.height, at: now, glide: glide)
            self.tape = tape
            return marks
        }
    }
}

#Preview {
    WaveformView(heard: "")
        .padding()
        .background(.page)
}
