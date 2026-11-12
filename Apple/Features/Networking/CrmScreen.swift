import Foundation
import Observation

// What Networking is showing (crm.mjs `mountCrm`'s `view`, `selected`, `query`, `filter`, `sort`,
// `dialogState` and the status line) and the firm directory its contact form offers.

/// The form or sheet on top of Networking: a record to add (empty id) or edit, or a draft email.
/// A new contact or firm can start from a firm's name in the Applications tracker (`firmName`,
/// `name`), which the CRM may not have yet.
enum CrmForm: Identifiable, Equatable {
    case contact(id: String, firmId: String, firmName: String = "")
    case firm(id: String, name: String = "")
    case activity(id: String, contactId: String)
    case followUp(id: String, contactId: String)
    case draft(contactId: String)

    var id: String {
        switch self {
        case .contact(let id, let firm, let name): "contact:\(id):\(firm):\(name)"
        case .firm(let id, let name): "firm:\(id):\(name)"
        case .activity(let id, let contact): "activity:\(id):\(contact)"
        case .followUp(let id, let contact): "followUp:\(id):\(contact)"
        case .draft(let contact): "draft:\(contact)"
        }
    }
}

@MainActor @Observable final class CrmScreen {
    var section: CrmSection = .contacts
    var query = ""
    var filter = CrmSection.contacts.defaultFilter
    var newestFirst = false
    /// The open record's id; on iPhone it is pushed, on iPad it fills the right side.
    var selection: String?
    var form: CrmForm?
    var managingData = false
    var toast: ResumeToastMessage?
    let directory = CrmDirectory()

    /// `setView`: a view opens with its own filter, no search and the default sort.
    func show(_ next: CrmSection) {
        section = next
        selection = nil
        query = ""
        filter = next.defaultFilter
        newestFirst = false
    }

    /// `contact` action: opens a contact in Contacts.
    func open(contact id: String) {
        show(.contacts)
        selection = id
    }

    func say(_ text: String) {
        toast = ResumeToastMessage(text: text)
    }

    /// `edit` for a follow-up or an activity: they need a contact, so with none the contact form
    /// opens first, as the web does.
    func present(_ next: CrmForm, in store: CrmStore) {
        switch next {
        case .activity, .followUp:
            guard store.data.contacts.contains(where: { !$0.archived }) else {
                say("Add a contact before scheduling a follow-up or logging activity.")
                show(.contacts)
                form = .contact(id: "", firmId: "")
                return
            }
        default: break
        }
        form = next
    }

    /// The web's add button for the view on screen.
    func add(in store: CrmStore) {
        switch section {
        case .contacts: present(.contact(id: "", firmId: ""), in: store)
        case .firms: present(.firm(id: ""), in: store)
        case .tasks: present(.followUp(id: "", contactId: ""), in: store)
        }
    }
}

extension CrmScreen {
    /// The `archive` action: hides a record, or brings it back, and says so.
    func archive<R: CrmRecord>(_ id: String, _ archived: Bool, in list: WritableKeyPath<CrmData, [R]>, store: CrmStore) {
        do {
            try store.archive(id, archived, in: list)
            if selection == id { selection = nil }
            say(archived ? "Record archived. Use the Archived filter to restore it." : "Record restored.")
        } catch {
            say((error as? CrmError)?.message ?? error.localizedDescription)
        }
    }

    /// The `complete` action: marks a follow-up done, or open again.
    func toggle(_ task: CrmFollowUp, store: CrmStore) {
        do {
            try store.complete(task.id, task.completedAt.isEmpty)
            say(task.completedAt.isEmpty ? "Follow-up completed." : "Follow-up reopened.")
        } catch {
            say((error as? CrmError)?.message ?? error.localizedDescription)
        }
    }
}

/// `/api/firm-directory`: common finance firms the gateway offers when choosing a contact's firm.
/// Suggestions only, never saved records; a firm is added when a contact is saved with it. The
/// reply is checked as the web checks it (up to 200 firms, each with a name, a known type and a
/// website), and a failed or invalid reply leaves "Firm directory unavailable".
@MainActor @Observable final class CrmDirectory {
    enum State: Equatable { case loading, ready, failed }

    struct Entry: Codable, Equatable, Sendable {
        let name: String
        let type: String
        let website: String
    }

    private struct Reply: Decodable, Sendable {
        let firms: [Entry]
    }

    private(set) var state = State.loading
    private(set) var firms: [Entry] = []

    /// Fetches the directory unless it is loaded; a failure can be tried again by calling again.
    func load() async {
        guard state != .ready else { return }
        let reply: Reply? = await APIClient.shared.get("/api/firm-directory", timeout: .seconds(15))
        guard let firms = reply?.firms, firms.count <= 200,
              firms.allSatisfy({ !$0.name.trimmed.isEmpty && $0.name.utf16.count <= 200 && CrmRules.firmTypes.contains($0.type) })
        else {
            if !Task.isCancelled { state = .failed }
            return
        }
        self.firms = firms
        state = .ready
    }

    /// The line under the Firm field.
    var hint: String {
        switch state {
        case .failed: "Firm directory unavailable. Your saved firms still work."
        case .loading: "Loading common finance firms…"
        case .ready: "Choosing a directory firm adds it when you save the contact."
        }
    }
}
