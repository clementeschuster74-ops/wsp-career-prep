import Foundation
import Testing
@testable import WSPPrep

/// The progress actions in Profile and settings (src/components/report/ProgressMenu.tsx). The web file has no tests and
/// `dateOf` isn't exported, so these pin its pure parts to what the web code gives: the backup's
/// file name (`toISOString().slice(0, 10)`, a UTC date), `dateOf` (outputs taken from Node with
/// `toLocaleDateString("en-US", { dateStyle: "medium" })` in UTC), the dialog lines, and a picked
/// file read as a backup or refused with the web's message. Foundation also has a `Progress`
/// (NSProgress), so the app's is written `WSPPrep.Progress` here.
struct ProgressActionsTests {
    @Test func fileNameUsesTheLocalDay() throws {
        // 11:59 pm on the 15th where the device is: still the 15th, whatever the zone.
        let late = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 15, hour: 23, minute: 59)))
        #expect(ProgressActions.fileStem(at: late) + ".json" == "wall-street-prep-interview-progress-2026-10-15.json")
    }

    @Test(arguments: [
        ("2026-10-15T12:34:56.789Z", "Oct 15, 2026"),
        ("2026-10-15T12:34:56Z", "Oct 15, 2026"),
        ("2026-10-15", "Oct 15, 2026"),
        ("2026-01-03T23:30:00.000+02:00", "Jan 3, 2026"),
        ("not a date", "an earlier date"),
        ("", "an earlier date"),
    ])
    func dateOfMatchesTheWeb(iso: String, expected: String) {
        let utc = TimeZone(identifier: "UTC")!
        #expect(ProgressActions.dateOf(iso, locale: Locale(identifier: "en_US"), timeZone: utc) == expected)
    }

    @Test func dialogLines() {
        #expect(ProgressActions.restoreMessage(savedAt: nil) == "It replaces the progress saved on this device.")
        #expect(ProgressActions.restoreMessage(savedAt: "garbage") == "It replaces the progress saved on this device with the backup from an earlier date.")
        let failure = ProgressActions.failure("This file isn’t a backup from Wall Street Prep Interview Prep.")
        #expect(failure.title == "Couldn’t restore")
        #expect(failure.message == "This file isn’t a backup from Wall Street Prep Interview Prep. Choose a file saved with Download backup.")
        #expect(failure.action == nil)
    }

    @Test func readsABackupAndRefusesOtherFiles() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "ProgressActionsTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let backup = WSPPrep.Progress.backupText(WSPPrep.Progress.State(), savedAt: Date(timeIntervalSince1970: 1_792_067_696))
        let good = folder.appending(path: "backup.json")
        try Data(backup.utf8).write(to: good)
        #expect(ProgressActions.read(good, in: .empty) == .restore(json: backup, savedAt: "2026-10-15T12:34:56.000Z"))

        let other = folder.appending(path: "other.json")
        try Data(#"{"kind":"something-else","version":1}"#.utf8).write(to: other)
        #expect(ProgressActions.read(other, in: .empty) == .error(message: "This file isn’t a backup from Wall Street Prep Interview Prep."))

        let missing = folder.appending(path: "missing.json")
        guard case .error = ProgressActions.read(missing, in: .empty) else {
            Issue.record("A file that can't be read must be refused")
            return
        }
    }
}
