import SwiftUI

// resume-builder/app/app.js `sectionEditor`, `personalEditor` and the item rows (app.js:556-604):
// the Edit tab's second level, one section. Contact information is its fields; every other
// section lists its items (jobs, schools, transaction groups or rows), each opening its fields
// (`ResumeEntryView`), with the web's add button under them ("Add experience", "Add school",
// "Add labeled row"), which adds the item and opens it as the web does.
//
// The section's title is the page's heading, not the bar's, so a long one wraps instead of being
// cut. Each item's row says how much the last check flags in it ("2 to fix"); under the items, what
// it flags in this section ("To fix", `ResumeReview.problems` in its order; above the fields for
// contact details): each finding's label, problem and the items it concerns, with Fix with AI (Coach,
// as Review's Fix) while AI is on, else Edit, which opens the first of those items; a content
// check is one row for all it flags here. A fixed one leaves the list with the collapse motion. When the
// check found nothing here, one quiet line says so; with no check, nothing. The bar's eye opens
// the real page in a sheet (`ResumePreviewSheet`), and Edit / Done reorders the items.
//
// An item row shows what the design prototype's level 2 shows (design/ResumeEditor.dc.html): the
// item's name, then its role or degree and dates. The web's eye and ⋯ are the row's swipe actions
// (Hide from resume or Show in resume, Delete) and context menu (Hide or Show, Delete item);
// deleting has no question, as on the web, and Undo brings it back. Reorder is Edit mode, or
// dragging on the Mac.

struct ResumeSectionView: View {
    let sectionID: String
    /// The editor's checks; nil where there are none.
    let review: ResumeReview?

    @State private var library = ResumeLibrary.shared
    /// The item just added, or the one a finding's Edit opens.
    @State private var added: String?
    @State private var moving: String?
    @State private var previewing = false
    #if os(iOS)
    @State private var editMode: EditMode = .inactive
    #endif
    @Environment(\.resumeReport) private var report
    @Environment(\.resumeOpened) private var opened
    @Environment(\.resumeFix) private var fix
    @Environment(\.resumeFixBusy) private var fixBusy
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Explicit, because the private state above would make the memberwise init file-private.
    init(sectionID: String, review: ResumeReview? = nil) {
        self.sectionID = sectionID
        self.review = review
    }

    private var editing: Bool {
        #if os(iOS)
        editMode.isEditing
        #else
        false
        #endif
    }

