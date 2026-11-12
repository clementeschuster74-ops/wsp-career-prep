import Foundation
import Observation
import os

/// The Resume Builder's library (resume-builder/app/state.mjs `ResumeStore`): every resume, the one
/// being edited, the default, version history, review notes, and undo and redo for the open
/// resume. One copy for the whole app, saved after every change to `resume-library.json` in the
/// app's folder of Application Support, in the web's library format, so Back up library and
/// Restore backup move a library between the website and the app unchanged.
///
/// The first open needs the gateway: `/api/bootstrap` brings the engine's limits, the example
/// library, the blank and canonical resumes and the page template, and design.json the Design
/// settings. Both are kept in `resume-engine.json`, so editing works offline after that; the page,
/// downloads, review checks, imports and AI still need the gateway, as on the web.
///
/// Every change runs on a copy and is checked with the web's rules (`ResumeRules`) before it
/// replaces the library, so a change the web would reject leaves everything as it was and throws
/// the web's message. Typing in a field is one undo step until another change, undo, redo or a
/// switch of resume ends it (`beginTextEdit` and `endTextEdit`). The web's cross-tab merge
/// (sync.mjs) isn't needed: one process owns the one file.
@MainActor @Observable final class ResumeLibrary {
    static let shared: ResumeLibrary = {
        opened = true
        return ResumeLibrary(folder: StoreFiles.folder)
    }()

    /// Whether this run opened the shared library, so the shell's flush doesn't open it (which
    /// reads and checks its files) only to find nothing to write.
    private(set) static var opened = false

    enum Phase: Equatable {
        /// Asking the gateway for the engine's setup (no library saved yet, or no setup kept).
        case opening
        case ready
        /// The first open couldn't reach the gateway; nothing was saved.
        case unavailable
        /// The saved library couldn't be read. The file was copied aside unchanged.
        case recovery
    }

    /// The engine's setup from `/api/bootstrap` and design.json, as last fetched.
    struct Engine: Equatable, Sendable {
        let bootstrap: JSONValue
        let designFields: JSONValue
        let limits: ResumeLimits

        init?(bootstrap: JSONValue, designFields: JSONValue) {
            guard let limits = ResumeLimits(bootstrap["limits"]), designFields.fields?.isEmpty == false,
                  bootstrap["blankResume"]?.fields != nil, bootstrap["canonicalResume"]?.fields != nil,
                  bootstrap["template"]?.fields != nil
            else { return nil }
            self.bootstrap = bootstrap
            self.designFields = designFields
            self.limits = limits
        }

        var blankResume: JSONValue { bootstrap["blankResume"] ?? .object([:]) }
        var canonicalResume: JSONValue { bootstrap["canonicalResume"] ?? .object([:]) }
        var template: JSONValue { bootstrap["template"] ?? .object([:]) }
        /// The fonts this engine can export (Design hides the rest, app.js:1166).
        var fonts: [String] { bootstrap["fonts"]?.items?.compactMap(\.textValue) ?? [] }
        var contactDelimiters: [String]? { bootstrap["contactDelimiters"]?.items?.compactMap(\.textValue) }
        /// `bootstrap.ai.configured`: Coach and the other AI tools can reply.
        var aiConfigured: Bool { bootstrap["ai"]?["configured"]?.flagValue == true }

        var stored: JSONValue { .object(["bootstrap": bootstrap, "designFields": designFields]) }
    }

    nonisolated static let undoLimit = 60
    /// The web's message for a library it can't read (state.mjs `loadError`).
    static let recoveryMessage = "Saved data needs recovery. The original is preserved; download it or retry before resetting."

    private(set) var phase: Phase = .opening
    private(set) var engine: Engine?
    /// The whole library, in the web's format: `schemaVersion`, `libraryRevision`, `activeResumeId`,
    /// `resumes`, `revisions` and, when set, `defaultResumeId` and `notes`.
    private(set) var data: JSONValue = .object([:])
    /// Bumped by every change of content or selection (state.mjs `generation`), so work started on
    /// an earlier state (a page render, a review) can tell it is stale.
    private(set) var generation = 0
    /// A save is on its way to the file.
    private(set) var saving = false
    /// A write failed; changes since stay in memory for this run.
    private(set) var saveFailed = false
    @ObservationIgnored private var saves = 0
    @ObservationIgnored private var tracking = false
    /// The unreadable file as it was, for Download original data while recovery shows.
    private(set) var recoveryOriginal: Data?
    private(set) var undoStack: [JSONValue] = []
    private(set) var redoStack: [JSONValue] = []
    @ObservationIgnored private var textCheckpoint: JSONValue?

    @ObservationIgnored private let libraryURL: URL?
    @ObservationIgnored private let engineURL: URL?
    @ObservationIgnored private let gateway: ResumeGateway
    @ObservationIgnored private let libraryWriter: StoreWriter<JSONValue>?
    @ObservationIgnored private let engineWriter: StoreWriter<JSONValue>?
    @ObservationIgnored private var opening: Task<Void, Never>?

    private nonisolated static let logger = Logger(subsystem: "WSPPrep", category: "resume-library")
    private nonisolated static let warning = "Resume library storage unavailable; changes remain in memory."

    /// `folder` nil keeps everything in memory (previews and tests that pass their own engine).
    init(folder: URL?, gateway: ResumeGateway = .live) {
        self.gateway = gateway
        libraryURL = folder?.appending(path: "resume-library.json")
        engineURL = folder?.appending(path: "resume-engine.json")
        let encode: @Sendable (JSONValue) -> Data? = { $0.encoded() }
        libraryWriter = libraryURL.map { StoreWriter(url: $0, logger: Self.logger, warning: Self.warning, encode: encode) }
        engineWriter = engineURL.map { StoreWriter(url: $0, logger: Self.logger, warning: Self.warning, encode: encode) }
        if let engineURL, let saved = (try? Data(contentsOf: engineURL)).flatMap(JSONValue.decoded),
           let bootstrap = saved["bootstrap"], let fields = saved["designFields"] {
            engine = Engine(bootstrap: bootstrap, designFields: fields)
        }
        if let engine { load(engine) }
    }

