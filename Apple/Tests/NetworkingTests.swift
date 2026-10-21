import Foundation
import Testing
@testable import WSPPrep

/// Networking's rules against resume-builder/app/crm-state.mjs: the web code's own answers
/// (Apple/scripts/goldens/crm.json, written by crm.goldens.ts) for days, links, CSV reading, the
/// import review, the CSV export and every backup check's message; then the store on a throwaway
/// folder (saving, archiving, restoring, a file that must not be overwritten) and the email draft.
struct NetworkingTests {
    struct Golden: Decodable {
        struct Result: Decodable {
            let ok: Parsed?
            let error: String?
            struct Parsed: Decodable { let headers: [String]?; let rows: [[String]]? }
        }
        struct Line: Decodable { let row: Int; let name: String; let result: String }
        struct Preview: Decodable {
            let csv: String
            let mapping: [String: Int]
            let rows: [Line]
            let added: Int
            let contacts: [[String]]
            let firms: [[String]]
        }
        struct Link: Decodable {
            let text: String
            let passes: Bool
            init(from decoder: any Decoder) throws {
                var c = try decoder.unkeyedContainer()
                text = try c.decode(String.self)
                struct Outcome: Decodable { let ok: String?; let error: String? }
                passes = try c.decode(Outcome.self).error == nil
            }
        }
        struct Day: Decodable {
            let day: String
            let valid: Bool
            init(from decoder: any Decoder) throws {
                var c = try decoder.unkeyedContainer()
                day = try c.decode(String.self)
                valid = try c.decode(Bool.self)
            }
        }
        struct Case: Decodable {
            let raw: String
            let result: Result
            init(from decoder: any Decoder) throws {
                var c = try decoder.unkeyedContainer()
                raw = try c.decode(String.self)
                result = try c.decode(Result.self)
            }
        }
        struct Backup: Decodable {
            let name: String
            let error: String?
            init(from decoder: any Decoder) throws {
                var c = try decoder.unkeyedContainer()
                name = try c.decode(String.self)
                error = try c.decodeIfPresent(String.self)
            }
        }
        let days: [Day]
        let links: [Link]
        let csv: [Case]
        let base: CrmData
        let preview: Preview
        let export: String
        let backups: [Backup]
    }

    private static let golden = try! MetaOrderGoldens.load(Golden.self, "crm")

    /// The web's backup texts, rebuilt by name from the golden's base data the way the generator did.
    private func backupText(_ name: String) throws -> String {
        let base = Self.golden.base
        var data = base
        switch name {
        case "valid": break
        case "notJson": return "nope"
        case "extraKey": return CrmRules.encoded(base).dropLast() + ",\"extra\":1}"
        case "badStatus": data.contacts[0].status = "Nope"
        case "badEmail": data.contacts[0].email = "x"
        case "dupEmail": data.contacts[1].email = "ADA@acme.com"
        case "missingFirm": data.contacts[0].firmId = "zz"
        case "missingContact": data.tasks[0].contactId = "zz"
        case "badDay": data.tasks[0].dueDate = "2026-02-30"
        case "badLink": data.firms[0].website = "nope"
        case "dupId": data.contacts[1].id = "c1"
        case "blankName": data.contacts[0].name = "  "
        case "control": data.contacts[0].notes = "a\u{1}b"
        case "badStamp": data.contacts[0].createdAt = "2026-01-02"
        case "order": data.contacts[0].updatedAt = "2025-01-01T00:00:00.000Z"
        case "badActivity": data.activities[0].kind = "Fax"
        case "version": data.version = 2
        default: Issue.record("unknown case \(name)")
        }
        return CrmRules.encoded(data)
    }

    @Test func daysAndLinksMatchTheWeb() {
        for d in Self.golden.days { #expect(CrmRules.validDay(d.day) == d.valid, "\(d.day)") }
        for l in Self.golden.links { #expect(((try? CrmRules.safeWebLink(l.text)) != nil) == l.passes, "\(l.text)") }
    }

    @Test func csvReadingMatchesTheWeb() {
        for c in Self.golden.csv {
            do {
                let table = try CrmCsv.parse(c.raw)
                #expect(c.result.ok?.headers == table.headers, "\(c.raw)")
                #expect(c.result.ok?.rows == table.rows, "\(c.raw)")
            } catch {
                #expect((error as? CrmError)?.message == c.result.error, "\(c.raw)")
            }
        }
    }

    @Test func importReviewMatchesTheWeb() throws {
        let g = Self.golden.preview
        let plan = try CrmCsv.preview(CrmCsv.parse(g.csv), mapping: g.mapping, into: Self.golden.base)
        #expect(plan.rows.map { [String($0.row), $0.name, $0.result] } == g.rows.map { [String($0.row), $0.name, $0.result] })
        #expect(plan.added == g.added)
        #expect(plan.candidate.contacts.map { c in [c.name, c.email, c.status, plan.candidate.firms.first { $0.id == c.firmId }?.name ?? ""] } == g.contacts)
        #expect(plan.candidate.firms.map { [$0.name, $0.type] } == g.firms)
        #expect(throws: CrmError("Map the Name column before previewing.")) {
            try CrmCsv.preview(CrmCsv.parse(g.csv), mapping: g.mapping.merging(["name": -1]) { $1 }, into: Self.golden.base)
        }
        #expect(throws: CrmError("Map each CSV column to only one contact field.")) {
            try CrmCsv.preview(CrmCsv.parse(g.csv), mapping: g.mapping.merging(["role": 0]) { $1 }, into: Self.golden.base)
        }
    }