    var body: some View {
        let section = library.current.flatMap { ResumeTree.node($0, sectionID) }
        let title = section.map { ResumeNodes.label($0, maxLength: .max) } ?? ""
        SwiftUI.Group {
            if let section {
                if section.nodeType == "personal" {
                    ResumePersonalForm(section: section) { top(section, title: title) }
                } else {
                    items(section, title: title)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(.page)
        .contentMargins(.top, Space.tight, for: .scrollContent)
        // No scrolled row shows through the bar (owner, 2026-11-11: no ghost text under it).
        .solidBar()
        .navigationTitle(title)
        // The title is the page's heading, which wraps; in the bar it would be cut.
        .toolbar(removing: .title)
        .onAppear { opened(sectionID) }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { ResumePreviewButton(showing: $previewing) }
        // Undo or a delete elsewhere took the section away: back to the sections.
        .onChange(of: section == nil) { _, gone in if gone { dismiss() } }
        .navigationDestination(item: $added) { id in ResumeEntryView(entryID: id, review: review).plainBack() }
        .sheet(isPresented: Binding(get: { moving != nil }, set: { if !$0 { moving = nil } })) {
            if let moving { ResumeMoveSheet(nodeID: moving) }
        }
        .sheet(isPresented: $previewing) { ResumePreviewSheet() }
    }

    // MARK: Heading and To fix

    /// The marks of the open resume's last checks; none where there are no checks.
    private var marks: ResumeMarks {
        guard let review, library.engine != nil, let resume = library.current else { return .none }
        return review.marks(for: resume, aiOn: library.engine?.aiConfigured == true)
    }

    /// The section's title as the page's heading, then what the last checks flag in it (contact
    /// details: their fields are on this page).
    @ViewBuilder private func top(_ section: JSONValue, title: String) -> some View {
        Section {} header: { ResumePageHeading(title: title) }
        toFix(section)
    }

    /// The problems the last checks flag in this section, as the section's rows list them.
    private func mine(_ marks: ResumeMarks, _ resume: JSONValue) -> [ResumeProblem] {
        let owner = ResumeReview.sectionOwners(resume)
        return marks.problems.filter { owner[$0.nodeID] == sectionID }
    }

    /// How many problems concern each item, by its id: the count its row shows.
    static func itemCounts(_ problems: [ResumeProblem], in resume: JSONValue) -> [String: Int] {
        problems.reduce(into: [:]) { counts, problem in
            for item in items(problem, in: resume) { counts[item.nodeID, default: 0] += 1 }
        }
    }

    /// What the last checks flag in the section, or that they found nothing.
    @ViewBuilder private func toFix(_ section: JSONValue) -> some View {
        if review != nil {
            let resume = library.current ?? .null
            let marks = marks
            let mine = mine(marks, resume)
            if !mine.isEmpty {
                Section {
                    ForEach(mine, id: \.key) { problem in
                        problemRow(problem, resume: resume)
                    }
                } header: {
                    ResumeHeading(title: "To fix")
                }
                .listRowBackground(Color.card)
            } else if ResumeOutlineView.standing(section, count: 0, marks: marks) == .clear {
                Section {
                    Label {
                        Text("No problems found")
                            .textStyle(.callout)
                            .foregroundStyle(.muted)
                    } icon: {
                        Image(icon: "lucide.check")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.progress)
                    }
                    .resumeBareRow()
                }
            }
        }
    }

    /// One problem: its label, problem and where it is (the items it concerns) across the row, then
    /// one text action under them: Fix with AI where Review offers it for this finding (AI on, the
    /// finding current), else Edit, which opens the first item it concerns.
    private func problemRow(_ problem: ResumeProblem, resume: JSONValue) -> some View {
        let aiOn = library.engine?.aiConfigured == true
        let finding = aiOn ? problem.findingID.flatMap { id in
            review?.currentFindings(generation: library.generation, aiOn: true).first { $0.text("id") == id }
        } : nil
        let items = Self.items(problem, in: resume)
        // A read-back miss's label already names its item ("Mills Lawn Care — dates").
        let named = { (name: String) in problem.label.contains(name) }
        // The banker's words name the role themselves, and its findings on the whole resume sit on
        // the first role: a where line under them would point at the wrong place.
        let place = problem.source == "banker" ? nil : Self.place(items.map(Self.title)).flatMap { named($0) ? nil : $0 }
        return VStack(alignment: .leading, spacing: Space.hair) {
            VStack(alignment: .leading, spacing: Space.hair) {
                if !problem.label.isEmpty {
                    Text(verbatim: problem.label)
                        .textStyle(.title)
                        .foregroundStyle(.inkStrong)
                }
                Text(verbatim: problem.problem)
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                if let place {
                    Text(verbatim: place)
                        .textStyle(.callout)
                        .foregroundStyle(.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let finding {
                ResumeTextAction(title: "Fix with AI", icon: "web.coach-mark") {
                    library.endTextEdit()
                    // Back to the tabs first: Coach is one of them.
                    dismiss()
                    fix(finding)
                }
                .disabled(fixBusy)
                .accessibilityLabel(Text(verbatim: "Fix with AI: \(problem.label)"))
                .accessibilityHint("Opens Coach on this item")
            } else if let first = items.first {
                ResumeTextAction(title: "Edit") {
                    library.endTextEdit()
                    added = first.nodeID
                }
                .accessibilityLabel(Text(verbatim: named(Self.title(first)) ? "Edit \(problem.label)" : "Edit \(problem.label), \(Self.title(first))"))
            }
        }
        .padding(.vertical, Space.tight)
        .transition(.opacity)
    }

    /// The section's items a problem concerns, each once, in the order of its fields; none for the
    /// section itself or contact details (their fields are on the section's page).
    static func items(_ problem: ResumeProblem, in resume: JSONValue) -> [JSONValue] {
        var ids: [String] = []
        for unit in problem.units {
            if let entry = ResumeFieldSheet.target(resume, unit.nodeID)?.entry, !ids.contains(entry) { ids.append(entry) }
        }
        return ids.compactMap { ResumeTree.node(resume, $0) }
    }

    /// Where a problem is, from its items' names: one name, two joined with "and", or the first
    /// and how many more; nil without one.
    static func place(_ names: [String]) -> String? {
        switch names.count {
        case 0: nil
        case 1: names[0]
        case 2: "\(names[0]) and \(names[1])"
        default: "\(names[0]) and \(names.count - 1) more"
        }
    }

    // MARK: Items

    private func items(_ section: JSONValue, title: String) -> some View {
        let entries = section["entries"]?.items ?? []
        let resume = library.current ?? .null
        let counts = review == nil ? [:] : Self.itemCounts(mine(marks, resume), in: resume)
        // The items come first, each with how much there is to fix in it: a long "To fix" above
        // them pushed the roles screens away (owner, 2026-11-11: nothing mostly a wall of rows).
        return List {
            Section {} header: { ResumePageHeading(title: title) }
            Section {
                if entries.isEmpty {
                    Text("No entries yet.")
                        .textStyle(.callout)
                        .foregroundStyle(.muted)
                        .listRowBackground(Color.card)
                }
                ForEach(entries, id: \.nodeID) { entry in
                    let label = ResumeRowLabel(title: Self.title(entry), detail: Self.detail(entry), hidden: entry.isHidden,
                                               toFix: counts[entry.nodeID] ?? 0)
                    SwiftUI.Group {
                        // A link in Edit mode draws its row dimmed; the row keeps its colours.
                        if editing {
                            label
                        } else {
                            NavigationLink { ResumeEntryView(entryID: entry.nodeID, review: review).plainBack() } label: { label }
                        }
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
                .onMove { from, to in ResumeNodes.move(entries, from: from, to: to, report: { report($0) }) }
                // Edit mode's delete control; no question, as the swipe's Delete (Undo brings it back).
                .onDelete { offsets in offsets.map { entries[$0].nodeID }.forEach(remove) }
                if let label = Self.addLabel(section) {
                    Button { add() } label: { ResumeAddLabel(title: label) }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.card)
                }
            } header: {
                // What the list holds, under the heading.
                if !entries.isEmpty { ResumeHeading(title: Self.itemsTitle(section)) }
            }
            toFix(section)
        }
        // A fixed finding leaves the list with the collapse motion (a fade with Reduce Motion).
        .animation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion),
                   value: marks.problems.map(\.key))
        #if os(iOS)
        .environment(\.editMode, $editMode)
        // The last item deleted in Edit mode: Edit goes with it, so Edit mode ends too.
        .onChange(of: entries.isEmpty) { _, empty in if empty { editMode = .inactive } }
        .listSectionSpacing(Space.loose)
        .toolbar {
            // Edit reorders the items, at the bar's trailing edge as the redesign has it (Figma 77):
            // the words in Prep Cyan, Done too, never the system's glyph (white on the light bar).
            if !entries.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) {
                            editMode = editing ? .inactive : .active
                        }
                    } label: {
                        Text(editing ? "Done" : "Edit")
                            .textStyle(.bodyMedium)
                            .foregroundStyle(.brand)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        #endif
    }

    /// The items list's heading: what the section's rows are.
    static func itemsTitle(_ section: JSONValue) -> String {
        ["experience": "Roles", "education": "Schools", "skills": "Lines"][section.nodeType] ?? "Items"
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
/// Hide or Show when there is more than one, under the page's heading and To fix.
private struct ResumePersonalForm<Top: View>: View {
    let section: JSONValue
    @ViewBuilder let top: Top

    @State private var library = ResumeLibrary.shared
    @Environment(\.resumeReport) private var report

    var body: some View {
        let entries = section["entries"]?.items ?? []
        Form {
            top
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

/// A page's title as its heading at the top of the scrolling content (Headline, Ink Strong), so
/// a long title wraps at every text size instead of being cut in the bar.
struct ResumePageHeading: View {
    let title: String

    var body: some View {
        Text(verbatim: title)
            .textStyle(.headline)
            .foregroundStyle(.inkStrong)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .textCase(nil)
            .resumeHeaderInset()
    }
}

/// The bar's eye on the section and item pages: the real page in a sheet. A plain glyph, no glass.
struct ResumePreviewButton: ToolbarContent {
    @Binding var showing: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button {
                ResumeLibrary.shared.endTextEdit()
                showing = true
            } label: {
                Image(icon: "lucide.eye")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Preview resume")
        }
        .sharedBackgroundVisibility(.hidden)
    }
}

/// A row's one text action (Fix with AI, Rewrite with AI, Edit): Prep Cyan medium callout led by
/// an optional glyph at the text's size, no pill, in a 44 pt target.
struct ResumeTextAction: View {
    let title: String
    var icon: String?
    let action: () -> Void

    init(title: String, icon: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: Space.hair) {
                if let icon { Image(icon: icon).accessibilityHidden(true) }
                Text(verbatim: title)
            }
            .textStyle(.calloutMedium)
            .foregroundStyle(.brand)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
    }
}
