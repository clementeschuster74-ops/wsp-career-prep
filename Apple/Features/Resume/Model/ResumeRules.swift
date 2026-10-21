import Foundation

// resume-builder/app/state.mjs, presentation.mjs and inline-format.mjs: the checks every resume and
// library passes before it is kept, so what the native app saves is what the web and the gateway
// accept (`validCandidateShape` with `allowMetadata`, `migrateLibrary`, `validFormatting`,
// `normalizeBulletFormatting`), and the rules for where an item may move (`moveDestination`).

/// The gateway's limits (`LIMITS` in runtime/resume/resume_core.py, sent in `/api/bootstrap`).
struct ResumeLimits: Equatable, Sendable {
    var maxResumes = 50
    var maxBackupBytes = 5_000_000
    var maxFieldChars = 10_000
    var maxJobTextChars = 30_000
    var maxResumeNodes = 250
    var maxTargetCharacters = 500
    var maxImportSourceBytes = 5 * 1024 * 1024
    var maxRevisions = 20
    var maxNotesPerResume = 200
    var maxNoteChars = 2000

    /// `configureStateLimits`: every limit a positive safe integer, or nil.
    init?(_ value: JSONValue?) {
        guard let value else { return nil }
        func read(_ key: String) -> Int? {
            guard let number = value[key]?.integerValue, number > 0 else { return nil }
            return number
        }
        guard let maxResumes = read("maxResumes"), let maxBackupBytes = read("maxBackupBytes"),
              let maxFieldChars = read("maxFieldChars"), let maxJobTextChars = read("maxJobTextChars"),
              let maxResumeNodes = read("maxResumeNodes"), let maxTargetCharacters = read("maxTargetCharacters"),
              let maxImportSourceBytes = read("maxImportSourceBytes"), let maxRevisions = read("maxRevisions"),
              let maxNotesPerResume = read("maxNotesPerResume"), let maxNoteChars = read("maxNoteChars")
        else { return nil }
        self.maxResumes = maxResumes
        self.maxBackupBytes = maxBackupBytes
        self.maxFieldChars = maxFieldChars
        self.maxJobTextChars = maxJobTextChars
        self.maxResumeNodes = maxResumeNodes
        self.maxTargetCharacters = maxTargetCharacters
        self.maxImportSourceBytes = maxImportSourceBytes
        self.maxRevisions = maxRevisions
        self.maxNotesPerResume = maxNotesPerResume
        self.maxNoteChars = maxNoteChars
    }

    init() {}
}

/// A rule broken: the web's `stateError(code, message)`, its message shown as it is.
struct ResumeError: Error, Equatable, LocalizedError {
    let code: String
    let message: String

    init(_ code: String, _ message: String) {
        self.code = code
        self.message = message
    }

    var errorDescription: String? { message }
}

enum ResumeRules {
    static let presets: Set<String> = ["classic", "wsp", "compact", "modern", "workday"]
    static let accents: Set<String> = ["ink", "primary-blue", "program-blue", "corporate-slate", "orange"]
    /// `RESUME_FIELDS`: what the AI quality review judges against, in the web's order.
    static let resumeFields: [(id: String, label: String)] = [
        ("finance", "Finance"), ("marketing", "Marketing"), ("design", "Design"), ("software", "Software engineering"),
    ]
    static let sectionTypes: Set<String> = ["personal", "education", "experience", "skills"]

    // MARK: Text (state.mjs isText)

    /// Text of at most `maximum` code points with no control characters but tab, newline and the
    /// other `\u0009-\u000d` spacing; `required` also needs something besides spaces.
    static func isText(_ value: JSONValue?, required: Bool = false, maximum: Int) -> Bool {
        guard let text = value?.textValue else { return false }
        guard text.unicodeScalars.count <= maximum else { return false }
        if required, text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        return !text.unicodeScalars.contains { $0.value <= 0x08 || (0x0E...0x1F).contains($0.value) }
    }

