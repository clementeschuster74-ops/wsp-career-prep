import Foundation
import Testing
@testable import WSPPrep

/// Student against src/lib/student.ts (no web test of its own): the placeholder name, initials
/// (first code point of the first two space-separated words, upper-cased), and the joined month
/// read from or saved to UserDefaults `joined`. Each test uses its own UserDefaults suite.
@MainActor
struct StudentTests {
    private func withSuite(_ body: (UserDefaults) -> Void) {
        let name = "StudentTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        body(defaults)
    }

    @Test func placeholderWhenNoName() {
        #expect(Student.studentName("") == "John Doe")
        #expect(Student.studentName("Mary Ann") == "Mary Ann")
        #expect(Student.STUDENT_SCHOOL == "Wall Street Prep University")
    }

    @Test func initialsAsTheWeb() {
        #expect(Student.initials("John Doe") == "JD")
        #expect(Student.initials("mary ann lee") == "MA")
        #expect(Student.initials("  Clemente  ") == "C")
        #expect(Student.initials("") == "")
        #expect(Student.initials("ßen éa") == "SSÉ")
        #expect(Student.initials("E\u{301}mile Zola") == "EZ")
        #expect(Student.initials("👩‍👩‍👧 Lee") == "👩L")
    }

    @Test func dayPattern() {
        #expect(Student.isDay("2026-10-14"))
        #expect(!Student.isDay("2026-1-14"))
        #expect(!Student.isDay("2026-10-14T"))
        #expect(!Student.isDay("２026-10-14"))
        #expect(!Student.isDay(""))
    }

    @Test func joinedMonthLikeNewDate() {
        #expect(Student.joinedMonth("2026-10-14") == "Oct 2026")
        #expect(Student.joinedMonth("2025-09-01") == "Sep 2025")
        #expect(Student.joinedMonth("2026-13-01") == "Jan 2027")
        #expect(Student.joinedMonth("2026-00-01") == "Dec 2025")
        #expect(Student.joinedMonth("0099-05-01") == "May 1999")
        #expect(Student.joinedMonth("0000-00-01") == "Dec 1899")
    }

    @Test func savesTodayOnceThenKeepsIt() {
        withSuite { defaults in
            let first = Date(timeIntervalSince1970: 1_791_331_200) // 2026-10-07T00:00:00Z
            #expect(Student.joinedAt(defaults, now: first) == "2026-10-07")
            #expect(defaults.string(forKey: "joined") == "2026-10-07")
            #expect(Student.joinedAt(defaults, now: first.addingTimeInterval(86_400 * 60)) == "2026-10-07")
        }
    }

    @Test func replacesAnInvalidSavedValue() {
        withSuite { defaults in
            defaults.set("yesterday", forKey: "joined")
            let now = Date(timeIntervalSince1970: 1_791_331_200)
            #expect(Student.joinedAt(defaults, now: now) == "2026-10-07")
            #expect(defaults.string(forKey: "joined") == "2026-10-07")
        }
    }
}
