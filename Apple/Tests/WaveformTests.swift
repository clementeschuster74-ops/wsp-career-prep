import Testing
@testable import WSPPrep

/// src/lib/waveform.ts has no web test; these pin its pacing and geometry (the values its `draw`
/// computes for the same inputs) so the native bar moves and sizes as the web's does.
struct WaveformTests {
    private func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

    @Test func aMomentIsSixtyMillisecondsAndKeepsItsPeak() {
        var tape = Waveform.Tape(now: 0)
        tape.hear(0.5, at: 30)
        #expect(tape.levels.isEmpty)
        #expect(tape.peak == 0.5)
        tape.hear(0.2, at: 60)
        #expect(tape.levels == [0.5])
        #expect(tape.peak == 0.2)
        #expect(tape.last == 60)
    }

    @Test func aLateFrameFillsTheMomentsItMissedWithWhatItHearsNow() {
        var tape = Waveform.Tape(now: 0)
        tape.hear(0.4, at: 190)
        #expect(tape.levels == [0.4, 0.4, 0.4])
        #expect(tape.last == 180)
    }

    @Test func fromTheFirstFrameTheWholeBarIsFaintDots() {
        var tape = Waveform.Tape(now: 0)
        let marks = tape.marks(width: 60, height: 44, at: 0, glide: true)
        #expect(marks.count == 10)
        #expect(marks.allSatisfy { $0.half == 0 && !$0.said })
        #expect(marks.first?.x == 57)
        #expect(marks.first.map { near($0.opacity, 0.45) } == true)
        #expect(marks.last?.x == 3)
        #expect(marks.last.map { near($0.opacity, 0.45 * 3 / 16) } == true)
    }

    @Test func aLoudMomentIsAtMostThreeQuartersOfTheBar() throws {
        var tape = Waveform.Tape(now: 0)
        tape.hear(1, at: 60)
        let marks = tape.marks(width: 60, height: 40, at: 60, glide: true)
        let loud = try #require(marks.first)
        #expect(loud.said)
        #expect(near(loud.half, 40 * 0.38))
        #expect(near(loud.opacity, 0.9))
        #expect(marks[1].half == 0 && !marks[1].said)
    }

    @Test func quietIsADotAndSpeechIsAtLeastTwoPointsTall() {
        var quiet = Waveform.Tape(now: 0)
        quiet.hear(0.1, at: 60)
        let dot = quiet.marks(width: 60, height: 44, at: 60, glide: true)[0]
        #expect(dot.half == 0 && dot.said)
        var soft = Waveform.Tape(now: 0)
        soft.hear(0.12, at: 60)
        #expect(soft.marks(width: 60, height: 20, at: 60, glide: true)[0].half == 2)
    }

    @Test func itGlidesBetweenMomentsAndStepsUnderReduceMotion() {
        var tape = Waveform.Tape(now: 0)
        tape.hear(0, at: 60)
        #expect(tape.marks(width: 60, height: 44, at: 90, glide: true).first?.x == 54)
        #expect(tape.marks(width: 60, height: 44, at: 90, glide: false).first?.x == 57)
        // Far enough into a moment, the one still being heard shows at the right edge.
        tape.hear(0.5, at: 105)
        let entering = tape.marks(width: 60, height: 44, at: 105, glide: true)[0]
        #expect(near(entering.x, 58.5))
        #expect(entering.said && entering.half > 0)
    }

    @Test func momentsThatSlideOffTheLeftAreDropped() {
        var tape = Waveform.Tape(now: 0)
        tape.hear(0.3, at: 2000)
        #expect(tape.levels.count == 33)
        _ = tape.marks(width: 60, height: 44, at: 2000, glide: true)
        #expect(tape.levels.count == 11)
    }

    @Test func theLevelIsTheMicsOrTheRecognizersWords() {
        #expect(Waveform.level(rms: 0.25, sinceHeard: 0, random: 0.9) == 0.5)
        #expect(near(Waveform.level(rms: nil, sinceHeard: 100, random: 0.5), 0.55))
        #expect(Waveform.level(rms: nil, sinceHeard: 350, random: 0.5) == 0)
        #expect(Waveform.level(rms: nil, sinceHeard: .infinity, random: 0.5) == 0)
    }

    @Test func rmsMatchesLiveVoice() {
        #expect(near(Waveform.rms([Float(0.1), -0.1]), Double(Float(0.1)) * 4))
        #expect(Waveform.rms([Float(1), 1]) == 1)
        #expect(Waveform.rms([Float]()) == 0)
    }
}
