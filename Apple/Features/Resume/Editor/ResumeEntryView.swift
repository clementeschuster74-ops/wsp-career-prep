import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

// resume-builder/app/app.js `experienceEditor`, `educationEditor`, `labeledEditor`,
// `bulletEditor` and `addBulletControls` (app.js:510-560): the Edit tab's third level, one
// item's fields as a system Form, with the web's labels, placeholders and order, under the item's
// name as the page's heading (it wraps; the bar would cut it). The bar's eye opens the real page in
// a sheet. What the last check flags on a field or bullet is one amber line under it ("3 to fix") that
// opens to the problems (`ResumeProblemLines`). A job lists its bullets, each typed in place, with
// a plus (Add bullet) in their heading and "Add transaction experience" under them; a transaction
// group under a job is its own section with its heading, bullets and plus. A school lists its
// details, with a plus (Add detail) in their heading.
//
// The redesign's entry editor (Figma 78): each field a row with its label leading (Callout, 110 wide)
// and its value to the right (Body), bullets under a Title 1 heading with a trailing Add. A bullet is
// a row of its text and a drag handle: drag the handle to reorder (a long press lifts the row), or
// use Move up and Move down (VoiceOver's actions, and in the row's menus). Rewrite with AI is a
// text action under the bullet being typed in while AI is on, as a section's Fix with AI
// (2026-11-11: it was hidden behind a swipe; on every row it repeated itself). The per-bullet
// "…" is gone, and each action it held is
// reachable: swipe (Delete, Hide from resume or Show in resume), the row's long-press
// menu, the "Bullet actions" menu on the keyboard bar while a bullet is being typed in, and
// VoiceOver's actions. Those hold the web's bullet actions: Rewrite with AI, Copy bullet,
// Duplicate bullet, Level (a transaction bullet), Move to, Move into transaction experience (a
// bullet directly in a job), Hide from resume or Show in resume, Delete bullet. A bullet keeps
// its bold, italic, underline, strike and links as its text changes (`ResumeLibrary.typeBullet`),
// and the format bar sets them (`ResumeBulletRow`).

struct ResumeEntryView: View {
    let entryID: String
    /// The editor's checks; nil where there are none.
    let review: ResumeReview?

    @State private var library = ResumeLibrary.shared
    @State private var moving: String?
    @State private var previewing = false
    @Environment(\.resumeReport) private var report
    @Environment(\.resumeOpened) private var opened
    @Environment(\.dismiss) private var dismiss
    /// Move to's callback for the rows (EnvAction).
    @State private var moveBox = ActionBox<String>()

    /// Explicit, because the private state above would make the memberwise init file-private.
    init(entryID: String, review: ResumeReview? = nil) {
        self.entryID = entryID
        self.review = review
    }

    /// What the last checks flag on this page, by node and field (a bullet's by its node alone).
    private var problems: [String: [String]] {
        guard let review, library.engine != nil, let resume = library.current else { return [:] }
        return Self.fieldProblems(review.marks(for: resume, aiOn: library.engine?.aiConfigured == true).problems, in: resume)
    }

    /// Problem lines keyed "node|field", or a bullet's node id alone: one per field a problem flags
    /// (a content check's, under each of its fields); the same line under one field shows once. A
    /// field no longer in the resume is dropped.
    static func fieldProblems(_ problems: [ResumeProblem], in resume: JSONValue) -> [String: [String]] {
        var found: [String: [String]] = [:]
        for unit in problems.flatMap(\.units) {
            guard let target = ResumeTree.node(resume, unit.nodeID) else { continue }
            let key = target.nodeType == "bullet" ? unit.nodeID : "\(unit.nodeID)|\(unit.field)"
            if !(found[key] ?? []).contains(unit.problem) { found[key, default: []].append(unit.problem) }
        }
        return found
    }