    @Test func csvExportMatchesTheWeb() {
        #expect(CrmCsv.export(Self.golden.base) == Self.golden.export)
    }

    @Test func backupChecksSayWhatTheWebSays() throws {
        for b in Self.golden.backups {
            do {
                _ = try CrmRules.parse(try backupText(b.name))
                #expect(b.error == nil, "\(b.name)")
            } catch {
                #expect((error as? CrmError)?.message == b.error, "\(b.name)")
            }
        }
    }

    @Test func aBackupRoundTripsAndRefusesBigFiles() throws {
        let text = CrmRules.encoded(Self.golden.base)
        #expect(try CrmRules.parse(text) == Self.golden.base)
        #expect(throws: CrmError("Choose a CRM JSON backup smaller than 5 MB.")) {
            try CrmRules.parse(String(repeating: " ", count: CrmRules.limitBytes + 1))
        }
        #expect(throws: CrmError("Choose a CSV smaller than 5 MB.")) { try CrmCsv.parse(String(repeating: " ", count: CrmRules.limitBytes + 1)) }
    }

    // MARK: Store

    @MainActor private func withFolder(_ body: (URL) throws -> Void) rethrows {
        let folder = FileManager.default.temporaryDirectory.appending(path: "CrmTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder)
    }

    @MainActor @Test func storeSavesArchivesCompletesAndReopens() throws {
        try withFolder { folder in
            let store = CrmStore(folder: folder)
            #expect(store.data == CrmData())
            let firm = try store.save(CrmFirm(name: "  Acme  "), in: \.firms)
            #expect(firm.name == "Acme" && firm.type == "Investment banking" && !firm.id.isEmpty)
            let ada = try store.save(CrmContact(name: "Ada", email: "ada@x.co", firmId: firm.id), in: \.contacts)
            #expect(throws: CrmError("A contact already uses this email address, including archived contacts. Open that contact instead.")) {
                try store.save(CrmContact(name: "Other", email: "ADA@x.co"), in: \.contacts)
            }
            let task = try store.save(CrmFollowUp(contactId: ada.id, title: "Ping", dueDate: "2026-05-06"), in: \.tasks)
            try store.complete(task.id, true)
            #expect(!store.followUp(task.id)!.completedAt.isEmpty)
            try store.archive(ada.id, true, in: \.contacts)
            #expect(CrmLogic.dueCount(store.data, today: "2030-01-01") == 0)
            var edited = store.contact(ada.id)!
            edited.name = "Ada L"
            try store.save(edited, in: \.contacts)
            #expect(store.contact(ada.id)!.archived && store.contact(ada.id)!.createdAt == ada.createdAt)
            #expect(throws: CrmError("This record is no longer available. Your draft has been kept.")) {
                try store.save(CrmContact(id: "gone", name: "X"), in: \.contacts)
            }
            // A new store on the same folder reads the same records: the file is the web's JSON.
            let reopened = CrmStore(folder: folder)
            #expect(reopened.data == store.data && reopened.error.isEmpty)
            #expect(reopened.data.revision == 6)
        }
    }

    @MainActor @Test func anUnreadableFileIsKeptUntilARestoreReplacesIt() throws {
        try withFolder { folder in
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appending(path: "networking-crm.json")
            try Data("{\"version\":1}".utf8).write(to: file)
            let store = CrmStore(folder: folder)
            #expect(store.error == "This CRM backup has an unsupported or invalid format. No CRM records have been overwritten.")
            #expect(throws: CrmError(store.error)) { try store.save(CrmFirm(name: "A"), in: \.firms) }
            #expect(String(decoding: try Data(contentsOf: file), as: UTF8.self) == "{\"version\":1}")
            try store.restore(CrmRules.encoded(Self.golden.base))
            #expect(store.error.isEmpty && store.data.contacts.count == 2 && store.data.revision == 4)
            let aside = try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).filter { $0.contains("unreadable") }
            #expect(aside.count == 1)
        }
    }

    @MainActor @Test func importAddsContactsAndKeepsTheRest() throws {
        try withFolder { folder in
            let store = CrmStore(folder: folder)
            try store.restore(CrmRules.encoded(Self.golden.base))
            let table = try CrmCsv.parse("name,email\nNew,new@x.co\nAda,ada@acme.com\n")
            let plan = try CrmCsv.preview(table, mapping: CrmCsv.guessMapping(table), into: store.data)
            try store.commit(plan)
            #expect(store.data.contacts.count == 3 && plan.added == 1)
            #expect(CrmLogic.items(.contacts, store.data, query: "new@", filter: "active", newestFirst: false).map(\.title) == ["New"])
        }
    }

    // MARK: Lists

    @Test func listsFilterSearchAndSortLikeTheWeb() {
        let data = Self.golden.base
        let all = CrmLogic.items(.contacts, data, query: "", filter: "active", newestFirst: false, today: "2026-03-05")
        #expect(all.map(\.title) == ["=Eve", "Ada Lovelace"])
        let ada = all.last!
        #expect(ada.subtitle == "VP · Acme Capital" && ada.trailing == "Overdue" && ada.overdue && ada.middle == "To contact")
        #expect(CrmLogic.items(.contacts, data, query: "acme", filter: "active", newestFirst: false).map(\.title) == ["Ada Lovelace"])
        #expect(CrmLogic.items(.contacts, data, query: "", filter: "Replied", newestFirst: false).isEmpty)
        #expect(CrmLogic.items(.tasks, data, query: "", filter: "due", newestFirst: false, today: "2026-03-04").count == 1)
        #expect(CrmLogic.items(.tasks, data, query: "", filter: "upcoming", newestFirst: false, today: "2026-03-04").isEmpty)
        #expect(CrmLogic.items(.firms, data, query: "", filter: "active", newestFirst: false).first?.trailing == "1 contact")
        #expect(CrmLogic.dueCount(data, today: "2026-03-04") == 1)
        #expect(CrmLogic.countLine(1, .tasks) == "1 follow-up" && CrmLogic.countLine(2, .firms) == "2 firms")
    }

    @Test func dayLabelsLeaveOutTheCurrentYear() {
        let now = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 20))!
        let us = Locale(identifier: "en_US")
        #expect(CrmLogic.dayLabel("2026-03-04", now: now, locale: us) == "Mar 4")
        #expect(CrmLogic.dayLabel("2025-12-31", now: now, locale: us) == "Dec 31, 2025")
    }

    // MARK: Drafts

    @MainActor @Test func draftsSaveInTheWebFormatAndDropGoneContacts() throws {
        try withFolder { folder in
            let store = CrmStore(folder: folder)
            try store.restore(CrmRules.encoded(Self.golden.base))
            let saved = try store.saveDraft(("Hello", "Body"), for: "c1")
            #expect(saved?.subject == "Hello" && store.draft(for: "c1")?.body == "Body")
            #expect(CrmStore(folder: folder).draft(for: "c1")?.subject == "Hello")
            #expect(throws: CrmError("This contact is no longer available. Your draft is still here.")) { try store.saveDraft(("a", "b"), for: "nope") }
            #expect(throws: CrmError("Keep the subject under 300 and the message under 10,000 characters.")) {
                try store.saveDraft((String(repeating: "x", count: 301), "b"), for: "c1")
            }
            try store.saveDraft(nil, for: "c1")
            #expect(store.draft(for: "c1") == nil)
        }
    }

    @Test func theDraftTemplateUsesOnlyStoredFacts() {
        var contact = CrmContact(id: "c1", name: "Ada Lovelace", role: "VP")
        contact.jobId = "j"
        let plain = CrmDrafts.template(for: contact, firm: "Acme", resume: nil, job: nil, activities: [])
        #expect(plain.subject == "Following up")
        #expect(plain.body == "Hi Ada,\n\nThis is [Your name] from [Your school]. I’m interested in opportunities at Acme and would value your perspective as VP. Would you have 15 minutes for a short call in the coming weeks?\n\nThank you,\n[Your name]")
        let resume = JSONValue.object(["sections": .array([
            .object(["type": .string("personal"), "entries": .array([.object(["name": .string(" Sam ")])])]),
            .object(["type": .string("education"), "entries": .array([.object(["organization": .string("State U")])])]),
        ])])
        let job = JSONValue.object(["role": .string("Analyst"), "company": .string("Bank")])
        let call = CrmActivity(id: "a", createdAt: "2026-01-01T00:00:00.000Z", contactId: "c1", kind: "Call", date: "2025-02-03")
        let full = CrmDrafts.template(for: contact, firm: "Acme", resume: resume, job: job, activities: [call], now: Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 1))!)
        #expect(full.subject == "Following up: Analyst at Bank")
        #expect(full.body.contains("This is Sam from State U.") && full.body.contains("the Analyst role at Bank") && full.body.contains("our call from"))
    }

    @Test func mailtoEncodesEveryPart() {
        #expect(CrmDrafts.mailto(to: "a@b.co", subject: "Hi there", body: "A&B\nC")?.absoluteString == "mailto:a%40b.co?subject=Hi%20there&body=A%26B%0AC")
    }
}
