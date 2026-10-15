import SwiftUI

// src/components/questions/StudySets.tsx.
//
// StudySetsView: the Questions' Sets tab (FEATURES Q-41 to Q-48, Q-50, Q-51). With `view.set == ""`
// it lists the student's study sets, newest first; with a set's id it shows that set as a list in
// its own order, stepped through in that order from its questions (Practice in order, or a row).
// Sets are made here (New set, or Make a set with AI through the Coach) or from a question's ⋯ menu
// (AddToSetSheet, Q-52, which QuestionDetailView presents).
//
// The Question Bank owns the screen's header (title, role, the tabs) and passes it in `header`; it
// rides in the list's first row so the whole screen scrolls as one, as YourListView does.
//
// iPhone presentation (the web at 375 px, shot mobile/*/21-questions-sets): the same one column.
// - List of sets: nothing moved. "New set" and "Make a set with AI" stay right-aligned above the
//   rows (they stack, still right-aligned, only when they no longer fit side by side at large text
//   sizes); each row is the web's title, meta line and chevron between `card-border` rules, in a
//   native `List`.
// - One set: "‹ All sets" stays the web's in-page button, not the navigation bar's back: a set is
//   a state of the Questions list (`QuestionView.set`, like a filter), not a pushed screen, so the
//   bar's back would leave Questions. The heading takes the full width and "Practice in order"
//   with the Set actions ⋯ wrap onto the next line, as the web's `flex-wrap` does at 375 px (an
//   empty set keeps the ⋯ beside the name, as there). The questions are YourListView's rows.
// - Dialogs become native sheets with the web dialog's title, fields and copy; their footer
//   buttons (Cancel / Save, Cancel / Make set, Done) move to the sheet's toolbar, as every sheet in
//   the app does, and the web's two selects become the system's menu pickers under their labels.
//   Add to set's checkboxes are rows with the system checkmark (the system checkbox on the Mac).
//   Delete's confirm is the system alert (`Confirm`).
// iPad and Mac follow Laptop L: the same column at up to 1120 pt inside the page gutter, and the
// heading, Practice in order and ⋯ on one line.
//
// Type is the web's own sizes (13.5 pt pills, 15 pt row names, the 20 pt heading), not the shared
// pill's 13 pt, so the pills here set their label size and `min-h-11` (WebPill).
//
// Native touches:
// - Liquid Glass system chrome: the dialogs are system sheets with their toolbars, drawn by the
//   system (no painted background); Add to set opens at the medium detent and pulls up to large;
//   New set and Rename the same.
// - Form controls are the system's: Make a set with AI's Questions and Mix are menu pickers
//   (`systemSelect()`, Brand tint, the system's focus and hover); Add to set's sets are
//   checkmark rows on iPhone and iPad and `.toggleStyle(.checkbox)` on the Mac.
// - Add to set's per-set count rolls with `.numericText()` as a box is checked (a fade with Reduce
//   Motion), with a selection haptic.
// - Hover on iPad and Mac: the set row's and All sets' row fill, the ⋯'s ink; a finger's press
//   shows the same fill.
// - No swipe actions or context menu on a set row: the web row's only button opens the set, and
//   Rename and Delete live in the set's own ⋯ menu.
struct StudySetsView<Header: View>: View {
    @Binding var view: QuestionView
    let header: Header

    init(view: Binding<QuestionView>, @ViewBuilder header: () -> Header) {
        _view = view
        self.header = header()
    }

    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roleStore
    @Environment(Router.self) private var router
    @Environment(\.content) private var content
    @Environment(\.isRegularWidth) private var isRegularWidth

    @State private var dialog: Dialog?
    @State private var confirm: Confirm?
    @State private var quickId: String?
    @State private var width: CGFloat = 0

    /// The web's `dialog` state, less Delete, which is the `Confirm` alert.
    enum Dialog: String, Identifiable {
        case new, ai, rename
        var id: String { rawValue }
    }

    private var setId: String { view.set ?? "" }
    private var set: Progress.StudySet? { setId.isEmpty ? nil : progress.state.sets[setId] }
    /// The web's `--workspace-gutter`: 12 pt on phones, clamp(28, 3.5vw, 64) wider.
    private var gutter: CGFloat { isRegularWidth ? min(max(28, width * 0.035), 64) : 12 }