    /// For tests and previews: a library already set up with `engine` and `library` (the example
    /// library when nil), kept in memory.
    init(engine: Engine, library: JSONValue? = nil) {
        gateway = .live
        libraryURL = nil
        engineURL = nil
        libraryWriter = nil
        engineWriter = nil
        self.engine = engine
        if let library, let migrated = try? ResumeRules.migrated(library, limits: engine.limits, designFields: engine.designFields) {
            data = migrated
            phase = .ready
        } else {
            seed(engine)
        }
    }

    // MARK: Opening

    /// Opens the library: reads the saved file, or on the first open fetches the engine's setup and
    /// starts from its example library. With a library already open, it only refreshes the setup
    /// (the AI status can change), keeping the saved one when the gateway can't be reached.
    func open() {
        guard opening == nil else { return }
        opening = Task { [weak self] in
            await self?.fetchEngine()
            self?.opening = nil
        }
    }

    /// Reconnect from the first-open failure.
    func reconnect() {
        guard phase == .unavailable else { return }
        phase = .opening
        open()
    }

    private func fetchEngine() async {
        let gateway = self.gateway
        async let bootstrap = gateway.bootstrap()
        async let fields = gateway.designFields()
        let (reply, design) = await (bootstrap, fields)
        guard let value = reply.value, let designFields = design.value,
              let fetched = Engine(bootstrap: value, designFields: designFields)
        else {
            if phase == .opening { phase = .unavailable }
            return
        }
        engine = fetched
        engineWriter?.save(fetched.stored)
        if phase == .opening || phase == .unavailable { load(fetched) }
    }

    /// Reads the saved library with `engine`'s rules. None saved starts from the example library;
    /// one that isn't readable or breaks a rule is copied aside, untouched, and recovery shows.
    private func load(_ engine: Engine) {
        guard let libraryURL, FileManager.default.fileExists(atPath: libraryURL.path(percentEncoded: false)) else {
            seed(engine)
            return
        }
        let raw = try? Data(contentsOf: libraryURL)
        guard let saved = raw.flatMap(JSONValue.decoded),
              let migrated = try? ResumeRules.migrated(saved, limits: engine.limits, designFields: engine.designFields)
        else {
            if recoveryOriginal == nil { _ = StoreFiles.setAside(libraryURL, keepingOriginal: true) }
            recoveryOriginal = raw ?? Data()
            phase = .recovery
            return
        }
        data = migrated
        recoveryOriginal = nil
        phase = .ready
    }

    /// Retry recovery: reads the saved file again.
    func retryRecovery() {
        guard phase == .recovery, let engine else { return }
        load(engine)
    }

    /// The example library as the web starts a fresh one (app.js:8179-8183): the first resume open
    /// when none is named, and no example as the default.
    private func seed(_ engine: Engine) {
        var library = engine.bootstrap["initialLibrary"] ?? .null
        if let resumes = library["resumes"]?.items, let first = resumes.first {
            if library.text("activeResumeId").isEmpty { library["activeResumeId"] = .string(first.nodeID) }
            let defaultID = library.text("defaultResumeId")
            if !resumes.contains(where: { $0.nodeID == defaultID && !Self.isExample($0) }) { library["defaultResumeId"] = nil }
        }
        guard let migrated = try? ResumeRules.migrated(library, limits: engine.limits, designFields: engine.designFields) else {
            // The engine's own example library broke its rules: start from its canonical resume.
            let resume = Self.normalized(engine.canonicalResume, engine)
            data = .object([
                "schemaVersion": .number(1), "libraryRevision": .number(0), "activeResumeId": .string(resume.nodeID),
                "resumes": .array([resume]), "revisions": .object([resume.nodeID: .array([])]),
            ])
            phase = .ready
            return
        }
        data = migrated
        phase = .ready
    }

    /// Reset library (recovery): the example library replaces the unreadable one, whose copy stays
    /// aside. Nothing changes when the save is refused.
    func resetLibrary() throws {
        guard let engine else { throw Self.notReady }
        let saved = (data, phase)
        seed(engine)
        let seeded = data
        (data, phase) = saved
        try commit(seeded)
        phase = .ready
        clearHistory()
        recoveryOriginal = nil
    }

    /// Whether changes go to a file (false when the app's folder couldn't be opened: memory only).
    var persists: Bool { libraryWriter != nil }

    /// The web's save status ("Saving…", "Saved", "Saving needs attention"), for the editor bar.
    var saveStatus: String {
        guard persists else { return "Not saved on this device" }
        return saveFailed ? "Saving needs attention" : saving ? "Saving…" : "Saved"
    }

    /// Writes any save still on its way (the shell's scene-phase flush).
    func flush() {
        libraryWriter?.flush()
        if let libraryWriter { saveFailed = libraryWriter.stopped }
    }

    // MARK: Reading

    var resumes: [JSONValue] { data["resumes"]?.items ?? [] }
    var activeID: String { data.text("activeResumeId") }
    var defaultID: String? { data["defaultResumeId"]?.textValue }
    var current: JSONValue? { resume(activeID) }
    var canUndo: Bool { !undoStack.isEmpty || textCheckpointChanged }
    var canRedo: Bool { !redoStack.isEmpty }

    func resume(_ id: String) -> JSONValue? { resumes.first { $0.nodeID == id } }

    /// The open resume's saved versions, newest first.
    var versions: [JSONValue] { data["revisions"]?[activeID]?.items ?? [] }

    /// An example from the engine's library: ids start with "demo-" (app.js:139).
    static func isExample(_ resume: JSONValue) -> Bool { resume.nodeID.hasPrefix("demo-") }

    /// The library tab a resume belongs in (app.js `libraryKind`).
    static func isTailored(_ resume: JSONValue) -> Bool { resume.text("kind") == "tailored" }

    private var textCheckpointChanged: Bool {
        guard let textCheckpoint, let current else { return false }
        return Self.comparable(textCheckpoint) != Self.comparable(current)
    }

    // MARK: Library changes

    /// Opens `id` for editing (state.mjs `activate`): undo starts over.
    func activate(_ id: String) throws {
        guard resume(id) != nil else { throw ResumeError("not-found", "Resume not found.") }
        endTextEdit()
        guard id != activeID else { return }
        var next = data
        next["activeResumeId"] = .string(id)
        try commit(next)
        clearHistory()
    }

