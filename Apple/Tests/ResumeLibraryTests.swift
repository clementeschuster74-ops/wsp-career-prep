import CryptoKit
import Foundation
import Testing
import SwiftUI
@testable import WSPPrep

/// ResumeLibrary and ResumeRules against resume-builder/app/state.mjs's rules: the web's library
/// format round-trips unchanged, every change is checked and undoable, and a change the web
/// rejects leaves the library as it was.
@MainActor
struct ResumeLibraryTests {
    private static let resume = #"""
    {
      "schemaVersion": 1, "id": "demo-01-avery-lin", "title": "Avery Lin", "kind": "base", "baseResumeId": null,
      "createdAt": "2026-10-01T12:00:00Z", "updatedAt": "2026-10-01T12:00:00Z", "revision": 0,
      "source": {"kind": "example", "label": "01-avery-lin.docx", "needsReview": false},
      "target": {"role": "", "company": "", "jobText": ""}, "reviewFlags": [],
      "presentation": {"preset": "classic", "accent": "ink"},
      "futureMetadata": {"kept": true},
      "sections": [
        {"id": "sec-personal", "type": "personal", "title": "Personal information", "hidden": false, "entries": [
          {"id": "personal-1", "type": "personal", "name": "Avery Lin", "address": "New York, NY", "phone": "(212) 555-0148",
           "email": "avery.lin@example.com", "website": "linkedin.com/in/example-avery-lin", "hidden": false}]},
        {"id": "sec-professional", "type": "experience", "title": "Professional Experience", "hidden": false, "entries": [
          {"id": "exp-1", "type": "experience", "organization": "Harrowgate Partners", "location": "New York, NY",
           "date": "Jun 2026 – Aug 2026", "role": "Summer Analyst", "hidden": false, "bullets": [
            {"id": "bullet-1", "type": "bullet", "text": "Built a three-statement model", "level": 0, "hidden": false},
            {"id": "bullet-2", "type": "bullet", "text": "Screened 120 buyers", "level": 0, "hidden": false}]}]},
        {"id": "sec-skills", "type": "skills", "title": "Skills", "hidden": false, "entries": [
          {"id": "skill-1", "type": "labeled", "label": "Technical", "value": "Excel", "hidden": false}]}
      ]
    }
    """#

    static func engine(maxBackupBytes: Int = 5_000_000) throws -> ResumeLibrary.Engine {
        let resume = try #require(JSONValue.decoded(Data(Self.resume.utf8)))
        var blank = resume
        blank["id"] = .string("resume-blank")
        let library: JSONValue = .object([
            "schemaVersion": .number(1), "libraryRevision": .number(0), "activeResumeId": .string("demo-01-avery-lin"),
            "resumes": .array([resume]), "revisions": .object([:]), "notes": .object([:]),
        ])
        let limits: JSONValue = .object([
            "maxResumes": .number(50), "maxBackupBytes": .number(Double(maxBackupBytes)), "maxFieldChars": .number(10_000),
            "maxJobTextChars": .number(30_000), "maxResumeNodes": .number(250), "maxTargetCharacters": .number(500),
            "maxImportSourceBytes": .number(5_242_880), "maxRevisions": .number(20), "maxNotesPerResume": .number(200),
            "maxNoteChars": .number(2000),
        ])
        let bootstrap: JSONValue = .object([
            "limits": limits, "initialLibrary": library, "canonicalResume": resume, "blankResume": blank,
            "template": .object(["id": .string("canonical-finance-letter-v1")]), "fonts": .array([.string("garamond")]),
            "ai": .object(["configured": .bool(false)]),
        ])
        let designFields: JSONValue = .object([
            "fontSize": .object(["default": .number(11), "min": .number(8), "max": .number(14), "step": .number(0.5)]),
            "font": .object(["default": .string("garamond"), "options": .object(["garamond": .string("Garamond")])]),
        ])
        return try #require(ResumeLibrary.Engine(bootstrap: bootstrap, designFields: designFields))
    }

    private func library() throws -> ResumeLibrary { ResumeLibrary(engine: try Self.engine()) }

    @Test func encodesWholeNumbersAsIntegersWithSortedKeys() {
        let value: JSONValue = .object(["b": .number(1), "a": .array([.number(0.5), .bool(true), .null, .string("q\"\n")])])
        #expect(String(decoding: value.encoded() ?? Data(), as: UTF8.self) == #"{"a":[0.5,true,null,"q\"\n"],"b":1}"#)
        #expect(JSONValue.number(.nan).encoded() == nil)
    }

    @Test func seedsTheExampleLibraryKeepingUnknownFields() throws {
        let library = try library()
        #expect(library.phase == .ready)
        #expect(library.activeID == "demo-01-avery-lin")
        #expect(library.current?["futureMetadata"]?["kept"]?.flagValue == true)
        #expect(library.data["revisions"]?["demo-01-avery-lin"]?.items == [])
    }

    @Test func typingIsOneUndoStepAndDropsBulletFormatting() throws {
        let library = try library()
        try library.setField("bullet-1", "text", "Built a")
        try library.setField("bullet-1", "text", "Built a DCF")
        #expect(ResumeTree.node(library.current!, "bullet-1")?.text("text") == "Built a DCF")
        #expect(library.canUndo)
        try library.undo()
        #expect(ResumeTree.node(library.current!, "bullet-1")?.text("text") == "Built a three-statement model")
        try library.redo()
        #expect(ResumeTree.node(library.current!, "bullet-1")?.text("text") == "Built a DCF")
        #expect(library.current?["revision"]?.integerValue == 2)
    }

    @Test func rejectedEditsLeaveTheLibraryUnchanged() throws {
        let library = try library()
        let before = library.data
        #expect(throws: ResumeError.self) { try library.setField("bullet-1", "text", String(repeating: "x", count: 10_001)) }
        #expect(throws: ResumeError.self) { try library.setField("missing", "text", "x") }
        #expect(throws: ResumeError.self) { try library.move("sec-skills", to: 0) }
        #expect(library.data == before)
    }

    @Test func structuralChangesSaveAVersionAndUndo() throws {
        let library = try library()
        let id = try library.addBullet(to: "exp-1")
        #expect(ResumeTree.node(library.current!, id)?["level"]?.integerValue == 0)
        #expect(library.versions.first?.text("label") == "Added bullet")
        try library.undo()
        #expect(ResumeTree.node(library.current!, id) == nil)
        try library.toggleHidden("sec-skills")
        #expect(ResumeTree.node(library.current!, "sec-skills")?.isHidden == true)
        #expect(try library.move("bullet-2", to: 0))
        #expect(ResumeTree.node(library.current!, "exp-1")?["bullets"]?.items?.first?.nodeID == "bullet-2")
    }

    @Test func movingABulletIntoSkillsMakesItARow() throws {
        let library = try library()
        #expect(throws: ResumeError.self) { try library.transfer("bullet-1", into: "sec-skills") }
        // Only a job is a bullet's other destination; a skills row moves into a job as a bullet.
        try library.transfer("skill-1", into: "exp-1")
        let moved = try #require(ResumeTree.node(library.current!, "skill-1"))
        #expect(moved.nodeType == "bullet")
        #expect(moved.text("text") == "Technical: Excel")
        #expect(ResumeTree.find(library.current!, "skill-1")?.parent?.nodeID == "exp-1")
    }

    @Test func duplicateKeepsNodeIDsAndDeleteKeepsOne() throws {
        let library = try library()
        let copy = try library.duplicate("demo-01-avery-lin")
        #expect(copy.text("title") == "Avery Lin — Copy")
        #expect(copy.text("kind") == "copy")
        #expect(copy.text("baseResumeId") == "demo-01-avery-lin")
        #expect(ResumeTree.node(copy, "bullet-1") != nil)
        #expect(library.activeID == "demo-01-avery-lin")
        try library.setDefault(copy.nodeID)
        try library.delete(copy.nodeID)
        #expect(library.defaultID == nil)
        #expect(throws: ResumeError.self) { try library.delete("demo-01-avery-lin") }
    }

    @Test func backupRestoresUnchangedAndBadBackupsChangeNothing() throws {
        let library = try library()
        try library.setTitle("Avery Lin — IB")
        let backup = try library.backup()
        let other = try self.library()
        try other.restore(backup)
        #expect(other.current?.text("title") == "Avery Lin — IB")
        let before = other.data
        #expect(throws: ResumeError.self) { try other.restore(Data(#"{"schemaVersion":2,"resumes":[]}"#.utf8)) }
        #expect(other.data == before)
    }

    @Test func aChangeOverTheBackupLimitIsRefusedAndNothingIsLost() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "ResumeLibraryTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let size = try #require(try ResumeLibrary(engine: Self.engine()).data.encoded()).count
        let engine = try Self.engine(maxBackupBytes: size + 200)
        try #require(engine.stored.encoded()).write(to: folder.appending(path: "resume-engine.json"))
        let library = ResumeLibrary(folder: folder)
        #expect(library.phase == .ready)
        try library.setField("bullet-1", "text", "Built a DCF")
        library.flush()
        #expect(library.persists && !library.saveFailed)
        #expect(ResumeLibrary(engine: engine).saveStatus == "Not saved on this device")
        let file = folder.appending(path: "resume-library.json")
        let saved = try Data(contentsOf: file)
        let before = library.data
        #expect(throws: ResumeError("limit-exceeded", "The library exceeds the backup size limit.")) {
            try library.setField("bullet-1", "text", String(repeating: "x", count: 1000))
        }
        library.flush()
        #expect(library.data == before)
        #expect(try Data(contentsOf: file) == saved)
    }

    @Test func checksFormattingRunsAndDesignValues() throws {
        let fields = try Self.engine().designFields
        #expect(ResumeRules.validDesignValue("fontSize", .number(11.5), fields: fields))
        #expect(!ResumeRules.validDesignValue("fontSize", .number(30), fields: fields))
        #expect(!ResumeRules.validDesignValue("font", .string("comic"), fields: fields))
        let formatting: JSONValue = .object([
            "text": .string("Built a DCF"),
            "runs": .array([.object(["start": .number(0), "end": .number(5), "bold": .bool(true), "italic": .bool(false)])]),
        ])
        let normalized = try #require(ResumeRules.normalizedFormatting("Built a DCF", formatting))
        #expect(normalized["runs"]?.items?.first?["italic"] == nil)
        #expect(normalized["align"]?.textValue == "left")
        #expect(ResumeRules.normalizedFormatting("Other text", formatting) == nil)
    }
}

/// The library screen's order, search and wording against app.js `renderResumeLibrary` and
/// `libraryDate`.
@MainActor
struct ResumeLibraryViewRulesTests {
    private static func resume(_ id: String, _ title: String, kind: String = "base", updated: String, role: String = "") -> JSONValue {
        .object([
            "id": .string(id), "title": .string(title), "kind": .string(kind), "updatedAt": .string(updated),
            "target": .object(["role": .string(role), "company": .string(""), "jobText": .string("")]),
        ])
    }

    @Test func ordersTheDefaultThenLatestAndSearchesRoleToo() {
        let resumes = [
            Self.resume("demo-01", "Avery Lin", updated: "2026-10-16T00:00:00Z"),
            Self.resume("r-old", "Old copy", updated: "2026-10-01T00:00:00Z"),
            Self.resume("r-new", "New copy", updated: "2026-10-10T00:00:00Z", role: "Summer  Analyst"),
            Self.resume("r-tailored", "For Lazard", kind: "tailored", updated: "2026-10-12T00:00:00Z"),
        ]
        let base = ResumeLibraryView.shown(resumes, kind: .base, query: "", defaultID: "r-old")
        #expect(base.map(\.nodeID) == ["r-old", "r-new"])
        #expect(ResumeLibraryView.shown(resumes, kind: .base, query: " summer analyst ", defaultID: nil).map(\.nodeID) == ["r-new"])
        #expect(ResumeLibraryView.shown(resumes, kind: .tailored, query: "", defaultID: nil).map(\.nodeID) == ["r-tailored"])
    }

    /// The student's own first: examples, tailored ones included, only under Examples, so Base and
    /// Job tailored count only the student's resumes.
    @Test func filesEachResumeUnderOneOfThreeKinds() {
        let resumes = [
            Self.resume("demo-01", "Avery Lin", updated: "2026-10-16T00:00:00Z"),
            Self.resume("demo-02", "Mei Tanaka for Evercore", kind: "tailored", updated: "2026-10-15T00:00:00Z"),
            Self.resume("r-copy", "My resume", kind: "copy", updated: "2026-10-01T00:00:00Z"),
            Self.resume("r-tailored", "For Lazard", kind: "tailored", updated: "2026-10-12T00:00:00Z"),
        ]
        #expect(ResumeLibraryView.Kind.allCases == [.base, .tailored, .examples])
        #expect(ResumeLibraryView.Kind.allCases.map(\.title) == ["Base", "Job tailored", "Examples"])
        let ids = ResumeLibraryView.Kind.allCases.map { kind in
            ResumeLibraryView.shown(resumes, kind: kind, query: "", defaultID: nil).map(\.nodeID)
        }
        #expect(ids == [["r-copy"], ["r-tailored"], ["demo-01", "demo-02"]])
        #expect(resumes.map { ResumeLibraryView.kind(of: $0) } == [.examples, .examples, .base, .tailored])
    }

    @Test func wordsTheResultLineAndEditDateAsTheWeb() {
        #expect(ResumeLibraryView.resultLine(1, kind: .base, query: "") == "1 base resume.")
        #expect(ResumeLibraryView.resultLine(0, kind: .tailored, query: " IB ") == "0 job tailored resumes match “IB”.")
        #expect(ResumeLibraryView.resultLine(2, kind: .examples, query: "") == "2 example resumes.")
        #expect(ResumeLibraryView.edited("not a date") == "Edited recently")
        #expect(ResumeLibraryView.edited("2026-10-16T12:00:00.250Z").hasPrefix("Edited Oct 1"))
    }

    /// A tab shows its count only when there is one; VoiceOver hears it either way.
    @Test func labelsTheTabsWithoutAZeroCount() {
        #expect(ResumeLibraryView.tabTitle(.base, count: 0) == "Base")
        #expect(ResumeLibraryView.tabTitle(.base, count: 1) == "Base 1")
        #expect(ResumeLibraryView.tabTitle(.tailored, count: 0) == "Job tailored")
        #expect(ResumeLibraryView.tabTitle(.examples, count: 20) == "Examples 20")
        #expect(ResumeLibraryView.tabValue(0) == "no resumes")
        #expect(ResumeLibraryView.tabValue(1) == "1 resume")
        #expect(ResumeLibraryView.tabValue(20) == "20 resumes")
    }

    /// The New resume tile ends Base only, once there is a resume there, and not in a search.
    @Test func showsTheNewResumeTileOnBaseWithAResumeWhenNotSearching() {
        #expect(ResumeLibraryView.showsNewTile(kind: .base, baseCount: 1, query: ""))
        #expect(ResumeLibraryView.showsNewTile(kind: .base, baseCount: 3, query: "  "))
        #expect(!ResumeLibraryView.showsNewTile(kind: .base, baseCount: 0, query: ""))
        #expect(!ResumeLibraryView.showsNewTile(kind: .base, baseCount: 2, query: "lazard"))
        #expect(!ResumeLibraryView.showsNewTile(kind: .tailored, baseCount: 2, query: ""))
        #expect(!ResumeLibraryView.showsNewTile(kind: .examples, baseCount: 2, query: ""))
    }

    /// A tile shows a title's name, and what follows its first spaced dash as the line under it.
    @Test func splitsATileTitleAtItsFirstSpacedDash() {
        let parts = { (title: String) in [ResumeLibraryView.titleParts(title).name, ResumeLibraryView.titleParts(title).rest] }
        #expect(parts("Avery Lin — Investment Banking Summer Analyst") == ["Avery Lin", "Investment Banking Summer Analyst"])
        #expect(parts("My resume - Lazard — final") == ["My resume", "Lazard — final"])
        #expect(parts("Untitled Resume") == ["Untitled Resume", ""])
        #expect(parts("Full-time resume") == ["Full-time resume", ""])
        #expect(parts(" — draft") == [" — draft", ""])
    }

    /// The New resume sheet's one button follows the source, then the work and its failure.
    @Test func namesTheSheetsButtonForEachSourceAndState() {
        let label = ResumeImportSheet.createLabel
        #expect(label(.upload, false, false) == "Import resume")
        #expect(label(.paste, false, false) == "Import resume")
        #expect(label(.blank, false, false) == "Create blank resume")
        #expect(label(.paste, true, false) == "Organizing your resume…")
        #expect(label(.upload, false, true) == "Try again")
        #expect(Set(ResumeImportSheet.Source.allCases.flatMap { source in
            [false, true].flatMap { working in [false, true].map { label(source, working, $0) } }
        }) == Set(ResumeImportSheet.createLabels))
    }
}

/// A bullet's formatting follows its text as the web's rich editor keeps it.
@MainActor
struct ResumeBulletFormattingTests {
    private static func formatting(_ text: String, _ runs: [(Int, Int, String)]) -> JSONValue {
        .object([
            "text": .string(text), "align": .string("left"),
            "runs": .array(runs.map { .object(["start": .number(Double($0.0)), "end": .number(Double($0.1)), $0.2: .bool(true)]) }),
        ])
    }

    private static func runs(_ value: JSONValue?) -> [[Int]] {
        (value?["runs"]?.items ?? []).map { [$0["start"]?.integerValue ?? -1, $0["end"]?.integerValue ?? -1] }
    }

    @Test func typingKeepsMarksAroundTheChange() {
        let bold = Self.formatting("Built a DCF", [(0, 5, "bold"), (8, 11, "italic")])
        // Typing at the end of the bold word continues it; the italic word moves along.
        #expect(Self.runs(ResumeRules.shiftedFormatting(bold, from: "Built a DCF", to: "Builtt a DCF")) == [[0, 6], [9, 12]])
        // Replacing the italic word keeps its mark on the replacement.
        #expect(Self.runs(ResumeRules.shiftedFormatting(bold, from: "Built a DCF", to: "Built a LBO model")) == [[0, 5], [8, 17]])
        // Deleting the bold word drops its run.
        #expect(Self.runs(ResumeRules.shiftedFormatting(bold, from: "Built a DCF", to: " a DCF")) == [[3, 6]])
    }

    @Test func typingInAFormattedBulletIsOneUndoStep() throws {
        let library = ResumeLibrary(engine: try ResumeLibraryTests.engine())
        try library.setBulletContent("bullet-1", text: "Built a three-statement model",
                                     formatting: Self.formatting("Built a three-statement model", [(0, 5, "bold")]), textEdit: false)
        try library.typeBullet("bullet-1", "Built a three-statement model and DCF")
        let bullet = try #require(ResumeTree.node(library.current!, "bullet-1"))
        #expect(Self.runs(bullet["formatting"]) == [[0, 5]])
        try library.undo()
        #expect(ResumeTree.node(library.current!, "bullet-1")?.text("text") == "Built a three-statement model")
    }
}

/// Move to and Add section, as the web lists and fills them.
@MainActor
struct ResumeEditorSheetTests {
    @Test func listsWhereAnItemCanMoveByItsPath() throws {
        let library = ResumeLibrary(engine: try ResumeLibraryTests.engine())
        let resume = try #require(library.current)
        let targets = ResumeNodes.moveTargets(resume, "skill-1")
        #expect(targets.map(\.id) == ["exp-1"])
        #expect(targets.first?.label == "Professional Experience / Harrowgate Partners")
        // A bullet moves only to another job, and this resume has one.
        #expect(ResumeNodes.moveTargets(resume, "bullet-1").isEmpty)
    }

    @Test func presetsPickTheWebsLayout() {
        #expect(ResumeAddSectionSheet.layout(for: "summary") == "skills")
        #expect(ResumeAddSectionSheet.layout(for: "projects") == "experience")
        #expect(ResumeAddSectionSheet.description(for: "languages") == "Each row has a name and details. Add as many rows as you need.")
    }
}

/// Download's file name and Preview's zoom, as the web names and scales them.
@MainActor
struct ResumeExportTests {
    @Test func namesTheFileAsTheWeb() {
        #expect(ResumeFile.filename("Avery Lin — IB, 2026") == "avery-lin-ib-2026")
        #expect(ResumeFile.filename("—") == "resume")
        #expect(ResumePreviewView.Zoom.p100.scale == 1)
        #expect(ResumePreviewView.Zoom.width.scale == nil)
    }
}

@MainActor
struct ResumeDesignRulesTests {
    static let fields: JSONValue = .object([
        "fontSize": .object(["group": .string("Typography"), "default": .number(11), "min": .number(8), "max": .number(14), "unit": .string("pt")]),
        "sectionGap": .object(["group": .string("Spacing"), "default": .number(6.2), "min": .number(0), "max": .number(18), "unit": .string("pt")]),
        "roleStyle": .object(["default": .string("italic"), "options": .object(["normal": .string("Regular"), "italic": .string("Italic"), "bold": .string("Bold")])]),
        "roleBold": .object(["default": .number(0), "min": .number(0), "max": .number(1), "binary": .bool(true)]),
        "roleItalic": .object(["default": .number(1), "min": .number(0), "max": .number(1), "binary": .bool(true)]),
        "font": .object(["default": .string("garamond"), "options": .object(["garamond": .string("Garamond"), "arial": .string("Arial"), "times": .string("Times New Roman")])]),
    ])
    static let template: JSONValue = .object([
        "spacing": .object(["sectionBeforePt": .number(6.2)]),
        "presets": .object([
            "workday": .object(["format": .object(["fontSize": .number(9.5), "roleStyle": .string("bold")])]),
            "compact": .object(["spacing": .object(["sectionBeforePt": .number(4.5)])]),
        ]),
    ])

    @Test func resolvesTheTemplateThenTheStudentsValues() {
        let workday = ResumeDesignView.resolved(.object(["preset": .string("workday")]), template: Self.template, fields: Self.fields)
        #expect(workday["fontSize"] == .number(9.5))
        #expect(workday["roleBold"] == .number(1))
        #expect(workday["roleItalic"] == .number(0))
        let compact = ResumeDesignView.resolved(
            .object(["preset": .string("compact"), "format": .object(["fontSize": .number(12), "roleItalic": .number(0)])]),
            template: Self.template, fields: Self.fields)
        #expect(compact["sectionGap"] == .number(4.5))
        #expect(compact["fontSize"] == .number(12))
        #expect(compact["roleItalic"] == .number(0))
        #expect(compact["accentColor"] == .string("#303030"))
    }

    @Test func showsSpacingInInchesAndKeepsServedFonts() {
        #expect(ResumeDesignView.display("sectionGap", .number(36), fields: Self.fields) == "0.5 in")
        #expect(ResumeDesignView.display("fontSize", .number(10.5), fields: Self.fields) == "10.5 pt")
        let fonts = ResumeDesignView.options("font", fields: Self.fields, fonts: ["garamond", "arial"], delimiters: nil)
        #expect(fonts.map(\.id) == ["garamond", "arial"])
    }

    @Test func keepsTheLastFewRenders() {
        let pages = (0...ResumePageRenders.kept).map { JSONValue.object(["id": .string("r\($0)")]) }
        for page in pages { ResumePageRenders.keep(Image(systemName: "doc"), for: page) }
        #expect(ResumePageRenders.cached(pages[0]) == nil)
        #expect(ResumePageRenders.cached(pages[1]) != nil)
    }
}

@MainActor
struct ResumeEditorPolishTests {
    @Test func namesTheBar() {
        #expect(ResumeEditorView.name(.object(["title": .string("Avery Lin — IB 2026")])) == "Avery Lin")
        #expect(ResumeEditorView.name(.object(["title": .string("")])) == "Untitled resume")
    }
}

@MainActor
struct ResumeCoachRulesTests {
    @Test func sendsTheOpenItemAsFocusAndWordsProgressAsTheWeb() {
        let resume: JSONValue = .object(["id": .string("r1"), "revision": .number(4)])
        let bullet: JSONValue = .object(["id": .string("b1"), "type": .string("bullet"), "text": .string("Built a DCF")])
        #expect(ResumeCoachView.focus(resume, bullet) == .object([
            "resumeId": .string("r1"), "nodeId": .string("b1"), "label": .string("Built a DCF"), "revision": .number(4),
        ]))
        #expect(ResumeCoachView.progress(.object(["state": .string("reviewing")])) == "Inspecting the draft page…")
        #expect(ResumeCoachView.progress(.object(["state": .string("editing"), "iteration": .number(1)])) == "Refining the response…")
    }
}

/// The Review tab's rules against app.js (`notScored`, `jobMatchCounts`, `jobMatchMarkup`) and
/// wsp-ats-score.mjs (`resumeScore`): the figure is the number, its words and no ring.
@MainActor
struct ResumeReviewRulesTests {
    private static func resume(_ sections: [JSONValue], unread: [String] = [], jobText: String = "") -> JSONValue {
        .object([
            "id": .string("r1"), "sections": .array(sections),
            "source": .object(["unread": .array(unread.map { .object(["part": .string($0)]) })]),
            "target": .object(["jobText": .string(jobText)]),
        ])
    }

    private static let experience: JSONValue = .object([
        "id": .string("s2"), "type": .string("experience"), "title": .string("Experience"),
        "entries": .array([.object(["id": .string("e1"), "bullets": .array([.object(["id": .string("b1"), "text": .string("Built a DCF")])])])]),
    ])

    @Test func showsTheAtsScoreAsTheEngineGaveIt() {
        let review = ResumeReview()
        #expect(review.score == nil)
        #expect(ResumeReview.tone(80) == .good && ResumeReview.tone(79) == .okay && ResumeReview.tone(59) == .poor)
    }

    @Test func saysWhyThereIsNoScoreInTheWebsWords() {
        let guide: JSONValue = .object(["id": .string("s3"), "type": .string("experience"),
                                        "entries": .array([.object(["id": .string("e2"), "bullets": .array([.string("____")])])])])
        #expect(ResumeReview.notScored(Self.resume([guide])) == "Not scored yet. Add a summary, education, experience or skills to see a score.")
        #expect(ResumeReview.notScored(Self.resume([Self.experience])) == nil)
        #expect(ResumeReview.notScored(Self.resume([Self.experience], unread: ["contact"]))
            == "Couldn’t read your contact details from this file, so there’s no score yet. Paste the text instead.")
        #expect(ResumeReview.notScored(Self.resume([Self.experience], unread: ["s2"]))
            == "Couldn’t read your Experience section from this file, so there’s no score yet. Paste the text instead.")
    }

    @Test func showsNoFigureUntilChecked() {
        let review = ResumeReview()
        let scorable = Self.resume([Self.experience])
        #expect(ResumeReviewView.shown(review, scorable, kind: .resume) == nil)
        #expect(ResumeReviewView.caption(review, scorable, kind: .resume, aiOn: false, generation: 0) == "Checking your resume…")
        #expect(ResumeReviewView.caption(review, scorable, kind: .job, aiOn: false, generation: 0)
            == "Paste a job description below to see your skill match.")
        #expect(ResumeReviewView.spoken(review, scorable, generation: 0) == "Resume score unavailable")
    }

    @Test func countsAndRanksTheSkillMatchAsTheWeb() {
        let summary: JSONValue = .object(["summary": .object([
            "required": .object(["matched": .number(4), "total": .number(6)]),
            "preferred": .object(["matched": .number(0), "total": .number(0)]),
        ])])
        #expect(ResumeReviewView.matchCounts(summary) == "Required 4/6")
        #expect(ResumeReviewView.matchCounts(.object(["counts": .object(["matched": .number(2), "missing": .number(1)])]))
            == "2 matched · 0 partial · 1 missing")
        func requirement(_ text: String, _ status: String, _ importance: String) -> JSONValue {
            .object(["text": .string(text), "status": .string(status), "importance": .string(importance)])
        }
        let ranked = ResumeReviewView.ranked([
            requirement("Excel", "matched", "required"), requirement("Python", "missing", "preferred"),
            requirement("DCF", "missing", "required"),
        ])
        #expect(ranked.map { $0.text("text") } == ["DCF", "Excel", "Python"])
        #expect(ResumeReviewView.requirementMeta(requirement("DCF", "missing", "required")) == "Missing · Required")
    }
}

/// No two engine page renders are in flight at once.
@MainActor
struct ResumeRenderGateTests {
    @MainActor final class Counter {
        var inFlight = 0
        var most = 0
    }

    @Test func runsOneRenderAtATime() async {
        let counter = Counter()
        let renders = (0..<3).map { _ in
            Task { @MainActor in
                await ResumeRenderGate.run {
                    counter.inFlight += 1
                    counter.most = max(counter.most, counter.inFlight)
                    try? await Task.sleep(for: .milliseconds(50))
                    counter.inFlight -= 1
                    return true
                }
            }
        }
        for render in renders { #expect(await render.value == true) }
        #expect(counter.most == 1)
    }
}

/// The Review's AI assessment and consistency rules against app.js (`latestReviewGrade`,
/// `renderConsistency`).
@MainActor
struct ResumeReviewAssessmentTests {
    @Test func keepsOnlyAGradeForThisResumeAndSource() {
        let checks: JSONValue = .array((0..<5).map { _ in .object(["status": .string("pass"), "title": .string("Dates")]) })
        let grade: JSONValue = .object([
            "resumeId": .string("r1"), "checks": checks, "score": .number(81),
            "criteria": .array([.object(["id": .string("impact"), "reason": .string("Clear"), "weight": .number(1), "rating": .number(3)])]),
            "sourceHash": .string("h1"),
        ])
        let context: JSONValue = .object(["sourceHash": .string("h1")])
        #expect(ResumeReview.validGrade(grade, context: context, resumeID: "r1") == grade)
        #expect(ResumeReview.validGrade(grade, context: context, resumeID: "r2") == nil)
        #expect(ResumeReview.validGrade(grade, context: .object(["sourceHash": .string("h2")]), resumeID: "r1") == nil)
        #expect(ResumeReview.validGrade(nil, context: context, resumeID: "r1") == nil)
    }

    @Test func summarizesConsistencyInTheWebsWords() {
        let safe: JSONValue = .object(["safeToAutoFix": .bool(true), "fix": .object(["value": .string("NY")])])
        let review: JSONValue = .object(["message": .string("Check it")])
        #expect(ResumeReviewView.consistencySummary(.object(["consistency": .object(["findings": .array([])])]))
            == "No differences found in the checks below.")
        #expect(ResumeReviewView.consistencySummary(.object(["consistency": .object(["findings": .array([safe, review])])]))
            == "2 differences to review · 1 ready to apply")
    }
}

/// The library grid: as many columns as fit, in rows whose footers line up.
@MainActor
struct ResumeLibraryGridTests {
    @Test func fitsColumnsAndFillsRowsInOrder() {
        #expect(ResumeLibraryView.columns(width: 370, tile: 150) == 2)
        #expect(ResumeLibraryView.columns(width: 370, tile: 320) == 1)
        #expect(ResumeLibraryView.columns(width: 0, tile: 150) == 1)
        let resumes: [JSONValue] = (1...3).map { .object(["id": .string("r\($0)")]) }
        #expect(ResumeLibraryView.rows(resumes, columns: 2).map { $0.map(\.nodeID) } == [["r1", "r2"], ["r3"]])
    }
}

/// Paste or upload against app.js (`syncNewResumeSource`, `resumeFileProblem`,
/// `importConversionProblem`) and state.mjs's new-resume title.
struct ResumeImportRulesTests {
    @Test func countsAndChecksFilesInTheWebsWords() {
        #expect(ResumeImport.count("abc") == "3 / 30,000 characters")
        #expect(ResumeImport.count(String(repeating: "a", count: 30_001)) == "30,001 / 30,000 characters. Shorten it to continue.")
        #expect(ResumeImport.fileProblem(name: "cv.txt", size: 10, limit: 5_242_880) == "Choose a PDF or Word (.docx) file.")
        #expect(ResumeImport.fileProblem(name: "cv.pdf", size: 0, limit: 5_242_880) == "This file is empty. Choose a resume containing text.")
        #expect(ResumeImport.fileProblem(name: "cv.DOCX", size: 6_000_000, limit: 5_242_880) == "Choose a file smaller than 5 MB.")
        #expect(ResumeImport.fileProblem(name: "cv.pdf", size: 100, limit: 5_242_880) == nil)
    }

    @Test func refusesAFileWithNoSectionsAndNamesTheImport() {
        let personalOnly: JSONValue = .object(["audit": .object(["groups": .object([:])]), "validation": .object(["candidate": .object([
            "sections": .array([.object(["type": .string("personal"), "entries": .array([.object([:])])])]),
        ])])])
        #expect(ResumeImport.conversionProblem(personalOnly) == "We couldn't find resume sections in this file. Choose a PDF or Word resume with selectable text.")
        let candidate: JSONValue = .object([
            "sections": .array([.object(["type": .string("personal"), "entries": .array([.object(["name": .string("AVERY LIN")])])])]),
            "source": .object(["label": .string("cv.pdf")]),
        ])
        #expect(ResumeImport.title(candidate, typed: "") == "Avery Lin")
        #expect(ResumeImport.title(candidate, typed: " IB 2026 ") == "IB 2026")
        #expect(ResumeImport.title(.object(["source": .object(["label": .string("cv.pdf")])]), typed: "") == "cv")
    }
}

/// Saved jobs and the job list against saved-jobs.mjs and app.js's tailoring dialog.
@MainActor
struct ResumeJobRulesTests {
    private static func job(_ role: String, _ company: String, location: String = "", text: String = String(repeating: "Model deals and build decks. ", count: 2)) -> JSONValue {
        .object(["role": .string(role), "company": .string(company), "location": .string(location), "jobText": .string(text)])
    }

    @Test func checksJobsInTheWebsWords() throws {
        #expect(throws: ResumeError.self) { try ResumeSavedJobs.fields(Self.job("Analyst", "Bank", text: "Too short")) }
        let posting: JSONValue = .object([
            "role": .string("Analyst"), "company": .string("Bank"), "jobText": .string(String(repeating: "x", count: 40)),
            "url": .string("https://jobs.lever.co/bank/1"), "location": .string("New York"), "firmType": .string("ib"),
        ])
        #expect(try ResumeSavedJobs.fields(posting)["url"]?.textValue == "https://jobs.lever.co/bank/1")
        var elsewhere = posting
        elsewhere["url"] = .string("https://example.com/job")
        #expect(throws: ResumeError.self) { try ResumeSavedJobs.fields(elsewhere) }
        #expect(ResumeSavedJobs.read(.object(["version": .number(2), "jobs": .array([])])) == nil)
    }

    @Test func savesUpdatesAndStagesAJob() throws {
        let saved = ResumeSavedJobs(folder: nil)
        let first = try saved.save(Self.job("Analyst", "Bank"))
        #expect(saved.stage(first.nodeID) == "Saved")
        // The same title, company and text is the same job.
        try saved.save(Self.job("Analyst", "Bank"))
        #expect(saved.jobs.count == 1)
        try saved.setStage(first.nodeID, "Interviewing")
        #expect(saved.stage(first.nodeID) == "Interviewing")
        #expect(throws: ResumeError.self) { try saved.setStage("gone", "Applied") }
        #expect(ResumeSavedJobs.read(saved.stored["savedJobs"])?.count == 1)
        #expect(ResumeSavedJobs.readStages(saved.stored["jobStages"])?.count == 1)
    }

    @Test func filtersAndRanksOpeningsAsTheWebDoes() {
        let jobs = [
            Self.job("Vice President, M&A", "Zeta Partners", location: "London"),
            Self.job("Summer Analyst", "Alpha Bank", location: "New York, NY"),
            Self.job("Associate", "Alpha Bank"),
        ]
        let sources: [JSONValue] = [.object(["company": .string("Alpha Bank"), "group": .string("bb")])]
        #expect(ResumeJobCatalog.level(jobs[0]) == "Vice president")
        #expect(ResumeJobCatalog.cities(jobs[1]) == ["New York"])
        let ranked = ResumeJobCatalog.visible(jobs, scope: .all, sources: sources, query: "", city: "", level: "", company: "")
        #expect(ranked.map { $0.text("role") } == ["Summer Analyst", "Associate", "Vice President, M&A"])
        #expect(ResumeJobCatalog.visible(jobs, scope: .all, sources: sources, query: "alpha new", city: "", level: "", company: "").count == 1)
        #expect(ResumeJobCatalog.visible(jobs, scope: .all, sources: sources, query: "", city: "", level: "", company: "group:bb").count == 2)
        #expect(ResumeJobCatalog.count(1, scope: .all, city: "") == "1 job · All cities")
        #expect(ResumeJobCatalog.count(3, scope: .saved, city: "") == "3 jobs saved")
    }

    @Test func wordsTheTailoredCopyAndAnEmptyFirm() {
        let result: JSONValue = .object(["changes": .object(["rewrittenBullets": .number(2), "reorderedGroups": .number(1)])])
        #expect(ResumeJobCatalog.tailored(result) == "Your tailored copy is ready: 2 bullets reworded, 1 list reordered.")
        #expect(ResumeJobCatalog.tailored(.object([:])) == "Copy created. AI found no supported content changes for this job.")
        let stale: JSONValue = .object(["company": .string("Bank"), "stale": .bool(true)])
        #expect(ResumeJobsSheet.firmMessage(stale, watch: nil) == "The latest openings couldn't be loaded. You can check the firm’s website directly.")
    }

    /// RB-33: the web editor's library, saved jobs and chats come over once, and nothing repeats.
    @Test func bringsOverTheWebEditorsResumesJobsAndChats() throws {
        let library = ResumeLibrary(engine: try ResumeLibraryTests.engine())
        var web = library.data
        var mine = try #require(library.current)
        mine["id"] = .string("resume-web-1")
        var document = mine
        document["id"] = .string("resume-doc")
        document["documentRef"] = .object(["id": .string("doc-1")])
        web["resumes"] = .array((web["resumes"]?.items ?? []) + [mine, document])
        let source = ResumeSavedJobs(folder: nil)
        try source.save(Self.job("Analyst", "Bank"))
        let archive: JSONValue = .object([
            "version": .number(2), "activeId": .string("chat-1"),
            "chats": .array([.object(["id": .string("chat-1"), "draft": .string(""), "messages": .array([])])]),
        ])
        func text(_ value: JSONValue?) throws -> String { String(decoding: try #require(value?.encoded()), as: UTF8.self) }
        let stored = [
            ResumeWebImport.libraryKey: try text(web),
            ResumeWebImport.jobsKey: try text(source.stored["savedJobs"]),
            ResumeWebImport.stagesKey: try text(source.stored["jobStages"]),
            ResumeWebImport.chatsPrefix + "resume-web-1": try text(archive),
        ]
        let jobs = ResumeSavedJobs(folder: nil)
        let chats = ResumeChatStore(folder: nil)
        // The complete document stays behind, named, and doesn't hold back the rest.
        let first = ResumeWebImport.bring(stored, library: library, jobs: jobs, chats: chats)
        #expect(first.brought == ["1 resume", "saved jobs", "Coach chats"])
        #expect(first.failures == ["resume-doc": ResumeWebImport.documentReason])
        #expect(library.resume("resume-web-1") != nil && library.resume("resume-doc") == nil)
        #expect(jobs.jobs.count == 1)
        #expect(chats.archive("resume-web-1") == archive)
        let again = ResumeWebImport.bring(stored, library: library, jobs: jobs, chats: chats)
        #expect(again.brought.isEmpty && again.failures == first.failures)
        #expect(ResumeWebImport.message(brought: ["3 resumes"], failures: ["a": "The resume library is full."])
            == "Brought over 3 resumes from the web editor. 1 resume couldn't come over: The resume library is full.")
    }
}

/// The bullet format bar against bullet-editor.mjs's `readBulletEditor` shape.
struct ResumeBulletFormatTests {
    @Test func togglesAMarkOnTheSelectionAndOffWhenAllHaveIt() throws {
        let text = "Led a $2bn sale"
        let bold = try #require(ResumeBulletFormat.toggled("bold", 4..<8, text, nil))
        #expect(bold["runs"] == .array([.object(["start": .number(4), "end": .number(8), "bold": .bool(true)])]))
        #expect(bold.text("align") == "left")
        #expect(ResumeBulletFormat.has("bold", 4..<8, text, bold))
        #expect(!ResumeBulletFormat.has("bold", 0..<8, text, bold))
        // All of it bold: the toggle takes it off; the alignment stays, as the web's editor keeps it.
        #expect(ResumeBulletFormat.toggled("bold", 4..<8, text, bold)?["runs"] == .array([]))
    }

    @Test func linksClearsAndAligns() throws {
        let text = "See deck"
        let linked = try #require(ResumeBulletFormat.linked("https://example.com", 4..<8, text, nil))
        #expect(ResumeBulletFormat.link(4..<8, text, linked) == "https://example.com")
        #expect(ResumeRules.normalizedFormatting(text, linked) != nil)
        #expect(ResumeBulletFormat.cleared(0..<8, text, linked)?["runs"] == .array([]))
        let centered = try #require(ResumeBulletFormat.aligned("center", text, nil))
        #expect(ResumeBulletFormat.align(text, centered) == "center")
        #expect(ResumeBulletFormat.aligned("default", text, centered) == nil)
    }

    @Test func countsScalarsAsTheWebDoes() {
        let text = "🚀 up"
        let range = text.index(text.startIndex, offsetBy: 2)..<text.endIndex
        #expect(ResumeBulletFormat.offsets(range, in: text) == 2..<4)
    }
}

/// Coach's proposals against app.js `coachChangeDescription`, `coachAppliedSummary`,
/// `coachRequestedValue`, `coachReviewMatches` and state.mjs `applyValidatedCandidate`.
@MainActor
struct ResumeCoachTests {
    private static func hash(_ value: JSONValue) -> String {
        SHA256.hash(data: Data(value.canonical.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func validation(_ current: JSONValue, _ candidate: JSONValue, hash: String? = nil) -> JSONValue {
        .object([
            "valid": .bool(true), "status": .string("validated"), "resumeId": .string(current.nodeID),
            "baseRevision": current["revision"] ?? .null, "selectedChangeIds": .array([.string("c1")]),
            "sourceHash": .string(String(repeating: "a", count: 64)), "proposalHash": .string(String(repeating: "b", count: 64)),
            "candidateHash": .string(hash ?? Self.hash(candidate)), "candidate": candidate,
        ])
    }

    @Test func appliesOnlyAValidatedCandidateWithItsHash() throws {
        let library = ResumeLibrary(engine: try ResumeLibraryTests.engine())
        let current = try #require(library.current)
        var candidate = current
        ResumeTree.update(&candidate, "bullet-1") { $0["text"] = .string("Built a three-statement LBO model") }
        // A wrong hash, or a change outside the sections, changes nothing.
        #expect(throws: ResumeError.self) {
            try library.applyValidatedCandidate(Self.validation(current, candidate, hash: String(repeating: "c", count: 64)), formatting: [:])
        }
        var retitled = candidate
        retitled["title"] = .string("Someone else")
        #expect(throws: ResumeError.self) { try library.applyValidatedCandidate(Self.validation(current, retitled), formatting: [:]) }
        #expect(library.current == current)

        try library.applyValidatedCandidate(Self.validation(current, candidate), formatting: [:])
        #expect(library.current.flatMap { ResumeTree.node($0, "bullet-1") }?.text("text") == "Built a three-statement LBO model")
        #expect(library.current?["revision"]?.integerValue == 1)
        try library.undo()
        #expect(library.current == current)
    }

    @Test func describesAndSummarizesChangesAsTheWeb() throws {
        let library = ResumeLibrary(engine: try ResumeLibraryTests.engine())
        let resume = try #require(library.current)
        let fields = library.engine?.designFields ?? .null
        let rewrite: JSONValue = .object([
            "id": .string("c1"), "kind": .string("replace-field"), "targetId": .string("bullet-1"),
            "field": .string("text"), "value": .string("Built an LBO model"),
        ])
        #expect(ResumeCoach.name("bullet-1", in: resume) == "Harrowgate Partners: Built a three-statement model")
        #expect(ResumeCoach.describe(rewrite, in: resume, fields: fields)
            == "Harrowgate Partners: Built a three-statement model · Replace text with “Built an LBO model”")
        var message = ResumeCoach.Message(role: "assistant", content: "Done.", proposal: .object(["changes": .array([rewrite])]))
        message.applied = true
        message.appliedChangeIDs = ["c1"]
        #expect(ResumeCoach.summary(message, in: resume, fields: fields) == "Updated wording for Harrowgate Partners: Built a three-statement model.")
        let size: JSONValue = .object([
            "id": .string("c2"), "kind": .string("set-formatting"), "targetId": .string(resume.nodeID),
            "field": .string("fontSize"), "value": .number(12),
        ])
        #expect(ResumeCoach.comparison(size, .number(12), fields: fields) == "12")
        #expect(ResumeCoach.requested(size, .object(["sourceText": .string("Change the font size to 12")]), fields: fields))
        #expect(!ResumeCoach.requested(size, .object(["sourceText": .string("Make it fit on one page")]), fields: fields))
    }

    @Test func keepsThePermissionAndMatchesOnlyTheCheckedSelection() throws {
        let library = ResumeLibrary(engine: try ResumeLibraryTests.engine())
        let (defaults, suite) = makeSuite()
        defer { removeSuite(suite) }
        let coach = ResumeCoach(library: library, defaults: defaults, store: ResumeChatStore(folder: nil))
        #expect(coach.permission == .ask)
        coach.setPermission(.auto)
        #expect(ResumeCoach(library: library, defaults: defaults, store: ResumeChatStore(folder: nil)).permission == .auto)

        let resume = try #require(library.current)
        let change: JSONValue = .object(["id": .string("c1"), "kind": .string("replace-field"), "targetId": .string("bullet-1")])
        var message = ResumeCoach.Message(
            role: "assistant", content: "Here is a draft.",
            context: .object(["revision": resume["revision"] ?? .null, "updatedAt": resume["updatedAt"] ?? .null]),
            proposal: .object([
                "runId": .string("run-1"), "changes": .array([change]),
                "visualReview": .object(["status": .string("pass"), "selectedChangeIds": .array([.string("c1")])]),
            ])
        )
        #expect(!coach.isStale(message))
        #expect(coach.reviewMatches(message))
        message.excluded = ["c1"]
        #expect(!coach.reviewMatches(message))
        #expect(message.json(stale: false)["proposalState"] == .string("pending"))
    }

    @Test func savesEachResumesChatsInTheWebsShape() throws {
        let library = ResumeLibrary(engine: try ResumeLibraryTests.engine())
        let store = ResumeChatStore(folder: nil)
        let (defaults, suite) = makeSuite()
        defer { removeSuite(suite) }
        let coach = ResumeCoach(library: library, defaults: defaults, store: store)
        coach.load(library.activeID)
        coach.newChat()
        #expect(coach.chats.count == 1)
        coach.draft = "Tighten my summer bullets"
        coach.newChat()
        #expect(coach.chats.count == 2)
        let archive = try #require(store.archive(library.activeID))
        #expect(archive["version"]?.integerValue == 2)
        #expect(archive["chats"]?.items?.first?.text("draft") == "Tighten my summer bullets")
        coach.deleteChat(coach.chats[0].id)
        coach.deleteChat(coach.chats[0].id)
        #expect(coach.chats.count == 1)
    }

    @Test func readsTheWebsArchiveKeepingWhatItDoesntUse() throws {
        let long = "Rewrite my Harrowgate bullets so they lead with the deal size and the result"
        let web: JSONValue = .object([
            "version": .number(2), "activeId": .string("chat-2"),
            "chats": .array([.object([
                "id": .string("chat-1"), "createdAt": .string("2026-10-01T12:00:00Z"), "updatedAt": .string("2026-10-01T12:00:00Z"),
                "draft": .string(""), "scrollTop": .number(120),
                "messages": .array([
                    .object(["role": .string("user"), "content": .string(long)]),
                    .object(["role": .string("assistant"), "content": .string("Here is a stronger version."),
                             "grade": .object(["score": .number(80)])]),
                ]),
            ])]),
        ])
        guard case .chats(let chats, let active) = ResumeCoach.saved(web) else {
            Issue.record("The web's archive should read")
            return
        }
        #expect(active == "chat-1")
        #expect(chats[0].displayTitle == "Rewrite my Harrowgate bullets so they lead with…")
        #expect(chats[0].stored["scrollTop"] == .number(120))
        #expect(chats[0].stored["messages"]?.items?.last?["grade"] == .object(["score": .number(80)]))
        #expect(ResumeCoach.saved(.object(["version": .number(2), "deleted": .bool(true)])) == .empty)
        #expect(ResumeCoach.saved(.object(["version": .number(1), "chats": .array([])])) == .unreadable)
    }

    @Test func resumeScoresReadAsBandsNeverNumbers() {
        #expect(ResumeReview.band(100) == "Nailed It")
        #expect(ResumeReview.band(80) == "Nailed It")
        #expect(ResumeReview.band(79) == "Almost There")
        #expect(ResumeReview.band(60) == "Almost There")
        #expect(ResumeReview.band(59) == "Shaky")
        #expect(ResumeReview.band(4, of: 5) == "Nailed It")
        #expect(ResumeReview.band(3, of: 5) == "Almost There")
        #expect(ResumeReview.band(12, of: 30) == "Shaky")
        #expect(ResumeReview.band(3, of: 0) == nil)
    }
}