    var body: some View {
        Group {
            if setId.isEmpty {
                setsPage
            } else {
                setPage
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .sheet(item: $dialog) { dialogSheet($0) }
        .confirm($confirm)
    }

    // MARK: - The list of sets (Q-41, Q-42)

    private var setsPage: some View {
        let sets = Progress.setsByDate(progress.state)
        return pageList {
            header.modifier(SetsColumn(gutter: gutter))
            if sets.isEmpty {
                EmptyListView(
                    title: "No study sets yet",
                    text: "A set is your own list of questions to practice in order. Make one with AI, or open any question and choose Add to set from its ⋯ menu."
                ) {
                    aiButton(large: true)
                }
                .modifier(SetsColumn(gutter: gutter))
            } else {
                setsActions
                    .padding(.top, 20)
                    .padding(.bottom, 20)
                    .modifier(SetsColumn(gutter: gutter))
                // The web's `<ul aria-label="Your sets">`: one container VoiceOver names.
                VStack(spacing: 0) {
                    ForEach(sets) { s in
                        SetRow(
                            set: s,
                            count: StudySets.questionsByIds(s.items, progress.state, in: content).count,
                            open: { view = StudySets.setView(s.id) }
                        )
                        // `divide-y border-y border-card-border`: a rule under every row, and over the first.
                        .overlay(alignment: .bottom) { rule }
                    }
                }
                .overlay(alignment: .top) { rule }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Your sets")
                .modifier(SetsColumn(gutter: gutter))
            }
        }
    }

    /// `flex flex-wrap items-center justify-end gap-2`: New set, then Make a set with AI.
    private var setsActions: some View {
        let newSet = Button { dialog = .new } label: { WebPill("New set", weight: .regular) }
            .buttonStyle(.secondary)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                newSet
                aiButton(large: false)
            }
            VStack(alignment: .trailing, spacing: 8) {
                newSet
                aiButton(large: false)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    /// Above the rows `min-h-11 px-4 text-[13.5px]`; as the empty state's action `px-5 text-[14px]`.
    private func aiButton(large: Bool) -> some View {
        Button { dialog = .ai } label: {
            WebPill("Make a set with AI", size: large ? 14 : 13.5, inset: large ? 6 : 2) { CoachMark(size: 16) }
        }
        .buttonStyle(.primary)
    }

    // MARK: - One set (Q-44 to Q-48)

    @ViewBuilder private var setPage: some View {
        if let set {
            let questions = StudySets.questionsByIds(set.items, progress.state, in: content)
            if questions.isEmpty {
                pageList {
                    header.modifier(SetsColumn(gutter: gutter))
                    setTop(set, questions: questions).modifier(SetsColumn(gutter: gutter))
                    EmptyListView(
                        title: "No questions in this set yet",
                        text: "Open any question and choose Add to set from its ⋯ menu."
                    ) {
                        Button { view = QuestionView() } label: {
                            WebPill("Browse questions", size: 14, inset: 6)
                        }
                        .buttonStyle(.primary)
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
                    header: {
                        VStack(alignment: .leading, spacing: 0) {
                            header
                            setTop(set, questions: questions)
                        }
                    }
                )
            }
        } else {
            pageList {
                header.modifier(SetsColumn(gutter: gutter))
                VStack(alignment: .leading, spacing: 0) {
                    backButton
                    EmptyListView(title: "This set no longer exists")
                }
                .padding(.top, 16)
                .modifier(SetsColumn(gutter: gutter))
            }
        }
    }

    /// `mt-4`: All sets, then the set's name, its count and its actions (`mt-2`).
    private func setTop(_ set: Progress.StudySet, questions: [Question]) -> some View {
        let practice: (() -> Void)? = questions.first.map { first in
            { router.open(.question(number: first.number, list: StudySets.setView(set.id))) }
        }
        return VStack(alignment: .leading, spacing: 0) {
            backButton
            SetHeading(
                name: set.name,
                meta: StudySets.countLabel(questions.count) + (set.by == .ai ? " · Made by the Coach" : ""),
                practice: practice,
                rename: { dialog = .rename },
                delete: { askDelete(set) }
            )
            .padding(.top, 8)
        }
        .padding(.top, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var backButton: some View {
        BackToSets { view = StudySets.setView("") }
    }

    private func askDelete(_ set: Progress.StudySet) {
        confirm = Confirm(
            title: "Delete “\(set.name)”?",
            message: "The set goes; its questions, and your marks and notes on them, stay.",
            action: "Delete",
            role: .destructive
        ) {
            progress.deleteSet(set.id)
            view = StudySets.setView("")
        }
    }

    // MARK: - Dialogs

    @ViewBuilder private func dialogSheet(_ dialog: Dialog) -> some View {
        switch dialog {
        case .new:
            NameSheet(title: "New set", name: "") { name in
                guard let made = try? progress.saveSet(name: name) else { return false }
                view = StudySets.setView(made.id)
                return true
            }
        case .ai:
            AISetSheet { made in view = StudySets.setView(made.id) }
        case .rename:
            if let set {
                NameSheet(title: "Rename set", name: set.name) { name in
                    (try? progress.saveSet(id: set.id, name: name)) != nil
                }
            }
        }
    }

    // MARK: - Layout

    /// A `List` drawn as the web's page (page background, no system separators or insets), so the
    /// header and the rows scroll as one.
    private func pageList<Rows: View>(@ViewBuilder _ rows: () -> Rows) -> some View {
        List {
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
    }

    private var rule: some View {
        Rectangle().fill(.cardBorder).frame(height: 1).accessibilityHidden(true)
    }
}

extension StudySetsView where Header == EmptyView {
    init(view: Binding<QuestionView>) {
        self.init(view: view, header: { EmptyView() })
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
        /// The catalog the generator checks requests against, as Report a problem sends.
        var catalogVersion = ReportProblem.catalogVersion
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

    init(
        transport: @escaping APIClient.Transport = APIClient.live,
        baseURL: @escaping @Sendable () -> URL? = { GatewaySettings.baseURL },
        ownerKey: @escaping @Sendable (URL) -> String? = { OwnerKey.read(for: $0) }
    ) {
        self.transport = transport
        self.baseURL = baseURL
        self.ownerKey = ownerKey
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
        let body = StudySetAI.Request(
            requestId: UUID().uuidString.lowercased(),
            description: text,
            count: count,
            shape: .init(kind: mix.rawValue)
        )
        let base = baseURL()
        let ownerKey = self.ownerKey
        let transport = self.transport
        let task = Task { @MainActor [weak self] in
            let outcome = await StudySetAI.generate(body, baseURL: base, ownerKey: ownerKey, transport: transport, in: catalog)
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

// MARK: - Rows and heading

/// Inter at a web call site's own size, scaling with Dynamic Type.
private func inter(_ weight: TextStyle.Weight, _ size: CGFloat, _ style: Font.TextStyle) -> Font {
    .custom(weight.postScriptName, size: size, relativeTo: style)
}

/// A pill's label at its web call site's size (`min-h-11 px-4 text-[13.5px]`, or `px-5 text-[14px]`)
/// over the shared pill, which pads 14 pt, sets 13 pt (12 on the Mac) and is 36 pt tall on the Mac.
/// Medium for the filled pills, regular for the outlined one, as on the web.
private struct WebPill<Icon: View>: View {
    let title: String
    let size: CGFloat
    let weight: TextStyle.Weight
    /// The call site's padding beyond the pill's 14 pt: 2 for `px-4`, 6 for `px-5`.
    let inset: CGFloat
    let icon: Icon

    init(_ title: String, size: CGFloat = 13.5, weight: TextStyle.Weight = .medium, inset: CGFloat = 2, @ViewBuilder icon: () -> Icon) {
        self.title = title
        self.size = size
        self.weight = weight
        self.inset = inset
        self.icon = icon()
    }

    var body: some View {
        Label { Text(title).font(inter(weight, size, .footnote)) } icon: { icon }
            .padding(.horizontal, inset)
            // `min-h-11` everywhere: 44 with the pill's 6 pt above and below.
            .frame(minHeight: 32)
    }
}

extension WebPill where Icon == EmptyView {
    init(_ title: String, size: CGFloat = 13.5, weight: TextStyle.Weight = .medium, inset: CGFloat = 2) {
        self.init(title, size: size, weight: weight, inset: inset) { EmptyView() }
    }
}

/// One set, laid out like a question's row: its name, its meta line, the chevron (`px-3`, `py-5`).
private struct SetRow: View {
    let set: Progress.StudySet
    let count: Int
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    // 15 pt medium at `leading-[1.55]` (23 pt lines), break-words.
                    Text(set.name)
                        .font(inter(.medium, 15, .body))
                        .lineSpacing(5)
                        .padding(.vertical, 2.5)
                        .foregroundStyle(.inkStrong)
                    // 13 pt at the page's 1.5 line height.
                    Text(meta)
                        .font(inter(.regular, 13, .footnote))
                        .padding(.vertical, 2)
                        .foregroundStyle(.muted)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 20)
                .padding(.trailing, 8)
                // Lucide ChevronRight, size-5, stroke 1.75, in a 44 pt box.
                MetaSymbol("chevron.right", size: 20, weight: .medium)
                    .foregroundStyle(.iconMuted)
                    // Icon-only: it stops growing at xxxLarge so it stays inside its 44 pt box.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .frame(width: 44, height: 44)
            }
            .padding(.horizontal, 12)
            .contentShape(.rect)
        }
        .buttonStyle(SetRowStyle())
        .accessibilityElement(children: .combine)
    }

    private var meta: String {
        StudySets.countLabel(count) + (set.by == .ai ? " · Made by the Coach" : "") + " · " + Utils.relativeDay(set.at)
    }
}

/// The set row's states: a row fill under the pointer and under a finger (`hover:bg-row`,
/// `transition-colors`), and the focus ring (2 pt focus color) inside the row's rules.
private struct SetRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Look(configuration: configuration)
    }

    private struct Look: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isFocused) private var isFocused
        @State private var hovering = false

        var body: some View {
            let lit = hovering || configuration.isPressed
            configuration.label
                .background(lit ? Color.row : Color.clear)
                .motion(Motion.feedback, value: lit)
                .overlay {
                    if isFocused { Rectangle().inset(by: 2).strokeBorder(Color.focus, lineWidth: 2) }
                }
                .focusEffectDisabled()
                .onHover { hovering = $0 }
        }
    }
}

/// "‹ All sets" (`h-11`, 13.5 pt medium, muted; ink-strong on a row fill under the pointer, with
/// the 10 pt rounded focus ring 3 pt outside).
private struct BackToSets: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                // Lucide ChevronLeft, size-4, stroke 2.
                MetaSymbol("chevron.left", size: 16, weight: .semibold)
                Text("All sets")
                    .font(inter(.medium, 13.5, .footnote))
            }
            .padding(.leading, 6)
            .padding(.trailing, 12)
            .frame(minHeight: 44)
        }
        .buttonStyle(BackStyle())
        .padding(.leading, -6)
    }

    private struct BackStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            Look(configuration: configuration)
        }

        private struct Look: View {
            let configuration: ButtonStyleConfiguration
            @Environment(\.isFocused) private var isFocused
            @State private var hovering = false

            var body: some View {
                let lit = hovering || configuration.isPressed
                configuration.label
                    .foregroundStyle(lit ? Color.inkStrong : Color.muted)
                    .background(lit ? Color.row : Color.clear, in: .rect(cornerRadius: 10))
                    .contentShape(.rect(cornerRadius: 10))
                    .motion(Motion.feedback, value: lit)
                    .overlay {
                        if isFocused { RoundedRectangle(cornerRadius: 13).strokeBorder(Color.focus, lineWidth: 2).padding(-5) }
                    }
                    .focusEffectDisabled()
                    .onHover { hovering = $0 }
            }
        }
    }
}