    /// New resume (`createFromTemplate`): the engine's blank resume, or a copy of its canonical
    /// resume, titled `title` or the web's default. Returns the new resume's id, now the open one.
    @discardableResult
    func create(blank: Bool, title: String = "") throws -> String {
        guard let engine else { throw Self.notReady }
        let template = Self.normalized(blank ? engine.blankResume : engine.canonicalResume, engine)
        var value = template
        value["id"] = .string(Self.uid("resume"))
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        value["title"] = .string(!trimmed.isEmpty ? trimmed : blank ? "Untitled Resume" : "\(template.text("title")) — Copy")
        value["createdAt"] = .string(Self.now())
        value["updatedAt"] = .string(Self.now())
        value["revision"] = .number(0)
        return try add(value).nodeID
    }

    /// `addResume`: adds a resume (a new id when it repeats one), checked against the rules.
    @discardableResult
    func add(_ resume: JSONValue, activate: Bool = true) throws -> JSONValue {
        guard let engine else { throw Self.notReady }
        guard resumes.count < engine.limits.maxResumes else {
            throw ResumeError("limit-exceeded", "The resume library is full.")
        }
        guard resume.fields != nil, resume["sections"]?.items != nil, !resume.nodeID.isEmpty else {
            throw ResumeError("invalid-resume", "Imported resume is invalid.")
        }
        var value = resume
        if value["presentation"] == nil { value = ResumeRules.normalizedPresentation(value, fields: engine.designFields) }
        if self.resume(value.nodeID) != nil { value["id"] = .string(Self.uid("resume")) }
        if value.text("createdAt").isEmpty { value["createdAt"] = .string(Self.now()) }
        value["updatedAt"] = .string(Self.now())
        guard ResumeRules.validResume(value, limits: engine.limits, designFields: engine.designFields) else {
            throw ResumeError("invalid-library", "Imported resume is invalid.")
        }
        value = ResumeRules.repairedTransactionOwner(value)
        endTextEdit()
        var next = data
        next["resumes"] = .array(resumes + [value])
        next["revisions"]?[value.nodeID] = .array([])
        if activate { next["activeResumeId"] = .string(value.nodeID) }
        try commit(next)
        if activate { clearHistory() }
        return value
    }

    /// Duplicate (`cloneCurrent` from the library): a copy of `id` beside it, not opened. Node ids
    /// stay the same in the copy, as the web keeps them (the resume id scopes them).
    @discardableResult
    func duplicate(_ id: String) throws -> JSONValue {
        guard let base = resume(id) else { throw ResumeError("not-found", "That resume is no longer in the library.") }
        guard base["documentRef"] == nil else {
            throw ResumeError("document-editor-required", "Duplicate this complete document through the Docs editor to preserve its contents.")
        }
        if let engine, resumes.count >= engine.limits.maxResumes {
            throw ResumeError("limit-exceeded", "The resume library is full. Remove a resume before creating another copy.")
        }
        var clone = base
        clone["id"] = .string(Self.uid("resume"))
        clone["kind"] = .string(Self.isTailored(base) ? "tailored" : "copy")
        clone["baseResumeId"] = .string(base.nodeID)
        clone["title"] = .string("\(base.text("title")) — Copy")
        clone["source"] = .object([
            "kind": .string("clone"), "label": .string("Cloned from \(base.text("title"))"), "needsReview": .bool(false),
        ])
        clone["createdAt"] = .string(Self.now())
        clone["updatedAt"] = .string(Self.now())
        clone["revision"] = .number(0)
        return try add(clone, activate: false)
    }

    /// Delete resume (`deleteCurrent`, for any resume): its versions and notes go with it, and the
    /// one before it opens when it was open. The last resume can't be deleted.
    func delete(_ id: String) throws {
        guard resumes.count > 1 else { throw ResumeError("last-resume", "Keep at least one resume in the library.") }
        guard let index = resumes.firstIndex(where: { $0.nodeID == id }) else { return }
        endTextEdit()
        var next = data
        var list = resumes
        list.remove(at: index)
        next["resumes"] = .array(list)
        next["revisions"]?[id] = nil
        next["notes"]?[id] = nil
        if defaultID == id { next["defaultResumeId"] = nil }
        let wasOpen = activeID == id
        if wasOpen { next["activeResumeId"] = .string(list[max(0, index - 1)].nodeID) }
        try commit(next)
        if wasOpen { clearHistory() }
    }

    /// Set as default (`setDefaultResume`).
    func setDefault(_ id: String) throws {
        guard resume(id) != nil else { throw ResumeError("not-found", "Resume not found.") }
        var next = data
        next["defaultResumeId"] = .string(id)
        try commit(next)
    }

    // MARK: Editing the open resume

    /// A field typed into (`setField`): `value` replaces `nodeID.field`, as one undo step with the
    /// rest of this text edit. Editing a bullet's text drops its formatting runs; editing a part the
    /// importer couldn't read clears that note.
    func setField(_ nodeID: String, _ field: String, _ value: String) throws {
        try requireStructured()
        guard let engine, var resume = current, let node = ResumeTree.node(resume, nodeID) else {
            throw ResumeError("unknown-field", "Unknown editable field \(nodeID).\(field)")
        }
        let optional = node.nodeType == "personal" && ["website", "workPreferences"].contains(field) && node[field] == nil
        guard node[field]?.textValue != nil || optional else {
            throw ResumeError("unknown-field", "Unknown editable field \(nodeID).\(field)")
        }
        guard ResumeRules.isText(.string(value), maximum: engine.limits.maxFieldChars) else {
            throw ResumeError("limit-exceeded", "Field is invalid or too long; your draft was not saved.")
        }
        guard node[field]?.textValue != value else { return }
        beginTextEdit()
        ResumeTree.update(&resume, nodeID) { node in
            node[field] = .string(value)
            if node.nodeType == "bullet", field == "text" { node["formatting"] = nil }
        }
        let part = Self.unreadPart(resume, of: nodeID)
        Self.clearUnread(&resume, part)
        try replaceCurrent(Self.touched(resume), typing: true)
    }

