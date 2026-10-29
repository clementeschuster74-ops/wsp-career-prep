import Foundation

/// The study plan's contract (src/data/planSchema.ts): the request the app sends `/api/plan` (with
/// the student model beside it, see `Plan.Builder`) and the check every plan must pass, whether
/// DeepSeek or the rules (Plan.swift) made it. Pure functions only. JSON values are read as
/// `Progress.Raw`, the way the web reads `unknown`.
enum PlanSchema {
    static let WEEKLY_GOALS = [5, 10, 15, 20, 25, 30, 40, 50]
    private static let MAX_WEEKS = 12

    enum TestResult: String, Codable, CaseIterable, Hashable, Sendable {
        case right, partly, wrong
    }

    /// The path's stages a plan schedules (data/path.ts). The fifth, mock interviews, is `mocks`.
    enum PlanStage: String, Codable, CaseIterable, Hashable, Sendable {
        case story, core, depth, stories
    }

    static let PLAN_STAGES = PlanStage.allCases

    struct PlanRequest: Codable, Hashable, Sendable {
        /// How a topic went on the placement test.
        struct Topic: Codable, Hashable, Sendable {
            var topic: String
            var right: Int
            var partly: Int
            var wrong: Int
            var stopped: Bool
        }

        /// A path question still to do, in the stage it belongs to (a story or stories question
        /// until Nailed It, a core or depth one until 8+).
        struct Question: Codable, Hashable, Sendable {
            var number: String
            var topic: String
            var stage: PlanStage
            var difficulty: Difficulty
            var test: TestResult?
            var score: Int?

            private enum CodingKeys: String, CodingKey {
                case number, topic, stage, difficulty, test, score
            }

            /// `test` and `score` are sent as null when absent: the server wants every key.
            func encode(to encoder: any Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(number, forKey: .number)
                try c.encode(topic, forKey: .topic)
                try c.encode(stage, forKey: .stage)
                try c.encode(difficulty, forKey: .difficulty)
                try c.encode(test, forKey: .test)
                try c.encode(score, forKey: .score)
            }
        }

        /// A study session that teaches weak concepts (`weak`: those concepts' titles).
        struct Session: Codable, Hashable, Sendable {
            var id: String
            var title: String
            var topic: String
            var weak: [String]
        }

        var role: String
        /// The student's local date, and their interview's, as YYYY-MM-DD.
        var today: String
        var interviewDate: String
        /// The bank the interview is with, or "" when not given.
        var bank: String
        var weeklyGoal: Int
        /// In the role's order (most important first).
        var topics: [Topic]
        var questions: [Question]
        /// The mock interviews not yet passed (`PLAN_MOCKS` kinds).
        var mocks: [String]
        var sessions: [Session]
    }

    /// The mock interview kinds, as `Behavioral.MOCKS` (a test keeps them equal).
    static let PLAN_MOCKS = ["behavioral", "technical", "final"]

    /// The most sessions in a week, and what each week keeps of the goal for questions (mocks count
    /// for neither).
    static let WEEK_SESSIONS = 2
    static func weekQuestions(_ weeklyGoal: Int) -> Int { weeklyGoal - WEEK_SESSIONS }

    struct PlanWeek: Codable, Hashable, Sendable {
        var focus: String
        var sessions: [String]
        var questions: [String]
        /// Plans saved before mocks were scheduled have none.
        var mocks: [String] = []

