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
    static let footnote = "Private to you and saved on this device. With a topic, it’s also listed there."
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

    /// Anything typed: true when it would be lost by closing.
    var changed: Bool {
        let keyPoints = MyQuestionForm.pointsOf(points.map(\.text))
        guard let editing else { return !q.isEmpty || !a.isEmpty || !keyPoints.isEmpty }
        return q != editing.q || a != editing.a || keyPoints != editing.keyPoints
            || difficulty != editing.difficulty || topic != (editing.topic ?? "")
    }

    // Editing a field clears its error.

    // Each setter stores what was typed first, so the field redraws even when the kept text is
    // the old text (a character past the limit, a space before a point).

    func setQ(_ value: String) {
        q = value
        q = MyQuestionForm.clamp(value, Progress.LIMITS.prompt)
        errors[.q] = nil
    }

    func setA(_ value: String) {
        a = value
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

    /// Checks every field, then saves once: a second submit while saving is ignored, and the
    /// caller closes the sheet only on `.saved`, after the store has the question.
    func save(to store: ProgressStore, in catalog: Catalog) -> Outcome {
        guard !saving else { return .busy }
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
            return .saved(try store.saveMine(draft, in: catalog))
        } catch {
            // Only a wording the store can't keep gets here; say so where the web would.
            errors[.q] = "Write the question."
            return .invalid(.q)
        }
    }
}

