import Foundation
import Observation
import OSLog

/// Networking's records (resume-builder/app/crm-state.mjs `CrmStore`): contacts, firms,
/// conversation history and follow-ups, and the email drafts. One copy for the whole app, kept in
/// two files of the app's folder in Application Support in the web's formats
/// (`networking-crm.json` holds the value the web keeps under `wsp-recruiting-crm:v1`,
/// `networking-drafts.json` the one under `wsp-recruiting-crm-drafts:v1`), so Download backup and
/// Restore backup move records between the website and the app unchanged.
///
/// Every change runs on a copy and is checked with the web's rules (`CrmRules`) before it replaces
/// the data and the file, so a change the web would reject leaves everything as it was and throws
/// the web's message. A file that doesn't pass the rules is never overwritten: the store reports
/// it, refuses changes, and only a restored backup replaces it (after the old file is copied
/// aside). The web's checks against another tab writing at the same time (Web Locks, the `expected`
/// text) aren't needed: one process owns the files.
@MainActor @Observable final class CrmStore {
    static let shared = CrmStore(folder: StoreFiles.folder)

    private(set) var data = CrmData()
    /// The stored text the data was read from or last saved as; nil when nothing is saved yet.
    private(set) var raw: String?
    /// The web's message when the stored records can't be opened ("" when they can).
    private(set) var error = ""
    private(set) var drafts: [String: CrmDrafts.Draft] = [:]
    private(set) var draftsError = ""

    @ObservationIgnored private let url: URL?
    @ObservationIgnored private let draftsURL: URL?
    private nonisolated static let logger = Logger(subsystem: "WSPPrep", category: "networking")

    /// `folder` nil keeps everything in memory (previews).
    init(folder: URL?) {
        url = folder?.appending(path: "networking-crm.json")
        draftsURL = folder?.appending(path: "networking-drafts.json")
        reload()
    }

