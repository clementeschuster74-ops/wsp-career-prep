import Foundation
import Testing
@testable import WSPPrep

/// src/components/resume/ResumeBuilder.test.tsx, as far as it applies to the native Resume Builder:
/// the not-connected state's heading, local and hosted copy, and recovery links (`ResumeConnection`).
struct ResumeBuilderTests {
    private static let local = URL(string: "http://127.0.0.1:18990")!
    private static let hosted = URL(string: "https://career.example")!

    @Test func explainsTheLocalLauncherWithNoGatewayAddress() {
        #expect(ResumeConnection.heading(hosted: ResumeConnection.isHosted(nil)) == "Resume Builder is not connected")
        #expect(ResumeConnection.message(hosted: false, regularWidth: true, mac: true).contains("“Start WSP Workspace.command”"))
        #expect(ResumeConnection.recovery(gateway: nil) == nil)
    }

    @Test func localCopyOffTheMacPointsToTheGatewayNotTheLauncher() {
        for (regular, place) in [(false, "in Profile › Gateway"), (true, "under Gateway in the profile menu")] {
            let message = ResumeConnection.message(hosted: false, regularWidth: regular, mac: false)
            #expect(message == "Start the Wall Street Prep workspace on your computer and set its address \(place), then reconnect. Your saved resumes stay in that workspace.")
            #expect(!message.contains("WSP"))
        }
    }

    @Test func linksTheLocalWorkspaceOnTheSamePage() {
        let link = ResumeConnection.recovery(gateway: Self.local)
        #expect(link?.label == "Open the full local workspace")
        #expect(link?.url.absoluteString == "http://127.0.0.1:18990/WSP%20Interview%20Prep.html#/resume-builder")
        #expect(!ResumeConnection.isHosted(URL(string: "http://localhost:18990")))
        #expect(!ResumeConnection.isHosted(URL(string: "http://[::1]:18990")))
    }

    @Test func offersHostedRecoveryWithoutLocalLauncherInstructions() {
        #expect(ResumeConnection.isHosted(Self.hosted))
        let message = ResumeConnection.message(hosted: true, regularWidth: true, mac: true)
        #expect(!message.contains("Start WSP Workspace.command"))
        #expect(message.contains("saved work is unchanged"))
        #expect(ResumeConnection.heading(hosted: true) == "Resume Builder couldn’t finish opening")
        let link = ResumeConnection.recovery(gateway: Self.hosted)
        #expect(link?.label == "Open editor directly")
        #expect(link?.url.absoluteString == "https://career.example/resume-builder/")
    }
}

/// The 2026-11-11 editor rebuild: the marks come from everything Review lists, only for the resume
/// the checks saw and for words unchanged since; section rows count real words; Design writes each
/// step differently; versions show their time.
@MainActor
struct ResumeEditorRebuildTests {
    private static func json(_ text: String) -> JSONValue { JSONValue.decoded(Data(text.utf8))! }

    private static let resume = json("""
    {"id":"r1","sections":[
      {"id":"s1","type":"personal","entries":[{"id":"p1","type":"personal","name":"Avery Lin","email":"a@x.com","phone":"555","website":"linkedin.com/in/a"}]},
      {"id":"s2","type":"experience","entries":[
        {"id":"e1","type":"experience","organization":"Bank","bullets":[{"id":"b1","type":"bullet","text":"Built a DCF"},
          {"id":"t1","type":"transaction","title":"Deal","bullets":[{"id":"b2","type":"bullet","text":"Ran comps"}]}]},
        {"id":"e2","type":"experience","organization":"Fund","bullets":[{"id":"b3","type":"bullet","text":"Sourced deals"}]}]},
      {"id":"s3","type":"education","entries":[{"id":"d1","type":"education","organization":"State University"}]},
      {"id":"s4","type":"skills","title":"Summary","entries":[{"id":"l1","type":"labeled","label":"","value":"Analyst with a focus on  credit."}]},
      {"id":"s5","type":"skills","entries":[{"id":"l2","type":"labeled","label":"Languages","value":"French"},{"id":"l3","type":"labeled","label":"Tools","value":"Excel"}]},
      {"id":"s6","type":"skills","entries":[]}
    ]}
    """)

