import Foundation

/// The student's own Question Bank data and how it's stored (src/data/progress.ts): stars and tags,
/// questions they added to Focus Areas, every drill's result, study and mock conversations, the
/// placement test and plan, notes, their own questions, study sets and the activity log. The types
/// keep the web's JSON keys (Apple/docs/questions-spec.md §1.5), so the stored file and backups are
/// the web's. `ProgressStore` (Shared/Persistence) holds the student's copy and makes every change;
/// this enum is the pure part: types, validation, and readers that take a `State`.
enum Progress {
    // MARK: Types

    /// One finished drill: the verdict, how each scored key point went (in key point order), whether
    /// they needed teaching first, and the wording they were asked. `at` is milliseconds since 1970.
    struct Attempt: Codable, Hashable, Sendable {
        var at: Double
        var verdict: Drill.Verdict
        var points: [Drill.PointResult]
        var helped: Bool?
        /// They took a hint, so it's Almost There at best.
        var hinted: Bool?
        var wording: String?
        /// What it missed, in a sentence, when the AI scored it.
        var takeaway: String?
        /// How the answer was built (against its framework), when the AI judged it.
        var delivery: Drill.Delivery?
        /// The merged question it was drilled on: its key points were that question's, so it counts
        /// for the score but not for concepts.
        var from: String?
    }

    /// Per question: the latest verdict, the wordings drilled so far (so drills rotate), and the last
    /// few attempts, oldest first.
    struct DrillRecord: Codable, Hashable, Sendable {
        var verdict: Drill.Verdict
        var at: Double
        var asked: [String]?
        var attempts: [Attempt]?
    }

    /// What `recordDrill` saves from one drill.
    struct DrillResult: Hashable, Sendable {
        var verdict: Drill.Verdict
        var points: [Drill.PointResult]?
        var helped: Bool?
        var hinted: Bool?
        var takeaway: String?
        var delivery: Drill.Delivery?
    }

    /// How one concept went in a study session's quick check.
    struct SessionMark: Codable, Hashable, Sendable {
        var status: Syllabus.SessionStatus
        var at: Double
    }

    /// One logged action on a question (or a set, for set-delete): stars, tags, notes, answers read,
    /// set changes and deleted own questions. Drills, study, mocks, the test, the plan, own questions
    /// and sets already carry their own times, so they aren't logged again.
    enum ActivityType: String, Codable, Hashable, Sendable, CaseIterable {
        case star, unstar, mastered, weak, untag, note, reveal
        case setAdd = "set-add"
        case setRemove = "set-remove"
        case setDelete = "set-delete"
        case mineDelete = "mine-delete"
    }

    static let ACTIVITY: [ActivityType] = ActivityType.allCases

    struct Activity: Codable, Hashable, Sendable {
        var at: Double
        var type: ActivityType
        var id: String
        var set: String?
    }

    /// A question the student added: shown and practiced like a bank question, kept out of readiness.
    struct MyQuestion: Codable, Hashable, Sendable, Identifiable {
        var id: String
        var number: String
        var q: String
        var a: String
        var keyPoints: [String]
        var difficulty: Difficulty
        /// Also listed in this topic (a `Chapter.name`), when they chose one.
        var topic: String?
        var at: Double
    }

    /// What `saveMine` takes: a new question (no id) or an edit of one (its id).
    struct MineDraft: Hashable, Sendable {
        var id: String?
        var q: String
        var a: String
        var keyPoints: [String]
        var difficulty: Difficulty
        var topic: String?
    }

    struct StudySet: Codable, Hashable, Sendable, Identifiable {
        enum By: String, Codable, Hashable, Sendable {
            case ai
        }

        var id: String
        var name: String
        var items: [String]
        var at: Double
        var by: By?
    }

    /// What a note, a question and a set may hold.
    struct Limits: Hashable, Sendable {
        let note = 2000
        let prompt = 500
        let answer = 8000
        let keyPoints = 5
        let point = 200
        let name = 60
    }

    static let LIMITS = Limits()

    /// A placement test: the role it's for, its questions (ids) in the order asked, when it started
    /// and finished, and how many answers the local rules scored (AI wasn't available). The answers
    /// themselves are ordinary drills saved since it started.
    struct Placement: Codable, Hashable, Sendable {
        var role: String
        var items: [String]
        var startedAt: Double
        var finishedAt: Double?
        var byRules: Int
    }

    /// The weeks up to the interview (the plan reply's `summary` and `weeks`), made for this role,
    /// date and weekly goal, starting `start` (YYYY-MM-DD), by DeepSeek or by the local rules.
    struct StudyPlan: Codable, Hashable, Sendable {
        enum By: String, Codable, Hashable, Sendable {
            case ai, rules
        }

        var summary: String
        var weeks: [PlanSchema.PlanWeek]
        var role: String
        var interviewDate: String
        /// Any finite number, as the web's reader takes it.
        var weeklyGoal: Double
        var start: String
        var createdAt: Double
        var by: By
    }

    enum Speaker: String, Codable, Hashable, Sendable {
        case coach, student
    }

    /// A line in a study conversation or a mock interview round.
    struct Message: Codable, Hashable, Sendable {
        var from: Speaker
        var text: String
    }

    /// One scored answer in a mock interview.
    struct MockAnswer: Codable, Hashable, Sendable {
        var number: String
        var asked: String
        /// Out of 10.
        var score: Double
        var takeaway: String
        /// How the answer was built, when the interviewer judged it.
        var delivery: Drill.Delivery?
    }

    /// A turn in the setup conversation: the student, the coordinator (a line, then its question in
    /// bold, then a note), or a question they answered from its options.
    enum SetupTurn: Codable, Hashable, Sendable {
        case student(text: String)
        case agent(text: String?, bold: String?, after: String?)
        case answered(question: String, answer: String, skipped: Bool?)

