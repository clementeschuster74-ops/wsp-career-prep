import SwiftUI

/// Brain Teasers (src/components/games/BrainTeasers.tsx): a daily Group It and a daily Order Up on
/// the same material as the drills. The week view has a row per game and a card per day; a day
/// opens its game. It brings its own "Brain Teasers" heading and scrolls itself, so the Questions
/// tab shows it as its whole content.
///
/// It holds only where it is (the week on show, or a game and its day). What it plays comes in:
/// the role, now, the results so far (`"<game>:<YYYY-MM-DD>"`), and the callbacks, which report a
/// finished game (`onResult`, for the caller to save), a question to drill (`onDrill`, by its
/// number) and the Drill questions button (`onDrillQuestions`).
///
/// iPhone (the web at 375 px): a day per row, its status at the right. iPad, the Mac and
/// accessibility text sizes: the cards stack their lines and wrap in a grid. Opening or leaving a
/// game fades, with Reduce Motion on as well as off; no card or tile needs a gesture.
struct BrainTeasersView: View {
    let games: Games
    let catalog: Catalog
    let role: String
    let now: Date
    let results: GameResults
    let onResult: GameResultHandler
    let onDrill: (String) -> Void
    let onDrillQuestions: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The week on show, as its Monday; nil is this week.
    @State private var week: String?
    @State private var playing: Playing?

    private struct Playing: Hashable {
        let game: GameID
        let day: String
    }

    var body: some View {
        ScrollView {
            Group {
                if let playing {
                    let day = games.isOpen(playing.day, now: now) ? playing.day : games.today(now)
                    switch playing.game {
                    case .groupIt:
                        GroupItView(games: games, day: day, result: results[Games.resultKey(.groupIt, day)],
                                    onResult: onResult, onBack: back, onDrillQuestions: onDrillQuestions)
                            .id(day)
                    case .orderUp:
                        OrderUpView(games: games, catalog: catalog, role: role, day: day,
                                    result: results[Games.resultKey(.orderUp, day)], onResult: onResult,
                                    onDrill: onDrill, onBack: back, onDrillQuestions: onDrillQuestions)
                            .id(day)
                    }
                } else {
                    WeekView(games: games, now: now, results: results, week: $week) { game, day in
                        playing = Playing(game: game, day: day)
                    }
                }
            }
            .frame(maxWidth: playing == nil ? 960 : 640, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.vertical, 16)
        }
        .motion(Motion.reveal, value: playing)
    }

    /// Back to the week the day belongs to.
    private func back() {
        if let playing {
            let monday = games.weekOf(playing.day)[0]
            week = monday == games.pastWeeks(now)[0] ? nil : monday
        }
        playing = nil
    }
}

