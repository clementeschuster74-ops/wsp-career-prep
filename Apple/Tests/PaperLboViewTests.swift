import Foundation
import Testing
@testable import WSPPrep

/// PaperLbo.tsx has no web test; these pin the view's pure parts against what the web shows: its
/// number formats (`toLocaleString('en-US', …)`, which rounds half away from zero and groups
/// thousands), the practice timer's pause and resume arithmetic, and the replace question.
struct PaperLboViewTests {
    @Test func numberFormatsMatchTheWeb() {
        let f = PaperLboFormat.self
        #expect(f.fixed(2.5, 0) == "3")
        #expect(f.fixed(0.125, 2) == "0.13")
        #expect(f.fixed(-0.125, 2) == "-0.13")
        #expect(f.fixed(1234.5, 1) == "1,234.5")
        #expect(f.money(1000) == "$1,000m")
        #expect(f.money(420) == "$420m")
        #expect(f.money(161.051) == "$161.05m")
        #expect(f.multiple(10) == "10.0×")
        #expect(f.moic(2.1) == "2.10×")
        #expect(f.pct(15) == "15%")
        #expect(f.feePct(2.5) == "2.5%")
        #expect(f.feePct(2) == "2%")
        #expect(f.upTo(2.1, 4) == "2.1")
        #expect(f.upTo(1.61051, 4) == "1.6105")
    }

    @Test func baselineSolutionReadsAsOnTheWeb() throws {
        let r = try #require(PaperLbo.calculateLbo(PaperLbo.LBO_CASES[0]))
        #expect(PaperLboFormat.moic(r.moic) == "2.00×")
        #expect(PaperLboFormat.pct(r.irrPercent, 2) == "14.87%")
        #expect(PaperLboFormat.money(r.entryEquity) == "$400m")
    }

    @Test func clockPadsMinutesAndSeconds() {
        #expect(PaperLboFormat.clock(0) == "00:00")
        #expect(PaperLboFormat.clock(83) == "01:23")
        #expect(PaperLboFormat.clock(6000) == "100:00")
    }

    @Test func timerPausesAndResumesWithoutLosingTime() {
        let t0 = ContinuousClock.now
        let idle = PaperLboTimer()
        #expect(idle.halted(.paused, at: t0) == idle)

        let running = idle.started(at: t0)
        #expect(running.seconds(at: t0 + .milliseconds(90_600)) == 90)
        #expect(running.elapsed(at: t0 - .seconds(1)) == .zero)

        let paused = running.halted(.paused, at: t0 + .milliseconds(90_600))
        #expect(paused.status == .paused && paused.since == nil)
        #expect(paused.seconds(at: t0 + .seconds(500)) == 90)

        let resumed = paused.started(at: t0 + .seconds(500))
        #expect(resumed.seconds(at: t0 + .seconds(510)) == 100)
        #expect(resumed.halted(.stopped, at: t0 + .seconds(510)).status == .stopped)
    }

    /// PaperLbo.tsx:250: the level is named only when the new case is at another one.
    @Test func replaceQuestionNamesAnotherLevel() {
        #expect(PaperLboView.replaceTitle(.standard, current: .standard) == "Replace your estimates with a new case?")
        #expect(PaperLboView.replaceTitle(.advanced, current: .standard) == "Replace your estimates with a new Advanced case?")
    }

    /// PaperLbo.tsx:258: Keep working (or Escape, or a tap outside) gives focus back to the control
    /// that asked; Replace, which the dialog runs before it closes, leaves nothing to refocus.
    @Test func onlyClosingWithoutReplaceRefocusesTheAsker() {
        var question = LboReplaceQuestion()
        question.open(.advanced, from: .level(.advanced))
        #expect(question.close() == .level(.advanced))
        #expect(question.ask == nil)

        question.open(.standard, from: .newCase)
        #expect(question.replace() == .standard)
        #expect(question.close() == nil)
    }

    @Test func assumptionsFollowGrowth() throws {
        let advanced = try #require(PaperLbo.caseFor("advanced-42"))
        #expect(PaperLboFormat.assumptions(advanced).hasPrefix("Repayment is cumulative and EBITDA compounds"))
        #expect(PaperLboFormat.assumptions(PaperLbo.LBO_CASES[0])
            == "Repayment is cumulative. No extra cash at exit, transaction fees, or interim distributions.")
    }
}
