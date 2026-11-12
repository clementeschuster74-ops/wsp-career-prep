import SwiftUI

// src/components/questions/StudySets.tsx.
//
// StudySetsView: the Questions' Sets tab (FEATURES Q-41 to Q-48, Q-50, Q-51): the student's study
// sets, newest first. A set opens on its own screen, `StudySetScreen` (`Route.studySet(id:)`, the
// web's `?list=set&set=<id>`): the set as a list in its own order, stepped through in that order
// from its questions (Practice in order, or a row). Sets are made here (New set, or Make a set with
// AI through the Coach, each opening the new set) or from a question's ⋯ menu (AddToSetSheet, Q-52,
// which QuestionDetailView presents).
//
// The Question Bank owns the screen's header (title, the tabs) and passes it in `header`; it rides
// in the list's first row so the whole screen scrolls as one, as YourListView does.
//
// iPhone presentation (the web at 375 px, shot mobile/*/21-questions-sets): the same one column.
// - List of sets: nothing moved. "New set" and "Make a set with AI" stay right-aligned above the
//   rows (stacked, still right-aligned, when they don't fit side by side at large text sizes). Each
//   set is a system `List` row: the web's name, meta line and chevron, `card-border` separators.
// - One set is pushed, where the web swaps the page in place: the set's name is the bar's title
//   over the system back button (the web's "‹ All sets"), and Set actions (Rename…, Delete…) the
//   bar's menu (the web's ⋯ beside the heading); the page shows the count, Practice in order and
//   the questions as YourListView's rows. The same on iPad and Mac.
// - Dialogs are system sheets holding a `Form` (title in the bar, Cancel / Save or Make set in the
//   toolbar, Done alone in Add to set). Make a set with AI's Questions and Mix are two select
//   rows (the web's panel, not the system's glass menu) on their own rows, not the web's 1 : 2 pair of selects. Delete asks with the system
//   alert (`Confirm`).
// iPad and Mac follow Laptop L: the same column at up to 1120 pt inside the page gutter.
//
// Native touches:
// - A set row has a trailing swipe "Delete…" and a context menu Rename… / Delete…, the same actions
//   as the set's own Set actions menu (gestures add to it, never replace it).
// - Set actions is the web's `ActionMenu` (`ellipsis`), not the system's glass menu; with no sets the
//   tab is a start composition (`start`); a set's empty and missing states are a centred empty
//   state (`SetsEmpty`) with the web's copy and buttons.
// - Add to set's sets are system toggles: the switch on iPhone and iPad, a checkbox on the Mac; the
//   per-set count rolls with `.numericText()` (a fade with Reduce Motion), with a selection haptic.
// - Sheets can't be swiped away while they hold an edit (`interactiveDismissDisabled`); Cancel
//   still closes them. New set and Rename open at the medium detent.
// - System focus, hover and press everywhere; no hand-drawn rings or fills.
struct StudySetsView<Header: View>: View {
    let header: Header

    init(@ViewBuilder header: () -> Header) {
        self.header = header()
    }

    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roleStore
    @Environment(Router.self) private var router
    @Environment(\.content) private var content
    @Environment(\.isRegularWidth) private var isRegularWidth

    @State private var dialog: Dialog?
    @State private var confirm: Confirm?
    @State private var width: CGFloat = 0

    /// The web's `dialog` state, less Delete, which is the `Confirm` alert. Rename names its set,
    /// so a row's context menu can rename any set.
    private enum Dialog: Identifiable {
        case new, ai
        case rename(String)

        var id: String {
            switch self {
            case .new: "new"
            case .ai: "ai"
            case .rename(let id): "rename-\(id)"
            }
        }
    }

    /// The web's `--workspace-gutter`: 12 pt on phones, clamp(28, 3.5vw, 64) wider.
    private var gutter: CGFloat { isRegularWidth ? min(max(28, width * 0.035), 64) : Space.gutter }
    /// A set row's side inset: the gutter, or more to keep the 1120 pt column centered.
    private var side: CGFloat { max(gutter, (width - 1120) / 2) }

    var body: some View {
        setsPage
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .sheet(item: $dialog) { dialogSheet($0) }
            .confirm($confirm)
    }

    // MARK: - The list of sets (Q-41, Q-42)

    private var setsPage: some View {
        let sets = Progress.setsByDate(progress.state)
        return pageList(label: "Your sets") {
            SwiftUI.Section {
                header.modifier(SetsColumn(gutter: gutter))
                if sets.isEmpty {
                    start
                } else {
                    setsActions
                        .padding(.vertical, 20)
                        .modifier(SetsColumn(gutter: gutter))
                }
            }
            .listSectionSeparator(.hidden)
            if !sets.isEmpty {
                SwiftUI.Section {
                    ForEach(sets) { s in setRow(s) }
                }
                .listSectionSeparator(.hidden)
                // The ready-made sets not made yet, so a tab with one set isn't an empty screen.
                SwiftUI.Section {
                    ready(without: Set(sets.map(\.name)))
                }
                .listSectionSeparator(.hidden)
            }
        }
    }

