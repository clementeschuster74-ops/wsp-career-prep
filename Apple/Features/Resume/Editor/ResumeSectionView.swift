import SwiftUI

// resume-builder/app/app.js `sectionEditor`, `personalEditor` and the item rows (app.js:556-604):
// the Resume tab's second level, one section. Contact information is its fields; every other
// section lists its items (jobs, schools, transaction groups or rows), each opening its fields
// (`ResumeEntryView`), with the web's add button under them ("Add experience", "Add school",
// "Add labeled row"), which adds the item and opens it as the web does.
//
// An item row shows what the design prototype's level 2 shows (design/ResumeEditor.dc.html): the
// item's name, then its role or degree and dates. The web's eye and ⋯ are the row's swipe actions
// (Hide from resume or Show in resume, Delete) and context menu (Hide or Show, Delete item);
// deleting has no question, as on the web, and Undo brings it back. Reorder is Edit mode, or
// dragging on the Mac.

struct ResumeSectionView: View {
    let sectionID: String

    @State private var library = ResumeLibrary.shared
    /// The item just added, opened as the web opens it.
    @State private var added: String?
    @State private var moving: String?
    @Environment(\.resumeReport) private var report
    @Environment(\.resumeOpened) private var opened
    @Environment(\.dismiss) private var dismiss

    /// Explicit, because the private state above would make the memberwise init file-private.
    init(sectionID: String) {
        self.sectionID = sectionID
    }

    var body: some View {
        let section = library.current.flatMap { ResumeTree.node($0, sectionID) }
        SwiftUI.Group {
            if let section {
                if section.nodeType == "personal" {
                    ResumePersonalForm(section: section)
                } else {
                    items(section)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(.page)
        .navigationTitle(section.map { ResumeNodes.label($0, maxLength: .max) } ?? "")
        .onAppear { opened(sectionID) }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        // Undo or a delete elsewhere took the section away: back to the sections.
        .onChange(of: section == nil) { _, gone in if gone { dismiss() } }
        .navigationDestination(item: $added) { id in ResumeEntryView(entryID: id) }
        .sheet(isPresented: Binding(get: { moving != nil }, set: { if !$0 { moving = nil } })) {
            if let moving { ResumeMoveSheet(nodeID: moving) }
        }
    }

    private func items(_ section: JSONValue) -> some View {
        let entries = section["entries"]?.items ?? []
        return List {
            Section {
                if entries.isEmpty {
                    Text("No entries yet.")
                        .font(.inter(.regular, size: 15, relativeTo: .body))
                        .foregroundStyle(.muted)
                        .listRowBackground(Color.card)
                }
                ForEach(entries, id: \.nodeID) { entry in
                    NavigationLink {
                        ResumeEntryView(entryID: entry.nodeID)
                    } label: {
                        ResumeRowLabel(title: Self.title(entry), detail: Self.detail(entry), hidden: entry.isHidden)
                    }
                    .listRowBackground(Color.card)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) { remove(entry.nodeID) } label: { Label("Delete", icon: "lucide.trash") }
                        ResumeNodes.visibilityButton(entry) { toggle(entry.nodeID) }
                    }
                    .contextMenu {
                        ResumeNodes.visibilityButton(entry) { toggle(entry.nodeID) }
                        if !ResumeNodes.moveTargets(library.current ?? .null, entry.nodeID).isEmpty {
                            Button {
                                library.endTextEdit()
                                moving = entry.nodeID
                            } label: { Label(ResumeMoveSheet.menuLabel(entry), icon: "lucide.arrow-right") }
                        }
                        Button(role: .destructive) { remove(entry.nodeID) } label: { Label("Delete item", icon: "lucide.trash") }
                    }
                }
                .onMove { from, to in ResumeNodes.move(entries, from: from, to: to, report: report) }
            } header: {
                #if os(iOS)
                if !entries.isEmpty {
                    HStack {
                        Spacer()
                        EditButton()
                            .font(.inter(.medium, size: 16, relativeTo: .body))
                            .textCase(nil)
                    }
                }
                #endif
            }
            if let label = Self.addLabel(section) {
                Section {
                    Button { add() } label: { Label(label, icon: "lucide.plus") }
                        .font(.inter(.medium, size: 16, relativeTo: .body))
                        .foregroundStyle(.ink)
                        .listRowBackground(Color.card)
                }
            }
        }
    }

    /// The web's add button for the section's kind.
    static func addLabel(_ section: JSONValue) -> String? {
        ["experience": "Add experience", "education": "Add school", "skills": "Add labeled row"][section.nodeType]
    }

    /// The web's disclosure label: the organization, or "New experience" / "New education entry".
    static func title(_ entry: JSONValue) -> String {
        switch entry.nodeType {
        case "experience": entry.text("organization").isEmpty ? "New experience" : ResumePageSketch.clean(entry.text("organization"))
        case "education": entry.text("organization").isEmpty ? "New education entry" : ResumePageSketch.clean(entry.text("organization"))
        case "labeled", "detail":
            [entry.text("label"), entry.text("value")].map(ResumePageSketch.clean).first { !$0.isEmpty }
                ?? (entry.nodeType == "labeled" ? "New label" : "New detail")
        default: ResumeNodes.label(entry)
        }
    }

    /// The prototype's second line: role or degree and dates, or a row's description.
    static func detail(_ entry: JSONValue) -> String {
        switch entry.nodeType {
        case "experience", "education":
            [entry.text(entry.nodeType == "experience" ? "role" : "degree"), entry.text("date")]
                .map(ResumePageSketch.clean).filter { !$0.isEmpty }.joined(separator: " · ")
        case "labeled": entry.text("label").isEmpty ? "" : ResumePageSketch.clean(entry.text("value"))
        default: ""
        }
    }

    private func add() {
        do { added = try library.addEntry(to: sectionID) } catch { report(error.localizedDescription) }
    }

    private func remove(_ id: String) {
        do { try library.remove(id) } catch { report(error.localizedDescription) }
    }

    private func toggle(_ id: String) {
        do { try library.toggleHidden(id) } catch { report(error.localizedDescription) }
    }
}

/// `personalEditor`: each contact entry's six fields, headed "Contact details N" with its own
/// Hide or Show when there is more than one.
private struct ResumePersonalForm: View {
    let section: JSONValue

