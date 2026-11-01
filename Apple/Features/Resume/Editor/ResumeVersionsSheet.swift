import SwiftUI

// resume-builder/index.html's Version history dialog (index.html:627-637, app.js `renderVersions`,
// the version list's Restore, `saveNamedVersion`) as a sheet with a system List: the web's note,
// Save named version (the name in an alert, as Resume actions asks for it), the status line, then
// the open resume's saved versions, newest first, each with its name, when it was saved and
// Restore, which asks first and saves the current state as "Before restore".

struct ResumeVersionsSheet: View {
    @State private var library = ResumeLibrary.shared
    @State private var status: String?
    @State private var failed = false
    @State private var naming = false
    @State private var name = ""
    @State private var restoring: JSONValue?
    @Environment(\.dismiss) private var dismiss

    init() {}

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        library.endTextEdit()
                        name = ""
                        naming = true
                    } label: {
                        Label("Save named version", icon: "web.rb-menu-save-version")
                    }
                    .foregroundStyle(.ink)
                } header: {
                    Text("Autosave keeps the latest local copy. Saved versions can be restored at any time.")
                        .textCase(nil)
                } footer: {
                    if let status {
                        Text(status).foregroundStyle(failed ? Color.weak : Color.ink)
                    }
                }
                .listRowBackground(Color.card)

                Section("Saved versions") {
                    if library.versions.isEmpty {
                        Text("No saved versions.").foregroundStyle(.muted)
                    }
                    ForEach(library.versions, id: \.nodeID) { version in
                        row(version)
                    }
                }
                .listRowBackground(Color.card)
            }
            .font(.inter(.regular, size: 16, relativeTo: .body))
            .scrollContentBackground(.hidden)
            .background(.page)
            .navigationTitle("Version history")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // The web's × (index.html:629): an icon, so the inline title keeps its room.
                    Button(role: .cancel) { dismiss() } label: {
                        Label("Close version history", icon: "lucide.x")
                    }
                    .labelStyle(.iconOnly)
                }
                .sharedBackgroundVisibility(.hidden)
            }
            .onChange(of: status) { _, status in
                // The web's role="status".
                if let status { AccessibilityNotification.Announcement(status).post() }
            }
            .alert("Save named version", isPresented: $naming) {
                TextField("Version name", text: $name)
                Button("Cancel", role: .cancel) {}
                Button("Save version", action: save)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } message: {
                Text("Save a snapshot you can restore from Version history.")
            }
            .alert(
                "Restore this version?",
                isPresented: Binding(get: { restoring != nil }, set: { if !$0 { restoring = nil } }),
                presenting: restoring
            ) { version in
                Button("Restore") { restore(version) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("The current state will be saved as “Before restore”.")
            }
        }
    }

    private func row(_ version: JSONValue) -> some View {
        let label = version.text("label")
        let saved = ResumeSavedJobs.date(version.text("createdAt"))
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: label)
                    .font(.inter(.semibold, size: 16, relativeTo: .body))
                    .foregroundStyle(.ink)
                if let saved {
                    Text(saved, format: .dateTime.month().day().year().hour().minute())
                        .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                        .foregroundStyle(.muted)
                }
            }
            Spacer(minLength: 8)
            Button("Restore") { restoring = version }
                .pillButton(.quiet)
                .accessibilityLabel("Restore \(label)")
        }
    }

    private func save() {
        let label = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        guard !label.isEmpty else { return }
        do {
            try library.saveVersion(label)
            failed = false
            status = "Version added. Saving…"
        } catch {
            failed = true
            status = error.localizedDescription
        }
    }

    private func restore(_ version: JSONValue) {
        do {
            try library.restoreVersion(version.nodeID)
            failed = false
            status = "Version restored. Your previous state is saved as Before restore."
        } catch {
            failed = true
            status = "Couldn’t restore this version. Try again."
        }
    }
}
