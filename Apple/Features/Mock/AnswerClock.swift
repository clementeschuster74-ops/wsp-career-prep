import SwiftUI

// The answer clock (src/components/mock/InterviewRunner.tsx:80-92, :466-493): how long this answer
// has taken against how long it should, "0:42 / 2:00": grey, amber past three quarters of the
// limit, red past it, where the interviewer cuts in.
//
// Look (the 2026-10-29 redesign, Figma 62): the web puts "0:42 / 2:00" in the breadcrumb row; here it is a
// thin meter above the answer box, a 4 pt Tab track that Prep Cyan fills as the answer's time
// runs out, in the amber past three quarters of the limit and the red past it, where the
// interviewer cuts in. No digits are drawn; VoiceOver reads "Time on this answer", the time and
// the limit in words, and the clock is marked as updating often so it isn't announced each
// second.

/// The clock's pure rules (pinned by AnswerClockTests).
enum AnswerClock {
    enum Tone: Equatable, Sendable { case muted, warning, over }

    /// Red past the limit, amber past three quarters of it (`elapsed > limit * 0.75`), else grey.
    static func tone(elapsed: Int, limit: Int) -> Tone {
        elapsed > limit ? .over : Double(elapsed) > Double(limit) * 0.75 ? .warning : .muted
    }

    /// "m:ss".
    static func clock(_ seconds: Int) -> String {
        "\(seconds / 60):" + String(format: "%02d", seconds % 60)
    }

    /// Whole seconds from `since` to `now` (both in milliseconds), never below nothing.
    static func elapsed(since: Double, now: Double) -> Int {
        max(0, Int(((now - since) / 1000).rounded()))
    }

    /// When the clock starts counting: when the question was asked, or when the student came back
    /// to the screen, whichever is later; time spent elsewhere isn't time spent answering.
    static func askedAt(current: Double?, since: Double) -> Double {
        max(current ?? since, since)
    }

    /// "Aim for about 90 seconds" / "…2 minutes" (the web's tooltip), as the VoiceOver hint.
    static func aim(_ limit: Int) -> String {
        "Aim for about " + (limit % 60 != 0 ? "\(limit) seconds" : limit / 60 == 1 ? "1 minute" : "\(limit / 60) minutes")
    }

    /// Milliseconds since 1970, as Progress stores times.
    static var nowMs: Double { Date().timeIntervalSince1970 * 1000 }
}

/// The ticking meter. Re-reads the time once a second; with the screen hidden nothing ticks.
struct AnswerClockView: View {
    /// When it started counting (milliseconds, see `AnswerClock.askedAt`).
    let since: Double
    /// Seconds an answer should take (`Mock.answerSeconds`).
    let limit: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = AnswerClock.elapsed(since: since, now: context.date.timeIntervalSince1970 * 1000)
            let share = min(1, Double(elapsed) / Double(max(limit, 1)))
            Capsule()
                .fill(Color.tab)
                .frame(height: 4)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule()
                            .fill(color(AnswerClock.tone(elapsed: elapsed, limit: limit)))
                            .frame(width: geo.size.width * share)
                            .animation(reduceMotion ? nil : .linear(duration: 1), value: share)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Time on this answer")
                .accessibilityValue("\(spoken(elapsed)) of \(spoken(limit))")
                .accessibilityHint(AnswerClock.aim(limit))
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    /// The web's `text-level-medium` and `text-level-hard` are the difficulty dots' colors, about 2:1
    /// on the light page; the meter takes the same hues at text contrast (Shaky's amber, Weak's
    /// red), and the web's own in dark mode.
    private func color(_ tone: AnswerClock.Tone) -> Color {
        switch tone {
        case .muted: .brand
        case .warning: .shaky
        case .over: .weak
        }
    }

    private func spoken(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
    }
}
