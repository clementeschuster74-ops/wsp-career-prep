import Foundation
import os
import Synchronization
import Testing
@testable import WSPPrep

/// Foundation also declares `Progress`, so the app's is named through the module.
private typealias P = WSPPrep.Progress

/// ProgressStore and Progress against src/data/progress.test.ts, progress.ssr.test.ts and
/// progress.storage.test.ts: same inputs, same outcomes. Stores point at a temporary file (or none).
/// The web's two-tab merge tests have no counterpart: one store serves every window, so a change is
/// always made on the latest state; their single-store outcomes are pinned instead.
@MainActor
struct ProgressTests {
    let catalog: Catalog

    init() async throws {
        catalog = try await ContentStore.shared.content()
    }

    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: "ProgressTests-\(UUID().uuidString)")
            .appending(path: "question-progress.json")
    }

    private func json(_ url: URL) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    /// The files set aside next to `url` (`question-progress.unreadable-<ms>.json`).
    private func setAside(next url: URL) throws -> [URL] {
        let name = url.deletingPathExtension().lastPathComponent
        return try FileManager.default.contentsOfDirectory(at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("\(name).unreadable-") && $0.pathExtension == "json" }
    }

    private func notes(_ json: String) throws -> [String: String] {
        P.read(try #require(P.parse(Data(json.utf8)))).notes
    }

    private func backup(_ progress: String) -> String {
        #"{"kind":"wsp-interview-prep-progress","version":1,"progress":\#(progress)}"#
    }

    // MARK: progress.ssr.test.ts

    @Test func emptyProgressReadsWithoutSideEffects() throws {
        let url = temporaryFile()
        let p = ProgressStore(fileURL: url)
        #expect(p.state == P.State())
        #expect(P.ownQuestions(p.state.mine).isEmpty)
        #expect(p.ownQuestion("my-1") == nil)
        #expect(p.drillHistory("acc-statements-001") == nil)
        #expect(p.noteOf("acc-statements-001") == nil)
        #expect(p.conversationById("missing") == nil)
        #expect(p.conversationToResume("acc-statements") == nil)
        #expect(P.conversationsFor(p.state, "acc-statements").isEmpty)
        #expect(p.mockById("missing") == nil)
        #expect(P.mocksByDate(p.state).isEmpty)
        #expect(P.setsByDate(p.state).isEmpty)
        #expect(try P.readBackup(p.backupText(), in: catalog).progress == P.State())
        #expect(p.progressWriteGuard("my-1")())
        #expect(p.state == P.State())
        #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))

        // The empty backup has the web's fields, and placement and plan only once there is one.
        let file = try #require(JSONSerialization.jsonObject(with: Data(p.backupText().utf8)) as? [String: Any])
        let progress = try #require(file["progress"] as? [String: Any])
        #expect(Set(progress.keys) == [
            "starred", "tags", "drills", "focus", "sessions", "conversations", "mocks", "notes", "mine", "sets", "log", "badges", "games",
            "days",
        ])
        #expect(file["kind"] as? String == "wsp-interview-prep-progress")
        #expect(file["version"] as? Int == 1)
    }

    // MARK: progress.test.ts

    /// The web's `days`: only real calendar days set to true are kept, and the streak counts them
    /// after the attempts they came from are pruned.
    @Test func practiceDaysAreKeptAndCount() throws {
        let raw = try JSONDecoder().decode(P.Raw.self, from: Data(#"{"days":{"2026-10-14":true,"2026-02-30":true,"2026-10-15":false,"x":true}}"#.utf8))
        let p = P.read(raw)
        #expect(p.days == ["2026-10-14": true])
        #expect(Activity.practiceDays(p) == ["2026-10-14"])
        #expect(P.isCalendarDay("2028-02-29") && !P.isCalendarDay("2100-02-29") && !P.isCalendarDay("0099-01-01"))
    }

    @Test func ownQuestionsNumberOnAndDeletingOneDropsWhatsKept() throws {
        let p = ProgressStore(fileURL: nil)
        let first = try p.saveMine(.init(q: "Why?", a: "Because.", keyPoints: ["one", " "], difficulty: .easy), in: catalog)
        let second = try p.saveMine(.init(q: "How?", a: "", keyPoints: [], difficulty: .hard, topic: "M&A"), in: catalog)
        #expect([first.number, second.number] == ["MY-1", "MY-2"])
        #expect(first.keyPoints == ["one"])
        #expect(second.topic == "M&A")
        #expect(throws: P.Invalid(message: "A question needs its wording and a difficulty.")) {
            try p.saveMine(.init(q: " ", a: "", keyPoints: [], difficulty: .easy), in: catalog)
        }
        let set = try p.saveSet(name: "Tonight")
        p.toggleInSet(set.id, first.id)
        p.toggleInSet(set.id, "acc-statements-001")
        p.setNote(first.id, "remember the bridge")
        p.toggleStar(first.id)
        p.deleteMine(first.id)
        #expect(Array(p.state.mine.keys) == [second.id])
        #expect(p.state.notes[first.id] == nil)
        #expect(p.state.starred[first.id] == nil)
        #expect(p.state.sets[set.id]?.items == ["acc-statements-001"])
        #expect(P.ownQuestions(p.state.mine).map(\.number) == ["MY-2"])
        #expect(p.ownQuestion(second.id)?.lesson == "")
    }

    @Test func aBackupRestoresExactlyAndAFileThatIsNotOneChangesNothing() throws {
        let p = ProgressStore(fileURL: nil)
        try p.saveMine(.init(q: "Why?", a: "Because.", keyPoints: [], difficulty: .medium), in: catalog)
        p.setNote("acc-statements-001", "note")
        let backup = p.backupText()
        #expect((try P.readBackup(backup, in: catalog).savedAt ?? "").contains(/^\d{4}-/))
        p.resetProgress()
        try p.restoreBackup(backup, in: catalog)
        #expect(p.state.notes == ["acc-statements-001": "note"])
        #expect(p.state.mine["my-1"]?.q == "Why?")
        let notOne = P.Invalid(message: "This file isn’t a backup from Wall Street Prep Interview Prep.")
        #expect(throws: notOne) { try p.restoreBackup(#"{"kind":"something else"}"#, in: catalog) }
        #expect(throws: notOne) { try p.restoreBackup("not json", in: catalog) }
        #expect(p.state.mine["my-1"]?.q == "Why?")
    }

    /// A backup whose progress is missing or not an object is refused, not restored as nothing; a
    /// stored field this version doesn't know makes the store keep a copy before it saves.
    @Test func nothingIsLostToAnEmptyBackupOrAnUnknownField() throws {
        for progress in ["", #","progress":null"#, #","progress":[]"#, #","progress":"x""#] {
            let json = #"{"kind":""# + P.BACKUP + #"","version":1"# + progress + "}"
            #expect(throws: (any Error).self) { try P.readBackup(json, in: catalog) }
        }
        let saved = try #require(P.parse(Data(#"{"v":1,"_sync":{},"later":{"a":1}}"#.utf8)))
        #expect(!P.keepsEverything(saved, P.State()))
        #expect(P.keepsEverything(try #require(P.parse(Data(#"{"v":1,"_sync":{}}"#.utf8))), P.State()))
    }

    @Test func aRestoredBackupWithBrokenPartsKeepsOnlyWhatIsWellFormed() throws {
        let p = ProgressStore(fileURL: nil)
        try p.restoreBackup(backup(#"""
            {"starred":"oops",
             "mine":{"my-3":{"id":"my-3","q":"Kept","difficulty":"easy"},"bad":{"id":"bad"}},
             "sets":{"s":{"id":"s","name":"","items":[]}}}
            """#), in: catalog)
        #expect(p.state.starred.isEmpty)
        #expect(Array(p.state.mine.keys) == ["my-3"])
        #expect(p.state.sets.isEmpty)
    }

    @Test func theActivityLogIsDatedCappedBackedUpAndReset() throws {
        let p = ProgressStore(fileURL: nil)
        let id = "acc-statements-001"
        let set = try p.saveSet(name: "Tonight")
        p.toggleStar(id)
        p.toggleTag(id, .weak)
        p.toggleTag(id, .weak)
        p.recordReveal(id)
        p.recordReveal(id) // the same answer again within a minute isn't another read
        p.setNote(id, "n")
        p.toggleInSet(set.id, id)
        p.deleteSet(set.id)
        let log = p.state.log
        #expect(log.map(\.type) == [.star, .weak, .untag, .reveal, .note, .setAdd, .setDelete])
        #expect(log.allSatisfy { $0.at > 0 })
        #expect(log[5].id == id && log[5].set == set.id)

        // Restored as saved; a broken entry is dropped.
        var file = try #require(JSONSerialization.jsonObject(with: Data(p.backupText().utf8)) as? [String: Any])
        var progress = try #require(file["progress"] as? [String: Any])
        var entries = try #require(progress["log"] as? [Any])
        entries.append(["at": "soon", "type": "star", "id": id] as [String: Any])
        entries.append(["at": 1, "type": "hack", "id": id] as [String: Any])
        progress["log"] = entries
        file["progress"] = progress
        let edited = String(decoding: try JSONSerialization.data(withJSONObject: file), as: UTF8.self)
        p.resetProgress()
        #expect(p.state.log.isEmpty)
        try p.restoreBackup(edited, in: catalog)
        #expect(p.state.log == log)

        // Only the last 500 are kept.
        for _ in 0..<260 { p.toggleStar(id) }
        #expect(p.state.log.count == 267)
        for _ in 0..<260 { p.toggleStar(id) }
        #expect(p.state.log.count == 500)
        #expect(p.state.log.last?.type == .star)
        #expect(!p.state.log.contains { $0.type == .note }) // the oldest went first
    }

    @Test func deletingAnOwnQuestionDropsItsLoggedActionsAndLogsTheDeletion() throws {
        let p = ProgressStore(fileURL: nil)
        let mine = try p.saveMine(.init(q: "Why?", a: "", keyPoints: [], difficulty: .easy), in: catalog)
        p.toggleStar(mine.id)
        p.toggleStar("acc-statements-001")
        p.deleteMine(mine.id)
        #expect(p.state.log.map { "\($0.type.rawValue) \($0.id)" } == ["star acc-statements-001", "mine-delete \(mine.id)"])
    }

    // MARK: progress.storage.test.ts

    @Test func legacyLearnerDataSurvivesVersionMigrationAndUnknownMetadata() throws {
        let url = temporaryFile()
        try write(#"""
            {"starred":{"a":true},"tags":{"a":"weak"},"drills":{},"focus":{},"sessions":{},"conversations":{},
             "mocks":{},"notes":{"a":"remember"},"mine":{},"sets":{},"log":[],"future":{"ignored":true}}
            """#, to: url)
        let p = ProgressStore(fileURL: url)
        var want = P.State()
        want.starred = ["a": true]
        want.tags = ["a": .weak]
        want.notes = ["a": "remember"]
        #expect(p.state == want)
        p.toggleStar("b")
        p.flush()
        let saved = try json(url)
        #expect(saved["v"] as? Int == 2)
        #expect(saved["_sync"] != nil)
        #expect(saved["future"] == nil)
        #expect(p.state.starred == ["a": true, "b": true])
        let backup = try #require(JSONSerialization.jsonObject(with: Data(p.backupText().utf8)) as? [String: Any])
        #expect((backup["progress"] as? [String: Any])?["_sync"] == nil)
        // The next launch reads what was written.
        #expect(ProgressStore(fileURL: url).state == p.state)
    }

    // MARK: Badges, games, delivery and the v2 file

    @Test func badgeIDsAndGameKeysAreValidatedAsTheWebDoes() {
        for id in ["first-drill", "a", "x9-y", String(repeating: "a", count: 80)] { #expect(P.isBadgeID(id), "\(id)") }
        for id in ["", "Upper", "has space", "under_score", String(repeating: "a", count: 81), "é"] { #expect(!P.isBadgeID(id), "\(id)") }
        for key in ["group-it:2026-10-18", "a:2026-01-31", "order-up:2026-12-01"] { #expect(P.isGameKey(key), "\(key)") }
        for key in ["", "group-it", "group-it:2026-13-01", "group-it:2026-00-10", "group-it:2026-10-32", "Group:2026-10-18",
                    "-a:2026-10-18", "1a:2026-10-18", "a:2026-10-1", "a:2026-10-18:x", "a b:2026-10-18",
                    String(repeating: "a", count: 32) + ":2026-10-18"] {
            #expect(!P.isGameKey(key), "\(key)")
        }
    }

    @Test func badgesAndGamesWithBadKeysOrShapesAreDroppedOnRead() throws {
        let saved = try #require(P.parse(Data(#"""
            {"badges":{"good-one":{"at":5},"Bad Id":{"at":6},"no-time":{}},
             "games":{"group-it:2026-10-18":{"at":7,"solved":true,"mistakes":1},
                      "group-it:2026-02-40":{"at":7,"solved":true,"mistakes":1},
                      "group-it:2026-10-19":{"at":7,"solved":true,"mistakes":-1},
                      "group-it:2026-10-20":{"at":7,"solved":true,"mistakes":1.5},
                      "group-it:2026-10-21":{"at":7,"solved":"yes","mistakes":0}}}
            """#.utf8)))
        let state = P.read(saved)
        #expect(state.badges == ["good-one": P.Badge(at: 5)])
        #expect(state.games == ["group-it:2026-10-18": P.GameResult(at: 7, solved: true, mistakes: 1)])
    }

    @Test func aBadgeAndADaysGameResultAreSetOnceAndNeverRevoked() {
        let p = ProgressStore(fileURL: nil)
        p.awardBadges(["first-drill", "Bad Id"], at: 100)
        p.awardBadges(["first-drill", "second"], at: 200)
        #expect(p.state.badges == ["first-drill": P.Badge(at: 100), "second": P.Badge(at: 200)])
        p.recordGame(game: "group-it", day: "2026-10-18", solved: false, mistakes: 4, at: 300)
        p.recordGame(game: "group-it", day: "2026-10-18", solved: true, mistakes: 0, at: 400)
        p.recordGame(game: "group-it", day: "2026-10-19", solved: true, mistakes: 0, at: 500)
        p.recordGame(game: "group-it", day: "not-a-day", solved: true, mistakes: 0, at: 600)
        p.recordGame(game: "Group", day: "2026-10-20", solved: true, mistakes: 0, at: 600)
        #expect(p.state.games == [
            "group-it:2026-10-18": P.GameResult(at: 300, solved: false, mistakes: 4),
            "group-it:2026-10-19": P.GameResult(at: 500, solved: true, mistakes: 0),
        ])
        // Resetting is the only way either goes.
        p.resetProgress()
        #expect(p.state.badges.isEmpty && p.state.games.isEmpty)
    }

    @Test func aV1FileReadsAndIsSavedAsV2WithPlansGettingNoMocks() throws {
        let url = temporaryFile()
        try write(#"""
            {"v":1,"_sync":{"revision":3,"reset":0,"deleted":{}},
             "plan":{"summary":"s","role":"Investment Banking","interviewDate":"2026-12-01","weeklyGoal":20,"start":"2026-10-01",
                     "createdAt":1,"by":"rules","weeks":[{"focus":"Accounting","sessions":[],"questions":["ACC-1"]},
                     {"focus":"Valuation","sessions":[],"questions":[],"mocks":["final","oops"]}]}}
            """#, to: url)
        let p = ProgressStore(fileURL: url)
        // A week with an unknown mock kind is not well formed, so the plan goes; a clean one reads.
        #expect(p.state.plan == nil)
        // Its cleaned copy is written in the background; wait, or it can land over the next file.
        p.flush()
        try write(#"""
            {"v":1,"_sync":{"revision":3,"reset":0,"deleted":{}},
             "plan":{"summary":"s","role":"Investment Banking","interviewDate":"2026-12-01","weeklyGoal":20,"start":"2026-10-01",
                     "createdAt":1,"by":"rules","weeks":[{"focus":"Accounting","sessions":[],"questions":["ACC-1"]},
                     {"focus":"Valuation","sessions":[],"questions":[],"mocks":["final"]}]}}
            """#, to: url)
        let q = ProgressStore(fileURL: url)
        #expect(q.state.plan?.weeks.map(\.mocks) == [[], ["final"]])
        q.toggleStar("a")
        q.flush()
        #expect(try json(url)["v"] as? Int == 2)
        #expect(ProgressStore(fileURL: url).state == q.state)
    }

    @Test func deliveryFromFormatAndAtSurviveTheFileAndABackup() throws {
        let url = temporaryFile()
        let p = ProgressStore(fileURL: url)
        p.recordDrill("acc-statements-001", .init(verdict: .almost, points: [.hit, .hit], delivery: .fail))
        let mock = P.MockInterview(
            id: "m1", role: "Investment Banking",
            setup: .init(mix: "behavioral", topics: [], source: "all", difficulty: "mixed", length: "quick", format: .coffeeChat, from: "suggest-1"),
            startedAt: 1, updatedAt: 0, done: false, current: .init(number: "BEH-1", asked: "Walk me", followUp: false, at: 123),
            target: "medium",
            rounds: [.init(turns: [], answers: [.init(number: "BEH-1", asked: "Walk me", score: 8, takeaway: "ok", delivery: .pass)])]
        )
        p.saveMock(mock)
        p.awardBadges(["first-drill"], at: 10)
        p.recordGame(game: "group-it", day: "2026-10-18", solved: true, mistakes: 2, at: 20)
        // A drill attempt tagged with the merged question it was drilled on, as a web backup has it.
        let backupText = """
            {"kind":"\(P.BACKUP)","version":1,"savedAt":"2026-10-18T00:00:00.000Z","progress":{
              "drills":{"acc-statements-002":{"verdict":"ready","at":9,"attempts":[
                {"at":9,"verdict":"ready","points":["hit"],"delivery":"fail","from":"acc-statements-003"}]}},
              "badges":{"first-drill":{"at":10}},"games":{"group-it:2026-10-18":{"at":20,"solved":true,"mistakes":2}}}}
            """
        let attempt = try #require(p.state.drills["acc-statements-001"]?.attempts?.last)
        #expect(attempt.delivery == .fail)
        #expect(P.mockTitle(try #require(p.mockById("m1"))) == "Coffee chat")

        // The file and a backup of it read back whole.
        p.flush()
        #expect(ProgressStore(fileURL: url).state == p.state)
        let restored = ProgressStore(fileURL: nil)
        try restored.restoreBackup(p.backupText(), in: catalog)
        #expect(restored.state == p.state)
        let m = try #require(restored.mockById("m1"))
        #expect(m.setup.format == .coffeeChat && m.setup.from == "suggest-1")
        #expect(m.current?.at == 123)
        #expect(m.rounds[0].answers[0].delivery == .pass)
        #expect(restored.state.badges == ["first-drill": P.Badge(at: 10)])
        #expect(restored.state.games["group-it:2026-10-18"] == P.GameResult(at: 20, solved: true, mistakes: 2))

        // A web backup's own fields come through the reader.
        try restored.restoreBackup(backupText, in: catalog)
        let web = try #require(restored.state.drills["acc-statements-002"]?.attempts?.last)
        #expect(web.delivery == .fail && web.from == "acc-statements-003")
        #expect(restored.state.badges.keys.sorted() == ["first-drill"])
    }

    @Test func aSavedMockReadsWithOrWithoutAFixedListAndAMalformedListDropsTheMock() throws {
        func mock(_ id: String, _ extra: String = "") -> String {
            #"""
            "\#(id)":{"id":"\#(id)","role":"Investment Banking","startedAt":1,"updatedAt":1,"done":true,"target":"medium",
              "setup":{"mix":"full","topics":[],"source":"all","difficulty":"mixed","length":"interview"\#(extra)},
              "rounds":[{"turns":[],"answers":[]}]}
            """#
        }
        let text = """
            {"kind":"\(P.BACKUP)","version":1,"progress":{"mocks":{\(mock("old")),
              \(mock("listed", #","list":{"name":"Valuation drills","numbers":["VAL-3"]}"#)),
              \(mock("bad", #","list":{"name":"Valuation drills","numbers":[3]}"#))},
              "drills":{"acc-statements-001":{"verdict":"almost","at":9,"attempts":[
                {"at":9,"verdict":"almost","points":["hit","hit"],"hinted":true}]}}}}
            """
        let p = ProgressStore(fileURL: nil)
        try p.restoreBackup(text, in: catalog)
        #expect(p.state.mocks.keys.sorted() == ["listed", "old"])
        let old = try #require(p.mockById("old"))
        #expect(old.setup.list == nil)
        #expect(P.mockTitle(old) == "Full interview · Standard length")
        let listed = try #require(p.mockById("listed"))
        #expect(listed.setup.list == .init(name: "Valuation drills", numbers: ["VAL-3"]))
        #expect(P.mockTitle(listed) == "Valuation drills")
        // A hint caps the attempt at Almost There, and the flag survives a backup of it.
        #expect(P.lastScore(p.state.drills["acc-statements-001"]) == 9)
        let again = ProgressStore(fileURL: nil)
        try again.restoreBackup(p.backupText(), in: catalog)
        #expect(again.state == p.state)
        #expect(again.state.drills["acc-statements-001"]?.attempts?.last?.hinted == true)
        p.recordDrill("acc-statements-002", .init(verdict: .almost, points: [.hit], hinted: true))
        #expect(p.state.drills["acc-statements-002"]?.attempts?.last?.hinted == true)
    }

    @Test func aMockFormatOrDeliveryTheWebWouldRejectDropsTheMock() throws {
        let good = try #require(P.parse(Data(#"""
            {"mocks":{"m":{"id":"m","role":"r","startedAt":1,"updatedAt":2,"done":true,"target":"medium",
              "setup":{"mix":"a","topics":[],"source":"s","difficulty":"d","length":"quick","format":"resume-story"},
              "rounds":[{"turns":[],"answers":[{"number":"B","asked":"q","score":3,"takeaway":"t","delivery":"fail"}]}]}}}
            """#.utf8)))
        #expect(P.read(good).mocks["m"]?.setup.format == .resumeStory)
        for (key, bad) in [(#""format":"resume-story""#, #""format":"nope""#), (#""delivery":"fail""#, #""delivery":"late""#)] {
            let raw = try #require(P.parse(Data(#"""
                {"mocks":{"m":{"id":"m","role":"r","startedAt":1,"updatedAt":2,"done":true,"target":"medium",
                  "setup":{"mix":"a","topics":[],"source":"s","difficulty":"d","length":"quick","format":"resume-story"},
                  "rounds":[{"turns":[],"answers":[{"number":"B","asked":"q","score":3,"takeaway":"t","delivery":"fail"}]}]}}}
                """#.replacingOccurrences(of: key, with: bad).utf8)))
            #expect(P.read(raw).mocks.isEmpty, "\(bad)")
        }
    }

    @Test func nestedCorruptionIsDiscardedWithoutDiscardingUnrelatedValidRecords() throws {
        let p = ProgressStore(fileURL: nil)
        try p.restoreBackup(backup(#"""
            {"starred":{"good":true,"bad":"yes"},"tags":{"good":"weak","bad":"green"},"focus":{"good":1,"bad":null},
             "drills":{"good":{"at":1,"verdict":"ready","attempts":[{"at":1,"verdict":"ready","points":["hit"]}]},
                       "bad":{"at":2,"verdict":"ready","attempts":[{"points":"oops"}]}},
             "sessions":{"lesson":{"good":{"at":1,"status":"shaky"},"bad":{"status":"oops"}}},
             "conversations":{"bad":{"messages":null}},"mocks":{"bad":{"rounds":[null]}},
             "plan":{"weeks":[null]},"placement":{"items":[null]},
             "notes":{},"mine":{},"sets":{},"log":[]}
            """#), in: catalog)
        #expect(p.state.starred == ["good": true])
        #expect(p.state.tags == ["good": .weak])
        #expect(p.state.focus == ["good": 1])
        #expect(p.state.sessions == ["lesson": ["good": P.SessionMark(status: .shaky, at: 1)]])
        #expect(p.state.conversations.isEmpty)
        #expect(p.state.mocks.isEmpty)
        #expect(Array(p.state.drills.keys) == ["good"])
        #expect(p.state.plan == nil)
        #expect(p.state.placement == nil)
    }

    @Test func blockedStorageKeepsMemoryAndNeverOverwritesALaterFile() throws {
        let url = temporaryFile()
        let blocker = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: blocker.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("a file where the folder should be".utf8).write(to: blocker)
        let p = ProgressStore(fileURL: url)
        p.setNote("local", "kept this visit")
        p.toggleStar("b")
        #expect(p.state.notes["local"] == "kept this visit")
        #expect(p.state.starred["b"] == true)
        p.flush()

        // Storage comes back with someone else's file: this run stays in memory instead of overwriting it.
        try FileManager.default.removeItem(at: blocker)
        try write(#"{"notes":{"remote":"durable"},"v":1,"_sync":{"revision":5,"reset":0,"deleted":{}}}"#, to: url)
        p.toggleStar("local")
        p.flush()
        #expect(p.state.notes["local"] == "kept this visit")
        #expect((try json(url)["notes"] as? [String: String]) == ["remote": "durable"])
    }

    @Test func aFileThatCantBeReadIsLeftAloneAndOneThatIsNotJSONIsMovedAside() throws {
        let folder = temporaryFile()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let unreadable = ProgressStore(fileURL: folder)
        unreadable.toggleStar("a")
        #expect(unreadable.state.starred == ["a": true])
        var isFolder: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: folder.path(percentEncoded: false), isDirectory: &isFolder)
        #expect(exists && isFolder.boolValue)

        let url = temporaryFile()
        try write("not json", to: url)
        let p = ProgressStore(fileURL: url)
        #expect(p.state == P.State())
        let asides = try setAside(next: url)
        #expect(asides.count == 1)
        #expect(try String(contentsOf: try #require(asides.first), encoding: .utf8) == "not json")
        p.toggleStar("a")
        p.flush()
        #expect((try json(url)["starred"] as? [String: Bool]) == ["a": true])

        // A second unreadable file goes aside under its own name: the first copy stays.
        try write("still not json", to: url)
        _ = ProgressStore(fileURL: url)
        let both = try setAside(next: url)
        #expect(both.count == 2)
        #expect(Set(try both.map { try String(contentsOf: $0, encoding: .utf8) }) == ["not json", "still not json"])
    }

    @Test func aFileWithRecordsTheReaderLeavesOutIsCopiedAsideBeforeTheNextSave() throws {
        let url = temporaryFile()
        let text = #"{"starred":{"a":true},"drills":{"broken":{"verdict":"ready"}},"notes":{},"v":1}"#
        try write(text, to: url)
        let p = ProgressStore(fileURL: url)
        #expect(p.state.starred == ["a": true] && p.state.drills.isEmpty)
        let asides = try setAside(next: url)
        #expect(asides.count == 1)
        #expect(try String(contentsOf: try #require(asides.first), encoding: .utf8) == text)
        p.toggleStar("b")
        p.flush()
        #expect((try json(url)["starred"] as? [String: Bool]) == ["a": true, "b": true])

        // The app's own file reads whole, so nothing more goes aside.
        _ = ProgressStore(fileURL: url)
        #expect(try setAside(next: url).count == 1)
    }

    /// The cleaned state is written as soon as the copy is made, so a relaunch with no change in
    /// between reads the file whole and doesn't copy it aside again.
    @Test func aFileWithRecordsTheReaderLeavesOutIsCopiedAsideOnlyOnce() throws {
        let url = temporaryFile()
        try write(#"{"starred":{"a":true},"drills":{"broken":{"verdict":"ready"}},"v":1}"#, to: url)
        ProgressStore(fileURL: url).flush()
        #expect(try json(url)["_sync"] != nil)
        let again = ProgressStore(fileURL: url)
        again.flush()
        #expect(try setAside(next: url).count == 1)
        #expect(again.state.starred == ["a": true] && again.state.drills.isEmpty)
    }

    /// Saves that arrive while one is being written collapse to the newest: with the first write
    /// held on the writer's queue, 50 more saves make one more write, of the last.
    @Test func savesCoalesceOnTheWriterAndFlushWritesTheLatest() throws {
        let url = temporaryFile()
        let encoded = Encoded()
        let started = DispatchSemaphore(value: 0), proceed = DispatchSemaphore(value: 0)
        let writer = StoreWriter<Int>(url: url, logger: Logger(subsystem: "WSPPrep", category: "tests"), warning: "test") { n in
            if encoded.append(n) == 1 {
                started.signal()
                proceed.wait()
            }
            return Data("\(n)".utf8)
        }
        writer.save(0)
        started.wait()
        for i in 1...50 { writer.save(i) }
        proceed.signal()
        writer.flush()
        #expect(encoded.all == [0, 50])
        #expect(try String(contentsOf: url, encoding: .utf8) == "50")
    }

    /// A failed write stops the writer, and `stopped` says so; a good one doesn't.
    @Test func stoppedReportsAFailedWrite() {
        let logger = Logger(subsystem: "WSPPrep", category: "tests")
        let good = StoreWriter<Int>(url: temporaryFile(), logger: logger, warning: "test") { Data("\($0)".utf8) }
        good.save(1)
        good.flush()
        #expect(!good.stopped)
        let bad = StoreWriter<Int>(url: temporaryFile(), logger: logger, warning: "test") { _ in nil }
        bad.save(1)
        bad.flush()
        #expect(bad.stopped)
    }

    @Test func storeFilesLiveInTheAppsOwnFolder() {
        #expect(ProgressStore.defaultURL.lastPathComponent == "question-progress.json")
        #expect(ChatStore.defaultURL.lastPathComponent == "coach-chats.json")
        let folder = ProgressStore.defaultURL.deletingLastPathComponent()
        #expect(folder.lastPathComponent == (Bundle.main.bundleIdentifier ?? "WSPPrep"))
        #expect(folder.deletingLastPathComponent().lastPathComponent == URL.applicationSupportDirectory.lastPathComponent)
        #expect(ChatStore.defaultURL.deletingLastPathComponent() == folder)
    }

    @Test func ownQuestionTopicsAreCheckedAgainstTheCatalogOnceItLoads() throws {
        let url = temporaryFile()
        try write(#"""
            {"mine":{"my-1":{"id":"my-1","q":"Kept topic","difficulty":"easy","topic":"M&A"},
                     "my-2":{"id":"my-2","q":"Removed topic","difficulty":"easy","topic":"Not a topic any more"}}}
            """#, to: url)
        let p = ProgressStore(fileURL: url)
        #expect(p.state.mine["my-2"]?.topic == "Not a topic any more")
        p.validateTopics(in: catalog)
        #expect(p.state.mine["my-1"]?.topic == "M&A")
        #expect(p.state.mine["my-2"]?.topic == nil)
        #expect(p.state.mine["my-2"]?.q == "Removed topic")
    }

    @Test func loneSurrogateEscapesReadAsTheReplacementCharacter() throws {
        #expect(try notes(#"{"notes":{"q":"x\ud83d"}}"#) == ["q": "x\u{FFFD}"])
        #expect(try notes(#"{"notes":{"q":"\ude00y"}}"#) == ["q": "\u{FFFD}y"])
        #expect(try notes(#"{"notes":{"q":"\ud83d\ude00"}}"#) == ["q": "😀"])
        // An escaped backslash before "u" is text, not an escape.
        #expect(try notes(#"{"notes":{"q":"a\\ud83d"}}"#) == ["q": #"a\ud83d"#])
        let p = ProgressStore(fileURL: nil)
        try p.restoreBackup(backup(#"{"notes":{"q":"x\ud83d"}}"#), in: catalog)
        #expect(p.state.notes == ["q": "x\u{FFFD}"])
    }

    /// JavaScript keeps a U+FEFF that starts a string, escaped or not; so does reading progress.
    @Test func aLeadingByteOrderMarkInANoteIsKept() throws {
        #expect(try notes(#"{"notes":{"q":"\ufeffRemember"}}"#) == ["q": "\u{FEFF}Remember"])
        #expect(try notes("{\"notes\":{\"q\":\"\u{FEFF}Remember\"}}") == ["q": "\u{FEFF}Remember"])
        let p = ProgressStore(fileURL: nil)
        try p.restoreBackup(backup(#"{"notes":{"q":"\ufeffRemember"}}"#), in: catalog)
        #expect(p.state.notes == ["q": "\u{FEFF}Remember"])
    }

    /// A backup file saved with a UTF-8 byte order mark still reads: the web's `file.text()` drops it.
    @Test func aByteOrderMarkBeforeTheJSONIsDropped() throws {
        let data = Data([0xEF, 0xBB, 0xBF] + Array(#"{"notes":{"q":"\ufeffKept"}}"#.utf8))
        let saved = try #require(P.parse(data))
        #expect(P.read(saved).notes == ["q": "\u{FEFF}Kept"])
        let p = ProgressStore(fileURL: nil)
        try p.restoreBackup("\u{FEFF}" + backup(#"{"notes":{"q":"x"}}"#), in: catalog)
        #expect(p.state.notes == ["q": "x"])
    }

    /// As JSON.parse: numbers stay numbers (`1` is never true), and `true` stays a Bool.
    @Test func numbersAndBoolsReadAsJSONParseReadsThem() throws {
        #expect(P.parse(Data("[1, true, 0, false, 2.5, null]".utf8))
            == .array([.number(1), .bool(true), .number(0), .bool(false), .number(2.5), .null]))
        let saved = try #require(P.parse(Data(#"{"starred":{"a":1,"b":true}}"#.utf8)))
        #expect(P.read(saved).starred == ["b": true])
    }

    /// A repeated key reads without failing the file, keeping its first value: Foundation's JSON
    /// readers keep the first, JSON.parse the last. Neither the app nor the web writes a repeated
    /// key, so only a hand-edited file can tell them apart; pinned so a change in Foundation shows.
    @Test func aRepeatedKeyKeepsItsFirstValue() throws {
        #expect(P.parse(Data(#"{"a":1,"a":2}"#.utf8))?["a"] == .number(1))
        #expect(try notes(#"{"notes":{"q":"first","q":"last"}}"#) == ["q": "first"])
    }

    /// JSON.parse reads `1e400` as Infinity; the reader then drops only the record that holds it.
    @Test func aNumberTooBigForADoubleDropsOnlyItsRecord() throws {
        #expect(P.parse(Data("[1e400]".utf8)) == .array([.number(.infinity)]))
        let saved = try #require(P.parse(Data(#"{"focus":{"a":1e400,"b":5},"starred":{"q":true}}"#.utf8)))
        let state = P.read(saved)
        #expect(state.focus == ["b": 5])
        #expect(state.starred == ["q": true])
    }

    @Test func mockSetupKeepsCountAndWhole() throws {
        let url = temporaryFile()
        let p = ProgressStore(fileURL: url)
        let m = P.MockInterview(
            id: "m1", role: "Investment Banking",
            setup: .init(mix: "technical", topics: [], source: "starred", difficulty: "standard", length: "interview", count: 23, whole: true),
            setupTurns: nil, startedAt: 1, updatedAt: 0, done: false, current: nil, target: "medium", rounds: [], summary: nil
        )
        p.saveMock(m)
        #expect(p.mockById("m1")?.setup.count == 23)
        #expect(p.mockById("m1")?.setup.whole == true)
        try p.restoreBackup(p.backupText(), in: catalog)
        #expect(p.mockById("m1")?.setup.count == 23 && p.mockById("m1")?.setup.whole == true)
        p.flush()
        let setup = try #require(((try json(url)["mocks"] as? [String: Any])?["m1"] as? [String: Any])?["setup"] as? [String: Any])
        #expect(setup["count"] as? Int == 23)
        #expect(setup["whole"] as? Bool == true)
    }

    @Test func randomJSONNeverMakesValidatedStateUnsafe() throws {
        let p = ProgressStore(fileURL: nil)
        var seed: UInt64 = 571
        func random() -> Double {
            seed = (seed &* 1_664_525 &+ 1_013_904_223) & 0xFFFF_FFFF
            return Double(seed) / 4_294_967_296
        }
        func junk(_ depth: Int = 0) -> Any {
            var values: [Any] = [NSNull(), false, 42, "bad", [Any]()]
            if depth < 2 {
                values.append(["at": junk(depth + 1), "rounds": [junk(depth + 1)], "points": junk(depth + 1)] as [String: Any])
            }
            return values[Int(random() * Double(values.count))]
        }
        let fields = ["starred", "tags", "drills", "focus", "sessions", "conversations", "mocks", "notes", "mine", "sets", "log"]
        for _ in 0..<100 {
            let raw = Dictionary(uniqueKeysWithValues: fields.map { ($0, ["broken": junk()] as [String: Any]) })
            let file: [String: Any] = ["kind": "wsp-interview-prep-progress", "version": 1, "progress": raw]
            let text = String(decoding: try JSONSerialization.data(withJSONObject: file), as: UTF8.self)
            #expect(throws: Never.self) { try p.restoreBackup(text, in: catalog) }
            #expect(p.state.drills.isEmpty && p.state.conversations.isEmpty && p.state.mine.isEmpty)
        }
    }

    @Test func newOwnQuestionsTakeDistinctSequentialIDs() throws {
        let url = temporaryFile()
        let p = ProgressStore(fileURL: url)
        let first = try p.saveMine(.init(q: "one", a: "one", keyPoints: [], difficulty: .easy), in: catalog)
        let second = try p.saveMine(.init(q: "two", a: "two", keyPoints: [], difficulty: .easy), in: catalog)
        #expect([first.id, second.id] == ["my-1", "my-2"])
        p.flush()
        let saved = try #require(json(url)["mine"] as? [String: Any])
        #expect(Set(saved.keys) == ["my-1", "my-2"])
        // Deleting the highest number makes it the next one again.
        p.deleteMine(second.id)
        #expect(try p.saveMine(.init(q: "three", a: "", keyPoints: [], difficulty: .hard), in: catalog).id == "my-2")
    }

    @Test func ownQuestionDeletionRemovesSetReferences() throws {
        let p = ProgressStore(fileURL: nil)
        let mine = try p.saveMine(.init(q: "one", a: "answer", keyPoints: [], difficulty: .easy), in: catalog)
        try p.saveSet(id: "set", name: "Concurrent set", items: [mine.id, "bank"])
        p.setNote(mine.id, "a note")
        p.toggleFocus(mine.id)
        p.deleteMine(mine.id)
        #expect(p.state.mine.isEmpty)
        #expect(p.state.notes.isEmpty)
        #expect(p.state.focus.isEmpty)
        #expect(p.state.sets["set"]?.items == ["bank"])
    }

    @Test func theSixAttemptCapKeepsTheNewest() {
        let p = ProgressStore(fileURL: nil)
        for i in 0..<10 { p.recordDrill("q", .init(verdict: .ready, points: [.hit]), wording: String(i)) }
        #expect(p.state.drills["q"]?.attempts?.map(\.wording) == ["4", "5", "6", "7", "8", "9"])
    }

    @Test func latePlacementScoringAppliesToTheLatestSavedTest() {
        let p = ProgressStore(fileURL: nil)
        p.savePlacement { _ in P.Placement(role: "Investment Banking", items: ["q"], startedAt: 1, byRules: 0) }
        p.savePlacement { var t = $0!; t.byRules += 1; return t }
        p.savePlacement { var t = $0!; t.byRules += 1; return t }
        #expect(p.state.placement?.byRules == 2)
    }

    @Test func repeatingAWordingKeepsItLast() {
        let p = ProgressStore(fileURL: nil)
        for wording in ["first", "second", "first"] { p.recordDrill("q", .init(verdict: .ready), wording: wording) }
        #expect(p.state.drills["q"]?.asked == ["second", "first"])
        #expect(p.state.drills["q"]?.attempts?.last?.points == [])
    }

    @Test func savedPlansNeedAWeekAndReadableCalendarDates() throws {
        let p = ProgressStore(fileURL: nil)
        let valid = #""role":"Investment Banking","weeklyGoal":5,"createdAt":1,"by":"rules","summary":"Practice""#
        let week = #"[{"focus":"Accounting","sessions":[],"questions":[]}]"#
        try p.restoreBackup(backup(#"{"plan":{\#(valid),"interviewDate":"2026-12-01","start":"2026-11-01","weeks":\#(week)}}"#), in: catalog)
        let plan = try #require(p.state.plan)
        #expect(plan.role == "Investment Banking" && plan.weeklyGoal == 5 && plan.by == .rules && plan.summary == "Practice")
        #expect(plan.interviewDate == "2026-12-01" && plan.start == "2026-11-01" && plan.weeks.count == 1)
        for invalid in [
            #""interviewDate":"2026-12-01","start":"2026-11-01","weeks":[]"#,
            #""interviewDate":"2026-12-01","start":"not a date","weeks":\#(week)"#,
            #""interviewDate":"bad","start":"2026-11-01","weeks":\#(week)"#,
        ] {
            try p.restoreBackup(backup(#"{"plan":{\#(valid),\#(invalid)}}"#), in: catalog)
            #expect(p.state.plan == nil)
        }
        // JavaScript's Date.parse takes any day up to 31.
        #expect(P.isDay("2026-02-30") && P.isDay("0000-01-01"))
        // The weekly goal only has to be a number, as on the web.
        let fractional = #""role":"Investment Banking","weeklyGoal":12.5,"createdAt":1,"by":"ai","summary":"Practice""#
        try p.restoreBackup(backup(#"{"plan":{\#(fractional),"interviewDate":"2026-12-01","start":"2026-11-01","weeks":\#(week)}}"#), in: catalog)
        #expect(p.state.plan?.weeklyGoal == 12.5)
        #expect(!P.isDay("2026-02-32") && !P.isDay("2026-13-01") && !P.isDay("2026-00-10") && !P.isDay("2026-1-01"))
    }

    @Test func aResetInvalidatesOldResultsWhileFreshActivitySurvives() {
        let p = ProgressStore(fileURL: nil)
        let old = p.progressWriteGuard("conversation")
        p.resetProgress()
        #expect(!old())
        let fresh = p.progressWriteGuard("conversation-new")
        #expect(fresh())
        p.toggleStar("new activity")
        #expect(fresh())
        #expect(p.state.starred == ["new activity": true])
    }

    @Test func aDeletionInvalidatesAPendingResultWithoutBlockingAnUnrelatedOne() throws {
        let p = ProgressStore(fileURL: nil)
        let mine = try p.saveMine(.init(q: "one", a: "answer", keyPoints: [], difficulty: .easy), in: catalog)
        let pending = p.progressWriteGuard(mine.id)
        let unrelated = p.progressWriteGuard("bank-question")
        p.deleteMine(mine.id)
        #expect(!pending())
        #expect(unrelated())
        #expect(p.progressWriteGuard("bank-question")())
        let set = try p.saveSet(name: "Study")
        let forSet = p.progressWriteGuard(set.id)
        p.toggleStar("x") // unrelated changes don't matter
        #expect(forSet())
        p.deleteSet(set.id)
        #expect(!forSet())
    }

    @Test func laterReplacementsAfterDeletionsAreKept() throws {
        let p = ProgressStore(fileURL: nil)
        p.setNote("q", "old")
        p.toggleTag("q", .mastered)
        try p.saveSet(id: "set", name: "Old", items: ["q"])
        let mine = try p.saveMine(.init(q: "old", a: "answer", keyPoints: [], difficulty: .easy), in: catalog)
        p.setNote("q", "")
        p.setNote("q", "replacement")
        p.toggleTag("q", .mastered)
        p.toggleTag("q", .weak)
        p.deleteSet("set")
        try p.saveSet(id: "set", name: "Replacement", items: ["q"])
        p.deleteMine(mine.id)
        let saved = try p.saveMine(.init(id: mine.id, q: "replacement", a: "answer", keyPoints: [], difficulty: .easy), in: catalog)
        #expect(p.state.notes["q"] == "replacement")
        #expect(p.state.tags["q"] == .weak)
        #expect(p.state.sets["set"]?.name == "Replacement")
        #expect(p.state.mine[mine.id] == saved)
        #expect(p.state.log.filter { $0.type == .note && $0.id == "q" }.count == 3)
    }

    // MARK: Native file format, conversations and mocks

    @Test func conversationsAndMocksRoundTripTheWebShape() throws {
        let url = temporaryFile()
        let p = ProgressStore(fileURL: url)
        let start = P.newConversation()
        #expect(start.id.contains(/^[0-9a-z]+-[0-9a-z]{5}$/))
        let c = P.Conversation(
            id: start.id, lessonId: "acc-statements", startedAt: start.startedAt, updatedAt: 0,
            origin: .drill(number: "ACC-12"), messages: [.init(from: .coach, text: "Hi")], current: nil, covered: []
        )
        p.saveConversation(c)
        let saved = try #require(p.conversationById(c.id))
        #expect(saved.updatedAt > 0)
        p.saveConversation(c) // reopened unchanged: keeps its time
        #expect(p.conversationById(c.id)?.updatedAt == saved.updatedAt)
        #expect(p.conversationToResume("acc-statements")?.id == c.id)
        #expect(P.conversationToResume(p.state, "acc-statements", now: saved.updatedAt + P.WEEK) == nil)
        #expect(P.originLabel(saved) == "from drill ACC-12")

        let m = P.MockInterview(
            id: "m1", role: "Investment Banking",
            setup: .init(mix: "technical", topics: [], source: "bank", difficulty: "mixed", length: "quick"),
            setupTurns: [.agent(text: "Hello", bold: "Which topics?", after: nil), .answered(question: "Length", answer: "Quick", skipped: nil)],
            startedAt: 1, updatedAt: 0, done: false, current: .init(number: "ACC-1", asked: "Walk me", followUp: false),
            target: "medium", rounds: [.init(turns: [.init(from: .student, text: "Answer")], answers: [.init(number: "ACC-1", asked: "Walk me", score: 7, takeaway: "Good")])],
            summary: nil
        )
        p.saveMock(m)
        #expect(P.mockTitle(m) == "Technical · Quick round")
        var topics = m
        topics.setup.topics = ["Valuation", "M&A"]
        topics.setup.length = "interview"
        #expect(P.mockTitle(topics) == "Valuation, M&A · Standard length")
        var superday = m
        superday.setup = .init(mix: "full", topics: ["Valuation"], source: "bank", difficulty: "hard", length: "superday")
        #expect(P.mockTitle(superday) == "Superday · Full interview")
        // Native only: an unknown mix or length (a hand-edited backup) shows its raw value, where
        // the web's mockTitle shows "undefined".
        var unknown = m
        unknown.setup.mix = "mixed"
        unknown.setup.length = "long"
        #expect(P.mockTitle(unknown) == "mixed · long")

        // A score out of range drops that mock, as the web's reader does.
        var broken = m
        broken.id = "m2"
        broken.rounds[0].answers[0].score = 11
        p.saveMock(broken)
        #expect(p.mockById("m2") == nil)

        // On disk: the web's keys, `current: null`, and the same state on the next launch.
        p.flush()
        let file = try json(url)
        let conversation = try #require((file["conversations"] as? [String: Any])?[c.id] as? [String: Any])
        #expect(conversation["current"] is NSNull)
        #expect((conversation["origin"] as? [String: String]) == ["kind": "drill", "number": "ACC-12"])
        #expect(ProgressStore(fileURL: url).state == p.state)
    }

    @Test func limitsCutByUTF16UnitsAsJavaScriptDoes() {
        #expect(P.slice("ab😀", 3) == "ab")
        #expect(P.slice("ab😀", 4) == "ab😀")
        let p = ProgressStore(fileURL: nil)
        p.setNote("q", String(repeating: "x", count: 2_500))
        #expect(p.state.notes["q"]?.count == P.LIMITS.note)
        p.setNote("q", "   ")
        #expect(p.state.notes["q"] == nil)
        #expect(throws: P.Invalid(message: "A set needs a name.")) { try p.saveSet(name: " ") }
    }

    @Test func aFreshStoreLaunchStartsEmptyAndANormalLaunchKeepsTheRealSettings() throws {
        #expect(StoreFiles.freshSuite([]) == nil)
        let suite = "WSPPrep.UITestFreshStore"
        let leftover = try #require(UserDefaults(suiteName: suite))
        leftover.set("left by the last run", forKey: "wsp-role")
        #expect(StoreFiles.freshSuite(["-UITestFreshStore"]) == suite)
        #expect(leftover.string(forKey: "wsp-role") == nil)
    }
}

/// What a test writer was asked to encode, in order (the writer's queue appends, the test reads).
private final class Encoded: Sendable {
    private let list = Mutex<[Int]>([])
    /// Appends `n` and returns how many there are now.
    func append(_ n: Int) -> Int { list.withLock { $0.append(n); return $0.count } }
    var all: [Int] { list.withLock { $0 } }
}
