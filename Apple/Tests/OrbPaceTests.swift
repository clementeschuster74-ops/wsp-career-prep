import Foundation
import Testing
@testable import WSPPrep

/// The orb's pace (src/lib/orb.ts). The web file has no test of its own; these pin its rates and
/// its rule that a change of state changes speed from where the loops are, never restarting them.
struct OrbPaceTests {
    private func at(_ seconds: Double) -> Date { Date(timeIntervalSinceReferenceDate: seconds) }
    /// Whether a reading (or a rate) is `orb` and `clouds`, to floating-point noise.
    private func reads(_ t: (orb: Double, clouds: Double), _ orb: Double, _ clouds: Double) -> Bool {
        abs(t.orb - orb) < 1e-9 && abs(t.clouds - clouds) < 1e-9
    }

    @Test func ratesMatchTheWeb() {
        #expect(OrbState.allCases.map(\.rawValue) == ["speaking", "listening", "thinking"])
        #expect(reads(OrbState.speaking.rate, 2.9, 3))
        #expect(reads(OrbState.listening.rate, 1, 1))
        #expect(reads(OrbState.thinking.rate, 2, 1))
    }

    @Test func loopsRunAtTheStatesSpeed() {
        let pace = OrbPace(.speaking, at: at(100))
        #expect(reads(pace.time(at: at(100)), 0, 0))
        #expect(reads(pace.time(at: at(102)), 5.8, 6))
    }

    @Test func changingStateCarriesOnFromWhereTheLoopsAre() {
        var pace = OrbPace(.speaking, at: at(0))
        pace.pace(.listening, at: at(2))
        #expect(pace.state == .listening)
        #expect(reads(pace.time(at: at(2)), 5.8, 6))
        #expect(reads(pace.time(at: at(3)), 6.8, 7))
        pace.pace(.thinking, at: at(3))
        #expect(reads(pace.time(at: at(4)), 8.8, 8))
    }

    @Test func theLoopsNeverRunBackwards() {
        var pace = OrbPace(.thinking, at: at(10))
        #expect(reads(pace.time(at: at(5)), 0, 0))
        pace.pace(.speaking, at: at(5))
        #expect(reads(pace.time(at: at(10)), 0, 0))
        #expect(reads(pace.time(at: at(11)), 2.9, 3))
    }
}
