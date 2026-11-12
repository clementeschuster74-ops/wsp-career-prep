import SwiftUI

// resume-builder/app/app.js `sectionEditor`, `itemActions` and the delete-section and rename flows
// (app.js:454-620, 5600-5650): the Edit tab's first level, the open resume's sections. The web
// expands each section in place; the design prototype (design/ResumeEditor.dc.html, level 1)
// drills in instead: sections, then a section's items (`ResumeSectionView`), then an item's
// fields (`ResumeEntryView`), each pushed on the stack with the system back button.
//
// On top, where the resume stands (the thesis of the 2026-11-11 rebuild: the next fix is one tap
// away): the score ring with the band and how many things the checks flag, opening Review.
// Each section row says what the section holds, as a count and never its text ("3 roles ·
// 11 bullets"), and how it stands by the engine's own checks: hidden, "2 to fix", or a check when
// the last check found nothing in it; nothing when there is no check. While a check runs for a
// newer edit the last marks stay, so they never flash away; a check needs the section's words to be
// as the checks saw them. The web's eye, pencil and ⋯ buttons
// are the row's swipe actions (Hide from resume or Show in resume, Delete) and its context menu
// (Rename section, Hide or Show, Delete section). The web's drag to reorder is the system Edit
// mode and, on the Mac, dragging a row; the contact section stays first, as the web keeps it.

struct ResumeOutlineView: View {
    let review: ResumeReview
    /// Opens the Review tab.
    let onReview: () -> Void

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

    init(review: ResumeReview, onReview: @escaping () -> Void) {
        self.review = review
        self.onReview = onReview
    }

    private var editing: Bool {
        #if os(iOS)
        editMode.isEditing
        #else
        false
        #endif
    }