/// The set's name (`h2`, 20 pt semibold on 28 pt lines), its count, then Practice in order and Set
/// actions. They share a line while the name keeps at least 240 pt (the web's `flex-[1_1_240px]`
/// with `flex-wrap`), and wrap under it otherwise.
private struct SetHeading: View {
    let name: String
    let meta: String
    /// nil when the set has no questions: no Practice in order.
    let practice: (() -> Void)?
    let rename: () -> Void
    let delete: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                title.frame(minWidth: 240, idealWidth: 240, maxWidth: .infinity, alignment: .leading)
                actions
            }
            VStack(alignment: .leading, spacing: 12) {
                title.frame(maxWidth: .infinity, alignment: .leading)
                actions
            }
        }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(inter(.semibold, 20, .title3))
                // `.app-workspace h2` (unlayered) sets -0.015em over the class's -0.02em.
                .tracking(-0.3)
                .lineSpacing(4)
                .padding(.vertical, 2)
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
            Text(meta)
                .font(inter(.regular, 13, .footnote))
                .padding(.vertical, 2)
                .foregroundStyle(.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var actions: some View {
        HStack(spacing: 12) {
            if let practice {
                Button(action: practice) {
                    // Lucide Play, size-3.5, stroke 2.
                    WebPill("Practice in order") { MetaSymbol("play", size: 14, weight: .semibold) }
                }
                .buttonStyle(.primary)
            }
            // ActionMenu: the web's own menu, Rename… and Delete… with their icons.
            Menu {
                Button("Rename…", systemImage: "pencil", action: rename)
                Button("Delete…", systemImage: "trash", action: delete)
            } label: {
                // Lucide Ellipsis, size-7, stroke 1.75, in a 44 pt circle.
                MetaSymbol("ellipsis", size: 23, weight: .regular)
                    .frame(width: 44, height: 44)
                    .contentShape(.circle)
            }
            .menuStyle(.button)
            .buttonStyle(MenuTriggerStyle())
            .menuIndicator(.hidden)
            .fixedSize()
            // Icon-only: it stops growing here; the Large Content Viewer names it.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .help("More")
            .accessibilityLabel("Set actions")
            #if os(iOS)
            .accessibilityShowsLargeContentViewer { Text("Set actions") }
            #endif
        }
    }

    /// The ⋯ trigger: icon-muted, ink-strong under the pointer or a finger, the round focus ring.
    private struct MenuTriggerStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            Look(configuration: configuration)
        }

        private struct Look: View {
            let configuration: ButtonStyleConfiguration
            @Environment(\.isFocused) private var isFocused
            @State private var hovering = false

            var body: some View {
                let lit = hovering || configuration.isPressed
                configuration.label
                    .foregroundStyle(lit ? Color.inkStrong : Color.iconMuted)
                    .motion(Motion.feedback, value: lit)
                    .overlay {
                        if isFocused { Circle().strokeBorder(Color.focus, lineWidth: 2).padding(-5) }
                    }
                    .focusEffectDisabled()
                    .onHover { hovering = $0 }
            }
        }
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
            .listSectionSeparator(.hidden)
    }
}