    /// The shape `/api/analyze` answers with (runtime/resume: resume_core `_resume_checklist`,
    /// ats_score `_row`, banker_score `add`), on this resume's nodes.
    private static let analysis = json("""
    {"ats":{"score":72,"fields":[
       {"label":"Email","group":"contact","ok":false,"expected":"a@x.com","read":"","cause":"The email was not read.","nodeId":"p1","field":"email"},
       {"label":"Bank date","group":"entry","ok":false,"expected":"Jun 2025","read":"","cause":"The date was not read.","nodeId":"e1","field":"date"},
       {"label":"Fund","group":"entry","ok":true,"expected":"Fund","read":"Fund","nodeId":"e2","field":"organization"},
       {"label":"Skills heading","group":"heading","ok":null,"nodeId":"s5","field":"title"}]},
     "checks":[
       {"id":"weak-opener","title":"Start bullets with a strong verb","status":"needs-work","message":"2 visible fields need attention.","nodeId":"b1","field":"text",
        "units":[{"nodeId":"b1","field":"text","status":"needs-work","message":"Starts weakly."},{"nodeId":"b3","field":"text","status":"needs-work","message":"Starts weakly."}]},
       {"id":"degree-capitalization","title":"Verify degree capitalization","status":"needs-review","message":"Lowercase field of study.","nodeId":"d1","field":"degree","units":[]},
       {"id":"dates","title":"Dates","status":"pass","message":"All good.","nodeId":"","field":"","units":[]},
       {"id":"odd","title":"Unknown status","status":"broken","message":"x","nodeId":"l2","field":"value","units":[]}],
     "banker":{"score":70,"components":[{"id":"polish","label":"Polish","earned":10,"max":20}],
       "findings":[{"id":"f1","component":"polish","problem":"Add months to your dates.","nodeId":"e2","field":"date"},
                   {"id":"f2","component":"gone","problem":"Not listed by Review.","nodeId":"l3","field":"value"}]}}
    """)

    private static let quality = json("""
    {"findings":[{"criterion":"impact","problem":"No result.","nodeId":"b2","field":"text"},{"criterion":"impact","problem":"","nodeId":"b3","field":"text"}],
     "spelling":[{"word":"teh","correction":"the","nodeId":"b3","field":"text"},{"word":"teh","correction":"the","nodeId":"b3","field":"text"}]}
    """)

    private static func problem(_ node: String, _ field: String = "text") -> ResumeProblem {
        ResumeProblem(source: "check", nodeID: node, field: field, label: "", problem: "x \(node) \(field)", findingID: nil, key: "\(node)|\(field)")
    }

    // MARK: Problems (B1)

