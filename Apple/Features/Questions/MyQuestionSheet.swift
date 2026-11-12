import SwiftUI

/// The rules of the Add / Edit question form (src/components/questions/MyQuestionDialog.tsx): how a
/// key point loses its bullet, how a typed or pasted line break starts the next point, what's
/// saved, and the errors each field shows. MyQuestionSheetTests pins them to the web dialog's own
/// outputs (Apple/scripts/goldens/myQuestion.json).
enum MyQuestionForm {
    /// The fields that can show an error, in the order focus goes to the first wrong one.
    enum Key: String, CaseIterable, Hashable, Sendable {
        case q, a, points
    }

    private static let bullets: Set<Unicode.Scalar> = ["•", "*", "-"]

    /// The web's `/^\s*[•*-]\s*/` removed: leading spaces, one bullet (•, * or -) and the spaces
    /// after it. A line without a bullet is left as it is, leading spaces and all.
    static func unbullet(_ line: String) -> String {
        let scalars = line.unicodeScalars
        var i = scalars.startIndex
        while i < scalars.endIndex, Utils.isJSSpace(scalars[i]) { i = scalars.index(after: i) }
        guard i < scalars.endIndex, bullets.contains(scalars[i]) else { return line }
        i = scalars.index(after: i)
        while i < scalars.endIndex, Utils.isJSSpace(scalars[i]) { i = scalars.index(after: i) }
        return String(scalars[i...])
    }

    private static func isBreak(_ c: Character) -> Bool { c == "\n" || c == "\r\n" }

    /// Saved key points as the field shows them (`bulleted`): one point per line, each without
    /// its bullet.
    static func lines(_ text: String) -> [String] {
        text.split(omittingEmptySubsequences: false, whereSeparator: isBreak).map { unbullet(String($0)) }
    }

    /// A point's text after an edit, split into points at each line break, as the web's bulleted
    /// field has it. A point is the web line after its "• ", so only spaces before it go: a typed
    /// "-5% growth" keeps its dash. Text put in at once (a paste) loses its bullets line by line,
    /// trimmed first when it holds lines (`pastePoints`). One character in (typing, Return) is
    /// typing; the inserted text is what differs from the old text.
    static func edited(_ old: String, _ value: String) -> [String] {
        let o = Array(old), v = Array(value)
        var start = 0
        while start < o.count, start < v.count, o[start] == v[start] { start += 1 }
        var end = 0
        while end < o.count - start, end < v.count - start, o[o.count - 1 - end] == v[v.count - 1 - end] {
            end += 1
        }
        var inserted = String(v[start..<(v.count - end)])
        if inserted.count > 1 {
            if inserted.contains(where: isBreak) { inserted = Utils.trim(inserted) }
            inserted = lines(inserted).joined(separator: "\n")
        }
        let text = String(v[..<start]) + inserted + String(v[(v.count - end)...])
        return text.split(omittingEmptySubsequences: false, whereSeparator: isBreak).map { line in
            let scalars = line.unicodeScalars
            return String(scalars[(scalars.firstIndex { !Utils.isJSSpace($0) } ?? scalars.endIndex)...])
        }
    }

    /// The points as saved (`pointsOf` of the web's "• " lines): trimmed, empty ones dropped.
    static func pointsOf(_ lines: [String]) -> [String] {
        lines.map(Utils.trim).filter { !$0.isEmpty }
    }

    /// The field's `maxLength`, which counts UTF-16 code units as the browser does, cut back to a
    /// whole character.
    static func clamp(_ text: String, _ limit: Int) -> String {
        guard text.utf16.count > limit else { return text }
        var end = text.utf16.index(text.utf16.startIndex, offsetBy: limit)
        while end > text.startIndex, String.Index(end, within: text) == nil {
            end = text.utf16.index(before: end)
        }
        return String(text[..<end])
    }

