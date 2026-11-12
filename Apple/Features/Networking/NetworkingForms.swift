import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// resume-builder/app/crm.mjs `edit`, `field`, `openDialog`, `closeDialog`, `draftDialog` and
// `draftAction`: the forms for a contact, firm, activity and follow-up, and the email draft, as
// sheets with a Cancel and a Save in the bar. The web's dialog rules stay: required fields are
// marked (Save waits for them), a form with changes asks before it is discarded ("Discard the
// changes in this form? Your saved records will stay unchanged."), a failed save keeps the form open
// with the web's message, and nothing is ever sent from a draft.
//
// The web's `maxlength` on each field isn't enforced while typing: a value that is too long is
// refused when saved, with the web's message, and nothing typed is lost.

struct CrmFormSheet: View {
    let form: CrmForm
    let screen: CrmScreen

    var body: some View {
        switch form {
        case .contact(let id, let firmId, let firmName): CrmContactForm(id: id, firmId: firmId, firmName: firmName, screen: screen)
        case .firm(let id, let name): CrmFirmForm(id: id, name: name, screen: screen)
        case .activity(let id, let contactId): CrmActivityForm(id: id, contactId: contactId, screen: screen)
        case .followUp(let id, let contactId): CrmFollowUpForm(id: id, contactId: contactId, screen: screen)
        case .draft(let contactId): CrmDraftSheet(contactId: contactId, screen: screen)
        }
    }
}

// MARK: - Scaffold

/// The sheet every form shares: title, Cancel (asking first when something changed), Save, and the
/// web's error line (`#crm-dialog-error`, role="alert") above the keyboard.
private struct CrmFormScaffold<Content: View>: View {
    let title: String
    let saveTitle: String
    let changed: Bool
    let canSave: Bool
    let error: String
    let save: () -> Void
    @ViewBuilder let content: Content

    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDiscard = false

    var body: some View {
        NavigationStack {
            Form {
                // Sheet header v2: the title at Title 1, left, under Cancel and Save (Figma 84).
                Section {
                    Text(title)
                        .textStyle(.title1)
                        .foregroundStyle(.inkStrong)
                        .accessibilityAddTraits(.isHeader)
                }
                .resumeBareRow()
                content
            }
                .scrollContentBackground(.hidden)
                .background(.page)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { if changed { confirmingDiscard = true } else { dismiss() } }
                    }
                    .sharedBackgroundVisibility(.hidden)
                    ToolbarItem(placement: .confirmationAction) {
                        Button(saveTitle, action: save).disabled(!canSave)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
                .confirmationDialog("Discard the changes in this form?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                    Button("Discard changes", role: .destructive) { dismiss() }
                    Button("Keep editing", role: .cancel) {}
                } message: {
                    Text("Your saved records will stay unchanged.")
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if !error.isEmpty {
                        Text(error)
                            .textStyle(.callout)
                            .foregroundStyle(.weak)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(Space.base)
                            .background(.surface)
                            .accessibilityAddTraits(.isStaticText)
                    }
                }
                .onChange(of: error) { _, error in
                    if !error.isEmpty { AccessibilityNotification.Announcement(error).post() }
                }
        }
        .interactiveDismissDisabled(changed)
    }
}

private extension View {
    func crmEmailField() -> some View {
        #if os(iOS)
        keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
        #else
        self
        #endif
    }

    func crmLinkField() -> some View {
        #if os(iOS)
        keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
        #else
        self
        #endif
    }

    func crmPhoneField() -> some View {
        #if os(iOS)
        keyboardType(.phonePad)
        #else
        self
        #endif
    }
}

/// A `YYYY-MM-DD` string as the date picker's date, and back (the web's `<input type="date">`).
private func dayBinding(_ day: Binding<String>) -> Binding<Date> {
    Binding(
        get: {
            let n = day.wrappedValue.split(separator: "-").compactMap { Int($0) }
            return n.count == 3 ? Calendar.current.date(from: DateComponents(year: n[0], month: n[1], day: n[2], hour: 12)) ?? .now : .now
        },
        set: { day.wrappedValue = CrmRules.localDay($0) }
    )
}

