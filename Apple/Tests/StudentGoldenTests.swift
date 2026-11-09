import Foundation
import Testing
@testable import WSPPrep

/// Student (src/lib/student.ts) against the web code's outputs (wave1-student.json): initials of
/// edge names, the saved-day pattern, and the joined month as `new Date(y, m - 1)` formats it in
/// every zone the generator ran in (it reads the same everywhere).
struct StudentGoldenTests {
    struct Golden: Decodable {
        /// [name, profileName].
        let profileName: [[String]]
        /// [name, initials].
        let initials: [[String]]
        /// [day, matches].
        let isDay: [[WSPPrep.Progress.Raw]]
        /// Time zone → [day, month].
        let joinedMonth: [String: [[String]]]
    }

    @Test func matchesTheWeb() throws {
        let golden = try Wave1Goldens.load(Golden.self, "student")
        for pair in golden.profileName {
            #expect(Student.profileName(pair[0]) == pair[1], "\(pair[0].debugDescription)")
        }
        for pair in golden.initials {
            #expect(Wave1Goldens.same(Student.initials(pair[0]), pair[1]), "\(pair[0].debugDescription)")
        }
        for row in golden.isDay {
            let day = try #require(row[0].stringValue)
            #expect(Student.isDay(day) == row[1].boolValue, "\(day.debugDescription)")
        }
        #expect(golden.joinedMonth.count > 10)
        for (zone, rows) in golden.joinedMonth {
            for pair in rows {
                #expect(Student.joinedMonth(pair[0]) == pair[1], "\(pair[0]) in \(zone)")
            }
        }
    }
}
