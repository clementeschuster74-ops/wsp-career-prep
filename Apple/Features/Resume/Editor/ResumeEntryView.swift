import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

// resume-builder/app/app.js `experienceEditor`, `educationEditor`, `labeledEditor`,
// `bulletEditor` and `addBulletControls` (app.js:510-560): the Resume tab's third level, one
// item's fields as a system Form, with the web's labels, placeholders and order. A job lists its
// bullets, each typed in place, then "Add bullet" and "Add transaction experience"; a transaction
// group under a job is its own section with its heading, bullets and "Add bullet". A school lists
// its details, then "Add detail".
//
// A bullet's ⋯ menu, also its context menu, holds the web's bullet actions: Copy bullet,
// Duplicate bullet, Move into transaction experience (a bullet directly in a job), Hide from
// resume or Show in resume, Delete bullet. Its swipe actions are Hide and Delete. A bullet keeps
// its bold, italic, underline, strike and links as its text changes (`ResumeLibrary.typeBullet`);
// the format bar that sets them lands with the keyboard accessory.

struct ResumeEntryView: View {
    let entryID: String

    @State private var library = ResumeLibrary.shared
    @State private var moving: String?
    @Environment(\.resumeReport) private var report
    @Environment(\.resumeOpened) private var opened
    @Environment(\.dismiss) private var dismiss

    /// Explicit, because the private state above would make the memberwise init file-private.
    init(entryID: String) {
        self.entryID = entryID
    }