/// 1900-01-01, the earliest day a record accepts (`validDay`).
private let earliestDay = Calendar.current.date(from: DateComponents(year: 1900, month: 1, day: 1)) ?? .distantPast

private func message(_ error: Error) -> String { (error as? CrmError)?.message ?? error.localizedDescription }

// MARK: - Contact

private struct CrmContactForm: View {
    let screen: CrmScreen
    private let store = CrmStore.shared
    @State private var row: CrmContact
    private let initial: CrmContact
    @State private var firmChoice: String
    @State private var error = ""
    @State private var library = ResumeLibrary.shared
    @State private var jobs = ResumeSavedJobs.shared
    @Environment(\.dismiss) private var dismiss

    init(id: String, firmId: String, firmName: String = "", screen: CrmScreen) {
        self.screen = screen
        let start = CrmStore.shared.contact(id) ?? CrmContact(firmId: firmId)
        initial = start
        _row = State(initialValue: start)
        // A firm from the Applications tracker: the saved firm of that name, else a new one that
        // is added when the contact is saved (as a directory firm is).
        let name = firmName.trimmed
        let match = name.isEmpty ? nil : CrmStore.shared.data.firms.first { !$0.archived && $0.name.lowercased() == name.lowercased() }
        let choice = match?.id ?? (name.isEmpty ? start.firmId : Self.newChoice)
        newFirm = match == nil ? name : ""
        initialChoice = choice
        _firmChoice = State(initialValue: choice)
        self.id = id
    }

    private let id: String
    private let newFirm: String
    private let initialChoice: String
    private static let newChoice = "new"

    private var changed: Bool { row != initial || firmChoice != initialChoice }

    var body: some View {
        CrmFormScaffold(title: id.isEmpty ? "Add contact" : "Edit contact", saveTitle: "Save", changed: changed,
                        canSave: !row.name.trimmed.isEmpty && store.error.isEmpty, error: error, save: save) {
            Section {
                TextField("Full name (required)", text: $row.name)
                TextField("Role / title", text: $row.role)
                // The directory's line is the firm picker's description, for VoiceOver only (the
                // web's "less small text", 2026-10-28).
                firmPicker.accessibilityHint(screen.directory.hint)
                SelectRow(title: "Relationship", selection: $row.status, options: CrmRules.statuses.map { ($0, $0) })
            }
            Section {
                TextField("Email", text: $row.email).crmEmailField()
                TextField("Phone", text: $row.phone).crmPhoneField()
                TextField("LinkedIn / profile URL", text: $row.linkedin).crmLinkField()
                TextField("Notes", text: $row.notes, axis: .vertical).lineLimit(3...10)
            }
            Section("Recruiting links") {
                SelectRow(title: "Linked resume", selection: $row.resumeId, options: resumeOptions)
                SelectRow(title: "Saved job", selection: $row.jobId, options: jobOptions)
            }
        }
        .task { library.open() }
        .task { await screen.directory.load() }
    }

    private var resumeOptions: [(value: String, label: String)] {
        var options = [("", "No resume linked")] + library.resumes.map { ($0.nodeID, $0.text("title")) }
        if !row.resumeId.isEmpty, library.resume(row.resumeId) == nil {
            options.append((row.resumeId, "Unavailable link — select a replacement"))
        }
        return options
    }

    private var jobOptions: [(value: String, label: String)] {
        var options = [("", "No saved job linked")] + jobs.jobs.map { ($0.nodeID, "\($0.text("role")) · \($0.text("company"))") }
        if !row.jobId.isEmpty, !jobs.jobs.contains(where: { $0.nodeID == row.jobId }) {
            options.append((row.jobId, "Unavailable link — select a replacement"))
        }
        return options
    }