// MARK: - Sheets (the web's DialogCard dialogs)

/// The dialog's `h2` (16 pt semibold, ink-strong).
private struct DialogTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.custom(TextStyle.Weight.semibold.postScriptName, size: 16, relativeTo: .headline))
            .foregroundStyle(.inkStrong)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 10)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A field's label (13 pt semibold, ink-strong). VoiceOver hears it as the field's own label.
private struct FieldLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.custom(TextStyle.Weight.semibold.postScriptName, size: 13, relativeTo: .footnote))
            .foregroundStyle(.inkStrong)
            .accessibilityHidden(true)
    }
}

/// The web's `field`: an 8 pt rounded box, control border (the focus color, 2 pt, while focused),
/// surface fill, 14 pt ink text, 12 pt inside, at least 44 pt tall.
private struct FieldLook: ViewModifier {
    let focused: Bool

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.custom(TextStyle.Weight.regular.postScriptName, size: 14, relativeTo: .subheadline))
            .foregroundStyle(.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(.surface, in: .rect(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(focused ? Color.focus : Color.controlBorder, lineWidth: focused ? 2 : 1)
            }
    }
}

private func placeholder(_ text: String) -> Text {
    Text(text).foregroundStyle(Color.placeholder)
}

/// New set or Rename (Q-43, Q-47): one name field, up to 60 characters. A blank name saves nothing
/// and the sheet stays; `onSave` gets the trimmed name and says whether it saved.
private struct NameSheet: View {
    let title: String
    let onSave: @MainActor (String) -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var draft: String
    @FocusState private var focused: Bool

