import SwiftUI

// Pick a question from the bank (src/components/session/QuestionPicker.tsx): the dialog that study
// sessions and drills open ("Attach a question", "Practice a different question"), the AI Coach's
// panel that rises from its composer ("Attach question"), the chooser both share, and the attached
// question shown above a composer's field. FEATURES C-13, C-14, C-15, C-16, S-29.
//
// iPhone layout (the web at 375 px, its max-[700px] rules), what moved and why:
// - The dialog, which the web draws full screen at this width, is a system sheet with its own
//   navigation bar: the title inline, Close (the web's ×; Escape on a keyboard) at the leading edge,
//   and the system search field pinned under the title. Under them, in the web's order, the note,
//   Topic and Difficulty side by side and the live count, docked above the rows, which are a plain
//   system list. The note moves under the search, since the search is part of the bar.
// - The Coach's panel rises above the composer on the web, capped by the room above it; with the
//   keyboard up an iPhone has almost no room there, so it's a sheet with medium and large detents
//   instead (FEATURES C-13), with the same chooser inside. Nothing is dropped or hidden: every
//   control is on screen, the 50 rows scroll.
// - The selects are the system's menu pickers, named "Topic" and "Difficulty" as the web's are,
//   44 pt tall (a wheel would hide the list behind it).
// - At accessibility sizes the two selects stack, and a row's number, topic and meta stack above
//   its wording, so nothing truncates. No match is the system empty-state layout with the web's line.
// - The attached question keeps the web's chip above the field: number · topic, two lines of
//   wording, Show/Hide answer and Remove; opened, Full answer | Key points (16 pt labels, the web's
//   phone size) over the answer, which scrolls inside at most 200 pt.
// iPad and Mac follow Laptop L: the dialog is a form sheet (the web's 560 × 640 card); the Coach's
// panel is a system popover as wide as the composer and no taller than the room above it (at most
// 560 pt), which gives the web's Escape and click-outside closing. A Mac sheet or popover has no
// bar, so there the title and Close, the note and the system search field head the page, in the
// web's order.
//
// Native touches: the sheet, the popover, the bar, the search field (its own Clear and Cancel) and
// the list are the system's own, in its material, with no background of their own; the search is
// focused when the chooser opens, as the web's `autoFocus`; the Topic and Difficulty selects are
// the system's (iOS 26's menu button with up-down chevrons in the app's tint, macOS 26's pop-up
// button), which draw their own hover and keyboard focus.

// MARK: - Rules (pinned by QuestionPickerTests)

/// What the chooser lists and says: a study session's questions first (or, without one, the whole
/// bank), narrowed by the Question Bank's own search and a topic and difficulty. Only the wording
/// shows; the answer stays hidden.
enum QuestionChooser {
    /// The rows shown at most (`SHOWN`).
    static let SHOWN = 50
    /// The chooser's default note.
    static let NOTE = "Your tutor sees it with your next message. Its answer stays hidden until you show it."

    struct Result: Equatable, Sendable {
        /// Every question that matches, in bank order.
        let found: [Question]
        /// The live count line under the filters.
        let status: String
        /// The message in place of rows when the search or filters match nothing.
        let empty: String?

        /// The rows shown: the first 50.
        var shown: [Question] { Array(found.prefix(QuestionChooser.SHOWN)) }
    }