    /// Every error at once: the wording and the answer are needed; at most five key points, each
    /// under 200 characters (too many is said first).
    static func errors(q: String, a: String, keyPoints: [String]) -> [Key: String] {
        let limits = Progress.LIMITS
        var found: [Key: String] = [:]
        if Utils.trim(q).isEmpty { found[.q] = "Write the question." }
        if Utils.trim(a).isEmpty { found[.a] = "Write the answer you’d want to give." }
        if keyPoints.count > limits.keyPoints {
            found[.points] = "Up to \(limits.keyPoints) key points, one per bullet."
        } else if keyPoints.contains(where: { $0.utf16.count > limits.point }) {
            found[.points] = "Keep each key point under \(limits.point) characters."
        }
        return found
    }

    /// The first field with an error, in the form's order.
    static func first(_ errors: [Key: String]) -> Key? {
        Key.allCases.first { errors[$0] != nil }
    }

    static func title(_ question: Progress.MyQuestion?) -> String {
        question.map { "Edit \($0.number)" } ?? "Add a question"
    }

    static func submitLabel(_ question: Progress.MyQuestion?) -> String {
        question == nil ? "Add question" : "Save"
    }

    static let pointsHint = "Up to \(Progress.LIMITS.keyPoints), one per bullet. Drills score your answer on them."
}

/// The form's state: the fields, their errors, and whether a save is under way.
@MainActor @Observable
final class MyQuestionModel {
    /// One key point's field. Its id keeps focus on the right one as points come and go.
    struct Point: Identifiable, Hashable, Sendable {
        let id: UUID
        var text: String

        init(_ text: String = "") {
            id = UUID()
            self.text = text
        }
    }

    enum Outcome: Equatable {
        case saved(Progress.MyQuestion)
        case invalid(MyQuestionForm.Key)
        case busy
    }

    /// The form's focusable fields.
    enum Field: Hashable {
        case q, a, point(UUID)
    }

    let editing: Progress.MyQuestion?
    private(set) var q: String
    private(set) var a: String
    /// Never empty: with no points, one empty field shows the placeholder.
    private(set) var points: [Point]
    var difficulty: Difficulty
    /// A `Chapter.name`, or "" for No topic.
    var topic: String
    private(set) var errors: [MyQuestionForm.Key: String] = [:]
    private(set) var saving = false
    /// Set once saved: the sheet is closing, so a second Save (a double tap) adds nothing.
    private(set) var saved = false

    init(question: Progress.MyQuestion? = nil) {
        editing = question
        q = question?.q ?? ""
        a = question?.a ?? ""
        // Saved without their bullets, they come back one per field.
        let lines = question.map { MyQuestionForm.lines($0.keyPoints.joined(separator: "\n")) } ?? []
        points = lines.isEmpty ? [Point()] : lines.map(Point.init)
        difficulty = question?.difficulty ?? .medium
        topic = question?.topic ?? ""
    }

    /// Any field off what the sheet opened with: true when it would be lost by closing.
    var changed: Bool {
        let keyPoints = MyQuestionForm.pointsOf(points.map(\.text))
        guard let editing else {
            return !q.isEmpty || !a.isEmpty || !keyPoints.isEmpty || difficulty != .medium || !topic.isEmpty
        }
        return q != editing.q || a != editing.a || keyPoints != editing.keyPoints
            || difficulty != editing.difficulty || topic != (editing.topic ?? "")
    }

    // Editing a field clears its error.

    // The Question and Answer setters clamp; the sheet's `.onChange` shows the clamp in the field.
    // `setPoint` stores what was typed first (a space before a point).

    func setQ(_ value: String) {
        q = MyQuestionForm.clamp(value, Progress.LIMITS.prompt)
        errors[.q] = nil
    }

    func setA(_ value: String) {
        a = MyQuestionForm.clamp(value, Progress.LIMITS.answer)
        errors[.a] = nil
    }

    /// A point's new text. A line break in it (Return, or pasted lines) splits it into points
    /// from there; the point to focus next comes back, the last one made.
    @discardableResult
    func setPoint(_ id: Point.ID, _ value: String) -> Point.ID? {
        guard let i = points.firstIndex(where: { $0.id == id }) else { return nil }
        errors[.points] = nil
        let old = points[i].text
        points[i].text = value
        let lines = MyQuestionForm.edited(old, value)
        points[i].text = lines[0]
        guard lines.count > 1 else { return nil }
        let added = lines.dropFirst().map(Point.init)
        points.insert(contentsOf: added, at: i + 1)
        return added.last?.id
    }