    /// The saved firms, then the directory's by type: `firmOptions`. A select, the chosen firm bold
    /// Prep Cyan on Brand Soft, each group under its heading (as CrmContactPicker's SelectRow).
    private var firmPicker: some View {
        let saved = store.data.firms.filter { !$0.archived || $0.id == initial.firmId }
        let names = Set(saved.map { $0.name.lowercased() } + [newFirm.lowercased()])
        let indexed = Array(screen.directory.firms.enumerated())
        var items: [ActionMenuItem] = []
        var labels: [String: String] = ["": "No firm linked"]
        func add(_ label: String, _ value: String, heading: String? = nil, startsGroup: Bool = false) {
            labels[value] = label
            items.append(ActionMenuItem(label: label, selected: firmChoice == value, startsGroup: startsGroup, heading: heading) { firmChoice = value })
        }
        add("No firm linked", "")
        for (index, firm) in saved.enumerated() {
            add(firm.name, firm.id, heading: index == 0 ? "Your firms" : nil, startsGroup: index == 0)
        }
        if !newFirm.isEmpty { add(newFirm, Self.newChoice, startsGroup: true) }
        if !initial.firmId.isEmpty, !saved.contains(where: { $0.id == initial.firmId }) {
            add("Unavailable link — select a replacement", initial.firmId, startsGroup: true)
        }
        for group in ["Investment banking", "Private equity", "Asset management"] {
            let matches = indexed.filter { $0.element.type == group && !names.contains($0.element.name.lowercased()) }
            for (index, match) in matches.enumerated() {
                add(match.element.name, "directory:\(match.offset)", heading: index == 0 ? "Add from directory · \(group)" : nil, startsGroup: index == 0)
            }
        }
        return MenuRow(title: "Firm", value: labels[firmChoice] ?? "", items: items)
    }

    private func save() {
        do {
            var next = row
            let saved: CrmContact
            if firmChoice.hasPrefix("directory:"), let index = Int(firmChoice.dropFirst(10)), screen.directory.firms.indices.contains(index) {
                let entry = screen.directory.firms[index]
                saved = try store.saveContact(next, directoryFirm: (entry.name, entry.type, entry.website))
            } else if firmChoice == Self.newChoice {
                // The directory's type and website when it knows the firm, else a new firm's defaults.
                let entry = screen.directory.firms.first { $0.name.lowercased() == newFirm.lowercased() }
                saved = try store.saveContact(next, directoryFirm: (newFirm, entry?.type ?? CrmFirm().type, entry?.website ?? ""))
            } else {
                next.firmId = firmChoice
                saved = try store.save(next, in: \.contacts)
            }
            dismiss()
            screen.open(contact: saved.id)
            screen.say("Record saved.")
        } catch {
            self.error = message(error)
        }
    }
}

// MARK: - Firm

private struct CrmFirmForm: View {
    let screen: CrmScreen
    private let id: String
    private let store = CrmStore.shared
    @State private var row: CrmFirm
    private let initial: CrmFirm
    @State private var error = ""
    @Environment(\.dismiss) private var dismiss

    init(id: String, name: String = "", screen: CrmScreen) {
        self.id = id
        self.screen = screen
        let start = CrmStore.shared.firm(id) ?? CrmFirm(name: name)
        initial = start
        _row = State(initialValue: start)
    }

    var body: some View {
        CrmFormScaffold(title: id.isEmpty ? "Add firm" : "Edit firm", saveTitle: "Save", changed: row != initial,
                        canSave: !row.name.trimmed.isEmpty && store.error.isEmpty, error: error, save: save) {
            Section {
                TextField("Firm name (required)", text: $row.name)
                SelectRow(title: "Firm type", selection: $row.type, options: CrmRules.firmTypes.map { ($0, $0) })
                TextField("Website URL", text: $row.website).crmLinkField()
                TextField("Notes", text: $row.notes, axis: .vertical).lineLimit(3...10)
            }
        }
    }

    private func save() {
        do {
            let saved = try store.save(row, in: \.firms)
            dismiss()
            screen.show(.firms)
            screen.selection = saved.id
            screen.say("Record saved.")
        } catch {
            self.error = message(error)
        }
    }
}

// MARK: - Activity and follow-up

/// The Contact field both share: the active contacts (and the record's own), by name and firm.
private struct CrmContactPicker: View {
    @Binding var contactId: String
    let store: CrmStore

    var body: some View {
        let contacts = store.data.contacts.filter { !$0.archived || $0.id == contactId }.map { contact in
            (contact.id, "\(contact.name)\(contact.firmId.isEmpty ? "" : " · \(CrmLogic.firmName(contact.firmId, store.data))")")
        }
        SelectRow(title: "Contact", selection: $contactId, options: [("", "Choose a contact")] + contacts)
    }
}