    /// `text` cut to `maximum` Unicode scalars (the count `isText` checks), at a whole character,
    /// as a field's `maxlength` stops typing.
    static func clamped(_ text: String, maximum: Int) -> String {
        guard text.unicodeScalars.count > maximum else { return text }
        var kept = "", count = 0
        for character in text {
            count += character.unicodeScalars.count
            guard count <= maximum else { break }
            kept.append(character)
        }
        return kept
    }

    /// The web's `safeJson`: finite numbers and no prototype keys anywhere.
    static func isSafe(_ value: JSONValue) -> Bool {
        switch value {
        case .number(let number): return number.isFinite
        case .array(let items): return items.allSatisfy(isSafe)
        case .object(let fields):
            return fields.allSatisfy { !["__proto__", "prototype", "constructor"].contains($0.key) && isSafe($0.value) }
        default: return true
        }
    }

    // MARK: Design values (presentation.mjs)

    /// `validDesignValue(key, value)` against design.json's rules.
    static func validDesignValue(_ key: String, _ value: JSONValue, fields: JSONValue) -> Bool {
        guard let rule = fields[key], rule.fields != nil else { return false }
        if rule["color"]?.flagValue == true {
            guard let text = value.textValue else { return false }
            return text.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil
        }
        if let options = rule["options"]?.fields {
            guard let text = value.textValue else { return false }
            return options[text] != nil
        }
        guard case .number(let number) = value, number.isFinite,
              case .number(let min) = rule["min"], case .number(let max) = rule["max"],
              number >= min, number <= max
        else { return false }
        return rule["binary"]?.flagValue != true || number.rounded() == number
    }

    /// `validFormatting`: an object whose every field is a valid design value.
    static func validFormatting(_ value: JSONValue?, fields: JSONValue) -> Bool {
        guard let format = value?.fields else { return false }
        return format.allSatisfy { validDesignValue($0.key, $0.value, fields: fields) }
    }

    /// `normalizePresentation`: a known preset and accent (an old `template` key counts as the
    /// preset), and the format kept only when it is valid and not empty.
    static func normalizedPresentation(_ resume: JSONValue, fields: JSONValue) -> JSONValue {
        let presentation = resume["presentation"] ?? .object([:])
        var next = presentation.fields.map(JSONValue.object) ?? .object([:])
        let preset = presentation.text("preset"), legacy = presentation.text("template")
        next["preset"] = .string(presets.contains(preset) ? preset : presets.contains(legacy) ? legacy : "classic")
        let accent = presentation.text("accent")
        next["accent"] = .string(accents.contains(accent) ? accent : "ink")
        if !(validFormatting(presentation["format"], fields: fields) && !(presentation["format"]?.fields?.isEmpty ?? true)) {
            next["format"] = nil
        }
        var resume = resume
        resume["presentation"] = next
        return resume
    }

    // MARK: Bullet formatting (inline-format.mjs)

    static let marks = ["bold", "italic", "underline", "strike"]
    static let alignments: Set<String> = ["left", "center", "right", "justify"]

