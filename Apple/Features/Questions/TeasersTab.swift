import SwiftUI

// The Questions' Brain Teasers tab (QuestionBank.tsx:643-652 mounting BrainTeasers.tsx): the view
// tabs over `BrainTeasersView`, which brings its own heading and scrolls itself. Where it is (the
// week, or a game and its day) lives in the Question Bank's view (`list=teasers&game=…&day=…
// &week=…`), so a link, a restored place and Back land in the same place. A finished game is saved
// with `ProgressStore.recordGame` (the day's first result stays); "Drill this question" opens the
// question as All questions' own, the drill started (`drillUrl`), and "Drill questions" goes to
// Drills.
struct TeasersTab<Header: View>: View {
    let header: Header

    init(@ViewBuilder header: () -> Header) {
        self.header = header()
    }

    @Environment(Router.self) private var router
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roleStore
    @Environment(\.content) private var content
    @Environment(\.isRegularWidth) private var regular

    var body: some View {
        if let games = content.games.map({ Games(content: $0) }) {
            VStack(spacing: 0) {
                header
                    .frame(maxWidth: 960, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, regular ? 12 : Space.gutter)
                BrainTeasersView(
                    games: games, catalog: content, role: roleStore.role, now: Date(),
                    results: Self.results(progress.state),
                    view: router.questionView.teasers ?? TeasersView(),
                    onView: { router.questionView = QuestionView(teasers: $0) },
                    onResult: { game, day, solved, mistakes in
                        progress.recordGame(game: game, day: day, solved: solved, mistakes: mistakes)
                    },
                    onDrill: { number in router.openLink(DeepLinks.Location(Self.drillUrl(number)), in: content) },
                    onDrillQuestions: { router.openLink(DeepLinks.Location(Routes.WebPage.questionBank.path), in: content) }
                )
            }
            .background(.page)
        } else {
            header
        }
    }

    /// Played days, by `"<game>:<YYYY-MM-DD>"`.
    static func results(_ p: Progress.State) -> GameResults {
        p.games.mapValues { GameResult(solved: $0.solved, mistakes: $0.mistakes) }
    }

    /// `drillUrl` (gameText.ts): the question under an empty view, with its drill started.
    nonisolated static func drillUrl(_ number: String) -> String {
        Routes.questionsUrl(Routes.readQuestionView(DeepLinks.Location(Routes.WebPage.questionBank.path)), number: number, drill: true)
    }
}