    @Test func problemsAreWhatToFixInTheEditorsOrder() {
        let found = ResumeReview.problems(analysis: Self.analysis, quality: Self.quality, resume: Self.resume)
        // Read-back misses, banker findings, quality findings, then content checks; each in resume
        // order. The weak opener flags b1 and b3 in one section: one problem holding both.
        #expect(found.map { "\($0.source):\($0.units.map(\.nodeID).joined(separator: "+"))" } == [
            "ats:p1", "ats:e1", "banker:e2", "quality:b2", "quality:b3", "check:b1+b3",
        ])
        // The same typo twice in one bullet counts once; every key is unique.
        #expect(Set(found.map(\.key)).count == found.count)
        // Fix with AI only where Review offers it: a finding Coach takes (not a contact field, a check or the banker's).
        #expect(found.filter { $0.findingID != nil }.map(\.nodeID) == ["e1", "b2", "b3"])
        #expect(found.first { $0.source == "banker" }?.label == "Polish")
        // A check that only asks for a review is not something to fix.
        #expect(!found.contains { $0.nodeID == "d1" })
        #expect(ResumeReview.reviewOnly(Self.analysis) == ["d1"])
    }

    /// Checks of one bullet each, across sections, with the statuses given.
    private static func checks(_ checks: [(title: String, status: String, units: [String])]) -> JSONValue {
        .object(["checks": .array(checks.map { check in
            .object(["title": .string(check.title), "status": .string(check.status), "message": .string("\(check.units.count) visible fields need attention."),
                     "units": .array(check.units.map { .object(["nodeId": .string($0), "field": .string("text"), "message": .string("Fix \($0).")]) })])
        })])
    }

    @Test func aContentCheckCountsOncePerSection() {
        let threeRoles = Self.json("""
        {"id":"r","sections":[
          {"id":"x","type":"experience","entries":[
            {"id":"e1","type":"experience","organization":"Bank","bullets":[{"id":"b1","type":"bullet","text":"I built"},{"id":"b2","type":"bullet","text":"I ran"}]},
            {"id":"e2","type":"experience","organization":"Fund","bullets":[{"id":"b3","type":"bullet","text":"I sourced"}]}]},
          {"id":"y","type":"experience","title":"Leadership","entries":[
            {"id":"e3","type":"experience","organization":"Club","bullets":[{"id":"b4","type":"bullet","text":"I led"}]}]}]}
        """)
        // Listed out of order: the problem holds its fields in resume order.
        let one = ResumeReview.problems(analysis: Self.checks([("First person", "needs-work", ["b3", "b1", "b2"])]), quality: nil, resume: threeRoles)
        #expect(one.count == 1)
        #expect(one.first?.units.map(\.nodeID) == ["b1", "b2", "b3"])
        #expect(one.first?.problem == "Fix b1.")
        #expect(ResumeReview.counts(one, in: threeRoles) == ["x": 1])
        // The same check in two sections: one problem in each.
        let two = ResumeReview.problems(analysis: Self.checks([("First person", "needs-work", ["b4", "b1", "b3"])]), quality: nil, resume: threeRoles)
        #expect(two.map { $0.units.map(\.nodeID) } == [["b1", "b3"], ["b4"]])
        #expect(ResumeReview.counts(two, in: threeRoles) == ["x": 1, "y": 1])
        #expect(Set(two.map(\.key)).count == 2)
        // A check that only asks for a review: no problem, no count, and no check for its section.
        let analysis = Self.checks([("Short bullet", "needs-review", ["b4"])])
        let marks = ResumeReview.marks(resume: threeRoles, aiOn: false, analysis: analysis, analyzedResume: threeRoles, analysisFailed: false,
                                       quality: nil, reviewedResume: nil, qualityFailed: false)
        #expect(marks.problems.isEmpty && marks.covered)
        let sections = threeRoles["sections"]?.items ?? []
        #expect(ResumeOutlineView.standing(sections[1], count: 0, marks: marks) == ResumeSectionRow.Standing.none)
        #expect(ResumeOutlineView.standing(sections[0], count: 0, marks: marks) == .clear)
    }

    @Test func aSectionsCountIsItsRowsInTheirOrder() {
        let found = ResumeReview.problems(analysis: Self.analysis, quality: Self.quality, resume: Self.resume)
        let owner = ResumeReview.sectionOwners(Self.resume)
        let counts = ResumeReview.counts(found, in: Self.resume)
        for section in Self.resume["sections"]?.items ?? [] {
            #expect(counts[section.nodeID] ?? 0 == found.filter { owner[$0.nodeID] == section.nodeID }.count)
        }
        #expect(found.filter { owner[$0.nodeID] == "s2" }.map(\.source) == ["ats", "banker", "quality", "quality", "check"])
        // Where each row is: the items it concerns, by the names the section lists.
        let grouped = found.first { $0.source == "check" }!
        #expect(ResumeSectionView.items(grouped, in: Self.resume).map(ResumeSectionView.title) == ["Bank", "Fund"])
        // Contact details have no item to name.
        #expect(ResumeSectionView.items(found[0], in: Self.resume).isEmpty)
        // An item's count is the rows that concern it: the grouped check counts for both of its items.
        let counts2 = ResumeSectionView.itemCounts(found.filter { owner[$0.nodeID] == "s2" }, in: Self.resume)
        #expect(counts2.values.reduce(0, +) >= 5 && counts2.keys.allSatisfy { owner[$0] == "s2" })
    }

    @Test func saysWhereInOneLine() {
        #expect(ResumeSectionView.place([]) == nil)
        #expect(ResumeSectionView.place(["Mills Lawn Care"]) == "Mills Lawn Care")
        #expect(ResumeSectionView.place(["Mills Lawn Care", "Fund"]) == "Mills Lawn Care and Fund")
        #expect(ResumeSectionView.place(["Gianni’s Pizzeria", "A", "B", "C"]) == "Gianni’s Pizzeria and 3 more")
    }

    @Test func anUnscorableResumeKeepsOnlyTheContentChecks() {
        let contactOnly = Self.json(#"{"id":"r1","sections":[{"id":"s1","type":"personal","entries":[{"id":"p1","name":"A","email":"a@x.com"}]}]}"#)
        let found = ResumeReview.problems(analysis: Self.analysis, quality: Self.quality, resume: contactOnly)
        #expect(Set(found.map(\.source)) == ["check"])
    }

    /// Review's lists and the marks agree on which nodes have a problem, on every real example resume.
    @Test func marksAgreeWithReviewOnTheExampleResumes() throws {
        struct Golden: Decodable {
            struct Resume: Decodable { let value: JSONValue }
            let resumes: [Resume]
        }
        let resumes = try MetaOrderGoldens.load(Golden.self, "resume-review").resumes.map(\.value)
        #expect(resumes.count > 50)
        for resume in resumes {
            let ids = ResumeTree.all(resume).map(\.node.nodeID).filter { !$0.isEmpty }
            guard ids.count >= 6 else { continue }
            func pick(_ index: Int) -> JSONValue { .string(ids[index * 7 % ids.count]) }
            let analysis: JSONValue = .object([
                "ats": .object(["fields": .array([
                    .object(["label": .string("A"), "group": .string("entry"), "ok": .bool(false), "expected": .string("x"), "cause": .string("Not read."), "nodeId": pick(0), "field": .string("date")]),
                    .object(["label": .string("B"), "group": .string("entry"), "ok": .bool(true), "nodeId": pick(1), "field": .string("date")]),
                ])]),
                "checks": .array([
                    .object(["title": .string("C"), "status": .string("needs-work"), "message": .string("m"), "units": .array([
                        .object(["nodeId": pick(2), "field": .string("text"), "message": .string("u")])])]),
                    .object(["title": .string("D"), "status": .string("needs-review"), "message": .string("m"), "nodeId": pick(3), "field": .string("text"), "units": .array([])]),
                    .object(["title": .string("E"), "status": .string("pass"), "message": .string("m"), "nodeId": pick(4), "field": .string("text"), "units": .array([])]),
                ]),
                "banker": .object(["components": .array([.object(["id": .string("polish"), "label": .string("Polish")])]),
                                   "findings": .array([.object(["component": .string("polish"), "problem": .string("p"), "nodeId": pick(5), "field": .string("text")])])]),
            ])
            let quality: JSONValue = .object(["findings": .array([.object(["criterion": .string("impact"), "problem": .string("q"), "nodeId": pick(6), "field": .string("text")])])])
            // What Review's sections list (ResumeReviewView: atsSection's misses, qualitySections,
            // checksSection's open groups, bankerSections).
            let scorable = ResumeReview.scorable(resume)
            var listed: Set<String> = []
            if scorable {
                listed.formUnion((analysis["ats"]?["fields"]?.items ?? []).filter { $0["ok"] == .bool(false) }.map { $0.text("nodeId") })
                listed.formUnion((quality["findings"]?.items ?? []).map { $0.text("nodeId") })
                for (_, findings) in ResumeReviewView.bankerRows(analysis["banker"]!) { listed.formUnion(findings.map { $0.text("nodeId") }) }
            }
            // The editor marks only the checks that need work (a review-only one asks, it doesn't flag).
            for check in ResumeReviewView.validChecks(analysis["checks"]?.items ?? []) where check.text("status") == "needs-work" {
                let units = check["units"]?.items ?? []
                listed.formUnion(units.isEmpty ? [check.text("nodeId")] : units.map { $0.text("nodeId") })
            }
            let marked = Set(ResumeReview.problems(analysis: analysis, quality: quality, resume: resume).flatMap(\.units).map(\.nodeID))
            #expect(marked == listed.subtracting([""]))
        }
    }

    @Test func countsProblemsByTheSectionThatHoldsTheirNode() {
        let problems = [Self.problem("b2"), Self.problem("e2"), Self.problem("d1"), Self.problem("gone"), Self.problem("r1")]
        #expect(ResumeReview.counts(problems, in: Self.resume) == ["s2": 2, "s3": 1])
        #expect(ResumeReview.counts([], in: Self.resume).isEmpty)
    }

    // MARK: Marks (covered, B3, B4)

    private static func marks(_ resume: JSONValue = resume, aiOn: Bool = false, checked: JSONValue? = resume, failed: Bool = false,
                              quality: JSONValue? = nil, rated: JSONValue? = resume, qualityFailed: Bool = false) -> ResumeMarks {
        ResumeReview.marks(resume: resume, aiOn: aiOn, analysis: Self.analysis, analyzedResume: checked, analysisFailed: failed,
                           quality: quality, reviewedResume: rated, qualityFailed: qualityFailed)
    }

    @Test func coveredOnceEveryCheckHasHadItsSay() {
        #expect(Self.marks().covered)
        #expect(!Self.marks(failed: true).covered)
        #expect(!Self.marks(checked: nil).covered)
        // AI on: the quality review must have answered or failed.
        #expect(!Self.marks(aiOn: true).covered)
        #expect(Self.marks(aiOn: true, quality: Self.quality).covered)
        #expect(Self.marks(aiOn: true, quality: Self.quality, qualityFailed: true).covered)
    }

    @Test func marksOnlyTheResumeTheChecksSaw() {
        var other = Self.resume
        other["id"] = .string("r2")
        let marks = Self.marks(other, checked: Self.resume)
        #expect(marks.problems.isEmpty && !marks.covered)
        #expect(ResumeOutlineView.standing(other["sections"]!.items![3], count: 0, marks: marks) == ResumeSectionRow.Standing.none)
    }

    @Test func aFailedQualityReviewDropsItsFindings() {
        #expect(Self.marks(aiOn: true, quality: Self.quality).problems.contains { $0.source == "quality" })
        #expect(!Self.marks(aiOn: true, quality: Self.quality, qualityFailed: true).problems.contains { $0.source == "quality" })
        #expect(!Self.marks(aiOn: false, quality: Self.quality).problems.contains { $0.source == "quality" })
    }

    @Test func aCheckOnlyForWordsUnchangedSinceTheChecks() {
        let marks = Self.marks()
        let sections = Self.resume["sections"]?.items ?? []
        #expect(ResumeOutlineView.standing(sections[4], count: 0, marks: marks) == .clear)
        // Edited (or an Undo back to older words) since the check: no check until the next one.
        var edited = sections[4]
        edited["entries"] = .array([Self.json(#"{"id":"l2","type":"labeled","label":"Languages","value":"French, Spanish"}"#)])
        #expect(ResumeOutlineView.standing(edited, count: 0, marks: marks) == ResumeSectionRow.Standing.none)
        // A section the checks never saw.
        let new = Self.json(#"{"id":"s9","type":"skills","entries":[{"id":"n1","type":"labeled","label":"Tools","value":"Excel"}]}"#)
        #expect(ResumeOutlineView.standing(new, count: 0, marks: marks) == ResumeSectionRow.Standing.none)
        // "n to fix" stays while a newer check runs, edited or not.
        #expect(ResumeOutlineView.standing(edited, count: 2, marks: marks) == .toFix(2))
        // Covered by the quality review too: its view of the section must match as well.
        var rated = Self.resume
        rated["sections"] = .array(sections.enumerated().map { $0.offset == 4 ? edited : $0.element })
        let both = Self.marks(aiOn: true, quality: Self.quality, rated: rated)
        #expect(ResumeOutlineView.standing(sections[4], count: 0, marks: both) == ResumeSectionRow.Standing.none)
    }

    @Test func standsByTheChecksAndNeverFakesACheck() {
        let sections = Self.resume["sections"]?.items ?? []
        #expect(ResumeOutlineView.standing(sections[1], count: 2, marks: Self.marks()) == .toFix(2))
        #expect(ResumeOutlineView.standing(sections[1], count: 0, marks: Self.marks()) == .clear)
        #expect(ResumeOutlineView.standing(sections[1], count: 0, marks: .none) == ResumeSectionRow.Standing.none)
        #expect(ResumeOutlineView.standing(sections[5], count: 0, marks: Self.marks()) == ResumeSectionRow.Standing.none)
        let hidden = Self.json(#"{"type":"skills","hidden":true,"entries":[{"id":"l","label":"A","value":"B"}]}"#)
        #expect(ResumeOutlineView.standing(hidden, count: 3, marks: Self.marks()) == .hidden)
    }

    // MARK: The item page's problem lines (B7)

    @Test func mapsProblemsToTheirFieldsOnce() {
        let found = ResumeReview.problems(analysis: Self.analysis, quality: Self.quality, resume: Self.resume)
            + [ResumeProblem(source: "check", nodeID: "e1", field: "sections", label: "", problem: "Loose on the item.", findingID: nil, key: "a"),
               ResumeProblem(source: "banker", nodeID: "e1", field: "date", label: "", problem: "The date was not read.", findingID: nil, key: "b"),
               ResumeProblem(source: "check", nodeID: "gone", field: "text", label: "", problem: "Deleted.", findingID: nil, key: "c")]
        let flagged = ResumeEntryView.fieldProblems(found, in: Self.resume)
        // A bullet's lines by its node; spelling and the weak opener under b3. The weak opener is
        // one problem for its section, and still a line under each bullet it flags.
        #expect(flagged["b3"] == ["“teh” should be “the”", "Starts weakly."])
        #expect(flagged["b1"] == ["Starts weakly."])
        // A check that only asks for a review draws no line.
        #expect(flagged["d1|degree"] == nil)
        // The same words under one field show once.
        #expect(flagged["e1|date"] == ["The date was not read."])
        #expect(flagged["gone|text"] == nil)
        let shown = ["organization", "location", "role", "date"]
        #expect(ResumeEntryView.problems(flagged, "e1", "organization", shown: shown) == ["Loose on the item."])
        #expect(ResumeEntryView.problems(flagged, "e1", "date") == ["The date was not read."])
    }

    // MARK: Counts (B10)

    @Test func countsWhatEachSectionHolds() {
        let sections = Self.resume["sections"]?.items ?? []
        #expect(sections.map(ResumeOutlineView.holds) == [
            "Email\u{00A0}· Phone\u{00A0}· LinkedIn", "2 roles\u{00A0}· 3 bullets", "1 school", "6 words", "2 lines", "Empty",
        ])
        let one = Self.json(#"{"type":"experience","entries":[{"id":"e","organization":"Bank","bullets":[{"id":"b","type":"bullet","text":"x"}]}]}"#)
        #expect(ResumeOutlineView.holds(one) == "1 role\u{00A0}· 1 bullet")
        let other = Self.json(#"{"type":"custom","entries":[{"id":"c","text":"x"}]}"#)
        #expect(ResumeOutlineView.holds(other) == "1 item")
    }

    @Test func countsOnlyRealWords() {
        let guides = Self.json("""
        {"type":"experience","entries":[{"id":"e","type":"experience","organization":"Bank","bullets":[
          {"id":"b1","type":"bullet","text":"Built a model"},{"id":"b2","type":"bullet","text":""},{"id":"b3","type":"bullet","text":"_____"}]},
          {"id":"e2","type":"experience","organization":"","bullets":[{"id":"b4","type":"bullet","text":"___"}]}]}
        """)
        #expect(ResumeOutlineView.holds(guides) == "1 role\u{00A0}· 1 bullet")
        let contact = Self.json(#"{"type":"personal","entries":[{"id":"p","name":"Avery Lin","email":"____","phone":"  ","address":"New York, NY"}]}"#)
        #expect(ResumeOutlineView.holds(contact) == "Address")
    }

    // MARK: Design values (B5)

    @Test func writesDesignValuesRounded() {
        let fields = Self.json("""
        {"marginX":{"group":"Page","unit":"in"},"contactSpacing":{"group":"Horizontal spacing","unit":"pt"},"lineHeight":{"group":"Typography","unit":"×"},
         "fontSize":{"group":"Typography","unit":"pt"},"bulletGap":{"group":"Spacing","unit":"pt"}}
        """)
        #expect(ResumeDesignView.display("marginX", .number(0.5625), fields: fields) == "0.56 in")
        #expect(ResumeDesignView.display("contactSpacing", .number(36), fields: fields) == "0.5 in")
        #expect(ResumeDesignView.display("bulletGap", .number(4.5), fields: fields) == "0.063 in")
        #expect(ResumeDesignView.display("bulletGap", .number(4), fields: fields) == "0.056 in")
        #expect(ResumeDesignView.display("lineHeight", .number(1.125), fields: fields) == "1.13×")
        #expect(ResumeDesignView.display("fontSize", .number(10.5), fields: fields) == "10.5 pt")
    }

    /// Every stepper in the engine's design.json reads differently at each neighbouring step, so a
    /// tap always shows.
    @Test func everyStepReadsDifferently() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../runtime/resume/design.json").standardized
        let fields = try #require(JSONValue.decoded(try Data(contentsOf: url)))
        var steppers = 0
        for (key, field) in fields.fields ?? [:] {
            guard case .number(let min) = field["min"], case .number(let max) = field["max"], case .number(let step) = field["step"], step > 0 else { continue }
            steppers += 1
            let count = Int(((max - min) / step).rounded())
            // The value as the stepper writes it (ResumeDesignView's setter rounds to a millionth).
            let shown = (0...count).map { ResumeDesignView.display(key, .number(((min + Double($0) * step) * 1_000_000).rounded() / 1_000_000), fields: fields) }
            for (a, b) in zip(shown, shown.dropFirst()) { #expect(a != b, "\(key): \(a) twice") }
        }
        #expect(steppers > 10)
    }

    // MARK: Version history (A5)

    @Test func versionsShowTheDayAndTime() throws {
        let saved = try #require(ISO8601DateFormatter().date(from: "2026-11-11T03:14:00Z"))
        // The system keeps "AM" on the time's line with a narrow no-break space.
        let stamp = ResumeVersionsSheet.stamp(saved, timeZone: try #require(TimeZone(identifier: "UTC")))
        #expect(stamp.replacingOccurrences(of: "\u{202F}", with: " ") == "Nov 11, 2026, 3:14 AM")
    }
}
