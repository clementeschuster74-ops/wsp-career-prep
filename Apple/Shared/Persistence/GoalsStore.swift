import Foundation
import Observation

/// src/lib/goals.ts. The student's own targets: the date of their interview (or none), the bank
/// it's with ("" when not given; the planner tailors to it), and how much they mean to practice each
/// week (questions answered plus concepts studied). One copy for the whole app, so Progress, the
/// plan, Welcome and More follow a change at once (Observation re-renders whoever reads `goals`).
///
/// Saved to UserDefaults under the web's key `goals`, as the web's JSON text
/// (`{"interviewDate":"2026-10-14"|null,"bank":"…","weeklyGoal":20}`). A saved value is checked as
/// the web checks it (P-30): a date not shaped `YYYY-MM-DD` reads as none, the bank is trimmed and
/// cut to 60 characters, a weekly goal other than 10, 20, 30 or 50 reads as 20, and text that isn't
/// JSON reads as the defaults. With no defaults (previews) the goals still apply for this run, as
/// the web's do when storage is blocked.
@MainActor @Observable final class GoalsStore {
    static let shared = GoalsStore(defaults: StoreFiles.defaults)

    /// goals.ts `Goals`. Written with the web's keys, the date as `null` when there is none.
    struct Goals: Encodable, Hashable, Sendable {
        var interviewDate: String?
        var bank: String
        var weeklyGoal: Int

        private enum CodingKeys: String, CodingKey {
            case interviewDate, bank, weeklyGoal
        }

        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(interviewDate, forKey: .interviewDate)
            try c.encode(bank, forKey: .bank)
            try c.encode(weeklyGoal, forKey: .weeklyGoal)
        }
    }

    nonisolated static let MAX_BANK = 60
    nonisolated static let WEEKLY_GOALS = PlanSchema.WEEKLY_GOALS
    nonisolated static let KEY = "goals"
    nonisolated static let DEFAULT = Goals(interviewDate: nil, bank: "", weeklyGoal: 20)

    /// goals.ts `currentGoals()` / `useGoals()`.
    private(set) var goals: Goals

    /// nil keeps everything in memory (previews).
    private let defaults: UserDefaults?

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        goals = Self.read(defaults?.string(forKey: Self.KEY))
    }

    /// Replaces the goals and saves them as given, as the web does; the saved value is checked when
    /// it's read back.
    func setGoals(_ next: Goals) {
        goals = next
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        guard let data = try? encoder.encode(goals) else { return }
        defaults?.set(String(decoding: data, as: UTF8.self), forKey: Self.KEY)
    }

    // MARK: Reading a saved value

    /// goals.ts `load()`: the saved JSON text, checked field by field; anything unreadable is the default.
    nonisolated static func read(_ text: String?) -> Goals {
        guard let text, let saved = Progress.parse(Data(text.utf8)) else { return DEFAULT }
        return Goals(
            interviewDate: saved["interviewDate"]?.stringValue.flatMap { validDate($0) },
            bank: saved["bank"]?.stringValue.map { validBank($0) } ?? "",
            weeklyGoal: saved["weeklyGoal"]?.numberValue.flatMap { validGoal($0) } ?? DEFAULT.weeklyGoal
        )
    }

    /// The date when it matches `/^\d{4}-\d{2}-\d{2}$/` (ASCII digits; the day itself isn't checked,
    /// as on the web).
    private nonisolated static func validDate(_ date: String) -> String? {
        let units = Array(date.utf16)
        guard units.count == 10 else { return nil }
        for (i, u) in units.enumerated() {
            let ok = i == 4 || i == 7 ? u == 0x2D : (0x30...0x39).contains(u)
            if !ok { return nil }
        }
        return date
    }

    /// Trimmed as JavaScript trims, then cut to `MAX_BANK` UTF-16 units as `slice` does.
    private nonisolated static func validBank(_ bank: String) -> String {
        Progress.slice(Utils.trim(bank), MAX_BANK)
    }

    /// One of `WEEKLY_GOALS`, or nil.
    private nonisolated static func validGoal(_ goal: Double) -> Int? {
        WEEKLY_GOALS.first { Double($0) == goal }
    }

    // MARK: The interview date

    /// Whole days from today until the interview: 0 on the day, negative once it's passed. `date` is
    /// `YYYY-MM-DD`, read as midnight where the student is; `now` is milliseconds since 1970.
    nonisolated static func daysUntil(_ date: String, _ now: Double = Progress.now()) -> Int {
        let calendar = localCalendar()
        let start = calendar.startOfDay(for: Date(timeIntervalSince1970: now / 1000))
        let ms = localDate(date, calendar).timeIntervalSince(start) * 1000
        // Math.round: halves round up, also below zero. A DST day is never half a day off.
        return Int((ms / 86_400_000 + 0.5).rounded(.down))
    }

    /// The interview as one line: where, how soon and when (or that it has passed).
    nonisolated static func interviewLine(_ date: String, _ bank: String, _ now: Double = Progress.now()) -> String {
        let days = daysUntil(date, now)
        let calendar = localCalendar()
        // toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric' }): "Wed, Oct 14".
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEE, MMM d"
        let when = formatter.string(from: localDate(date, calendar))
        let at = bank.isEmpty ? "" : " at \(bank)"
        if days > 1 { return "Interview\(at) in \(days) days · \(when)" }
        if days == 1 { return "Interview\(at) tomorrow · \(when)" }
        if days == 0 { return "Interview today. Good luck." }
        return "Your interview on \(when) has passed. Update the date."
    }

    /// The interview's day, short, for the end of Home's road: "Oct 31".
    nonisolated static func interviewDay(_ date: String) -> String {
        let calendar = localCalendar()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "MMM d"
        return formatter.string(from: localDate(date, calendar))
    }

    /// The Gregorian calendar where the student is, as JavaScript's `Date` uses.
    private nonisolated static func localCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// `new Date(y, m - 1, d)`: local midnight; an out-of-range month or day rolls over, and a year
    /// from 0 to 99 means 1900 to 1999, as there.
    private nonisolated static func localDate(_ date: String, _ calendar: Calendar) -> Date {
        let parts = date.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) ?? 0 }
        let y = parts.first ?? 0
        let year = (0...99).contains(y) ? 1900 + y : y
        let first = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? .distantPast
        let month = calendar.date(byAdding: .month, value: (parts.count > 1 ? parts[1] : 0) - 1, to: first) ?? first
        return calendar.date(byAdding: .day, value: (parts.count > 2 ? parts[2] : 0) - 1, to: month) ?? month
    }
}
