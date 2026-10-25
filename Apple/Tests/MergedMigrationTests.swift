import Foundation
import Testing
@testable import WSPPrep

/// The merged-question migration (src/data/progress.ts `moveMerged`): the web's own test in
/// progress.storage.test.ts ('work on a merged question moves to the question kept, once, from
/// storage and backups') with the same inputs and expected outputs, then idempotency, the notes
/// limit and a backup restore. acc-advanced-002 was merged into acc-advanced-001, acc-advanced-006
/// into ma-accretion-065 and ACC-105 into ACC-31.
@MainActor
struct MergedMigrationTests {
    typealias P = WSPPrep.Progress

    static func a(_ at: Int, _ verdict: String = "almost", from: String? = nil) -> String {
        #"{"at":\#(at),"verdict":"\#(verdict)","points":["hit","missed"]\#(from.map { #","from":"\#($0)""# } ?? "")}"#
    }

    /// The web test's stored progress.
    static let stored = #"""
    {
      "drills": {
        "acc-advanced-001": {"at":5,"verdict":"ready","asked":["kept"],"attempts":[\#(a(5, "ready"))]},
        "acc-advanced-002": {"at":9,"verdict":"almost","asked":["merged"],"attempts":[\#(a(2)),\#(a(9))]},
        "acc-advanced-006": {"at":3,"verdict":"needs-work","asked":["X1"],"attempts":[\#(a(3, "needs-work"))]},
        "ma-accretion-065": {"at":8,"verdict":"ready","asked":["K1","K2"],"attempts":[\#(a(8, "ready"))]}
      },
      "starred": {"acc-advanced-002": true, "constructor": true},
      "tags": {"acc-advanced-001": "mastered", "acc-advanced-002": "weak", "acc-advanced-006": "weak"},
      "focus": {"acc-advanced-002": 7},
      "notes": {"acc-advanced-001": "mine", "acc-advanced-002": "theirs"},
      "sets": {"s": {"id":"s","name":"S","items":["acc-advanced-002","acc-advanced-001"],"at":1}},
      "log": [{"at":1,"type":"star","id":"acc-advanced-002"}],
      "plan": {"role":"Investment Banking","interviewDate":"2026-12-01","weeklyGoal":10,"start":"2026-10-12",
        "createdAt":1,"by":"rules","summary":"Plan",
        "weeks":[{"focus":"Accounting","sessions":[],"questions":["ACC-105"]},
                 {"focus":"Accounting","sessions":[],"questions":["ACC-31","ACC-1"]}]}
    }
    """#

    static func state(_ json: String) throws -> P.State {
        P.read(try #require(P.parse(Data(json.utf8))))
    }

    static func moved(_ merged: MergedQuestions) throws -> P.State {
        P.moveMerged(try state(stored), merged)
    }

    @Test func workOnAMergedQuestionMovesToTheQuestionKept() async throws {
        let merged = try await ContentStore.shared.content().merged
        #expect(merged.ids.count == 252 && merged.numbers.count == 252)
        #expect(merged.kept(id: "acc-advanced-002") == "acc-advanced-001")
        #expect(merged.kept(number: "ACC-105") == "ACC-31")
        let m = try Self.moved(merged)
        #expect(m.drills.keys.sorted() == ["acc-advanced-001", "ma-accretion-065"])
        #expect(m.drills["acc-advanced-001"] == P.DrillRecord(
            verdict: .almost, at: 9, asked: ["kept", "merged"], attempts: try Self.state(
                #"{"drills":{"x":{"at":9,"verdict":"almost","attempts":[\#(Self.a(2, from: "acc-advanced-002")),\#(Self.a(5, "ready")),\#(Self.a(9, from: "acc-advanced-002"))]}}}"#
            ).drills["x"]?.attempts
        ))
        // The kept question's own drill is newer, so its wordings stay last (the next drill avoids K2).
        #expect(m.drills["ma-accretion-065"]?.verdict == .ready && m.drills["ma-accretion-065"]?.at == 8)
        #expect(m.drills["ma-accretion-065"]?.asked == ["X1", "K1", "K2"])
        #expect(m.drills["ma-accretion-065"]?.attempts?.map(\.at) == [3, 8])
        #expect(m.drills["ma-accretion-065"]?.attempts?.map(\.from) == ["acc-advanced-006", nil])
        #expect(m.starred == ["acc-advanced-001": true, "constructor": true])
        // The kept question's own tag wins.
        #expect(m.tags == ["acc-advanced-001": .mastered, "ma-accretion-065": .weak])
        #expect(m.focus == ["acc-advanced-001": 7])
        #expect(m.notes == ["acc-advanced-001": "mine\n\ntheirs"])
        #expect(m.sets["s"]?.items == ["acc-advanced-001"])
        #expect(m.log[0].id == "acc-advanced-001")
        // ACC-105 was merged into ACC-31: the plan lists it once, in the first week that had it.
        #expect(m.plan?.weeks.map(\.questions) == [["ACC-31"], ["ACC-1"]])
    }

    @Test func movingAgainChangesNothingAndOldIdsWrittenBackDoNotDoubleAttempts() async throws {
        let merged = try await ContentStore.shared.content().merged
        let m = try Self.moved(merged)
        #expect(P.moveMerged(m, merged) == m)
        // A copy still on the old ids writes them back, and they move again without doubling.
        var again = m
        again.drills["acc-advanced-002"] = try Self.state(Self.stored).drills["acc-advanced-002"]
        #expect(P.moveMerged(again, merged).drills == m.drills)
    }

    @Test func nothingToMoveReturnsTheStateUnchanged() async throws {
        let merged = try await ContentStore.shared.content().merged
        let plain = try Self.state(#"{"notes":{"acc-advanced-001":"mine"},"starred":{"acc-advanced-001":true}}"#)
        #expect(P.moveMerged(plain, merged) == plain)
        #expect(P.moveMerged(try Self.state(Self.stored), .none) == (try Self.state(Self.stored)))
    }

    @Test func joinedNotesAreCutToTheLimitWithAnEllipsis() async throws {
        let merged = try await ContentStore.shared.content().merged
        let long = String(repeating: "x", count: 1500)
        let m = P.moveMerged(try Self.state(
            #"{"notes":{"acc-advanced-001":"\#(long)","acc-advanced-002":"\#(long)"}}"#
        ), merged)
        let note = try #require(m.notes["acc-advanced-001"])
        #expect(note.utf16.count == 2000 && note.hasSuffix("…") && m.notes.count == 1)
    }

    @Test func aBackupMadeBeforeTheMergeRestoresOntoTheKeptQuestions() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let backup = #"{"kind":"wsp-interview-prep-progress","version":1,"progress":\#(Self.stored)}"#
        try store.restoreBackup(backup, in: catalog)
        #expect(store.state == (try Self.moved(catalog.merged)))
        // A saved file still on the old ids loads as it is; once the catalog is here it catches up,
        // is saved, and then stays put.
        let url = FileManager.default.temporaryDirectory.appending(path: "merged-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(Self.stored.utf8).write(to: url)
        let old = ProgressStore(fileURL: url)
        #expect(old.state.drills.keys.contains("acc-advanced-002"))
        old.moveMerged(in: catalog)
        #expect(old.state == store.state)
        old.flush()
        let before = old.state
        old.moveMerged(in: catalog)
        #expect(old.state == before)
    }
}