    /// Return on a point where the platform submits instead of breaking the line (the Mac): a new
    /// point after it.
    func addPoint(after id: Point.ID) -> Point.ID {
        let point = Point()
        let i = points.firstIndex { $0.id == id }.map { $0 + 1 } ?? points.endIndex
        points.insert(point, at: i)
        errors[.points] = nil
        return point.id
    }

    /// Delete on an empty point removes it; the point to focus comes back (the one before it, or
    /// for the first, the one after). The last field stays.
    func removePoint(_ id: Point.ID) -> Point.ID? {
        guard points.count > 1, let i = points.firstIndex(where: { $0.id == id }),
              points[i].text.isEmpty
        else { return nil }
        points.remove(at: i)
        errors[.points] = nil
        return points[i > 0 ? i - 1 : 0].id
    }

    /// Focus left a point: an empty one goes (touch keyboards have no Delete to press on an
    /// empty field). Leaving the key points with only empty ones, one empty field shows the
    /// placeholder again.
    func leftPoint(_ id: Point.ID, toAnotherPoint: Bool = false) {
        if !toAnotherPoint, MyQuestionForm.pointsOf(points.map(\.text)).isEmpty {
            if points.count > 1 || !points[0].text.isEmpty { points = [Point()] }
            return
        }
        guard points.count > 1, let i = points.firstIndex(where: { $0.id == id }), points[i].text.isEmpty
        else { return }
        points.remove(at: i)
    }

    /// Checks every field, then saves once: a second submit while or after saving is ignored,
    /// and the caller closes the sheet only on `.saved`, after the store has the question.
    func save(to store: ProgressStore, in catalog: Catalog) -> Outcome {
        guard !saving, !saved else { return .busy }
        let keyPoints = MyQuestionForm.pointsOf(points.map(\.text))
        errors = MyQuestionForm.errors(q: q, a: a, keyPoints: keyPoints)
        if let first = MyQuestionForm.first(errors) { return .invalid(first) }
        saving = true
        defer { saving = false }
        let draft = Progress.MineDraft(
            id: editing?.id, q: q, a: a, keyPoints: keyPoints,
            difficulty: difficulty, topic: topic.isEmpty ? nil : topic
        )
        do {
            let mine = try store.saveMine(draft, in: catalog)
            saved = true
            return .saved(mine)
        } catch {
            // Only a wording the store can't keep gets here; say so where the web would.
            errors[.q] = "Write the question."
            return .invalid(.q)
        }
    }

    /// After a save finds a wrong field: says its error to VoiceOver and gives the field to focus.
    func flag(_ key: MyQuestionForm.Key) -> Field? {
        if let message = errors[key] { AccessibilityNotification.Announcement(message).post() }
        switch key {
        case .q: return .q
        case .a: return .a
        case .points: return points.first.map { .point($0.id) }
        }
    }
}


