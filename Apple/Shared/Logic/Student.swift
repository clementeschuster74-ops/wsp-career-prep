import Foundation

/// src/lib/student.ts. The student: the name they gave on the welcome screen (a placeholder when
/// they skipped it), a placeholder school until sign-in carries their own, and when they joined:
/// their first launch on this device. Progress's greeting and the profile show them. There are no
/// accounts; all of this stays on the device.
enum Student {
    private static let PLACEHOLDER_NAME = "John Doe"
    static let STUDENT_SCHOOL = "Wall Street Prep University"

    /// The web's `useStudentName()`: read `LearnerStore.learner.name` in the view and pass it here.
    static func studentName(_ learnerName: String) -> String {
        learnerName.isEmpty ? PLACEHOLDER_NAME : learnerName
    }

    /// The first character (code point, as `Array.from(w)[0]`) of the first two words split on
    /// spaces, upper-cased: "Mary Ann Lee" → "MA".
    static func initials(_ name: String) -> String {
        var out = String.UnicodeScalarView()
        for word in name.unicodeScalars.split(separator: " ").prefix(2) {
            if let first = word.first { out.append(first) }
        }
        return String(out).uppercased()
    }

    /// The month they joined, as the web's `toLocaleDateString('en-US', { month: 'short',
    /// year: 'numeric' })`: "Oct 2026". Read once per launch, as the web reads it once per load.
    static let STUDENT_JOINED = joinedMonth(joinedAt(StoreFiles.defaults))

    private static let JOINED_KEY = "joined"

    /// The saved join date (`yyyy-MM-dd`), or today's UTC date (`toISOString().slice(0, 10)`),
    /// saved when nothing valid is.
    static func joinedAt(_ defaults: UserDefaults, now: Date = Date()) -> String {
        if let saved = defaults.string(forKey: JOINED_KEY), isDay(saved) { return saved }
        let today = now.formatted(.iso8601.year().month().day())
        defaults.set(today, forKey: JOINED_KEY)
        return today
    }

    /// `/^\d{4}-\d{2}-\d{2}$/` with JavaScript's ASCII `\d`.
    static func isDay(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        guard bytes.count == 10 else { return false }
        return bytes.indices.allSatisfy { i in
            i == 4 || i == 7 ? bytes[i] == 0x2D : (0x30...0x39).contains(bytes[i])
        }
    }

    private static let MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// "2026-10-14" → "Oct 2026". A month out of range rolls over as `new Date(y, m - 1)` does
    /// ("2026-13-01" → "Jan 2027", "2026-00-01" → "Dec 2025"), and a year under 100 reads as
    /// 1900 + year, as it does there ("0099-05-01" → "May 1999").
    static func joinedMonth(_ day: String) -> String {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return "" }
        let index = (parts[0] < 100 ? parts[0] + 1900 : parts[0]) * 12 + parts[1] - 1
        let year = index >= 0 ? index / 12 : (index - 11) / 12
        return "\(MONTHS[index - year * 12]) \(year)"
    }
}
