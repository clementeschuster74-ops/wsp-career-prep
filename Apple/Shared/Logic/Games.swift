import Foundation

// The daily brain teasers (src/data/games.ts, src/components/games/gameText.ts): Group It and Order
// Up, one of each a day, the same puzzle for everyone that day and the same as the website's on the
// same day. Pure rules; the views are Features/BrainTeasers. Nothing here saves a result: the views
// report it through a callback and the caller keeps it (a dictionary keyed `"<game>:<YYYY-MM-DD>"`).

/// The two games, by the ids the website's progress stores them under.
enum GameID: String, CaseIterable, Sendable {
    case groupIt = "group-it"
    case orderUp = "order-up"

    var name: String {
        switch self {
        case .groupIt: "Group It"
        case .orderUp: "Order Up"
        }
    }

    var blurb: String {
        switch self {
        case .groupIt: "Sixteen terms, four hidden groups. Find them before you make four mistakes."
        case .orderUp: "Put the steps of three interview answers in the order you’d say them."
        }
    }
}

/// How a played day went: all of it solved or not, and the mistakes made (Group It's wrong guesses,
/// Order Up's misplaced steps).
struct GameResult: Hashable, Sendable {
    var solved: Bool
    var mistakes: Int
}

/// Results by `Games.resultKey(game, day)`.
typealias GameResults = [String: GameResult]

struct GroupItGroup: Codable, Hashable, Sendable {
    let label: String
    let words: [String]
    let why: String
}

struct GroupItPuzzle: Codable, Hashable, Sendable {
    let groups: [GroupItGroup]
}

/// What the app bundles from games.ts: the first day (`YYYY-MM-DD`, a Monday) and the Group It
/// puzzles in the website's order.
struct GamesContent: Codable, Hashable, Sendable {
    let start: String
    let groupIt: [GroupItPuzzle]
}

/// Order Up's day: a question and its framework, in order (`framework`, and `steps` without the
/// cue words), with `shuffled` the way the steps start.
struct OrderUpRound: Hashable, Sendable {
    let question: Question
    let framework: [String]
    let steps: [String]
    let shuffled: [String]
}

struct Games: Sendable {
    static let maxMistakes = 4

    let content: GamesContent
    let calendar: Calendar

    /// `calendar` is the student's local Gregorian one: days are their local calendar days.
    init(content: GamesContent, calendar: Calendar = Games.localCalendar) {
        self.content = content
        self.calendar = calendar
    }

    static var localCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    // MARK: - Days

