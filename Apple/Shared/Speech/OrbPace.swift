import Foundation

// The voice orb's states and pace (src/lib/orb.ts); its look is Orb.swift. speaking = the
// interviewer is talking (shimmer and pulse); listening = the student is talking (slow breathing);
// thinking = between turns.

/// Who the orb shows is talking.
enum OrbState: String, Sendable, CaseIterable {
    case speaking, listening, thinking

    /// How fast this state runs the breathing loop and the clouds, against their base speeds (the
    /// web's `RATE`).
    var rate: (orb: Double, clouds: Double) {
        switch self {
        case .speaking: (2.9, 3)
        case .listening: (1, 1)
        case .thinking: (2, 1)
        }
    }
}

/// The web's `paceOrb`: the orb's two loop clocks, the breathing loop's and the clouds'. Changing
/// state changes their speed from where the loops are, rather than restarting them, which eases the
/// orb from one state into the next. Orb.swift keeps one in `@State`, calls `pace(_:at:)` when its
/// state changes, and in a `TimelineView(.animation)` reads `time(at:)`: seconds run at base speed,
/// to divide by each loop's period (breathing 3.2s, clouds 9, 11 and 13s). Under Reduce Motion the
/// orb doesn't animate at all, as on the web, so it never reads the clock.
struct OrbPace: Equatable, Sendable {
    private(set) var state: OrbState
    /// Where each loop was, in base-speed seconds, at `since`.
    private var orb = 0.0
    private var clouds = 0.0
    private var since: Date

    init(_ state: OrbState, at now: Date = .now) {
        self.state = state
        since = now
    }

    /// Carries both loops on from where they are, at `state`'s speed.
    mutating func pace(_ state: OrbState, at now: Date = .now) {
        let here = time(at: now)
        orb = here.orb
        clouds = here.clouds
        since = max(since, now)
        self.state = state
    }

    /// How far each loop has run by `now`, in seconds at base speed. A `now` before the last change
    /// reads as that change, so the loops never run backwards.
    func time(at now: Date) -> (orb: Double, clouds: Double) {
        let elapsed = max(0, now.timeIntervalSince(since))
        let rate = state.rate
        return (orb + elapsed * rate.orb, clouds + elapsed * rate.clouds)
    }
}