/// Add a question, or Edit MY-n on one's own question: the wording and an answer are needed; key
/// points (up to five, one per field), the difficulty and a topic shape how it's drilled and where
/// else it's listed. Present it as a sheet; it closes itself on Cancel or once saved.
///
/// The web's `DialogCard` (MyQuestionDialog.tsx) as a native form sheet: the title is the sheet's
/// navigation title, the fields a grouped `Form` in the web's order (Question, Answer, Key points
/// with its hint, Difficulty and Topic, the footnote as the last section's footer), the web's
/// labels as section headers (13 px semibold, "(optional)" muted) and each error in Weak under its
/// field.
/// iPhone, what moved vs the web at 375 px and why: the title moves into the inline navigation
/// bar; Close ×, Cancel and Add question / Save become the toolbar's Cancel and confirm (a sheet's
/// actions live there; Escape and ⌘Return on a keyboard); Difficulty and Topic, side by side on
/// the web above 420 px, are two select rows (the web's menu panel, not the system's glass menu), label leading and value
/// trailing. The bulleted
/// key points textarea is one row per bullet, since a phone keyboard has no reliable Enter or
/// Backspace on an empty line (see MyQuestionModel). The web closes without asking, so nothing asks
/// here either; only a stray swipe can't throw away what's been written.
/// iPad and Mac: the same Form in a form-sized sheet (`presentationSizing(.form)`); on the Mac a
/// window sheet with its buttons at the bottom right, as on the web.
///
/// Native touches:
/// - System sheet and toolbar (Liquid Glass on iOS 26 / macOS 26), no painted background; on
///   iPhone full height with a drag indicator.
/// - Difficulty and Topic open the web's menu panel (`ActionMenu`), the chosen option in Prep Cyan;
///   the fields draw the system focus effect.
/// - Motion through Motion.swift: errors and added or removed key points animate
///   (`Motion.reveal`, `Motion.disclosure`); with Reduce Motion they only fade.
/// - `.sensoryFeedback`: an error tap when a save finds a wrong field, a success tap once saved.
struct MyQuestionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.content) private var content
    @Environment(ProgressStore.self) private var progress
    @State private var model: MyQuestionModel
    @State private var failures = 0
    @State private var saves = 0
    @State private var confirmDiscard = false
    @FocusState private var focus: MyQuestionModel.Field?

    init(question: Progress.MyQuestion? = nil) {
        _model = State(initialValue: MyQuestionModel(question: question))
    }

    var body: some View {
        NavigationStack {
            MyQuestionFields(model: model, focus: $focus)
                .navigationTitle(MyQuestionForm.title(model.editing))
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar { toolbar }
        }
        .tint(.brand)
        #if os(iOS)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        #endif
        // What they've written isn't lost to a stray swipe; Cancel still closes it.
        .interactiveDismissDisabled(model.saving || model.changed)
        .sensoryFeedback(.error, trigger: failures)
        .sensoryFeedback(.success, trigger: saves)
        // The web's dialog focuses its first field when it opens.
        .task { if focus == nil { focus = .q } }
        #if os(macOS)
        .frame(minWidth: 480, idealWidth: 560, minHeight: 560, idealHeight: 680)
        #endif
        .presentationSizing(.form)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            // A changed question asks first, since the swipe down is blocked then.
            Button("Cancel") {
                if model.changed { confirmDiscard = true } else { dismiss() }
            }
            .keyboardShortcut(.cancelAction)
            .confirmationDialog(Text(verbatim: "Discard this question?"), isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button(role: .destructive) { dismiss() } label: { Text(verbatim: "Discard") }
                Button(role: .cancel) {} label: { Text(verbatim: "Keep editing") }
            }
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .confirmationAction) {
            Button(MyQuestionForm.submitLabel(model.editing), action: save)
                .disabled(model.saving || model.saved)
                // Return breaks lines in the fields, so ⌘Return saves.
                .keyboardShortcut(.return, modifiers: .command)
        }
        .sharedBackgroundVisibility(.hidden)
    }

    private func save() {
        switch model.save(to: progress, in: content) {
        case .saved:
            saves += 1
            dismiss()
        case .invalid(let key):
            failures += 1
            focus = model.flag(key)
        case .busy:
            break
        }
    }
}

/// The form's fields in the web's order (Question, Answer, Key points with its hint, Difficulty and
/// Topic) as one grouped `Form`, between what the screen puts above and under them: nothing in
/// the sheet (its bar holds the title and buttons); My questions' start puts its heading over
/// them and its Add question under them. The screen owns the model, the focus and the save.
struct MyQuestionFields<Top: View, Bottom: View>: View {
    @Bindable var model: MyQuestionModel
    @FocusState.Binding var focus: MyQuestionModel.Field?
    @ViewBuilder let top: Top
    @ViewBuilder let bottom: Bottom