    init(title: String, name: String, onSave: @escaping @MainActor (String) -> Bool) {
        self.title = title
        self.onSave = onSave
        _draft = State(initialValue: name)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    DialogTitle(text: title)
                    FieldLabel(text: "Name").padding(.top, 12)
                    TextField("Name", text: $draft, prompt: placeholder("e.g. Before Friday’s superday"))
                        .focused($focused)
                        .onSubmit(save)
                        .submitLabel(.done)
                        .modifier(FieldLook(focused: focused))
                        .padding(.top, 6)
                        .accessibilityLabel("Name")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(Utils.trim(draft).isEmpty)
                }
            }
        }
        .tint(.brand)
        .presentationDetents([.medium, .large])
        .presentationSizing(.form)
        .onChange(of: draft) { _, text in
            let clamped = StudySets.clamp(text, Progress.LIMITS.name)
            if clamped != text { draft = clamped }
        }
        .onAppear { focused = true }
    }

    private func save() {
        let name = Utils.trim(draft)
        guard !name.isEmpty, onSave(name) else { return }
        dismiss()
    }
}

/// "Add to set…" from a question's ⋯ menu (Q-52): every set with a checkbox (checking adds the
/// question at the set's end, unchecking takes it out, at once), and a new set made with this
/// question in it. QuestionDetailView presents it as a sheet; Done closes it.
struct AddToSetSheet: View {
    let question: Question