    /// The chooser for `query` (as typed), a topic (`Chapter.name`) and a difficulty, nil for all.
    /// An empty `lessonId` counts as none, as the web's `!lessonId` does. `searchText` is
    /// `Questions.searchText`, or a cache of it.
    static func choose(
        query: String,
        topic: String?,
        difficulty: Difficulty?,
        lessonId: String?,
        in catalog: Catalog,
        searchText: (Question) -> String = Questions.searchText
    ) -> Result {
        let trimmed = Utils.trim(query)
        let q = Utils.normalize(trimmed)
        let narrowed = !q.isEmpty || topic != nil || difficulty != nil
        let lesson = lessonId?.isEmpty == false ? lessonId : nil
        let found: [Question]
        if !narrowed, let lesson {
            found = catalog.all.filter { $0.lesson == lesson || ($0.lessons?.contains(lesson) ?? false) }
        } else {
            let pool = topic.map { catalog.topicQuestions[$0] ?? [] } ?? catalog.all
            // `Questions.matchesSearch` over the given search text: bytes, as the web compares code units.
            found = pool.filter { x in
                (difficulty == nil || x.difficulty == difficulty)
                    && (q.isEmpty || searchText(x).utf8.firstRange(of: q.utf8) != nil)
            }
        }
        let n = found.count
        let first = n > SHOWN ? ", the first \(SHOWN) shown" : ""
        let status: String
        if narrowed {
            status = "\(n) \(n == 1 ? "match" : "matches")\(first)"
        } else if lesson == nil {
            status = "\(n) questions\(first)"
        } else if n > 0 {
            status = "\(n) \(n == 1 ? "question" : "questions") in this study session"
        } else {
            status = "Search to find a question"
        }
        let empty: String? = narrowed && n == 0
            ? (q.isEmpty ? "No questions match these filters." : "No questions match “\(trimmed)”.")
            : nil
        return Result(found: found, status: status, empty: empty)
    }
}

// MARK: - The dialog (study, drills)

/// Pick a question from the bank in a sheet (study, drills). The host shows it while picking, as
/// the web renders it (`if picking { QuestionPicker(…) }`, in `.background` or anywhere: it draws
/// nothing itself); `onClose` gets the question picked, nil when closed without one, after the
/// sheet's exit.
struct QuestionPicker: View {
    let lessonId: String?
    let title: String
    let note: String
    let onClose: (Question?) -> Void

    @State private var presented = false
    @State private var picked: Question?

    init(
        lessonId: String? = nil,
        title: String = "Attach a question",
        note: String = QuestionChooser.NOTE,
        onClose: @escaping (Question?) -> Void
    ) {
        self.lessonId = lessonId
        self.title = title
        self.note = note
        self.onClose = onClose
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onAppear { presented = true }
            .sheet(isPresented: $presented, onDismiss: { onClose(picked) }) {
                Chooser(
                    lessonId: lessonId,
                    title: title,
                    note: note,
                    onPick: { picked = $0 },
                    close: { presented = false }
                )
                #if os(macOS)
                .frame(minWidth: 460, idealWidth: 560, minHeight: 420, idealHeight: 640)
                #endif
                .presentationSizing(.form)
            }
    }
}

// MARK: - The AI Coach's panel

/// The AI Coach's picker, for AIComposer's `popover` slot while picking: on iPad and the Mac a
/// popover rising from the composer, as wide as it and no taller than the room above it (at most
/// 560 pt); Escape, Close or a click outside closes it. On iPhone a sheet with detents. `onClose` gets
/// the question picked, nil when closed without one.
struct QuestionPopover: View {
    let lessonId: String?
    let title: String
    let note: String
    let onClose: (Question?) -> Void

    @Environment(\.isRegularWidth) private var isRegularWidth
    @State private var presented = false
    @State private var picked: Question?
    /// The composer's top edge in the window: its width and the room above it.
    @State private var anchor: CGRect = .zero

    init(
        lessonId: String? = nil,
        title: String = "Attach question",
        note: String = QuestionChooser.NOTE,
        onClose: @escaping (Question?) -> Void
    ) {
        self.lessonId = lessonId
        self.title = title
        self.note = note
        self.onClose = onClose
    }

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 0)
            .accessibilityHidden(true)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { anchor = $0 }
            .onAppear { presented = true }
            .popover(isPresented: $presented, arrowEdge: .top) {
                Chooser(
                    lessonId: lessonId,
                    title: title,
                    note: note,
                    onPick: { picked = $0 },
                    close: { presented = false }
                )
                .frame(
                    width: isRegularWidth ? max(anchor.width, 360) : nil,
                    height: isRegularWidth ? min(560, max(anchor.minY - 16, 320)) : nil
                )
                .presentationCompactAdaptation(.sheet)
                .presentationDetents([.medium, .large])
            }
            .onChange(of: presented) { _, now in
                if !now { onClose(picked) }
            }
    }
}

// MARK: - The chooser

