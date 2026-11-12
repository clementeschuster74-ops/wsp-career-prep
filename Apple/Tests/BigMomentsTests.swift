import Testing
@testable import WSPPrep

/// When the big moments are felt (a haptic, their motion): an achievement earned while the app
/// shows, and a mock interview's results arriving on its own screen; never what a launch or a
/// reopened page finds already there.
struct BigMomentsTests {
    private func badge(_ id: String) -> Badges.Status {
        Badges.Status(id: id, name: "Badge \(id)", detail: "d", kind: .first, earned: true, have: nil, need: nil, at: nil)
    }

    @Test func anAchievementIsFeltOnlyWhenEarnedWhileTheAppShows() {
        #expect(BadgeToast.make([], firstCheck: false) == nil)
        let atLaunch = BadgeToast.make([badge("a"), badge("b")], firstCheck: true)
        #expect(atLaunch?.felt == false)
        #expect(atLaunch?.badge == nil)
        let earned = BadgeToast.make([badge("a")], firstCheck: false)
        #expect(earned?.felt == true)
        #expect(earned?.badge?.id == "a")
    }

    private func mock(done: Bool, answered: Bool = true) -> Progress.MockInterview {
        let a = Progress.MockAnswer(number: "ACC-1", asked: "Q", score: 8, takeaway: "")
        return Progress.MockInterview(
            id: "m", role: "Investment Banking",
            setup: Mock.Setup(mix: .full, topics: [], source: .all, difficulty: .adaptive, length: .quick).stored,
            setupTurns: nil, startedAt: 0, updatedAt: 0, done: done, current: nil, target: "medium",
            rounds: answered ? [.init(turns: [], answers: [a])] : [], summary: nil)
    }

    @Test func mockResultsAreFeltOnlyAsTheyArrive() {
        #expect(InterviewStage.running(mock(done: false)))
        #expect(!InterviewStage.running(mock(done: true)))
        #expect(!InterviewStage.running(mock(done: false, answered: false)))
        #expect(!InterviewStage.running(nil))
        // Running, then done: the results just arrived.
        #expect(InterviewStage.resultsArrived(wasRunning: true, mock(done: true)))
        // Old results reopened, or the interview deleted mid-run: nothing.
        #expect(!InterviewStage.resultsArrived(wasRunning: false, mock(done: true)))
        #expect(!InterviewStage.resultsArrived(wasRunning: true, nil))
        #expect(!InterviewStage.resultsArrived(wasRunning: true, mock(done: false)))
    }
}
