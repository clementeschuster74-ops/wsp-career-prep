import Foundation
import Testing
@testable import WSPPrep

/// ApplicationsStore against src/data/applications.ts and src/data/applications.test.ts: the checks on
/// a saved list (a damaged entry is dropped or repaired without costing the others, the 500 cap, an id
/// seen twice), the date and link cleaning (the link cases are `new URL(…).href`'s own outputs), saving,
/// replacing and removing, and the saved text. Each store test uses its own UserDefaults suite, never
/// the real one.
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
        firm: "Goldman Sachs", role: "2028 Summer Analyst", stage: .applied, applied: "2026-10-01"
    )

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
              {"id":"good","firm":"Goldman Sachs","role":"2028 Summer Analyst","stage":"applied","applied":"2026-10-01","next":null,"link":"","notes":"","updated":5},
              {"id":"good","firm":"Duplicate id","role":"2028 Summer Analyst","stage":"applied","applied":"2026-10-01","next":null,"link":"","notes":""},
              {"id":"no-firm","firm":"  ","stage":"applied"},
              {"id":"bad id!","firm":"Goldman Sachs"},
              null,
              {"id":"repaired","firm":"  Evercore  ","stage":"hired","applied":"2026-02-30","next":"soon","link":"javascript:alert(1)","notes":7,"updated":null}
            ]}
            """#, forKey: "applications")
            #expect(ApplicationsStore(defaults: defaults).applications == [
                JobApplication(
                    id: "good", firm: "Goldman Sachs", role: "2028 Summer Analyst", stage: .applied,
                    applied: "2026-10-01", next: nil, link: "", notes: "", updated: 5
                ),
                JobApplication(
                    id: "repaired", firm: "Evercore", role: "", stage: .notApplied, applied: nil, next: nil,
                    link: "", notes: "", updated: 0
                ),
            ])
        }
    }

    @Test func eachFieldIsCheckedAndCut() {
        let long = String(repeating: "x", count: 600)
        let text = #"""
        {"v":1,"items":[
          {"id":"a","firm":" \#(long) ","role":"\#(long)","stage":"offer","applied":"2024-02-29","next":"2023-02-29",
           "link":"goldmansachs.com","notes":"  \#(String(repeating: "n", count: 2100))","updated":-4},
          {"id":"b","firm":"Lazard","link":"https://example.com/\#(long)","updated":"soon","stage":7}
        ]}
        """#
        let apps = ApplicationsStore.read(Progress.parse(Data(text.utf8)))
        #expect(apps.count == 2)
        #expect(apps[0].firm == String(repeating: "x", count: 80))
        #expect(apps[0].role == String(repeating: "x", count: 120))
        #expect(apps[0].stage == .offer)
        #expect(apps[0].applied == "2024-02-29")
        #expect(apps[0].next == nil)
        #expect(apps[0].link == "https://goldmansachs.com/")
        // Notes are cut, not trimmed.
        #expect(apps[0].notes == "  " + String(repeating: "n", count: 1998))
        #expect(apps[0].updated == 0)
        #expect(apps[1].link == "")
        #expect(apps[1].updated == 0)
        #expect(apps[1].stage == .notApplied)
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

    // MARK: Saving

    @Test func savingAddsEditsByIdAndRemoves() throws {
        try withSuite { defaults in
            let store = ApplicationsStore(defaults: defaults)
            let added = try #require(store.save(
                ApplicationDraft(firm: draft.firm, role: draft.role, stage: .applied, applied: draft.applied, link: "goldmansachs.com/careers"),
                now: 10
            ))
            #expect(added.link == "https://goldmansachs.com/careers")
            #expect(added.updated == 10)
            var edit = ApplicationDraft(added)
            edit.stage = .interview
            edit.next = "2026-11-03"
            store.save(edit, now: 20)
            var expected = added
            expected.stage = .interview
            expected.next = "2026-11-03"
            expected.updated = 20
            #expect(store.applications == [expected])

            // No firm, a link that isn't http(s), a date that isn't a day (kept as none), an id that can't be one.
            #expect(store.save(ApplicationDraft(firm: " ")) == nil)
            #expect(store.save(ApplicationDraft(firm: "Lazard", link: "javascript:alert(1)")) == nil)
            #expect(store.save(ApplicationDraft(id: "bad id!", firm: "Lazard")) == nil)
            #expect(store.save(ApplicationDraft(firm: "Lazard", applied: "2026-02-30"))?.applied == nil)
            store.remove(store.applications[1].id)
            #expect(store.applications == [expected])

            store.remove(added.id)
            #expect(store.applications.isEmpty)
            let file = try saved(defaults)
            #expect(file["v"] as? Int == 1)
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
                firm: "J.P. Morgan", role: "Summer Analyst", stage: .superday, applied: "2026-10-01",
                link: "https://careers.jpmorgan.com/us/en/students", notes: "Ask for Priya \"in markets\""
            ), now: 1_761_200_000_123)
            let text = try #require(defaults.string(forKey: "applications"))
            #expect(text.contains("https://careers.jpmorgan.com/us/en/students"))
            #expect(text.contains(#""next":null"#))
            let item = try #require(items(defaults).first)
            #expect(item["firm"] as? String == "J.P. Morgan")
            #expect(item["stage"] as? String == "superday")
            #expect(item["applied"] as? String == "2026-10-01")
            #expect(item["next"] is NSNull)
            #expect(item["updated"] as? Int == 1_761_200_000_123)
            #expect(Set(item.keys) == ["id", "firm", "role", "stage", "applied", "next", "link", "notes", "updated"])
            #expect(ApplicationsStore(defaults: defaults).applications == store.applications)
        }
    }

    @Test func applicationsApplyWithoutStorage() throws {
        let store = ApplicationsStore(defaults: nil)
        store.save(draft)
        #expect(store.applications.count == 1)
    }

    // MARK: Status

    @Test func aStatusSetOnAListedFirmIsSavedAndBackToNotAppliedGoesWhenNothingElseIsWritten() throws {
        try withSuite { defaults in
            let store = ApplicationsStore(defaults: defaults)
            let row = ApplicationsLogic.Row(key: "Goldman Sachs", firm: "Goldman Sachs")
            store.setStage(.offer, of: row)
            let app = try #require(store.applications.first)
            #expect(store.applications.count == 1)
            #expect(app.firm == "Goldman Sachs")
            #expect(app.stage == .offer)
            #expect(app.role == "" && app.applied == nil && app.next == nil && app.link == "" && app.notes == "")

            // The same status again changes nothing.
            store.setStage(.offer, of: ApplicationsLogic.Row(key: app.id, firm: app.firm, app: app))
            #expect(store.applications.first?.updated == app.updated)

            store.setStage(.notApplied, of: ApplicationsLogic.Row(key: app.id, firm: app.firm, app: app))
            #expect(store.applications.isEmpty)
            let remaining = try items(defaults)
            #expect(remaining.isEmpty)
        }
    }

    @Test func backToNotAppliedKeepsWhatWasWrittenAndTheStudentsOwnFirms() throws {
        let store = ApplicationsStore(defaults: nil)
        let noted = try #require(store.save(ApplicationDraft(firm: "Lazard", stage: .applied, notes: "Met Sam")))
        let own = try #require(store.save(ApplicationDraft(firm: "Blackstone", stage: .applied)))
        store.setStage(.notApplied, of: ApplicationsLogic.Row(key: noted.id, firm: noted.firm, app: noted))
        store.setStage(.notApplied, of: ApplicationsLogic.Row(key: own.id, firm: own.firm, app: own))
        #expect(store.applications.map(\.stage) == [.notApplied, .notApplied])
        #expect(store.applications.map(\.firm) == ["Lazard", "Blackstone"])
    }
}

/// The firm list (src/data/firms.ts) and what Applications.tsx shows of it.
@MainActor
struct ApplicationsLogicTests {
    private func store(_ drafts: [(ApplicationDraft, Double)]) -> ApplicationsStore {
        let store = ApplicationsStore(defaults: nil)
        for (draft, now) in drafts { store.save(draft, now: now) }
        return store
    }

    /// Goldman (applied, next date), Evercore (offer), Lazard (interview, next date), and Blackstone,
    /// which isn't listed.
    private var tracked: ApplicationsStore {
        store([
            (ApplicationDraft(firm: "Goldman Sachs", role: "Summer Analyst", stage: .applied, applied: "2026-10-01", next: "2026-11-03"), 10),
            (ApplicationDraft(firm: "Evercore", stage: .offer), 30),
            (ApplicationDraft(firm: "Lazard", stage: .interview, next: "2026-10-20"), 20),
            (ApplicationDraft(firm: "Blackstone", stage: .applied), 40),
        ])
    }

    private func firms(_ groups: [ApplicationsLogic.Group], _ id: Firms.GroupID) -> [String] {
        groups.first { $0.id == id }?.rows.map(\.firm) ?? []
    }

    /// 12:00 on 2026-10-14 where the test runs, as GoalsStoreTests builds its times.
    private var now: Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: 2026, month: 10, day: 14, hour: 12))!
    }

    // MARK: The firm list

    @Test func firmNamesMatchTheListWhateverTheirCaseSpacingOrPunctuation() {
        #expect(Firms.listed("JP Morgan")?.group == .bulgeBracket)
        #expect(Firms.listed("JP Morgan")?.name == "J.P. Morgan")
        #expect(Firms.listed("moelis and company")?.name == "Moelis & Company")
        #expect(Firms.listed("societe generale")?.name == "Société Générale")
        #expect(Firms.listed("  GOLDMAN   sachs ")?.name == "Goldman Sachs")
        #expect(Firms.listed("Blackstone") == nil)
        #expect(Firms.key("Moelis & Company") == "moelisandcompany")
        #expect(Firms.key("Société Générale") == "societegenerale")
    }

    /// The same banks, groups and order as firms.ts.
    @Test func theListIsTheWebs() throws {
        let ts = try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../src/data/firms.ts"), encoding: .utf8)
        let web = ts.matches(of: /id: '([a-z-]+)',\s*label: '([^']+)',\s*firms: \[([^\]]*)\]/).map { match in
            (id: String(match.1), label: String(match.2), firms: match.3.matches(of: /'([^']+)'/).map { String($0.1) })
        }
        #expect(web.count == 4)
        #expect(Firms.groups.map(\.id.rawValue) == web.map(\.id))
        #expect(Firms.groups.map(\.label) == web.map(\.label))
        #expect(Firms.groups.map(\.firms) == web.map(\.firms))
        #expect(Firms.all.count == 48)
    }

    // MARK: Rows

    @Test func everyListedFirmIsARowAndAnApplicationReplacesItsFirm() {
        let groups = ApplicationsLogic.groups([])
        #expect(groups.map(\.id) == [.bulgeBracket, .eliteBoutique, .middleMarket, .more, .yours])
        #expect(groups.map(\.rows.count) == [8, 8, 10, 22, 0])
        #expect(groups.flatMap(\.rows).allSatisfy { $0.app == nil && $0.stage == .notApplied })
        #expect(groups.last?.label == "Your firms")

        let store = tracked
        // A second application at Goldman is a second row; "JP Morgan" lands on J.P. Morgan, as typed.
        store.save(ApplicationDraft(firm: "Goldman Sachs", role: "Spring Week", stage: .applied))
        store.save(ApplicationDraft(firm: "JP Morgan", stage: .applied))
        let rows = ApplicationsLogic.groups(store.applications)
        #expect(firms(rows, .bulgeBracket) == ["Bank of America", "Barclays", "Citi", "Deutsche Bank", "Goldman Sachs", "Goldman Sachs", "JP Morgan", "Morgan Stanley", "UBS"])
        #expect(firms(rows, .eliteBoutique).contains("Evercore"))
        #expect(firms(rows, .yours) == ["Blackstone"])
        #expect(rows.flatMap(\.rows).filter { $0.app != nil }.count == 6)
    }

    // MARK: Show, search and sort

    @Test func showPicksTheApplicationsAtAStatusAndCountsThem() {
        let apps = tracked.applications
        let groups = ApplicationsLogic.groups(apps)
        #expect(ApplicationsLogic.Show.options.map(\.label) == ["All firms", "My applications", "Applied", "Online test", "Interview", "Superday", "Offer", "Rejected"])
        let counts = ApplicationsLogic.Show.options.map { ApplicationsLogic.count($0, groups, apps) }
        #expect(counts == [49, 4, 2, 0, 1, 0, 1, 0])

        func shown(_ show: ApplicationsLogic.Show) -> [ApplicationsLogic.Group] {
            ApplicationsLogic.visible(groups, show: show, query: "", sort: .firm)
        }
        #expect(shown(.all).map(\.id) == [.bulgeBracket, .eliteBoutique, .middleMarket, .more, .yours])
        #expect(shown(.mine).map(\.id) == [.bulgeBracket, .eliteBoutique, .yours])
        #expect(firms(shown(.mine), .eliteBoutique) == ["Evercore", "Lazard"])
        #expect(shown(.stage(.offer)).map(\.id) == [.eliteBoutique])
        #expect(firms(shown(.stage(.offer)), .eliteBoutique) == ["Evercore"])
        #expect(shown(.stage(.superday)).isEmpty)
    }

    @Test func searchIgnoresCaseSpacingAndPunctuationAndReadsTheRole() {
        let groups = ApplicationsLogic.groups(tracked.applications)
        func found(_ query: String) -> [String] {
            ApplicationsLogic.visible(groups, show: .all, query: query, sort: .firm).flatMap(\.rows).map(\.firm)
        }
        #expect(found("goldman") == ["Goldman Sachs"])
        #expect(found("SACHS") == ["Goldman Sachs"])
        #expect(found("moelis and") == ["Moelis & Company"])
        #expect(found("j.p.") == ["J.P. Morgan"])
        #expect(found("summer analyst") == ["Goldman Sachs"])
        #expect(found("zzz").isEmpty)
        // A query with no letter or digit matches everything.
        #expect(found("  ").count == 49)
        #expect(found("--").count == 49)
    }

    @Test func eachSortOrdersAGroupAsTheWebDoes() {
        let groups = ApplicationsLogic.groups(tracked.applications)
        func elite(_ sort: ApplicationsLogic.Sort) -> [String] {
            firms(ApplicationsLogic.visible(groups, show: .all, query: "", sort: sort), .eliteBoutique)
        }
        let rest = ["Centerview Partners", "Moelis & Company", "Perella Weinberg Partners", "PJT Partners", "Qatalyst Partners", "Rothschild & Co"]
        #expect(elite(.firm) == ["Centerview Partners", "Evercore", "Lazard", "Moelis & Company", "Perella Weinberg Partners", "PJT Partners", "Qatalyst Partners", "Rothschild & Co"])
        #expect(elite(.stage) == ["Evercore", "Lazard"] + rest)
        #expect(elite(.next) == ["Lazard", "Centerview Partners", "Evercore"] + rest.dropFirst())
        #expect(elite(.updated) == ["Evercore", "Lazard"] + rest)

        let bulge = firms(ApplicationsLogic.visible(groups, show: .all, query: "", sort: .stage), .bulgeBracket)
        #expect(bulge.first == "Goldman Sachs")
        #expect(ApplicationsLogic.Sort.allCases.map(\.label) == ["Firm A–Z", "Furthest along", "Next date", "Last updated"])
    }

    @Test func furthestAlongRanksTheStatuses() {
        let apps = store(ApplicationStage.allCases.enumerated().map { (ApplicationDraft(firm: "Firm \($0.offset)", stage: $0.element), Double($0.offset)) }).applications
        let sorted = ApplicationsLogic.visible(ApplicationsLogic.groups(apps), show: .mine, query: "", sort: .stage).last?.rows ?? []
        #expect(sorted.map(\.stage) == [.offer, .superday, .interview, .onlineTest, .applied, .rejected, .notApplied])
    }

    @Test func moreBanksStartsFoldedOnlyInAllFirmsWithNothingSearched() {
        #expect(ApplicationsLogic.startsFolded(.more, show: .all, query: ""))
        #expect(ApplicationsLogic.startsFolded(.more, show: .all, query: " ,"))
        #expect(!ApplicationsLogic.startsFolded(.more, show: .all, query: "hsbc"))
        #expect(!ApplicationsLogic.startsFolded(.more, show: .mine, query: ""))
        #expect(!ApplicationsLogic.startsFolded(.bulgeBracket, show: .all, query: ""))
        #expect(!ApplicationsLogic.startsFolded(.yours, show: .all, query: ""))
    }

    // MARK: Words

    @Test func emptyStatesSayWhatToDo() {
        #expect(ApplicationsLogic.empty(show: .stage(.offer), query: "").title == "None at Offer yet")
        #expect(ApplicationsLogic.empty(show: .stage(.offer), query: "").message == "Try another search, or see every firm.")
        #expect(ApplicationsLogic.empty(show: .mine, query: "").title == "No applications yet")
        #expect(ApplicationsLogic.empty(show: .mine, query: "").message == "Set a firm’s status in All firms as you apply, or add a firm that isn’t listed.")
        #expect(ApplicationsLogic.empty(show: .mine, query: "  lazard ").title == "Nothing matches “lazard”")
        #expect(ApplicationsLogic.empty(show: .mine, query: "lazard").message == "Try another search, or see every firm.")
        #expect(ApplicationsLogic.empty(show: .stage(.interview), query: "x").title == "Nothing matches “x”")
    }

    @Test func datesInARowReadAsTheWebsDo() {
        #expect(ApplicationsLogic.dayLabel("2026-10-01", now: now) == "Oct 1")
        #expect(ApplicationsLogic.dayLabel("2027-01-05", now: now) == "Jan 5, 2027")
        #expect(ApplicationsLogic.dayLabel("2025-09-30", now: now) == "Sep 30, 2025")
        #expect(ApplicationsLogic.nextLabel("2026-10-20", now: now) == "Next Oct 20, in 6 days")
        #expect(ApplicationsLogic.nextLabel("2026-10-15", now: now) == "Next Oct 15, tomorrow")
        #expect(ApplicationsLogic.nextLabel("2026-10-14", now: now) == "Next Oct 14, today")
        #expect(ApplicationsLogic.nextLabel("2026-10-13", now: now) == "Next Oct 13, passed")
        #expect(ApplicationsLogic.nextLabel("2027-01-05", now: now) == "Next Jan 5, 2027, in 83 days")
    }

    @Test func aRowsSecondLineJoinsTheRoleAndDates() throws {
        let store = tracked
        let goldman = try #require(store.applications.first)
        #expect(ApplicationsLogic.details(goldman, now: now) == ["Summer Analyst", "Applied Oct 1", "Next Nov 3, in 20 days"])
        #expect(ApplicationsLogic.details(store.applications[1], now: now).isEmpty)
        #expect(ApplicationsLogic.details(store.applications[2], now: now) == ["Next Oct 20, in 6 days"])
        #expect(ApplicationsLogic.details(nil, now: now).isEmpty)
    }

    @Test func theStatusesAreTheWebsInOrder() {
        #expect(ApplicationStage.allCases.map(\.rawValue) == ["not-applied", "applied", "online-test", "interview", "superday", "offer", "rejected"])
        #expect(ApplicationStage.allCases.map(\.label) == ["Not applied", "Applied", "Online test", "Interview", "Superday", "Offer", "Rejected"])
    }
}