/// The chooser's page: the title inline with Close, the system search field, the note, the Topic
/// and Difficulty selects and the live count over the question rows. Picking a row or Close closes.
private struct Chooser: View {
    let lessonId: String?
    let title: String
    let note: String
    let onPick: (Question) -> Void
    let close: () -> Void

    @Environment(\.content) private var catalog
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var query = ""
    @State private var topic: String?
    @State private var difficulty: Difficulty?
    /// Each question's search text, built once off the main actor (the web caches it per question).
    @State private var index: [String: String] = [:]
    @FocusState private var searching: Bool

    var body: some View {
        let result = QuestionChooser.choose(
            query: query,
            topic: topic,
            difficulty: difficulty,
            lessonId: lessonId,
            in: catalog,
            searchText: { index[$0.id] ?? Questions.searchText($0) }
        )
        page(result)
            // The count line is the web's `role="status"`: each new count is read out.
            .onChange(of: result.status) { _, now in
                AccessibilityNotification.Announcement(now).post()
            }
            .task(id: ObjectIdentifier(catalog)) {
                let catalog = self.catalog
                index = await Task.detached(priority: .userInitiated) {
                    Dictionary(catalog.all.map { ($0.id, Questions.searchText($0)) }, uniquingKeysWith: { first, _ in first })
                }.value
            }
            // The web's `autoFocus` on the search.
            .task { searching = true }
    }

    #if os(iOS)
    /// The sheet's bar: the title inline, Close, and the search field pinned under them; the note,
    /// the selects and the count stay put above the rows, as the web's header does.
    private func page(_ result: QuestionChooser.Result) -> some View {
        NavigationStack {
            list(result)
                .safeAreaBar(edge: .top) { controls(result.status) }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .searchable(
                    text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search questions")
                .searchFocused($searching)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { close() }
                            .keyboardShortcut(.cancelAction)
                    }
                }
        }
    }
    #else
    /// A Mac sheet or popover has no bar to hold a title, Close or a search field, so they head the
    /// page, as the web's dialog header does: the title and Close, the note, the system search
    /// field, the selects and the count.
    private func page(_ result: QuestionChooser.Result) -> some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.inter(.semibold, size: 18, relativeTo: .title3))
                        .tracking(-0.015 * 18)
                        .foregroundStyle(.inkStrong)
                        .accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(role: .close) { close() }
                        .keyboardShortcut(.cancelAction)
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                controls(result.status) {
                    TextField("Search questions", text: $query, prompt: Text("Search questions"))
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .focused($searching)
                }
            }
            list(result)
        }
    }
    #endif

    /// The question rows; no match is the web's one line, as the title of the system empty-state
    /// layout.
    private func list(_ result: QuestionChooser.Result) -> some View {
        List(result.shown) { x in
            row(x)
        }
        .listStyle(.plain)
        .scrollDismissesKeyboard(.interactively)
        .overlay {
            if let empty = result.empty {
                EmptyState(empty) { EmptyView() }
            }
        }
    }

    /// The note, the Mac's search field, Topic and Difficulty (stacked at accessibility sizes) and
    /// the count line.
    private func controls<Search: View>(
        _ status: String, @ViewBuilder search: () -> Search = { EmptyView() }
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(note)
                .font(.inter(.regular, size: 12.5, relativeTo: .footnote))
                .foregroundStyle(.cardBody)
                .fixedSize(horizontal: false, vertical: true)
            search()
            if typeSize.isAccessibilitySize {
                VStack(spacing: 8) { selects }
            } else {
                HStack(spacing: 8) { selects }
            }
            Text(status)
                .font(.inter(.regular, size: 12, relativeTo: .footnote))
                .foregroundStyle(.cardBody)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    @ViewBuilder private var selects: some View {
        FilterSelect(
            label: "Topic",
            value: $topic,
            options: [QuestionMeta.Option<String?>(id: nil, label: "All topics")]
                + catalog.chapters.map { QuestionMeta.Option<String?>(id: $0.name, label: $0.name) }
        )
        FilterSelect(
            label: "Difficulty",
            value: $difficulty,
            options: [QuestionMeta.Option<Difficulty?>(id: nil, label: "All difficulties")]
                + QuestionMeta.DIFFICULTIES.map { QuestionMeta.Option<Difficulty?>(id: $0.id, label: $0.label) }
        )
    }

    /// Number, topic and meta over the wording; never the answer. The system row: the whole row
    /// picks, with the system's press and hover.
    private func row(_ x: Question) -> some View {
        Button {
            onPick(x)
            close()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        numberAndTopic(x)
                        QuestionMetaLine(question: x, hideWays: true).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 12) { numberAndTopic(x) }
                        QuestionMetaLine(question: x, hideWays: true)
                    }
                }
                Text(x.q)
                    .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                    .lineSpacing(3)
                    .foregroundStyle(.inkStrong)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        #if os(macOS)
        // A Mac list row's button is the row itself, not a push button inside it.
        .buttonStyle(.plain)
        #endif
        .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
    }

    @ViewBuilder private func numberAndTopic(_ x: Question) -> some View {
        Text(x.number)
            .font(.inter(.medium, size: 13, relativeTo: .footnote))
            .monospacedDigit()
            .foregroundStyle(.muted)
            .lineLimit(1)
            .fixedSize()
        Text(catalog.topic(of: x).map { Curriculum.short($0, in: catalog) } ?? "")
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
            .foregroundStyle(.muted)
    }
}