    /// A bullet's text and formatting (`setBulletContent`): `formatting` nil drops it. A text edit
    /// joins the current text edit; otherwise it is its own change, saved as "Edited bullet".
    func setBulletContent(_ id: String, text: String, formatting: JSONValue?, textEdit: Bool) throws {
        try requireStructured()
        guard let engine, var resume = current, let node = ResumeTree.node(resume, id), node.nodeType == "bullet" else {
            throw ResumeError("not-found", "Bullet not found.")
        }
        guard ResumeRules.isText(.string(text), maximum: engine.limits.maxFieldChars) else {
            throw ResumeError("limit-exceeded", "Bullet text is invalid or too long.")
        }
        let normalized = formatting.flatMap { ResumeRules.normalizedFormatting(text, $0) }
        if formatting != nil, normalized == nil {
            throw ResumeError("invalid-formatting", "Bullet formatting is invalid. Please select the text again.")
        }
        let existing = ResumeRules.normalizedFormatting(node.text("text"), node["formatting"])
        guard node.text("text") != text || existing != normalized else { return }
        let apply: (inout JSONValue) -> Void = { resume in
            ResumeTree.update(&resume, id) { node in
                node["text"] = .string(text)
                node["formatting"] = normalized
            }
            let part = Self.unreadPart(resume, of: id)
            Self.clearUnread(&resume, part)
        }
        if textEdit {
            beginTextEdit()
            apply(&resume)
            try replaceCurrent(Self.touched(resume), typing: true)
        } else {
            try mutate(versionLabel: "Edited bullet", apply)
        }
    }

    /// Typing in a bullet: its formatting follows the text, as the web's rich editor keeps it
    /// (`ResumeRules.shiftedFormatting`).
    func typeBullet(_ id: String, _ text: String) throws {
        guard let node = current.flatMap({ ResumeTree.node($0, id) }) else { throw ResumeError("not-found", "Bullet not found.") }
        let formatting = ResumeRules.normalizedFormatting(node.text("text"), node["formatting"])
            .flatMap { ResumeRules.shiftedFormatting($0, from: node.text("text"), to: text) }
        try setBulletContent(id, text: text, formatting: formatting, textEdit: true)
    }

    /// The resume's title (`setResumeField("title")`), as part of the current text edit.
    func setTitle(_ value: String) throws {
        guard let engine, var resume = current else { throw Self.notReady }
        guard ResumeRules.isText(.string(value), required: true, maximum: engine.limits.maxFieldChars) else {
            throw ResumeError("limit-exceeded", "Title is invalid or too long.")
        }
        guard resume.text("title") != value else { return }
        beginTextEdit()
        resume["title"] = .string(value)
        try replaceCurrent(Self.touched(resume), typing: true)
    }

    /// Review's safe consistency fixes (`applyConsistencyFindings`): each finding's field takes its
    /// suggested value, as one change, only while every field still holds what was checked.
    func applyConsistency(_ findings: [JSONValue]) throws {
        let safe = findings.filter { $0["safeToAutoFix"]?.flagValue == true && $0["fix"]?.fields != nil }
        guard !safe.isEmpty, let resume = current else { return }
        let stale = safe.contains { finding in
            ResumeTree.node(resume, finding.text("nodeId"))?[finding.text("field")] != finding["fix"]?["expectedValue"]
        }
        guard !stale else {
            throw ResumeError("stale", "A field changed after this check. Recalculate consistency before applying fixes.")
        }
        try mutate(versionLabel: safe.count == 1 ? "Fixed consistency" : "Fixed safe consistency findings") { resume in
            for finding in safe {
                _ = ResumeTree.update(&resume, finding.text("nodeId")) { $0[finding.text("field")] = finding["fix"]?["value"] }
            }
        }
    }

    /// The job a resume targets (`setTarget`): role, company and job text as a text edit, the field
    /// it is judged as (`field`) as its own change.
    func setTarget(_ field: String, _ value: String) throws {
        guard let engine, var resume = current else { throw Self.notReady }
        if field == "field" {
            guard ResumeRules.resumeFields.contains(where: { $0.id == value }) else {
                throw ResumeError("unknown-field", "Unknown resume field.")
            }
            guard (resume["target"]?["field"]?.textValue ?? "finance") != value else { return }
            try mutate(versionLabel: "Changed resume field") { $0["target"]?["field"] = .string(value) }
            return
        }
        guard ["role", "company", "jobText"].contains(field) else { throw ResumeError("unknown-field", "Unknown target field.") }
        let maximum = field == "jobText" ? engine.limits.maxJobTextChars : engine.limits.maxFieldChars
        guard ResumeRules.isText(.string(value), maximum: maximum) else {
            throw ResumeError("limit-exceeded", "Target text is invalid or too long.")
        }
        guard resume["target"]?[field]?.textValue != value else { return }
        beginTextEdit()
        resume["target"]?[field] = .string(value)
        try replaceCurrent(Self.touched(resume), typing: true)
    }

    /// Add section (`addSection`): an experience, education or skills section at the end; a
    /// paragraph section is a skills section with one empty row.
    @discardableResult
    func addSection(type: String, title: String, paragraph: Bool = false) throws -> String {
        let sectionType = ["experience", "education", "skills"].contains(type) ? type : "experience"
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let id = Self.uid("sec")
        let entries: [JSONValue] = paragraph && sectionType == "skills"
            ? [.object(["id": .string(Self.uid("paragraph")), "type": .string("labeled"), "label": .string(""), "value": .string(""), "hidden": .bool(false)])]
            : []
        try mutate(versionLabel: "Added section") { resume in
            let section: JSONValue = .object([
                "id": .string(id), "type": .string(sectionType), "title": .string(trimmed.isEmpty ? "New Section" : trimmed),
                "hidden": .bool(false), "entries": .array(entries),
            ])
            resume["sections"] = .array((resume["sections"]?.items ?? []) + [section])
        }
        return id
    }

