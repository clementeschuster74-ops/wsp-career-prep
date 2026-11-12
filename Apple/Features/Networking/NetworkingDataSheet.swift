import SwiftUI
import Observation
import UniformTypeIdentifiers

// resume-builder/app/crm.mjs `dataDialog`, `mappingForm`, `importPreview`, the restore review in the
// file `change` handler, `commit-import` and `commit-restore`: Manage data. Download a backup of
// every record (archived too), export the contacts as CSV, import contacts from a CSV (choose the
// file, map its columns, review every row, then add), and restore a backup. The files come and go
// through the system's file importer and exporter, so Files, iCloud Drive and other apps all work.
//
// The web's rules are kept: a file over 5 MB is refused before it is read, an import never replaces
// an existing contact and shows what it will do first, and a restore says it replaces every
// Networking record (resumes, saved jobs and Coach chats are untouched), offers to download the
// current records first, and waits for a confirmation. Nothing changes until the last step.

/// A text file for the system's exporter: the backup's JSON or the contacts' CSV.
struct CrmFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }

    var text: String

    init(_ text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

struct CrmDataSheet: View {
    let screen: CrmScreen

    private let store = CrmStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var path: [Step] = []
    @State private var picking: Pick?
    /// What the file being read is for; `picking` is already cleared when the importer answers.
    @State private var chosen: Pick = .csv
    @State private var exporting: Export?
    @State private var error = ""
    /// The import or restore in progress, shared with the pushed steps (a pushed step doesn't
    /// redraw for the sheet's own `@State`).
    @State private var flow = Flow()

    @MainActor @Observable final class Flow {
        var table: CrmCsv.Table?
        var mapping: [String: Int] = [:]
        var plan: CrmCsv.Plan?
        var backup: (text: String, data: CrmData)?
        var confirming = false
    }

    private enum Step: Hashable { case mapping, review, restore }
    private enum Pick { case csv, backup }
    private enum Export { case backup, csv }

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                Section {
                    Button { exporting = .backup } label: { Label("Download backup", icon: "lucide.download") }
                        .accessibilityHint("Back up all Networking records, including archived items. Resumes, jobs and Coach chats are separate.")
                    Button { exporting = .csv } label: { Label("Export contacts CSV", icon: "lucide.download") }
                } header: {
                    Text("Export")
                }
                Section {
                    Button { picking = .csv; chosen = .csv } label: { Label("Choose CSV file", icon: "lucide.upload") }
                        .disabled(!store.error.isEmpty)
                        .accessibilityHint("Review a CSV before adding contacts. Existing contacts stay.")
                } header: {
                    Text("Import contacts")
                }
                Section {
                    Button { picking = .backup; chosen = .backup } label: { Label("Choose backup file", icon: "lucide.upload") }
                } header: {
                    Text("Restore backup")
                } footer: {
                    Text("Replaces all Networking records. Download a backup first.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(.page)
            .navigationTitle("Manage data")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { SheetClose { dismiss() } }
            .navigationDestination(for: Step.self) { step in
                Group {
                    switch step {
                    case .mapping: mappingForm
                    case .review: review
                    case .restore: restoreReview
                    }
                }
                .plainBack()
            }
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
        .fileImporter(isPresented: Binding(get: { picking != nil }, set: { if !$0 { picking = nil } }),
                      allowedContentTypes: picking == .backup ? [.json, .plainText] : [.commaSeparatedText, .plainText]) { result in
            load(result)
        }
        .fileExporter(isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } }),
                      document: CrmFile(exportText),
                      contentType: exporting == .csv ? .commaSeparatedText : .json,
                      defaultFilename: exporting == .csv ? "crm-contacts-\(CrmRules.localDay())" : "recruiting-crm-\(CrmRules.localDay())") { result in
            if case .failure(let failure) = result { error = failure.localizedDescription }
        }
    }

    /// What the exporter writes; empty while nothing is being exported.
    private var exportText: String {
        switch exporting {
        case .csv: CrmCsv.export(store.data)
        case .backup: store.raw ?? CrmRules.encoded(store.data)
        case nil: ""
        }
    }

    // MARK: Reading a file

    /// Reads the chosen file as the web does: refused above 5 MB before it is read, then its text.
    private func load(_ result: Result<URL, Error>) {
        let kind = chosen
        error = ""
        do {
            let url = try result.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= CrmRules.limitBytes else {
                throw CrmError("Choose a file smaller than 5 MB.")
            }
            let text = String(decoding: try Data(contentsOf: url), as: UTF8.self)
            if kind == .csv {
                let parsed = try CrmCsv.parse(text)
                flow.table = parsed
                flow.mapping = CrmCsv.guessMapping(parsed)
                path = [.mapping]
            } else {
                let data = try CrmRules.parse(text)
                flow.backup = (text, data)
                flow.confirming = false
                path = [.restore]
            }
        } catch {
            self.error = (error as? CrmError)?.message ?? error.localizedDescription
        }
    }

    // MARK: Import

    private var mappingForm: some View {
        Form {
            Section {
                ForEach(CrmCsv.fields, id: \.self) { field in
                    SelectRow(
                        title: label(field),
                        selection: Binding(get: { flow.mapping[field] ?? -1 }, set: { flow.mapping[field] = $0 }),
                        options: [(-1, "Skip this field")] + (flow.table?.headers ?? []).enumerated().map { ($0.offset, $0.element) })
                }
            } footer: {
                let count = flow.table?.rows.count ?? 0
                Text("\(count) row\(count == 1 ? "" : "s") found. Map Name and any other fields you want to import.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(.page)
        .navigationTitle("Map columns")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Preview import") { preview() } }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    private func label(_ field: String) -> String {
        field == "name" ? "Name" : field == "linkedin" ? "Profile URL" : field.prefix(1).uppercased() + field.dropFirst()
    }

    private func preview() {
        guard let table = flow.table else { return }
        do {
            flow.plan = try CrmCsv.preview(table, mapping: flow.mapping, into: store.data)
            error = ""
            path.append(.review)
        } catch {
            self.error = (error as? CrmError)?.message ?? error.localizedDescription
        }
    }

    @ViewBuilder private var review: some View {
        if let plan = flow.plan {
            let skipped = plan.rows.count - plan.added
            List {
                Section {
                    // The web's `.crm-form-hint`.
                    Text("\(plan.added) contact\(plan.added == 1 ? "" : "s") to add. \(skipped) duplicate\(skipped == 1 ? "" : "s") skipped. Duplicate email addresses, or matching names and firms without email, keep the existing contact. No existing records will be replaced.")
                        .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                }
                Section {
                    ForEach(plan.rows.prefix(50), id: \.row) { row in
                        LabeledContent {
                            Text(row.result).foregroundStyle(row.result == "Add contact" ? Color.brand : Color.muted)
                        } label: {
                            VStack(alignment: .leading) {
                                Text("Row \(row.row)").font(.inter(.regular, size: 12, relativeTo: .caption)).foregroundStyle(.muted)
                                Text(row.name.isEmpty ? "(No name)" : row.name)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text("Import preview")
                } footer: {
                    if plan.rows.count > 50 { Text("Preview shows the first 50 rows. Every row was validated.") }
                }
            }
            .scrollContentBackground(.hidden)
            .background(.page)
            .navigationTitle("Review import")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add \(plan.added) contact\(plan.added == 1 ? "" : "s")") { commit(plan) }.disabled(plan.added == 0)
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
    }

    private func commit(_ plan: CrmCsv.Plan) {
        do {
            try store.commit(plan)
            dismiss()
            screen.show(.contacts)
            screen.say("\(plan.added) contact\(plan.added == 1 ? "" : "s") added. Existing contacts kept.")
        } catch {
            self.error = (error as? CrmError)?.message ?? error.localizedDescription
        }
    }

    // MARK: Restore

    @ViewBuilder private var restoreReview: some View {
        if let backup = flow.backup {
            let data = backup.data
            Form {
                Section {
                    Text("This backup contains \(data.contacts.count) \(data.contacts.count == 1 ? "contact" : "contacts"), \(data.firms.count) \(data.firms.count == 1 ? "firm" : "firms"), \(data.activities.count) \(data.activities.count == 1 ? "activity" : "activities") and \(data.tasks.count) \(data.tasks.count == 1 ? "follow-up" : "follow-ups").")
                    Text("Restoring replaces all current CRM records. Resumes, saved jobs and Coach chats remain unchanged.")
                }
                Section {
                    Button { exporting = .backup } label: { Label("Download current CRM first", icon: "lucide.download") }
                    Button("Restore CRM backup", role: .destructive) { flow.confirming = true }
                }
            }
            .scrollContentBackground(.hidden)
            .background(.page)
            // The web's "Replace my CRM records with this backup." checkbox, as the system's confirmation.
            .confirmationDialog("Replace my CRM records with this backup?", isPresented: Binding(get: { flow.confirming }, set: { flow.confirming = $0 }), titleVisibility: .visible) {
                Button("Replace my CRM records", role: .destructive) { restore(backup.text) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Resumes, saved jobs and Coach chats remain unchanged.")
            }
            .navigationTitle("Review restore")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
    }

    private func restore(_ text: String) {
        do {
            try store.restore(text)
            dismiss()
            screen.show(.contacts)
            screen.say("CRM backup restored. Resume data was not changed.")
        } catch {
            self.error = (error as? CrmError)?.message ?? error.localizedDescription
        }
    }
}