/// Add a question, or Edit MY-n on one's own question: the wording and an answer are needed; key
/// points (up to five, one per field), the difficulty and a topic shape how it's drilled and where
/// else it's listed. Present it as a sheet; it closes itself on Cancel or once saved.
///
/// The web's `DialogCard` content (MyQuestionDialog.tsx) inside a native sheet: the 16 px semibold
/// title, then Question, Answer, Key points with its hint, Difficulty and Topic side by side (one
/// column where the web's 420 px rule stacks them), and the footnote, with the web's 13 px
/// semibold labels, 14 px fields (16 px on iPhone, as the web sets fields on phones), 12.5 px Weak
/// errors and `leading-normal` (1.5) lines. Fields keep their Control Border hairline (Weak with
/// an error) and get the 2 pt focus ring 1 pt outside, as `.question-note:focus-visible` draws it;
/// the selects are the web's bordered select (value, muted chevron) opening the system list.
/// iPhone, what moved and why: the dialog's Cancel and Add question / Save are the sheet's toolbar
/// buttons (Q8: a sheet's actions live there; on the Mac they sit at the sheet's bottom right, as
/// on the web), its Close × the toolbar's Cancel (the same action, Escape on a keyboard); the
/// bulleted key points textarea is one field per bullet in one box of the textarea's height (Q9),
/// since a phone keyboard has no reliable Enter or Backspace on an empty line (see
/// MyQuestionModel). The web closes without asking, so nothing asks here either; only a stray
/// swipe can't throw away what's been written.
///
/// Native touches:
/// - Liquid Glass system chrome: the sheet and its toolbar as iOS 26 and macOS 26 draw them; on
///   iPhone a full-height sheet (`.large`) with a drag indicator.
/// - Motion through Motion.swift: errors and added or removed key points fade and rise
///   (`Motion.reveal`, `Motion.disclosure`); with Reduce Motion they only fade.
/// - `.sensoryFeedback`: an error tap when a save finds a wrong field, a success tap once saved.
struct MyQuestionSheet: View {
    enum Field: Hashable {
        case q, a, point(UUID), difficulty, topic
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.content) private var content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ProgressStore.self) private var progress
    @Environment(\.isRegularWidth) private var regular
    @State private var model: MyQuestionModel
    @State private var failures = 0
    @State private var saves = 0
    @FocusState private var focus: Field?
    /// Dynamic Type's scale for the fields' minimum heights.
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    /// Inter at a web pixel size, scaling with Dynamic Type.
    fileprivate static func font(_ size: CGFloat, _ weight: TextStyle.Weight = .regular) -> Font {
        .custom(weight.postScriptName, size: size, relativeTo: size >= 15 ? .body : size >= 13 ? .subheadline : .caption)
    }

    /// The fields' text: the web's 14 px, 16 px on phones.
    private var fieldSize: CGFloat { regular ? 14 : 16 }
    private var fieldFont: Font { Self.font(fieldSize) }
    /// The Question field's `min-height: calc(2lh + 22px)` (70 pt on phones, 64 on the Mac).
    private var questionHeight: CGFloat { (fieldSize * 1.5 * 2 + 22) * scale }
    /// `.question-note`'s `min-height: calc(3lh + 26px)`, the Answer and Key points boxes (98, 89).
    private var noteHeight: CGFloat { (fieldSize * 1.5 * 3 + 26) * scale }

    #if os(macOS)
    /// A pointer needs no 44 pt rows: the points sit line under line, as in the web's textarea.
    private static let pointRowHeight: CGFloat = 0
    private static let pointRowPadding: CGFloat = 0
    private static let pointsPadding: CGFloat = 10
    #else
    private static let pointRowHeight: CGFloat = 44
    private static let pointRowPadding: CGFloat = 6
    private static let pointsPadding: CGFloat = 0
    #endif

    init(question: Progress.MyQuestion? = nil) {
        _model = State(initialValue: MyQuestionModel(question: question))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(MyQuestionForm.title(model.editing))
                        .font(Self.font(16, .semibold))
                        .webLeading(16)
                        .foregroundStyle(.inkStrong)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, -4)
                    questionField
                    answerField
                    pointsField
                    choices
                    Text(MyQuestionForm.footnote)
                        .font(Self.font(12))
                        .webLeading(12)
                        .foregroundStyle(.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .motion(Motion.reveal, value: model.errors)
                .motion(Motion.disclosure, value: model.points.map(\.id))
            }
            .scrollDismissesKeyboard(.interactively)
            .background(.surface)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { toolbar }
        }
        .tint(.brand)
        .presentationBackground(.surface)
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
        .onChange(of: focus) { old, new in
            guard case .point(let id) = old else { return }
            if case .point = new { model.leftPoint(id, toAnotherPoint: true) } else { model.leftPoint(id) }
        }
        #if os(macOS)
        .frame(minWidth: 480, idealWidth: 560, minHeight: 560, idealHeight: 680)
        #endif
        .presentationSizing(.form)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        ToolbarItem(placement: .confirmationAction) {
            Button(MyQuestionForm.submitLabel(model.editing), action: save)
                .disabled(model.saving)
                // Return breaks lines in the fields, so ⌘Return saves.
                .keyboardShortcut(.return, modifiers: .command)
        }
    }

    private func save() {
        switch model.save(to: progress, in: content) {
        case .saved:
            saves += 1
            dismiss()
        case .invalid(let key):
            failures += 1
            switch key {
            case .q: focus = .q
            case .a: focus = .a
            case .points: focus = model.points.first.map { .point($0.id) }
            }
            if let message = model.errors[key] {
                AccessibilityNotification.Announcement(message).post()
            }
        case .busy:
            break
        }
    }

    // MARK: Fields

    private var questionField: some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldLabel("Question")
            TextField(
                "Question",
                text: Binding(get: { model.q }, set: { model.setQ($0) }),
                prompt: Text("As an interviewer would ask it").foregroundStyle(Color.placeholder),
                axis: .vertical
            )
            .font(fieldFont)
            .webLeading(fieldSize)
            .foregroundStyle(.ink)
            .textFieldStyle(.plain)
            .focused($focus, equals: .q)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: questionHeight, alignment: .topLeading)
            .contentShape(.rect)
            .onTapGesture { focus = .q }
            .fieldBox(focused: focus == .q, invalid: model.errors[.q] != nil)
            .accessibilityLabel("Question")
            .accessibilityHint(model.errors[.q] ?? "")
            errorText(.q)
        }
    }

    private var answerField: some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldLabel("Answer")
            TextEditor(text: Binding(get: { model.a }, set: { model.setA($0) }))
                .font(fieldFont)
                .lineSpacing(fieldSize * WebLeading.extra)
                .foregroundStyle(.ink)
                .scrollContentBackground(.hidden)
                .focused($focus, equals: .a)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(minHeight: noteHeight)
                .overlay(alignment: .topLeading) {
                    if model.a.isEmpty {
                        Text("The answer you’d give in the interview")
                            .font(fieldFont)
                            .lineSpacing(fieldSize * WebLeading.extra)
                            .foregroundStyle(Color.placeholder)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 14)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .fieldBox(focused: focus == .a, invalid: model.errors[.a] != nil)
                .accessibilityLabel("Answer")
                .accessibilityHint(model.errors[.a] ?? "")
            errorText(.a)
        }
    }

    private var pointsField: some View {
        let invalid = model.errors[.points] != nil
        let hint = [MyQuestionForm.pointsHint, model.errors[.points]].compactMap { $0 }.joined(separator: " ")
        return VStack(alignment: .leading, spacing: 6) {
            fieldLabel("Key points", optional: true)
            VStack(spacing: 0) {
                ForEach(model.points) { point in
                    pointRow(point, hint: hint)
                }
            }
            .padding(.vertical, Self.pointsPadding)
            // The textarea's height; a tap below the points goes to the last one.
            .frame(maxWidth: .infinity, minHeight: noteHeight, alignment: .top)
            .contentShape(.rect)
            .onTapGesture { focus = model.points.last.map { .point($0.id) } }
            .fieldBox(focused: model.points.contains { focus == .point($0.id) }, invalid: invalid)
            Text(MyQuestionForm.pointsHint)
                .font(Self.font(12))
                .webLeading(12)
                .foregroundStyle(.muted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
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
            .font(fieldFont)
            .webLeading(fieldSize)
            .foregroundStyle(.ink)
            .textFieldStyle(.plain)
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
            .accessibilityLabel("Key points (optional)")
            .accessibilityHint(hint)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, Self.pointRowPadding)
        .frame(minHeight: Self.pointRowHeight)
        .contentShape(.rect)
        .onTapGesture { focus = .point(point.id) }
        .transition(Motion.transition(reduceMotion: reduceMotion))
    }

    /// Difficulty and Topic side by side, stacked 12 pt apart where the web's grid goes to one
    /// column (a viewport of 420 px or less). The iPhone sheet is the screen's width less 20 pt
    /// each side, so a 421 pt screen leaves 381 pt; iPad and Mac sheets are always wider.
    private var choices: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) {
                difficultyPicker
                topicPicker
            }
            .frame(minWidth: 381)
            VStack(alignment: .leading, spacing: 12) {
                difficultyPicker
                topicPicker
            }
        }
    }

    private var difficultyPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldLabel("Difficulty")
            select(
                "Difficulty", .difficulty, $model.difficulty,
                value: QuestionMeta.DIFFICULTIES.first { $0.id == model.difficulty }?.label ?? ""
            ) {
                ForEach(QuestionMeta.DIFFICULTIES, id: \.id) { d in
                    Text(d.label).tag(d.id)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var topicPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldLabel("Topic", optional: true)
            select("Topic (optional)", .topic, $model.topic, value: model.topic.isEmpty ? "No topic" : model.topic) {
                Text("No topic").tag("")
                ForEach(content.chapters) { c in
                    Text(c.name).tag(c.name)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The web's `<select>`: Surface, a Control Border hairline, 44 pt tall, the value in Ink 10 pt
    /// in and the arrow at the right; it opens the system list of choices, the current one checked.
    /// Keyboard focus shows the app's ring 3 pt outside, the web's `:focus-visible`.
    private func select<Value: Hashable, Options: View>(
        _ label: String, _ field: Field, _ selection: Binding<Value>, value: String,
        @ViewBuilder options: () -> Options
    ) -> some View {
        let choices = options()
        return SwiftUI.Menu {
            Picker(label, selection: selection) { choices }
                .pickerStyle(.inline)
                .labelsHidden()
        } label: {
            Text(value)
                .font(fieldFont)
                .foregroundStyle(.ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.leading, 10)
                .padding(.trailing, 32)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .overlay(alignment: .trailing) {
                    Image(systemName: "chevron.down")
                        .font(Self.font(12))
                        .foregroundStyle(.iconMuted)
                        .padding(.trailing, 12)
                        .accessibilityHidden(true)
                }
                .background(.surface, in: .rect(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.controlBorder, lineWidth: 1) }
                .contentShape(.rect(cornerRadius: 8))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focused($focus, equals: field)
        .focusEffectDisabled()
        .overlay {
            if focus == field {
                RoundedRectangle(cornerRadius: 13).strokeBorder(Color.focus, lineWidth: 2).padding(-5)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }

    /// The web's `<label>`: VoiceOver hears it on the field itself, so the text is hidden.
    private func fieldLabel(_ name: String, optional: Bool = false) -> some View {
        Group {
            if optional {
                // The web's `font-normal text-muted`.
                Text("\(name) \(Text("(optional)").font(Self.font(13)).foregroundStyle(.muted))")
            } else {
                Text(name)
            }
        }
        .font(Self.font(13, .semibold))
        .webLeading(13)
        .foregroundStyle(.inkStrong)
        .accessibilityHidden(true)
    }

    /// An error under its field; VoiceOver hears it with the field and when it appears.
    @ViewBuilder
    private func errorText(_ key: MyQuestionForm.Key) -> some View {
        if let message = model.errors[key] {
            Text(message)
                .font(Self.font(12.5))
                .webLeading(12.5)
                .foregroundStyle(.weak)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
                .transition(Motion.transition(reduceMotion: reduceMotion))
        }
    }
}

/// The web's `leading-normal` (line-height 1.5) on Inter, whose own line is about 1.21 em: the
/// rest goes between lines and, as CSS's half-leading, above the first and below the last.
private enum WebLeading {
    static let extra: CGFloat = 1.5 - 1.21
}

private extension View {
    func webLeading(_ size: CGFloat) -> some View {
        lineSpacing(size * WebLeading.extra).padding(.vertical, size * WebLeading.extra / 2)
    }

    /// A field's box: Surface and a Control Border hairline (Weak with an error); while it's being
    /// edited, `.question-note:focus-visible`'s 2 pt Progress Green ring 1 pt outside the border.
    func fieldBox(focused: Bool, invalid: Bool) -> some View {
        background(.surface, in: .rect(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(invalid ? Color.weak : Color.controlBorder, lineWidth: 1)
            }
            .overlay {
                if focused {
                    RoundedRectangle(cornerRadius: 11).strokeBorder(Color.focus, lineWidth: 2).padding(-3)
                        .allowsHitTesting(false)
                }
            }
            .focusEffectDisabled()
    }
}

#Preview("Add") {
    MyQuestionSheet()
        .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
        .environment(ProgressStore(fileURL: nil))
}