        init(focus: String, sessions: [String], questions: [String], mocks: [String] = []) {
            self.focus = focus
            self.sessions = sessions
            self.questions = questions
            self.mocks = mocks
        }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            focus = try c.decode(String.self, forKey: .focus)
            sessions = try c.decode([String].self, forKey: .sessions)
            questions = try c.decode([String].self, forKey: .questions)
            mocks = try c.decodeIfPresent([String].self, forKey: .mocks) ?? []
        }
    }

    struct PlanReply: Codable, Hashable, Sendable {
        var summary: String
        var weeks: [PlanWeek]
    }

    /// One week per 7 days left, at least 1 (interview this week) and at most 12. Dates are
    /// YYYY-MM-DD; one that can't be read counts as this week.
    static func weeksUntil(_ today: String, _ interviewDate: String) -> Int {
        guard let from = dayNumber(today), let to = dayNumber(interviewDate) else { return 1 }
        let weeks = Int((Double(to - from) / 7).rounded(.up))
        return min(MAX_WEEKS, max(1, weeks))
    }

    /// The request, if the server will take it: well formed, the interview no earlier than today
    /// and within two years.
    static func checkRequest(_ req: PlanRequest) -> PlanRequest? {
        guard requestShape(Progress.raw(req)),
              let from = dayNumber(req.today), let to = dayNumber(req.interviewDate)
        else { return nil }
        return (0...730).contains(to - from) ? req : nil
    }

    /// A plan for this request, if it keeps every rule: one week per 7 days left; IDs and mocks only
    /// from the request, none twice; each week within its 2 sessions and the goal's questions;
    /// something to do. The path's order: every Your Story question in week 1 or 2; no often-asked
    /// (depth) question in a week before a core or missed one; the behavioral mock no earlier than
    /// the last week with a story, the technical mock none earlier than the last with a core
    /// question, and the final round only in the last week.
    static func checkPlan(_ raw: Progress.Raw, _ req: PlanRequest) -> PlanReply? {
        let isString: Check = { $0.stringValue != nil }
        let weekShape = exact([
            "focus": text(80),
            "sessions": listOf(WEEK_SESSIONS, isString),
            "questions": listOf(weekQuestions(req.weeklyGoal), isString),
            "mocks": listOf(PLAN_MOCKS.count, mockKind),
        ])
        guard exact(["summary": text(400), "weeks": listOf(MAX_WEEKS, weekShape)])(raw),
              let summary = raw["summary"]?.stringValue,
              let weeks = raw["weeks"]?.list({ w -> PlanWeek? in
                  guard let focus = w["focus"]?.stringValue, let sessions = w["sessions"]?.strings,
                        let questions = w["questions"]?.strings, let mocks = w["mocks"]?.strings
                  else { return nil }
                  return PlanWeek(focus: focus, sessions: sessions, questions: questions, mocks: mocks)
              })
        else { return nil }
        return keepsRules(PlanReply(summary: summary, weeks: weeks), req)
    }

    /// The same check on a plan already in hand (the rule-based one), read as its JSON.
    static func checkPlan(_ plan: PlanReply, _ req: PlanRequest) -> PlanReply? {
        checkPlan(Progress.raw(plan), req)
    }

    private static func keepsRules(_ plan: PlanReply, _ req: PlanRequest) -> PlanReply? {
        guard plan.weeks.count == weeksUntil(req.today, req.interviewDate) else { return nil }
        let last = plan.weeks.count - 1
        let asked = Dictionary(req.questions.map { ($0.number, $0) }, uniquingKeysWith: { _, last in last })
        let sessions = Set(req.sessions.map(\.id))
        let mocks = Set(req.mocks)
        var seen = Set<String>()
        // The last week holding a question that `is` true for, or -1.
        func lastWeek(_ match: (PlanRequest.Question) -> Bool) -> Int {
            plan.weeks.indices.reduce(-1) { at, i in
                plan.weeks[i].questions.contains { asked[$0].map(match) ?? false } ? i : at
            }
        }
        for w in plan.weeks {
            for (ids, allowed) in [(w.sessions, sessions), (w.questions, Set(asked.keys)), (w.mocks, mocks)] {
                for id in ids {
                    guard allowed.contains(id), seen.insert(id).inserted else { return nil }
                }
            }
        }
        func missed(_ q: PlanRequest.Question) -> Bool { q.test == .wrong || q.test == .partly }
        let lastFirst = lastWeek { $0.stage == .core || missed($0) }
        let lastBehavioral = lastWeek { $0.stage == .story || $0.stage == .stories }
        let lastCore = lastWeek { $0.stage == .core }
        for (i, w) in plan.weeks.enumerated() {
            for n in w.questions {
                guard let q = asked[n] else { return nil }
                if q.stage == .story && i > 1 { return nil }
                if q.stage == .depth && !missed(q) && i < lastFirst { return nil }
            }
            for k in w.mocks
            where (k == "behavioral" && i < lastBehavioral) || (k == "technical" && i < lastCore) || (k == "final" && i < last) {
                return nil
            }
        }
        return seen.isEmpty ? nil : plan
    }

    // MARK: Shapes

    private typealias Check = (Progress.Raw) -> Bool

    /// A string, already trimmed (JavaScript's `trim`), 1 to `max` UTF-16 units.
    private static func text(_ max: Int) -> Check {
        { v in
            guard let s = v.stringValue else { return false }
            let n = s.utf16.count
            return n > 0 && n <= max && Utils.trim(s).unicodeScalars.count == s.unicodeScalars.count
        }
    }

    private static func mockKind(_ v: Progress.Raw) -> Bool { v.stringValue.map { PLAN_MOCKS.contains($0) } ?? false }

    /// A whole number from 0 to 100.
    private static func count(_ v: Progress.Raw) -> Bool {
        guard let n = v.numberValue else { return false }
        return n == n.rounded() && n >= 0 && n <= 100
    }

    private static func listOf(_ max: Int, _ item: @escaping Check) -> Check {
        { v in
            guard let a = v.arrayValue else { return false }
            return a.count <= max && a.allSatisfy(item)
        }
    }

    /// Exactly these keys, each passing its check.
    private static func exact(_ shape: [String: Check]) -> Check {
        { v in
            guard case .object(let o) = v else { return false }
            return o.count == shape.count && shape.allSatisfy { entry in o[entry.key].map(entry.value) ?? false }
        }
    }

    private static func requestShape(_ raw: Progress.Raw) -> Bool {
        let date: Check = { $0.stringValue.map(isDate) ?? false }
        let topic = exact([
            "topic": text(60),
            "right": count,
            "partly": count,
            "wrong": count,
            "stopped": { $0.boolValue != nil },
        ])
        let question = exact([
            "number": { $0.stringValue.map(isQuestionNumber) ?? false },
            "topic": text(60),
            "stage": { $0.stringValue.flatMap(PlanStage.init(rawValue:)) != nil },
            "difficulty": { $0.stringValue.flatMap(Difficulty.init(rawValue:)) != nil },
            "test": { $0 == .null || $0.stringValue.flatMap(TestResult.init(rawValue:)) != nil },
            "score": { $0 == .null || (count($0) && ($0.numberValue ?? 0) <= 10) },
        ])
        let session = exact([
            "id": { $0.stringValue.map(isSessionID) ?? false },
            "title": text(120),
            "topic": text(60),
            "weak": listOf(20, text(120)),
        ])
        return exact([
            "role": text(60),
            "today": date,
            "interviewDate": date,
            "bank": { v in
                guard let s = v.stringValue else { return false }
                return s.utf16.count <= 60 && Utils.trim(s).unicodeScalars.count == s.unicodeScalars.count
            },
            "weeklyGoal": { v in v.numberValue.map { n in WEEKLY_GOALS.contains { Double($0) == n } } ?? false },
            "topics": listOf(12, topic),
            "questions": listOf(600, question),
            "mocks": listOf(PLAN_MOCKS.count, mockKind),
            "sessions": listOf(120, session),
        ])(raw)
    }

    // MARK: Formats (ASCII, as the web's regular expressions)

    /// /^\d{4}-\d{2}-\d{2}$/. Every such date reads, so the web's NaN check never fails.
    private static func isDate(_ s: String) -> Bool {
        let c = Array(s.utf8)
        return c.count == 10 && c.indices.allSatisfy { i in
            i == 4 || i == 7 ? c[i] == UInt8(ascii: "-") : isDigit(c[i])
        }
    }

    /// /^[A-Z]+-\d{1,4}$/, like "ACC-12".
    private static func isQuestionNumber(_ s: String) -> Bool {
        let parts = s.split(separator: "-", omittingEmptySubsequences: false)
        return parts.count == 2 && isLetters(parts[0], UInt8(ascii: "A")...UInt8(ascii: "Z"))
            && isDigits(parts[1], 1...4)
    }

    /// /^[a-z0-9]+(-[a-z0-9]+)*-\d{1,3}$/, like "acc-fs-1" or "fm-3s-2".
    private static func isSessionID(_ s: String) -> Bool {
        let parts = s.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count >= 2, let last = parts.last else { return false }
        return isDigits(last, 1...3)
            && parts.dropLast().allSatisfy { part in
                !part.utf8.isEmpty && part.utf8.allSatisfy { isDigit($0) || (UInt8(ascii: "a")...UInt8(ascii: "z")).contains($0) }
            }
    }

    private static func isDigit(_ b: UInt8) -> Bool {
        (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(b)
    }

    private static func isDigits(_ s: Substring, _ length: ClosedRange<Int>) -> Bool {
        length.contains(s.utf8.count) && s.utf8.allSatisfy(isDigit)
    }

    private static func isLetters(_ s: Substring, _ letters: ClosedRange<UInt8>) -> Bool {
        !s.utf8.isEmpty && s.utf8.allSatisfy { letters.contains($0) }
    }

    // MARK: Days

    /// `Date.UTC(y, m - 1, d) / 86_400_000` for "y-m-d": days since 1970, with JavaScript's rules
    /// (years 0–99 are 1900–1999; month 13 or day 32 roll into the next month or year).
    private static func dayNumber(_ date: String) -> Int? {
        let parts = date.split(separator: "-", omittingEmptySubsequences: false).prefix(3).map { Int($0) }
        guard parts.count == 3, let y = parts[0], let m = parts[1], let d = parts[2] else { return nil }
        let year = (0...99).contains(y) ? 1900 + y : y
        let month = m - 1
        let carry = month >= 0 ? month / 12 : (month - 11) / 12
        return daysFromCivil(year + carry, month - carry * 12 + 1, 1) + d - 1
    }

    /// Days since 1970-01-01 of a proleptic Gregorian date (month 1–12), Howard Hinnant's algorithm.
    private static func daysFromCivil(_ year: Int, _ month: Int, _ day: Int) -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * ((month + 9) % 12) + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }
}
