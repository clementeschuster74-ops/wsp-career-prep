import Foundation
import Testing
@testable import WSPPrep

/// The tracker's firm list (src/data/firms.ts), its rows and filters (Applications.tsx and its
/// test), the job feed's reading (src/data/jobFeeds.test.ts), US places (usLocations.test.ts) and
/// program names (programName.test.ts), with the web tests' own vectors.
@MainActor
struct ApplicationsLogicTests {
    // MARK: The firm list

    @Test func firmNamesMatchTheListWhateverTheirCaseSpacingOrPunctuation() {
        #expect(Firms.listed("JP Morgan")?.group == .bulgeBracket)
        #expect(Firms.listed("JP Morgan")?.name == "J.P. Morgan")
        #expect(Firms.listed("moelis and company")?.name == "Moelis & Company")
        #expect(Firms.listed("societe generale")?.name == "Société Générale")
        #expect(Firms.listed("Blackstone") == nil)
    }

    /// The same banks, tiers and order as firms.ts.
    @Test func theListIsTheWebs() throws {
        let ts = try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../src/data/firms.ts"), encoding: .utf8)
        let web = ts.matches(of: /id: '([a-z-]+)',\s*label: '([^']+)',\s*firms: \[([^\]]*)\]/).map { match in
            (id: String(match.1), label: String(match.2), firms: match.3.matches(of: /'([^']+)'/).map { String($0.1) })
        }
        #expect(web.count == 4)
        #expect(Firms.groups.map(\.id.rawValue) == web.map(\.id))
        #expect(Firms.groups.map(\.label) == web.map(\.label))
        #expect(Firms.groups.map(\.firms) == web.map(\.firms))
    }

    // MARK: Rows

    private func posting(_ n: Int, _ role: String, firm: String = "Goldman Sachs", opened: String? = nil,
                         closes: String? = nil, closed: Bool = false, location: String = "New York") -> FeedPosting {
        FeedPosting(id: String(format: "%024x", n), firm: firm, program: .sa2027, role: role,
                    url: "https://higher.gs.com/roles/\(n)", location: location, opened: opened, closes: closes, closed: closed)
    }

    @Test func everyListedFirmIsARowAndOnlyThisProgramsEntriesShow() {
        let store = ApplicationsStore(defaults: nil)
        store.save(ApplicationDraft(firm: "Goldman Sachs", program: .sa2027, role: "B", stage: .applied))
        store.save(ApplicationDraft(firm: "goldman sachs", program: .sa2027, role: "A", stage: .offer))
        store.save(ApplicationDraft(firm: "Lazard", program: .ft2027, stage: .applied))
        store.save(ApplicationDraft(firm: "Blackstone", program: .sa2027, stage: .applied))
        let groups = ApplicationsLogic.groups(store.applications, program: .sa2027,
                                              postings: [posting(1, "2027 Summer Analyst")])
        #expect(groups.map(\.label) == ["Bulge Bracket", "Elite Boutique", "Middle Market", "Regionals"])
        #expect(groups.map(\.rows.count) == [9, 10, 44, 14])
        let goldman = groups[0].rows.filter { Firms.key($0.firm) == "goldmansachs" }
        // Two entries at a firm are two rows by role; the postings go on the first only.
        #expect(goldman.map { $0.app?.role } == ["A", "B"])
        #expect(goldman.map(\.postings.count) == [1, 0])
        // Lazard's entry is in another program; Blackstone isn't listed, so it stays saved, not shown.
        #expect(groups[1].rows.first { $0.firm == "Lazard" }?.app == nil)
        #expect(!groups.flatMap(\.rows).contains { $0.firm == "Blackstone" })
        #expect(store.applications.count == 4)
    }

    /// ISO posting times with a zone read as the ISO 8601 formatter reads them (Z, offsets,
    /// fractions); without one, in local time as JavaScript reads them, seconds or not.
    @Test func isoPostingTimesGiveTheirLocalDay() throws {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        let url = "https://jobs.lever.co/firm/1"
        for text in ["2026-10-18T09:00:00Z", "2026-10-18T23:30:00.123-05:00", "2026-10-18T01:00:00+02:00", "2026-10-18T00:30:00.500Z"] {
            let at = try #require(fractional.date(from: text) ?? plain.date(from: text), "\(text)")
            #expect(JobFeeds.openedOn(text, url: url, refreshed: 0) == Activity.dayKey(at.timeIntervalSince1970 * 1000), "\(text)")
        }
        let local = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 18, hour: 23, minute: 30)))
        for text in ["2026-10-18T23:30", "2026-10-18T23:30:00", "2026-10-18T23:30:00.250"] {
            #expect(JobFeeds.openedOn(text, url: url, refreshed: 0) == Activity.dayKey(local.timeIntervalSince1970 * 1000), "\(text)")
        }
        #expect(JobFeeds.openedOn("2026-10-18Tnoon", url: url, refreshed: 0) == nil)
    }

    @Test func postingsFillTheCellsTheStudentLeftEmpty() {
        let p = posting(1, "Investment Banking Summer Analyst", opened: "2026-10-20", closes: "2026-11-15", location: "New York")
        let shown = ApplicationsLogic.shown(ApplicationsLogic.Row(key: "g", firm: "Goldman Sachs", postings: [p], live: true))
        #expect(shown.role == "Investment Banking Summer Analyst")
        #expect(shown.link == "https://higher.gs.com/roles/1")
        #expect(shown.opens == "2026-10-20" && shown.closes == "2026-11-15" && shown.locations == "New York")
        // The student's own program name wins and never links to another program.
        let mine = JobApplication(id: "a1", firm: "Goldman Sachs", program: .sa2027, role: "My own name", stage: .notApplied,
                                  opens: nil, closes: nil, lastYear: nil, applied: nil, latest: "", locations: "",
                                  coverLetter: nil, link: "", notes: "", starred: false, updated: 0)
        let own = ApplicationsLogic.shown(ApplicationsLogic.Row(key: "g", firm: "Goldman Sachs", app: mine, postings: [p]))
        #expect(own.role == "My own name" && own.link == "" && own.opens == "2026-10-20")
        // A posting that came down: no link.
        let gone = ApplicationsLogic.shown(ApplicationsLogic.Row(key: "g", firm: "Goldman Sachs", postings: [posting(2, "X", closed: true)]))
        #expect(gone.link == "")
    }

    @Test func theSearchAndFiltersPickRows() {
        let store = ApplicationsStore(defaults: nil)
        store.save(ApplicationDraft(firm: "Evercore", stage: .applied, opens: "2026-10-20", locations: "New York, Chicago", coverLetter: .required))
        store.save(ApplicationDraft(firm: "Lazard", stage: .offer, opens: "2026-10-01", closes: "2026-10-10"))
        let groups = ApplicationsLogic.groups(store.applications, program: .sa2027)
        let today = "2026-10-24"
        let firms = { (q: ApplicationsLogic.Query) in
            ApplicationsLogic.visible(groups, view: q, today: today).flatMap(\.rows).map(\.firm)
        }
        #expect(firms(.init(status: [.applied, .offer])) == ["Evercore", "Lazard"])
        #expect(firms(.init(open: .open)) == ["Evercore"])
        #expect(firms(.init(open: .recent)) == ["Evercore"])
        #expect(firms(.init(places: ["chicago"])) == ["Evercore"])
        #expect(firms(.init(cover: .required)) == ["Evercore"])
        #expect(firms(.init(query: "laz ard")) == ["Lazard"])
        #expect(firms(.init(query: "new york")) == ["Evercore"])
        #expect(firms(.init(query: "nothing")).isEmpty)
        #expect(ApplicationsLogic.places(groups, picked: ["boston"]) == ["boston", "Chicago", "New York"])
        #expect(ApplicationsLogic.empty(.init(program: .ft2028)) == "Nothing in Full-Time Programs 2028 matches these filters")
        #expect(ApplicationsLogic.empty(.init(query: " zz ")) == "Nothing matches “zz”")
    }

    @Test func aLinksParametersAreTheView() {
        let q = ApplicationsLogic.Query(params: ["program": "sa-2028", "status": "applied,offer,nope", "open": "recent",
                                                 "loc": "New York,Boston", "cover": "required", "q": "lazard"])
        #expect(q.program == .sa2028 && q.status == [.applied, .offer] && q.open == .recent)
        #expect(q.places == ["New York", "Boston"] && q.cover == .required && q.query == "lazard")
        #expect(ApplicationsLogic.Query(params: ["program": "sa-2099"]).program == .sa2027)
    }

    // MARK: The job feed (jobFeeds.test.ts)

    @Test(arguments: [
        ("2028 Summer Analyst (New York)", "sa-2028"),
        ("Banking - Investment Banking, Summer Analyst, Hong Kong – APAC, 2027", "sa-2027"),
        ("Investment Banking - Summer Internship Program, Tokyo - Japan, 2027", "sa-2027"),
        ("Mizuho | Greenhill - Investment Banking Internship 2027 (Stockholm)", "sa-2027"),
        ("2027 Summer Financial Analyst (Class of 2028), Corporate Valuation Advisory Services", "sa-2027"),
        ("Investment Banking Summer Analyst, Class of 2028", "sa-2027"),
        ("Investment Banking Financial Analyst | Atlanta, Business Services (Class of 2027)", "ft-2027"),
        ("2027 | EMEA | Frankfurt | Investment Banking, Classic | New Analyst", "ft-2027"),
        ("2027 July Strategic Insights Full Time Analyst (San Francisco)", "ft-2027"),
        ("Banking, Investment Banking, Full Time Analyst, Paris, France 2027", "ft-2027"),
        ("2028 | Japan | Tokyo | Investment Banking | New Analyst", "ft-2028"),
        ("2027 Technology, Media & Telecom Investment Banking Summer Analyst", "sa-2027"),
        ("Investment Banking Summer Analyst (Rising Seniors) 2027", "sa-2027"),
        ("2027 Technology Summer Analyst Program", ""),
        ("Investment Banking Early Insight Program", "insight"),
        ("Sophomore Discovery Day", "insight"),
        ("Investment Banking Summer Analyst", ""),
        ("Internship - Automotive Investment Banking - Dubai", ""),
        ("2026 Investment Banking Summer Analyst", ""),
        ("2027/2028 Investment Banking Summer Analyst", ""),
        ("2027 | Americas | Chicago | Investment Banking | Summer Associate", ""),
        ("2027 | EMEA | Paris | Investment Banking, Classic | Seasonal/Off Cycle Internship", ""),
        ("Banking, Investment Banking, Placement Analyst, Madrid - Spain 2027", ""),
        ("2027 Off-Cycle Analyst (Singapore)", ""),
        ("2027 Equity Research Summer Analyst", ""),
        ("2027 Investment Banking Operations Summer Analyst", ""),
        ("Investment Banking Vice President", ""),
    ])
    func programOfATitle(_ title: String, _ program: String) {
        #expect((JobFeeds.programOf(title)?.rawValue ?? "") == program)
    }

    /// Local noon on 2026-10-20, as the web test's `refreshed`.
    private var refreshed: Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: 2026, month: 10, day: 20, hour: 12))!.timeIntervalSince1970 * 1000
    }

    private func source(_ company: String, _ extra: [String: Any] = [:]) -> [String: Any] {
        ["id": company, "company": company, "firmType": "ib", "url": "https://example.com/careers", "updatedAt": refreshed / 1000,
         "error": "", "stale": false, "group": "bb", "coverage": "live"].merging(extra) { $1 }
    }

    private func job(_ n: Int, _ company: String, _ role: String, _ extra: [String: Any] = [:]) -> [String: Any] {
        ["id": String(format: "%024x", n), "role": role, "company": company, "firmType": "ib", "location": "New York", "posted": "",
         "url": "https://example.wd1.myworkdayjobs.com/job/\(n)", "group": "bb"].merging(extra) { $1 }
    }

    private func feeds(_ sources: [[String: Any]], _ jobs: [[String: Any]]) -> JobFeeds.Feeds {
        let data = try! JSONSerialization.data(withJSONObject: ["sources": sources, "jobs": jobs])
        return JobFeeds.readFeeds(Progress.parse(data)!, now: refreshed + 60_000)
    }

    @Test func postingsAreMatchedToListedFirmsDatedAndChecked() {
        let f = feeds([
            source("Moelis & Co."),
            source("Citi", ["updatedAt": refreshed / 1000 + 0.908596]),
            source("Goldman Sachs", ["error": "Could not refresh this firm."]),
            source("Greenhill"),
            source("Houlihan Lokey"),
            source("Houlihan Lokey", ["id": "hl-lateral", "error": "Could not refresh this firm."]),
            source("Baird", ["updatedAt": (refreshed + 10 * 60_000) / 1000]),
            source("Blackstone", ["firmType": "pe"]),
            source("Lazard", ["coverage": "website", "updatedAt": 0]),
        ], [
            job(1, "Moelis & Co.", "2027 Summer Analyst", ["posted": "Posted Today"]),
            job(2, "Citi", "2027 Investment Banking Summer Analyst", ["posted": "Posted 3 Days Ago"]),
            job(3, "Citi", "2028 Investment Banking Summer Analyst", ["posted": "Posted Yesterday"]),
            job(4, "Citi", "2027 Full-Time Analyst", ["posted": "Posted 30+ Days Ago"]),
            job(5, "Citizens", "2027 Summer Analyst"),
            job(6, "Blackstone", "2027 Summer Analyst", ["firmType": "pe"]),
            job(7, "Greenhill", "2027 Greenhill Summer Analyst"),
            job(8, "Citi", "2027 Summer Analyst", ["url": "http://jobs.citi.com/1"]),
            job(9, "Raine Group", "2027 Summer Analyst", ["posted": "2026-10-18T09:00:00", "url": "https://jobs.lever.co/raine/1"]),
            job(10, "LionTree", "2027 Summer Analyst", ["posted": "2026-10-18T09:00:00Z", "url": "https://job-boards.greenhouse.io/liontree/jobs/1"]),
            job(11, "Goldman Sachs", "2027 Summer Analyst", ["posted": "Posted Today"]),
            job(12, "Houlihan Lokey", "2027 Summer Analyst", ["posted": "Posted Today"]),
            job(13, "Baird", "2027 Summer Analyst", ["posted": "Posted Today"]),
            job(14, "Citi", "2027 Summer Analyst", ["posted": "2026-02-30"]),
            job(1, "Citi", "Duplicate id 2027 Summer Analyst"),
        ])
        #expect(f.firms.sorted() == ["Citi", "Mizuho", "Moelis & Company"])
        #expect(f.updatedAt == refreshed + 909)
        let got = f.postings.map { [$0.firm, $0.program.rawValue, $0.opened ?? "-"] }
        #expect(got == [
            ["Moelis & Company", "sa-2027", "2026-10-20"],
            ["Citi", "sa-2027", "2026-10-17"],
            ["Citi", "sa-2028", "2026-10-19"],
            ["Citi", "ft-2027", "-"],
            ["Citizens", "sa-2027", "-"],
            ["Mizuho", "sa-2027", "-"],
            ["Raine Group", "sa-2027", "2026-10-18"],
            ["LionTree", "sa-2027", "-"],
            ["Goldman Sachs", "sa-2027", "-"],
            ["Houlihan Lokey", "sa-2027", "-"],
            ["Baird", "sa-2027", "-"],
            ["Citi", "sa-2027", "-"],
        ])
    }

    @Test func theTrackerFeedAddsDeadlinesAndPostingsThatCameDownOnlyUSPlacesStay() {
        let f = feeds([source("Evercore"), source("Lazard")], [
            job(1, "Evercore", "2028 Summer Analyst", ["closes": "2026-11-15"]),
            job(2, "Lazard", "2027 Summer Analyst", ["closes": "2026-09-30", "closed": true]),
            job(3, "Lazard", "2027 Spring Insight Programme", ["location": "London, United Kingdom"]),
            job(4, "Evercore", "2028 Summer Analyst", ["location": "New York; London", "closes": "soon"]),
        ])
        #expect(f.postings.map { "\($0.firm) \($0.program.rawValue) \($0.closes ?? "-") \($0.closed) \($0.location)" } == [
            "Evercore sa-2028 2026-11-15 false New York",
            "Lazard sa-2027 2026-09-30 true New York",
            "Evercore sa-2028 - false New York",
        ])
    }

    @Test func aBankReadOnDifferentDaysIsReadButItsRelativeDatesDontCount() {
        let f = feeds([source("Citi"), source("Citi", ["id": "citi-campus", "updatedAt": refreshed / 1000 - 86_400])],
                      [job(1, "Citi", "2027 Summer Analyst", ["posted": "Posted Today"])])
        #expect(f.firms == ["Citi"])
        #expect(f.postings.first?.opened == nil)
    }

    @Test func postingsForIsOneFirmAndProgramNewestFirstUndatedLastThenAToZ() {
        let list = [
            posting(1, "b"), posting(2, "a"), posting(3, "old", opened: "2026-09-01"), posting(4, "new", opened: "2026-10-01"),
            FeedPosting(id: String(format: "%024x", 5), firm: "Goldman Sachs", program: .ft2027, role: "other", url: "https://x.com",
                        location: "", opened: "2026-10-02", closes: nil, closed: false),
        ]
        #expect(JobFeeds.postingsFor(list, firm: "Goldman Sachs", program: .sa2027).map(\.role) == ["new", "old", "a", "b"])
    }

    @Test func aSavedFeedReadsBackAndDropsWhatIsWrong() {
        let good = #"{"id":"\#(String(format: "%024x", 1))","firm":"Citi","program":"sa-2027","role":"2027 Summer Analyst","url":"https://jobs.citi.com/1","location":"New York","opened":null,"closes":null,"closed":false}"#
        let text = #"{"v":1,"fetchedAt":1,"data":{"updatedAt":5,"firms":["Citi","Nowhere"],"postings":[\#(good),{"id":"bad"},null]}}"#
        let feeds = JobFeedStore.readCache(Progress.parse(Data(text.utf8))!)
        #expect(feeds?.firms == ["Citi"])
        #expect(feeds?.postings.map(\.role) == ["2027 Summer Analyst"])
        #expect(JobFeedStore.readCache(Progress.parse(Data(#"{"v":2,"data":{}}"#.utf8))!) == nil)
    }

    // MARK: US places (usLocations.test.ts)

    @Test func theTrackerKeepsUSPostingsAndDropsThoseAbroad() {
        for us in ["New York", "New York, NY", "New York New York United States", "WI-Milwaukee", "IN-Evansville",
                   "Los Angeles, CA - Century City", "Washington, DC", "Bellevue, WA"] {
            #expect(JobFeeds.usLocation(us, title: "Summer Analyst") == us, "\(us)")
        }
        for abroad in ["London, UK", "London", "EUR-London", "Mumbai (NESCO), India", "Chiyoda-ku Tokyo Japan",
                       "Hong Kong  Hong Kong", "Luxembourg", "Toronto, Ontario, Canada", "Birmingham, United Kingdom"] {
            #expect(JobFeeds.usLocation(abroad, title: "Summer Analyst") == nil, "\(abroad)")
        }
        #expect(JobFeeds.usLocation("Atlanta, Georgia; London, UK", title: "Summer Analyst") == "Atlanta, Georgia")
        #expect(JobFeeds.usLocation("2 Locations", title: "Spring Insight Programme - London") == nil)
        #expect(JobFeeds.usLocation("2 Locations", title: "Summer Analyst - New York") == "2 Locations")
        #expect(JobFeeds.usLocation("", title: "Summer Analyst in our group") == "")
    }

    // MARK: Program names (programName.test.ts)

    @Test(arguments: [
        ("Banking, Investment Banking - Financial Institution Group (FIG), Summer Analyst, London, United Kingdom 2027", "Summer Analyst · FIG · London"),
        ("2028 Investment Banking Summer Analyst", "Summer Analyst"),
        ("2028 Summer Analyst (New York)", "Summer Analyst · New York"),
        ("LionTree - 2028 US Advisory Summer Analyst - NY", "Summer Analyst · New York"),
        ("Investment Banking, Full-Time Analyst, Dubai, UAE 2027", "Full-Time Analyst · Dubai"),
        ("Banking, Investment Banking, Real Estate, Summer Analyst, London, United Kingdom 2027", "Summer Analyst · Real Estate · London"),
        ("Banking - Investment Banking, Summer Associate, San Francisco Healthcare (North America – 2027)", "Summer Associate · Healthcare · San Francisco"),
        ("2027 | EMEA | Paris | Investment Banking, Classic, Consumer Retail Group | Seasonal/Off Cycle Internship", "Off-cycle Intern · Consumer Retail · Paris"),
        ("2027 Investment Banking Off-Cycle Internship (Frankfurt or Munich)", "Off-cycle Intern · Frankfurt / Munich"),
        ("Global Investment Banking – 2027 M&A Internship (April - June ), Frankfurt", "Internship · M&A · Frankfurt"),
        ("2028 Summer Financial Analyst - Financial Restructuring (Class of 2029) - New York", "Summer Analyst · Restructuring · New York"),
        ("2027 | Americas | Santiago | Investment Banking | Summer Analyst", "Summer Analyst · Santiago"),
        ("Banking - Investment Banking, Summer Analyst, Korea, Republic of – APAC, 2027", "Summer Analyst"),
        ("Banking - Investment Banking, LATAM Full-Time Analyst - NEW YORK, US 2027", "Full-Time Analyst · New York"),
        ("2027 Investment Banking Internship Program (Mexico City)", "Internship · Mexico City"),
        ("2027 Spring Insight Week - Corporate Finance", "Spring Insight Week"),
        ("Mizuho | Greenhill - Investment Banking Internship 2027 (Stockholm)", "Internship · Stockholm"),
        ("2027 Investment Banking Full-Time MBA Associate", "Investment Banking Full-Time MBA Associate"),
        ("2027", "2027"),
    ])
    func programName(_ title: String, _ short: String) {
        #expect(ProgramName.short(title) == short)
    }
}