    // Explicit: the private @State below would make the memberwise init file-private, and
    // QuestionDetailView presents this sheet.
    init(question: Question) { self.question = question }

    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var name = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        let sets = Progress.setsByDate(progress.state)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    DialogTitle(text: "Add \(question.number) to a set")
                    if !sets.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(sets) { s in
                                Toggle(isOn: Binding(
                                    get: { s.items.contains(question.id) },
                                    set: { _ in progress.toggleInSet(s.id, question.id) }
                                )) {
                                    HStack(spacing: 12) {
                                        Text(s.name)
                                            .font(.custom(TextStyle.Weight.regular.postScriptName, size: 14, relativeTo: .subheadline))
                                            .foregroundStyle(.ink)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Text(StudySets.countLabel(s.items.count))
                                            .font(.custom(TextStyle.Weight.regular.postScriptName, size: 12.5, relativeTo: .caption))
                                            .monospacedDigit()
                                            .foregroundStyle(.muted)
                                            // The count rolls to its new value (a fade with Reduce Motion).
                                            .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(s.items.count)))
                                            .motion(Motion.control, value: s.items.count)
                                    }
                                }
                                #if os(macOS)
                                .toggleStyle(.checkbox)
                                .padding(.vertical, 4)
                                #else
                                .toggleStyle(CheckRowStyle())
                                #endif
                            }
                        }
                        .padding(.top, 8)
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel("Your sets")
                    }
                    FieldLabel(text: "New set").padding(.top, 16)
                    HStack(spacing: 8) {
                        TextField("New set", text: $name, prompt: placeholder("Name it"))
                            .focused($nameFocused)
                            .onSubmit(add)
                            .modifier(FieldLook(focused: nameFocused))
                            .accessibilityLabel("New set")
                        Button("Add", action: add)
                            .buttonStyle(.secondary)
                    }
                    .padding(.top, 6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
            }
        }
        .tint(.brand)
        .presentationDetents([.medium, .large])
        .presentationSizing(.form)
        .onChange(of: name) { _, text in
            let clamped = StudySets.clamp(text, Progress.LIMITS.name)
            if clamped != text { name = clamped }
        }
        .sensoryFeedback(.selection, trigger: progress.state.sets.values.filter { $0.items.contains(question.id) }.count)
    }

    private func add() {
        if StudySets.makeSet(named: name, with: question.id, progress: progress) { name = "" }
    }
}

