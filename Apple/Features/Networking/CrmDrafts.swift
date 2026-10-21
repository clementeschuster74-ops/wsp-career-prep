import Foundation

// resume-builder/app/crm-state.mjs `DRAFTS_KEY`, `readDrafts`, `writeDraft` and crm.mjs
// `draftTemplate`: one outreach email draft per contact. Drafts live in their own file, in the
// web's format, so the CRM's exact-key checks and backups stay as they are (a backup holds no
// drafts, as on the web). Nothing is ever sent from the app: a draft is copied, or opened in the
// mail app, and sending is logged by hand as an activity.
enum CrmDrafts {
    /// `DRAFTS_LIMIT_BYTES` and `DRAFT_LIMITS`.
    static let limitBytes = 1024 * 1024
    static let subjectLimit = 300
    static let bodyLimit = 10000

    struct Draft: Codable, Equatable, Sendable {
        var subject: String
        var body: String
        var updatedAt: String
    }

    private struct File: Codable {
        var version = 1
        var drafts: [String: Draft]
    }

    static let unreadable = CrmError("Saved email drafts could not be opened. Your stored drafts have been kept. Reopen the app to try again.")

    /// `readDrafts`: the saved drafts by contact id, or the web's message when the file isn't a
    /// valid drafts file.
    static func read(_ raw: String) throws -> [String: Draft] {
        let bytes = Data(raw.utf8)
        guard raw.utf8.count <= limitBytes, let json = JSONValue.decoded(bytes), let top = json.fields, Set(top.keys) == ["version", "drafts"],
              json["version"]?.integerValue == 1, let drafts = json["drafts"]?.fields, drafts.count <= CrmKind.contacts.limit,
              drafts.allSatisfy({ id, draft in
                  CrmRules.text(id, 100, required: true) && draft.fields.map { Set($0.keys) == ["subject", "body", "updatedAt"] } == true
                      && CrmRules.text(draft.text("subject"), subjectLimit) && CrmRules.text(draft.text("body"), bodyLimit)
                      && draft["subject"]?.textValue != nil && draft["body"]?.textValue != nil && CrmRules.isStamp(draft.text("updatedAt"))
              }),
              let file = try? JSONDecoder().decode(File.self, from: bytes)
        else { throw unreadable }
        return file.drafts
    }

    /// `writeDraft`: `drafts` with `contactId`'s draft saved (or, with nil, removed), as the file's
    /// text. Drafts of contacts that are gone are dropped. Throws the web's message for a contact
    /// that is gone, a draft that is too long, or a file that would pass 1 MB.
    static func writing(_ draft: (subject: String, body: String)?, for contactId: String, to drafts: [String: Draft], contactIds: Set<String>) throws -> (text: String, saved: Draft?) {
        guard contactIds.contains(contactId) else { throw CrmError("This contact is no longer available. Your draft is still here.") }
        if let draft, !CrmRules.text(draft.subject, subjectLimit) || !CrmRules.text(draft.body, bodyLimit) {
            throw CrmError("Keep the subject under \(subjectLimit) and the message under \(bodyLimit.formatted(.number.locale(Locale(identifier: "en_US")))) characters.")
        }
        var kept = drafts.filter { contactIds.contains($0.key) && $0.key != contactId }
        let saved = draft.map { Draft(subject: $0.subject, body: $0.body, updatedAt: CrmRules.now()) }
        if let saved { kept[contactId] = saved }
        let text = CrmRules.encoded(File(drafts: kept))
        guard text.utf8.count <= limitBytes else { throw CrmError("Saved drafts exceed 1 MB. Discard drafts you no longer need, then save again.") }
        return (text, saved)
    }

    /// `draftTemplate`: a plain draft from stored facts only; anything unknown stays a bracketed
    /// blank for the student. `resume` is the linked resume (its first visible personal entry's
    /// name and first education entry's school), `job` the linked saved job, `firm` the contact's
    /// firm name.
    static func template(for contact: CrmContact, firm: String, resume: JSONValue?, job: JSONValue?, activities: [CrmActivity], now: Date = .now) -> (subject: String, body: String) {
        func entries(_ type: String) -> [JSONValue] {
            (resume?["sections"]?.items ?? []).filter { $0.nodeType == type && !$0.isHidden }
                .flatMap { $0["entries"]?.items ?? [] }.filter { !$0.isHidden }
        }
        let me = entries("personal").first?.text("name").trimmed.nonEmpty ?? "[Your name]"
        let school = entries("education").first?.text("organization").trimmed.nonEmpty ?? "[Your school]"
        let last = activities.filter { $0.contactId == contact.id && !$0.archived && $0.kind != "Note" }
            .max { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
        let kind = ["Email": "email", "LinkedIn": "LinkedIn conversation", "Call": "call", "Meeting": "meeting"][last?.kind ?? ""]
        let role = job?.text("role") ?? "", company = job?.text("company") ?? ""
        let interest = job != nil ? "the \(role) role at \(company)" : firm.isEmpty ? "your work" : "opportunities at \(firm)"
        let sentences = [
            last.map { "I’m following up on our \(kind ?? "") from \(CrmLogic.dayLabel($0.date, now: now))." } ?? "",
            "This is \(me) from \(school).",
            "I’m interested in \(interest) and would value your perspective\(contact.role.isEmpty ? "" : " as \(contact.role)").",
            "Would you have 15 minutes for a short call in the coming weeks?",
        ].filter { !$0.isEmpty }
        let first = contact.name.trimmed.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
        return (
            String((job != nil ? "Following up: \(role) at \(company)" : "Following up").prefix(subjectLimit)),
            String("Hi \(first),\n\n\(sentences.joined(separator: " "))\n\nThank you,\n\(me)".prefix(bodyLimit))
        )
    }

    /// `mailto:` for the draft (`encodeURIComponent` on each part).
    static func mailto(to email: String, subject: String, body: String) -> URL? {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.!~*'()"))
        func escape(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: allowed) ?? "" }
        return URL(string: "mailto:\(escape(email))?subject=\(escape(subject))&body=\(escape(body))")
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