    /// No sets yet: the two ways to make one, Make a set with AI as the 3D primary and New set
    /// under it as the outline secondary, then ready-made sets from the student's own marks and
    /// the role's topics (`StudySetStarts`), each made and opened at a tap. Separate List rows, so
    /// one tap never runs two buttons (a List row runs its button).
    @ViewBuilder private var start: some View {
        Button { dialog = .ai } label: {
            Label { Text("Make a set with AI") } icon: { CoachMark(size: 20) }
                .labelStyle(.chip)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(ChunkyButtonStyle())
        .frame(maxWidth: 560)
        // As far under the tabs as My questions' start (its pinned tabs bring 8 pt of their own).
        .padding(.top, Space.loose)
        .modifier(SetsColumn(gutter: gutter))
        Button { dialog = .new } label: { Text("New set").frame(maxWidth: .infinity) }
            .pillButton(.secondary, size: .large)
            .frame(maxWidth: 560)
            .padding(.top, Space.snug)
            .modifier(SetsColumn(gutter: gutter))
        ready(without: [])
    }

    /// "Ready to study": the ready-made sets, but those whose name a set of the student's has.
    @ViewBuilder private func ready(without taken: Set<String>) -> some View {
        let starts = StudySetStarts.starts(roleStore.role, progress.state, in: content).filter { !taken.contains($0.name) }
        if !starts.isEmpty {
            Text("Ready to study")
                .textStyle(.title1)
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 560, alignment: .leading)
                .padding(.top, Space.section)
                .modifier(SetsColumn(gutter: gutter))
            // The rows lead with a 20 pt icon, so the hairlines start at their titles.
            HomeRowGroup(inset: Space.base + 20 + Space.snug) {
                ForEach(starts) { s in StartRow(start: s) { make(s) } }
            }
            .homeGroupCard(.plain)
            .motion(Motion.disclosure, value: starts)
            .frame(maxWidth: 560)
            .padding(.top, Space.snug)
            .modifier(SetsColumn(gutter: gutter))
        }
    }

    /// A ready-made set, made as New set makes one (with its questions) and opened the same way.
    private func make(_ s: StudySetStarts.Start) {
        guard let made = try? progress.saveSet(name: s.name, items: s.ids) else { return }
        open(made.id)
    }

    private var newSetButton: some View {
        Button { dialog = .new } label: { Text("New set").pillLabel(size: 13.5, sides: 2) }
            .pillButton(.secondary)
    }

    /// `flex flex-wrap items-center justify-end gap-2`: New set, then Make a set with AI.
    private var setsActions: some View {
        let newSet = newSetButton
        // On one line when the words fit; else one under the other, their words wrapping at the
        // largest text sizes (fixed, they ran off the screen).
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                newSet.fixedSize()
                aiButton.fixedSize()
            }
            VStack(alignment: .trailing, spacing: 8) {
                newSet
                aiButton
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var aiButton: some View {
        Button { dialog = .ai } label: {
            // The chip style: in a List row the automatic one draws the icon alone.
            Label { Text("Make a set with AI") } icon: { CoachMark(size: 18) }
                .labelStyle(.chip)
                .pillLabel(.medium, size: 13.5, sides: 0)
        }
        .pillButton(.primary)
    }

    /// One set, laid out like a question's row: its name, its meta line, the chevron (`px-3`,
    /// `py-5`), between `card-border` separators (`divide-y border-y`).
    private func setRow(_ s: Progress.StudySet) -> some View {
        let count = StudySets.questionsByIds(s.items, progress.state, in: content).count
        return Button { open(s.id) } label: {
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    // 15 pt medium at `leading-[1.55]`, break-words.
                    Text(s.name)
                        .font(.inter(.medium, size: 15, relativeTo: .body))
                        .lineSpacing(5)
                        .foregroundStyle(.inkStrong)
                    SetMeta(count: count, byCoach: s.by == .ai)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 8)
                MetaSymbol("lucide.chevron-right", size: 18, weight: .semibold)
                    .foregroundStyle(.iconMuted)
                    .frame(width: 44, height: 44)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 20)
            .contentShape(.rect)
        }
        #if os(iOS)
        // The system row: the whole row highlights under a finger and the pointer.
        .buttonStyle(.automatic)
        #else
        .buttonStyle(.borderless)
        #endif
        .accessibilityElement(children: .combine)
        .listRowInsets(EdgeInsets(top: 0, leading: side, bottom: 0, trailing: side))
        .listRowBackground(Color.page)
        .listRowSeparator(.visible)
        .listRowSeparatorTint(.cardBorder)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .alignmentGuide(.listRowSeparatorTrailing) { $0.width }
        // Delete from the long-press menu only: a sideways swipe changes tabs (owner, 2026-11-08).
        .contextMenu {
            Button { dialog = .rename(s.id) } label: { Label("Rename…", icon: "lucide.pencil") }
            Button(role: .destructive) { askDelete(s) } label: { Label("Delete…", icon: "lucide.trash") }
        }
    }

    /// Opens one set on its own screen (`StudySetScreen`), over this list.
    private func open(_ id: String) {
        router.open(.studySet(id: id))
    }

    private func askDelete(_ set: Progress.StudySet) {
        confirm = deleteConfirm(set) { progress.deleteSet(set.id) }
    }

    // MARK: - Dialogs

    @ViewBuilder private func dialogSheet(_ dialog: Dialog) -> some View {
        switch dialog {
        case .new:
            NameSheet(title: "New set", name: "") { name in
                guard let made = try? progress.saveSet(name: name) else { return false }
                open(made.id)
                return true
            }
        case .ai:
            AISetSheet { made in open(made.id) }
        case .rename(let id):
            if let s = progress.state.sets[id] {
                NameSheet(title: "Rename set", name: s.name) { name in
                    (try? progress.saveSet(id: s.id, name: name)) != nil
                }
            }
        }
    }
}

