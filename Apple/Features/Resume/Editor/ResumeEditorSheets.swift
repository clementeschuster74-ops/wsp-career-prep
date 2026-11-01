import SwiftUI

// resume-builder/index.html's Add section and Move dialogs (index.html:701-737, 766-777) and their
// handlers (app.js:5650-5690, 6815-6830, 7493-7509), as the design prototype's sheets
// (design/ResumeEditor.dc.html, "add section" and "move to another section"): a system Form in a
// sheet with Cancel in its bar and the web's one primary action at the foot. The web's preset
// chips are an inline single-choice Picker; its layout radio cards an inline Picker whose rows
// carry the web's descriptions; its destination select a menu Picker.

/// Add section: a preset or a custom section, its title, and (custom) what it will contain.
struct ResumeAddSectionSheet: View {
    /// Called with the new section's id.
    let onAdded: (String) -> Void

    @State private var library = ResumeLibrary.shared
    @State private var preset = "custom"
    @State private var title = ""
    @State private var layout = "experience"
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    /// `preset` opens with that preset chosen and named, as a check's Add section does.
    init(preset: String = "custom", onAdded: @escaping (String) -> Void) {
        self.onAdded = onAdded
        _preset = State(initialValue: preset)
        _title = State(initialValue: preset == "custom" ? "" : Self.presets.first { $0.id == preset }?.label ?? "")
        _layout = State(initialValue: Self.layout(for: preset))
    }

    /// The web's presets, in its order, with their labels.
    static let presets: [(id: String, label: String)] = [
        ("custom", "Custom section"), ("summary", "Summary"), ("experience", "Professional experience"),
        ("education", "Education"), ("projects", "Projects"), ("leadership", "Leadership & volunteering"),
        ("skills", "Skills & interests"), ("languages", "Languages"), ("awards", "Awards & achievements"),
        ("certifications", "Certifications"), ("publications", "Publications"), ("links", "Websites & social links"),
    ]

    /// The web's three layouts with their descriptions.
    static let layouts: [(id: String, label: String, detail: String)] = [
        ("experience", "Work & activities", "Jobs, projects or leadership. Each item has a role, dates and bullets."),
        ("education", "Education", "Schools, degrees, graduation dates and academic details."),
        ("skills", "Skills & short lists", "Named rows, such as Languages: English, Spanish."),
    ]

    /// A preset's layout (app.js `types`): work and activities unless named here.
    static func layout(for preset: String) -> String {
        ["summary": "skills", "education": "education", "skills": "skills", "languages": "skills", "awards": "skills",
         "certifications": "skills", "publications": "skills", "links": "skills"][preset] ?? "experience"
    }

    /// The line under a preset (`#section-layout-description`).
    static func description(for preset: String) -> String {
        if preset == "summary" { return "A short paragraph introducing your experience and focus." }
        return ["experience": "Each item includes an organization, role, dates and bullets.",
                "education": "Each school includes a degree, graduation date and academic details.",
                "skills": "Each row has a name and details. Add as many rows as you need."][layout(for: preset)] ?? ""
    }