    func dayKey(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// The local midnight a `YYYY-MM-DD` key starts.
    func date(_ key: String) -> Date {
        let p = key.split(separator: "-").compactMap { Int($0) }
        precondition(p.count == 3, "not a day key: \(key)")
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))!
    }

    func today(_ now: Date = Date()) -> String { dayKey(now) }

    /// A day's puzzle number, counting from the first day; there is still day 1 before it.
    func dayNumber(_ key: String) -> Int {
        let days = calendar.dateComponents([.day], from: date(content.start), to: date(key)).day ?? 0
        return max(1, days + 1)
    }

    /// The week (Monday to Sunday) holding a moment, as keys.
    func weekDays(_ now: Date = Date()) -> [String] {
        let midnight = calendar.startOfDay(for: now)
        // The calendar's Sunday is 1; JavaScript's getDay() is 0.
        let sinceMonday = (calendar.component(.weekday, from: midnight) - 1 + 6) % 7
        let monday = calendar.date(byAdding: .day, value: -sinceMonday, to: midnight)!
        return (0..<7).map { dayKey(calendar.date(byAdding: .day, value: $0, to: monday)!) }
    }

    /// Every week with puzzles so far, newest first, each as its Monday's key: the archive.
    func pastWeeks(_ now: Date = Date()) -> [String] {
        let first = date(content.start)
        var monday = date(weekDays(now)[0])
        var weeks: [String] = []
        while monday >= first {
            weeks.append(dayKey(monday))
            monday = calendar.date(byAdding: .day, value: -7, to: monday)!
        }
        return weeks
    }

    func weekOf(_ key: String) -> [String] { weekDays(date(key)) }

    /// Whether a day's puzzles are open yet (no peeking ahead).
    func isOpen(_ key: String, now: Date = Date()) -> Bool {
        date(key) <= calendar.startOfDay(for: now)
    }

    static func resultKey(_ game: GameID, _ day: String) -> String { "\(game.rawValue):\(day)" }

    // MARK: - Seeded shuffles

    /// The website's shuffle: a 32-bit linear congruential generator, Fisher-Yates from the end, so
    /// a day's order is the same on every visit and on every platform.
    static func shuffle<T>(_ items: [T], seed: Int) -> [T] {
        var s = UInt32(truncatingIfNeeded: seed)
        var out = items
        guard out.count > 1 else { return out }
        for i in stride(from: out.count - 1, to: 0, by: -1) {
            s = s &* 1_664_525 &+ 1_013_904_223
            let j = Int(Double(s) / 4_294_967_296 * Double(i + 1))
            out.swapAt(i, j)
        }
        return out
    }

    // MARK: - Group It

    /// A day's puzzle (`PUZZLES[(day - 1) % count]`) and its sixteen tiles, shuffled.
    func groupIt(day: Int) -> (index: Int, puzzle: GroupItPuzzle, tiles: [String]) {
        let index = (day - 1) % content.groupIt.count
        let puzzle = content.groupIt[index]
        return (index, puzzle, Self.shuffle(puzzle.groups.flatMap(\.words), seed: day * 7919))
    }

    // MARK: - Order Up

    /// Three questions with a framework of three or more steps, from the role's always-asked ones
    /// (else every one in its prep), picked for the day.
    func orderUp(role: String, day: Int, in catalog: Catalog) -> [OrderUpRound] {
        func usable(_ x: Question) -> Bool {
            guard (x.framework?.count ?? 0) >= 3 else { return false }
            let tier = Relevance.askTierOf(role, x, in: catalog)
            return tier == .always || tier == .usually
        }
        let always = catalog.all.filter { usable($0) && Relevance.askTierOf(role, $0, in: catalog) == .always }
        let pool = always.count >= 9 ? always : catalog.all.filter(usable)
        return Self.shuffle(pool, seed: day * 104_729).prefix(3).enumerated().map { i, x in
            let steps = x.framework!.map(Self.withoutCue)
            return OrderUpRound(
                question: x, framework: x.framework!, steps: steps,
                shuffled: Self.shuffleUntilChanged(steps, seed: day * 31 + i)
            )
        }
    }

    // Frameworks say "Lead with…", "Close with…", "Add…" and "Income statement first:", which would
    // give the order away.
    private static let cues: [NSRegularExpression] = [
        #"\s+(first|next|last|then|finally)(?=\s*:)"#,
        #"^(close|finish|end|wrap up)( it)? (with|by|on)\s*:?\s*"#,
        #"^(start|lead|open|begin)( it)? (with|by|on)\s*:?\s*"#,
        #"^answer first\s*:?\s*"#,
        #"^(then|next|first|finally|last|after that),?\s+"#,
        #"^move (on )?to\s+"#,
        #"^add( that)?\s+"#,
    ].map { try! NSRegularExpression(pattern: $0, options: .caseInsensitive) }

    /// A step without the words that give its place away, first letter capitalized; the step as it
    /// is when nothing would be left.
    static func withoutCue(_ step: String) -> String {
        var out = step
        for _ in 0..<3 {
            for re in cues {
                // Replaces the first match only, as JavaScript's replace without the g flag does.
                if let m = re.firstMatch(in: out, range: NSRange(out.startIndex..., in: out)),
                   let range = Range(m.range, in: out) {
                    out.removeSubrange(range)
                }
            }
        }
        out = out.trimmingCharacters(in: .whitespacesAndNewlines)
        return out.isEmpty ? step : out.prefix(1).uppercased() + out.dropFirst()
    }

    /// A shuffle that never leaves the steps already in order.
    static func shuffleUntilChanged(_ steps: [String], seed: Int) -> [String] {
        for k in 0..<10 {
            let out = shuffle(steps, seed: seed + k)
            if out != steps { return out }
        }
        return steps.reversed()
    }

    // MARK: - What the games say (gameText.ts)

    private func formatted(_ key: String, _ format: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = format
        return f.string(from: date(key))
    }

    /// "Mon" and "Oct 5".
    func weekday(_ key: String) -> (day: String, date: String) {
        (formatted(key, "EEE"), formatted(key, "MMM d"))
    }

    /// "Wednesday, Oct 8", for a game's heading.
    func longDate(_ key: String) -> String { formatted(key, "EEEE, MMM d") }

    /// "Oct 5 to 11", or across months "Sep 28 to Oct 4".
    func weekRange(_ week: [String]) -> String {
        let a = weekday(week[0]).date.split(separator: " ")
        let b = weekday(week[6]).date.split(separator: " ")
        return a[0] == b[0] ? "\(a[0]) \(a[1]) to \(b[1])" : "\(a[0]) \(a[1]) to \(b[0]) \(b[1])"
    }

    private static func plural(_ n: Int, _ one: String, _ many: String) -> String {
        "\(n) \(n == 1 ? one : many)"
    }

    /// How a finished game reads, for its day's card and its end screen.
    static func resultLine(_ game: GameID, _ r: GameResult) -> String {
        switch game {
        case .orderUp:
            r.solved ? "All in order on the first try" : "\(plural(r.mistakes, "step", "steps")) out of place"
        case .groupIt:
            r.solved
                ? (r.mistakes == 0 ? "Solved, no mistakes" : "Solved, \(plural(r.mistakes, "mistake", "mistakes"))")
                : "Not solved"
        }
    }

    /// A day's card, in one word, with the score band that colors its dot.
    static func resultTag(_ game: GameID, _ r: GameResult) -> (text: String, band: QuestionMeta.ScoreBand) {
        if r.solved && r.mistakes == 0 { return ("Perfect", .nailed) }
        if game == .orderUp { return ("Finished", .almost) }
        return r.solved ? ("Solved", .almost) : ("Missed", .shaky)
    }
}