/// This week (or an earlier one from the archive), one row per game: a card a day. Today's is
/// outlined, played ones say how they went, later days stay locked until they open.
private struct WeekView: View {
    let games: Games
    let now: Date
    let results: GameResults
    @Binding var week: String?
    let onPlay: (GameID, String) -> Void

    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let weeks = games.pastWeeks(now)
        let monday = week.flatMap { weeks.contains($0) ? $0 : nil } ?? weeks[0]
        let at = weeks.firstIndex(of: monday) ?? 0
        let days = games.weekOf(monday)
        VStack(alignment: .leading, spacing: 0) {
            Text("Brain Teasers").textStyle(.title).foregroundStyle(.inkStrong).accessibilityAddTraits(.isHeader)
            Text("A couple of minutes a day on the same material as your drills.")
                .textStyle(.label).foregroundStyle(.cardBody).padding(.top, 4)

            weekBar(at: at, weeks: weeks, days: days).padding(.top, 20)

            ForEach(GameID.allCases, id: \.self) { game in
                VStack(alignment: .leading, spacing: 0) {
                    Text(game.name).textStyle(.title).foregroundStyle(.inkStrong).accessibilityAddTraits(.isHeader)
                    Text(game.blurb).textStyle(.label).foregroundStyle(.cardBody).padding(.top, 2)
                    dayCards(game, days).padding(.top, 12)
                }
                .padding(.top, 28)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func step(_ i: Int, _ weeks: [String]) {
        guard weeks.indices.contains(i) else { return }
        week = i == 0 ? nil : weeks[i]
    }

    private func weekBar(at: Int, weeks: [String], days: [String]) -> some View {
        HStack(spacing: 0) {
            arrow("lucide.chevron-left", "Earlier week", disabled: at >= weeks.count - 1) { step(at + 1, weeks) }
            arrow("lucide.chevron-right", "Later week", disabled: at == 0) { step(at - 1, weeks) }
            Text(at == 0 ? "This week" : games.weekRange(days))
                .textStyle(.label).foregroundStyle(.inkStrong).padding(.leading, 8)
            if at > 0 {
                Button("Back to This Week") { step(0, weeks) }.pillButton(.quiet)
            }
        }
    }

    private func arrow(_ icon: String, _ label: String, disabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(icon: icon).font(.system(size: 16, weight: .medium)).frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .tint(.inkStrong)
        .disabled(disabled)
        .accessibilityLabel(label)
    }

    @ViewBuilder private func dayCards(_ game: GameID, _ days: [String]) -> some View {
        if isRegularWidth || typeSize.isAccessibilitySize {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 8, alignment: .top)], spacing: 8) {
                ForEach(days, id: \.self) { card(game, $0, stacked: true) }
            }
        } else {
            VStack(spacing: 8) {
                ForEach(days, id: \.self) { card(game, $0, stacked: false) }
            }
        }
    }

    private func card(_ game: GameID, _ key: String, stacked: Bool) -> some View {
        DayCard(game: game, key: key, games: games, now: now, result: results[Games.resultKey(game, key)], stacked: stacked) {
            onPlay(game, key)
        }
    }
}

/// A day's card: "Today" or the weekday and the date, then Play, how it went, or when it opens.
private struct DayCard: View {
    let game: GameID
    let key: String
    let games: Games
    let now: Date
    let result: GameResult?
    let stacked: Bool
    let action: () -> Void

    var body: some View {
        let open = games.isOpen(key, now: now)
        let isToday = key == games.today(now)
        let (day, date) = games.weekday(key)
        let tag = result.map { Games.resultTag(game, $0) }
        Button(action: action) {
            let name = HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(isToday ? "Today" : day).textStyle(.caption).foregroundStyle(isToday ? Color.brand : .muted)
                Text(date).textStyle(.label).foregroundStyle(open ? Color.inkStrong : .muted)
            }
            let status = Group {
                if let tag {
                    HStack(spacing: 6) {
                        ScoreDot(band: tag.band)
                        Text(tag.text).foregroundStyle(Color.inkStrong)
                    }
                } else if open {
                    HStack(spacing: 4) {
                        Text("Play")
                        Image(icon: "lucide.arrow-right").imageScale(.small)
                    }
                    .foregroundStyle(Color.inkStrong)
                } else {
                    HStack(spacing: 4) {
                        Image(icon: "lucide.lock").imageScale(.small)
                        Text("Opens \(day)")
                    }
                    .foregroundStyle(Color.muted)
                }
            }
            .textStyle(.label)
            Group {
                if stacked {
                    VStack(alignment: .leading, spacing: 10) { name; status }
                } else {
                    HStack(spacing: 8) { name; Spacer(minLength: 8); status }
                }
            }
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: stacked ? 72 : 36, alignment: .leading)
        }
        .outlineButton(.box, fill: open ? nil : .clear, border: isToday ? .brand : .cardBorder)
        .disabled(!open)
        .accessibilityLabel("\(game.name), \(day) \(date)\(isToday ? ", today" : ""), \(result.map { Games.resultLine(game, $0) } ?? (open ? "not played yet" : "not open yet"))")
    }
}