extension StudySetsView where Header == EmptyView {
    init() {
        self.init(header: { EmptyView() })
    }
}

// MARK: - Shared layout

/// A ready-made set's row, Home's list row with a lead: the set's icon (Icon Muted, 20 pt), its
/// name, how many questions, then Home's chevron. At accessibility sizes the name gets the width
/// after the icon and the count ends a line under it, as `HomeRow` stacks.
private struct StartRow: View {
    let start: StudySetStarts.Start
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title3) private var glyph: CGFloat = 20

    var body: some View {
        Button(action: action) {
            HStack(alignment: typeSize.isAccessibilitySize ? .firstTextBaseline : .center, spacing: Space.snug) {
                icon
                    .font(.system(size: glyph))
                    .foregroundStyle(.iconMuted)
                    .frame(width: glyph)
                    .accessibilityHidden(true)
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: Space.tight) {
                        title
                        HStack(spacing: Space.tight) {
                            count
                            Spacer(minLength: 0)
                            HomeChevron()
                        }
                    }
                } else {
                    title.frame(maxWidth: .infinity, alignment: .leading)
                    count
                    HomeChevron()
                }
            }
            .padding(.horizontal, Space.base)
            .padding(.vertical, Space.snug)
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(start.name), \(StudySets.countLabel(start.ids.count))")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private var icon: some View {
        switch start.kind {
        case .weak: Image(icon: StudyMark.weak.symbol)
        case .starred: Image(icon: StudyMark.star.symbol)
        case .topic(let topic): Image(icon: TopicIcon.name(topic))
        }
    }

    private var title: some View {
        Text(verbatim: start.name)
            .textStyle(.title)
            .foregroundStyle(.inkStrong)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var count: some View {
        Text(verbatim: start.ids.count.formatted())
            .textStyle(.callout)
            .monospacedDigit()
            .foregroundStyle(.muted)
    }
}

/// The empty state's `h2` (15 pt semibold, ink-strong) and its line (13.5 pt, card-body).
/// An empty state in the web's words: a line icon, the title, the text, then its buttons at their
/// own size, side by side or stacked when they don't fit. Not the system's ContentUnavailableView:
/// in a List row its action area squeezed a pill into a tall bar with no words (owner, 2026-10-23).
/// A set's meta (StudySets.tsx `SetMeta`): a checklist and how many questions, and the Coach's mark
/// when it made the set; the words are tooltips and VoiceOver's.
private struct SetMeta: View {
    let count: Int
    let byCoach: Bool

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                MetaSymbol("lucide.list-checks", size: 16).foregroundStyle(.iconMuted)
                Text(verbatim: count.formatted()).monospacedDigit()
            }
            .help(StudySets.countLabel(count))
            if byCoach {
                CoachMark(size: 16).foregroundStyle(.iconMuted).help("Made by the Coach")
            }
        }
        .font(.inter(.regular, size: 13, relativeTo: .footnote))
        .foregroundStyle(.muted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StudySets.countLabel(count) + (byCoach ? ", made by the Coach" : ""))
    }
}

private struct SetsEmpty<Actions: View>: View {
    @Environment(\.isRegularWidth) private var isRegularWidth
    let icon: String?
    let title: String
    var text: String?
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 8) {
            if let icon {
                // The empty state's 48 pt glyph (Figma 11, 12).
                Image(icon: icon)
                    .font(.system(size: 44, weight: .regular))
                    .foregroundStyle(.iconMuted)
                    .padding(.bottom, 4)
                    .accessibilityHidden(true)
            }
            emptyTitle(title)
            if let text { emptyText(text) }
            // One action over the next, 12 apart, as the redesign's empty states.
            VStack(spacing: Space.snug) { actions }
                .padding(.top, Space.snug)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 440)
        .frame(maxWidth: .infinity)
        // About where the middle of the screen sits on a phone (Figma 12).
        .padding(.top, isRegularWidth ? 40 : 120)
        .padding(.bottom, 40)
    }
}