    /// `safeInlineHref`: an http(s) address with a host, or a mailto address.
    static func safeHref(_ value: JSONValue?) -> Bool {
        guard let text = value?.textValue, text.count <= 2048,
              !text.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || $0.value < 0x20 || $0.value == 0x7F })
        else { return false }
        if text.range(of: "^https?://", options: [.regularExpression, .caseInsensitive]) != nil {
            return URL(string: text)?.host().map { !$0.isEmpty } ?? false
        }
        return text.range(of: "^mailto:[^@?]+@[^@?]+(?:\\?[^\\s]*)?$", options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// A bullet's normalized formatting moved onto its edited text, as typing in the web's rich
    /// editor keeps it: the text both versions share at the start and the end keeps its marks;
    /// what replaced a selection takes the marks of the run it starts in; text typed at the end of
    /// a run continues it. Offsets count Unicode scalars, as the web's (`Array.from(text)`).
    /// Where two runs would overlap, the earlier keeps the shared part. Nil when no run is left.
    static func shiftedFormatting(_ formatting: JSONValue, from old: String, to new: String) -> JSONValue? {
        let a = Array(old.unicodeScalars), b = Array(new.unicodeScalars)
        var prefix = 0
        while prefix < a.count, prefix < b.count, a[prefix] == b[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < a.count - prefix, suffix < b.count - prefix, a[a.count - 1 - suffix] == b[b.count - 1 - suffix] { suffix += 1 }
        // The changed part: old [prefix, oldEnd) became new [prefix, newEnd).
        let oldEnd = a.count - suffix, newEnd = b.count - suffix
        let inserting = prefix == oldEnd
        func mapStart(_ index: Int) -> Int {
            if index < prefix { return index }
            if index < oldEnd { return prefix }
            return index - oldEnd + newEnd
        }
        func mapEnd(_ index: Int) -> Int {
            if index < prefix || (index == prefix && !inserting) { return index }
            if index > oldEnd { return index - oldEnd + newEnd }
            return newEnd
        }
        var previousEnd = 0
        let runs: [JSONValue] = (formatting["runs"]?.items ?? []).compactMap { run in
            guard let start = run["start"]?.integerValue, let end = run["end"]?.integerValue else { return nil }
            let from = max(mapStart(start), previousEnd), to = mapEnd(end)
            guard to > from else { return nil }
            previousEnd = to
            var moved = run
            moved["start"] = .number(Double(from))
            moved["end"] = .number(Double(to))
            return moved
        }
        guard !runs.isEmpty else { return nil }
        var shifted = formatting
        shifted["text"] = .string(new)
        shifted["runs"] = .array(runs)
        return normalizedFormatting(new, shifted)
    }

    /// `normalizeBulletFormatting(text, formatting)`: the runs kept in order with only their true
    /// marks, or nil when the formatting doesn't belong to `text` or breaks a rule. Ranges count
    /// Unicode code points.
    static func normalizedFormatting(_ text: String, _ formatting: JSONValue?) -> JSONValue? {
        guard let formatting, let keys = formatting.fields?.keys,
              formatting["text"]?.textValue == text, text.utf16.count <= 10_000,
              keys.allSatisfy({ ["text", "runs", "align"].contains($0) }),
              let runs = formatting["runs"]?.items, runs.count <= 1000
        else { return nil }
        // `formatting.align ?? "left"`: missing or null is left.
        var align = "left"
        if let value = formatting["align"], value != JSONValue.null {
            guard let text = value.textValue else { return nil }
            align = text
        }
        guard alignments.contains(align) else { return nil }
        let length = text.unicodeScalars.count
        var previousEnd = 0
        var kept: [JSONValue] = []
        for run in runs {
            guard let fields = run.fields,
                  fields.keys.allSatisfy({ ["start", "end", "href"].contains($0) || marks.contains($0) }),
                  let start = run["start"]?.integerValue, let end = run["end"]?.integerValue,
                  start >= previousEnd, start >= 0, end > start, end <= length,
                  marks.allSatisfy({ run[$0] == nil || run[$0]?.flagValue != nil }),
                  run["href"] == nil || safeHref(run["href"])
            else { return nil }
            var value: [String: JSONValue] = ["start": .number(Double(start)), "end": .number(Double(end))]
            for mark in marks where run[mark]?.flagValue == true { value[mark] = .bool(true) }
            if let href = run["href"]?.textValue, !href.isEmpty { value["href"] = .string(href) }
            if value.count > 2 { kept.append(.object(value)) }
            previousEnd = end
        }
        return .object(["text": .string(text), "runs": .array(kept), "align": .string(align)])
    }

    // MARK: Resume shape (state.mjs validCandidateShape, allowMetadata)

    /// Whether `resume` is a resume the web would keep: every required field, known kinds of
    /// sections and items, at most `maxResumeNodes` nodes with unique ids, valid presentation and
    /// bullet formatting. Fields beyond the required ones are kept when they are plain JSON.
    static func validResume(_ resume: JSONValue, limits: ResumeLimits, designFields: JSONValue) -> Bool {
        let field = limits.maxFieldChars
        func has(_ value: JSONValue?, _ required: [String]) -> Bool {
            guard let fields = value?.fields, required.allSatisfy({ fields[$0] != nil }) else { return false }
            return fields.values.allSatisfy(isSafe)
        }
        func text(_ value: JSONValue?, required: Bool = false, maximum: Int? = nil) -> Bool {
            isText(value, required: required, maximum: maximum ?? field)
        }
        let top = ["schemaVersion", "id", "title", "kind", "baseResumeId", "createdAt", "updatedAt", "revision",
                   "source", "target", "reviewFlags", "sections", "presentation"]
        guard has(resume, top),
              resume["documentRef"] == nil || validDocumentRef(resume["documentRef"]),
              resume["schemaVersion"]?.integerValue == 1,
              text(resume["id"], required: true), text(resume["title"], required: true),
              text(resume["kind"], required: true),
              resume["baseResumeId"] == JSONValue.null || text(resume["baseResumeId"], required: true),
              text(resume["createdAt"], required: true), text(resume["updatedAt"], required: true),
              let revision = resume["revision"]?.integerValue, revision >= 0
        else { return false }
        let source = resume["source"]
        guard has(source, ["kind", "label", "needsReview"]),
              text(source?["kind"], required: true), text(source?["label"]),
              source?["needsReview"]?.flagValue != nil
        else { return false }
        if let unread = source?["unread"] {
            guard let items = unread.items, items.count <= 20,
                  items.allSatisfy({ has($0, ["part", "reason"]) && text($0["part"], required: true) && isText($0["reason"], required: true, maximum: 200) })
            else { return false }
        }
        if source?["sha256"] != nil || source?["sizeBytes"] != nil {
            guard let hash = source?["sha256"]?.textValue, hash.range(of: "^[0-9a-fA-F]{64}$", options: .regularExpression) != nil,
                  let size = source?["sizeBytes"]?.integerValue, size >= 1, size <= limits.maxImportSourceBytes
            else { return false }
        }
        let target = resume["target"]
        guard has(target, ["role", "company", "jobText"]),
              text(target?["role"]), text(target?["company"]),
              text(target?["jobText"], maximum: limits.maxJobTextChars),
              target?["field"] == nil || resumeFields.contains(where: { $0.id == target?["field"]?.textValue })
        else { return false }
        let presentation = resume["presentation"]
        guard has(presentation, ["preset", "accent"]),
              presentation?["format"] == nil || validFormatting(presentation?["format"], fields: designFields),
              presets.contains(presentation?.text("preset") ?? ""), accents.contains(presentation?.text("accent") ?? ""),
              let flags = resume["reviewFlags"]?.items,
              flags.allSatisfy({ has($0, ["id", "severity", "message"]) && text($0["id"], required: true)
                  && text($0["severity"], required: true) && text($0["message"], required: true) }),
              let sections = resume["sections"]?.items
        else { return false }

        var seen = Set<String>()
        var count = 0
        func register(_ node: JSONValue) -> Bool {
            count += 1
            guard count <= limits.maxResumeNodes, text(node["id"], required: true), seen.insert(node.nodeID).inserted
            else { return false }
            return node["hidden"]?.flagValue != nil
        }
        func texts(_ node: JSONValue, _ keys: [String]) -> Bool { keys.allSatisfy { text(node[$0]) } }
        func bullet(_ node: JSONValue) -> Bool {
            guard has(node, ["id", "type", "text", "level", "hidden"]), node.nodeType == "bullet", register(node),
                  text(node["text"])
            else { return false }
            if node["formatting"] != nil, normalizedFormatting(node.text("text"), node["formatting"]) == nil { return false }
            guard let level = node["level"]?.integerValue, level == 0 || level == 1 else { return false }
            if let mode = node["fitMode"], mode.textValue != "lines", mode.textValue != "characters" { return false }
            if let lines = node["targetLines"], !(lines.integerValue.map { (1...6).contains($0) } ?? false) { return false }
            if let characters = node["targetCharacters"],
               !(characters.integerValue.map { (1...limits.maxTargetCharacters).contains($0) } ?? false) { return false }
            return true
        }
        func transaction(_ node: JSONValue) -> Bool {
            guard has(node, ["id", "type", "title", "hidden", "bullets"]), node.nodeType == "transaction", register(node),
                  text(node["title"]), let bullets = node["bullets"]?.items
            else { return false }
            return bullets.allSatisfy(bullet)
        }
        func entry(_ node: JSONValue, _ sectionType: String) -> Bool {
            guard node.fields != nil else { return false }
            switch sectionType {
            case "personal":
                return has(node, ["id", "type", "name", "address", "phone", "email", "hidden"])
                    && node.nodeType == "personal" && register(node)
                    && texts(node, ["name", "address", "phone", "email"])
                    && ["website", "workPreferences"].allSatisfy { node[$0] == nil || text(node[$0]) }
            case "education":
                guard has(node, ["id", "type", "organization", "location", "date", "degree", "gpa", "hidden", "details"]),
                      node.nodeType == "education", register(node),
                      texts(node, ["organization", "location", "date", "degree", "gpa"]),
                      let details = node["details"]?.items
                else { return false }
                return details.allSatisfy {
                    has($0, ["id", "type", "label", "value", "hidden"]) && $0.nodeType == "detail" && register($0)
                        && texts($0, ["label", "value"])
                }
            case "skills":
                return has(node, ["id", "type", "label", "value", "hidden"]) && node.nodeType == "labeled"
                    && register(node) && texts(node, ["label", "value"])
            default:
                if node.nodeType == "transaction" { return transaction(node) }
                guard has(node, ["id", "type", "organization", "location", "date", "role", "hidden", "bullets"]),
                      node.nodeType == "experience", register(node),
                      texts(node, ["organization", "location", "date", "role"]),
                      let bullets = node["bullets"]?.items
                else { return false }
                return bullets.allSatisfy { $0.nodeType == "transaction" ? transaction($0) : bullet($0) }
            }
        }
        return sections.allSatisfy { section in
            guard has(section, ["id", "type", "title", "hidden", "entries"]), sectionTypes.contains(section.nodeType),
                  register(section), text(section["title"]), let entries = section["entries"]?.items
            else { return false }
            return entries.allSatisfy { entry($0, section.nodeType) }
        }
    }

    /// `validDocumentRef`: a saved Docs document's reference.
    static func validDocumentRef(_ value: JSONValue?) -> Bool {
        guard let fields = value?.fields, value?["schemaVersion"]?.integerValue == 1,
              let id = value?["documentId"]?.textValue, !id.isEmpty, id.utf16.count <= 512,
              let revision = value?["revision"]?.integerValue, revision > 0
        else { return false }
        return fields.keys.allSatisfy { ["schemaVersion", "documentId", "revision"].contains($0) }
    }

    // MARK: Library (state.mjs migrateLibrary)

    /// `migrateLibrary`: the library with its defaults filled in, or the web's error when it, a
    /// resume, a version or a note breaks a rule.
    static func migrated(_ value: JSONValue, limits: ResumeLimits, designFields: JSONValue) throws -> JSONValue {
        let invalid = ResumeError("invalid-library", "Backup library is invalid.")
        guard isSafe(value) else { throw ResumeError("invalid-library", "Library metadata is not safe JSON.") }
        var data = value
        guard data.fields != nil, data["schemaVersion"]?.integerValue == 1, var resumes = data["resumes"]?.items,
              !resumes.isEmpty, resumes.count <= limits.maxResumes
        else { throw invalid }
        if data["libraryRevision"] == nil { data["libraryRevision"] = .number(0) }
        if data["revisions"] == nil { data["revisions"] = .object([:]) }
        guard let libraryRevision = data["libraryRevision"]?.integerValue, libraryRevision >= 0,
              var revisions = data["revisions"]?.fields
        else { throw ResumeError("invalid-library", "Library revision is invalid.") }

        func normalize(_ resume: JSONValue) throws -> JSONValue {
            guard resume.fields != nil else { throw ResumeError("invalid-library", "Resume record is invalid.") }
            var resume = resume
            if resume["presentation"] == nil {
                resume = normalizedPresentation(resume, fields: designFields)
            } else if resume["presentation"]?.fields != nil {
                if resume["presentation"]?["preset"] == nil {
                    let legacy = resume["presentation"]?.text("template") ?? ""
                    resume["presentation"]?["preset"] = .string(presets.contains(legacy) ? legacy : "classic")
                }
                if resume["presentation"]?["accent"] == nil { resume["presentation"]?["accent"] = .string("ink") }
            }
            guard validResume(resume, limits: limits, designFields: designFields) else {
                throw ResumeError("invalid-library", "Resume content or presentation is invalid.")
            }
            return repairedTransactionOwner(resume)
        }
        var ids = Set<String>()
        for index in resumes.indices {
            resumes[index] = try normalize(resumes[index])
            guard ids.insert(resumes[index].nodeID).inserted else {
                throw ResumeError("invalid-library", "Resume IDs must be unique.")
            }
            if revisions[resumes[index].nodeID] == nil { revisions[resumes[index].nodeID] = .array([]) }
        }
        data["resumes"] = .array(resumes)
        guard ids.contains(data.text("activeResumeId")), validNotes(data, limits: limits) else {
            throw ResumeError("invalid-library", "Library selection or notes are invalid.")
        }
        for (id, versions) in revisions {
            guard ids.contains(id), var list = versions.items, list.count <= limits.maxRevisions else {
                throw ResumeError("invalid-library", "Revision history is invalid.")
            }
            var seen = Set<String>()
            for index in list.indices {
                let version = list[index]
                guard version.fields != nil, isText(version["id"], required: true, maximum: limits.maxFieldChars),
                      seen.insert(version.nodeID).inserted,
                      isText(version["label"], required: true, maximum: limits.maxFieldChars),
                      isText(version["createdAt"], required: true, maximum: limits.maxFieldChars),
                      let saved = version["resume"], saved.nodeID == id
                else { throw ResumeError("invalid-library", "Revision record is invalid.") }
                list[index]["resume"] = try normalize(saved)
            }
            revisions[id] = .array(list)
        }
        data["revisions"] = .object(revisions)
        guard (data.encoded()?.count ?? .max) <= limits.maxBackupBytes else {
            throw ResumeError("limit-exceeded", "Library exceeds the backup size limit.")
        }
        return data
    }

    /// `validLibraryNotes`: the default resume exists, and each resume's review notes are well formed.
    static func validNotes(_ data: JSONValue, limits: ResumeLimits) -> Bool {
        let resumes = Set((data["resumes"]?.items ?? []).map(\.nodeID))
        if let defaultID = data["defaultResumeId"], !(defaultID.textValue.map(resumes.contains) ?? false) { return false }
        guard let notes = data["notes"] else { return true }
        guard let byResume = notes.fields, byResume.count <= limits.maxResumes else { return false }
        return byResume.allSatisfy { resumeID, list in
            guard resumes.contains(resumeID), let list = list.items, list.count <= limits.maxNotesPerResume,
                  Set(list.map(\.nodeID)).count == list.count
            else { return false }
            return list.allSatisfy { note in
                ["id", "text", "nodeId", "field", "createdAt", "resolved"].allSatisfy { note[$0] != nil }
                    && isText(note["id"], required: true, maximum: limits.maxFieldChars)
                    && isText(note["text"], required: true, maximum: limits.maxNoteChars)
                    && isText(note["nodeId"], maximum: limits.maxFieldChars)
                    && isText(note["field"], maximum: limits.maxFieldChars)
                    && isText(note["createdAt"], required: true, maximum: limits.maxFieldChars)
                    && note["resolved"]?.flagValue != nil
            }
        }
    }

    /// `repairLegacyTransactionOwner`: an early demo kept the Kirtland transaction group beside its
    /// experience; it belongs inside it (hidden when it sat in hidden content).
    static func repairedTransactionOwner(_ resume: JSONValue) -> JSONValue {
        guard resume["documentRef"] == nil,
              let place = ResumeTree.place(resume, "tx-kirtland"),
              let found = ResumeTree.find(resume, "tx-kirtland"), found.node.nodeType == "transaction",
              let owner = ResumeTree.node(resume, "exp-kirtland"), owner.nodeType == "experience",
              owner["bullets"]?.items != nil, place.parentID != "exp-kirtland"
        else { return resume }
        var group = found.node
        var ancestor = place.parentID
        while let id = ancestor, let parent = ResumeTree.find(resume, id) {
            if parent.node.isHidden { group["hidden"] = .bool(true) }
            ancestor = parent.parent?.nodeID
        }
        var next = resume
        ResumeTree.updateList(&next, place) { $0.remove(at: place.index) }
        ResumeTree.update(&next, "exp-kirtland") { owner in
            owner["bullets"] = .array((owner["bullets"]?.items ?? []) + [group])
        }
        return next
    }

    // MARK: Moving items (state.mjs moveDestination, contactPinned)

    /// Where an item moved into `parentID` would go: the list key and the item type it becomes, or
    /// nil when that isn't a compatible place. A bullet moves to another item only with `toJob`.
    static func moveDestination(_ resume: JSONValue, _ id: String, into parentID: String, toJob: Bool = false)
        -> (key: String, type: String)?
    {
        guard let place = ResumeTree.place(resume, id), let sourceParentID = place.parentID,
              let node = ResumeTree.node(resume, id), let parent = ResumeTree.node(resume, parentID),
              id != parentID
        else { return nil }
        let sourceParent = ResumeTree.node(resume, sourceParentID)
        if node.nodeType == "bullet", sourceParentID != parentID, !(toJob && parent.nodeType == "experience") { return nil }
        if node.nodeType == "transaction", sourceParent?["bullets"]?.items != nil, sourceParentID != parentID { return nil }
        if parent["entries"]?.items != nil {
            if parent.nodeType == "experience", ["experience", "transaction"].contains(node.nodeType) {
                return ("entries", node.nodeType)
            }
            if parent.nodeType == "education", node.nodeType == "education" { return ("entries", node.nodeType) }
            if parent.nodeType == "skills", ["labeled", "detail", "bullet"].contains(node.nodeType) {
                return ("entries", "labeled")
            }
        }
        if node.nodeType == "transaction", parent.nodeType == "experience", parent["bullets"]?.items != nil {
            return ("bullets", "transaction")
        }
        if ["bullet", "labeled", "detail"].contains(node.nodeType) {
            if parent["bullets"]?.items != nil { return ("bullets", "bullet") }
            if parent["details"]?.items != nil { return ("details", "detail") }
        }
        return nil
    }

    /// `contactPinned`: the contact section stays first on the page.
    static func contactPinned(_ resume: JSONValue, _ place: ResumeTree.Place, to index: Int) -> Bool {
        place.parentID == nil && resume["sections"]?.items?.first?.nodeType == "personal"
            && place.index != index && (place.index == 0 || index == 0)
    }
}
