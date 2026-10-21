import Foundation

// resume-builder/app/crm-state.mjs: Networking's records (firms, contacts, activities and
// follow-ups, which the web calls `tasks`) and the rules that check them. The web keeps them as one
// JSON value in the browser's storage (`wsp-recruiting-crm:v1`); the app keeps the same JSON in one
// file (`CrmStore`), so a backup made on the web restores here and the other way round. The web
// checks the whole value on every read and every write with exact key sets, so these types carry
// exactly the web's keys and `CrmRules.parse` rejects anything else with the web's messages.

/// A message to show as it stands (the web's `fail`).
struct CrmError: Error, LocalizedError, Equatable, Sendable {
    let message: String

    init(_ message: String) {
        self.message = message
    }

    var errorDescription: String? { message }
}

/// The four record lists, with the web's names (`fields`, `limits`).
enum CrmKind: String, CaseIterable, Sendable {
    case firms, contacts, activities, tasks

    /// `limits`.
    var limit: Int {
        switch self {
        case .firms: 500
        case .contacts: 1000
        case .activities: 10000
        case .tasks: 5000
        }
    }

    /// `fields`: the stored fields after the id and the dates, in the web's order.
    var fieldNames: [String] {
        switch self {
        case .firms: ["name", "type", "website", "notes"]
        case .contacts: ["name", "role", "email", "phone", "linkedin", "firmId", "status", "notes", "jobId", "resumeId"]
        case .activities: ["contactId", "kind", "date", "note"]
        case .tasks: ["contactId", "title", "dueDate", "completedAt"]
        }
    }
}

/// What every record carries (`meta`) and the checks and trimming each kind adds.
protocol CrmRecord: Codable, Identifiable, Equatable, Sendable {
    var id: String { get set }
    var createdAt: String { get set }
    var updatedAt: String { get set }
    var archived: Bool { get set }
    /// The kind's fields by name, in `CrmKind.fieldNames` order.
    var fields: [(name: String, value: String)] { get }
    /// `makeRow`: the kind's fields without surrounding spaces.
    mutating func trimFields()
}

struct CrmFirm: CrmRecord {
    var id = "", createdAt = "", updatedAt = ""
    var archived = false
    var name = "", type = CrmRules.firmTypes[0], website = "", notes = ""

    var fields: [(name: String, value: String)] { [("name", name), ("type", type), ("website", website), ("notes", notes)] }

    mutating func trimFields() {
        name = name.trimmed
        type = type.trimmed
        website = website.trimmed
        notes = notes.trimmed
    }
}

struct CrmContact: CrmRecord {
    var id = "", createdAt = "", updatedAt = ""
    var archived = false
    var name = "", role = "", email = "", phone = "", linkedin = "", firmId = ""
    var status = CrmRules.statuses[0]
    var notes = "", jobId = "", resumeId = ""

    var fields: [(name: String, value: String)] {
        [("name", name), ("role", role), ("email", email), ("phone", phone), ("linkedin", linkedin), ("firmId", firmId),
         ("status", status), ("notes", notes), ("jobId", jobId), ("resumeId", resumeId)]
    }

    mutating func trimFields() {
        name = name.trimmed
        role = role.trimmed
        email = email.trimmed
        phone = phone.trimmed
        linkedin = linkedin.trimmed
        firmId = firmId.trimmed
        status = status.trimmed
        notes = notes.trimmed
        jobId = jobId.trimmed
        resumeId = resumeId.trimmed
    }
}

struct CrmActivity: CrmRecord {
    /// The Gmail message an activity was imported from. The web imports them with its local-only
    /// Gmail connection; the app keeps them in a restored backup and links to the thread.
    struct Gmail: Codable, Equatable, Sendable {
        var account: String
        var messageId: String
        var threadId: String
    }

    var id = "", createdAt = "", updatedAt = ""
    var archived = false
    var contactId = "", kind = CrmRules.activityTypes[0], date = "", note = ""
    var gmail: Gmail?