    var body: some View {
        let entry = library.current.flatMap { ResumeTree.node($0, entryID) }
        Form {
            if let entry {
                switch entry.nodeType {
                case "experience":
                    Section {
                        ResumeTextRow(nodeID: entryID, field: "organization", label: "Organization")
                        ResumeTextRow(nodeID: entryID, field: "location", label: "Location")
                        ResumeTextRow(nodeID: entryID, field: "role", label: "Role")
                        ResumeTextRow(nodeID: entryID, field: "date", label: "Date")
                    }
                    .listRowBackground(Color.card)
                    bullets(entry, title: "Bullets", experience: true)
                    ForEach(groups(entry), id: \.nodeID) { group in
                        transaction(group)
                    }
                case "transaction":
                    transaction(entry)
                case "education":
                    Section {
                        ResumeTextRow(nodeID: entryID, field: "organization", label: "School")
                        ResumeTextRow(nodeID: entryID, field: "location", label: "Location")
                        ResumeTextRow(nodeID: entryID, field: "degree", label: "Degree")
                        ResumeTextRow(nodeID: entryID, field: "date", label: "Graduation")
                        ResumeTextRow(nodeID: entryID, field: "gpa", label: "GPA")
                    }
                    .listRowBackground(Color.card)
                    details(entry)
                default:
                    Section {
                        ResumeTextRow(nodeID: entryID, field: "label", label: "Label", placeholder: entry.nodeType == "labeled" ? "New label" : "Detail label")
                        ResumeTextRow(nodeID: entryID, field: "value", label: "Description", multiline: true)
                    }
                    .listRowBackground(Color.card)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(.page)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(entry.map(ResumeSectionView.title) ?? "")
        .onAppear { opened(entryID) }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onChange(of: entry == nil) { _, gone in if gone { dismiss() } }
        .environment(\.resumeMove) { moving = $0 }
        .sheet(isPresented: Binding(get: { moving != nil }, set: { if !$0 { moving = nil } })) {
            if let moving { ResumeMoveSheet(nodeID: moving) }
        }
    }

    /// A job's transaction groups, which follow its own bullets.
    private func groups(_ entry: JSONValue) -> [JSONValue] {
        (entry["bullets"]?.items ?? []).filter { $0.nodeType == "transaction" }
    }

    /// A list's bullets, then its add buttons.
    @ViewBuilder private func bullets(_ owner: JSONValue, title: String, experience: Bool) -> some View {
        let list = (owner["bullets"]?.items ?? []).filter { $0.nodeType == "bullet" }
        let all = owner["bullets"]?.items ?? []
        Section(title) {
            ForEach(list, id: \.nodeID) { bullet in
                ResumeBulletRow(bullet: bullet, inJob: experience)
            }
            .onMove { from, to in
                // Indexes are among the bullets shown; the stored list may also hold groups.
                guard let source = from.first, list.indices.contains(source) else { return }
                let target = to > source ? to - 1 : to
                guard let index = all.firstIndex(where: { $0.nodeID == list[target].nodeID }) else { return }
                do { try library.move(list[source].nodeID, to: index) } catch { report(error.localizedDescription) }
            }
            Button {
                do { try library.addBullet(to: owner.nodeID) } catch { report(error.localizedDescription) }
            } label: { Label("Add bullet", icon: "lucide.plus") }
            .foregroundStyle(.ink)
            if experience {
                Button("Add transaction experience", systemImage: "list.bullet.indent") {
                    do { try library.addTransactionGroup(to: owner.nodeID) } catch { report(error.localizedDescription) }
                }
                .foregroundStyle(.ink)
            }
        }
        .listRowBackground(Color.card)
    }

    /// A transaction group: its heading ("Transaction heading"), then its bullets.
    @ViewBuilder private func transaction(_ group: JSONValue) -> some View {
        Section {
            ResumeTextRow(nodeID: group.nodeID, field: "title", label: "Transaction heading")
        } header: {
            HStack {
                Text(verbatim: ResumeNodes.label(group))
                Spacer()
                Menu {
                    ResumeNodes.visibilityButton(group) { toggle(group.nodeID) }
                    moveButton(group)
                    Button(role: .destructive) { remove(group.nodeID) } label: { Label("Delete item", icon: "lucide.trash") }
                } label: {
                    Label("Actions for \(ResumeNodes.label(group))", icon: "web.rb-item-more")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
        }
        .listRowBackground(Color.card)
        bullets(group, title: "Bullets in \(ResumeNodes.label(group))", experience: false)
    }

    /// A school's details (label and description), then "Add detail".
    private func details(_ entry: JSONValue) -> some View {
        let details = entry["details"]?.items ?? []
        return Section("Details") {
            ForEach(details, id: \.nodeID) { detail in
                VStack(alignment: .leading, spacing: 8) {
                    ResumeTextRow(nodeID: detail.nodeID, field: "label", label: "Label", placeholder: "Detail label")
                    ResumeTextRow(nodeID: detail.nodeID, field: "value", label: "Description", multiline: true)
                }
                .opacity(detail.isHidden ? 0.6 : 1)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) { remove(detail.nodeID) } label: { Label("Delete", icon: "lucide.trash") }
                    ResumeNodes.visibilityButton(detail) { toggle(detail.nodeID) }
                }
                .contextMenu {
                    ResumeNodes.visibilityButton(detail) { toggle(detail.nodeID) }
                    moveButton(detail)
                    Button(role: .destructive) { remove(detail.nodeID) } label: { Label("Delete item", icon: "lucide.trash") }
                }
            }
            .onMove { from, to in ResumeNodes.move(details, from: from, to: to, report: report) }
            Button {
                do { try library.addDetail(to: entry.nodeID) } catch { report(error.localizedDescription) }
            } label: { Label("Add detail", icon: "lucide.plus") }
            .foregroundStyle(.ink)
        }
        .listRowBackground(Color.card)
    }

    /// The web's Move item, shown only when the item has somewhere to go.
    @ViewBuilder private func moveButton(_ node: JSONValue) -> some View {
        if !ResumeNodes.moveTargets(library.current ?? .null, node.nodeID).isEmpty {
            Button {
                library.endTextEdit()
                moving = node.nodeID
            } label: { Label(ResumeMoveSheet.menuLabel(node), icon: "lucide.arrow-right") }
        }
    }

    private func remove(_ id: String) {
        do { try library.remove(id) } catch { report(error.localizedDescription) }
    }

    private func toggle(_ id: String) {
        do { try library.toggleHidden(id) } catch { report(error.localizedDescription) }
    }
}

extension EnvironmentValues {
    /// Opens Move to for an item (the entry page's sheet).
    @Entry var resumeMove: @MainActor (String) -> Void = { _ in }
    /// The section, item or bullet just opened or typed in, for Coach.
    @Entry var resumeOpened: @MainActor (String) -> Void = { _ in }
}

/// One bullet: its text typed in place, dimmed when hidden, with the web's bullet actions.
private struct ResumeBulletRow: View {
    let bullet: JSONValue
    /// Directly in a job, so it can move into a transaction group.
    let inJob: Bool

    @State private var library = ResumeLibrary.shared
    /// What the field shows as typed; see `ResumeTextRow.text`.
    @State private var text: String
    @FocusState private var focused: Bool
    @Environment(\.resumeReport) private var report
    @Environment(\.resumeMove) private var move
    @Environment(\.resumeOpened) private var opened

    init(bullet: JSONValue, inJob: Bool) {
        self.bullet = bullet
        self.inJob = inJob
        _text = State(initialValue: bullet.text("text"))
    }

    private var stored: String { bullet.text("text") }

    var body: some View {
        let id = bullet.nodeID
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: "•")
                .foregroundStyle(.muted)
                .accessibilityHidden(true)
            TextField("Bullet", text: $text, prompt: Text("New bullet"), axis: .vertical)
            .font(.inter(.regular, size: 16, relativeTo: .body))
            .foregroundStyle(bullet.isHidden ? Color.muted : Color.ink)
            .focused($focused)
            Menu {
                actions
            } label: {
                Label("Actions for \(ResumeNodes.label(bullet))", icon: "web.rb-item-more")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.iconMuted)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .menuIndicator(.hidden)
            .buttonStyle(.borderless)
        }
        .onChange(of: text) { _, typed in
            guard typed != stored else { return }
            let limit = library.engine?.limits.maxFieldChars ?? ResumeLimits().maxFieldChars
            run { try library.typeBullet(id, ResumeRules.clamped(typed, maximum: limit)) }
            // A refused or cut keystroke: show what was kept, in a later update.
            let kept = library.current.flatMap { ResumeTree.node($0, id) }?.text("text") ?? stored
            if kept != typed { text = kept }
        }
        .onChange(of: stored) { _, value in if value != text { text = value } }
        .onChange(of: focused) { _, focused in
            if focused { opened(bullet.nodeID) } else { library.endTextEdit() }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) { run { try library.remove(id) } } label: { Label("Delete", icon: "lucide.trash") }
            ResumeNodes.visibilityButton(bullet) { run { try library.toggleHidden(id) } }
        }
        .contextMenu { actions }
        .accessibilityValue(bullet.isHidden ? Text("Hidden from resume") : Text(verbatim: ""))
    }

