import Foundation
import Testing
@testable import WSPPrep

/// Games matches src/data/games.ts and src/components/games/gameText.ts: Group It's puzzle and tile
/// order, Order Up's questions, step order and cue-stripped text for every role, the seeded shuffle,
/// and the week, day-number and open rules, all from the web's own outputs
/// (Apple/scripts/goldens/games.goldens.ts, written in UTC). The play rules, which have no golden,
/// are checked against the puzzle itself.
struct GamesParityTests {
    struct Golden: Decodable {
        struct Shuffle: Decodable { let seed: Int; let out: [Int] }
        struct Day: Decodable { let day: Int; let index: Int; let tiles: [String] }
        struct Cue: Decodable { let step: String; let out: String }
        struct Round: Decodable { let number: String; let framework: [String]; let steps: [String]; let shuffled: [String] }
        struct OrderDay: Decodable { let day: Int; let rounds: [Round] }
        struct Order: Decodable { let role: String; let days: [OrderDay] }
        struct Now: Decodable { let now: [Int]; let weekDays: [String]; let pastWeeks: [String]; let open: [Bool] }
        struct Key: Decodable { let key: String; let dayNumber: Int; let weekOf: [String] }
        struct Text: Decodable {
            struct Weekday: Decodable { let day: String; let date: String }
            let monday: String; let range: String; let long: String; let weekday: Weekday
        }
        struct Calendar: Decodable { let nows: [Now]; let keys: [Key]; let text: [Text] }
        struct Tag: Decodable { let text: String; let band: String }
        struct Result: Decodable { let game: String; let solved: Bool; let mistakes: Int; let line: String; let tag: Tag }
        let start: String
        let puzzles: [GroupItPuzzle]
        let shuffle: [Shuffle]
        let groupIt: [Day]
        let cues: [Cue]
        let orderUp: [Order]
        let calendar: Calendar
        let results: [Result]
    }