    var fields: [(name: String, value: String)] { [("contactId", contactId), ("kind", kind), ("date", date), ("note", note)] }

    mutating func trimFields() {
        contactId = contactId.trimmed
        kind = kind.trimmed
        date = date.trimmed
        note = note.trimmed
    }
}

/// A follow-up: the web's `tasks`.
struct CrmFollowUp: CrmRecord {
    var id = "", createdAt = "", updatedAt = ""
    var archived = false
    var contactId = "", title = "", dueDate = ""
    /// "" while open, else the stamp it was completed at.
    var completedAt = ""

    var fields: [(name: String, value: String)] { [("contactId", contactId), ("title", title), ("dueDate", dueDate), ("completedAt", completedAt)] }

    mutating func trimFields() {
        contactId = contactId.trimmed
        title = title.trimmed
        dueDate = dueDate.trimmed
        completedAt = completedAt.trimmed
    }
}

/// `emptyCrm()`'s shape: the whole stored value.
struct CrmData: Codable, Equatable, Sendable {
    var version = 1
    var revision = 0
    var firms: [CrmFirm] = []
    var contacts: [CrmContact] = []
    var activities: [CrmActivity] = []
    var tasks: [CrmFollowUp] = []
}

extension String {
    /// JavaScript's `trim()`.
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

// MARK: - Rules

enum CrmRules {
    /// `CRM_LIMIT_BYTES`.
    static let limitBytes = 5 * 1024 * 1024
    /// `CONTACT_STATUSES`, `FIRM_TYPES`, `ACTIVITY_TYPES`.
    static let statuses = ["To contact", "Contacted", "Replied", "Meeting scheduled", "Keep in touch"]
    static let firmTypes = ["Investment banking", "Private equity", "Asset management", "Other"]
    static let activityTypes = ["Email", "LinkedIn", "Call", "Meeting", "Note"]

    static let invalidFormat = CrmError("This CRM backup has an unsupported or invalid format.")

    private static let metaNames = ["id", "createdAt", "updatedAt", "archived"]

    // MARK: Values

