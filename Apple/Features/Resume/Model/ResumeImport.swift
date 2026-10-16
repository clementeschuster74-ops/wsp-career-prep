import Foundation

/// Paste or upload (resume-builder/app/app.js `importResume`, `standardizeResumeFile`,
/// `resumeFileProblem`, `importConversionProblem`; state.mjs `applyValidatedCandidate` as a new
/// resume). The engine reads and organizes the resume (`/api/import` for pasted text, AI;
/// `/api/import-audit` for a PDF or DOCX); the library adds what it returns, with the web's checks
/// and messages. Both calls take up to 90 s, as on the web.
///
/// An upload's candidate comes straight from the engine over the gateway, so the web's checks
/// against tampering inside the page (the candidate hash and the fixed fields compared with the
/// open resume) don't apply here; the library's own rules check the resume before it is added.
enum ResumeImport {
    /// `PASTE_LIMIT`: ai_service.organize_pasted_resume rejects longer pasted text.
    static let pasteLimit = 30_000
    static let timeout: Duration = .seconds(90)

    /// `#paste-resume-count`.
    static func count(_ text: String) -> String {
        let length = text.utf16.count
        let figures = "\(length.formatted(.number.locale(Locale(identifier: "en_US")))) / \(pasteLimit.formatted(.number.locale(Locale(identifier: "en_US")))) characters"
        return length > pasteLimit ? "\(figures). Shorten it to continue." : figures
    }

    /// `resumeFileProblem`: why a file can't be imported, or nil.
    static func fileProblem(name: String, size: Int, limit: Int) -> String? {
        let ext = (name as NSString).pathExtension.lowercased()
        guard ext == "pdf" || ext == "docx" else { return "Choose a PDF or Word (.docx) file." }
        if size == 0 { return "This file is empty. Choose a resume containing text." }
        if size > limit { return "Choose a file smaller than \(Int((Double(limit) / 1024 / 1024).rounded())) MB." }
        return nil
    }

    static func mime(_ name: String) -> String {
        (name as NSString).pathExtension.lowercased() == "pdf"
            ? "application/pdf" : "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
    }

    /// `importConversionProblem`.
    static func conversionProblem(_ response: JSONValue) -> String? {
        let groups = response["audit"]?["groups"]?.fields ?? [:]
        let findings = groups.values.flatMap { $0.items ?? [] }
        if findings.contains(where: { $0.text("ruleId") == "unclassified-source-content" }) {
            return "Some text could not be placed reliably, so no resume was created. Try again, or choose Paste text instead and paste the text from your file."
        }
        let sections = response["validation"]?["candidate"]?["sections"]?.items ?? []
        if !sections.contains(where: { $0.nodeType != "personal" && !($0["entries"]?.items ?? []).isEmpty }) {
            return "We couldn't find resume sections in this file. Choose a PDF or Word resume with selectable text."
        }
        return nil
    }

    /// The paste failure the web shows under "Resume wasn’t created".
    static func pasteFailure(_ error: ResumeError) -> String {
        ["AI_UNSUPPORTED_CLAIM", "AI_IMPORT_UNPLACED_TEXT", "AI_MALFORMED"].contains(error.code)
            ? "We couldn’t organize the text accurately. Your original text is still here. Try again or upload the PDF or Word file."
            : "\(error.message) Your pasted text is still here. Try again when you’re ready."
    }

    /// An upload's title: the typed name, else the person's name (all-caps in title case), else the
    /// file's name.
    static func title(_ candidate: JSONValue, typed: String) -> String {
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let personal = candidate["sections"]?.items?.first { $0.nodeType == "personal" }
        let name = (personal?["entries"]?.items?.first?.text("name") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { return name == name.uppercased() ? name.lowercased().capitalized : name }
        let label = candidate["source"]?.text("label") ?? ""
        let file = label.replacingOccurrences(of: #"\.(pdf|docx)$"#, with: "", options: [.regularExpression, .caseInsensitive])
        return file.isEmpty ? "Imported resume" : file
    }
}

extension ResumeLibrary {
    /// A pasted resume the engine organized: added, opened and saved as "Imported resume". Returns
    /// the web's message for what to check next.
    func addPasted(_ result: JSONValue, title: String) throws -> String {
        if !(result["unplacedText"]?.items ?? []).isEmpty {
            throw ResumeError("unplaced", "Some text could not be placed in your resume. Keep each school, role, and its details together, then try again. Your original text is still here.")
        }
        guard var resume = result["resume"] else { throw ResumeError("invalid-resume", "Imported resume is invalid.") }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { resume["title"] = .string(trimmed) }
        let added = try add(resume)
        try saveVersion("Imported resume")
        let review = (added["sections"]?.items ?? []).contains { section in
            !section.isHidden && section.text("title").trimmingCharacters(in: .whitespaces).lowercased() == "text to review"
                && (section["entries"]?.items ?? []).contains { !$0.isHidden && !($0.text("label") + $0.text("value")).trimmingCharacters(in: .whitespaces).isEmpty }
        }
        if review { return "Draft created. Move each line in Text to review to the right section before downloading." }
        return result.text("method") == "source-preserved" ? "Draft created from your text. Review its sections and import notes." : "Resume imported. Review the flagged fields."
    }

    /// An uploaded file the engine converted: its validated candidate as a new base resume, opened.
    func addUploaded(_ response: JSONValue, title: String) throws {
        let validation = response["validation"]
        guard !(response["source"]?.text("parsedText") ?? "").isEmpty, response["audit"]?["groups"] != nil,
              validation?.text("kind") == "import-standardization"
        else { throw ResumeError("incomplete", "The file could not be converted completely. Try again; nothing was replaced.") }
        if let problem = ResumeImport.conversionProblem(response) { throw ResumeError("unplaced", problem) }
        guard validation?["valid"]?.flagValue == true, validation?.text("status") == "validated", var next = validation?["candidate"],
              next["sections"]?.items != nil, next["documentRef"] == nil
        else { throw ResumeError("invalid-candidate", "Invalid validated candidate.") }
        next["id"] = .string(Self.uid("resume"))
        next["kind"] = .string("base")
        next["title"] = .string(ResumeImport.title(next, typed: title))
        next["target"] = .object(["role": .string(""), "company": .string(""), "jobText": .string("")])
        next["baseResumeId"] = .null
        next["createdAt"] = .string(Self.now())
        next["revision"] = .number(0)
        try add(next)
    }
}