// MARK: - Group It, one play

/// One play of Group It: pick four, submit; a guess three-quarters right says so, a repeated guess
/// is not a mistake. Four mistakes end it.
struct GroupItRound: Sendable {
    enum Guess: Equatable, Sendable {
        /// The index in the puzzle's groups (easiest first).
        case found(Int)
        case oneAway, notAGroup, repeated
    }

    let puzzle: GroupItPuzzle
    private(set) var tiles: [String]
    private(set) var picked: [String] = []
    /// Indexes of the groups found, in the order found.
    private(set) var found: [Int] = []
    private(set) var mistakes = 0
    private(set) var note = ""
    private var guesses: Set<Set<String>> = []

    init(puzzle: GroupItPuzzle, tiles: [String]) {
        self.puzzle = puzzle
        self.tiles = tiles
    }

    var isSolved: Bool { found.count == puzzle.groups.count }
    var isOver: Bool { isSolved || mistakes >= Games.maxMistakes }
    var result: GameResult { GameResult(solved: isSolved, mistakes: mistakes) }

    mutating func toggle(_ word: String) {
        note = ""
        if let i = picked.firstIndex(of: word) {
            picked.remove(at: i)
        } else if picked.count < 4 {
            picked.append(word)
        }
    }

    mutating func deselectAll() { picked = [] }

    mutating func shuffleTiles(seed: Int) { tiles = Games.shuffle(tiles, seed: seed) }

    /// Checks the four picked terms. Does nothing unless four are picked.
    @discardableResult
    mutating func submit() -> Guess? {
        guard picked.count == 4, !isOver else { return nil }
        let guess = Set(picked)
        if !guesses.insert(guess).inserted {
            note = "You already tried that one."
            return .repeated
        }
        if let i = puzzle.groups.firstIndex(where: { guess.isSubset(of: $0.words) }) {
            found.append(i)
            tiles.removeAll { puzzle.groups[i].words.contains($0) }
            picked = []
            note = "Found: \(puzzle.groups[i].label)."
            return .found(i)
        }
        let close = puzzle.groups.contains { g in picked.filter(g.words.contains).count == 3 }
        mistakes += 1
        note = close ? "One away…" : "Not a group."
        return close ? .oneAway : .notAGroup
    }
}

// MARK: - Order Up, one play

/// One play of Order Up: tap each question's steps into the order you'd say them, Check, Next.
struct OrderUpRun: Sendable {
    let rounds: [OrderUpRound]
    private(set) var round = 0
    /// The places filled so far, as indexes into the round's shuffled steps.
    private(set) var placed: [Int] = []
    private(set) var isChecked = false
    private(set) var mistakes = 0
    /// Questions put in order on the first try.
    private(set) var perfect = 0

    init(rounds: [OrderUpRound]) { self.rounds = rounds }

    var isDone: Bool { round >= rounds.count }
    var isLast: Bool { round + 1 >= rounds.count }
    var current: OrderUpRound { rounds[round] }
    /// Indexes of the shuffled steps not placed yet.
    var left: [Int] { current.shuffled.indices.filter { !placed.contains($0) } }
    var result: GameResult { GameResult(solved: perfect == rounds.count, mistakes: mistakes) }

    func step(at slot: Int) -> String? {
        slot < placed.count ? current.shuffled[placed[slot]] : nil
    }

    func isWrong(_ slot: Int) -> Bool { step(at: slot) != current.steps[slot] }

    /// Steps in the wrong place so far.
    var misplaced: Int { placed.indices.filter(isWrong).count }

    mutating func place(_ index: Int) { placed.append(index) }
    mutating func undo() { _ = placed.popLast() }

    mutating func check() {
        let off = misplaced
        mistakes += off
        if off == 0 { perfect += 1 }
        isChecked = true
    }

    /// Moves on; true when that finished the last question, so the result is ready to report.
    @discardableResult
    mutating func next() -> Bool {
        let finished = isLast
        round += 1
        placed = []
        isChecked = false
        return finished
    }
}