    /// `stamp`: an ISO date with milliseconds in UTC that reads back as the same instant.
    static func isStamp(_ value: String) -> Bool {
        guard value.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}Z/) != nil else { return false }
        let n = value.split(whereSeparator: { !("0"..."9").contains($0) }).compactMap { Int($0) }
        guard n.count == 7 else { return false }
        return (1...12).contains(n[1]) && (1...daysIn(month: n[1], of: n[0])).contains(n[2]) && n[3] < 24 && n[4] < 60 && n[5] < 60
    }

    private static func daysIn(month: Int, of year: Int) -> Int {
        let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
        return [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]
    }

    /// `text`: no longer than `maximum` UTF-16 units, not blank when `required`, no control
    /// characters other than tab and line breaks.
    static func text(_ value: String, _ maximum: Int, required: Bool = false) -> Bool {
        value.utf16.count <= maximum
            && (!required || !value.trimmed.isEmpty)
            && !value.unicodeScalars.contains { $0.value < 9 || $0.value == 0xB || $0.value == 0xC || (0xE...0x1F).contains($0.value) }
    }

    /// The length a field may have (`validateCrm`'s `cap`).
    static func cap(_ name: String) -> Int {
        ["notes", "note"].contains(name) ? 10000 : ["website", "linkedin"].contains(name) ? 2000 : ["name", "role", "title"].contains(name) ? 200 : 320
    }

    static func isRequired(_ name: String) -> Bool { ["name", "title", "contactId", "note"].contains(name) }

    /// `localDay`: the device's calendar day as `YYYY-MM-DD`.
    static func localDay(_ date: Date = .now) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// `validDay`: a real calendar day from 1900 to 9999.
    static func validDay(_ value: String) -> Bool {
        guard value.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}/) != nil else { return false }
        let n = value.split(separator: "-").compactMap { Int($0) }
        guard n.count == 3, (1...12).contains(n[1]), (1...daysIn(month: n[1], of: n[0])).contains(n[2]) else { return false }
        return value >= "1900-01-01" && value <= "9999-12-31"
    }

    static func isEmail(_ value: String) -> Bool { value.wholeMatch(of: /[^\s@]+@[^\s@]+\.[^\s@]+/) != nil }

    /// `safeWebLink`: "" for no link, else the link when it is a complete http or https address
    /// without a name or password. (The web's `new URL` also accepts a few shapes without `//`; the
    /// app asks for the complete address.)
    static func safeWebLink(_ value: String) throws -> String {
        if value.isEmpty { return "" }
        if value.utf16.count <= 2000, !value.contains(where: \.isWhitespace),
           let parts = URLComponents(string: value), let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
           let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil, let url = parts.url {
            return url.absoluteString
        }
        throw CrmError("Enter a complete http:// or https:// link without a username or password.")
    }

    /// `now` as the web writes it: `new Date().toISOString()`.
    static func now() -> String {
        Date.now.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    /// `makeRow` for a row that has no existing record: a new id, the dates, trimmed fields.
    static func made<R: CrmRecord>(_ row: R) -> R {
        var made = row
        made.trimFields()
        made.id = UUID().uuidString.lowercased()
        made.createdAt = now()
        made.updatedAt = made.createdAt
        made.archived = false
        return made
    }

    // MARK: Checking

    /// `validateCrm`: the web's rules, in its order, with its messages. Throws the first broken one.
    static func validate(_ data: CrmData) throws {
        guard data.version == 1, data.revision >= 0 else { throw invalidFormat }
        var ids = Set<String>()
        try check(.firms, data.firms, &ids) { firm in
            guard firmTypes.contains(firm.type) else { throw CrmError("Choose a supported firm type.") }
            _ = try safeWebLink(firm.website)
        }
        try check(.contacts, data.contacts, &ids) { contact in
            guard statuses.contains(contact.status) else { throw CrmError("Choose a supported relationship status.") }
            if !contact.email.isEmpty, !isEmail(contact.email) { throw CrmError("Enter a complete email address.") }
            _ = try safeWebLink(contact.linkedin)
        }
        try check(.activities, data.activities, &ids) { activity in
            guard activityTypes.contains(activity.kind), validDay(activity.date) else {
                throw CrmError("Choose an activity type and a valid calendar date.")
            }
            if let gmail = activity.gmail {
                let hex = { (id: String) in id.wholeMatch(of: /[a-fA-F0-9]{1,100}/) != nil }
                guard text(gmail.account, 320, required: true), isEmail(gmail.account), hex(gmail.messageId), hex(gmail.threadId) else {
                    throw CrmError("Invalid Gmail source in the activity history.")
                }
            }
        }
        try check(.tasks, data.tasks, &ids) { task in
            guard validDay(task.dueDate), task.completedAt.isEmpty || isStamp(task.completedAt) else {
                throw CrmError("Choose a valid follow-up date.")
            }
        }
        let firms = Set(data.firms.map(\.id)), contacts = Set(data.contacts.map(\.id))
        var emails = Set<String>()
        for contact in data.contacts {
            if !contact.firmId.isEmpty, !firms.contains(contact.firmId) { throw CrmError("The linked firm is missing. Select an existing firm.") }
            let email = contact.email.lowercased()
            if !email.isEmpty, emails.contains(email) {
                throw CrmError("A contact already uses this email address, including archived contacts. Open that contact instead.")
            }
            if !email.isEmpty { emails.insert(email) }
        }
        if data.activities.contains(where: { !contacts.contains($0.contactId) }) || data.tasks.contains(where: { !contacts.contains($0.contactId) }) {
            throw CrmError("The linked contact is missing. Select an existing contact.")
        }
        let gmailIds = data.activities.compactMap { row in row.gmail.map { "\(row.contactId):\($0.account.lowercased()):\($0.messageId)" } }
        if Set(gmailIds).count != gmailIds.count { throw CrmError("The backup contains duplicate Gmail history for a contact.") }
    }

    private static func check<R: CrmRecord>(_ kind: CrmKind, _ rows: [R], _ ids: inout Set<String>, each: (R) throws -> Void) throws {
        guard rows.count <= kind.limit else {
            throw CrmError("CRM supports up to \(kind.limit) \(kind.rawValue). Archive data in a backup before reducing its size.")
        }
        for row in rows {
            guard text(row.id, 100, required: true), !ids.contains(row.id), isStamp(row.createdAt), isStamp(row.updatedAt), row.updatedAt >= row.createdAt else {
                throw CrmError("Invalid \(kind.rawValue) record. The stored data has been kept.")
            }
            ids.insert(row.id)
            for (name, value) in row.fields where !text(value, cap(name), required: isRequired(name)) {
                throw CrmError("Enter a valid \(name) of up to \(cap(name)) characters.")
            }
            try each(row)
        }
    }

    /// The data as the JSON it is stored as (the web's `JSON.stringify`), after `validate` and the
    /// size limit.
    static func checked(_ data: CrmData) throws -> String {
        try validate(data)
        let text = encoded(data)
        guard text.utf8.count <= limitBytes else { throw CrmError("CRM data exceeds the 5 MB limit. Export a backup before reducing its size.") }
        return text
    }

    static func encoded(_ data: some Encodable) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        // Types of plain strings, numbers and lists always encode.
        return String(decoding: (try? encoder.encode(data)) ?? Data(), as: UTF8.self)
    }

    /// `parseBackup`: stored or backed-up text to data, or the web's message for why not.
    static func parse(_ raw: String) throws -> CrmData {
        guard raw.utf8.count <= limitBytes else { throw CrmError("Choose a CRM JSON backup smaller than 5 MB.") }
        let bytes = Data(raw.utf8)
        guard let json = JSONValue.decoded(bytes) else { throw CrmError("This file is not valid JSON. Your current CRM has been kept.") }
        try structure(json)
        guard let data = try? JSONDecoder().decode(CrmData.self, from: bytes) else { throw invalidFormat }
        _ = try checked(data)
        return data
    }

    /// `validateCrm`'s `exactKeys` and type checks, which typed records can't see: no missing or
    /// extra keys, text where text belongs.
    private static func structure(_ json: JSONValue) throws {
        let top = ["version", "revision"] + CrmKind.allCases.map(\.rawValue)
        guard let fields = json.fields, Set(fields.keys) == Set(top), json["version"]?.integerValue == 1,
              let revision = json["revision"]?.integerValue, revision >= 0
        else { throw invalidFormat }
        for kind in CrmKind.allCases {
            guard let rows = json[kind.rawValue]?.items, rows.count <= kind.limit else {
                throw CrmError("CRM supports up to \(kind.limit) \(kind.rawValue). Archive data in a backup before reducing its size.")
            }
            for row in rows {
                let hasGmail = kind == .activities && row.fields?.keys.contains("gmail") == true
                let keys = metaNames + kind.fieldNames + (hasGmail ? ["gmail"] : [])
                guard let fields = row.fields, Set(fields.keys) == Set(keys), fields["archived"]?.flagValue != nil,
                      ["id", "createdAt", "updatedAt"].allSatisfy({ fields[$0]?.textValue != nil })
                else { throw CrmError("Invalid \(kind.rawValue) record. The stored data has been kept.") }
                for name in kind.fieldNames where fields[name]?.textValue == nil {
                    throw CrmError("Enter a valid \(name) of up to \(cap(name)) characters.")
                }
                if hasGmail {
                    let gmail = fields["gmail"]
                    guard let source = gmail?.fields, Set(source.keys) == ["account", "messageId", "threadId"], source.values.allSatisfy({ $0.textValue != nil })
                    else { throw CrmError("Invalid Gmail source in the activity history.") }
                }
            }
        }
    }
}
