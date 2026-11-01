import SwiftUI

// resume-builder/app/crm.mjs `renderDetail` and `taskMarkup`: a record's page. A contact shows how
// to reach them, notes, follow-ups, conversation history (with Draft email and Log activity) and
// the recruiting links (resume and saved job); a firm its website, notes and the people at it; a
// follow-up its date, its contact and Mark complete. Edit and Archive/Restore are the bar's. The
// web's "Back to list" is the system back button (iPhone); beside the list (iPad, Mac) the page
// shows its own heading, which the navigation bar then can't carry.
//
// The web pages the history (50 at a time, "Show older activity") and follow-ups (30, "Show more
// follow-ups"); a lazy list shows them all. Recruiting links open the native Resume Builder: the
// linked resume in its editor, and Tailor a resume (when a resume is linked) in the job sheet.

struct CrmDetailView: View {
    let section: CrmSection
    let id: String
    let screen: CrmScreen
    /// iPad and Mac: the page names its record itself; on iPhone the navigation bar does.
    let showsHeading: Bool

    var body: some View {
        switch section {
        case .contacts: CrmContactDetail(id: id, screen: screen, showsHeading: showsHeading)
        case .firms: CrmFirmDetail(id: id, screen: screen, showsHeading: showsHeading)
        case .tasks: CrmFollowUpDetail(id: id, screen: screen, showsHeading: showsHeading)
        }
    }
}

// MARK: - Pieces

private struct CrmHeading: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.inter(.semibold, size: 24, relativeTo: .title2)).foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
            if !subtitle.isEmpty {
                Text(subtitle).font(.inter(.regular, size: 15, relativeTo: .subheadline)).foregroundStyle(.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .listRowBackground(Color.clear)
    }
}

/// The note the web shows as `.crm-note`: the student's own text, line breaks kept.
private struct CrmNote: View {
    let text: String

    var body: some View {
        Text(verbatim: text).font(.inter(.regular, size: 15, relativeTo: .body)).foregroundStyle(.ink).textSelection(.enabled)
    }
}

private func webURL(_ text: String) -> URL? {
    (try? CrmRules.safeWebLink(text)).flatMap { URL(string: $0) }
}

private struct CrmUnavailable: View {
    var body: some View {
        EmptyState("This record is no longer available", message: "Choose another from the list.") {
            Image(icon: "lucide.circle-alert").font(.system(size: 32)).foregroundStyle(.muted)
        }
    }
}

/// Edit and Archive/Restore, which the web has in the detail header.
private struct CrmDetailBar: ToolbarContent {
    let archived: Bool
    let enabled: Bool
    let edit: () -> Void
    let archive: () -> Void

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button("Edit", action: edit).disabled(!enabled)
            Button(archived ? "Restore" : "Archive", action: archive).disabled(!enabled)
        }
        .sharedBackgroundVisibility(.hidden)
    }
}

// MARK: - Contact

private struct CrmContactDetail: View {
    let id: String
    let screen: CrmScreen
    let showsHeading: Bool