    /// A field's problems. Under an item's first field (`shown`: the fields its page shows) also
    /// those on the item under a field the page doesn't show, or none, so every problem on the item
    /// shows, once.
    static func problems(_ all: [String: [String]], _ node: String, _ field: String, shown: [String]? = nil) -> [String] {
        let own = all["\(node)|\(field)"] ?? []
        guard let shown else { return own }
        let loose = all.filter { $0.key.hasPrefix("\(node)|") && !shown.contains(String($0.key.dropFirst(node.count + 1))) }
        var lines = own
        for line in loose.keys.sorted().flatMap({ loose[$0] ?? [] }) where !lines.contains(line) { lines.append(line) }
        return lines
    }

    private func problems(_ all: [String: [String]], _ node: String, _ field: String, shown: [String]? = nil) -> [String] {
        Self.problems(all, node, field, shown: shown)
    }

    var body: some View {
        let entry = library.current.flatMap { ResumeTree.node($0, entryID) }
        // A binding only, as in ResumeEditorView (no cycle through the box).
        let movingNow = $moving
        moveBox.run = { movingNow.wrappedValue = $0 }
        let flagged = problems
        let id = entryID
        return Form {
            if let entry {
                Section {} header: { ResumePageHeading(title: ResumeSectionView.title(entry)) }
                switch entry.nodeType {
                case "experience":
                    Section {
                        ResumeTextRow(nodeID: id, field: "organization", label: "Organization", problems: problems(flagged, id, "organization", shown: ["organization", "location", "role", "date"]))
                        ResumeTextRow(nodeID: id, field: "location", label: "Location", problems: problems(flagged, id, "location"))
                        ResumeTextRow(nodeID: id, field: "role", label: "Role", problems: problems(flagged, id, "role"))
                        ResumeTextRow(nodeID: id, field: "date", label: "Date", problems: problems(flagged, id, "date"))
                    }
                    .listRowBackground(Color.card)
                    bullets(entry, title: "Bullets", experience: true, flagged: flagged)
                    ForEach(groups(entry), id: \.nodeID) { group in
                        transaction(group, flagged: flagged)
                    }
                case "transaction":
                    transaction(entry, flagged: flagged)
                case "education":
                    Section {
                        ResumeTextRow(nodeID: id, field: "organization", label: "School", problems: problems(flagged, id, "organization", shown: ["organization", "location", "degree", "date", "gpa"]))
                        ResumeTextRow(nodeID: id, field: "location", label: "Location", problems: problems(flagged, id, "location"))
                        ResumeTextRow(nodeID: id, field: "degree", label: "Degree", problems: problems(flagged, id, "degree"))
                        ResumeTextRow(nodeID: id, field: "date", label: "Graduation", problems: problems(flagged, id, "date"))
                        ResumeTextRow(nodeID: id, field: "gpa", label: "GPA", problems: problems(flagged, id, "gpa"))
                    }
                    .listRowBackground(Color.card)
                    details(entry, flagged: flagged)
                default:
                    Section {
                        ResumeTextRow(nodeID: id, field: "label", label: "Label", placeholder: entry.nodeType == "labeled" ? "New label" : "Detail label",
                                      problems: problems(flagged, id, "label", shown: ["label", "value"]))
                        ResumeTextRow(nodeID: id, field: "value", label: "Description", multiline: true, problems: problems(flagged, id, "value"))
                    }
                    .listRowBackground(Color.card)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(.page)
        #if os(iOS)
        .listSectionSpacing(Space.loose)
        #endif
        .scrollDismissesKeyboard(.interactively)
        .contentMargins(.top, Space.tight, for: .scrollContent)
        // No scrolled field shows through the bar (owner, 2026-11-11: no ghost text under it).
        .solidBar()
        .navigationTitle(entry.map(ResumeSectionView.title) ?? "")
        // The name is the page's heading, which wraps; in the bar it would be cut.
        .toolbar(removing: .title)
        .onAppear { opened(entryID) }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { ResumePreviewButton(showing: $previewing) }
        .sheet(isPresented: $previewing) { ResumePreviewSheet() }
        .onChange(of: entry == nil) { _, gone in if gone { dismiss() } }
        .environment(\.resumeMove, EnvAction(moveBox))
        .sheet(isPresented: Binding(get: { moving != nil }, set: { if !$0 { moving = nil } })) {
            if let moving { ResumeMoveSheet(nodeID: moving) }
        }
    }

    /// A job's transaction groups, which follow its own bullets.
    private func groups(_ entry: JSONValue) -> [JSONValue] {
        (entry["bullets"]?.items ?? []).filter { $0.nodeType == "transaction" }
    }

    /// A list's bullets under their Title 1 heading with Add, then the job's own add button.
    @ViewBuilder private func bullets(_ owner: JSONValue, title: String, experience: Bool, flagged: [String: [String]]) -> some View {
        let list = (owner["bullets"]?.items ?? []).filter { $0.nodeType == "bullet" }
        let all = owner["bullets"]?.items ?? []
        Section {
            ForEach(Array(list.enumerated()), id: \.element.nodeID) { index, bullet in
                ResumeBulletRow(
                    bullet: bullet, inJob: experience, inTransaction: owner.nodeType == "transaction",
                    position: index, count: list.count, problems: flagged[bullet.nodeID] ?? []
                ) { delta in shift(list, all, from: index, by: delta) }
            }
            // The handle's drag lands between rows (the system's insertion line).
            .onInsert(of: [.plainText]) { insertion, providers in
                guard let provider = providers.first else { return }
                _ = provider.loadTransferable(type: String.self) { result in
                    guard case .success(let text) = result, text.hasPrefix(ResumeBulletRow.dragPrefix) else { return }
                    let id = String(text.dropFirst(ResumeBulletRow.dragPrefix.count))
                    Task { @MainActor in
                        guard let source = list.firstIndex(where: { $0.nodeID == id }) else { return }
                        shift(list, all, from: source, by: (insertion > source ? insertion - 1 : insertion) - source)
                    }
                }
            }
            if experience {
                // The same add row as a section's "Add experience".
                Button {
                    do { try library.addTransactionGroup(to: owner.nodeID) } catch { report(error.localizedDescription) }
                } label: { ResumeAddLabel(title: "Add transaction experience") }
                    .buttonStyle(.plain)
            }
        } header: {
            ResumeHeading(title: title, action: ("Add", {
                do { try library.addBullet(to: owner.nodeID) } catch { report(error.localizedDescription) }
            }), actionLabel: "Add bullet", actionIcon: "lucide.plus")
        }
        .listRowBackground(Color.card)
    }

    /// Moves the bullet at `source` among the bullets shown by `delta` places. The stored list may
    /// also hold transaction groups, so the place is found by the bullet it lands on.
    private func shift(_ list: [JSONValue], _ all: [JSONValue], from source: Int, by delta: Int) {
        let target = source + delta
        guard delta != 0, list.indices.contains(source), list.indices.contains(target),
              let index = all.firstIndex(where: { $0.nodeID == list[target].nodeID })
        else { return }
        do { try library.move(list[source].nodeID, to: index) } catch { report(error.localizedDescription) }
    }

    /// A transaction group: its heading ("Transaction heading"), then its bullets.
    @ViewBuilder private func transaction(_ group: JSONValue, flagged: [String: [String]]) -> some View {
        Section {
            ResumeTextRow(nodeID: group.nodeID, field: "title", label: "Transaction heading",
                          problems: problems(flagged, group.nodeID, "title", shown: ["title"]))
        } header: {
            HStack {
                Text(verbatim: ResumeNodes.label(group))
                Spacer()
                // The web's panel, no glass (owner 2026-10-31): the same actions as the long press.
                ActionMenu(title: "Actions for \(ResumeNodes.label(group))", items: groupActions(group)) {
                    Image(icon: "web.rb-item-more")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
            }
        }
        .listRowBackground(Color.card)
        bullets(group, title: "Bullets in \(ResumeNodes.label(group))", experience: false, flagged: flagged)
    }

    /// A school's details (label and description), then "Add detail".
    private func details(_ entry: JSONValue, flagged: [String: [String]]) -> some View {
        let details = entry["details"]?.items ?? []
        return Section {
            ForEach(details, id: \.nodeID) { detail in
                VStack(alignment: .leading, spacing: 8) {
                    ResumeTextRow(nodeID: detail.nodeID, field: "label", label: "Label", placeholder: "Detail label",
                                  problems: problems(flagged, detail.nodeID, "label", shown: ["label", "value"]))
                    ResumeTextRow(nodeID: detail.nodeID, field: "value", label: "Description", multiline: true,
                                  problems: problems(flagged, detail.nodeID, "value"))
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
            .onMove { from, to in ResumeNodes.move(details, from: from, to: to, report: { report($0) }) }
        } header: {
            ResumeHeading(title: "Details", action: ("Add", {
                do { try library.addDetail(to: entry.nodeID) } catch { report(error.localizedDescription) }
            }), actionLabel: "Add detail", actionIcon: "lucide.plus")
        }
        .listRowBackground(Color.card)
    }

    /// The web's Move item, shown only when the item has somewhere to go.
    /// A transaction group's "…": Hide or Show, Move, then Delete in red.
    private func groupActions(_ group: JSONValue) -> [ActionMenuItem] {
        let hidden = ResumeTree.editorHidden(group)
        var items = [ActionMenuItem(label: hidden ? "Show in resume" : "Hide from resume", icon: hidden ? "web.rb-eye-off" : "web.rb-eye") {
            toggle(group.nodeID)
        }]
        if !ResumeNodes.moveTargets(library.current ?? .null, group.nodeID).isEmpty {
            items.append(ActionMenuItem(label: ResumeMoveSheet.menuLabel(group), icon: "lucide.arrow-right") {
                library.endTextEdit()
                moving = group.nodeID
            })
        }
        items.append(ActionMenuItem(label: "Delete item", icon: "lucide.trash", destructive: true, startsGroup: true) { remove(group.nodeID) })
        return items
    }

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
    @Entry var resumeMove: EnvAction<String> = EnvAction()
    /// The section, item or bullet just opened or typed in, for Coach.
    @Entry var resumeOpened: EnvAction<String> = EnvAction()
    /// Opens Rewrite with AI on a bullet (the editor's sheet).
    @Entry var resumeRewrite: EnvAction<String> = EnvAction()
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
    /// Its place among the bullets shown, and how many there are, for Move up and Move down.
    let position: Int
    let count: Int
    /// What the last check flags in it.
    let problems: [String]
    /// Moves it that many places (the editor finds where that lands in the stored list).
    let shift: @MainActor (Int) -> Void

    /// What the drag handle carries, so only a bullet from this editor is taken for a drop.
    nonisolated static let dragPrefix = "wsp-resume-bullet:"

    @State private var library = ResumeLibrary.shared
    /// What the field shows as typed; see `ResumeTextRow.text`.
    @State private var text: String
    @State private var selection: TextSelection?
    @State private var linking = false
    @State private var address = ""
    @State private var linkRange: Range<Int>?
    /// The web panels the keyboard bar opens from the row (the bar goes with the keyboard).
    @State private var showingActions = false
    @State private var showingAlignment = false
    @FocusState private var focused: Bool
    @Environment(\.resumeReport) private var report
    @Environment(\.resumeMove) private var move
    @Environment(\.resumeOpened) private var opened
    @Environment(\.resumeRewrite) private var rewrite

    init(bullet: JSONValue, inJob: Bool, inTransaction: Bool, position: Int, count: Int, problems: [String] = [],
         shift: @escaping @MainActor (Int) -> Void) {
        self.bullet = bullet
        self.inJob = inJob
        self.inTransaction = inTransaction
        self.position = position
        self.count = count
        self.problems = problems
        self.shift = shift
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
        // The words take the row's width; only the drag handle sits at the trailing edge, and the
        // row's AI action is a text action under the words and their problem lines.
        HStack(alignment: .top, spacing: Space.tight) {
            VStack(alignment: .leading, spacing: 4) {
                TextField("Bullet", text: $text, selection: $selection, prompt: Text("New bullet"), axis: .vertical)
                    .textStyle(.body)
                    .foregroundStyle(bullet.isHidden ? Color.muted : Color.ink)
                    .focused($focused)
                    // The state goes in the label: a value would replace the text VoiceOver reads.
                    .accessibilityLabel(bullet.isHidden ? "Bullet, hidden from resume" : level == 1 ? "Sub-bullet" : "Bullet")
                if let formatted {
                    // How the page sets it; VoiceOver reads the field.
                    Text(formatted)
                        .textStyle(.callout)
                        .foregroundStyle(.cardBody)
                        .multilineTextAlignment(textAlignment)
                        .frame(maxWidth: .infinity, alignment: frameAlignment)
                        .accessibilityHidden(true)
                }
                // The AI action shows on the bullet being typed in only: on every row it was the
                // same words down the screen (owner, 2026-11-11: say a thing once).
                if showsRewrite || !problems.isEmpty {
                    ResumeProblemLines(problems: problems, subject: level == 1 ? "Sub-bullet" : "Bullet") {
                        if showsRewrite { rewriteButton }
                    }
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
            // The text action's own 44 pt target sets the row's foot.
            .padding(.top, Space.base)
            .padding(.bottom, showsRewrite || !problems.isEmpty ? Space.hair : Space.base)
            .frame(maxWidth: .infinity, alignment: .leading)
            // The separator starts at the row's edge, whatever the foot holds.
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            handle
                .actionMenu(isPresented: $showingActions, title: "Bullet actions", items: bulletItems)
                .actionMenu(isPresented: $showingAlignment, title: "Alignment", items: alignmentItems)
                .padding(.top, Space.tight)
        }
        .padding(.leading, level == 1 ? 20 : 0)
        #if os(iOS)
        .toolbar {
            if focused {
                // One row, so iOS never folds the overflow into its own glass "…" menu.
                ToolbarItem(placement: .keyboard) {
                    HStack(spacing: 0) {
                        // Seven 44 pt controls need 308 pt: where the bar is narrower they scroll,
                        // so none is clipped, and Bullet actions stays in view beside them.
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 0) { formatBar }
                            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 0) { formatBar } }
                        }
                        // The row's other actions, while it is being typed in (the field covers the row,
                        // so the long press there selects words): the web's panel, from the row.
                        Button {
                            focused = false
                            showingActions = true
                        } label: {
                            Label("Bullet actions", icon: "web.rb-item-more")
                        }
                        .frame(minWidth: 44, minHeight: 44)
                    }
                    .labelStyle(.iconOnly)
                    .toggleStyle(.button)
                    .buttonStyle(.borderless)
                    .frame(maxWidth: .infinity)
                    // A solid bar, as the web's menu panel, so the text under it never shows through.
                    .background(Color.surface, in: .rect(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.cardBorder))
                }
                .sharedBackgroundVisibility(.hidden)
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
        .contextMenu { actions }
        // The same rows as the menus; the Level pair reads "Level: Sub-bullet", the current one left out.
        .accessibilityActions {
            ForEach(Self.groups(bulletItems)) { group in
                ForEach(group.items.filter { !$0.selected }) { item in
                    Button(group.heading.map { "\($0): \(item.label)" } ?? item.label, role: item.destructive ? .destructive : nil, action: item.action)
                        .disabled(item.disabled)
                }
            }
        }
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

    /// The drag handle (Figma 78): a long press lifts the row, and it lands between two rows. VoiceOver
    /// has Move up and Move down on the row instead.
    private var handle: some View {
        Image(icon: "lucide.menu")
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(.iconMuted)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
            .draggable(Self.dragPrefix + bullet.nodeID) {
                Text(verbatim: ResumeNodes.label(bullet, maxLength: 60))
                    .textStyle(.body)
                    .foregroundStyle(.ink)
                    .padding(Space.snug)
                    .background(.card, in: .rect(cornerRadius: Corner.tile, style: .continuous))
            }
            .accessibilityHidden(true)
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
                Label(item.label, icon: item.symbol)
            }
            .frame(minWidth: 44, minHeight: 44)
        }
        Button(action: startLink) {
            Label("Add or edit link", icon: "web.rb-bullet-link")
        }
        .frame(minWidth: 44, minHeight: 44)
        Button {
            focused = false
            showingAlignment = true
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
        ("bold", "Bold", "lucide.bold"), ("italic", "Italic", "lucide.italic"), ("underline", "Underline", "lucide.underline"),
        ("strike", "Strikethrough", "lucide.strikethrough"),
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

    /// The web's bullet actions, as rows: the keyboard bar's panel and the long press share them.
    private var bulletItems: [ActionMenuItem] {
        let id = bullet.nodeID
        var items: [ActionMenuItem] = []
        if aiOn {
            items.append(ActionMenuItem(label: "Rewrite with AI", icon: "web.coach-mark") {
                library.endTextEdit()
                rewrite(id)
            })
        }
        // Reordering without a drag (the handle's drag is the touch way).
        if position > 0 { items.append(ActionMenuItem(label: "Move up", icon: "lucide.arrow-up") { shift(-1) }) }
        if position < count - 1 { items.append(ActionMenuItem(label: "Move down", icon: "lucide.arrow-down") { shift(1) }) }
        items.append(ActionMenuItem(label: "Copy bullet", icon: "web.rb-bullet-copy") { copy() })
        items.append(ActionMenuItem(label: "Duplicate bullet", icon: "web.rb-menu-duplicate") { run { try library.duplicateBullet(id) } })
        if inTransaction {
            for (value, label) in [(0, "Main"), (1, "Sub-bullet")] {
                items.append(ActionMenuItem(label: label, selected: level == value, startsGroup: value == 0,
                                            heading: value == 0 ? "Level" : nil) {
                    run { try library.setBulletLevel(id, value) }
                })
            }
        }
        if !ResumeNodes.moveTargets(library.current ?? .null, id).isEmpty {
            items.append(ActionMenuItem(label: ResumeMoveSheet.menuLabel(bullet), icon: "lucide.arrow-right", startsGroup: true) {
                library.endTextEdit()
                move(id)
            })
        }
        if inJob {
            items.append(ActionMenuItem(label: "Move into transaction experience", icon: "lucide.list-indent-increase") { run { try library.groupBullet(id) } })
        }
        let hidden = ResumeTree.editorHidden(bullet)
        items.append(ActionMenuItem(label: hidden ? "Show in resume" : "Hide from resume", icon: hidden ? "web.rb-eye-off" : "web.rb-bullet-hide",
                                    startsGroup: true) { run { try library.toggleHidden(id) } })
        items.append(ActionMenuItem(label: "Delete bullet", icon: "lucide.trash", destructive: true) { run { try library.remove(id) } })
        return items
    }

    /// The web's alignment choices, the bullet's own marked.
    private var alignmentItems: [ActionMenuItem] {
        ResumeBulletFormat.alignments.map { choice in
            ActionMenuItem(label: choice.label, icon: choice.symbol, selected: choice.id == alignment) {
                setFormatting(ResumeBulletFormat.aligned(choice.id, stored, live?["formatting"]))
            }
        }
    }

    /// A menu's rows in its groups: a new group starts at `startsGroup` or a heading, which names it.
    private struct ItemGroup: Identifiable {
        let id: Int
        var heading: String?
        var items: [ActionMenuItem]
    }

    private static func groups(_ items: [ActionMenuItem]) -> [ItemGroup] {
        var groups: [ItemGroup] = []
        for item in items {
            if item.startsGroup || item.heading != nil || groups.isEmpty {
                groups.append(ItemGroup(id: groups.count, heading: item.heading, items: []))
            }
            groups[groups.count - 1].items.append(item)
        }
        return groups
    }

    /// The same rows as the long press's system menu: a group with a heading is a titled section,
    /// the chosen row marked by the system's own selection; the rest are divided by a line.
    @ViewBuilder private var actions: some View {
        ForEach(Self.groups(bulletItems)) { group in
            if let heading = group.heading {
                Section(heading) { menuRows(group.items) }
            } else {
                if group.id > 0 { Divider() }
                menuRows(group.items)
            }
        }
    }

    @ViewBuilder private func menuRows(_ items: [ActionMenuItem]) -> some View {
        ForEach(items) { item in
            if items.contains(where: \.selected) {
                Toggle(isOn: Binding(get: { item.selected }, set: { _ in item.action() })) { Text(item.label) }
                    .disabled(item.disabled)
            } else {
                Button(role: item.destructive ? .destructive : nil, action: item.action) {
                    if let icon = item.icon { Label(item.label, icon: icon) } else { Text(item.label) }
                }
                .disabled(item.disabled)
            }
        }
    }

    /// app.js `bulletQuickActions` "Rewrite with AI": shown while the workspace's AI is on.
    private var aiOn: Bool { library.engine?.aiConfigured == true }

    private var showsRewrite: Bool { aiOn && focused }

    /// The row's own Rewrite with AI, the same text action as a section's Fix with AI.
    private var rewriteButton: some View {
        ResumeTextAction(title: "Rewrite with AI", icon: "web.coach-mark") {
            focused = false
            library.endTextEdit()
            rewrite(bullet.nodeID)
        }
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
    /// What the last check flags in this field, shown under it.
    let problems: [String]

    @State private var library = ResumeLibrary.shared
    /// What the field shows as typed. Each change is written to the library; when the library
    /// keeps something else (a refused keystroke, or text cut at the field limit), a later update
    /// puts that back here, which the field then shows. Bound straight to the library, a refused
    /// keystroke would equal the last render's text and stay on screen unsaved.
    @State private var text: String
    @FocusState private var focused: Bool
    @Environment(\.resumeReport) private var report
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Explicit, because the private state above would make the memberwise init file-private.
    init(nodeID: String, field: String, label: String, placeholder: String = "", multiline: Bool = false, kind: Kind = .plain,
         problems: [String] = []) {
        self.nodeID = nodeID
        self.field = field
        self.label = label
        self.placeholder = placeholder
        self.multiline = multiline
        self.kind = kind
        self.problems = problems
        _text = State(initialValue: Self.value(ResumeLibrary.shared.current, nodeID, field))
    }

    private static func value(_ resume: JSONValue?, _ nodeID: String, _ field: String) -> String {
        resume.flatMap { ResumeTree.node($0, nodeID) }?.text(field) ?? ""
    }

    private var stored: String { Self.value(library.current, nodeID, field) }

    var body: some View {
        // The label leads (Callout, Muted, 110 wide) and the value wraps beside it; at accessibility
        // sizes the label goes above the value, so neither is squeezed.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.hair))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.base))
        VStack(alignment: .leading, spacing: 0) {
            layout {
                Text(label)
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                    .frame(width: typeSize.isAccessibilitySize ? nil : 110, alignment: .leading)
                    .padding(.top, typeSize.isAccessibilitySize ? 0 : 2)
                    .accessibilityHidden(true)
                TextField(label, text: $text, prompt: Text(placeholder), axis: .vertical)
                    .lineLimit(multiline ? 3... : 1...)
                    .textStyle(.body)
                    .foregroundStyle(.ink)
                    .focused($focused)
                    .modifier(ResumeFieldKind(kind: kind))
            }
            // Under the whole row, so the problems read at the row's width, not the value's.
            if !problems.isEmpty { ResumeProblemLines(problems: problems, subject: label) }
        }
        .padding(.top, Space.snug)
        .padding(.bottom, problems.isEmpty ? Space.snug : Space.hair)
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
