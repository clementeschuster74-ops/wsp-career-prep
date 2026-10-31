import SwiftUI

// resume-builder/app/app.js `sectionEditor`, `itemActions` and the delete-section and rename flows
// (app.js:454-620, 5600-5650): the Resume tab's first level, the open resume's sections. The web
// expands each section in place; the design prototype (design/ResumeEditor.dc.html, level 1)
// drills in instead: sections, then a section's items (`ResumeSectionView`), then an item's
// fields (`ResumeEntryView`), each pushed on the stack with the system back button.
//
// Each row is a system List row on the web's card surface: the section's title, dimmed with the
// web's eye-off mark when it's hidden. The web's eye, pencil and ⋯ buttons are the row's swipe
// actions (Hide from resume or Show in resume, Delete) and its context menu (Rename section, Hide
// or Show, Delete section). The web's drag to reorder is the system Edit mode and, on the Mac,
// dragging a row; the contact section stays first, as the web keeps it.

struct ResumeOutlineView: View {
    @State private var library = ResumeLibrary.shared
    @State private var renaming: String?
    @State private var sectionTitle = ""
    @State private var deleting: String?
    @State private var adding = false
    #if os(iOS)
    @State private var editMode: EditMode = .inactive
    #endif
    /// The section just added, opened as the web focuses it.
    @State private var added: String?
    /// The web's SKIP_SECTION_DELETE_KEY.
    @AppStorage("ai-resume-builder:skip-section-delete-confirmation:v1") private var skipSectionDelete = false
    @Environment(\.resumeReport) private var report

    /// Explicit, because the private state above would make the memberwise init file-private.
    init() {}

    var body: some View {
        let sections = library.current?["sections"]?.items ?? []
        List {
            Section {
                ForEach(sections, id: \.nodeID) { section in
                    NavigationLink {
                        ResumeSectionView(sectionID: section.nodeID)
                    } label: {
                        ResumeRowLabel(
                            title: ResumeNodes.label(section, maxLength: .max),
                            detail: Self.contents(section),
                            hidden: ResumeTree.editorHidden(section))
                    }
                    .listRowBackground(Color.card)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) { askDelete(section.nodeID) } label: { Label("Delete", icon: "lucide.trash") }
                        ResumeNodes.visibilityButton(section) { toggle(section.nodeID) }
                    }
                    .contextMenu {
                        Button {
                            library.endTextEdit()
                            sectionTitle = section.text("title")
                            renaming = section.nodeID
                        } label: {
                            Label("Rename section", icon: "web.rb-rename")
                        }
                        ResumeNodes.visibilityButton(section) { toggle(section.nodeID) }
                        Button(role: .destructive) { askDelete(section.nodeID) } label: { Label("Delete section", icon: "lucide.trash") }
                    }
                    .moveDisabled(section.nodeType == "personal")
                }
                .onMove { from, to in ResumeNodes.move(sections, from: from, to: to, report: report) }
                Button {
                    library.endTextEdit()
                    adding = true
                } label: { ResumeAddLabel(title: "Add section") }
                .buttonStyle(.plain)
                .listRowBackground(Color.card)
            } header: {
                #if os(iOS)
                ResumeHeading(title: "Sections", action: (editMode.isEditing ? "Done" : "Edit", {
                    withAnimation { editMode = editMode.isEditing ? .inactive : .active }
                }))
                #else
                ResumeHeading(title: "Sections")
                #endif
            }
        }
        #if os(iOS)
        .environment(\.editMode, $editMode)
        .listSectionSpacing(Space.loose)
        #endif
        .scrollContentBackground(.hidden)
        .background(.page)
        .sheet(isPresented: $adding) {
            ResumeAddSectionSheet { added = $0 }
        }
        .navigationDestination(item: $added) { id in ResumeSectionView(sectionID: id) }
        .alert("Rename section", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Section title", text: $sectionTitle)
            Button("Cancel", role: .cancel) {}
            Button("Done") { rename() }
        }
        .sheet(isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            // The web's delete-section dialog (index.html:757-763).
            ResumeConfirmSheet(
                "Delete this section?",
                message: "This removes the section and everything in it. You can undo this until you switch resumes.",
                toggle: "Don’t ask again when deleting sections",
                confirm: "Delete section",
                destructive: true
            ) { dontAsk in
                if dontAsk { skipSectionDelete = true }
                if let id = deleting { delete(id) }
                deleting = nil
            }
        }
    }

    /// What a section holds, from its own data (the polish pass): the person's name for the
    /// contact section, the row labels for a list of rows, else the first item's name up to its
    /// first comma and "+n" for the rest.
    static func contents(_ section: JSONValue) -> String {
        let entries = section["entries"]?.items ?? []
        switch section.nodeType {
        case "personal":
            return ResumePageSketch.clean(entries.first?.text("name") ?? "")
        case "skills":
            let labels = entries.map { ResumePageSketch.clean($0.text("label")) }.filter { !$0.isEmpty }
            return labels.isEmpty ? ResumePageSketch.clean(entries.first?.text("value") ?? "") : labels.joined(separator: ", ")
        default:
            guard let first = entries.first else { return "" }
            let name = ResumePageSketch.clean(first.text("organization")).split(separator: ",").first.map(String.init) ?? ""
            guard !name.isEmpty else { return "" }
            return entries.count > 1 ? "\(name) +\(entries.count - 1)" : name
        }
    }

    private func askDelete(_ id: String) {
        if skipSectionDelete { delete(id) } else { deleting = id }
    }

    private func delete(_ id: String) {
        do {
            try library.remove(id)
            report("Section deleted. You can undo this until you switch resumes.")
        } catch {
            report(error.localizedDescription)
        }
    }

    private func toggle(_ id: String) {
        do { try library.toggleHidden(id) } catch { report(error.localizedDescription) }
    }

    private func rename() {
        guard let id = renaming else { return }
        do {
            try library.setField(id, "title", sectionTitle)
            library.endTextEdit()
        } catch {
            report(error.localizedDescription)
        }
    }
}