    private var trimmed: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Choose a section") {
                    Picker("Choose a section", selection: $preset) {
                        ForEach(Self.presets, id: \.id) { Text($0.label).tag($0.id) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section {
                    TextField("Section title", text: $title, prompt: Text("e.g. Projects"))
                        .font(.inter(.regular, size: 16, relativeTo: .body))
                } header: {
                    Text("Section title")
                } footer: {
                    if let error { Text(error).foregroundStyle(.weak) }
                }
                if preset == "custom" {
                    Section("What will this section contain?") {
                        Picker("What will this section contain?", selection: $layout) {
                            ForEach(Self.layouts, id: \.id) { option in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(option.label)
                                    Text(option.detail).font(.footnote).foregroundStyle(.muted)
                                }
                                .tag(option.id)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                } else {
                    Section {
                        Text(Self.description(for: preset))
                            .font(.inter(.regular, size: 15, relativeTo: .body))
                            .foregroundStyle(.cardBody)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(.page)
            .navigationTitle("Add section")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close add section", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
                .sharedBackgroundVisibility(.hidden)
            }
            .safeAreaInset(edge: .bottom) {
                Button { add() } label: { Text("Add section").frame(maxWidth: .infinity) }
                    .pillButton(.primary)
                    .disabled(trimmed.isEmpty)
                    .padding(16)
                    .background(.page)
            }
            .onChange(of: preset) { old, new in
                // The preset's name fills the title unless the student typed their own.
                let previous = Self.presets.first(where: { $0.id == old })?.label ?? ""
                if trimmed.isEmpty || (old != "custom" && title == previous) {
                    title = new == "custom" ? "" : Self.presets.first(where: { $0.id == new })?.label ?? ""
                }
            }
        }
        .presentationDetents([.large])
    }

    private func add() {
        guard !trimmed.isEmpty else {
            error = "Enter a section title."
            return
        }
        let type = preset == "custom" ? layout : Self.layout(for: preset)
        do {
            let id = try library.addSection(type: type, title: String(trimmed.prefix(120)), paragraph: preset == "summary")
            dismiss()
            onAdded(id)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Move to: another section, job or group the item can go to (app.js `moveTargets`), at its end.
struct ResumeMoveSheet: View {
    let nodeID: String

    @State private var library = ResumeLibrary.shared
    @State private var destination = ""
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    init(nodeID: String) {
        self.nodeID = nodeID
    }

    var body: some View {
        let resume = library.current ?? .null
        let found = ResumeTree.find(resume, nodeID)
        let node = found?.node ?? .null
        let targets = ResumeNodes.moveTargets(resume, nodeID)
        let toJob = node.nodeType == "bullet"
        let type = destination.isEmpty ? nil : ResumeRules.moveDestination(resume, nodeID, into: destination, toJob: toJob)?.type
        NavigationStack {
            Form {
                Section {
                    Text(verbatim: "\(ResumeNodes.label(node)) — currently in \(found?.parent.map { ResumeNodes.label($0) } ?? "the resume").")
                        .font(.inter(.regular, size: 15, relativeTo: .body))
                        .foregroundStyle(.cardBody)
                    SelectRow(title: "Destination", selection: $destination,
                              options: [("", "Choose a destination…")] + targets.map { ($0.id, $0.label) })
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: Self.description(node: node, parent: found?.parent, type: type,
                                                        to: targets.first(where: { $0.id == destination })?.label ?? ""))
                        if let error { Text(error).foregroundStyle(.weak) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(.page)
            .navigationTitle(Self.title(node))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close move", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
                .sharedBackgroundVisibility(.hidden)
            }
            .safeAreaInset(edge: .bottom) {
                Button { move(toJob: toJob) } label: { Text(Self.action(node)).frame(maxWidth: .infinity) }
                    .pillButton(.primary)
                    .disabled(type == nil)
                    .padding(16)
                    .background(.page)
            }
        }
        .presentationDetents([.medium, .large])
    }

    static func title(_ node: JSONValue) -> String {
        switch node.nodeType {
        case "bullet": "Move to another job"
        case "transaction": "Move transaction group"
        case "experience", "education": "Move to another section"
        default: "Move item"
        }
    }

    static func action(_ node: JSONValue) -> String {
        node.nodeType == "bullet" ? "Move bullet" : node.nodeType == "transaction" ? "Move group" : "Move item"
    }

    /// The menu item that opens this sheet.
    static func menuLabel(_ node: JSONValue) -> String {
        switch node.nodeType {
        case "bullet": "Move to another job…"
        case "transaction": "Move group…"
        case "experience", "education": "Move to another section…"
        default: "Move to…"
        }
    }

    /// `updateMoveDescription`.
    static func description(node: JSONValue, parent: JSONValue?, type: String?, to label: String) -> String {
        let contents = node["bullets"]?.items?.count ?? 0
        let what = node.nodeType == "bullet" ? "this bullet"
            : contents > 0 ? "the whole group and all \(contents) bullet\(contents == 1 ? "" : "s")"
            : "the whole item and its contents"
        guard let type else {
            return "Choose a destination for \(what). To change its order within \(parent.map { ResumeNodes.label($0) } ?? "its list"), use Edit to drag the row."
        }
        let moved = type != node.nodeType
            ? type == "bullet" ? "this item as a bullet, keeping its label and text," : "this item as a labeled row, keeping its text,"
            : what
        return "Moves \(moved) to the end of \(label). You can undo this move."
    }

    private func move(toJob: Bool) {
        do {
            try library.transfer(nodeID, into: destination, toJob: toJob)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

extension ResumeNodes {
    /// `moveTargets`: every list the item can move into, outside its own path, named by its path
    /// ("Professional Experience / Harrowgate Partners"), hidden ones marked.
    static func moveTargets(_ resume: JSONValue, _ id: String) -> [(id: String, label: String)] {
        var owners: Set<String> = [id]
        var cursor = ResumeTree.find(resume, id)?.parent
        while let parent = cursor {
            owners.insert(parent.nodeID)
            cursor = ResumeTree.find(resume, parent.nodeID)?.parent
        }
        let toJob = ResumeTree.node(resume, id)?.nodeType == "bullet"
        var targets: [(id: String, label: String)] = []
        func visit(_ nodes: [JSONValue], _ path: [String]) {
            for node in nodes {
                let name = path + [label(node) + (node.isHidden ? " (hidden from resume)" : "")]
                if !owners.contains(node.nodeID), ResumeRules.moveDestination(resume, id, into: node.nodeID, toJob: toJob) != nil {
                    targets.append((node.nodeID, name.joined(separator: " / ")))
                }
                visit(node["entries"]?.items ?? node["details"]?.items ?? node["bullets"]?.items ?? [], name)
            }
        }
        visit(resume["sections"]?.items ?? [], [])
        return targets
    }
}