@MainActor private func emptyTitle(_ text: String) -> some View {
    Text(text)
        .textStyle(.title1)
        .foregroundStyle(.inkStrong)
}

@MainActor private func emptyText(_ text: String) -> some View {
    Text(text)
        .textStyle(.body)
        .foregroundStyle(.cardBody)
}

/// A plain `List` on the page colour, so the header and the rows scroll as one; VoiceOver
/// hears it as one container named `label` (the web's `<ul aria-label>`).
@MainActor @ViewBuilder private func pageList<Rows: View>(label: String?, @ViewBuilder _ rows: () -> Rows) -> some View {
    let list = List {
        rows()
    }
    .listStyle(.plain)
    .scrollContentBackground(.hidden)
    .background(.page)
    .environment(\.defaultMinListRowHeight, 0)
    // The page's `pb-16`.
    .contentMargins(.bottom, 64, for: .scrollContent)
    // A List row with several default-styled buttons fires all of them on one tap (iOS).
    .buttonStyle(.plain)
    if let label {
        list.accessibilityElement(children: .contain).accessibilityLabel(label)
    } else {
        list
    }
}

/// Delete "{name}"?, as the web asks it (StudySets.tsx:64); `then` deletes and moves on.
private func deleteConfirm(_ set: Progress.StudySet, then: @escaping @MainActor () -> Void) -> Confirm {
    Confirm(
        title: "Delete “\(set.name)”?",
        message: "The set goes; its questions, and your marks and notes on them, stay.",
        action: "Delete",
        role: .destructive,
        onConfirm: then
    )
}

// MARK: - One set, pushed

/// One set on its own screen (Q-44 to Q-48), pushed from the list of sets (`Route.studySet(id:)`,
/// the web's `?list=set&set=<id>`). The set's name is the bar's title over the system back button,
/// and Set actions (Rename…, Delete…) the bar's menu, where the web has "‹ All sets", the heading
/// and its ⋯ in the page. The page shows the count, Practice in order and the questions in the
/// set's order; each question's page steps through the set. Deleting the set goes back to the list.
struct StudySetScreen: View {
    let id: String

