import SwiftUI

/// Group It (src/components/games/GroupIt.tsx): sixteen terms, four hidden groups of four, four
/// mistakes. Pick four and submit; a guess three-quarters right says so; a repeated guess isn't a
/// mistake. At the end every group shows, with why it's a group. Found groups take a tint, easiest
/// to hardest (the order the data lists them), and always carry their label, so color is never the
/// only signal.
///
/// Native: the tiles are real buttons (44 pt or more, "Tile: …, selected" for VoiceOver); the grid
/// is 4 × 4 and reflows to 2 and then 1 column as the text grows. Each guess's outcome is a haptic
/// (success for a group, a warning for a miss) and is announced. `result` is how an earlier play
/// ended, if it did: the view then opens on its groups. A finished play is reported once through
/// `onResult`.
struct GroupItView: View {
    let games: Games
    let day: String
    let result: GameResult?
    let onResult: GameResultHandler
    let onBack: () -> Void
    let onDrillQuestions: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var round: GroupItRound
    /// The last guess's outcome, counted so the same kind twice still gives its haptic.
    @State private var last = Outcome(count: 0, guess: nil)

    private struct Outcome: Equatable {
        var count: Int
        var guess: GroupItRound.Guess?
    }

    private static let tint: [Color] = [
        Color.levelEasy.opacity(0.2), Color.levelMedium.opacity(0.25), Color.tierUsually.opacity(0.2), Color.levelHard.opacity(0.2),
    ]

    init(
        games: Games, day: String, result: GameResult?, onResult: @escaping GameResultHandler,
        onBack: @escaping () -> Void, onDrillQuestions: @escaping () -> Void
    ) {
        self.games = games
        self.day = day
        self.result = result
        self.onResult = onResult
        self.onBack = onBack
        self.onDrillQuestions = onDrillQuestions
        let today = games.groupIt(day: games.dayNumber(day))
        _round = State(initialValue: GroupItRound(puzzle: today.puzzle, tiles: today.tiles))
    }

    private var over: Bool { result != nil || round.isOver }

    /// Finished (now or earlier): all four groups, easiest first, each with why.
    private var shown: [Int] { over ? Array(round.puzzle.groups.indices) : round.found }

    private var resultLine: String {
        let r = result ?? round.result
        return r.solved ? Games.resultLine(.groupIt, r) : "Out of mistakes. Here are the groups."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BackToWeek(onBack: onBack)
            GameHeading(title: "Group It", date: games.longDate(day)).padding(.top, 8)
            Text("Make four groups of four.").textStyle(.body).foregroundStyle(.ink).padding(.top, Space.base)

            if !shown.isEmpty {
                VStack(spacing: 8) {
                    ForEach(shown, id: \.self) { groupRow($0) }
                }
                .padding(.top, 16)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Groups found")
            }

            if over {
                GameFinished(line: resultLine, onBack: onBack, onDrillQuestions: onDrillQuestions).padding(.top, 8)
            } else {
                tiles.padding(.top, 8)
                status
                actions
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sensoryFeedback(trigger: last) { _, new in
            switch new.guess {
            case .found?: .success
            case .oneAway?, .notAGroup?, .repeated?: .warning
            case nil: nil
            }
        }
        .onChange(of: round.note) { _, note in
            if !note.isEmpty { AccessibilityNotification.Announcement(note).post() }
        }
    }

    private func groupRow(_ index: Int) -> some View {
        let g = round.puzzle.groups[index]
        return VStack(alignment: .leading, spacing: 2) {
            Text(g.label).textStyle(.title).foregroundStyle(.inkStrong)
            Text(g.words.joined(separator: ", ")).textStyle(.callout).foregroundStyle(.ink)
            if over {
                Text(g.why).textStyle(.callout).foregroundStyle(.cardBody).padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Self.tint[index], in: RoundedRectangle(cornerRadius: Corner.tile, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: Tiles

    private var columns: Int {
        typeSize.isAccessibilitySize ? 1 : typeSize >= .xLarge ? 2 : 4
    }

    private var tiles: some View {
        let words = round.tiles
        return Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(Array(stride(from: 0, to: words.count, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(words[start..<min(start + columns, words.count)], id: \.self) { tile($0) }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Terms")
    }

    private func tile(_ word: String) -> some View {
        let on = round.picked.contains(word)
        return Button {
            round.toggle(word)
        } label: {
            Text(word)
                // Footnote size: four columns need it to keep every word whole (Figma 18).
                .textStyle(.label)
                .foregroundStyle(on ? Color.onInk : .inkStrong)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 52, maxHeight: .infinity)
                .padding(.vertical, 8)
                .padding(.horizontal, 4)
                .background(on ? Color.inkStrong : .surface, in: RoundedRectangle(cornerRadius: Corner.tile, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Corner.tile, style: .continuous).strokeBorder(on ? Color.inkStrong : .cardBorderHover))
                .contentShape(RoundedRectangle(cornerRadius: Corner.tile, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tile: \(word)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Status and actions

    private var status: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("Mistakes left").textStyle(.callout).foregroundStyle(.cardBody)
                HStack(spacing: 6) {
                    ForEach(0..<Games.maxMistakes, id: \.self) { i in
                        Circle()
                            .strokeBorder(Color.inkStrong, lineWidth: 1)
                            .background(Circle().fill(i < Games.maxMistakes - round.mistakes ? Color.inkStrong : .clear))
                            .frame(width: 10, height: 10)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Mistakes left: \(Games.maxMistakes - round.mistakes) of \(Games.maxMistakes)")
            Text(round.note)
                .textStyle(.callout).foregroundStyle(.inkStrong)
                .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
        }
        .padding(.top, 16)
    }

    private var actions: some View {
        // Submit, the screen's main action, full width; the two quiet ones under it (Figma 18).
        VStack(spacing: Space.snug) {
            Button(action: submit) { Text("Submit").frame(maxWidth: .infinity) }
                .pillButton(.primary, size: .large)
                .disabled(round.picked.count != 4)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.snug) { secondary }
                VStack(spacing: Space.snug) { secondary }
            }
        }
        .padding(.top, Space.base)
    }

    @ViewBuilder private var secondary: some View {
        Button { round.shuffleTiles(seed: Int(Date().timeIntervalSince1970 * 1000)) } label: { Text("Shuffle").frame(maxWidth: .infinity) }
            .pillButton(.secondary)
        Button { round.deselectAll() } label: { Text("Deselect all").frame(maxWidth: .infinity) }
            .pillButton(.secondary)
            .disabled(round.picked.isEmpty)
    }

    private func submit() {
        guard let guess = round.submit() else { return }
        last = Outcome(count: last.count + 1, guess: guess)
        if round.isOver { onResult(GameID.groupIt.rawValue, day, round.isSolved, round.mistakes) }
    }
}
