import Foundation
import Testing
@testable import WSPPrep

// Break-it, area 6 (Progress, Home, Welcome, placement and backup). Logic tests, no UI.

/// Foundation also declares `Progress`, so the app's is named through the module.
private typealias P = WSPPrep.Progress

private let backupKind = "wsp-interview-prep-progress"

private func scratchFile() -> URL {
    FileManager.default.temporaryDirectory
        .appending(path: "BreakItProgress-\(UUID().uuidString)")
        .appending(path: "question-progress.json")
}

private func files(beside url: URL) throws -> [URL] {
    try FileManager.default.contentsOfDirectory(at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil)
}

@MainActor struct BreakItProgressBackupTests {
    /// BREAKS: a file that carries the backup's `kind` and `version` but no usable `progress` object
    /// passes the check, so confirming "Restore this backup?" replaces everything with an empty
    /// student. The student's progress is lost to a file that held none.
    /// STEPS: a store with a note; `restoreBackup` of `{"kind":"wsp-interview-prep-progress",
    /// "version":1}`, then the same with `"progress"` null, an array and a string.
    /// EXPECTED: each throws, and the note is still there ("a file that isn't a backup throws and
    /// changes nothing", ProgressStore.swift:188; CLAUDE.md "never simplify away data-loss
    /// handling"). NOTE: the web does the same today (src/data/progress.ts:813-824, `record()` of a
    /// missing progress is `{}`), so this is a deliberate improvement on parity; the review thread
    /// decides whether to keep it.
    /// SUSPECT: Apple/Shared/Logic/Progress.swift:532-541 (`readBackup` reads `file["progress"] ?? .null`).
    @Test func aBackupWithNoProgressObjectChangesNothing() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        store.setNote("acc-statements-001", "keep me")
        let bodies = [
            #"{"kind":"\#(backupKind)","version":1}"#,
            #"{"kind":"\#(backupKind)","version":1,"progress":null}"#,
            #"{"kind":"\#(backupKind)","version":1,"progress":[]}"#,
            #"{"kind":"\#(backupKind)","version":1,"progress":"oops"}"#,
        ]
        for body in bodies {
            _ = try? store.restoreBackup(body, in: catalog)
            #expect(store.state.notes == ["acc-statements-001": "keep me"], "restoring \(body) wiped the student's progress")
        }
    }

    /// GUARD for the backlog row "wrong-version JSON: progress never lost or half-written" (plan
    /// area 6). A backup of another version, or one whose version is not the number 1, is refused and
    /// the saved file is left byte for byte as it was.
    /// STEPS: a store on a file with a note; flush; restore backups with version 2, 0, 1.5, "1", true
    /// and null; flush.
    /// EXPECTED: every one throws; state unchanged; the file's bytes unchanged (web:
    /// src/data/progress.ts:820 `file.version !== 1`).
    /// SUSPECT: Apple/Shared/Logic/Progress.swift:534 (`numberValue == 1`).
    @Test func aBackupOfAnotherVersionIsRefusedAndTheFileStaysAsItWas() async throws {
        let catalog = try await ContentStore.shared.content()
        let url = scratchFile()
        let store = ProgressStore(fileURL: url)
        store.setNote("acc-statements-001", "keep me")
        store.flush()
        let before = try Data(contentsOf: url)
        for version in ["2", "0", "1.5", #""1""#, "true", "null"] {
            let body = #"{"kind":"\#(backupKind)","version":\#(version),"progress":{"notes":{"x":"replaced"}}}"#
            #expect(throws: P.Invalid.self, "version \(version)") { try store.restoreBackup(body, in: catalog) }
        }
        store.flush()
        #expect(store.state.notes == ["acc-statements-001": "keep me"])
        #expect(try Data(contentsOf: url) == before)
    }

    /// GUARD for the backlog rows "BOM-prefixed" and "huge" (plan area 6), through the real import
    /// path (`ProgressMenu.read`, what the file picker calls). A UTF-8 byte order mark before the
    /// JSON and 20,000 records must not make the file unreadable, and the confirm must hold the
    /// whole text so Restore applies all of it.
    /// STEPS: write BOM + a backup with 20,000 notes to a temp file; `ProgressMenu.read`; restore
    /// the text it hands back.
    /// EXPECTED: `.restore`; after restoring, 20,000 notes (web: `file.text()` drops the BOM,
    /// src/components/report/ProgressMenu.tsx).
    /// SUSPECT: Apple/Features/Progress/ProgressMenu.swift:117-129.
    @Test func aBOMPrefixedHugeBackupReadsWhole() async throws {
        let catalog = try await ContentStore.shared.content()
        var notes = [String]()
        for i in 0..<20_000 { notes.append(#""n\#(i)":"note \#(i)""#) }
        let text = #"{"kind":"\#(backupKind)","version":1,"savedAt":"2026-10-15T00:00:00.000Z","progress":{"notes":{\#(notes.joined(separator: ","))}}}"#
        let url = FileManager.default.temporaryDirectory.appending(path: "BreakItHuge-\(UUID().uuidString).json")
        try Data([0xEF, 0xBB, 0xBF] + Array(text.utf8)).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let ask = ProgressMenu.read(url, in: catalog)
        guard case .restore(let json, let savedAt) = ask else {
            Issue.record("a BOM-prefixed backup was refused: \(ask)")
            return
        }
        #expect(savedAt == "2026-10-15T00:00:00.000Z")
        let store = ProgressStore(fileURL: nil)
        try store.restoreBackup(json, in: catalog)
        #expect(store.state.notes.count == 20_000)
    }
}

@MainActor struct BreakItProgressFileTests {
    /// BREAKS: a saved file from a newer version (`v: 2`, with a field this version does not know)
    /// is read, then the first change rewrites it without that field and with `v: 1`, and no copy is
    /// kept. The newer data is gone for good if the student reinstalls the newer app.
    /// STEPS: write `{"notes":{"q":"keep"},"badges":{"streak":9},"v":2,"_sync":{...}}` as the
    /// progress file; open a `ProgressStore` on it; star a question; flush.
    /// EXPECTED: a copy of the original (`question-progress.unreadable-<ms>.json`) with "badges" in
    /// it sits beside the file. `ProgressStore.load` and `keepsEverything` document exactly this:
    /// "with records the reader leaves out (a broken record, a field this version doesn't know) is
    /// copied aside". Web: src/data/progress.ts:529 writes `v: 1`; it has no such copy at all, so
    /// this is the native rule's own promise.
    /// SUSPECT: Apple/Shared/Logic/Progress.swift:677-681 (`keepsEverything` ignores every key that
    /// is not in STATE_KEYS, so an unknown top-level field never counts as left out).
    @Test func aFieldFromANewerVersionIsCopiedAsideBeforeTheNextSave() throws {
        let url = scratchFile()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let original = #"{"notes":{"q":"keep"},"badges":{"streak":9},"v":2,"_sync":{"revision":3,"reset":0,"deleted":{}}}"#
        try Data(original.utf8).write(to: url)

        let store = ProgressStore(fileURL: url)
        store.toggleStar("acc-statements-001")
        store.flush()

        let texts = try files(beside: url).compactMap { try? String(contentsOf: $0, encoding: .utf8) }
        #expect(texts.contains { $0.contains("badges") }, "the newer file's data was overwritten with no copy kept")
    }
}

/// A flag a held scorer waits on.
@MainActor private final class BreakItProgressHold { var released = false }

@MainActor struct BreakItProgressPlacementTests {
    private static let role = "Investment Banking"

    /// BREAKS: an answer still being scored when the student starts the test again is saved as a
    /// drill after the new test began, so it counts as that question's answer in the NEW test and
    /// adds to the new test's `byRules`. The student has not answered it in the new test.
    /// STEPS: start a test of two questions; submit an answer to the first with the scorer held
    /// open; start a new test that includes the same question (it is undrilled, so the selection
    /// picks it again); release the scorer.
    /// EXPECTED: the first question has no result in the new test and `byRules` is 0 ("starting
    /// again replaces its last test, whose answers stay as practice", PlacementTestView.swift:925;
    /// "the first drill since the test started", Placement.swift testItems doc).
    /// SUSPECT: Apple/Features/Progress/PlacementTestView.swift:956-1004 (`submit` guards with
    /// `progressWriteGuard(x.id)`, which a restarted test does not trip) and :987-1003 (`save`).
    @Test func anAnswerScoredAfterTheTestRestartedDoesNotCountInTheNewTest() async throws {
        let catalog = try await ContentStore.shared.content()
        let progress = ProgressStore(fileURL: nil)
        let ids = Array(catalog.all.prefix(2).map(\.id))
        let first = try #require(catalog.question(id: ids[0]))
        PlacementTestModel.start(Self.role, ids, progress: progress)

        let hold = BreakItProgressHold()
        let model = PlacementTestModel(scorer: { _, _ in
            while !hold.released { await Task.yield() }
            return nil
        })
        let scoring = model.submit(first, "Synthetic answer", progress: progress)
        #expect(model.pending == [first.id])

        PlacementTestModel.start(Self.role, ids, progress: progress)
        hold.released = true
        await scoring?.value

        let test = try #require(progress.state.placement)
        let item = try #require(Placement.testItems(test, progress.state.drills, in: catalog).first { $0.question.id == first.id })
        #expect(item.result == nil, "an answer scored for the old test counts in the new one")
        #expect(test.byRules == 0, "the old answer was counted in the new test's byRules")
    }
}