    /// Explicit, because the private state below would make the memberwise init file-private.
    init(id: String) {
        self.id = id
    }

    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roleStore
    @Environment(Router.self) private var router
    @Environment(\.content) private var content
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dismiss) private var dismiss

    @State private var renaming = false
    @State private var confirm: Confirm?
    @State private var quickId: String?
    @State private var width: CGFloat = 0

    private var set: Progress.StudySet? { progress.state.sets[id] }
    /// The web's `--workspace-gutter`: 12 pt on phones, clamp(28, 3.5vw, 64) wider.
    private var gutter: CGFloat { isRegularWidth ? min(max(28, width * 0.035), 64) : Space.gutter }

    var body: some View {
        page
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .navigationTitle(Text(verbatim: set?.name ?? ""))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                if let set {
                    ScreenControls { actions(set) }
                }
            }
            .sheet(isPresented: $renaming) {
                if let set {
                    NameSheet(title: "Rename set", name: set.name) { name in
                        (try? progress.saveSet(id: set.id, name: name)) != nil
                    }
                }
            }
            .confirm($confirm)
    }

    @ViewBuilder private var page: some View {
        if let set {
            let questions = StudySets.questionsByIds(set.items, progress.state, in: content)
            if questions.isEmpty {
                pageList(label: set.name) {
                    top(set, questions: questions).modifier(SetsColumn(gutter: gutter))
                    SetsEmpty(
                        icon: "lucide.list-plus", title: "No questions in this set yet",
                        text: "Open any question and choose Add to set from its ⋯ menu."
                    ) {
                        Button("Browse questions", action: browse)
                            .pillButton(.primary)
                            .fixedSize()
                    }
                    .modifier(SetsColumn(gutter: gutter))
                }
            } else {
                YourListView(
                    label: set.name,
                    role: roleStore.role,
                    questions: questions,
                    quickId: quickId,
                    onQuickToggle: { quickId = $0 },
                    list: StudySets.setView(set.id),
                    header: { top(set, questions: questions) }
                )
            }
        } else {
            SetsEmpty(icon: nil, title: "This set no longer exists") { EmptyView() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.page)
        }
    }

    /// The set's count, then Practice in order while it has questions (`mt-2`).
    private func top(_ set: Progress.StudySet, questions: [Question]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SetMeta(count: questions.count, byCoach: set.by == .ai)
            // Its two ways to practice, together on a row of their own.
            HStack(spacing: 8) {
                if let first = questions.first {
                    Button {
                        router.open(.question(number: first.number, list: StudySets.setView(set.id)))
                    } label: {
                        Label("Practice in order", icon: "lucide.play")
                            .pillLabel(.medium, size: 13.5, sides: 0)
                    }
                    .pillButton(.primary)
                }
                // A mock asks the bank's questions; the student's own (MY-1…) can't be asked in one.
                let askable = questions.map(\.number).filter { content.question(number: $0) != nil }
                if !askable.isEmpty {
                    Button {
                        CoachMode.openMockList(set.name, askable, in: content, router: router)
                    } label: {
                        Label("Mock interview", icon: "lucide.users-round")
                            .pillLabel(.medium, size: 13.5, sides: 0)
                    }
                    .pillButton(.secondary)
                }
            }
        }
        .padding(.top, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Set actions, the bar's menu.
    private func actions(_ set: Progress.StudySet) -> some View {
        ActionMenu(title: "Set actions", items: [
            ActionMenuItem(label: "Rename…", icon: "lucide.pencil") { renaming = true },
            ActionMenuItem(label: "Delete…", icon: "lucide.trash", destructive: true) {
                confirm = deleteConfirm(set) {
                    progress.deleteSet(set.id)
                    dismiss()
                }
            },
        ]) {
            Label("Set actions", icon: "lucide.ellipsis")
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .help("More")
    }

    /// Browse questions: back to the list, showing All questions.
    private func browse() {
        router.questionView = QuestionView()
        dismiss()
    }
}

// MARK: - Logic

/// The Sets tab's pure parts, nonisolated so tests and other files can call them.
enum StudySets {
    /// "1 question", "3 questions".
    nonisolated static func countLabel(_ n: Int) -> String {
        "\(n) \(n == 1 ? "question" : "questions")"
    }

    /// The Question Bank's state for the list of sets (`""`) or one set: what `setsUrl(id)` reads
    /// back as (`?list=sets`, `?list=set&set=<id>`). A question opened from it steps through the set.
    nonisolated static func setView(_ id: String) -> QuestionView {
        var view = QuestionView()
        view.yours = false
        view.set = id
        return view
    }

    /// src/data/questions.ts `questionsByIds`: each id as a bank question, else the student's own,
    /// in the given order; ids that are neither are dropped.
    nonisolated static func questionsByIds(_ ids: [String], _ p: Progress.State, in catalog: Catalog) -> [Question] {
        ids.compactMap { id in catalog.question(id: id) ?? p.mine[id].map(Progress.asQuestion) }
    }

    /// An `<input maxLength>`: at most `limit` UTF-16 code units, as JavaScript counts them.
    nonisolated static func clamp(_ text: String, _ limit: Int) -> String {
        guard text.utf16.count > limit else { return text }
        var text = text
        while text.utf16.count > limit { text.removeLast() }
        return text
    }

    /// Add to set's New set: a set named `name` (trimmed) holding just this question. Nothing for a
    /// blank name; true when it was made.
    @MainActor @discardableResult
    static func makeSet(named name: String, with questionId: String, progress: ProgressStore) -> Bool {
        let name = Utils.trim(name)
        guard !name.isEmpty else { return false }
        return (try? progress.saveSet(name: name, items: [questionId])) != nil
    }
}

/// "Make a set with AI": the Coach's study-playlist generator (runtime/coach/scripts/
/// study-playlist-generation.mjs, through the gateway) picks questions from the bank for a
/// description and orders them from foundations to advanced. Nothing is saved unless it answers
/// with a set; every failure says so plainly.
enum StudySetAI {
    static let path = "/coach-api/study-playlists/generate"

    enum Mix: String, CaseIterable, Sendable {
        case technical
        case fullInterview = "full-interview"
        case behavioral

        var label: String {
            switch self {
            case .technical: "Technical"
            case .fullInterview: "Full interview"
            case .behavioral: "Behavioral & fit"
            }
        }
    }

    static let SIZES = [10, 20, 30]
    static let MAX_DESCRIPTION = 1000
    /// The web sets no deadline of its own (only closing the dialog stops it); the gateway gives the
    /// Coach up to 600 s, so URLSession's 60 s idle default mustn't cut a slow answer short.
    static let idleTimeout: TimeInterval = 600

    static let UNREACHABLE =
        "Couldn’t reach the Coach, so no set was made. Check your connection and try again, or add questions to a set yourself."
    static let FAILED: [String: String] = [
        "unavailable":
            "The Coach’s AI isn’t available right now, so no set was made. Try again later, or add questions to a set yourself.",
        "forbidden":
            "The Coach’s AI isn’t available right now, so no set was made. Try again later, or add questions to a set yourself.",
        "rate_limited": "The Coach is busy. Wait a minute and try again.",
        "insufficient_candidates":
            "Not enough questions match that. Describe it more broadly, or ask for fewer questions.",
        "stale_catalog":
            "The Coach is using a different version of the questions. Reload the page and try again.",
    ]
    static let UNREADABLE = "The Coach’s answer couldn’t be read, so no set was made. Try again."

    struct Request: Encodable, Sendable {
        struct Shape: Encodable, Sendable {
            var kind: String
        }

        var schemaVersion = 1
        var requestId: String
        var description: String
        var count: Int
        var shape: Shape
        /// The catalog the generator checks requests against, read from the gateway at runtime.
        var catalogVersion: String
    }

    enum Outcome: Equatable, Sendable {
        /// The Coach's title and its questions as the bank's ids, in its order.
        case made(name: String, items: [String])
        case failed(String)
    }

    static func request(_ body: Request, baseURL: URL) -> URLRequest? {
        guard let json = try? JSONEncoder().encode(body),
              let url = URL(string: path, relativeTo: baseURL)?.absoluteURL
        else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = idleTimeout
        request.httpBody = json
        return request
    }

    /// Asks the Coach for a set. nil when the calling task was cancelled (the dialog closed): the
    /// web's aborted request, which shows nothing. No gateway is the web's unreachable Coach.
    static func generate(
        _ body: Request,
        baseURL: URL?,
        ownerKey: @escaping @Sendable (URL) -> String?,
        transport: APIClient.Transport,
        in catalog: Catalog
    ) async -> Outcome? {
        guard let baseURL, let request = request(body, baseURL: baseURL) else { return .failed(UNREACHABLE) }
        // A paid path: the owner key goes along when there is one, with redirects refused.
        let (owned, refuses) = APIClient.withOwnerKey(request, gateway: baseURL) { ownerKey(baseURL) }
        let reply: (Data, URLResponse)
        do {
            reply = try await transport(owned, refuses)
        } catch {
            return Task.isCancelled ? nil : .failed(UNREACHABLE)
        }
        guard !Task.isCancelled else { return nil }
        guard let http = reply.1 as? HTTPURLResponse else { return .failed(UNREACHABLE) }
        return outcome(status: http.statusCode, body: reply.0, in: catalog)
    }

    /// The web's reading of the reply: a body that isn't JSON (or is JSON's null, false, 0 or "")
    /// is an unreachable Coach; an error status says why by its `code`; a success needs a string
    /// `title` and at least one `questionIds` number the bank knows (unknown ones are dropped).
    static func outcome(status: Int, body: Data, in catalog: Catalog) -> Outcome {
        guard let json = try? JSONSerialization.jsonObject(with: body, options: [.fragmentsAllowed]),
              truthy(json)
        else { return .failed(UNREACHABLE) }
        let object = json as? [String: Any]
        guard (200..<300).contains(status) else {
            let code = object?["code"] as? String
            return .failed(code.flatMap { FAILED[$0] } ?? FAILED["unavailable"]!)
        }
        // The Coach names questions by number (ACC-12); sets keep the app's ids.
        let items = (object?["questionIds"] as? [Any] ?? []).compactMap { n in
            (n as? String).flatMap { catalog.question(number: $0)?.id }
        }
        guard let title = object?["title"] as? String, !items.isEmpty else { return .failed(UNREADABLE) }
        return .made(name: title, items: items)
    }

    /// JavaScript's truthiness for a parsed JSON value.
    private static func truthy(_ value: Any) -> Bool {
        switch value {
        case is NSNull: false
        case let s as String: !s.isEmpty
        case let n as NSNumber: n.doubleValue != 0
        default: true
        }
    }
}

/// The Make a set with AI dialog's state: what to practice, how many, the mix, and how the last
/// request went. Closing the dialog cancels a request under way.
@MainActor @Observable
final class AISetModel {
    var practice = ""
    var count = StudySetAI.SIZES[0]
    var mix = StudySetAI.Mix.technical
    private(set) var busy = false
    private(set) var error = ""

    @ObservationIgnored private var task: Task<Void, Never>?
    private let transport: APIClient.Transport
    private let baseURL: @Sendable () -> URL?
    private let ownerKey: @Sendable (URL) -> String?
    private let catalogVersion: @Sendable () async -> String?

    init(
        transport: @escaping APIClient.Transport = APIClient.live,
        baseURL: @escaping @Sendable () -> URL? = { GatewaySettings.baseURL },
        ownerKey: @escaping @Sendable (URL) -> String? = { OwnerKey.read(for: $0) },
        catalogVersion: @escaping @Sendable () async -> String? = { await CatalogVersion.shared.current() }
    ) {
        self.transport = transport
        self.baseURL = baseURL
        self.ownerKey = ownerKey
        self.catalogVersion = catalogVersion
    }

    /// Asks the Coach, unless a request is under way or there's nothing to ask; saves the set it
    /// answers with (made by the Coach) and hands it to `onMade`. On failure the message shows and
    /// the form can be sent again. Returns the request's task.
    @discardableResult
    func submit(
        progress: ProgressStore,
        in catalog: Catalog,
        onMade: @escaping @MainActor (Progress.StudySet) -> Void
    ) -> Task<Void, Never>? {
        let text = Utils.trim(practice)
        guard !busy, !text.isEmpty else { return nil }
        busy = true
        error = ""
        let (count, kind) = (self.count, mix.rawValue)
        let base = baseURL()
        let ownerKey = self.ownerKey
        let transport = self.transport
        let catalogVersion = self.catalogVersion
        let task = Task { @MainActor [weak self] in
            // Without the gateway's catalog version the request can't be checked: the Coach is unreachable.
            let outcome: StudySetAI.Outcome?
            if let version = await catalogVersion() {
                let body = StudySetAI.Request(
                    requestId: UUID().uuidString.lowercased(),
                    description: text,
                    count: count,
                    shape: .init(kind: kind),
                    catalogVersion: version
                )
                outcome = await StudySetAI.generate(body, baseURL: base, ownerKey: ownerKey, transport: transport, in: catalog)
            } else {
                outcome = Task.isCancelled ? nil : .failed(StudySetAI.UNREACHABLE)
            }
            guard let self, !Task.isCancelled, let outcome else { return }
            switch outcome {
            case .made(let name, let items):
                do {
                    let set = try progress.saveSet(name: name, items: items, by: .ai)
                    onMade(set)
                } catch {
                    self.fail((error as? Progress.Invalid)?.message ?? StudySetAI.UNREADABLE)
                }
            case .failed(let message):
                self.fail(message)
            }
        }
        self.task = task
        return task
    }

    func cancel() {
        task?.cancel()
        task = nil
    }

    private func fail(_ message: String) {
        error = message
        busy = false
    }
}

/// One list row in the web's page column: `max-w-[1120px]` centered inside the gutter, on the page
/// color, with no system insets or separators.
private struct SetsColumn: ViewModifier {
    let gutter: CGFloat

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: 1120, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, gutter)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.page)
            .listRowSeparator(.hidden)
    }
}