    @State private var library = ResumeLibrary.shared
    @Environment(\.resumeReport) private var report

    var body: some View {
        let entries = section["entries"]?.items ?? []
        Form {
            ForEach(Array(entries.enumerated()), id: \.element.nodeID) { index, entry in
                Section {
                    ResumeTextRow(nodeID: entry.nodeID, field: "name", label: "Full name", kind: .name)
                    ResumeTextRow(nodeID: entry.nodeID, field: "email", label: "Email", kind: .email)
                    ResumeTextRow(nodeID: entry.nodeID, field: "phone", label: "Phone", kind: .phone)
                    ResumeTextRow(nodeID: entry.nodeID, field: "address", label: "Address", kind: .address)
                    ResumeTextRow(nodeID: entry.nodeID, field: "website", label: "LinkedIn / website", placeholder: "Your profile URL", kind: .url)
                    ResumeTextRow(nodeID: entry.nodeID, field: "workPreferences", label: "Preferences", placeholder: "Optional")
                } header: {
                    if entries.count > 1 {
                        HStack {
                            Text("Contact details \(index + 1)")
                            Spacer()
                            ResumeNodes.visibilityButton(entry) {
                                do { try library.toggleHidden(entry.nodeID) } catch { report(error.localizedDescription) }
                            }
                            .labelStyle(.iconOnly)
                        }
                    }
                }
                .listRowBackground(Color.card)
                .opacity(entry.isHidden ? 0.6 : 1)
            }
        }
    }
}