    @ViewBuilder private var actions: some View {
        let id = bullet.nodeID
        Button { copy() } label: { Label("Copy bullet", icon: "web.rb-bullet-copy") }
        Button { run { try library.duplicateBullet(id) } } label: { Label("Duplicate bullet", icon: "web.rb-menu-duplicate") }
        if !ResumeNodes.moveTargets(library.current ?? .null, id).isEmpty {
            Button {
                library.endTextEdit()
                move(id)
            } label: { Label(ResumeMoveSheet.menuLabel(bullet), icon: "lucide.arrow-right") }
        }
        if inJob {
            Button("Move into transaction experience", systemImage: "list.bullet.indent") { run { try library.groupBullet(id) } }
        }
        ResumeNodes.visibilityButton(bullet) { run { try library.toggleHidden(id) } }
        Button(role: .destructive) { run { try library.remove(id) } } label: { Label("Delete bullet", icon: "lucide.trash") }
    }

    private func run(_ change: () throws -> Void) {
        do { try change() } catch { report(error.localizedDescription) }
    }

    /// Copy bullet: its text on the clipboard.
    private func copy() {
        let text = bullet.text("text")
        #if os(iOS)
        UIPasteboard.general.string = text
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        report("Bullet copied.")
    }
}

/// A web field: its label above a text field that wraps, writing each change through the library
/// as one text edit, ended when the field loses focus.
struct ResumeTextRow: View {
    enum Kind { case plain, name, email, phone, address, url }

    let nodeID: String
    let field: String
    let label: String
    let placeholder: String
    let multiline: Bool
    let kind: Kind

    @State private var library = ResumeLibrary.shared
    /// What the field shows as typed. Each change is written to the library; when the library
    /// keeps something else (a refused keystroke, or text cut at the field limit), a later update
    /// puts that back here, which the field then shows. Bound straight to the library, a refused
    /// keystroke would equal the last render's text and stay on screen unsaved.
    @State private var text: String
    @FocusState private var focused: Bool
    @Environment(\.resumeReport) private var report

    /// Explicit, because the private state above would make the memberwise init file-private.
    init(nodeID: String, field: String, label: String, placeholder: String = "", multiline: Bool = false, kind: Kind = .plain) {
        self.nodeID = nodeID
        self.field = field
        self.label = label
        self.placeholder = placeholder
        self.multiline = multiline
        self.kind = kind
        _text = State(initialValue: Self.value(ResumeLibrary.shared.current, nodeID, field))
    }

    private static func value(_ resume: JSONValue?, _ nodeID: String, _ field: String) -> String {
        resume.flatMap { ResumeTree.node($0, nodeID) }?.text(field) ?? ""
    }

    private var stored: String { Self.value(library.current, nodeID, field) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.inter(.medium, size: 13, relativeTo: .footnote))
                .foregroundStyle(.muted)
                .accessibilityHidden(true)
            TextField(label, text: $text, prompt: Text(placeholder), axis: .vertical)
            .lineLimit(multiline ? 3... : 1...)
            .font(.inter(.regular, size: 16, relativeTo: .body))
            .foregroundStyle(.ink)
            .focused($focused)
            .modifier(ResumeFieldKind(kind: kind))
        }
        .padding(.vertical, 2)
        .onChange(of: text) { _, typed in
            guard typed != stored else { return }
            let limit = library.engine?.limits.maxFieldChars ?? ResumeLimits().maxFieldChars
            do { try library.setField(nodeID, field, ResumeRules.clamped(typed, maximum: limit)) } catch {
                report(error.localizedDescription)
            }
            if stored != typed { text = stored }
        }
        .onChange(of: stored) { _, value in if value != text { text = value } }
        .onChange(of: focused) { _, focused in if !focused { library.endTextEdit() } }
    }
}

/// The keyboard and AutoFill each contact field asks for (the web's input type and autocomplete).
private struct ResumeFieldKind: ViewModifier {
    let kind: ResumeTextRow.Kind

    func body(content: Content) -> some View {
        #if os(iOS)
        switch kind {
        case .plain: content
        case .name: content.textContentType(.name)
        case .email: content.textContentType(.emailAddress).keyboardType(.emailAddress).textInputAutocapitalization(.never)
        case .phone: content.textContentType(.telephoneNumber).keyboardType(.phonePad)
        case .address: content.textContentType(.fullStreetAddress)
        case .url: content.textContentType(.URL).keyboardType(.URL).textInputAutocapitalization(.never)
        }
        #else
        content
        #endif
    }
}