// MARK: - Sheets (the web's DialogCard dialogs)

/// New set or Rename (Q-43, Q-47): one name field, up to 60 characters. A blank name saves nothing
/// and the sheet stays; `onSave` gets the trimmed name and says whether it saved.
private struct NameSheet: View {
    let title: String
    let original: String
    let onSave: @MainActor (String) -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var draft: String
    /// Set once saved: the sheet is closing, so a second Save or Return makes no second set.
    @State private var saved = false
    @FocusState private var focused: Bool

    init(title: String, name: String, onSave: @escaping @MainActor (String) -> Bool) {
        self.title = title
        self.original = name
        self.onSave = onSave
        _draft = State(initialValue: name)
    }

    var body: some View {
        NavigationStack {
            Form {
                SwiftUI.Section {
                    TextField("Name", text: $draft, prompt: Text("e.g. Before Friday’s superday"))
                        .labelsHidden()
                        // The hidden label leaves VoiceOver only the prompt, so the field names itself.
                        .accessibilityLabel(Text(verbatim: "Name"))
                        .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                        .focused($focused)
                        .onSubmit(save)
                        .submitLabel(.done)
                } header: {
                    Text("Name")
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(.page)
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(saved || Utils.trim(draft).isEmpty)
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .tint(.brand)
        .presentationDetents([.medium])
        .presentationSizing(.form)
        .interactiveDismissDisabled(draft != original)
        .onChange(of: draft) { _, text in
            let clamped = StudySets.clamp(text, Progress.LIMITS.name)
            if clamped != text { draft = clamped }
        }
        .onAppear { focused = true }
    }

    private func save() {
        let name = Utils.trim(draft)
        guard !saved, !name.isEmpty, onSave(name) else { return }
        saved = true
        dismiss()
    }
}

/// "Add to set…" from a question's ⋯ menu (Q-52): every set with a toggle (on adds the question at
/// the set's end, off takes it out, at once), and a new set made with this question in it.
/// QuestionDetailView presents it as a sheet; Done closes it.
struct AddToSetSheet: View {
    let question: Question

    // Explicit: the private @State below would make the memberwise init file-private, and
    // QuestionDetailView presents this sheet.
    init(question: Question) { self.question = question }

    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var name = ""

    var body: some View {
        let sets = Progress.setsByDate(progress.state)
        NavigationStack {
            Form {
                if !sets.isEmpty {
                    SwiftUI.Section {
                        ForEach(sets) { s in
                            let inSet = s.items.contains(question.id)
                            Toggle(isOn: Binding(
                                get: { inSet },
                                set: { on in if on != inSet { progress.toggleInSet(s.id, question.id) } }
                            )) {
                                setLabel(s)
                            }
                            #if os(macOS)
                            .toggleStyle(.checkbox)
                            #endif
                        }
                    }
                }
                SwiftUI.Section {
                    HStack(spacing: 8) {
                        TextField("New set", text: $name, prompt: Text("Name it"))
                            .labelsHidden()
                            .accessibilityLabel(Text(verbatim: "New set"))
                            .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                            .onSubmit(add)
                        Button("Add", action: add)
                            .pillButton(.secondary)
                    }
                } header: {
                    Text("New set")
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(.page)
            .sheetHeader("Add \(question.number) to a set") { dismiss() }
        }
        .tint(.brand)
        .presentationDetents([.medium, .large])
        .presentationSizing(.form)
        .interactiveDismissDisabled(!name.isEmpty)
        .onChange(of: name) { _, text in
            let clamped = StudySets.clamp(text, Progress.LIMITS.name)
            if clamped != text { name = clamped }
        }
        .sensoryFeedback(.selection, trigger: progress.state.sets.values.filter { $0.items.contains(question.id) }.count)
    }

    /// The set's name and question count; the count rolls to its new value (a fade with Reduce
    /// Motion).
    private func setLabel(_ s: Progress.StudySet) -> some View {
        HStack(spacing: 12) {
            Text(s.name)
                .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                .foregroundStyle(.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(StudySets.countLabel(s.items.count))
                .font(.inter(.regular, size: 13, relativeTo: .caption))
                .monospacedDigit()
                .foregroundStyle(.muted)
                .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(s.items.count)))
                .motion(Motion.control, value: s.items.count)
        }
    }

    private func add() {
        if StudySets.makeSet(named: name, with: question.id, progress: progress) { name = "" }
    }
}

/// Make a set with AI (Q-50, Q-51): what to practice (up to 1,000 characters), how many questions
/// and the mix; Make set asks the Coach and opens the set it makes. Every failure shows in place
/// and saves nothing; closing the sheet cancels a request under way.
private struct AISetSheet: View {
    let onMade: @MainActor (Progress.StudySet) -> Void

    @Environment(ProgressStore.self) private var progress
    @Environment(\.content) private var content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var model: AISetModel
    @FocusState private var focused: Bool

    private static let hint = "The Coach picks questions from the bank and orders them from foundations to advanced."
    private static let errorID = "error"

    init(onMade: @escaping @MainActor (Progress.StudySet) -> Void) {
        self.onMade = onMade
        _model = State(initialValue: AISetModel())
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                Form {
                    SwiftUI.Section {
                        TextField(
                            "What do you want to practice?",
                            text: $model.practice,
                            prompt: Text("e.g. LBO basics for a first-round interview"),
                            axis: .vertical
                        )
                        .labelsHidden()
                        .lineLimit(3...)
                        .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                        .focused($focused)
                        // Named like the Name and New set fields: the hidden label isn't read.
                        .accessibilityLabel("What do you want to practice?")
                        .accessibilityHint(Self.hint)
                    } header: {
                        Text("What do you want to practice?")
                    }
                    SwiftUI.Section {
                        SelectRow(title: "Questions", selection: $model.count, options: StudySetAI.SIZES.map { (value: $0, label: "\($0)") })
                        SelectRow(title: "Mix", selection: $model.mix, options: StudySetAI.Mix.allCases.map { (value: $0, label: $0.label) })
                    }
                    if !model.error.isEmpty {
                        SwiftUI.Section {
                            Text(model.error)
                                .font(.inter(.regular, size: 13, relativeTo: .footnote))
                                .foregroundStyle(.weak)
                                .id(Self.errorID)
                        }
                    }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .background(.page)
                .scrollDismissesKeyboard(.interactively)
                // Make set sits in the toolbar, away from the form's end: bring a failure into view.
                .onChange(of: model.error) { _, error in
                    guard !error.isEmpty else { return }
                    withAnimation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion)) {
                        proxy.scrollTo(Self.errorID, anchor: .bottom)
                    }
                }
            }
            .navigationTitle("Make a set with AI")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .confirmationAction) {
                    // Busy, the slot shows progress, so the title keeps its room at 320 pt.
                    if model.busy {
                        ProgressView()
                            .accessibilityLabel(Text(verbatim: "Making your set…"))
                    } else {
                        Button("Make set", action: submit)
                            .disabled(Utils.trim(model.practice).isEmpty)
                    }
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .tint(.brand)
        .presentationSizing(.form)
        .interactiveDismissDisabled(!model.practice.isEmpty)
        .onChange(of: model.practice) { _, text in
            let clamped = StudySets.clamp(text, StudySetAI.MAX_DESCRIPTION)
            if clamped != text { model.practice = clamped }
        }
        // The web's `role="alert"` and its polite busy line.
        .onChange(of: model.error) { _, error in
            if !error.isEmpty { AccessibilityNotification.Announcement(error).post() }
        }
        .onChange(of: model.busy) { _, busy in
            if busy { AccessibilityNotification.Announcement("Making your set…").post() }
        }
        .sensoryFeedback(trigger: model.error) { _, error in error.isEmpty ? nil : SensoryFeedback.error }
        .onAppear { focused = true }
        .onDisappear { model.cancel() }
    }

    private func submit() {
        focused = false
        model.submit(progress: progress, in: content) { made in
            dismiss()
            onMade(made)
        }
    }
}

#Preview("Sets") {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    StudySetsView()
        .environment(\.content, catalog)
        .environment(ProgressStore(fileURL: nil))
        .environment(RoleStore(defaults: nil))
        .environment(Router())
}