private struct CrmActivityForm: View {
    let screen: CrmScreen
    private let id: String
    private let store = CrmStore.shared
    @State private var row: CrmActivity
    private let initial: CrmActivity
    @State private var error = ""
    @Environment(\.dismiss) private var dismiss

    init(id: String, contactId: String, screen: CrmScreen) {
        self.id = id
        self.screen = screen
        let start = CrmStore.shared.data.activities.first { $0.id == id } ?? CrmActivity(contactId: contactId, date: CrmRules.localDay())
        initial = start
        _row = State(initialValue: start)
    }

    var body: some View {
        CrmFormScaffold(title: id.isEmpty ? "Log activity" : "Edit activity", saveTitle: "Save", changed: row != initial,
                        canSave: !row.contactId.isEmpty && !row.note.trimmed.isEmpty && store.error.isEmpty, error: error, save: save) {
            Section {
                CrmContactPicker(contactId: $row.contactId, store: store)
                SelectRow(title: "Activity type", selection: $row.kind, options: CrmRules.activityTypes.map { ($0, $0) })
                DatePicker("Date", selection: dayBinding($row.date), in: earliestDay..., displayedComponents: .date)
                TextField("What happened? (required)", text: $row.note, axis: .vertical).lineLimit(3...10)
                    .accessibilityHint("Record outreach you completed. Nothing is sent from this form.")
            }
        }
    }

    private func save() {
        do {
            let saved = try store.save(row, in: \.activities)
            dismiss()
            screen.open(contact: saved.contactId)
            screen.say("Record saved.")
        } catch {
            self.error = message(error)
        }
    }
}

private struct CrmFollowUpForm: View {
    let screen: CrmScreen
    private let id: String
    private let store = CrmStore.shared
    @State private var row: CrmFollowUp
    private let initial: CrmFollowUp
    @State private var error = ""
    @Environment(\.dismiss) private var dismiss

    init(id: String, contactId: String, screen: CrmScreen) {
        self.id = id
        self.screen = screen
        let start = CrmStore.shared.followUp(id) ?? CrmFollowUp(contactId: contactId, dueDate: CrmRules.localDay())
        initial = start
        _row = State(initialValue: start)
    }

    var body: some View {
        CrmFormScaffold(title: id.isEmpty ? "Add follow-up" : "Edit follow-up", saveTitle: "Save", changed: row != initial,
                        canSave: !row.contactId.isEmpty && !row.title.trimmed.isEmpty && store.error.isEmpty, error: error, save: save) {
            Section {
                CrmContactPicker(contactId: $row.contactId, store: store)
                TextField("Next step (required)", text: $row.title)
                DatePicker("Due date", selection: dayBinding($row.dueDate), in: earliestDay..., displayedComponents: .date)
            }
        }
    }

    private func save() {
        do {
            let saved = try store.save(row, in: \.tasks)
            dismiss()
            // The web: from Contacts, the contact stays open; otherwise the follow-up opens.
            if screen.section == .contacts { screen.open(contact: saved.contactId) } else { screen.show(.tasks); screen.selection = saved.id }
            screen.say("Record saved.")
        } catch {
            self.error = message(error)
        }
    }
}

// MARK: - Email draft

/// `draftDialog`: To, Subject and Message, starting from the saved draft or a template built from
/// stored facts. Copy and Open in mail app keep the draft; only Log as sent records outreach.
private struct CrmDraftSheet: View {
    let contactId: String
    let screen: CrmScreen
    private let store = CrmStore.shared
    @State private var subject: String
    @State private var messageText: String
    private let initial: (subject: String, body: String)
    @State private var status = ""
    @State private var error = ""
    @State private var confirmingDiscard = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    init(contactId: String, screen: CrmScreen) {
        self.contactId = contactId
        self.screen = screen
        let store = CrmStore.shared
        let start: (subject: String, body: String)
        if let saved = store.draft(for: contactId) {
            start = (saved.subject, saved.body)
        } else if let contact = store.contact(contactId) {
            start = CrmDrafts.template(
                for: contact, firm: contact.firmId.isEmpty ? "" : CrmLogic.firmName(contact.firmId, store.data),
                resume: ResumeLibrary.shared.resume(contact.resumeId), job: ResumeSavedJobs.shared.jobs.first { $0.nodeID == contact.jobId },
                activities: store.data.activities)
        } else {
            start = ("", "")
        }
        initial = start
        _subject = State(initialValue: start.subject)
        _messageText = State(initialValue: start.body)
    }