/// A filter under the search: the system's select, named `label` as the web's `aria-label`, its
/// options in order with the current one checked. 44 pt tall on iPhone and iPad.
private struct FilterSelect<Value: Hashable & Sendable>: View {
    let label: String
    @Binding var value: Value
    let options: [QuestionMeta.Option<Value>]

    var body: some View {
        Picker(label, selection: $value) {
            ForEach(options, id: \.id) { option in
                Text(option.label).tag(option.id)
            }
        }
        .systemSelect()
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - The attached question

/// A picked question above the composer's field, as the Coach's own composer shows one: its number
/// and topic, two lines of its wording, a chevron that opens the answer under it (Full answer |
/// Key points) and Remove. It pops in when attached. The host records that the answer was shown
/// (`onToggle`).
struct AttachedQuestion: View {
    let question: Question
    let open: Bool
    let onToggle: () -> Void
    let onRemove: () -> Void

    private enum AnswerView: Hashable { case full, points }
    private struct AnswerTab: Identifiable {
        let id: AnswerView
        let label: String
    }

    @Environment(\.content) private var catalog
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var view: AnswerView = .full
    @State private var appeared = false
    @Namespace private var pill

    init(question: Question, open: Bool, onToggle: @escaping () -> Void, onRemove: @escaping () -> Void) {
        self.question = question
        self.open = open
        self.onToggle = onToggle
        self.onRemove = onRemove
    }

    private var points: [String] { question.keyPoints ?? [] }

    private var tabs: [AnswerTab] {
        [AnswerTab(id: .full, label: "Full answer")]
            + (points.isEmpty ? [] : [AnswerTab(id: .points, label: "Key points")])
    }

    private var topic: String {
        catalog.topic(of: question).map { Curriculum.short($0, in: catalog) } ?? ""
    }

    var body: some View {
        VStack(spacing: 0) {
            head
            if open { answer }
        }
        .background(.row)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.cardBorder))
        // The web's enter-pop: scales up from 92% as it fades in; nothing moves with Reduce Motion.
        .scaleEffect(appeared || reduceMotion ? 1 : 0.92)
        .opacity(appeared || reduceMotion ? 1 : 0)
        .onAppear {
            withAnimation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion)) { appeared = true }
        }
        .sensoryFeedback(.selection, trigger: open)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Attached \(question.number)")
    }

    private var head: some View {
        HStack(spacing: 2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(question.number) · \(topic)")
                    .font(inter(12.5, .medium))
                    .foregroundStyle(.muted)
                Text(question.q)
                    .font(inter(14, relativeTo: .subheadline))
                    .lineSpacing(3)
                    .foregroundStyle(.inkStrong)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            headButton(open ? "Hide answer" : "Show answer", action: onToggle) {
                Image(systemName: "chevron.down")
                    .rotationEffect(.degrees(open ? 180 : 0))
                    .motion(Motion.feedback, value: open)
            }
            headButton("Remove \(question.number)", action: onRemove) {
                Image(systemName: "xmark")
            }
        }
        .padding(.vertical, 8)
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .overlay(alignment: .bottom) {
            if open { Rectangle().fill(.cardBorder).frame(height: 1) }
        }
    }

    private func headButton<Icon: View>(_ label: String, action: @escaping () -> Void, @ViewBuilder icon: () -> Icon) -> some View {
        Button(action: action) {
            icon()
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(HoverStyle(radius: 22, fill: false, tint: true))
        .accessibilityLabel(label)
        .help(label)
    }

    private var answer: some View {
        VStack(spacing: 0) {
            if tabs.count > 1 { answerSwitch }
            ViewThatFits(in: .vertical) {
                answerBody
                ScrollView { answerBody }
                    .mask {
                        // The answer fades out at the bottom edge rather than being cut off there.
                        VStack(spacing: 0) {
                            Rectangle()
                            LinearGradient(colors: [Color.ink, Color.ink.opacity(0)], startPoint: .top, endPoint: .bottom)
                                .frame(height: 20)
                        }
                    }
            }
            .frame(maxHeight: 200)
        }
        .padding(.top, 8)
        .padding(.horizontal, 8)
        .background(.surface)
    }

    @ViewBuilder private var answerBody: some View {
        Group {
            if view == .points {
                // Key points sit as one centered block, their bullets still aligned.
                KeyPointList(points: points)
                    .frame(maxWidth: .infinity)
            } else {
                Text(question.a)
                    .font(inter(14, relativeTo: .subheadline))
                    .lineSpacing(5)
                    .foregroundStyle(.cardBody)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 12)
        .padding(.horizontal, 8)
        .padding(.bottom, 16)
    }

    /// The web's coach-switch: a pill per view in a bordered capsule; the current one's soft green
    /// pill slides to the next.
    private var answerSwitch: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                let selected = tab.id == view
                Button {
                    withAnimation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion)) { view = tab.id }
                } label: {
                    Text(tab.label)
                        .font(inter(isRegularWidth ? 13 : 16, .medium))
                        .foregroundStyle(selected ? Color.brand : Color.cardBody)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 18)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(.brandSoft)
                                    .overlay(Capsule().strokeBorder(.brand))
                                    .padding(4)
                                    .matchedGeometryEffect(id: "pill", in: pill)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .background(.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(.controlBorder))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Answer view")
    }
}