    private let store = CrmStore.shared
    @State private var library = ResumeLibrary.shared
    @State private var jobs = ResumeSavedJobs.shared
    @State private var editingResume = false
    @State private var tailoring: String?
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let contact = store.contact(id) {
            page(contact)
        } else {
            CrmUnavailable()
        }
    }

    private func page(_ contact: CrmContact) -> some View {
        let tasks = CrmLogic.followUps(of: id, store.data)
        let history = CrmLogic.history(of: id, store.data)
        let firm = contact.firmId.isEmpty ? "" : CrmLogic.firmName(contact.firmId, store.data)
        let subtitle = [contact.role, firm].filter { !$0.isEmpty }.joined(separator: " · ")
        let draft = store.draft(for: id)
        return List {
            if showsHeading {
                Section { CrmHeading(title: contact.name, subtitle: subtitle.isEmpty ? "Contact" : subtitle) }
            } else if !subtitle.isEmpty {
                Section { CrmHeading(title: subtitle, subtitle: "") }
            }
            Section {
                LabeledContent("Relationship") {
                    Text(contact.archived ? "\(contact.status) · Archived" : contact.status).foregroundStyle(.brand)
                }
                if !contact.email.isEmpty {
                    LabeledContent("Email") {
                        if let url = URL(string: "mailto:\(contact.email.addingPercentEncoding(withAllowedCharacters: .urlUserAllowed) ?? contact.email)") {
                            Link(contact.email, destination: url)
                        } else {
                            Text(contact.email)
                        }
                    }
                }
                if !contact.phone.isEmpty { LabeledContent("Phone") { Text(contact.phone).textSelection(.enabled) } }
                if let url = webURL(contact.linkedin) {
                    LabeledContent("Profile") { Link("Open profile", destination: url) }
                }
            }
            if !contact.notes.isEmpty {
                Section("Notes") { CrmNote(text: contact.notes) }
            }
            Section("Follow-ups") {
                if !contact.archived {
                    Button { screen.present(.followUp(id: "", contactId: id), in: store) } label: { Label("Add follow-up", icon: "lucide.plus") }
                }
                ForEach(tasks) { task in followUpRow(task, contact: contact) }
                if tasks.isEmpty { Text("No next step scheduled.").font(.inter(.regular, size: 14, relativeTo: .subheadline)).foregroundStyle(.muted) }
            }
            Section("Conversation history") {
                if !contact.archived {
                    Button { screen.present(.draft(contactId: id), in: store) } label: {
                        Label(draft == nil ? "Draft email" : "Edit draft", systemImage: "envelope")
                    }
                    .disabled(contact.email.isEmpty)
                    if contact.email.isEmpty {
                        Text("Add an email address to draft an email.").font(.inter(.regular, size: 14, relativeTo: .subheadline)).foregroundStyle(.muted)
                    }
                    Button { screen.present(.activity(id: "", contactId: id), in: store) } label: { Label("Log activity", icon: "lucide.plus") }
                }
                ForEach(history) { activity in activityRow(activity) }
                if history.isEmpty {
                    Text("Log a message, meeting, or note to keep the context.")
                        .font(.inter(.regular, size: 14, relativeTo: .subheadline)).foregroundStyle(.muted)
                }
            }
            recruitingLinks(contact)
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #else
        .listStyle(.inset)
        #endif
        .scrollContentBackground(.hidden)
        .background(.page)
        #if os(iOS)
        .navigationTitle(showsHeading ? "Networking" : contact.name)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            CrmDetailBar(archived: contact.archived, enabled: store.error.isEmpty) {
                screen.present(.contact(id: id, firmId: ""), in: store)
            } archive: {
                screen.archive(id, !contact.archived, in: \.contacts, store: store)
            }
        }
        .task { library.open() }
        .sheet(isPresented: Binding(get: { tailoring != nil }, set: { if !$0 { tailoring = nil } })) {
            if let resumeID = tailoring {
                ResumeJobsSheet(resumeID: resumeID) { message in
                    screen.say(message)
                    editingResume = true
                }
            }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $editingResume) { ResumeEditorView(onClose: { editingResume = false }) }
        #else
        .sheet(isPresented: $editingResume) { ResumeEditorView(onClose: { editingResume = false }) }
        #endif
    }

    private func followUpRow(_ task: CrmFollowUp, contact: CrmContact) -> some View {
        let state = CrmLogic.dateState(task)
        let due = CrmLogic.isActive(task, store.data) && CrmLogic.isDue(task) && !contact.email.isEmpty
        return HStack(spacing: 8) {
            Button { screen.present(.followUp(id: task.id, contactId: id), in: store) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title).font(.inter(.semibold, size: 16, relativeTo: .body)).foregroundStyle(.ink)
                    Text(state).font(.inter(.medium, size: 13, relativeTo: .footnote))
                        .foregroundStyle(state == "Overdue" ? Color.weak : Color.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edits this follow-up")
            Button { screen.toggle(task, store: store) } label: {
                Image(icon: task.completedAt.isEmpty ? "lucide.check" : "lucide.rotate-ccw")
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .tint(.brand)
            .accessibilityLabel("\(task.completedAt.isEmpty ? "Complete" : "Reopen") follow-up: \(task.title)")
        }
        .frame(minHeight: 44)
        .swipeActions(edge: .leading) {
            if due {
                Button { screen.present(.draft(contactId: id), in: store) } label: { Label("Draft email", systemImage: "envelope") }.tint(.brand)
            }
        }
    }

    private func activityRow(_ activity: CrmActivity) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { screen.present(.activity(id: activity.id, contactId: id), in: store) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(activity.kind).font(.inter(.semibold, size: 15, relativeTo: .body)).foregroundStyle(.ink)
                        Spacer(minLength: 8)
                        Text(CrmLogic.dayLabel(activity.date)).font(.inter(.regular, size: 13, relativeTo: .footnote)).foregroundStyle(.muted)
                    }
                    CrmNote(text: activity.note)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edits this activity")
            if let gmail = activity.gmail,
               let account = gmail.account.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
               let url = URL(string: "https://mail.google.com/mail/?authuser=\(account)#all/\(gmail.threadId)") {
                Link("Open in Gmail", destination: url).font(.inter(.medium, size: 14, relativeTo: .subheadline))
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder private func recruitingLinks(_ contact: CrmContact) -> some View {
        let resume = library.resume(contact.resumeId)
        let job = jobs.jobs.first { $0.nodeID == contact.jobId }
        Section("Recruiting links") {
            if let resume {
                Button {
                    try? library.activate(resume.nodeID)
                    editingResume = true
                } label: {
                    LabeledContent("Resume") { Text(resume.text("title")).foregroundStyle(.brand) }
                }
                .accessibilityHint("Opens this resume in the Resume Builder")
            } else {
                LabeledContent("Resume") {
                    Text(contact.resumeId.isEmpty ? "No resume linked." : "Linked resume is no longer available.").foregroundStyle(.muted)
                }
            }
            if let job {
                VStack(alignment: .leading, spacing: 2) {
                    Text(job.text("role")).font(.inter(.semibold, size: 16, relativeTo: .body))
                    Text("\(job.text("company")) · \(jobs.stage(job.nodeID))").font(.inter(.regular, size: 14, relativeTo: .subheadline)).foregroundStyle(.muted)
                }
                .accessibilityElement(children: .combine)
                if let resume {
                    Button("Tailor a resume") { tailoring = resume.nodeID }
                }
            } else {
                LabeledContent("Saved job") {
                    Text(contact.jobId.isEmpty ? "No saved job linked." : "Linked job is no longer available.").foregroundStyle(.muted)
                }
            }
            Button("Edit links") { screen.present(.contact(id: id, firmId: ""), in: store) }.disabled(!store.error.isEmpty || contact.archived)
        }
    }
}

// MARK: - Firm

private struct CrmFirmDetail: View {
    let id: String
    let screen: CrmScreen
    let showsHeading: Bool

    private let store = CrmStore.shared

    var body: some View {
        if let firm = store.firm(id) {
            page(firm)
        } else {
            CrmUnavailable()
        }
    }

    private func page(_ firm: CrmFirm) -> some View {
        let people = store.data.contacts.filter { $0.firmId == id && !$0.archived }
        return List {
            if showsHeading { Section { CrmHeading(title: firm.name, subtitle: firm.type) } }
            Section {
                if !showsHeading { LabeledContent("Type") { Text(firm.type).foregroundStyle(.muted) } }
                if firm.archived { Text("Archived").foregroundStyle(.muted) }
                if let url = webURL(firm.website) { Link("Visit website", destination: url) }
                if !firm.notes.isEmpty { CrmNote(text: firm.notes) }
            }
            Section("People at this firm") {
                if !firm.archived {
                    Button { screen.present(.contact(id: "", firmId: id), in: store) } label: { Label("Add contact", icon: "lucide.plus") }
                }
                ForEach(people) { person in
                    Button { screen.open(contact: person.id) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(person.name).font(.inter(.semibold, size: 16, relativeTo: .body)).foregroundStyle(.ink)
                            Text(person.role.isEmpty ? person.status : person.role).font(.inter(.regular, size: 14, relativeTo: .subheadline)).foregroundStyle(.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                if people.isEmpty { Text("Add your first connection at this firm.").font(.inter(.regular, size: 14, relativeTo: .subheadline)).foregroundStyle(.muted) }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #else
        .listStyle(.inset)
        #endif
        .scrollContentBackground(.hidden)
        .background(.page)
        #if os(iOS)
        .navigationTitle(showsHeading ? "Networking" : firm.name)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            CrmDetailBar(archived: firm.archived, enabled: store.error.isEmpty) {
                screen.present(.firm(id: id), in: store)
            } archive: {
                screen.archive(id, !firm.archived, in: \.firms, store: store)
            }
        }
    }
}

// MARK: - Follow-up

private struct CrmFollowUpDetail: View {
    let id: String
    let screen: CrmScreen
    let showsHeading: Bool

    private let store = CrmStore.shared

    var body: some View {
        if let task = store.followUp(id) {
            page(task)
        } else {
            CrmUnavailable()
        }
    }

    private func page(_ task: CrmFollowUp) -> some View {
        let contact = store.contact(task.contactId)
        let state = CrmLogic.dateState(task)
        let canDraft = CrmLogic.isActive(task, store.data) && CrmLogic.isDue(task) && contact?.email.isEmpty == false
        return List {
            if showsHeading { Section { CrmHeading(title: task.title, subtitle: CrmLogic.contactName(task.contactId, store.data)) } }
            Section {
                LabeledContent("Due") {
                    Text("\(state) · \(CrmLogic.dayLabel(task.dueDate))").foregroundStyle(state == "Overdue" ? Color.weak : Color.muted)
                        .fontWeight(state == "Overdue" ? .semibold : .regular)
                }
                if contact != nil {
                    Button("Open \(CrmLogic.contactName(task.contactId, store.data))") { screen.open(contact: task.contactId) }
                }
                if canDraft {
                    Button { screen.present(.draft(contactId: task.contactId), in: store) } label: {
                        Label(store.draft(for: task.contactId) == nil ? "Draft email" : "Edit draft", systemImage: "envelope")
                    }
                }
            }
            Section {
                if task.archived {
                    Text("Archived follow-up")
                } else {
                    Button { screen.toggle(task, store: store) } label: {
                        Label(task.completedAt.isEmpty ? "Mark complete" : "Reopen follow-up", icon: "lucide.check")
                            .frame(maxWidth: .infinity)
                    }
                    .pillButton(.primary)
                    .listRowBackground(Color.clear)
                }
            } footer: {
                Text("Completing this reminder does not send a message. Log outreach in the contact’s conversation history.")
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #else
        .listStyle(.inset)
        #endif
        .scrollContentBackground(.hidden)
        .background(.page)
        #if os(iOS)
        .navigationTitle(showsHeading ? "Networking" : task.title)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            CrmDetailBar(archived: task.archived, enabled: store.error.isEmpty) {
                screen.present(.followUp(id: id, contactId: task.contactId), in: store)
            } archive: {
                screen.archive(id, !task.archived, in: \.tasks, store: store)
            }
        }
    }
}