    /// Add an entry to a section (`addEntry`): the section's kind of item, or `type`. A new
    /// experience reuses an empty one already there instead of adding another. Returns its id.
    @discardableResult
    func addEntry(to sectionID: String, type entryType: String = "") throws -> String {
        guard let resume = current, let section = ResumeTree.node(resume, sectionID), let entries = section["entries"]?.items else {
            throw ResumeError("not-found", "Section not found.")
        }
        let type = !entryType.isEmpty ? entryType
            : section.nodeType == "education" ? "education" : section.nodeType == "skills" ? "labeled" : "experience"
        if type == "experience", let empty = entries.first(where: { entry in
            entry.nodeType == "experience" && !entry.isHidden
                && ["organization", "location", "date", "role"].allSatisfy { entry.text($0).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                && (entry["bullets"]?.items ?? []).allSatisfy { $0.nodeType == "bullet" && $0.text("text").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }) {
            return empty.nodeID
        }
        let entry: JSONValue
        switch type {
        case "education":
            entry = Self.object(["id": Self.uid("edu"), "type": type, "organization": "", "location": "", "date": "", "degree": "", "gpa": ""],
                                hidden: false, lists: ["details"])
        case "labeled":
            entry = Self.object(["id": Self.uid("skill"), "type": type, "label": "", "value": ""], hidden: false)
        case "transaction":
            entry = Self.object(["id": Self.uid("tx"), "type": type, "title": "Selected Transaction Experience"], hidden: false, lists: ["bullets"])
        default:
            entry = Self.object(["id": Self.uid("exp"), "type": "experience", "organization": "", "location": "", "date": "", "role": ""],
                                hidden: false, lists: ["bullets"])
        }
        try mutate(versionLabel: "Added entry") { resume in
            ResumeTree.update(&resume, sectionID) { $0["entries"] = .array(($0["entries"]?.items ?? []) + [entry]) }
        }
        return entry.nodeID
    }

    /// Add detail to an education entry (`addDetail`), labelled "New detail".
    @discardableResult
    func addDetail(to educationID: String) throws -> String {
        guard let resume = current, ResumeTree.node(resume, educationID)?["details"]?.items != nil else {
            throw ResumeError("not-found", "Education entry not found.")
        }
        let detail = Self.object(["id": Self.uid("detail"), "type": "detail", "label": "New detail", "value": ""], hidden: false)
        try mutate(versionLabel: "Added education detail") { resume in
            ResumeTree.update(&resume, educationID) { $0["details"] = .array(($0["details"]?.items ?? []) + [detail]) }
        }
        return detail.nodeID
    }

    /// Add bullet (`addBullet`): level 0, or a sub-bullet after a transaction group's first.
    @discardableResult
    func addBullet(to entryID: String) throws -> String {
        guard let resume = current, let entry = ResumeTree.node(resume, entryID), let bullets = entry["bullets"]?.items else {
            throw ResumeError("not-found", "Bullet parent not found.")
        }
        let level = entry.nodeType == "transaction" && !bullets.isEmpty ? 1 : 0
        var bullet = Self.object(["id": Self.uid("bullet"), "type": "bullet", "text": ""], hidden: false)
        bullet["level"] = .number(Double(level))
        try mutate(versionLabel: "Added bullet") { resume in
            ResumeTree.update(&resume, entryID) { $0["bullets"] = .array(($0["bullets"]?.items ?? []) + [bullet]) }
        }
        return bullet.nodeID
    }

    /// Duplicate bullet (`duplicateBullet`): a copy right after it.
    @discardableResult
    func duplicateBullet(_ id: String) throws -> String {
        guard let resume = current, let place = ResumeTree.place(resume, id), let bullet = ResumeTree.node(resume, id),
              bullet.nodeType == "bullet"
        else { throw ResumeError("not-found", "Choose a bullet to duplicate.") }
        var copy = bullet
        copy["id"] = .string(Self.uid("bullet"))
        try mutate(versionLabel: "Duplicated bullet") { resume in
            ResumeTree.updateList(&resume, place) { $0.insert(copy, at: place.index + 1) }
        }
        return copy.nodeID
    }

    /// Add transaction experience to an experience (`addTransactionGroup`), after `afterID` or at
    /// the end. Returns the group's id.
    @discardableResult
    func addTransactionGroup(to experienceID: String, after afterID: String = "") throws -> String {
        guard let resume = current, let entry = ResumeTree.node(resume, experienceID), entry.nodeType == "experience",
              let bullets = entry["bullets"]?.items
        else { throw ResumeError("not-found", "Choose an experience for this group.") }
        let index = afterID.isEmpty ? bullets.count - 1 : bullets.firstIndex(where: { $0.nodeID == afterID }) ?? -2
        guard index >= -1 else { throw ResumeError("not-found", "The bullet no longer exists in this experience.") }
        let group = Self.object(["id": Self.uid("tx"), "type": "transaction", "title": "Selected Transaction Experience"],
                                hidden: false, lists: ["bullets"])
        try mutate(versionLabel: "Added transaction group") { resume in
            ResumeTree.update(&resume, experienceID) { entry in
                var list = entry["bullets"]?.items ?? []
                list.insert(group, at: index + 1)
                entry["bullets"] = .array(list)
            }
        }
        return group.nodeID
    }

    /// Move into transaction experience (`groupBullet`): the bullet becomes a new group's first.
    @discardableResult
    func groupBullet(_ id: String) throws -> String {
        guard let resume = current, let place = ResumeTree.place(resume, id), let bullet = ResumeTree.node(resume, id),
              bullet.nodeType == "bullet", let parentID = place.parentID,
              ResumeTree.node(resume, parentID)?.nodeType == "experience", place.key == "bullets"
        else { throw ResumeError("not-found", "Choose a bullet directly inside an experience.") }
        var group = Self.object(["id": Self.uid("tx"), "type": "transaction", "title": "Selected Transaction Experience"], hidden: false)
        group["bullets"] = .array([bullet])
        try mutate(versionLabel: "Grouped bullet") { resume in
            ResumeTree.updateList(&resume, place) { $0[place.index] = group }
        }
        return group.nodeID
    }

    /// Delete an item (`removeNode`): a section, entry, detail, row, group or bullet.
    func remove(_ id: String) throws {
        guard let resume = current, let place = ResumeTree.place(resume, id) else {
            throw ResumeError("not-found", "Resume item not found.")
        }
        try mutate(versionLabel: "Removed item") { resume in
            ResumeTree.updateList(&resume, place) { $0.remove(at: place.index) }
        }
    }

    /// Hide from resume / Show in resume (`toggleHidden`). Showing a contact section whose every
    /// entry is hidden shows its first entry again.
    func toggleHidden(_ id: String) throws {
        guard let resume = current, ResumeTree.node(resume, id) != nil else {
            throw ResumeError("not-found", "Resume item not found.")
        }
        try mutate(versionLabel: "Changed visibility") { resume in
            ResumeTree.update(&resume, id) { node in
                let hidden = !ResumeTree.editorHidden(node)
                node["hidden"] = .bool(hidden)
                if !hidden, node.nodeType == "personal", var entries = node["entries"]?.items, !entries.isEmpty,
                   entries.allSatisfy(\.isHidden) {
                    entries[0]["hidden"] = .bool(false)
                    node["entries"] = .array(entries)
                }
            }
        }
    }

    /// Reorder within its list (`moveNode`): to `index` in the same list. False when it doesn't
    /// move; the contact section stays first.
    @discardableResult
    func move(_ id: String, to index: Int) throws -> Bool {
        guard let resume = current, let place = ResumeTree.place(resume, id) else {
            throw ResumeError("not-found", "Resume item not found.")
        }
        let count = Self.list(resume, place).count
        guard index >= 0, index < count, index != place.index else { return false }
        if ResumeRules.contactPinned(resume, place, to: index) {
            throw ResumeError("contact-pinned", "Contact information stays at the top of the resume.")
        }
        try mutate(versionLabel: "Reordered content") { resume in
            ResumeTree.updateList(&resume, place) { list in
                let item = list.remove(at: place.index)
                list.insert(item, at: index)
            }
        }
        return true
    }

    /// Move to another section or job (`transferNode`): into `parentID`'s matching list, after
    /// `targetID` or at the end. An item of another kind is converted as the web converts it (a
    /// bullet becomes a row's value; a row or detail becomes a bullet of "label: value").
    func transfer(_ id: String, into parentID: String, after targetID: String = "", toJob: Bool = false) throws {
        guard let engine, let resume = current, let place = ResumeTree.place(resume, id), let node = ResumeTree.node(resume, id) else {
            throw ResumeError("not-found", "Resume item not found.")
        }
        guard let destination = ResumeRules.moveDestination(resume, id, into: parentID, toJob: toJob),
              let parent = ResumeTree.node(resume, parentID), let target = parent[destination.key]?.items
        else {
            throw ResumeError("incompatible", ["bullet", "transaction"].contains(node.nodeType)
                ? "Bullets and transaction groups stay with their item. Move the whole item instead."
                : "Choose a compatible section or activity for this item.")
        }
        let targetIndex: Int? = targetID.isEmpty ? target.count : target.firstIndex(where: { $0.nodeID == targetID })
        guard let targetIndex else { throw ResumeError("not-found", "The destination item no longer exists.") }
        if place.parentID == parentID, place.key == destination.key {
            let last = target.count - 1
            let to = targetID.isEmpty ? last : targetIndex + (place.index < targetIndex ? 0 : 1)
            try move(id, to: min(max(to, 0), last))
            return
        }
        var moved = node
        if node.nodeType != destination.type {
            let text = node.nodeType == "bullet" ? node.text("text")
                : [node.text("label"), node.text("value")].filter { !$0.isEmpty }.joined(separator: ": ")
            if destination.type == "bullet", !ResumeRules.isText(.string(text), maximum: engine.limits.maxFieldChars) {
                throw ResumeError("limit-exceeded", "This item is too long to move into one field. Shorten it first.")
            }
            moved = destination.type == "bullet"
                ? .object(["id": .string(node.nodeID), "type": .string("bullet"), "text": .string(text), "level": .number(0), "hidden": .bool(node.isHidden)])
                : .object([
                    "id": .string(node.nodeID), "type": .string(destination.type),
                    "label": .string(node.nodeType == "bullet" ? "" : node.text("label")),
                    "value": .string(node.nodeType == "bullet" ? node.text("text") : node.text("value")),
                    "hidden": .bool(node.isHidden),
                ])
        }
        if moved.nodeType == "bullet", parent.nodeType != "transaction" { moved["level"] = .number(0) }
        let insertAt = targetIndex + (!targetID.isEmpty ? 1 : 0)
        try mutate(versionLabel: "Moved content") { resume in
            ResumeTree.updateList(&resume, place) { $0.remove(at: place.index) }
            ResumeTree.update(&resume, parentID) { parent in
                var list = parent[destination.key]?.items ?? []
                list.insert(moved, at: min(insertAt, list.count))
                parent[destination.key] = .array(list)
            }
        }
    }

    /// Mark an unread part as fixed (`dismissUnread`).
    func dismissUnread(_ part: String) throws {
        try mutate { Self.clearUnread(&$0, part) }
    }

    /// Mark an import's flag reviewed (`clearReviewFlag`); the last one clears `needsReview`.
    func clearReviewFlag(_ id: String) throws {
        try mutate(versionLabel: "") { resume in
            let flags = (resume["reviewFlags"]?.items ?? []).filter { $0.nodeID != id }
            resume["reviewFlags"] = .array(flags)
            if flags.isEmpty, resume["source"]?.fields != nil { resume["source"]?["needsReview"] = .bool(false) }
        }
    }

    // MARK: Design

    /// Template or accent (`setPresentation`); a new accent drops a custom accent color.
    func setPresentation(_ field: String, _ value: String) throws {
        let allowed = field == "preset" ? ResumeRules.presets : field == "accent" ? ResumeRules.accents : []
        guard allowed.contains(value) else { throw ResumeError("invalid-design", "Unknown presentation setting.") }
        guard current?["presentation"]?[field]?.textValue != value else { return }
        try mutate(versionLabel: "Changed resume design") { resume in
            resume["presentation"]?[field] = .string(value)
            if field == "accent" { resume["presentation"]?["format"]?["accentColor"] = nil }
        }
    }

    /// One Design setting (`setFormatting`); choosing a role style clears the separate role marks.
    func setFormatting(_ field: String, _ value: JSONValue) throws {
        guard let engine, ResumeRules.validDesignValue(field, value, fields: engine.designFields) else {
            throw ResumeError("invalid-design", "Invalid design setting.")
        }
        guard current?["presentation"]?["format"]?[field] != value else { return }
        try mutate(versionLabel: "Changed resume formatting") { resume in
            var format = resume["presentation"]?["format"] ?? .object([:])
            format[field] = value
            if field == "roleStyle" { for key in ["roleBold", "roleItalic", "roleUnderline", "roleStrike"] { format[key] = nil } }
            resume["presentation"]?["format"] = format
        }
    }

    /// Choose a template (`applyTemplate`): its preset, with the custom formatting cleared.
    func applyTemplate(_ preset: String) throws {
        guard ResumeRules.presets.contains(preset) else { throw ResumeError("invalid-design", "Unknown resume template.") }
        guard current?["presentation"]?.text("preset") != preset || current?["presentation"]?["format"] != nil else { return }
        try mutate(versionLabel: "Changed resume template") { resume in
            resume["presentation"]?["preset"] = .string(preset)
            resume["presentation"]?["format"] = nil
        }
    }

    /// The role style's Normal (the web's `data-role-normal`): no role marks.
    func clearRoleStyle() throws {
        try mutate(versionLabel: "Reset role font style") { resume in
            var format = resume["presentation"]?["format"] ?? .object([:])
            format["roleStyle"] = .string("normal")
            for key in ["roleBold", "roleItalic", "roleUnderline", "roleStrike"] { format[key] = .number(0) }
            resume["presentation"]?["format"] = format
        }
    }

    /// Reset formatting (`resetFormatting`): no custom format, the ink accent, and bullets keep only
    /// their links (left aligned).
    func resetFormatting() throws {
        try mutate(versionLabel: "Reset resume formatting") { resume in
            resume["presentation"]?["format"] = nil
            resume["presentation"]?["accent"] = .string("ink")
            for (node, _) in ResumeTree.all(resume) where node["formatting"] != nil {
                ResumeTree.update(&resume, node.nodeID) { node in
                    let runs = (node["formatting"]?["runs"]?.items ?? []).compactMap { run -> JSONValue? in
                        guard let href = run["href"], let start = run["start"], let end = run["end"] else { return nil }
                        return .object(["start": start, "end": end, "href": href])
                    }
                    node["formatting"] = runs.isEmpty ? nil
                        : .object(["text": .string(node.text("text")), "runs": .array(runs), "align": .string("left")])
                }
            }
        }
    }

    // MARK: Versions

    /// Save named version (`saveVersion`): a snapshot of the open resume, newest first, at most
    /// `maxRevisions` kept.
    func saveVersion(_ label: String = "Manual version") throws {
        var next = data
        Self.addVersion(&next, label, limit: engine?.limits.maxRevisions ?? 20)
        try commit(next)
    }

    /// Restore (`restoreVersion`): the open resume becomes the version, after a "Before restore"
    /// version of it is saved. Undo brings back what was there.
    func restoreVersion(_ versionID: String) throws {
        try requireStructured()
        guard let current, let version = versions.first(where: { $0.nodeID == versionID }), var restored = version["resume"] else {
            throw ResumeError("not-found", "Version not found.")
        }
        endTextEdit()
        var next = data
        Self.addVersion(&next, "Before restore", limit: engine?.limits.maxRevisions ?? 20)
        restored["id"] = .string(current.nodeID)
        restored["updatedAt"] = .string(Self.now())
        restored["revision"] = .number(Double((current["revision"]?.integerValue ?? 0) + 1))
        Self.replace(&next, current.nodeID, with: restored)
        try commit(next)
        pushUndo(current)
    }

    private static func addVersion(_ library: inout JSONValue, _ label: String, limit: Int) {
        let id = library.text("activeResumeId")
        guard let resume = library["resumes"]?.items?.first(where: { $0.nodeID == id }) else { return }
        let version: JSONValue = .object([
            "id": .string(uid("version")), "createdAt": .string(now()), "label": .string(label), "resume": resume,
        ])
        let list = [version] + (library["revisions"]?[id]?.items ?? [])
        library["revisions"]?[id] = .array(Array(list.prefix(limit)))
    }

    // MARK: Undo

    /// Starts a text edit: the resume as it was before the first keystroke is the undo step.
    func beginTextEdit() {
        if textCheckpoint == nil { textCheckpoint = current }
    }

    /// Ends the text edit: when it changed something, its starting point becomes an undo step.
    func endTextEdit() {
        guard let before = textCheckpoint else { return }
        textCheckpoint = nil
        guard let current, Self.comparable(before) != Self.comparable(current) else { return }
        undoStack.append(before)
        if undoStack.count > Self.undoLimit { undoStack.removeFirst() }
        redoStack = []
    }

    func undo() throws {
        try requireStructured()
        endTextEdit()
        guard let previous = undoStack.last, let current else { return }
        var next = data
        Self.replace(&next, current.nodeID, with: previous)
        try commit(next)
        undoStack.removeLast()
        redoStack.append(current)
    }

    func redo() throws {
        try requireStructured()
        endTextEdit()
        guard let following = redoStack.last, let current else { return }
        var next = data
        Self.replace(&next, current.nodeID, with: following)
        try commit(next)
        redoStack.removeLast()
        undoStack.append(current)
    }

    // MARK: Backup

    /// Back up library: the whole library as the web's backup file.
    func backup() throws -> Data {
        guard let engine else { throw Self.notReady }
        let checked = try ResumeRules.migrated(data, limits: engine.limits, designFields: engine.designFields)
        guard let encoded = checked.encoded() else { throw ResumeError("invalid-library", "Backup library is invalid.") }
        return encoded
    }

    /// Restore backup (`restoreBackup`): a backup from the web or the app replaces the library,
    /// after the same checks. Nothing changes when it fails.
    func restore(_ file: Data) throws {
        guard let engine else { throw Self.notReady }
        guard file.count <= engine.limits.maxBackupBytes else {
            throw ResumeError("limit-exceeded", "Backup exceeds the size limit.")
        }
        guard let value = JSONValue.decoded(file) else { throw ResumeError("invalid-library", "Backup library is invalid.") }
        let next = try ResumeRules.migrated(value, limits: engine.limits, designFields: engine.designFields)
        // The library it replaces stays beside it, unchanged.
        if let libraryURL, FileManager.default.fileExists(atPath: libraryURL.path(percentEncoded: false)) {
            libraryWriter?.flush()
            _ = StoreFiles.setAside(libraryURL, keepingOriginal: true)
        }
        try commit(next)
        clearHistory()
        phase = .ready
    }

    // MARK: Committing

    static let notReady = ResumeError("not-ready", "The resume library is still opening.")

    /// `mutate`: one change to the open resume as its own undo step, checked, touched and, with a
    /// label, saved as a version (the web keeps one per change).
    func mutate(versionLabel: String = "", _ change: (inout JSONValue) throws -> Void) throws {
        try requireStructured()
        endTextEdit()
        guard let before = current else { throw Self.notReady }
        var resume = before
        try change(&resume)
        try replaceCurrent(Self.touched(resume), typing: false, versionLabel: versionLabel)
        pushUndo(before)
    }

    /// The open resume becomes `resume` (saved as a version too, with a label), when it passes the
    /// rules; otherwise nothing changes.
    private func replaceCurrent(_ resume: JSONValue, typing: Bool, versionLabel: String = "") throws {
        guard let engine else { throw Self.notReady }
        guard ResumeRules.isSafe(resume), ResumeRules.validResume(resume, limits: engine.limits, designFields: engine.designFields) else {
            throw ResumeError("invalid-library", typing ? "Field is invalid or too long; your draft was not saved."
                : "This edit exceeds the resume limits. Shorten the text and try again.")
        }
        var next = data
        Self.replace(&next, activeID, with: resume)
        if !versionLabel.isEmpty { Self.addVersion(&next, versionLabel, limit: engine.limits.maxRevisions) }
        try commit(next)
    }

    private func pushUndo(_ snapshot: JSONValue) {
        undoStack.append(snapshot)
        if undoStack.count > Self.undoLimit { undoStack.removeFirst() }
        redoStack = []
    }

    private func clearHistory() {
        undoStack = []
        redoStack = []
        textCheckpoint = nil
    }

    /// `next` replaces the library with the next library revision and goes to the writer
    /// (state.mjs `write`). A library over the backup size limit is refused before anything
    /// changes, as the web refuses to write it, so no change is ever kept only in memory.
    private func commit(_ next: JSONValue) throws {
        var next = next
        next["libraryRevision"] = .number(Double((next["libraryRevision"]?.integerValue ?? 0) + 1))
        let limit = engine?.limits.maxBackupBytes ?? ResumeLimits().maxBackupBytes
        guard let encoded = next.encoded(), encoded.count <= limit else {
            throw ResumeError("limit-exceeded", "The library exceeds the backup size limit.")
        }
        data = next
        generation += 1
        if let libraryWriter {
            libraryWriter.save(next)
            track(libraryWriter)
        }
    }

    /// Follows saves to the file: `saving` until every save so far has drained, then the writer's
    /// `stopped` copied into `saveFailed` (it isn't observable). One wait at a time, off the main
    /// actor, however fast the student types.
    private func track(_ writer: StoreWriter<JSONValue>) {
        saves += 1
        saving = true
        guard !tracking else { return }
        tracking = true
        drain(writer)
    }

    private func drain(_ writer: StoreWriter<JSONValue>) {
        let target = saves
        DispatchQueue.global(qos: .utility).async {
            writer.flush()
            let stopped = writer.stopped
            Task { @MainActor in
                self.saveFailed = stopped
                if self.saves == target {
                    self.saving = false
                    self.tracking = false
                } else {
                    self.drain(writer)
                }
            }
        }
    }

    private func requireStructured() throws {
        if current?["documentRef"] != nil {
            throw ResumeError("document-editor-required",
                              "Use Docs or the mapped AI editor for this complete document. Legacy editing cannot preserve its contents.")
        }
    }

    // MARK: Helpers

    private static func replace(_ library: inout JSONValue, _ id: String, with resume: JSONValue) {
        guard var list = library["resumes"]?.items, let index = list.firstIndex(where: { $0.nodeID == id }) else { return }
        list[index] = resume
        library["resumes"] = .array(list)
    }

    /// `touch`: the next revision, edited now, and unread notes for deleted sections dropped.
    private static func touched(_ resume: JSONValue) -> JSONValue {
        var resume = resume
        clearUnread(&resume, nil)
        resume["revision"] = .number(Double((resume["revision"]?.integerValue ?? 0) + 1))
        resume["updatedAt"] = .string(now())
        return resume
    }

    /// `clearUnread`: drops `part`'s note (none for nil) and notes for parts no longer there.
    private static func clearUnread(_ resume: inout JSONValue, _ part: String?) {
        guard let unread = resume["source"]?["unread"]?.items else { return }
        let parts = Set(["contact"] + (resume["sections"]?.items ?? []).map(\.nodeID))
        let kept = unread.filter { parts.contains($0.text("part")) && $0.text("part") != part }
        resume["source"]?["unread"] = kept.isEmpty ? nil : .array(kept)
    }

    /// The unread part a node belongs to: "contact" inside the personal section, else its section's
    /// id; renaming a section itself isn't fixing it.
    private static func unreadPart(_ resume: JSONValue, of nodeID: String) -> String? {
        let section = (resume["sections"]?.items ?? []).first { section in
            section.nodeID != nodeID && ResumeTree.node(.object(["sections": .array([section])]), nodeID) != nil
        }
        guard let section else { return nil }
        return section.nodeType == "personal" ? "contact" : section.nodeID
    }

    /// state.mjs `comparable`: the resume without its revision clock.
    private static func comparable(_ resume: JSONValue) -> String {
        var value = resume
        value["updatedAt"] = nil
        value["revision"] = nil
        return value.canonical
    }

    private static func list(_ resume: JSONValue, _ place: ResumeTree.Place) -> [JSONValue] {
        guard let parentID = place.parentID else { return resume["sections"]?.items ?? [] }
        return ResumeTree.node(resume, parentID)?[place.key]?.items ?? []
    }

    private static func normalized(_ resume: JSONValue, _ engine: Engine) -> JSONValue {
        ResumeRules.repairedTransactionOwner(ResumeRules.normalizedPresentation(resume, fields: engine.designFields))
    }

    /// An item of text fields, its `hidden` flag and empty child lists.
    private static func object(_ texts: [String: String], hidden: Bool, lists: [String] = []) -> JSONValue {
        var fields = texts.mapValues { JSONValue.string($0) }
        fields["hidden"] = .bool(hidden)
        for key in lists { fields[key] = .array([]) }
        return .object(fields)
    }

    /// `uid(prefix)`: "prefix-" and a random UUID.
    static func uid(_ prefix: String) -> String { "\(prefix)-\(UUID().uuidString.lowercased())" }

    /// `new Date().toISOString()`.
    static func now() -> String {
        Date.now.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }
}