    /// `reload`: reads both files again.
    @discardableResult
    func reload() -> Bool {
        do {
            var text: String?
            if let url, FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
                guard let stored = try? String(contentsOf: url, encoding: .utf8) else { throw CrmError("The saved records could not be read.") }
                text = stored
            }
            data = try text.map(CrmRules.parse) ?? CrmData()
            raw = text
            error = ""
        } catch {
            self.error = "\((error as? CrmError)?.message ?? error.localizedDescription) No CRM records have been overwritten."
        }
        do {
            let text = draftsURL.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            drafts = try text.map(CrmDrafts.read) ?? [:]
            draftsError = ""
        } catch {
            drafts = [:]
            draftsError = (error as? CrmError)?.message ?? error.localizedDescription
        }
        return self.error.isEmpty
    }

    // MARK: Reading

    func contact(_ id: String) -> CrmContact? { data.contacts.first { $0.id == id } }
    func firm(_ id: String) -> CrmFirm? { data.firms.first { $0.id == id } }
    func followUp(_ id: String) -> CrmFollowUp? { data.tasks.first { $0.id == id } }

    // MARK: Changes

    /// `write`: runs `change` on a copy, checks the result, saves it, then replaces the data.
    private func write(restore: Bool = false, _ change: (inout CrmData) throws -> Void) throws {
        guard error.isEmpty || restore else { throw CrmError(error) }
        var next = data
        try change(&next)
        next.revision = max(data.revision, next.revision) + 1
        let text = try CrmRules.checked(next)
        if restore, !error.isEmpty, let url, !StoreFiles.setAside(url, keepingOriginal: true) {
            throw CrmError("The unreadable records could not be set aside, so nothing was replaced. Try again.")
        }
        try persist(text, to: url, failure: "This device could not save the CRM. Your draft is still here. Free storage and try again.")
        data = next
        raw = text
        error = ""
    }

    private func persist(_ text: String, to url: URL?, failure: String) throws {
        guard let url else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url, options: .atomic)
        } catch {
            Self.logger.warning("Networking storage unavailable: \(error.localizedDescription, privacy: .public)")
            throw CrmError(failure)
        }
    }

    /// `save` and `makeRow`: adds `row` (no id yet), or replaces the record with its id, keeping
    /// when it was added, whether it is archived and its Gmail source. Fields are trimmed.
    @discardableResult
    func save<R: CrmRecord>(_ row: R, in list: WritableKeyPath<CrmData, [R]>) throws -> R {
        var saved = row
        saved.trimFields()
        saved.updatedAt = CrmRules.now()
        try write { data in
            if row.id.isEmpty {
                saved.id = UUID().uuidString.lowercased()
                saved.createdAt = saved.updatedAt
                saved.archived = false
                data[keyPath: list].append(saved)
            } else {
                guard let index = data[keyPath: list].firstIndex(where: { $0.id == row.id }) else {
                    throw CrmError("This record is no longer available. Your draft has been kept.")
                }
                saved.createdAt = data[keyPath: list][index].createdAt
                saved.archived = data[keyPath: list][index].archived
                data[keyPath: list][index] = saved
            }
        }
        return saved
    }

    /// `saveContactWithFirm`: saves the contact with the firm chosen from the directory, which is
    /// added to the saved firms first unless one of that name (any case) is already there.
    @discardableResult
    func saveContact(_ row: CrmContact, directoryFirm: (name: String, type: String, website: String)) throws -> CrmContact {
        guard CrmRules.text(directoryFirm.name, 200, required: true), CrmRules.firmTypes.contains(directoryFirm.type) else {
            throw CrmError("Choose a firm from the list again.")
        }
        var saved = row
        saved.trimFields()
        let time = CrmRules.now()
        try write { data in
            if !row.id.isEmpty, !data.contacts.contains(where: { $0.id == row.id }) {
                throw CrmError("This contact is no longer available. Your draft has been kept.")
            }
            var firm = data.firms.first { !$0.archived && $0.name.lowercased() == directoryFirm.name.lowercased() }
            if firm == nil {
                firm = CrmRules.made(CrmFirm(name: directoryFirm.name, type: directoryFirm.type, website: directoryFirm.website))
                data.firms.append(firm!)
            }
            saved.firmId = firm!.id
            saved.updatedAt = time
            if let index = data.contacts.firstIndex(where: { $0.id == row.id }) {
                saved.createdAt = data.contacts[index].createdAt
                saved.archived = data.contacts[index].archived
                data.contacts[index] = saved
            } else {
                saved.id = UUID().uuidString.lowercased()
                saved.createdAt = time
                saved.archived = false
                data.contacts.append(saved)
            }
        }
        return saved
    }

    /// `archive`: hides a record (or brings it back) without deleting it.
    func archive<R: CrmRecord>(_ id: String, _ archived: Bool, in list: WritableKeyPath<CrmData, [R]>) throws {
        try write { data in
            guard let index = data[keyPath: list].firstIndex(where: { $0.id == id }) else { throw CrmError("This record is no longer available.") }
            data[keyPath: list][index].archived = archived
            data[keyPath: list][index].updatedAt = CrmRules.now()
        }
    }

    /// `complete`: marks a follow-up done, or open again.
    func complete(_ id: String, _ completed: Bool) throws {
        try write { data in
            guard let index = data.tasks.firstIndex(where: { $0.id == id }) else { throw CrmError("This follow-up is no longer available.") }
            data.tasks[index].completedAt = completed ? CrmRules.now() : ""
            data.tasks[index].updatedAt = CrmRules.now()
        }
    }

    /// Adds the contacts an import review showed (`commit-import`).
    func commit(_ plan: CrmCsv.Plan) throws {
        try write { $0 = plan.candidate }
    }

    /// `restore`: replaces every record with the backup's.
    func restore(_ backup: String) throws {
        let restored = try CrmRules.parse(backup)
        try write(restore: true) { $0 = restored }
    }

    // MARK: Drafts

    func draft(for contactId: String) -> CrmDrafts.Draft? { drafts[contactId] }

    /// `writeDraft`: saves one contact's draft, or with nil removes it.
    @discardableResult
    func saveDraft(_ draft: (subject: String, body: String)?, for contactId: String) throws -> CrmDrafts.Draft? {
        guard draftsError.isEmpty else { throw CrmError(draftsError) }
        let result = try CrmDrafts.writing(draft, for: contactId, to: drafts, contactIds: Set(data.contacts.map(\.id)))
        try persist(result.text, to: draftsURL, failure: "This device could not save the draft. Your draft is still here. Free storage and try again.")
        drafts = (try? CrmDrafts.read(result.text)) ?? drafts
        return result.saved
    }
}
