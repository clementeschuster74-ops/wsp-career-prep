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
// its bold, italic, underline, strike and links as its text changes (`ResumeLibrary.typeBullet`),
// and the format bar sets them (`ResumeBulletRow`).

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
                ResumeBulletRow(bullet: bullet, inJob: experience, inTransaction: owner.nodeType == "transaction")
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
    /// Opens Rewrite with AI on a bullet (the editor's sheet).
    @Entry var resumeRewrite: @MainActor (String) -> Void = { _ in }
}

/// One bullet: its text typed in place, dimmed when hidden, with the web's bullet actions. While
/// it is being typed in, the web's format bar (Bold, Italic, Underline, Strikethrough, Add or edit
/// link, Alignment, Clear formatting) sits above the keyboard on iPhone and iPad and under the
/// field on the Mac, and works on the selected words; the field is plain text, so a formatted
/// bullet also shows how the page sets it, under the field. A transaction bullet has the web's
/// Level (Main or Sub-bullet) in its actions, and a sub-bullet sits indented.
private struct ResumeBulletRow: View {
    let bullet: JSONValue
    /// Directly in a job, so it can move into a transaction group.
    let inJob: Bool
    /// In a transaction group, so it has a Level.
    let inTransaction: Bool

    @State private var library = ResumeLibrary.shared
    /// What the field shows as typed; see `ResumeTextRow.text`.
    @State private var text: String
    @State private var selection: TextSelection?
    @State private var linking = false
    @State private var address = ""
    @State private var linkRange: Range<Int>?
    @FocusState private var focused: Bool
    @Environment(\.resumeReport) private var report
    @Environment(\.resumeMove) private var move
    @Environment(\.resumeOpened) private var opened
    @Environment(\.resumeRewrite) private var rewrite

    init(bullet: JSONValue, inJob: Bool, inTransaction: Bool) {
        self.bullet = bullet
        self.inJob = inJob
        self.inTransaction = inTransaction
        _text = State(initialValue: bullet.text("text"))
    }

    private var stored: String { bullet.text("text") }
    private var level: Int { bullet["level"]?.integerValue ?? 0 }

    /// The bullet as the library holds it now (its formatting follows typing).
    private var live: JSONValue? { library.current.flatMap { ResumeTree.node($0, bullet.nodeID) } }

    /// The selected characters, as the web's offsets.
    private var range: Range<Int>? {
        guard let selection, case .selection(let selected) = selection.indices, selected.upperBound <= text.endIndex else { return nil }
        return ResumeBulletFormat.offsets(selected, in: text)
    }