// MARK: - Shared pieces

/// A row's title, dimmed with the web's eye-off mark when it's hidden from the resume, and an
/// optional second line (an item's role and dates).
struct ResumeRowLabel: View {
    let title: String
    var detail = ""
    let hidden: Bool

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: Space.hair) {
                Text(verbatim: title)
                    .textStyle(.title)
                    .foregroundStyle(hidden ? Color.muted : Color.inkStrong)
                if !detail.isEmpty {
                    Text(verbatim: detail)
                        .textStyle(.callout)
                        .foregroundStyle(.muted)
                }
            }
            if hidden {
                Image(icon: "web.rb-eye-off")
                    .font(.system(size: 15))
                    .foregroundStyle(.iconMuted)
            }
        }
        .padding(.vertical, Space.tight)
        .accessibilityElement(children: .combine)
        .accessibilityValue(hidden ? Text("Hidden from resume") : Text(verbatim: ""))
    }
}

/// The web's rules for naming items and moving them in their list (app.js `editorNodeLabel`,
/// `itemVisibility`, `moveNode`).
@MainActor enum ResumeNodes {
    /// `isBulletGuide`: a bullet that is only underscores or backticks, a guide to fill in.
    static func isGuide(_ text: String) -> Bool {
        let compact = text.filter { !$0.isWhitespace }
        return compact.count >= 3 && compact.allSatisfy { $0 == "_" || $0 == "`" }
    }

    /// `editorNodeLabel`: what an item is called in menus and rows, cut to `maxLength`.
    static func label(_ node: JSONValue, maxLength: Int = 80) -> String {
        let text = node.text("text")
        if node.nodeType == "bullet", text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isGuide(text) {
            return "New bullet"
        }
        if node.nodeType == "labeled", node.text("label").isEmpty, node.text("value").isEmpty { return "New label" }
        let first = ["organization", "title", "label", "name", "role", "text", "value"]
            .map { node.text($0) }
            .first { !$0.isEmpty }
        let fallback = node.nodeType == "bullet" ? "Empty bullet" : node.nodeType.isEmpty ? "item" : node.nodeType
        let label = ResumePageSketch.clean(first ?? fallback)
        guard label.count > maxLength else { return label }
        return String(label.prefix(maxLength - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }

    /// Hide from resume / Show in resume, as a swipe action or menu item.
    static func visibilityButton(_ node: JSONValue, action: @escaping () -> Void) -> some View {
        let hidden = ResumeTree.editorHidden(node)
        // The web's icon follows the item's state (app.js `itemVisibility`): eye-off when hidden, a bullet's own eye otherwise.
        let icon = hidden ? "web.rb-eye-off" : node.nodeType == "bullet" ? "web.rb-bullet-hide" : "web.rb-eye"
        return Button(action: action) { Label(hidden ? "Show in resume" : "Hide from resume", icon: icon) }
            .tint(.muted)
    }

    /// A List `onMove` within one list, as the web's `moveNode`.
    static func move(_ items: [JSONValue], from: IndexSet, to: Int, report: @MainActor (String) -> Void) {
        guard let source = from.first, items.indices.contains(source) else { return }
        let destination = to > source ? to - 1 : to
        do {
            try ResumeLibrary.shared.move(items[source].nodeID, to: destination)
        } catch {
            report(error.localizedDescription)
        }
    }
}