    @Environment(\.content) private var content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isRegularWidth) private var regular
    /// The Answer's minimum height, the web's three-line `.question-note`.
    @ScaledMetric(relativeTo: .body) private var answerHeight: CGFloat = 88

    /// The fields' text: the web's 14 px, 16 px on phones.
    private var fieldFont: Font { .inter(.regular, size: regular ? 14 : 16, relativeTo: regular ? .subheadline : .body) }

    /// What the Question and Answer fields show, as typed. The model clamps; `.onChange` puts the
    /// clamped text back in a later update, which the field shows (clamped in the same update, it
    /// would equal the last render's text and the field would keep the extra characters).
    @State private var qText: String
    @State private var aText: String

    init(
        model: MyQuestionModel, focus: FocusState<MyQuestionModel.Field?>.Binding,
        @ViewBuilder top: () -> Top, @ViewBuilder bottom: () -> Bottom
    ) {
        _model = Bindable(model)
        _focus = focus
        self.top = top()
        self.bottom = bottom()
        _qText = State(initialValue: model.q)
        _aText = State(initialValue: model.a)
    }

    var body: some View {
        Form {
            top
            SwiftUI.Section {
                questionField
            } header: {
                header("Question")
            } footer: {
                errorText(.q)
            }
            .listRowBackground(Color.card)
            SwiftUI.Section {
                answerField
            } header: {
                header("Answer")
            } footer: {
                errorText(.a)
            }
            .listRowBackground(Color.card)
            // The app's card on each field (the system's grey sat on the navy page in dark).
            pointsSection
                .listRowBackground(Color.card)
            SwiftUI.Section {
                difficultyPicker
                topicPicker
            }
            .listRowBackground(Color.card)
            bottom
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(.page)
        .motion(Motion.reveal, value: model.errors)
        .motion(Motion.disclosure, value: model.points.map(\.id))
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: focus) { old, new in
            guard case .point(let id) = old else { return }
            if case .point = new { model.leftPoint(id, toAnotherPoint: true) } else { model.leftPoint(id) }
        }
    }

    // MARK: Fields

    private var questionField: some View {
        TextField(
            "Question",
            text: $qText,
            prompt: Text("As an interviewer would ask it").foregroundStyle(Color.placeholder),
            axis: .vertical
        )
        // The web's two-row textarea, growing with the text.
        .lineLimit(2...)
        .labelsHidden()
        // Hidden, the title isn't spoken; VoiceOver would hear only the prompt.
        .accessibilityLabel("Question")
        .font(fieldFont)
        .foregroundStyle(.ink)
        .focused($focus, equals: .q)
        .accessibilityHint(model.errors[.q] ?? "")
        .onChange(of: qText) { _, text in
            model.setQ(text)
            if model.q != text { qText = model.q }
        }
    }

    /// A `TextEditor`, so Return breaks lines on the Mac too. It has no prompt, so the web's
    /// placeholder sits where its first line starts (the editor's own text insets).
    private var answerField: some View {
        TextEditor(text: $aText)
            .font(fieldFont)
            .foregroundStyle(.ink)
            .scrollContentBackground(.hidden)
            .focused($focus, equals: .a)
            .frame(minHeight: answerHeight)
            .overlay(alignment: .topLeading) {
                if model.a.isEmpty {
                    Text("The answer you’d give in the interview")
                        .font(fieldFont)
                        .foregroundStyle(Color.placeholder)
                        .padding(.horizontal, 5)
                        #if os(iOS)
                        .padding(.vertical, 8)
                        #endif
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel("Answer")
            .accessibilityHint(model.errors[.a] ?? "")
            .onChange(of: aText) { _, text in
                model.setA(text)
                if model.a != text { aText = model.a }
            }
    }

    private var pointsSection: some View {
        let hint = [MyQuestionForm.pointsHint, model.errors[.points]].compactMap { $0 }.joined(separator: " ")
        return SwiftUI.Section {
            ForEach(model.points) { point in
                pointRow(point, hint: hint)
            }
        } header: {
            header("Key points", optional: true)
        } footer: {
            // The hint is VoiceOver's only (each point's hint); the footer shows the error.
            errorText(.points)
        }
    }

    private func pointRow(_ point: MyQuestionModel.Point, hint: String) -> some View {
        // The web's placeholder "• What the interviewer listens for": only while the one point is
        // empty and not being edited (focused, the web's field holds an Ink "• " and its caret).
        let prompting = model.points.count == 1 && point.text.isEmpty && focus != .point(point.id)
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            // The web's "• ", the space included so it scales with the text.
            Text("•\u{00A0}")
                .font(fieldFont)
                .foregroundStyle(prompting ? Color.placeholder : Color.ink)
                .accessibilityHidden(true)
            TextField(
                "Key points (optional)",
                text: Binding(
                    get: { point.text },
                    set: { value in
                        if let next = model.setPoint(point.id, value) { focus = .point(next) }
                    }
                ),
                // Never nil: without a prompt the title would show as the placeholder.
                prompt: Text(prompting ? "What the interviewer listens for" : "")
                    .foregroundStyle(Color.placeholder),
                axis: .vertical
            )
            .labelsHidden()
            .accessibilityLabel("Key points (optional)")
            .font(fieldFont)
            .foregroundStyle(.ink)
            .focused($focus, equals: .point(point.id))
            #if os(macOS)
            // The Mac submits on Return instead of breaking the line: start the next point.
            .onSubmit { focus = .point(model.addPoint(after: point.id)) }
            #endif
            // With a hardware keyboard, Delete on an empty point removes it.
            .onKeyPress(.delete) {
                guard let next = model.removePoint(point.id) else { return .ignored }
                focus = .point(next)
                return .handled
            }
            .accessibilityHint(hint)
        }
    }

    private var difficultyPicker: some View {
        selectRow(labelText("Difficulty"), title: "Difficulty", selection: $model.difficulty,
                  options: QuestionMeta.DIFFICULTIES.map { (value: $0.id, label: $0.label) })
    }

    private var topicPicker: some View {
        selectRow(labelText("Topic", optional: true), title: "Topic (optional)", selection: $model.topic,
                  options: [(value: "", label: "No topic")] + content.chapters.map { (value: $0.name, label: $0.name) })
    }

    /// A Form row that opens the web's panel: the styled label leading, the chosen value and a
    /// chevron trailing, as a menu Picker's row reads. `MenuRow` takes a plain title, so the
    /// "(optional)" in the label would be lost.
    private func selectRow<Value: Hashable>(_ label: Text, title: String, selection: Binding<Value>, options: [(value: Value, label: String)]) -> some View {
        let value = options.first { $0.value == selection.wrappedValue }?.label ?? ""
        return ActionMenu(title: title, items: ActionMenuItem.choices(options, selection)) {
            HStack(spacing: Space.tight) {
                label
                Spacer(minLength: Space.snug)
                Text(verbatim: value)
                    .foregroundStyle(.cardBody)
                    .multilineTextAlignment(.trailing)
                Image(icon: "lucide.chevron-down")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(value)
    }

    /// The web's `<label>`: 13 px semibold Ink Strong, "(optional)" in `font-normal text-muted`.
    private func labelText(_ name: String, optional: Bool = false) -> Text {
        let text = optional
            ? Text("\(name) \(Text("(optional)").font(.inter(.regular, size: 13, relativeTo: .subheadline)).foregroundStyle(.muted))")
            : Text(name)
        return text.font(.inter(.semibold, size: 13, relativeTo: .subheadline)).foregroundStyle(.inkStrong)
    }

    /// A section header in the web's case. VoiceOver hears the name on the field itself.
    private func header(_ name: String, optional: Bool = false) -> some View {
        labelText(name, optional: optional)
            .textCase(nil)
            .accessibilityHidden(true)
    }

    /// An error under its field; VoiceOver hears it with the field and when it appears.
    @ViewBuilder
    private func errorText(_ key: MyQuestionForm.Key) -> some View {
        if let message = model.errors[key] {
            Text(message)
                .font(.inter(.regular, size: 13, relativeTo: .caption))
                .foregroundStyle(.weak)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
                .transition(Motion.transition(reduceMotion: reduceMotion))
        }
    }
}

extension MyQuestionFields where Top == EmptyView, Bottom == EmptyView {
    init(model: MyQuestionModel, focus: FocusState<MyQuestionModel.Field?>.Binding) {
        self.init(model: model, focus: focus, top: { EmptyView() }, bottom: { EmptyView() })
    }
}

#Preview("Add") {
    MyQuestionSheet()
        .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
        .environment(ProgressStore(fileURL: nil))
}
