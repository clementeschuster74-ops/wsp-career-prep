import SwiftUI

// The pieces both daily games share (src/components/games/gameParts.tsx): the way back to the week,
// the page heading and the end screen's actions.

/// Reports a finished game: its id (`group-it` or `order-up`), its day (`YYYY-MM-DD`), whether it
/// was solved, and the mistakes made. The caller saves it.
typealias GameResultHandler = (_ game: String, _ day: String, _ solved: Bool, _ mistakes: Int) -> Void

struct BackToWeek: View {
    let onBack: () -> Void

    var body: some View {
        Button(action: onBack) {
            Label {
                Text("Brain Teasers")
            } icon: {
                Image(icon: "lucide.chevron-left").imageScale(.small)
            }
        }
        .pillButton(.quiet)
        .padding(.leading, -10)
    }
}

/// A game's name and the day it is for.
struct GameHeading: View {
    let title: String
    let date: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).textStyle(.largeTitle).foregroundStyle(.inkStrong).accessibilityAddTraits(.isHeader)
            Text(date).textStyle(.callout).foregroundStyle(.cardBody)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// What follows a finished game: how it went, and the two places to go from here.
struct GameFinished: View {
    let line: String
    let onBack: () -> Void
    let onDrillQuestions: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Divider().padding(.bottom, 16)
            Text(line).textStyle(.title1).foregroundStyle(.inkStrong)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.tight) { actions }
                VStack(alignment: .leading, spacing: Space.tight) { actions }
            }
            .padding(.top, Space.snug)
        }
        .padding(.top, 20)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Result")
    }

    @ViewBuilder private var actions: some View {
        Button("Back to Brain Teasers", action: onBack).pillButton(.primary)
        Button("Drill questions", action: onDrillQuestions).pillButton(.secondary)
    }
}
