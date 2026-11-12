import SwiftUI

/// Brain Teasers (src/components/games/BrainTeasers.tsx): a daily Group It and a daily Order Up on
/// the same material as the drills. The week view has a row per game and a card per day; a day
/// opens its game. It brings its own "Brain Teasers" heading and scrolls itself, so the Questions
/// tab shows it as its whole content.
///
/// Where it is (the week on show, or a game and its day) is `view`, kept by the caller in the
/// address (`list=teasers&game=…&day=…&week=…`) and changed through `onView`; a day not open yet, or
/// an unknown game or week, falls back to today and this week (BrainTeasers.tsx:20-60). What it
/// plays comes in: the role, now, the results so far (`"<game>:<YYYY-MM-DD>"`), and the callbacks,
/// which report a finished game (`onResult`, for the caller to save), a question to drill (`onDrill`,
/// by its number) and the Drill questions button (`onDrillQuestions`).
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
    let view: TeasersView
    let onView: (TeasersView) -> Void
    let onResult: GameResultHandler
    let onDrill: (String) -> Void
    let onDrillQuestions: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Playing: Hashable {
        let game: GameID
        let day: String
    }

    /// The game on show and its day: an unknown game is the week; a day that isn't a real, open
    /// one is today.
    private var playing: Playing? {
        guard let game = GameID.allCases.first(where: { $0.rawValue == view.game }) else { return nil }
        let day = view.day.flatMap { games.isValid($0) && games.isOpen($0, now: now) ? $0 : nil } ?? games.today(now)
        return Playing(game: game, day: day)
    }

    /// The week on show, as its Monday; an unknown one is this week.
    private var week: String {
        let weeks = games.pastWeeks(now)
        return view.week.flatMap { weeks.contains($0) ? $0 : nil } ?? weeks[0]
    }

    var body: some View {
        ScrollView {
            Group {
                if let playing {
                    let day = playing.day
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
                    WeekView(games: games, now: now, results: results, week: week, onWeek: { onView(TeasersView(week: $0)) }) { game, day in
                        onView(TeasersView(game: game.rawValue, day: day, week: week))
                    }
                }
            }
            .frame(maxWidth: playing == nil ? 960 : 640, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Space.gutter)
            .padding(.vertical, 16)
        }
        .motion(Motion.reveal, value: playing)
    }

    /// Back to the week the day belongs to.
    private func back() {
        guard let playing else { return }
        let monday = games.weekOf(playing.day)[0]
        onView(TeasersView(week: monday == games.pastWeeks(now)[0] ? nil : monday))
    }
}

/// This week (or an earlier one from the archive), one row per game: a card a day. Today's is
/// outlined, played ones say how they went, later days stay locked until they open.
private struct WeekView: View {
    let games: Games
    let now: Date
    let results: GameResults
    let week: String
    let onWeek: (String?) -> Void
    let onPlay: (GameID, String) -> Void

    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let weeks = games.pastWeeks(now)
        let monday = week
        let at = weeks.firstIndex(of: monday) ?? 0
        let days = games.weekOf(monday)
        VStack(alignment: .leading, spacing: 0) {
            Text("Brain Teasers").textStyle(.largeTitle).foregroundStyle(.inkStrong).accessibilityAddTraits(.isHeader)

            weekBar(at: at, weeks: weeks, days: days).padding(.top, Space.tight)

            ForEach(GameID.allCases, id: \.self) { game in
                VStack(alignment: .leading, spacing: 0) {
                    Text(game.name).textStyle(.title1).foregroundStyle(.inkStrong).accessibilityAddTraits(.isHeader)
                    dayCards(game, days).padding(.top, Space.snug)
                }
                .padding(.top, Space.section)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func step(_ i: Int, _ weeks: [String]) {
        guard weeks.indices.contains(i) else { return }
        onWeek(i == 0 ? nil : weeks[i])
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

    /// A week arrow: a 22 pt chevron in a 44 pt target; disabled it stays legible in Muted, and
    /// VoiceOver hears it dimmed (the button's own disabled trait).
    private func arrow(_ icon: String, _ label: String, disabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(icon: icon)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(disabled ? Color.muted : .inkStrong)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .disabled(disabled)
        .accessibilityLabel(label)
    }

    @ViewBuilder private func dayCards(_ game: GameID, _ days: [String]) -> some View {
        if isRegularWidth || typeSize.isAccessibilitySize {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 8, alignment: .top)], spacing: 8) {
                ForEach(days, id: \.self) { card(game, $0, stacked: true) }
            }
        } else {
            // One grouped card a game, a row a day between hairlines (Figma 17).
            VStack(spacing: 0) {
                ForEach(Array(days.enumerated()), id: \.element) { i, day in
                    if i > 0 { Rectangle().fill(.cardBorder).frame(height: 1).padding(.leading, Space.base) }
                    card(game, day, stacked: false)
                }
            }
            .background(.card, in: RoundedRectangle(cornerRadius: Corner.card, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: Corner.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(.cardBorder))
        }
    }

    private func card(_ game: GameID, _ key: String, stacked: Bool) -> some View {
        DayCard(game: game, key: key, games: games, now: now, result: results[Games.resultKey(game, key)], stacked: stacked) {
            onPlay(game, key)
        }
    }
}

/// The grid's day cards stay outlined boxes; the phone's list rows are plain, in their group's card.
private struct DayCardStyle: ViewModifier {
    let stacked: Bool
    let open: Bool
    let today: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if stacked {
            content.outlineButton(.box, fill: open ? nil : .clear, border: today ? .brand : .cardBorder)
        } else {
            content.buttonStyle(DayRowStyle())
        }
    }
}

/// A day's row: nothing drawn but a dim while pressed; a locked day stays at its muted colors rather
/// than fading further.
private struct DayRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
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
                Text(isToday ? "Today" : day).textStyle(stacked ? .caption : .callout).foregroundStyle(isToday ? Color.brand : .muted)
                Text(date).textStyle(stacked ? .label : .title).foregroundStyle(open ? Color.inkStrong : .muted)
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
            .textStyle(stacked ? .label : .calloutMedium)
            Group {
                if stacked {
                    VStack(alignment: .leading, spacing: 10) { name; status }
                } else {
                    HStack(spacing: Space.tight) { name; Spacer(minLength: 8); status }
                }
            }
            .padding(.vertical, 10)
            .padding(.horizontal, stacked ? 0 : Space.base)
            .frame(maxWidth: .infinity, minHeight: stacked ? 72 : 52, alignment: .leading)
            .background(!stacked && isToday ? Color.brandSoft : .clear, in: Rectangle())
            .contentShape(.rect)
        }
        .modifier(DayCardStyle(stacked: stacked, open: open, today: isToday))
        .disabled(!open)
        .accessibilityLabel("\(game.name), \(day) \(date)\(isToday ? ", today" : ""), \(result.map { Games.resultLine(game, $0) } ?? (open ? "not played yet" : "not open yet"))")
    }
}

extension Games {
    /// A `YYYY-MM-DD` that is a real day (BrainTeasers.tsx tests `/^\d{4}-\d{2}-\d{2}$/` and then
    /// `isOpen`, which is false for a date that doesn't exist); an address can name anything.
    func isValid(_ key: String) -> Bool {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts.map(\.count) == [4, 2, 2], key.utf8.allSatisfy({ $0 == 45 || ($0 >= 48 && $0 <= 57) }),
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              let date = calendar.date(from: DateComponents(year: y, month: m, day: d)) else { return false }
        return dayKey(date) == key
    }
}
