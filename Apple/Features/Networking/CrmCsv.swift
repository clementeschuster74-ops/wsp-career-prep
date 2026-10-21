import Foundation

// resume-builder/app/crm-state.mjs `CSV_FIELDS`, `parseCsv`, `previewContacts`, `contactsCsv`:
// importing contacts from a spreadsheet's CSV (read, map the columns, review, add) and exporting
// them. Nothing is added until the review is accepted, existing contacts are never replaced, and
// the whole result is checked with the same rules as every other save (`CrmRules.validate`).
enum CrmCsv {
    /// `CSV_FIELDS`: the fields a column can be mapped to.
    static let fields = ["name", "firm", "role", "email", "phone", "linkedin", "status", "notes"]

    struct Table: Equatable, Sendable {
        var headers: [String]
        var rows: [[String]]
    }

    /// One line of the import review.
    struct Row: Equatable, Sendable {
        /// The spreadsheet row (the header is row 1).
        var row: Int
        var name: String
        var result: String
    }

    struct Plan: Equatable, Sendable {
        /// The data with every new contact (and firm) added.
        var candidate: CrmData
        var rows: [Row]
        var added: Int
    }

    /// `parseCsv`: quoted fields with doubled quotes, comma separators, any line ending, an
    /// optional byte order mark; up to 1,000 rows and 50 columns.
    static func parse(_ raw: String) throws -> Table {
        guard raw.utf8.count <= CrmRules.limitBytes else { throw CrmError("Choose a CSV smaller than 5 MB.") }
        var chars = Array(raw.unicodeScalars)
        if chars.first?.value == 0xFEFF { chars.removeFirst() }
        var rows: [[String]] = [], row: [String] = [], cell = "", quoted = false, closed = false
        func finish() {
            row.append(cell)
            cell = ""
            closed = false
        }
        var i = 0
        while i < chars.count {
            let char = chars[i]
            if quoted {
                if char == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" {
                        cell.unicodeScalars.append("\"")
                        i += 1
                    } else {
                        quoted = false
                        closed = true
                    }
                } else {
                    cell.unicodeScalars.append(char)
                }
            } else if char == "\"", cell.isEmpty, !closed {
                quoted = true
            } else if char == "," {
                finish()
            } else if char == "\n" || char == "\r" {
                if char == "\r", i + 1 < chars.count, chars[i + 1] == "\n" { i += 1 }
                finish()
                if row.contains(where: { !$0.trimmed.isEmpty }) { rows.append(row) }
                row = []
            } else {
                if closed || char == "\"" { throw CrmError("The CSV has a misplaced quote. Use quoted fields and double embedded quotes.") }
                cell.unicodeScalars.append(char)
            }
            if rows.count > 1001 || row.count > 50 { throw CrmError("Import up to 1,000 contacts and 50 columns at a time.") }
            i += 1
        }
        if quoted { throw CrmError("The CSV has an unclosed quoted field.") }
        finish()
        if row.contains(where: { !$0.trimmed.isEmpty }) { rows.append(row) }
        let headers = rows.isEmpty ? [] : rows.removeFirst().map(\.trimmed)
        if headers.isEmpty || rows.isEmpty || headers.count > 50 || rows.count > 1000
            || headers.contains(where: { $0.isEmpty || $0.utf16.count > 200 }) || Set(headers).count != headers.count {
            throw CrmError("Use unique column headers followed by 1–1,000 contact rows.")
        }
        if rows.contains(where: { $0.count != headers.count }) {
            throw CrmError("Every CSV row must have the same number of columns as the header.")
        }
        return Table(headers: headers, rows: rows)
    }

    /// The column each field starts on: the one headed with the field's own name, else -1.
    static func guessMapping(_ table: Table) -> [String: Int] {
        Dictionary(uniqueKeysWithValues: fields.map { field in (field, table.headers.firstIndex { $0.lowercased() == field } ?? -1) })
    }

    /// `previewContacts`: what importing would do with `mapping` (field → column, -1 to skip), as a
    /// new set of data and a line per row. A contact with the same email (or, with none, the same
    /// name and firm) as one already there, or earlier in the file, is skipped. A firm named in the
    /// file that isn't saved yet is added as "Other".
    static func preview(_ table: Table, mapping: [String: Int], into data: CrmData) throws -> Plan {
        guard let name = mapping["name"], name >= 0, name < table.headers.count else { throw CrmError("Map the Name column before previewing.") }
        let mapped = mapping.values.filter { $0 >= 0 }
        if Set(mapped).count != mapped.count || mapped.contains(where: { $0 >= table.headers.count }) {
            throw CrmError("Map each CSV column to only one contact field.")
        }
        var candidate = data, lines: [Row] = []
        for (index, columns) in table.rows.enumerated() {
            let value = Dictionary(uniqueKeysWithValues: fields.map { field in
                (field, (mapping[field] ?? -1) >= 0 ? columns[mapping[field]!].trimmed : "")
            })
            let email = value["email"]!.lowercased(), firmName = value["firm"]!.lowercased(), contactName = value["name"]!
            let duplicate = candidate.contacts.contains { row in
                email.isEmpty
                    ? row.name.lowercased() == contactName.lowercased()
                        && (candidate.firms.first { $0.id == row.firmId }?.name.lowercased() ?? "") == firmName
                    : row.email.lowercased() == email
            }
            if duplicate {
                lines.append(Row(row: index + 2, name: contactName, result: "Duplicate — skipped"))
                continue
            }
            var firm = candidate.firms.first { $0.name.lowercased() == firmName }
            if firm == nil, !firmName.isEmpty {
                firm = CrmRules.made(CrmFirm(name: value["firm"]!, type: "Other"))
                candidate.firms.append(firm!)
            }
            candidate.contacts.append(CrmRules.made(CrmContact(
                name: contactName, role: value["role"]!, email: value["email"]!, phone: value["phone"]!, linkedin: value["linkedin"]!,
                firmId: firm?.id ?? "", status: value["status"]!.isEmpty ? CrmRules.statuses[0] : value["status"]!, notes: value["notes"]!)))
            lines.append(Row(row: index + 2, name: contactName, result: "Add contact"))
        }
        _ = try CrmRules.checked(candidate)
        return Plan(candidate: candidate, rows: lines, added: candidate.contacts.count - data.contacts.count)
    }

    /// `contactsCsv`: the active contacts, every field quoted, rows ended with CRLF. A value a
    /// spreadsheet would run as a formula (starting with `=`, `+`, `-`, `@`, tab or return, after
    /// any spaces) gets a leading apostrophe.
    static func export(_ data: CrmData) -> String {
        func quote(_ value: String) -> String {
            let safe = value.firstMatch(of: /^\s*[=+\-@\t\r]/) != nil ? "'" + value : value
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let rows = data.contacts.filter { !$0.archived }.map { contact in
            [contact.name, data.firms.first { $0.id == contact.firmId }?.name ?? "", contact.role, contact.email, contact.phone,
             contact.linkedin, contact.status, contact.notes]
        }
        return ([fields] + rows).map { $0.map(quote).joined(separator: ",") }.joined(separator: "\r\n")
    }
}
