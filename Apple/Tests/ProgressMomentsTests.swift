import Foundation
import Testing
@testable import WSPPrep

/// The progress moments (ProgressMoments.swift): when the weekly goal and a new level are said, in
/// which order, the level sheet's line, and the Resume editor's page coming clean.
struct ProgressMomentsTests {
    private typealias Look = ProgressMoment.Look

    private static func moments(
        _ now: Look, seen: Look?, goal: Int = 20, week: String = "2026-11-08", celebratedWeek: String? = nil,
        celebratedLevel: Int? = 1
    ) -> [ProgressMoment] {
        ProgressMoment.moments(
            now: now, seen: seen, goal: goal, week: week, celebratedWeek: celebratedWeek, celebratedLevel: celebratedLevel)
    }

    private static func look(_ done: Int, level: Int = 1, role: String = "Investment Banking") -> Look {
        Look(done: done, level: level, role: role)
    }

    @Test func nothingIsSaidAtTheFirstLook() {
        #expect(Self.moments(Self.look(25, level: 3), seen: nil).isEmpty)
    }

    @Test func crossingTheGoalFiresOnceAWeek() {
        #expect(Self.moments(Self.look(20), seen: Self.look(19)) == [.weeklyGoal(was: 19, done: 20, goal: 20)])
        // A jump past it still fires, with the real count.
        #expect(Self.moments(Self.look(22), seen: Self.look(17)) == [.weeklyGoal(was: 17, done: 22, goal: 20)])
        // Said this week already: not twice.
        #expect(Self.moments(Self.look(20), seen: Self.look(19), celebratedWeek: "2026-11-08").isEmpty)
        // A new week fires again.
        #expect(Self.moments(Self.look(20), seen: Self.look(19), week: "2026-11-15", celebratedWeek: "2026-11-08")
            == [.weeklyGoal(was: 19, done: 20, goal: 20)])
    }

    @Test func changingTheGoalOrPracticePastItSaysNothing() {
        // The goal lowered below what's done: no practice moved.
        #expect(Self.moments(Self.look(15), seen: Self.look(15), goal: 10).isEmpty)
        // Practice above a goal already reached.
        #expect(Self.moments(Self.look(21), seen: Self.look(20)).isEmpty)
        // Under the goal.
        #expect(Self.moments(Self.look(12), seen: Self.look(11)).isEmpty)
    }

    @Test func aLevelFiresOnlyAboveTheHighestSaid() {
        #expect(Self.moments(Self.look(3, level: 2), seen: Self.look(2, level: 1)) == [.level(.associate)])
        // Dropped to Analyst and back: Associate was said, so not again.
        #expect(Self.moments(Self.look(3, level: 2), seen: Self.look(2, level: 1), celebratedLevel: 2).isEmpty)
        // Never stored on this device: nothing (the watcher stores where the student is first).
        #expect(Self.moments(Self.look(3, level: 2), seen: Self.look(2, level: 1), celebratedLevel: nil).isEmpty)
        // Another role's level isn't practice.
        #expect(Self.moments(Self.look(3, level: 2), seen: Self.look(3, level: 1, role: "Private Equity")).isEmpty)
    }

    @Test func theWeeklyGoalComesBeforeTheLevelAndAfterAStreakSheet() {
        let both = Self.moments(Self.look(20, level: 2), seen: Self.look(19, level: 1))
        #expect(both == [.weeklyGoal(was: 19, done: 20, goal: 20), .level(.associate)])
        #expect(ProgressMoment.next(both, streakDue: true) == nil)
        #expect(ProgressMoment.next(both, streakDue: false) == .weeklyGoal(was: 19, done: 20, goal: 20))
        #expect(ProgressMoment.next(Array(both.dropFirst()), streakDue: false) == .level(.associate))
    }

    @Test func theWeekIsKeyedByItsSunday() {
        func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int) -> Double {
            Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: h))!.timeIntervalSince1970 * 1000
        }
        // Wednesday 2026-11-11 and Saturday the 14th share Sunday the 8th; Sunday the 15th starts anew.
        #expect(ProgressMoment.weekKey(at(2026, 11, 11, 9)) == "2026-11-08")
        #expect(ProgressMoment.weekKey(at(2026, 11, 14, 23)) == "2026-11-08")
        #expect(ProgressMoment.weekKey(at(2026, 11, 15, 0)) == "2026-11-15")
    }

    @Test func theLevelLineIsASentenceInEveryForm() async throws {
        let catalog = try await ContentStore.shared.content()
        var r = Readiness.readiness("Investment Banking", Progress.State(), in: catalog)
        func measure(_ index: Int, practiced: Int, more: Int = 0, done: Bool = false) -> Readiness.Measure {
            Readiness.Measure(
                level: Readiness.LEVELS[index], levelIndex: index, progress: 0.2, done: done,
                toGoal: Readiness.ToGoal(more: more, strength: 8.5, needsStrength: true, alwaysLow: 0),
                goalProgress: 0, practiced: practiced, total: 100, coverage: 0, strength: 7)
        }
        r.technical = measure(1, practiced: 42)
        #expect(ProgressMoment.levelSentence(r) == "18 questions to Associate.")
        r.technical = measure(1, practiced: 60)
        #expect(ProgressMoment.levelSentence(r) == "Raise your average to reach Associate.")
        r.technical = measure(2, practiced: 80, more: 1)
        #expect(ProgressMoment.levelSentence(r) == "1 question to Managing Director.")
        r.technical = measure(3, practiced: 100, done: true)
        #expect(ProgressMoment.levelSentence(r) == "The top level.")
    }

    @Test func theResumePageComesCleanOnlyFromSomethingToFix() {
        #expect(ResumeStandingRow.cameClean(was: 3, now: 0, current: true))
        // Opened already clean, or the first check of the session.
        #expect(!ResumeStandingRow.cameClean(was: nil, now: 0, current: true))
        #expect(!ResumeStandingRow.cameClean(was: 0, now: 0, current: true))
        // A check still running for a newer edit.
        #expect(!ResumeStandingRow.cameClean(was: 3, now: 0, current: false))
        #expect(!ResumeStandingRow.cameClean(was: 3, now: 1, current: true))
    }
}