    static func golden() throws -> Golden {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/games.json").standardized
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    /// The web goldens ran in UTC.
    static var utc: Foundation.Calendar {
        var c = Foundation.Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    static func games() async throws -> Games {
        let content = try #require(try await ContentStore.shared.content().games)
        return Games(content: content, calendar: utc)
    }

    @Test func bundledContentIsTheWebs() async throws {
        let golden = try Self.golden()
        let games = try await Self.games()
        #expect(games.content.start == golden.start)
        #expect(games.content.groupIt == golden.puzzles)
    }

    @Test func seededShuffleMatchesTheWeb() throws {
        for s in try Self.golden().shuffle {
            #expect(Games.shuffle(Array(0..<16), seed: s.seed) == s.out, "seed \(s.seed)")
        }
    }

    @Test func groupItPuzzleAndTilesMatchTheWebEveryDay() async throws {
        let games = try await Self.games()
        for d in try Self.golden().groupIt {
            let today = games.groupIt(day: d.day)
            #expect(today.index == d.index, "day \(d.day)")
            #expect(today.tiles == d.tiles, "day \(d.day)")
        }
    }

    @Test func cuesComeOffAsOnTheWeb() throws {
        for c in try Self.golden().cues {
            #expect(Games.withoutCue(c.step) == c.out, "\(c.step)")
        }
    }

    @Test func orderUpQuestionsAndStepsMatchTheWebForEveryRole() async throws {
        let games = try await Self.games()
        let catalog = try await ContentStore.shared.content()
        let golden = try Self.golden()
        #expect(golden.orderUp.count == catalog.roles.count)
        for order in golden.orderUp {
            for d in order.days {
                let rounds = games.orderUp(role: order.role, day: d.day, in: catalog)
                #expect(rounds.map(\.question.number) == d.rounds.map(\.number), "\(order.role) day \(d.day)")
                #expect(rounds.map(\.framework) == d.rounds.map(\.framework), "\(order.role) day \(d.day)")
                #expect(rounds.map(\.steps) == d.rounds.map(\.steps), "\(order.role) day \(d.day)")
                #expect(rounds.map(\.shuffled) == d.rounds.map(\.shuffled), "\(order.role) day \(d.day)")
            }
        }
    }

    @Test func weeksDaysAndOpeningMatchTheWeb() async throws {
        let games = try await Self.games()
        let golden = try Self.golden().calendar
        for n in golden.nows {
            let now = try #require(Self.utc.date(from: DateComponents(year: n.now[0], month: n.now[1] + 1, day: n.now[2], hour: n.now[3])))
            #expect(games.weekDays(now) == n.weekDays, "\(n.now)")
            #expect(games.pastWeeks(now) == n.pastWeeks, "\(n.now)")
            #expect(golden.keys.map { games.isOpen($0.key, now: now) } == n.open, "\(n.now)")
        }
        for k in golden.keys {
            #expect(games.dayNumber(k.key) == k.dayNumber, "\(k.key)")
            #expect(games.weekOf(k.key) == k.weekOf, "\(k.key)")
        }
    }

    @Test func datesReadAsOnTheWeb() async throws {
        let games = try await Self.games()
        for t in try Self.golden().calendar.text {
            let week = games.weekOf(t.monday)
            #expect(games.weekRange(week) == t.range)
            #expect(games.longDate(week[2]) == t.long)
            #expect(games.weekday(week[2]).day == t.weekday.day)
            #expect(games.weekday(week[2]).date == t.weekday.date)
        }
    }

    @Test func resultsReadAsOnTheWeb() throws {
        let band = ["nailed": QuestionMeta.ScoreBand.nailed, "almost": .almost, "shaky": .shaky]
        for r in try Self.golden().results {
            let game = try #require(GameID(rawValue: r.game))
            let result = GameResult(solved: r.solved, mistakes: r.mistakes)
            #expect(Games.resultLine(game, result) == r.line)
            #expect(Games.resultTag(game, result).text == r.tag.text)
            #expect(Games.resultTag(game, result).band == band[r.tag.band])
        }
    }

    // MARK: Play rules

    private func round(_ games: Games) -> GroupItRound {
        let today = games.groupIt(day: 3)
        return GroupItRound(puzzle: today.puzzle, tiles: today.tiles)
    }

    @Test func groupItGuessesAreChecked() async throws {
        let games = try await Self.games()
        var r = round(games)
        let g = r.puzzle.groups
        // Three of one group and one of another: one away, a mistake
        for w in g[0].words.prefix(3) + [g[1].words[0]] { r.toggle(w) }
        let guess1 = r.submit()
        #expect(guess1 == .oneAway && r.mistakes == 1 && r.note == "One away…")
        // The same guess again is free
        let guess2 = r.submit()
        #expect(guess2 == .repeated && r.mistakes == 1 && r.note == "You already tried that one.")
        // A fifth pick is ignored; toggling again takes one back
        r.toggle(g[2].words[0])
        #expect(r.picked.count == 4)
        r.deselectAll()
        // One from each group is not a group
        for x in g { r.toggle(x.words[0]) }
        let guess3 = r.submit()
        #expect(guess3 == .notAGroup && r.mistakes == 2 && r.note == "Not a group.")
        // A group is found and leaves the tiles
        r.deselectAll()
        g[3].words.forEach { r.toggle($0) }
        let guess4 = r.submit()
        #expect(guess4 == .found(3) && r.found == [3] && r.tiles.count == 12 && r.picked.isEmpty)
        #expect(r.note == "Found: \(g[3].label).")
        #expect(!r.isOver)
        for i in 0..<3 {
            g[i].words.forEach { r.toggle($0) }
            r.submit()
        }
        #expect(r.isSolved && r.isOver && r.result == GameResult(solved: true, mistakes: 2))
    }

    @Test func fourMistakesEndGroupIt() async throws {
        let games = try await Self.games()
        var r = round(games)
        let g = r.puzzle.groups
        // One term from each group, a different one each time: never a group, never one away
        for k in 0..<4 {
            g.forEach { r.toggle($0.words[k]) }
            let guess5 = r.submit()
        #expect(guess5 == .notAGroup)
            r.deselectAll()
        }
        #expect(r.isOver && !r.isSolved && r.result == GameResult(solved: false, mistakes: 4))
        let guess6 = r.submit()
        #expect(guess6 == nil)
    }

    @Test func orderUpScoresMisplacedSteps() async throws {
        let games = try await Self.games()
        let catalog = try await ContentStore.shared.content()
        let rounds = games.orderUp(role: catalog.roles[0], day: 3, in: catalog)
        #expect(rounds.count == 3)
        var run = OrderUpRun(rounds: rounds)
        // Question one in order, first try
        for step in run.current.steps { run.place(try #require(run.current.shuffled.firstIndex(of: step))) }
        run.check()
        #expect(run.isChecked && run.misplaced == 0 && run.perfect == 1)
        let early = run.next()
        #expect(!early)
        // Question two in the shuffled order: the shuffle never leaves it in order
        for i in run.current.shuffled.indices { run.place(i) }
        let off = run.misplaced
        #expect(off > 0)
        run.undo()
        #expect(run.left.count == 1)
        run.place(run.left[0])
        run.check()
        #expect(run.perfect == 1 && run.mistakes == off)
        let second = run.next()
        #expect(!second)
        for step in run.current.steps { run.place(try #require(run.current.shuffled.firstIndex(of: step))) }
        run.check()
        #expect(run.isLast)
        let finished = run.next()
        #expect(finished && run.isDone)
        #expect(run.result == GameResult(solved: false, mistakes: off))
    }
}
