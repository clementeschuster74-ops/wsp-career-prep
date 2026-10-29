import Foundation
import Testing
@testable import WSPPrep

/// ApplicationsStore against src/data/applications.ts and src/data/applications.test.ts: the checks on
/// a saved list (a damaged entry is dropped or repaired without costing the others, a first-version
/// entry, the 500 cap, an id seen twice), the date and link cleaning (the link cases are
/// `new URL(…).href`'s own outputs), saving, replacing and removing, the star, the status set in a
/// row, Home's dates (src/lib/applicationDates.ts), and the saved text. Each store test uses its own
/// UserDefaults suite, never the real one.
@MainActor
struct ApplicationsStoreTests {
    /// Runs `body` with a throwaway UserDefaults suite, removed when it ends.
    private func withSuite(_ body: (UserDefaults) throws -> Void) rethrows {
        let name = "ApplicationsStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    /// The web test's `draft`.
    private let draft = ApplicationDraft(
        firm: "Goldman Sachs", program: .sa2028, role: "Investment Banking Summer Analyst", stage: .applied,
        opens: "2026-09-15", applied: "2026-10-01", locations: "New York"
    )

    /// The web test's `{ ...draft, id, updated }` as JSON.
    private func json(_ id: String, firm: String = "Goldman Sachs", extra: String = "") -> String {
        #"{"id":"\#(id)","firm":"\#(firm)","program":"sa-2028","role":"Investment Banking Summer Analyst","stage":"applied","opens":"2026-09-15","closes":null,"lastYear":null,"applied":"2026-10-01","latest":"","locations":"New York","coverLetter":"","link":"","notes":""\#(extra)}"#
    }

    private func app(_ id: String, updated: Double = 0, starred: Bool = false) -> JobApplication {
        JobApplication(
            id: id, firm: "Goldman Sachs", program: .sa2028, role: "Investment Banking Summer Analyst", stage: .applied,
            opens: "2026-09-15", closes: nil, lastYear: nil, applied: "2026-10-01", latest: "", locations: "New York",
            coverLetter: nil, link: "", notes: "", starred: starred, updated: updated
        )
    }

    private func saved(_ defaults: UserDefaults) throws -> [String: Any] {
        let text = try #require(defaults.string(forKey: "applications"))
        return try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    private func items(_ defaults: UserDefaults) throws -> [[String: Any]] {
        try #require(saved(defaults)["items"] as? [[String: Any]])
    }

    // MARK: Reading a saved list

    @Test func aDamagedEntryIsDroppedOrRepairedWithoutCostingTheOthers() {
        withSuite { defaults in
            defaults.set(#"""
            {"v":1,"items":[
              \#(json("good", extra: #","updated":5"#)),
              \#(json("good", firm: "Duplicate id")),
              \#(json("no-firm", firm: "  ")),
              \#(json("bad id!")),
              null,
              {"id":"repaired","firm":"  Evercore  ","program":"sa-2099","stage":"hired","applied":"2026-02-30","closes":"soon",
               "coverLetter":"maybe","link":"javascript:alert(1)","notes":7,"updated":1e400}
            ]}
            """#, forKey: "applications")
            #expect(ApplicationsStore(defaults: defaults).applications == [
                app("good", updated: 5),
                JobApplication(
                    id: "repaired", firm: "Evercore", program: .sa2027, role: "", stage: .notApplied, opens: nil,
                    closes: nil, lastYear: nil, applied: nil, latest: "", locations: "", coverLetter: nil, link: "",
                    notes: "", starred: false, updated: 0
                ),
            ])
        }
    }

    @Test func aFirstVersionEntryGoesUnderTheFirstProgramAndKeepsItsNextDateInItsNotes() throws {
        let apps = ApplicationsStore.read(Progress.parse(Data(#"""
        {"v":1,"items":[
          {"id":"old","firm":"Lazard","stage":"interview","next":"2026-11-03","notes":"Call"},
          {"id":"bare","firm":"Evercore","stage":"superday","next":"2026-11-04","notes":""},
          {"id":"bad","firm":"Lazard","next":"soon","notes":"Call"},
          {"id":"new","firm":"Lazard","program":"ft-2027","next":"2026-11-03","notes":"Call"}
        ]}
        """#.utf8)))
        #expect(apps.map(\.program) == [.sa2027, .sa2027, .sa2027, .ft2027])
        #expect(apps.map(\.stage) == [.interview, .superday, .notApplied, .notApplied])
        // A v2 entry's stray `next` is not a date of the student's.
        #expect(apps.map(\.notes) == ["Call\nNext date: 2026-11-03", "Next date: 2026-11-04", "Call", "Call"])
    }

    @Test func eachFieldIsCheckedAndCut() {
        let long = String(repeating: "x", count: 600)
        let text = #"""
        {"v":2,"items":[
          {"id":"a","firm":" \#(long) ","program":"insight","role":"\#(long)","stage":"case-study","applied":"2024-02-29","opens":"2023-02-29",
           "lastYear":"2025-10-01","latest":" \#(long) ","locations":" \#(long) ","coverLetter":"not-required",
           "link":"goldmansachs.com","notes":"  \#(String(repeating: "n", count: 2100))","updated":-4,"starred":true},
          {"id":"b","firm":"Lazard","link":"https://example.com/\#(long)","updated":"soon","stage":7,"starred":"yes"}
        ]}
        """#
        let apps = ApplicationsStore.read(Progress.parse(Data(text.utf8)))
        #expect(apps.count == 2)
        #expect(apps[0].firm == String(repeating: "x", count: 80))
        #expect(apps[0].program == .insight)
        #expect(apps[0].role == String(repeating: "x", count: 120))
        #expect(apps[0].stage == .caseStudy)
        #expect(apps[0].applied == "2024-02-29")
        #expect(apps[0].opens == nil)
        #expect(apps[0].lastYear == "2025-10-01")
        #expect(apps[0].latest == String(repeating: "x", count: 80))
        #expect(apps[0].locations == String(repeating: "x", count: 120))
        #expect(apps[0].coverLetter == .notRequired)
        #expect(apps[0].link == "https://goldmansachs.com/")
        #expect(apps[0].starred)
        // Notes are cut, not trimmed.
        #expect(apps[0].notes == "  " + String(repeating: "n", count: 1998))
        #expect(apps[0].updated == 0)
        #expect(apps[1].link == "")
        #expect(apps[1].updated == 0)
        #expect(apps[1].stage == .notApplied)
        #expect(!apps[1].starred)
    }

    @Test func idsAreAsciiWordsOfUpTo64Characters() {
        let ids = ["a", "A_z-9", String(repeating: "i", count: 64), String(repeating: "i", count: 65), "", "ünï", "a b", "a\n"]
        let items = ids.map { #"{"id":"\#($0.replacingOccurrences(of: "\n", with: "\\n"))","firm":"Lazard"}"# }.joined(separator: ",")
        let apps = ApplicationsStore.read(Progress.parse(Data(#"{"v":1,"items":[\#(items)]}"#.utf8)))
        #expect(apps.map(\.id) == ["a", "A_z-9", String(repeating: "i", count: 64)])
    }

    @Test func atMostFiveHundredAreKept() {
        let items = (0..<501).map { #"{"id":"id\#($0)","firm":"Firm \#($0)"}"# }.joined(separator: ",")
        let apps = ApplicationsStore.read(Progress.parse(Data(#"{"v":1,"items":[\#(items)]}"#.utf8)))
        #expect(apps.count == 500)
        #expect(apps.last?.id == "id499")
    }

    @Test func aListThatIsNotAnArrayOfItemsReadsAsEmpty() {
        for text in ["null", "[1,2]", "5", #"{"v":1}"#, #"{"items":{"id":"a","firm":"b"}}"#, #"{"items":"x"}"#] {
            withSuite { defaults in
                defaults.set(text, forKey: "applications")
                #expect(ApplicationsStore(defaults: defaults).applications.isEmpty, "\(text)")
                // Valid JSON of the wrong shape isn't set aside; the next save writes over it.
                #expect(defaults.string(forKey: "applications-unreadable") == nil, "\(text)")
            }
        }
    }

    @Test func nothingSavedIsEmpty() {
        withSuite { defaults in
            #expect(ApplicationsStore(defaults: defaults).applications.isEmpty)
            defaults.set("", forKey: "applications")
            #expect(ApplicationsStore(defaults: defaults).applications.isEmpty)
            #expect(defaults.string(forKey: "applications-unreadable") == nil)
        }
    }

    @Test func textThatIsNotJSONIsSetAsideNotWrittenOver() throws {
        try withSuite { defaults in
            defaults.set("{not json", forKey: "applications")
            let store = ApplicationsStore(defaults: defaults)
            #expect(store.applications.isEmpty)
            #expect(defaults.string(forKey: "applications-unreadable") == "{not json")
            store.save(draft)
            #expect(defaults.string(forKey: "applications-unreadable") == "{not json")
            let savedItems = try items(defaults)
            #expect(savedItems.count == 1)
        }
    }

    // MARK: Dates and links

    @Test func datesAreRealCalendarDays() {
        let cases: [(String?, String?)] = [
            ("2026-10-01", "2026-10-01"), ("9999-12-31", "9999-12-31"), ("2024-02-29", "2024-02-29"), ("2000-02-29", "2000-02-29"),
            ("2023-02-29", nil), ("1900-02-29", nil), ("2026-02-30", nil), ("2026-04-31", nil), ("2026-13-01", nil),
            ("2026-00-10", nil), ("2026-10-00", nil), ("0099-12-31", nil), ("0000-01-01", nil), ("0100-01-01", "0100-01-01"),
            ("2026-1-5", nil), ("26-10-01", nil), ("2026-10-14\n", nil), (" 2026-10-14", nil), ("２０２６-10-14", nil),
            ("2026/10/14", nil), ("soon", nil), ("", nil), (nil, nil),
        ]
        for (text, expected) in cases {
            #expect(ApplicationsStore.dateOrNull(text) == expected, "\(text ?? "nil")")
        }
    }

    /// `new URL(…).href`'s outputs, from Node.
    @Test func linksAreMadeOpenableOrRefused() {
        let cases: [(String?, String?)] = [
            (nil, ""), ("", ""), ("   ", ""),
            ("goldmansachs.com/careers", "https://goldmansachs.com/careers"),
            ("goldmansachs.com", "https://goldmansachs.com/"),
            ("  https://goldmansachs.com/careers  ", "https://goldmansachs.com/careers"),
            ("http://Example.COM:80/x", "http://example.com/x"),
            ("HTTPS://WWW.Example.com/Path?Q=1", "https://www.example.com/Path?Q=1"),
            ("https://example.com:8443/x?y=1#z", "https://example.com:8443/x?y=1#z"),
            ("https://example.com:443", "https://example.com/"),
            ("https://user:pw@example.com/", "https://user:pw@example.com/"),
            ("https:example.com", "https://example.com/"),
            ("https:///example.com/x", "https://example.com/x"),
            ("https:\\\\example.com\\path\\x?y=\\z", "https://example.com/path/x?y=\\z"),
            ("example.com?x=1", "https://example.com/?x=1"),
            ("example.com#frag", "https://example.com/#frag"),
            ("https://a.com/?", "https://a.com/?"),
            ("https://a.com/#", "https://a.com/#"),
            ("https://example.com/a/../b", "https://example.com/b"),
            ("https://example.com/a/./b/%2E%2e/c/..", "https://example.com/a/"),
            ("example.com/café", "https://example.com/caf%C3%A9"),
            ("example.com/?q=a\"b", "https://example.com/?q=a%22b"),
            ("example.com/?q=it's", "https://example.com/?q=it%27s"),
            ("example.com/a{b}`c", "https://example.com/a%7Bb%7D%60c"),
            ("https://example.com/%7Efoo%zz", "https://example.com/%7Efoo%zz"),
            ("https://example.com/日本語?q=日本#é", "https://example.com/%E6%97%A5%E6%9C%AC%E8%AA%9E?q=%E6%97%A5%E6%9C%AC#%C3%A9"),
            ("münchen.de", "https://xn--mnchen-3ya.de/"),
            ("https://exa_mple.com/", "https://exa_mple.com/"),
            ("https://example.com./", "https://example.com./"),
            ("javascript:alert(1)", nil), ("mailto:a@b.com", nil), ("ftp://example.com", nil),
            ("example.com:8080/x", nil), ("localhost", nil), ("https://localhost/x", nil),
            ("two words.com", nil), ("https://exa mple.com", nil), ("https://example.com/a b", nil),
            ("https://example.com:99999/", nil), ("https://[::1]/", nil), ("https://", nil),
        ]
        for (text, expected) in cases {
            #expect(ApplicationsStore.cleanLink(text) == expected, "\(text ?? "nil")")
        }
    }

    @Test func aLinkOfFiveHundredCharactersIsTheLongest() {
        let prefix = "https://example.com/"
        #expect(ApplicationsStore.cleanLink(prefix + String(repeating: "a", count: 480))?.count == 500)
        #expect(ApplicationsStore.cleanLink(prefix + String(repeating: "a", count: 481)) == nil)
    }


    // MARK: Open or not

    @Test func openStatusFollowsTheDatesTheStudentHas() {
        let today = "2026-10-24"
        let status = { ApplicationsStore.openStatus(opens: $0, closes: $1, today: today) }
        #expect(status("2026-10-01", "2026-11-01") == .open)
        #expect(status("2026-10-24", "2026-10-24") == .open)
        #expect(status("2026-11-01", nil) == .upcoming)
        #expect(status("2026-09-01", "2026-10-23") == .closed)
        #expect(status(nil, "2026-11-01") == .unknown)
        #expect(status(nil, nil) == .unknown)
    }

    @Test func recentlyOpenedIsOpenAndOpenedWithinTheLastWeek() {
        let today = "2026-10-24"
        let recent = { ApplicationsStore.recentlyOpened(opens: $0, closes: $1, today: today) }
        #expect(recent("2026-10-24", nil))
        #expect(recent("2026-10-18", nil))
        #expect(!recent("2026-10-17", nil))
        #expect(!recent("2026-10-20", "2026-10-22"))
        #expect(!recent("2026-10-30", nil))
        // Across a month's start.
        #expect(ApplicationsStore.recentlyOpened(opens: "2026-10-27", closes: nil, today: "2026-11-02"))
        #expect(!ApplicationsStore.recentlyOpened(opens: "2026-10-27", closes: nil, today: "2026-11-03"))
    }

    @Test func datesReadAsTheWebsAndPlacesSplit() {
        #expect(ApplicationsStore.dayLabel("2026-10-23") == "23 Oct 26")
        #expect(ApplicationsStore.dayLabel("2027-01-05") == "05 Jan 27")
        #expect(ApplicationsStore.placesOf("New York, London; Hong Kong / ") == ["New York", "London", "Hong Kong"])
        #expect(ApplicationsStore.placesOf("") == [])
    }

    // MARK: Saving

    @Test func savingAddsEditsByIdAndRemoves() throws {
        try withSuite { defaults in
            let store = ApplicationsStore(defaults: defaults)
            var link = draft
            link.link = "goldmansachs.com/careers"
            let added = try #require(store.save(link, now: 10))
            #expect(added.link == "https://goldmansachs.com/careers")
            #expect(added.updated == 10)
            var edit = ApplicationDraft(added)
            edit.stage = .interview
            edit.closes = "2026-11-03"
            store.save(edit, now: 20)
            var expected = added
            expected.stage = .interview
            expected.closes = "2026-11-03"
            expected.updated = 20
            #expect(store.applications == [expected])

            // No firm, a link that isn't http(s), an id that can't be one; a date that isn't a day is none.
            #expect(store.save(ApplicationDraft(firm: " ")) == nil)
            #expect(store.save(ApplicationDraft(firm: "Lazard", link: "javascript:alert(1)")) == nil)
            #expect(store.save(ApplicationDraft(id: "bad id!", firm: "Lazard")) == nil)
            #expect(store.save(ApplicationDraft(firm: "Lazard", applied: "2026-02-30"))?.applied == nil)
            store.remove(store.applications[1].id)
            #expect(store.applications == [expected])

            store.remove(added.id)
            #expect(store.applications.isEmpty)
            let file = try saved(defaults)
            #expect(file["v"] as? Int == 2)
            #expect((file["items"] as? [Any])?.isEmpty == true)
        }
    }

    @Test func aRemovedApplicationIsAddedAgainWhenItsEditIsSaved() throws {
        let store = ApplicationsStore(defaults: nil)
        let first = try #require(store.save(draft, now: 1))
        store.remove(first.id)
        var edit = ApplicationDraft(first)
        edit.role = "Analyst"
        let again = try #require(store.save(edit, now: 2))
        #expect(again.id == first.id)
        #expect(store.applications.map(\.role) == ["Analyst"])
    }

    @Test func newIdsAreUniqueAndValid() throws {
        let store = ApplicationsStore(defaults: nil)
        let ids = try (0..<20).map { try #require(store.save(ApplicationDraft(firm: "Firm \($0)"))).id }
        #expect(Set(ids).count == 20)
        #expect(ids.allSatisfy { $0.wholeMatch(of: /[a-z0-9]+-[a-z0-9]{6}/) != nil })
    }

    @Test func atMostFiveHundredAreTracked() throws {
        let store = ApplicationsStore(defaults: nil)
        for n in 0..<500 {
            #expect(store.save(ApplicationDraft(firm: "Firm \(n)")) != nil)
        }
        #expect(store.save(ApplicationDraft(firm: "One too many")) == nil)
        #expect(store.applications.count == 500)
        // An application already tracked can still be edited, and a place is free after a removal.
        var edit = ApplicationDraft(store.applications[0])
        edit.stage = .offer
        #expect(store.save(edit)?.stage == .offer)
        store.remove(store.applications[1].id)
        #expect(store.save(ApplicationDraft(firm: "Now there is room")) != nil)
        #expect(store.applications.count == 500)
    }

    @Test func theSavedTextIsTheWebsAndReadsBack() throws {
        try withSuite { defaults in
            let store = ApplicationsStore(defaults: defaults)
            store.save(ApplicationDraft(
                firm: "J.P. Morgan", program: .ft2028, role: "Summer Analyst", stage: .superday, closes: "2026-11-01",
                applied: "2026-10-01", latest: "Second round", locations: "New York; London", coverLetter: .required,
                link: "https://careers.jpmorgan.com/us/en/students", notes: "Ask for Priya \"in markets\""
            ), now: 1_761_200_000_123)
            let text = try #require(defaults.string(forKey: "applications"))
            #expect(text.contains("https://careers.jpmorgan.com/us/en/students"))
            #expect(text.contains(#""opens":null"#))
            #expect(try saved(defaults)["v"] as? Int == 2)
            let item = try #require(items(defaults).first)
            #expect(item["firm"] as? String == "J.P. Morgan")
            #expect(item["program"] as? String == "ft-2028")
            #expect(item["stage"] as? String == "superday")
            #expect(item["closes"] as? String == "2026-11-01")
            #expect(item["opens"] is NSNull)
            #expect(item["coverLetter"] as? String == "required")
            #expect(item["updated"] as? Int == 1_761_200_000_123)
            // The web's keys exactly; `starred` only when on.
            #expect(Set(item.keys) == ["id", "firm", "program", "role", "stage", "opens", "closes", "lastYear", "applied",
                                       "latest", "locations", "coverLetter", "link", "notes", "updated"])
            #expect(ApplicationsStore(defaults: defaults).applications == store.applications)
        }
    }

    @Test func aWebEntryRoundTripsUnchanged() throws {
        try withSuite { defaults in
            defaults.set(#"{"v":2,"items":[\#(json("w1", extra: #","starred":true,"updated":7"#))]}"#, forKey: "applications")
            let store = ApplicationsStore(defaults: defaults)
            var edit = ApplicationDraft(try #require(store.applications.first))
            edit.notes = "Called"
            store.save(edit, now: 9)
            let item = try #require(items(defaults).first)
            #expect(item["starred"] as? Bool == true)
            #expect(item["notes"] as? String == "Called")
            #expect(item["opens"] as? String == "2026-09-15")
            #expect(item["locations"] as? String == "New York")
            #expect(item["coverLetter"] as? String == "")
        }
    }

    @Test func applicationsApplyWithoutStorage() throws {
        let store = ApplicationsStore(defaults: nil)
        store.save(draft)
        #expect(store.applications.count == 1)
    }

    // MARK: The star

    @Test func starringMakesTheEntryWhenThereIsNoneAndASecondToggleUnstarsIt() throws {
        try withSuite { defaults in
            let store = ApplicationsStore(defaults: defaults)
            let made = try #require(store.toggleStar("Lazard", in: .sa2028))
            #expect(made.firm == "Lazard" && made.program == .sa2028 && made.stage == .notApplied && made.starred)
            #expect(try items(defaults).first?["starred"] as? Bool == true)
            // The same firm, however it is spelled, is the same entry; another program is another.
            store.toggleStar("lazard", in: .sa2027)
            #expect(store.applications.map { [$0.program.rawValue, "\($0.starred)"] } == [["sa-2028", "true"], ["sa-2027", "true"]])
            store.toggleStar("LAZARD", in: .sa2028)
            #expect(store.applications.map { [$0.id == made.id, $0.starred] } == [[true, false], [false, true]])
            #expect(try items(defaults).first?.keys.contains("starred") == false)
            // Starring again keeps what the student wrote.
            var edit = ApplicationDraft(store.applications[0])
            edit.notes = "Hi"
            store.save(edit)
            let again = try #require(store.toggleStar("Lazard", in: .sa2028))
            #expect(again.id == made.id && again.notes == "Hi" && again.starred)
        }
    }

    // MARK: Status

    @Test func aStatusSetOnAListedFirmIsSavedAndBackToNotAppliedGoesWhenNothingElseIsWritten() throws {
        try withSuite { defaults in
            let store = ApplicationsStore(defaults: defaults)
            store.setStage(.offer, firm: "Goldman Sachs", in: .sa2028, app: nil)
            let app = try #require(store.applications.first)
            #expect(store.applications.count == 1)
            #expect(app.firm == "Goldman Sachs" && app.program == .sa2028 && app.stage == .offer && !app.hasDetails)

            // The same status again changes nothing.
            store.setStage(.offer, firm: app.firm, in: .sa2028, app: app)
            #expect(store.applications.first?.updated == app.updated)

            store.setStage(.notApplied, firm: app.firm, in: .sa2028, app: app)
            #expect(store.applications.isEmpty)
            #expect(try items(defaults).isEmpty)
        }
    }

    @Test func backToNotAppliedKeepsWhatWasWrittenAndTheStudentsOwnFirms() throws {
        let store = ApplicationsStore(defaults: nil)
        let noted = try #require(store.save(ApplicationDraft(firm: "Lazard", stage: .applied, notes: "Met Sam")))
        let starred = try #require(store.save(ApplicationDraft(firm: "Evercore", stage: .applied, starred: true)))
        let own = try #require(store.save(ApplicationDraft(firm: "Blackstone", stage: .applied)))
        for app in [noted, starred, own] { store.setStage(.notApplied, firm: app.firm, in: app.program, app: app) }
        #expect(store.applications.map(\.stage) == [.notApplied, .notApplied, .notApplied])
        #expect(store.applications.map(\.firm) == ["Lazard", "Evercore", "Blackstone"])
    }

    @Test func theStatusesAreTheWebsInOrder() throws {
        let ts = try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../src/data/applications.ts"), encoding: .utf8)
        let web = ts.matches(of: /\{ id: '([a-z0-9-]+)', label: '([^']+)' \}/).map { (String($0.1), String($0.2)) }
        let stages = ApplicationStage.allCases.map { ($0.rawValue, $0.label) }
        let programs = ApplicationProgram.allCases.map { ($0.rawValue, $0.label) }
        let covers = CoverLetter.allCases.map { ($0.rawValue, $0.label) }
        #expect((programs + stages + covers).map { "\($0.0)=\($0.1)" } == web.map { "\($0.0)=\($0.1)" })
        #expect(ApplicationStage.allCases.filter(\.isInterviewing) == [.phone, .video, .interview, .superday])
    }

    // MARK: Home's dates

    @Test func aDateOnHomeGoesOnTheFirmsEntryInTheFirstProgramOrANewOne() throws {
        let store = ApplicationsStore(defaults: nil)
        let tracked = try #require(store.save(ApplicationDraft(firm: "Lazard", program: .sa2027, stage: .applied)))
        store.save(ApplicationDraft(firm: "Evercore", program: .ft2027))
        // The firm's entry in the first program, matched without case, keeps the tracker's spelling.
        store.setDate("2026-11-03", of: .closes, firm: " lazard ")
        #expect(store.applications.first { $0.id == tracked.id }?.closes == "2026-11-03")
        #expect(store.applications.first { $0.id == tracked.id }?.firm == "Lazard")
        // A firm only in another program gets a new entry in the first.
        let new = try #require(store.setDate("2026-10-30", of: .opens, firm: "Evercore"))
        #expect(new.program == .sa2027 && new.opens == "2026-10-30" && store.applications.count == 3)
        // Editing one moves it to its new kind and may rename the firm.
        let moved = try #require(store.setDate("2026-12-01", of: .opens, firm: "Lazard Frères", entry: (tracked.id, .closes)))
        #expect(moved.id == tracked.id && moved.firm == "Lazard Frères" && moved.opens == "2026-12-01" && moved.closes == nil)
        #expect(moved.stage == .applied)
        // Deleting one clears that date and leaves the rest.
        store.clearDate(.opens, entry: tracked.id)
        let cleared = try #require(store.applications.first { $0.id == tracked.id })
        #expect(cleared.opens == nil && cleared.stage == .applied && cleared.firm == "Lazard Frères")
    }
}
