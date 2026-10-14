import Testing
@testable import WSPPrep

/// The orb's look (src/components/questions/Orb.tsx + Orb.css). The web file has no test of its
/// own; these pin its labels, each state's breath and brightness, the mic swell, the breathing
/// loop's shape and the clouds' boxes and paths as Orb.css sets them.
struct OrbTests {
    private func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

    @Test func labelsMatchTheWeb() {
        #expect(Orb.label(.speaking) == "Interviewer speaking")
        #expect(Orb.label(.listening) == "Listening")
        #expect(Orb.label(.thinking) == "Thinking")
    }

    @Test func eachStateBreathesAndDimsAsTheWeb() {
        let speaking = Orb.look(.speaking)
        #expect(near(speaking.base, 1) && near(speaking.swell, 0.05) && near(speaking.opacity, 1))
        let listening = Orb.look(.listening)
        #expect(near(listening.base, 0.98) && near(listening.swell, 0.03) && near(listening.opacity, 1))
        let thinking = Orb.look(.thinking)
        #expect(near(thinking.base, 0.98) && near(thinking.swell, 0.03) && near(thinking.opacity, 0.85))
    }

    @Test func micLevelSwellsUpToSevenPercent() {
        #expect(near(Orb.swell(level: 0), 1))
        #expect(near(Orb.swell(level: 0.5), 1.035))
        #expect(near(Orb.swell(level: 1), 1.07))
    }

    @Test func breathRestsFillsHalfwayAndReturns() {
        #expect(near(Orb.breath(at: 0), 0))
        #expect(near(Orb.breath(at: 0.8), 0.5))
        #expect(near(Orb.breath(at: 1.6), 1))
        #expect(near(Orb.breath(at: 3.2), 0))
        #expect(near(Orb.breath(at: 4.8), 1))
        #expect(near(Orb.drift(at: 4.5, period: 9), 1))
        #expect(near(Orb.drift(at: 5, period: 0), 0))
    }

    @Test func cloudsMatchOrbCSS() {
        let clouds = Orb.clouds
        #expect(clouds.map(\.period) == [9, 11, 13])
        // cloud b: right -12% and width 60%; cloud c: bottom -8% and height 30%
        #expect(near(clouds[1].x, 0.52) && near(clouds[1].y, 0.35))
        #expect(near(clouds[2].x, 0.25) && near(clouds[2].y, 0.78))
        #expect(near(clouds[0].x, -0.10) && near(clouds[0].y, 0.50))
        // a and c on orb-drift-a, b on orb-drift-b
        #expect(clouds[0].dx == 0.14 && clouds[0].dy == -0.12 && clouds[0].degrees == 12)
        #expect(clouds[2].dx == 0.14 && clouds[2].dy == -0.12 && clouds[2].degrees == 12)
        #expect(clouds[1].dx == -0.16 && clouds[1].dy == 0.10 && clouds[1].degrees == -10)
    }
}