#if os(iOS)
/// A multi-select row on iPhone and iPad (`min-h-11`, `gap-3`, a row fill under the pointer): the
/// label, then the system's list checkmark in Bankers' Green while checked. VoiceOver hears a
/// toggle. The Mac uses the system checkbox (`.toggleStyle(.checkbox)`).
private struct CheckRowStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        CheckRow(configuration: configuration)
    }

    private struct CheckRow: View {
        let configuration: ToggleStyleConfiguration
        @State private var hovering = false

        var body: some View {
            Button { configuration.isOn.toggle() } label: {
                HStack(spacing: 12) {
                    configuration.label
                    // Hidden, not removed, while unchecked, so the count doesn't shift.
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.brand)
                        .opacity(configuration.isOn ? 1 : 0)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(hovering ? Color.row : Color.clear, in: .rect(cornerRadius: 8))
                .contentShape(.rect(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, -8)
            .onHover { hovering = $0 }
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) { configuration.label }
            }
        }
    }
}
#endif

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
    @State private var formWidth: CGFloat = 0
    @FocusState private var focused: Bool
    @ScaledMetric(relativeTo: .subheadline) private var descriptionHeight: CGFloat = 76

    private static let hint = "The Coach picks questions from the bank and orders them from foundations to advanced."
    private static let errorID = "error"

    init(onMade: @escaping @MainActor (Progress.StudySet) -> Void) {
        self.onMade = onMade
        _model = State(initialValue: AISetModel())
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        DialogTitle(text: "Make a set with AI")
                        FieldLabel(text: "What do you want to practice?").padding(.top, 12)
                        TextField(
                            "What do you want to practice?",
                            text: $model.practice,
                            prompt: placeholder("e.g. LBO basics for a first-round interview"),
                            axis: .vertical
                        )
                        .lineLimit(3...)
                        .focused($focused)
                        .padding(.vertical, 10)
                        .frame(minHeight: descriptionHeight, alignment: .top)
                        .modifier(FieldLook(focused: focused))
                        .padding(.top, 6)
                        .accessibilityLabel("What do you want to practice?")
                        .accessibilityHint(Self.hint)
                        Text(Self.hint)
                            .font(.custom(TextStyle.Weight.regular.postScriptName, size: 12, relativeTo: .caption))
                            .foregroundStyle(.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 6)
                            .accessibilityHidden(true)
                        selects.padding(.top, 16)
                        if !model.error.isEmpty {
                            Text(model.error)
                                .font(.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote))
                                .lineSpacing(2)
                                .foregroundStyle(.weak)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 16)
                                .id(Self.errorID)
                                .transition(Motion.transition(reduceMotion: reduceMotion))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { formWidth = $0 }
                    .padding(20)
                    .motion(Motion.reveal, value: model.error)
                }
                .scrollDismissesKeyboard(.interactively)
                // Make set sits in the toolbar, away from the form's end: bring a failure into view.
                .onChange(of: model.error) { _, error in
                    guard !error.isEmpty else { return }
                    withAnimation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion)) {
                        proxy.scrollTo(Self.errorID, anchor: .bottom)
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(model.busy ? "Making your set…" : "Make set", action: submit)
                        .disabled(model.busy || Utils.trim(model.practice).isEmpty)
                }
            }
        }
        .tint(.brand)
        .presentationSizing(.form)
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

    /// Questions (`min-w-[120px] flex-1`) and Mix (`min-w-[160px] flex-[2]`), side by side 1 : 2
    /// while both fit, else one under the other.
    @ViewBuilder private var selects: some View {
        let count = select("Questions", selection: $model.count, options: StudySetAI.SIZES.map { ($0, "\($0)") })
        let mix = select("Mix", selection: $model.mix, options: StudySetAI.Mix.allCases.map { ($0, $0.label) })
        if formWidth >= 120 + 12 + 160 {
            HStack(alignment: .top, spacing: 12) {
                count.frame(width: max(120, (formWidth - 12) / 3))
                mix.frame(maxWidth: .infinity)
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                count
                mix
            }
        }
    }

    private func select<V: Hashable>(_ label: String, selection: Binding<V>, options: [(V, String)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(text: label)
            Picker(label, selection: selection) {
                ForEach(options, id: \.0) { option in
                    Text(option.1).tag(option.0)
                }
            }
            .systemSelect()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview("Sets") {
    @Previewable @State var view = StudySets.setView("")
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    StudySetsView(view: $view)
        .environment(\.content, catalog)
        .environment(ProgressStore(fileURL: nil))
        .environment(RoleStore(defaults: nil))
        .environment(Router())
}