// MARK: - Shared bits

/// The web's hover and press: a row-colored fill and/or the label turning ink-strong from icon-muted.
private struct HoverStyle: ButtonStyle {
    var radius: CGFloat
    var fill = true
    var tint = false

    func makeBody(configuration: Configuration) -> some View {
        HoverBody(configuration: configuration, radius: radius, fill: fill, tint: tint)
    }

    private struct HoverBody: View {
        let configuration: ButtonStyleConfiguration
        let radius: CGFloat
        let fill: Bool
        let tint: Bool
        @State private var hovering = false

        var body: some View {
            let lit = hovering || configuration.isPressed
            configuration.label
                .foregroundStyle(tint ? (lit ? Color.inkStrong : Color.iconMuted) : Color.inkStrong)
                .background(fill && lit ? Color.row : Color.clear, in: RoundedRectangle(cornerRadius: radius))
                .onHover { hovering = $0 }
                .motion(Motion.feedback, value: lit)
        }
    }
}

/// Inter at an exact web size where no `TextStyle` matches, scaling with Dynamic Type.
private func inter(_ size: CGFloat, _ weight: TextStyle.Weight = .regular, relativeTo style: Font.TextStyle = .footnote) -> Font {
    .custom(weight.postScriptName, size: size, relativeTo: style)
}

// MARK: - Previews

#Preview("Attach a question") {
    QuestionPicker(lessonId: "acc-fs-1") { _ in }
        .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
}

#Preview("Attached question") {
    @Previewable @State var open = false
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    AttachedQuestion(question: catalog.all[0], open: open, onToggle: { open.toggle() }, onRemove: {})
        .padding()
        .background(.page)
        .environment(\.content, catalog)
}