    var body: some View {
        let id = bullet.nodeID
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: level == 1 ? "◦" : "•")
                .foregroundStyle(.muted)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                TextField("Bullet", text: $text, selection: $selection, prompt: Text("New bullet"), axis: .vertical)
                    .font(.inter(.regular, size: 16, relativeTo: .body))
                    .foregroundStyle(bullet.isHidden ? Color.muted : Color.ink)
                    .focused($focused)
                if let formatted {
                    // How the page sets it; VoiceOver reads the field.
                    Text(formatted)
                        .font(.inter(.regular, size: 15, relativeTo: .subheadline))
                        .foregroundStyle(.cardBody)
                        .multilineTextAlignment(textAlignment)
                        .frame(maxWidth: .infinity, alignment: frameAlignment)
                        .accessibilityHidden(true)
                }
                #if os(macOS)
                if focused {
                    HStack(spacing: 4) { formatBar }
                        .labelStyle(.iconOnly)
                        .toggleStyle(.button)
                        .buttonStyle(.borderless)
                }
                #endif
            }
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
        .padding(.leading, level == 1 ? 20 : 0)
        #if os(iOS)
        .toolbar {
            if focused {
                ToolbarItemGroup(placement: .keyboard) { formatBar }
            }
        }
        #endif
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
        // The web's selection toolbar makes Rewrite with AI its one filled, Prep Cyan action.
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if aiOn { rewriteButton.tint(.brand) }
        }
        .contextMenu { actions }
        .accessibilityValue(bullet.isHidden ? Text("Hidden from resume") : level == 1 ? Text("Sub-bullet") : Text(verbatim: ""))
        .alert("Edit link", isPresented: $linking) {
            TextField("https://example.com", text: $address)
                #if os(iOS)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
            Button("Apply link") { applyLink() }
            Button("Remove link", role: .destructive) {
                if let linkRange { setFormatting(ResumeBulletFormat.linked(nil, linkRange, stored, live?["formatting"])) }
            }
            Button("Cancel link", role: .cancel) {}
        } message: {
            Text("Link address")
        }
    }

    /// The bullet as the page sets it, when it has marks or links.
    private var formatted: AttributedString? {
        guard let formatting = ResumeRules.normalizedFormatting(stored, live?["formatting"]),
              !(formatting["runs"]?.items ?? []).isEmpty
        else { return nil }
        return ResumeBulletFormat.attributed(stored, formatting)
    }

    private var alignment: String { ResumeBulletFormat.align(stored, live?["formatting"]) }

    private var textAlignment: TextAlignment {
        switch alignment {
        case "center": .center
        case "right": .trailing
        default: .leading
        }
    }

    private var frameAlignment: Alignment {
        switch alignment {
        case "center": .center
        case "right": .trailing
        default: .leading
        }
    }

    /// The web's format bar (bullet-editor.mjs `renderBulletEditor`).
    @ViewBuilder private var formatBar: some View {
        ForEach(Self.marks, id: \.mark) { item in
            Toggle(isOn: Binding(get: { isOn(item.mark) }, set: { _ in
                format { ResumeBulletFormat.toggled(item.mark, $0, $1, $2) }
            })) {
                Label(item.label, systemImage: item.symbol)
            }
            .frame(minWidth: 44, minHeight: 44)
        }
        Button(action: startLink) {
            Label("Add or edit link", icon: "web.rb-bullet-link")
        }
        .frame(minWidth: 44, minHeight: 44)
        Menu {
            Picker("Alignment", selection: Binding(get: { alignment }, set: { setFormatting(ResumeBulletFormat.aligned($0, stored, live?["formatting"])) })) {
                ForEach(ResumeBulletFormat.alignments, id: \.id) { Label($0.label, systemImage: $0.symbol).tag($0.id) }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Alignment: \(ResumeBulletFormat.alignments.first { $0.id == alignment }?.label ?? "Follow document")", icon: "web.rb-bullet-alignment")
        }
        .frame(minWidth: 44, minHeight: 44)
        Button {
            format(ResumeBulletFormat.cleared)
        } label: {
            Label("Clear formatting", icon: "web.rb-bullet-clear")
        }
        .frame(minWidth: 44, minHeight: 44)
    }

    /// The web's four marks, with the system's text-style glyphs.
    private static let marks: [(mark: String, label: String, symbol: String)] = [
        ("bold", "Bold", "bold"), ("italic", "Italic", "italic"), ("underline", "Underline", "underline"),
        ("strike", "Strikethrough", "strikethrough"),
    ]

    private func isOn(_ mark: String) -> Bool {
        guard let range, !range.isEmpty else { return false }
        return ResumeBulletFormat.has(mark, range, stored, live?["formatting"])
    }

    /// A change to the selected words; the web's note when nothing is selected.
    private func format(_ change: (Range<Int>, String, JSONValue?) -> JSONValue?) {
        guard let range, !range.isEmpty else {
            report("Select the words you want to format first.")
            return
        }
        setFormatting(change(range, stored, live?["formatting"]))
    }

    private func setFormatting(_ formatting: JSONValue?) {
        run { try library.setBulletContent(bullet.nodeID, text: stored, formatting: formatting, textEdit: false) }
    }

    private func startLink() {
        guard let range, !range.isEmpty else {
            report("Select the words you want to link first.")
            return
        }
        linkRange = range
        address = ResumeBulletFormat.link(range, stored, live?["formatting"]) ?? ""
        linking = true
    }

    private func applyLink() {
        let href = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let linkRange, ResumeRules.safeHref(.string(href)) else {
            report("Enter a full https://, http:// or mailto: address.")
            return
        }
        setFormatting(ResumeBulletFormat.linked(href, linkRange, stored, live?["formatting"]))
    }

    @ViewBuilder private var actions: some View {
        let id = bullet.nodeID
        if aiOn { rewriteButton }
        Button { copy() } label: { Label("Copy bullet", icon: "web.rb-bullet-copy") }
        Button { run { try library.duplicateBullet(id) } } label: { Label("Duplicate bullet", icon: "web.rb-menu-duplicate") }
        if inTransaction {
            Picker("Level", selection: Binding(get: { level }, set: { next in run { try library.setBulletLevel(id, next) } })) {
                Text("Main").tag(0)
                Text("Sub-bullet").tag(1)
            }
            .pickerStyle(.menu)
        }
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

    /// app.js `bulletQuickActions` "Rewrite with AI": shown while the workspace's AI is on.
    private var aiOn: Bool { library.engine?.aiConfigured == true }

    private var rewriteButton: some View {
        Button {
            library.endTextEdit()
            rewrite(bullet.nodeID)
        } label: { Label("Rewrite with AI", icon: "web.coach-mark") }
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