    private var changed: Bool { subject != initial.subject || messageText != initial.body }

    var body: some View {
        let contact = store.contact(contactId)
        NavigationStack {
            Form {
                Section {
                    LabeledContent("To") { Text(contact?.email ?? "").foregroundStyle(.muted).textSelection(.enabled) }
                    TextField("Subject (required)", text: $subject)
                    TextField("Message", text: $messageText, axis: .vertical).lineLimit(8...20)
                        .accessibilityHint("Nothing is sent from here. Copy the message or open it in your mail app, then log it as sent.")
                }
                Section {
                    Button { copy() } label: { Label("Copy", icon: "lucide.copy") }
                    Button { openMail(contact) } label: { Label("Open in mail app", icon: "lucide.mail") }
                    Button { logSent() } label: { Label("Log as sent", icon: "lucide.check") }
                        .disabled(subject.trimmed.isEmpty)
                    Button("Discard", role: .destructive) { confirmingDiscard = true }
                } footer: {
                    if !status.isEmpty { Text(status).accessibilityAddTraits(.isStaticText) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(.page)
            .navigationTitle("Email \(contact?.name ?? "")")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismissAsking() } }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save draft") { saveDraft() }.disabled(subject.trimmed.isEmpty || messageText.trimmed.isEmpty)
                }
                .sharedBackgroundVisibility(.hidden)
            }
            .confirmationDialog("Discard the changes in this form?", isPresented: $confirmingClose, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            } message: {
                Text("Your saved records will stay unchanged.")
            }
            .confirmationDialog("Discard this email draft?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("Discard draft", role: .destructive) { discard() }
                Button("Keep editing", role: .cancel) {}
            } message: {
                Text("Your contact and conversation history stay unchanged.")
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !error.isEmpty {
                    Text(error).font(.inter(.medium, size: 14, relativeTo: .subheadline)).foregroundStyle(.weak)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(16).background(.surface)
                }
            }
            .onChange(of: error) { _, error in
                if !error.isEmpty { AccessibilityNotification.Announcement(error).post() }
            }
        }
        .interactiveDismissDisabled(changed)
    }

    @State private var confirmingClose = false

    private func dismissAsking() {
        if changed { confirmingClose = true } else { dismiss() }
    }

    private var value: (subject: String, body: String) { (subject, messageText) }

    /// A failed save (storage full) must not block copying or opening, as the web's `keep`.
    private func keep() {
        do { try store.saveDraft(value, for: contactId) } catch { self.error = message(error) }
    }

    private func saveDraft() {
        do {
            try store.saveDraft(value, for: contactId)
            dismiss()
            screen.say("Draft saved. Open it again from the contact.")
        } catch {
            self.error = message(error)
        }
    }

    private func copy() {
        keep()
        #if canImport(UIKit)
        UIPasteboard.general.string = messageText
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(messageText, forType: .string)
        #endif
        status = "Message copied. Paste it into your email."
    }

    private func openMail(_ contact: CrmContact?) {
        keep()
        guard let contact, let url = CrmDrafts.mailto(to: contact.email, subject: subject, body: messageText) else { return }
        openURL(url)
        status = "Opening your mail app. After you send the email, choose Log as sent."
    }

    private func discard() {
        do {
            try store.saveDraft(nil, for: contactId)
            dismiss()
            screen.say("Draft discarded.")
        } catch {
            self.error = message(error)
        }
    }

    private func logSent() {
        do {
            try store.save(CrmActivity(contactId: contactId, kind: "Email", date: CrmRules.localDay(), note: "Sent: \(subject.trimmed)"), in: \.activities)
        } catch {
            self.error = message(error)
            return
        }
        dismiss()
        var cleared = true
        do { try store.saveDraft(nil, for: contactId) } catch { cleared = false }
        screen.open(contact: contactId)
        screen.say(cleared ? "Email logged in conversation history. The draft was cleared."
            : "Email logged in conversation history. The draft could not be cleared; discard it from the contact.")
    }
}