        private enum Key: String, CodingKey {
            case from, text, bold, after, question, answer, skipped
        }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: Key.self)
            switch try c.decode(String.self, forKey: .from) {
            case "student":
                self = .student(text: try c.decode(String.self, forKey: .text))
            case "agent":
                self = .agent(
                    text: try c.decodeIfPresent(String.self, forKey: .text),
                    bold: try c.decodeIfPresent(String.self, forKey: .bold),
                    after: try c.decodeIfPresent(String.self, forKey: .after)
                )
            case "answered":
                self = .answered(
                    question: try c.decode(String.self, forKey: .question),
                    answer: try c.decode(String.self, forKey: .answer),
                    skipped: try c.decodeIfPresent(Bool.self, forKey: .skipped)
                )
            default:
                throw DecodingError.dataCorruptedError(forKey: .from, in: c, debugDescription: "Unknown setup turn")
            }
        }

        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: Key.self)
            switch self {
            case .student(let text):
                try c.encode("student", forKey: .from)
                try c.encode(text, forKey: .text)
            case .agent(let text, let bold, let after):
                try c.encode("agent", forKey: .from)
                try c.encodeIfPresent(text, forKey: .text)
                try c.encodeIfPresent(bold, forKey: .bold)
                try c.encodeIfPresent(after, forKey: .after)
            case .answered(let question, let answer, let skipped):
                try c.encode("answered", forKey: .from)
                try c.encode(question, forKey: .question)
                try c.encode(answer, forKey: .answer)
                try c.encodeIfPresent(skipped, forKey: .skipped)
            }
        }
    }

    /// One mock interview: its setup, the transcript and scored answers of each round, and the
    /// end-of-interview assessment once it's done.
    struct MockInterview: Codable, Hashable, Sendable, Identifiable {
        /// Stored setup strings include legacy values such as difficulty "mixed", so they stay strings.
        struct Setup: Codable, Hashable, Sendable {
            var mix: String
            var topics: [String]
            var source: String
            var difficulty: String
            var length: String
            /// A set number of questions in one round instead of the length's (mock.ts `count`), and
            /// whether that's all of a list (`whole`). Kept as stored so a backup loses nothing.
            var count: Double?
            var whole: Bool?
            /// A Coffee chat or Resume story (mock.ts FORMATS) and the suggested interview it began as.
            var format: Format?
            var from: String?
            /// A fixed list of questions (by number) to ask, and what to call it: the pool is exactly these.
            var list: MockList?

            enum Format: String, Codable, Hashable, Sendable {
                case coffeeChat = "coffee-chat"
                case resumeStory = "resume-story"
            }
        }

        /// mock.ts `MockList`: a mock built from a fixed list of questions (by number), and its name.
        struct MockList: Codable, Hashable, Sendable {
            var name: String
            var numbers: [String]
        }

        /// The question being asked now, and whether its follow-up is out.
        struct Current: Codable, Hashable, Sendable {
            var number: String
            var asked: String
            var followUp: Bool
            /// When it was asked, for the answer clock.
            var at: Double?
        }

        struct Round: Codable, Hashable, Sendable {
            var turns: [Message]
            var answers: [MockAnswer]
        }

        struct Summary: Codable, Hashable, Sendable {
            var overall: String
            var strengths: [String]
            var improve: [String]
        }

        var id: String
        var role: String
        var setup: Setup
        /// How it was set up: the coordinator's conversation, shown above the interview.
        var setupTurns: [SetupTurn]?
        var startedAt: Double
        var updatedAt: Double
        var done: Bool
        var current: Current?
        /// The difficulty aimed for.
        var target: String
        var rounds: [Round]
        var summary: Summary?
    }

    /// One conversation in a study session: the transcript, where it began (on its own, from Focus
    /// Areas on a concept, or in place right after drilling a question), the concept it's on (nil
    /// before one; "done" once every concept is), and the concepts whose quick check finished in it.
    struct Conversation: Codable, Hashable, Sendable, Identifiable {
        enum Origin: Codable, Hashable, Sendable {
            case session
            case focus(concept: String)
            case drill(number: String)

            private enum Key: String, CodingKey {
                case kind, concept, number
            }

            init(from decoder: any Decoder) throws {
                let c = try decoder.container(keyedBy: Key.self)
                switch try c.decode(String.self, forKey: .kind) {
                case "session": self = .session
                case "focus": self = .focus(concept: try c.decode(String.self, forKey: .concept))
                case "drill": self = .drill(number: try c.decode(String.self, forKey: .number))
                default:
                    throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "Unknown origin")
                }
            }

            func encode(to encoder: any Encoder) throws {
                var c = encoder.container(keyedBy: Key.self)
                switch self {
                case .session:
                    try c.encode("session", forKey: .kind)
                case .focus(let concept):
                    try c.encode("focus", forKey: .kind)
                    try c.encode(concept, forKey: .concept)
                case .drill(let number):
                    try c.encode("drill", forKey: .kind)
                    try c.encode(number, forKey: .number)
                }
            }
        }

        var id: String
        var lessonId: String
        var startedAt: Double
        var updatedAt: Double
        var origin: Origin
        var messages: [Message]
        var current: String?
        var covered: [String]

        private enum CodingKeys: String, CodingKey {
            case id, lessonId, startedAt, updatedAt, origin, messages, current, covered
        }

        /// `current` is written as null when there is none: the web reads a missing one as broken.
        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(id, forKey: .id)
            try c.encode(lessonId, forKey: .lessonId)
            try c.encode(startedAt, forKey: .startedAt)
            try c.encode(updatedAt, forKey: .updatedAt)
            try c.encode(origin, forKey: .origin)
            try c.encode(messages, forKey: .messages)
            if let current {
                try c.encode(current, forKey: .current)
            } else {
                try c.encodeNil(forKey: .current)
            }
            try c.encode(covered, forKey: .covered)
        }
    }

    /// Everything kept about the student (the web's `Progress`). Decoding it from any JSON keeps
    /// only well-formed records, as the web's reader does, so an old, partial or damaged file loads.
    struct State: Codable, Hashable, Sendable {
        var starred: [String: Bool] = [:]
        /// Each question's Mastered or Weak tag, set by the student; separate from its score.
        var tags: [String: QuestionMeta.Tag] = [:]
        var drills: [String: DrillRecord] = [:]
        /// Added to Focus Areas by the student, with when.
        var focus: [String: Double] = [:]
        /// Study sessions: how each concept went in each session's quick checks.
        var sessions: [String: [String: SessionMark]] = [:]
        /// Study session conversations, by id, so each can be reopened and continued.
        var conversations: [String: Conversation] = [:]
        var mocks: [String: MockInterview] = [:]
        /// The latest placement test and the study plan built from it.
        var placement: Placement?
        var plan: StudyPlan?
        /// The student's private note on a question, by question id.
        var notes: [String: String] = [:]
        /// Questions the student wrote themselves (MY-1, MY-2…), by id; never part of the bank.
        var mine: [String: MyQuestion] = [:]
        /// Study sets: named lists of questions (bank or their own) to work through in order, by id.
        var sets: [String: StudySet] = [:]
        /// The actions not dated anywhere above, oldest first, the last `KEEP_LOG` of them.
        var log: [Activity] = []
        /// Achievements earned, by id, with when. Kept once earned.
        var badges: [String: Badge] = [:]
        /// Daily brain teasers finished, keyed "<game>:<YYYY-MM-DD>"; the first result of a day stays.
        var games: [String: GameResult] = [:]
        /// The web's `days`: each local day the student practiced, saved as it happened, so the
        /// streak outlasts the attempts it came from (only the last 6 per question are kept).
        var days: [String: Bool] = [:]

        init() {}

        init(from decoder: any Decoder) throws {
            self = Progress.read(try Raw(from: decoder))
        }
    }

    struct Badge: Codable, Hashable, Sendable {
        var at: Double
    }

    struct GameResult: Codable, Hashable, Sendable {
        var at: Double
        var solved: Bool
        var mistakes: Int
    }

    /// The stored file's bookkeeping (`_sync`): `revision` counts committed changes, `reset` is the
    /// revision of the last full reset, `deleted["field:id"]` the revision an entry was removed at.
    /// The web merges browser tabs with it; here one store serves every window, and it dates resets
    /// and deletions for `progressWriteGuard`.
    struct Sync: Codable, Hashable, Sendable {
        var revision = 0
        var reset = 0
        var deleted: [String: Int] = [:]
    }

    /// A backup read back: what it holds, and when it was saved (as written, at most 40 characters).
    struct Backup: Hashable, Sendable {
        var progress: State
        var savedAt: String?
    }

    /// A save or restore that can't be made, with the web's message.
    struct Invalid: LocalizedError, Hashable, Sendable {
        let message: String
        var errorDescription: String? { message }
    }

    static let KEY = "question-progress"
    static let KEEP_ATTEMPTS = 6
    static let KEEP_LOG = 500
    static let WEEK: Double = 7 * 24 * 60 * 60 * 1000
    static let BACKUP = "wsp-interview-prep-progress"

    /// Fields keyed by question or entity id, whose removals are dated in `Sync.deleted`.
    static let recordFields: [(field: String, ids: @Sendable (State) -> [String])] = [
        ("starred", { Array($0.starred.keys) }),
        ("tags", { Array($0.tags.keys) }),
        ("drills", { Array($0.drills.keys) }),
        ("focus", { Array($0.focus.keys) }),
        ("conversations", { Array($0.conversations.keys) }),
        ("mocks", { Array($0.mocks.keys) }),
        ("notes", { Array($0.notes.keys) }),
        ("mine", { Array($0.mine.keys) }),
        ("sets", { Array($0.sets.keys) }),
    ]
    /// Things in-flight work can be about, so their deletion makes its result stale.
    static let entityFields = ["mine", "conversations", "mocks", "sets"]

    /// `Date.now()`: whole milliseconds since 1970.
    static func now() -> Double {
        (Date.now.timeIntervalSince1970 * 1000).rounded(.down)
    }

    // MARK: Scores

    /// The student's own questions ("My questions") have ids "my-1", "my-2", ….
    static func isOwn(_ x: Question) -> Bool {
        x.id.hasPrefix("my-")
    }

    /// The latest drill's score out of 10, when there is one: nil without a record, without
    /// attempts, or when the last attempt has no points (an earlier attempt never stands in).
    static func lastScore(_ record: DrillRecord? = nil) -> Int? {
        guard let last = record?.attempts?.last, !last.points.isEmpty else { return nil }
        return Drill.outOf10(last.points, last.helped ?? false, last.delivery, last.hinted ?? false)
    }

    /// Which score band a question falls in, for the Question Bank's Score filter.
    static func scoreBandOf(_ record: DrillRecord? = nil) -> QuestionMeta.ScoreBand {
        QuestionMeta.bandOf(lastScore(record).map(Double.init))
    }

    // MARK: Readers

    /// The student's own questions as bank questions (no study session covers them), in number order.
    static func ownQuestions(_ mine: [String: MyQuestion]) -> [Question] {
        mine.values
            .sorted { a, b in
                let x = Double(a.id.dropFirst(3)) ?? 0, y = Double(b.id.dropFirst(3)) ?? 0
                return x != y ? x < y : a.id < b.id
            }
            .map(asQuestion)
    }

    static func asQuestion(_ m: MyQuestion) -> Question {
        Question(id: m.id, number: m.number, lesson: "", q: m.q, a: m.a, keyPoints: m.keyPoints, difficulty: m.difficulty)
    }

    /// Sets, newest first.
    static func setsByDate(_ p: State) -> [StudySet] {
        p.sets.values.sorted { $0.at != $1.at ? $0.at > $1.at : $0.id < $1.id }
    }

    /// A study session's conversations, most recent first.
    static func conversationsFor(_ p: State, _ lessonId: String) -> [Conversation] {
        p.conversations.values
            .filter { $0.lessonId == lessonId }
            .sorted { $0.updatedAt != $1.updatedAt ? $0.updatedAt > $1.updatedAt : $0.id < $1.id }
    }

    /// The conversation to resume when a session opens: the latest one, unless it finished every
    /// concept or is more than a week old (then a new one starts, opening on where they left off).
    static func conversationToResume(_ p: State, _ lessonId: String, now: Double = Progress.now()) -> Conversation? {
        guard let latest = conversationsFor(p, lessonId).first,
              latest.current != "done", now - latest.updatedAt < WEEK
        else { return nil }
        return latest
    }

    /// Where a conversation began, in a few words.
    static func originLabel(_ c: Conversation) -> String {
        switch c.origin {
        case .drill(let number): "from drill \(number)"
        case .focus: "from Progress"
        case .session: "started in Study"
        }
    }

    /// Mock interviews, most recent first.
    static func mocksByDate(_ p: State) -> [MockInterview] {
        p.mocks.values.sorted { $0.updatedAt != $1.updatedAt ? $0.updatedAt > $1.updatedAt : $0.id < $1.id }
    }

    private static let MIX_NAME = ["full": "Full interview", "technical": "Technical", "behavioral": "Behavioral & fit"]
    private static let FORMAT_NAME: [MockInterview.Setup.Format: String] = [.coffeeChat: "Coffee chat", .resumeStory: "Resume story"]
    private static let LENGTH_NAME = ["quick": "Quick round", "interview": "Standard length", "superday": "Superday"]

    /// A mock interview's short name, for lists.
    static func mockTitle(_ m: MockInterview) -> String {
        if let format = m.setup.format { return FORMAT_NAME[format]! }
        if let list = m.setup.list { return list.name }
        let mix = MIX_NAME[m.setup.mix] ?? m.setup.mix
        if m.setup.length == "superday" { return "Superday · \(mix)" }
        let what = m.setup.topics.isEmpty ? mix : m.setup.topics.joined(separator: ", ")
        return "\(what) · \(LENGTH_NAME[m.setup.length] ?? m.setup.length)"
    }

    private static let BASE36 = Array("0123456789abcdefghijklmnopqrstuvwxyz")

    /// A new conversation's (or set's) id and start time.
    static func newConversation() -> (id: String, startedAt: Double) {
        let at = now()
        let tail = String((0..<5).map { _ in BASE36.randomElement()! })
        return ("\(String(Int(at), radix: 36))-\(tail)", at)
    }

    // MARK: Backups

    /// A backup of `p` as a JSON file's text: `kind`, `version` 1, `savedAt` (ISO 8601) and `progress`.
    static func backupText(_ p: State, savedAt: Date = .now) -> String {
        struct File: Encodable {
            let kind: String
            let version: Int
            let savedAt: String
            let progress: State
        }
        let stamp = Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(savedAt)
        let coder = encoder([.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        let data = (try? coder.encode(File(kind: BACKUP, version: 1, savedAt: stamp, progress: p))) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    /// Reads a backup back. A file that isn't a backup from this app throws, so nothing changes until
    /// a good one is restored; inside one, only well-formed records are kept. Own questions keep a
    /// topic only when it's one of the catalog's.
    static func readBackup(_ json: String, in catalog: Catalog) throws -> Backup {
        let file = parse(Data(json.utf8)) ?? .null
        // A backup without a progress object would restore an empty state over the student's.
        guard file["kind"]?.stringValue == BACKUP, file["version"]?.numberValue == 1,
              case .object = file["progress"] else {
            throw Invalid(message: "This file isn’t a backup from Wall Street Prep Interview Prep.")
        }
        let savedAt = text(file["savedAt"], 40)
        return Backup(
            // Work on a question since merged into another restores onto the one kept (progress.ts `read`).
            progress: moveMerged(read(file["progress"] ?? .null, topics: Set(catalog.chapters.map(\.name))), catalog.merged),
            savedAt: savedAt.isEmpty ? nil : savedAt
        )
    }

    // MARK: Storage

    /// The stored file: the progress fields, then `v: 2` and `_sync`, as the web writes them. The
    /// reader ignores `v`, so v1 files load too.
    struct Stored: Encodable, Sendable {
        let progress: State
        let sync: Sync

        private enum Key: String, CodingKey {
            case v, _sync
        }

        func encode(to encoder: any Encoder) throws {
            try progress.encode(to: encoder)
            var c = encoder.container(keyedBy: Key.self)
            try c.encode(2, forKey: .v)
            try c.encode(sync, forKey: ._sync)
        }
    }

    static func fileData(_ p: State, _ sync: Sync) -> Data? {
        try? encoder([.sortedKeys, .withoutEscapingSlashes]).encode(Stored(progress: p, sync: sync))
    }

    /// A saved file's progress and bookkeeping; a file without `_sync` (an older one) starts it fresh.
    static func load(_ saved: Raw) -> (progress: State, sync: Sync) {
        let meta = saved["_sync"]
        return (
            read(saved),
            Sync(
                revision: revision(meta?["revision"]) ?? 0,
                reset: revision(meta?["reset"]) ?? 0,
                deleted: entries(meta?["deleted"]) { revision($0) }
            )
        )
    }

    private static func revision(_ x: Raw?) -> Int? {
        guard let n = x?.numberValue, n >= 0, n <= 9_007_199_254_740_991, n == n.rounded(.towardZero) else { return nil }
        return Int(n)
    }

    /// Non-finite numbers become strings rather than failing, so the reader drops just that record.
    private static func encoder(_ format: JSONEncoder.OutputFormatting) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = format
        encoder.nonConformingFloatEncodingStrategy = .convertToString(
            positiveInfinity: "Infinity", negativeInfinity: "-Infinity", nan: "NaN"
        )
        return encoder
    }

    /// JSONDecoder, not JSONSerialization: JSONSerialization drops a U+FEFF that starts a string,
    /// which JavaScript keeps (a note starting with one, or the plan check's trim of a role). A UTF-8
    /// byte order mark before the JSON is dropped, as the web's `file.text()` drops it from a backup.
    /// A repeated key keeps its first value (JSON.parse keeps the last); only a hand-edited file
    /// has one.
    static func parse(_ data: Data) -> Raw? {
        let text = data.starts(with: [0xEF, 0xBB, 0xBF]) ? Data(data.dropFirst(3)) : data
        return try? JSONDecoder().decode(Raw.self, from: repairingLoneSurrogates(text))
    }

    /// JSON text with each unpaired `\uD800`–`\uDFFF` escape replaced by `\uFFFD`. JavaScript keeps a
    /// lone surrogate in a string (a note cut in the middle of an emoji), but Foundation may refuse
    /// the whole file over one, so a web backup holding one still reads, with U+FFFD in its place.
    static func repairingLoneSurrogates(_ data: Data) -> Data {
        let bytes = [UInt8](data)
        guard bytes.contains(0x5C) else { return data }
        func hex(_ b: UInt8) -> UInt16? {
            switch b {
            case 0x30...0x39: UInt16(b - 0x30)
            case 0x41...0x46: UInt16(b - 0x37)
            case 0x61...0x66: UInt16(b - 0x57)
            default: nil
            }
        }
        /// The UTF-16 unit of the `\uXXXX` escape starting at `i`.
        func unit(_ i: Int) -> UInt16? {
            guard i + 5 < bytes.count, bytes[i] == 0x5C, bytes[i + 1] == 0x75 else { return nil }
            var value: UInt16 = 0
            for b in bytes[(i + 2)...(i + 5)] {
                guard let d = hex(b) else { return nil }
                value = value << 4 | d
            }
            return value
        }
        let surrogates: ClosedRange<UInt16> = 0xD800...0xDFFF
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var changed = false
        var i = 0
        while i < bytes.count {
            guard bytes[i] == 0x5C, i + 1 < bytes.count else {
                out.append(bytes[i])
                i += 1
                continue
            }
            guard let u = unit(i) else {
                // Any other escape (`\\`, `\"`, `\n`…) is copied whole, so its second byte isn't read as one.
                out.append(contentsOf: bytes[i...(i + 1)])
                i += 2
                continue
            }
            if (0xD800...0xDBFF).contains(u), let low = unit(i + 6), (0xDC00...0xDFFF).contains(low) {
                out.append(contentsOf: bytes[i..<(i + 12)])
                i += 12
            } else if surrogates.contains(u) {
                out.append(contentsOf: Array(#"\ufffd"#.utf8))
                changed = true
                i += 6
            } else {
                out.append(contentsOf: bytes[i..<(i + 6)])
                i += 6
            }
        }
        return changed ? Data(out) : data
    }

    /// Any value as the reader sees it once written out.
    static func raw(_ value: some Encodable) -> Raw {
        (try? encoder([]).encode(value)).flatMap(parse) ?? .null
    }

    // MARK: Validation (the web's reader)

    /// Whether `kept`, what `read` kept of `saved`, still holds everything `saved` did. When it
    /// doesn't (a broken record, a field this version doesn't know), the next save would lose it, so
    /// the store keeps a copy of the file first.
    static func keepsEverything(_ saved: Raw, _ kept: State) -> Bool {
        guard case .object(let fields) = saved else { return false }
        let written = raw(kept).fields
        // Every field but the file's own `v` and `_sync`: one this version doesn't know is lost too.
        return fields.allSatisfy { key, value in key == "v" || key == "_sync" || written[key] == value }
    }

    /// The reader's check of one changed record: what it keeps of it, or nil where it drops it. A
    /// change checks only what it touches, not the whole state.
    static func checked(_ x: Placement) -> Placement? { readPlacement(raw(x)) }
    static func checked(_ x: StudyPlan) -> StudyPlan? { readStudyPlan(raw(x)) }
    static func checked(_ x: Conversation) -> Conversation? { readConversation(raw(x)) }
    static func checked(_ x: MockInterview) -> MockInterview? { readMock(raw(x)) }

    /// A log entry as the reader keeps it: ids cut to 80, a time and an id required.
    static func activity(at: Double, _ type: ActivityType, _ id: String, set: String? = nil) -> Activity? {
        let id = slice(id, 80), set = set.map { slice($0, 80) }
        guard at > 0, at.isFinite, !id.isEmpty else { return nil }
        return Activity(at: at, type: type, id: id, set: set?.isEmpty == false ? set : nil)
    }

    /// Parsed JSON, read the way the web reads `unknown` values.
    enum Raw: Decodable, Hashable, Sendable {
        case null
        case bool(Bool)
        case number(Double)
        case string(String)
        case array([Raw])
        case object([String: Raw])

        /// The commonest values are tried first, so few attempts fail. JSONDecoder never reads `1`
        /// as a Bool or `true` as a number, so the order can't turn one into the other.
        init(from decoder: any Decoder) throws {
            let c = try decoder.singleValueContainer()
            if c.decodeNil() {
                self = .null
            } else if let s = try? c.decode(String.self) {
                self = .string(s)
            } else if let o = try? c.decode([String: Raw].self) {
                self = .object(o)
            } else if let n = try? c.decode(Double.self) {
                self = .number(n)
            } else if let b = try? c.decode(Bool.self) {
                self = .bool(b)
            } else if let a = try? c.decode([Raw].self) {
                self = .array(a)
            } else {
                // The document has already parsed, so a value that is none of these is a number too
                // big for a Double (`1e400`), which JSON.parse reads as Infinity. The reader then drops
                // just the record holding it, as the web's does, instead of the whole file failing.
                self = .number(.infinity)
            }
        }

        /// The web's `record(x)`: an object's entries, or none.
        var fields: [String: Raw] {
            if case .object(let o) = self { o } else { [:] }
        }

        subscript(key: String) -> Raw? { fields[key] }

        var stringValue: String? {
            if case .string(let s) = self { s } else { nil }
        }

        /// A finite number.
        var numberValue: Double? {
            if case .number(let n) = self, n.isFinite { n } else { nil }
        }

        var boolValue: Bool? {
            if case .bool(let b) = self { b } else { nil }
        }

        var arrayValue: [Raw]? {
            if case .array(let a) = self { a } else { nil }
        }

        /// An array whose every item reads, or nil.
        func list<T>(_ item: (Raw) -> T?) -> [T]? {
            guard let a = arrayValue else { return nil }
            var out: [T] = []
            out.reserveCapacity(a.count)
            for x in a {
                guard let t = item(x) else { return nil }
                out.append(t)
            }
            return out
        }

        var strings: [String]? { list { $0.stringValue } }
    }

    /// Reads stored or restored progress, keeping only well-formed records. `topics` are the topics an
    /// own question may be listed in; nil keeps any (the app's own file, written after the check).
    static func read(_ saved: Raw, topics: Set<String>? = nil) -> State {
        var p = State()
        p.starred = entries(saved["starred"]) { $0.boolValue == true ? true : nil }
        p.tags = entries(saved["tags"]) { $0.stringValue.flatMap(QuestionMeta.Tag.init(rawValue:)) }
        p.drills = entries(saved["drills"], readDrill)
        p.focus = entries(saved["focus"]) { $0.numberValue }
        p.sessions = (saved["sessions"]?.fields ?? [:]).mapValues { entries($0, readSessionMark) }
        p.conversations = entries(saved["conversations"], readConversation)
        p.mocks = entries(saved["mocks"], readMock)
        p.placement = saved["placement"].flatMap(readPlacement)
        p.plan = saved["plan"].flatMap(readStudyPlan)
        p.notes = readNotes(saved["notes"])
        p.mine = readMine(saved["mine"], topics: topics)
        p.sets = readSets(saved["sets"])
        p.log = readLog(saved["log"])
        p.badges = entries(saved["badges"]) { x in x["at"]?.numberValue.map(Badge.init) }.filter { isBadgeID($0.key) }
        p.games = entries(saved["games"], readGameResult).filter { isGameKey($0.key) }
        p.days = entries(saved["days"]) { $0.boolValue == true ? true : nil }.filter { isCalendarDay($0.key) }
        return p
    }

    /// A real calendar day as YYYY-MM-DD, as the web's `isDay` (`Date.UTC(y, m - 1, d)` gives the
    /// same day back): not 2026-13-45 or 2026-02-29, nor a year before 100, which JavaScript reads as 19yy.
    nonisolated static func isCalendarDay(_ text: String) -> Bool {
        let units = Array(text.utf16)
        guard units.count == 10 else { return false }
        for (i, u) in units.enumerated() where !(i == 4 || i == 7 ? u == 0x2D : (0x30...0x39).contains(u)) { return false }
        let y = Int(text.prefix(4))!, m = Int(text.dropFirst(5).prefix(2))!, d = Int(text.suffix(2))!
        let leap = y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)
        let days = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        return y >= 100 && (1...12).contains(m) && (1...days[m - 1]).contains(d)
    }

    /// The web's `text(x, max)`: a string cut to `max` UTF-16 units, or "".
    static func text(_ x: Raw?, _ max: Int) -> String {
        x?.stringValue.map { slice($0, max) } ?? ""
    }

    /// The first `max` UTF-16 units, as JavaScript's `slice(0, max)` (a split surrogate pair is dropped).
    static func slice(_ s: String, _ max: Int) -> String {
        guard s.utf16.count > max else { return s }
        return String(s[..<s.utf16.index(s.startIndex, offsetBy: max)])
    }

    /// JavaScript's `Number(x)`, for the fields the web reads that way.
    private static func jsNumber(_ x: Raw?) -> Double {
        switch x {
        case .number(let n)?: n
        case .bool(let b)?: b ? 1 : 0
        case .null?: 0
        case .string(let s)?:
            Utils.trim(s).isEmpty ? 0 : Double(Utils.trim(s)) ?? .nan
        case .array(let a)?:
            a.isEmpty ? 0 : a.count == 1 && (a[0].numberValue != nil || a[0].stringValue != nil) ? jsNumber(a[0]) : .nan
        case .object?, nil: .nan
        }
    }

    /// `Number(x) || 0`.
    private static func orZero(_ x: Raw?) -> Double {
        let n = jsNumber(x)
        return n.isFinite ? n : 0
    }

    /// The web's `optional(x, ok)`: absent is fine (nil inside); present must read.
    private static func optional<T>(_ x: Raw?, _ read: (Raw) -> T?) -> T?? {
        guard let x else { return .some(nil) }
        return read(x).map { .some($0) }
    }

    private static func entries<T>(_ x: Raw?, _ read: (Raw) -> T?) -> [String: T] {
        (x?.fields ?? [:]).compactMapValues(read)
    }

    private static func readVerdict(_ x: Raw?) -> Drill.Verdict? {
        x?.stringValue.flatMap(Drill.Verdict.init(rawValue:))
    }

    private static func readDelivery(_ x: Raw) -> Drill.Delivery? {
        x.stringValue.flatMap(Drill.Delivery.init(rawValue:))
    }

    private static func readGameResult(_ x: Raw) -> GameResult? {
        guard let at = x["at"]?.numberValue, let solved = x["solved"]?.boolValue,
              let mistakes = x["mistakes"]?.numberValue, mistakes >= 0, let n = Int(exactly: mistakes)
        else { return nil }
        return GameResult(at: at, solved: solved, mistakes: n)
    }

    /// Badge ids are slugs: the web's `/^[a-z0-9-]{1,80}$/`.
    static func isBadgeID(_ id: String) -> Bool {
        (1...80).contains(id.utf8.count) && id.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }
    }

    /// Game keys are "<game>:<YYYY-MM-DD>": the web's `/^[a-z][a-z-]{0,30}:[\d-]{10}$/` and a real date.
    static func isGameKey(_ key: String) -> Bool {
        guard let colon = key.lastIndex(of: ":") else { return false }
        let game = Array(key[..<colon].utf8)
        return (1...31).contains(game.count) && (97...122).contains(game[0])
            && game.allSatisfy { (97...122).contains($0) || $0 == 45 } && isDay(String(key[key.index(after: colon)...]))
    }

    private static func readAttempt(_ x: Raw) -> Attempt? {
        guard let at = x["at"]?.numberValue,
              let verdict = readVerdict(x["verdict"]),
              let points = x["points"]?.list({ $0.stringValue.flatMap(Drill.PointResult.init(rawValue:)) }),
              let helped = optional(x["helped"], { $0.boolValue }),
              let hinted = optional(x["hinted"], { $0.boolValue }),
              let wording = optional(x["wording"], { $0.stringValue }),
              let takeaway = optional(x["takeaway"], { $0.stringValue }),
              let delivery = optional(x["delivery"], readDelivery),
              let from = optional(x["from"], { $0.stringValue })
        else { return nil }
        return Attempt(
            at: at, verdict: verdict, points: points, helped: helped, hinted: hinted, wording: wording, takeaway: takeaway,
            delivery: delivery, from: from
        )
    }

    private static func readDrill(_ x: Raw) -> DrillRecord? {
        guard let verdict = readVerdict(x["verdict"]),
              let at = x["at"]?.numberValue,
              let asked = optional(x["asked"], { $0.strings }),
              let attempts = optional(x["attempts"], { $0.list(readAttempt) })
        else { return nil }
        return DrillRecord(verdict: verdict, at: at, asked: asked, attempts: attempts)
    }

    private static func readSessionMark(_ x: Raw) -> SessionMark? {
        guard let status = x["status"]?.stringValue.flatMap(Syllabus.SessionStatus.init(rawValue:)),
              let at = x["at"]?.numberValue
        else { return nil }
        return SessionMark(status: status, at: at)
    }

    private static func readMessage(_ x: Raw) -> Message? {
        guard let from = x["from"]?.stringValue.flatMap(Speaker.init(rawValue:)), let text = x["text"]?.stringValue else { return nil }
        return Message(from: from, text: text)
    }

    private static func readConversation(_ x: Raw) -> Conversation? {
        let origin: Conversation.Origin? =
            switch x["origin"]?["kind"]?.stringValue {
            case "session"?: Conversation.Origin.session
            case "focus"?: x["origin"]?["concept"]?.stringValue.map { Conversation.Origin.focus(concept: $0) }
            case "drill"?: x["origin"]?["number"]?.stringValue.map { Conversation.Origin.drill(number: $0) }
            default: nil
            }
        let current: String?? =
            switch x["current"] {
            case .null?: .some(nil)
            case .string(let s)?: .some(s)
            default: nil
            }
        guard let id = x["id"]?.stringValue,
              let lessonId = x["lessonId"]?.stringValue,
              let startedAt = x["startedAt"]?.numberValue,
              let updatedAt = x["updatedAt"]?.numberValue,
              let origin,
              let messages = x["messages"]?.list(readMessage),
              let current,
              let covered = x["covered"]?.strings
        else { return nil }
        return Conversation(
            id: id, lessonId: lessonId, startedAt: startedAt, updatedAt: updatedAt, origin: origin,
            messages: messages, current: current, covered: covered
        )
    }

    private static func readSetupTurn(_ x: Raw) -> SetupTurn? {
        switch x["from"]?.stringValue {
        case "student"?:
            return x["text"]?.stringValue.map { SetupTurn.student(text: $0) }
        case "agent"?:
            guard let text = optional(x["text"], { $0.stringValue }),
                  let bold = optional(x["bold"], { $0.stringValue }),
                  let after = optional(x["after"], { $0.stringValue })
            else { return nil }
            return .agent(text: text, bold: bold, after: after)
        case "answered"?:
            guard let question = x["question"]?.stringValue,
                  let answer = x["answer"]?.stringValue,
                  let skipped = optional(x["skipped"], { $0.boolValue })
            else { return nil }
            return .answered(question: question, answer: answer, skipped: skipped)
        default:
            return nil
        }
    }

    private static func readMockAnswer(_ x: Raw) -> MockAnswer? {
        guard let number = x["number"]?.stringValue,
              let asked = x["asked"]?.stringValue,
              let score = x["score"]?.numberValue, score >= 0, score <= 10,
              let takeaway = x["takeaway"]?.stringValue,
              let delivery = optional(x["delivery"], readDelivery)
        else { return nil }
        return MockAnswer(number: number, asked: asked, score: score, takeaway: takeaway, delivery: delivery)
    }

    private static func readMock(_ x: Raw) -> MockInterview? {
        let setup = x["setup"]
        guard let id = x["id"]?.stringValue,
              let role = x["role"]?.stringValue,
              let startedAt = x["startedAt"]?.numberValue,
              let updatedAt = x["updatedAt"]?.numberValue,
              let done = x["done"]?.boolValue,
              let target = x["target"]?.stringValue,
              let mix = setup?["mix"]?.stringValue,
              let source = setup?["source"]?.stringValue,
              let difficulty = setup?["difficulty"]?.stringValue,
              let length = setup?["length"]?.stringValue,
              let topics = setup?["topics"]?.strings,
              let format = optional(setup?["format"], { $0.stringValue.flatMap(MockInterview.Setup.Format.init(rawValue:)) }),
              let from = optional(setup?["from"], { $0.stringValue }),
              let list = optional(setup?["list"], { l -> MockInterview.MockList? in
                  guard let name = l["name"]?.stringValue, let numbers = l["numbers"]?.strings else { return nil }
                  return MockInterview.MockList(name: name, numbers: numbers)
              }),
              let setupTurns = optional(x["setupTurns"], { $0.list(readSetupTurn) }),
              let current = optional(x["current"], { c -> MockInterview.Current? in
                  guard let number = c["number"]?.stringValue, let asked = c["asked"]?.stringValue, let followUp = c["followUp"]?.boolValue,
                        let at = optional(c["at"], { $0.numberValue })
                  else { return nil }
                  return MockInterview.Current(number: number, asked: asked, followUp: followUp, at: at)
              }),
              let rounds = x["rounds"]?.list({ r -> MockInterview.Round? in
                  guard let turns = r["turns"]?.list(readMessage), let answers = r["answers"]?.list(readMockAnswer)
                  else { return nil }
                  return MockInterview.Round(turns: turns, answers: answers)
              }),
              let summary = optional(x["summary"], { s -> MockInterview.Summary? in
                  guard let overall = s["overall"]?.stringValue, let strengths = s["strengths"]?.strings,
                        let improve = s["improve"]?.strings
                  else { return nil }
                  return MockInterview.Summary(overall: overall, strengths: strengths, improve: improve)
              })
        else { return nil }
        return MockInterview(
            id: id, role: role,
            setup: .init(
                mix: mix, topics: topics, source: source, difficulty: difficulty, length: length,
                // The web doesn't check these: a value of another type is left out, the mock kept.
                count: setup?["count"]?.numberValue, whole: setup?["whole"]?.boolValue,
                format: format, from: from, list: list
            ),
            setupTurns: setupTurns, startedAt: startedAt, updatedAt: updatedAt, done: done, current: current,
            target: target, rounds: rounds, summary: summary
        )
    }

    private static func readPlacement(_ x: Raw) -> Placement? {
        guard let role = x["role"]?.stringValue,
              let items = x["items"]?.strings,
              let startedAt = x["startedAt"]?.numberValue,
              let finishedAt = optional(x["finishedAt"], { $0.numberValue }),
              let rules = x["byRules"]?.numberValue, rules >= 0, let byRules = Int(exactly: rules)
        else { return nil }
        return Placement(role: role, items: items, startedAt: startedAt, finishedAt: finishedAt, byRules: byRules)
    }

    /// YYYY-MM-DD that JavaScript's `Date.parse` reads: month 01–12, day 01–31.
    static func isDay(_ x: String) -> Bool {
        let c = Array(x.utf8)
        guard c.count == 10, c[4] == UInt8(ascii: "-"), c[7] == UInt8(ascii: "-"),
              c.indices.allSatisfy({ $0 == 4 || $0 == 7 || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(c[$0]) })
        else { return false }
        let month = Int(x.dropFirst(5).prefix(2))!, day = Int(x.dropFirst(8))!
        return (1...12).contains(month) && (1...31).contains(day)
    }

    private static func readStudyPlan(_ x: Raw) -> StudyPlan? {
        guard let role = x["role"]?.stringValue,
              let interviewDate = x["interviewDate"]?.stringValue, isDay(interviewDate),
              let weeklyGoal = x["weeklyGoal"]?.numberValue,
              let start = x["start"]?.stringValue, isDay(start),
              let createdAt = x["createdAt"]?.numberValue,
              let by = x["by"]?.stringValue.flatMap(StudyPlan.By.init(rawValue:)),
              let summary = x["summary"]?.stringValue,
              let weeks = x["weeks"]?.list({ w -> PlanSchema.PlanWeek? in
                  guard let focus = w["focus"]?.stringValue, let sessions = w["sessions"]?.strings,
                        let questions = w["questions"]?.strings,
                        // Plans saved before mocks were scheduled have none.
                        let mocks = optional(w["mocks"], { $0.list { $0.stringValue.flatMap { PlanSchema.PLAN_MOCKS.contains($0) ? $0 : nil } } })
                  else { return nil }
                  return PlanSchema.PlanWeek(focus: focus, sessions: sessions, questions: questions, mocks: mocks ?? [])
              }),
              !weeks.isEmpty
        else { return nil }
        return StudyPlan(
            summary: summary, weeks: weeks, role: role, interviewDate: interviewDate, weeklyGoal: weeklyGoal,
            start: start, createdAt: createdAt, by: by
        )
    }

    /// "my-" and ASCII digits, as the web's `/^my-\d+$/`.
    private static func isOwnID(_ id: String) -> Bool {
        let digits = id.utf8.dropFirst(3)
        return id.hasPrefix("my-") && !digits.isEmpty && digits.allSatisfy { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) }
    }

    /// Own questions: an "my-N" key matching the id, the wording (cut to 500, trimmed) and a
    /// difficulty required; answer cut to 8,000; up to 5 key points, each cut to 200 and trimmed,
    /// empty ones dropped; a topic only when it's one of `topics`; the number always from the id.
    static func readMine(_ x: Raw?, topics: Set<String>?) -> [String: MyQuestion] {
        var out: [String: MyQuestion] = [:]
        for (id, m) in x?.fields ?? [:] {
            let q = Utils.trim(text(m["q"], LIMITS.prompt))
            guard isOwnID(id), m["id"]?.stringValue == id, !q.isEmpty,
                  let difficulty = m["difficulty"]?.stringValue.flatMap(Difficulty.init(rawValue:))
            else { continue }
            let topic = m["topic"]?.stringValue.flatMap { t in (topics?.contains(t) ?? !t.isEmpty) ? t : nil }
            out[id] = MyQuestion(
                id: id,
                number: "MY-\(id.dropFirst(3))",
                q: q,
                a: text(m["a"], LIMITS.answer),
                keyPoints: Array((m["keyPoints"]?.arrayValue ?? []).map { Utils.trim(text($0, LIMITS.point)) }
                    .filter { !$0.isEmpty }.prefix(LIMITS.keyPoints)),
                difficulty: difficulty,
                topic: topic,
                at: orZero(m["at"])
            )
        }
        return out
    }

    /// Notes cut to 2,000; blank ones dropped.
    private static func readNotes(_ x: Raw?) -> [String: String] {
        entries(x) { n in
            let note = text(n, LIMITS.note)
            return Utils.trim(note).isEmpty ? nil : note
        }
    }

    /// Sets: the key matching the id, a name (cut to 60, trimmed), an items array (strings only,
    /// duplicates dropped, first kept); `by` only when "ai".
    static func readSets(_ x: Raw?) -> [String: StudySet] {
        var out: [String: StudySet] = [:]
        for (id, s) in x?.fields ?? [:] {
            let name = Utils.trim(text(s["name"], LIMITS.name))
            guard s["id"]?.stringValue == id, !name.isEmpty, let items = s["items"]?.arrayValue else { continue }
            var seen = Set<String>()
            out[id] = StudySet(
                id: id,
                name: name,
                items: items.compactMap(\.stringValue).filter { seen.insert($0).inserted },
                at: orZero(s["at"]),
                by: s["by"]?.stringValue == "ai" ? .ai : nil
            )
        }
        return out
    }

    /// The log's well-formed entries (a time, a known type, an id; ids cut to 80), the last 500.
    private static func readLog(_ x: Raw?) -> [Activity] {
        let kept = (x?.arrayValue ?? []).compactMap { e -> Activity? in
            guard let type = e["type"]?.stringValue.flatMap(ActivityType.init(rawValue:)) else { return nil }
            return activity(at: jsNumber(e["at"]), type, text(e["id"], 80), set: text(e["set"], 80))
        }
        return Array(kept.suffix(KEEP_LOG))
    }
}