    var body: some View {
        let resume = library.current ?? .null
        let sections = resume["sections"]?.items ?? []
        let aiOn = library.engine?.aiConfigured == true
        let marks = library.engine == nil ? .none : review.marks(for: resume, aiOn: aiOn)
        let counts = ResumeReview.counts(marks.problems, in: resume)
        List {
            if library.engine != nil, let score = ResumeReviewView.shown(review, resume, kind: .resume) {
                Section {
                    ResumeStandingRow(
                        score: score, toFix: marks.covered ? marks.problems.count : nil,
                        current: Self.checked(review, generation: library.generation, aiOn: aiOn), action: onReview)
                        .listRowBackground(Color.card)
                }
            }
            Section {
                ForEach(sections, id: \.nodeID) { section in
                    let label = ResumeSectionRow(
                        title: ResumeNodes.label(section, maxLength: .max),
                        holds: Self.holds(section),
                        standing: Self.standing(section, count: counts[section.nodeID] ?? 0, marks: marks))
                    SwiftUI.Group {
                        // In Edit mode a link draws its row dimmed, as if disabled: the row keeps
                        // its colours, with only the reorder handles and delete controls added.
                        if editing {
                            label
                        } else {
                            NavigationLink { ResumeSectionView(sectionID: section.nodeID, review: review).plainBack() } label: { label }
                        }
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
                .onMove { from, to in ResumeNodes.move(sections, from: from, to: to, report: { report($0) }) }
                // Edit mode's delete control asks first, as the swipe's Delete does.
                .onDelete { offsets in if let first = offsets.first { askDelete(sections[first].nodeID) } }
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
        .contentMargins(.top, Space.snug, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background(.page)
        .sheet(isPresented: $adding) {
            ResumeAddSectionSheet { added = $0 }
        }
        .navigationDestination(item: $added) { id in ResumeSectionView(sectionID: id, review: review).plainBack() }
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

    /// What a section holds, as a count, never its text: "2 schools", "3 roles · 11 bullets",
    /// "4 lines", "58 words" for a paragraph (a skills section of one unlabelled row), the contact
    /// fields filled in, "n items" for another kind, or "Empty". Only real words count, as the
    /// checks count them (`ResumeReview.hasText`): an empty or fill-in guide bullet, row or field
    /// is not counted.
    static func holds(_ section: JSONValue) -> String {
        let entries = (section["entries"]?.items ?? []).filter(ResumeReview.hasText)
        guard !entries.isEmpty else { return "Empty" }
        switch section.nodeType {
        case "personal":
            let filled = { (field: String) in entries.contains { ResumeReview.hasText($0[field] ?? .null) } }
            let website = entries.map { $0.text("website") }.first { ResumeReview.hasText(.string($0)) } ?? ""
            // The name goes without saying (it heads the page).
            let fields: [(String, String)] = [
                ("email", "Email"), ("phone", "Phone"), ("address", "Address"),
                ("website", website.lowercased().contains("linkedin") ? "LinkedIn" : "Website"), ("workPreferences", "Preferences"),
            ]
            let present = fields.filter { filled($0.0) }.map(\.1)
            return present.isEmpty ? "Name only" : present.joined(separator: dot)
        case "education":
            return count(entries.count, "school", "schools")
        case "experience":
            let bullets = entries.reduce(0) { $0 + bulletCount($1) }
            let roles = count(entries.count, "role", "roles")
            return bullets == 0 ? roles : roles + dot + count(bullets, "bullet", "bullets")
        case "skills":
            if entries.count == 1, ResumePageSketch.clean(entries[0].text("label")).isEmpty {
                let words = ResumePageSketch.clean(entries[0].text("value")).split(whereSeparator: \.isWhitespace).count
                return count(words, "word", "words")
            }
            return count(entries.count, "line", "lines")
        default:
            return count(entries.count, "item", "items")
        }
    }

    /// " · " held to the word before it, so a wrapped line never starts with the dot.
    private static let dot = "\u{00A0}· "

    private static func count(_ number: Int, _ one: String, _ many: String) -> String {
        "\(number) \(number == 1 ? one : many)"
    }

    /// The bullets with words under a node, in transaction groups too.
    private static func bulletCount(_ node: JSONValue) -> Int {
        (node["bullets"]?.items ?? []).reduce(0) {
            $0 + ($1.nodeType == "bullet" ? (ResumeReview.hasText($1["text"] ?? .null) ? 1 : 0) : bulletCount($1))
        }
    }

    /// How a section stands: hidden first, then what the checks flag in it; a check only where the
    /// checks covered it and its words are as they saw them (`ResumeMarks.clear`). Never a check
    /// without one.
    static func standing(_ section: JSONValue, count: Int, marks: ResumeMarks) -> ResumeSectionRow.Standing {
        if ResumeTree.editorHidden(section) { return .hidden }
        if count > 0 { return .toFix(count) }
        return marks.clear(section, count: count) ? .clear : .none
    }

    /// Whether the last checks saw this version of the resume (none is still running for a newer edit).
    static func checked(_ review: ResumeReview, generation: Int, aiOn: Bool) -> Bool {
        review.analyzed == generation && (!aiOn || review.reviewed == generation || review.qualityError != nil)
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

/// Where the resume stands, above its sections: the score ring, the band in its tone and how many
/// things the checks flag ("3 to fix" or "Nothing to fix"), with a chevron; the whole row opens
/// Review. The ring fills to a new score and the count rolls to its new number (fades with Reduce
/// Motion). When the last thing to fix goes while the editor is open, the ring and its check scale
/// in from 80% (fade in with Reduce Motion), with a success haptic and "Nothing left to fix." spoken.
struct ResumeStandingRow: View {
    let score: Int
    /// Nil until the checks have had their say (the count would be short).
    let toFix: Int?
    /// The checks saw this version of the resume (none runs for a newer edit).
    let current: Bool
    let action: () -> Void

    /// The count at the last current check; nil until there is one, so a page that opens clean
    /// says nothing.
    @State private var was: Int?
    /// How many times the page came clean here: each one draws the ring anew and plays the haptic.
    @State private var cleaned = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The ring grows with the text beside it, up to 64 pt; its line and glyph in proportion.
    @ScaledMetric(relativeTo: .headline) private var ringSize: CGFloat = 40

    /// Whether the page just came clean: a current check found nothing after one that found something.
    nonisolated static func cameClean(was: Int?, now: Int, current: Bool) -> Bool {
        current && now == 0 && (was ?? 0) > 0
    }

    private struct Check: Equatable {
        let toFix: Int?
        let current: Bool
    }

    var body: some View {
        let tone = ResumeReview.tone(score)
        let ring = min(ringSize, 64)
        let band = Text(verbatim: tone.band)
            .textStyle(.title)
            .foregroundStyle(ResumeReviewView.color(tone))
        let words = toFix.map { $0 == 0 ? "Nothing to fix" : "\($0) to fix" }
        let count = Text(verbatim: words ?? "")
            .textStyle(.callout)
            .foregroundStyle(.muted)
            .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(toFix ?? 0)))
            .motion(Motion.control, value: toFix)
        Button(action: action) {
            HStack(spacing: Space.snug) {
                ResumeScoreRing(score: score, tone: ResumeReviewView.color(tone), icon: "lucide.clipboard-check",
                                lineWidth: ring / 10, iconSize: ring * 15 / 40)
                    .frame(width: ring, height: ring)
                    .id(cleaned)
                    .transition(.asymmetric(insertion: reduceMotion ? .opacity : .scale(scale: 0.8), removal: .identity))
                // Side by side, stacked when they don't fit (large text).
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Space.tight) { band; count }
                    VStack(alignment: .leading, spacing: Space.hair) { band; count }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(icon: "lucide.chevron-right")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, Space.tight)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Resume score: \(tone.band)" + (words.map { ", \($0.lowercased())" } ?? "")))
        .accessibilityHint("Opens Review")
        .accessibilityAddTraits(.isButton)
        .sensoryFeedback(.success, trigger: cleaned)
        .onChange(of: Check(toFix: toFix, current: current), initial: true) { _, now in
            guard let count = now.toFix, now.current else { return }
            defer { was = count }
            guard Self.cameClean(was: was, now: count, current: now.current) else { return }
            withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) { cleaned += 1 }
            AccessibilityNotification.Announcement("Nothing left to fix.").post()
        }
    }
}

/// A section's row: its title, what it holds in one Muted line, and how it stands at the trailing
/// edge (under the count line at accessibility sizes). VoiceOver reads them in that order.
struct ResumeSectionRow: View {
    enum Standing: Equatable {
        case hidden, toFix(Int), clear, none
    }

    let title: String
    let holds: String
    let standing: Standing

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .center, spacing: Space.snug) {
            VStack(alignment: .leading, spacing: Space.hair) {
                Text(verbatim: title)
                    .textStyle(.title)
                    .foregroundStyle(standing == .hidden ? Color.muted : Color.inkStrong)
                Text(verbatim: holds)
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                if typeSize.isAccessibilitySize { mark }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize { mark }
        }
        .padding(.vertical, Space.tight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [title, holds, spoken].compactMap { $0 }.joined(separator: ", ")))
    }

    private var spoken: String? {
        switch standing {
        case .hidden: "Hidden from resume"
        case .toFix(let count): "\(count) to fix"
        case .clear: "No problems found"
        case .none: nil
        }
    }

    @ViewBuilder private var mark: some View {
        switch standing {
        case .hidden:
            Image(icon: "web.rb-eye-off")
                .font(.system(size: 15))
                .foregroundStyle(.iconMuted)
        case .toFix(let count):
            Text(verbatim: "\(count) to fix")
                .textStyle(.calloutMedium)
                .foregroundStyle(.shaky)
        case .clear:
            Image(icon: "lucide.check")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.progress)
        case .none:
            EmptyView()
        }
    }
}

/// A row's title, dimmed with the web's eye-off mark when it's hidden from the resume, and an
/// optional second line (an item's role and dates).
struct ResumeRowLabel: View {
    let title: String
    var detail = ""
    let hidden: Bool
    /// How many problems the last checks flag in it: shown as the sections' rows show theirs.
    var toFix = 0

    @Environment(\.dynamicTypeSize) private var typeSize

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
                if toFix > 0, typeSize.isAccessibilitySize { count }
            }
            if hidden {
                Image(icon: "web.rb-eye-off")
                    .font(.system(size: 15))
                    .foregroundStyle(.iconMuted)
            }
            if toFix > 0, !typeSize.isAccessibilitySize {
                Spacer(minLength: Space.tight)
                count
            }
        }
        .padding(.vertical, Space.tight)
        .accessibilityElement(children: .combine)
        .accessibilityValue(hidden ? Text("Hidden from resume") : Text(verbatim: ""))
    }

    private var count: some View {
        Text(verbatim: "\(toFix) to fix")
            .textStyle(.calloutMedium)
            .foregroundStyle(.shaky)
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
