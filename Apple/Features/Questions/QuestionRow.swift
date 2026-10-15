import SwiftUI

// One question in a list (src/components/questions/QuestionRow.tsx): Your list, All questions, My
// questions and a set's questions. Tapping the row shows its Ideal answer (and the student's note)
// inline, the top part tinted while open; only one row per list is open, which the list owns
// (`quickOpen` / `onQuickToggle`, the web's `quickId`). Its "N wordings" chip opens "Also asked as"
// under the question. The crown and triangle tag it Mastered or Weak (the student's call; its score,
// shown read-only, comes only from drills), the star saves it and the chevron opens its page.
// Escape inside the row closes the answer and puts focus back on the row.
//
// iPhone (the web at 375 px, its `max-width: 700px` rules): the web's phone row, unchanged in what
// it shows. The number shares a 44 pt first line with Mastered, Star, Weak and Open at the right;
// the question runs full width under it, then the meta line, then the wordings; the answer opens
// full width under the row. Nothing moved behind a tap: the row already leads with the question
// and its marks. Tooltips are pointer-only, as on the web's touch layout.
// At accessibility text sizes (any device) the row takes this same stacked layout, so the question
// never shares its width with the number column and four 44 pt buttons; the mark icons stop
// growing at xxxLarge (VoiceOver names them, and iOS's Large Content Viewer shows them on a long
// press).
// iPad and Mac (the web at Laptop L): the desktop row: a 62 pt number column, the question beside
// it, the meta line and wordings under the question, the marks at the right on the question's
// first line, the answer indented under the question.
//
// Native touches:
// - Swipe actions (iOS): Star on the leading edge, Mastered and Weak on the trailing one, titled
//   with the buttons' own tooltips. A context menu offers Star, Mastered and Weak, the swipe
//   actions in their order (HIG: match top menu actions to swipe actions), then Open question
//   after a divider. On iOS its preview is the row as the web's quick open shows it (the tinted
//   question with its marks and meta line over the Ideal answer and note), at the phone's 375 pt.
//   Every one of these stays a visible button on the row.
// - One `.sensoryFeedback(.selection)` per mark the student changes, from the button, the swipe or
//   the menu alike (a tap counter, so a change made elsewhere, or a second trigger, never buzzes).
// - "Last score" counts with `.numericText()` when a drill changes it.
// - Motion through Shared/Design/Motion.swift: the answer opens with the disclosure spring, a mark
//   grows with the snappy control spring; with Reduce Motion both only fade.
// - The row is the `navigationTransition(.zoom)` source of its page on iPhone (`\.questionZoom`).
// - No system hover platter on the marks (iPadOS): the web's own hover (the icon grows, the row
//   tints) is the pointer effect, as index.css says the row's icons have no hover circle.
// The marks are the web's own outlines (MarkIcon), not SF Symbols, so symbol effects can't run on
// them; a pressed mark grows instead (`.mark-icon`, 1 to 1.18).
//
// In a `List` the row draws its own insets, page-colored background and full-width `.cardBorder`
// divider (the web's `divide-y`); the list gives the page gutter (BankColumn's padding) and the
// border above and below (`border-y`).
struct QuestionRow: View {
    let question: Question
    /// The list the question page steps through when this row opens it (the web's `questionsUrl`
    /// view at `openQuestion`), chosen by the screen that shows the row.
    let list: QuestionView
    /// How often it's asked for the role, shown left of the difficulty.
    let tier: Relevance.Tier?
    let quickOpen: Bool
    let onQuickToggle: (Bool) -> Void

    init(question: Question, list: QuestionView, tier: Relevance.Tier?, quickOpen: Bool, onQuickToggle: @escaping (Bool) -> Void) {
        self.question = question
        self.list = list
        self.tier = tier
        self.quickOpen = quickOpen
        self.onQuickToggle = onQuickToggle
    }

    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router
    @Environment(\.questionZoom) private var zoom
    @Environment(\.isRegularWidth) private var regularWidth
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var waysOpen = false
    @State private var hovering = false
    @State private var actionsWidth: CGFloat = 0
    /// Counts the student's mark changes on this row, for one haptic each.
    @State private var markChanges = 0
    @FocusState private var rowFocused: Bool

    /// The web's `w-[62px]` number column; the meta indent (`ml-[74px]`) adds the 12 pt gap to the
    /// question, the answer's (`ml-[87px]`) also the row's 12 pt padding and 1 pt, so all three stay
    /// lined up with the question as the number grows.
    @ScaledMetric(relativeTo: .caption) private var numberColumn: CGFloat = 62
    private var metaInset: CGFloat { numberColumn + 12 }
    private var answerInset: CGFloat { numberColumn + 25 }
    @ScaledMetric(relativeTo: .body) private var readingWidth: CGFloat = RowType.readingWidth

    private var x: Question { question }
    private var stacked: Bool { !regularWidth || dynamicTypeSize.isAccessibilitySize }
    private var starred: Bool { progress.state.starred[x.id] == true }
    private var tag: QuestionMeta.Tag? { progress.state.tags[x.id] }
    private var note: String? { progress.noteOf(x.id).flatMap { $0.isEmpty ? nil : $0 } }
    private var drill: Progress.DrillRecord? { progress.drillHistory(x.id) }

    var body: some View {
        let content = VStack(spacing: 0) {
            main
            if quickOpen {
                answer.transition(Motion.transition(reduceMotion: reduceMotion))
            }
        }
        .onKeyPress(.escape) {
            guard quickOpen else { return .ignored }
            toggleAnswer(false)
            rowFocused = true
            return .handled
        }
        .sensoryFeedback(.selection, trigger: markChanges)
        // A List centers a row in its cell, so while the cell eased to a new height (the wordings
        // or the answer opening or closing) the whole row jumped by half the change and the chip's
        // label lagged behind it. Pinned to the cell's top, nothing above what opens moves; clipped
        // at the cell's bottom, what opens is uncovered as the cell grows and the rows below slide,
        // as the web's clipped `answer-reveal`. The clip spares the top and sides for focus rings.
        .frame(maxHeight: .infinity, alignment: .top)
        .mask(alignment: .top) { Rectangle().padding(.horizontal, -8).padding(.top, -8) }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.page)
        .listRowSeparatorTint(Color.cardBorder)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }

        #if os(iOS)
        content
            .swipeActions(edge: .leading) { starAction }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                tagAction(.mastered)
                tagAction(.weak)
            }
            .contextMenu { menu } preview: {
                QuickOpenPeek(
                    question: x, tier: tier, starred: starred, tag: tag,
                    score: Progress.lastScore(drill), band: Progress.scoreBandOf(drill), note: note
                )
            }
        #else
        content.contextMenu { menu }
        #endif
    }

    // MARK: - The row

    @ViewBuilder private var main: some View {
        Group {
            if stacked {
                // The web's phone grid: the number's 44 pt line shares its height with the marks.
                ZStack(alignment: .topTrailing) {
                    VStack(alignment: .leading, spacing: 0) {
                        rowButton
                        metaLine.padding(.top, 4)
                        wordings(inset: 0)
                    }
                    actions
                }
                .padding(.top, 4)
                .padding(.bottom, 14)
            } else {
                HStack(alignment: .top, spacing: 4) {
                    VStack(alignment: .leading, spacing: 0) {
                        rowButton
                        metaLine.padding(.top, 4).padding(.leading, metaInset)
                        wordings(inset: metaInset)
                    }
                    .padding(.vertical, 20)
                    .padding(.trailing, 8)
                    actions.padding(.top, 10)
                }
                .padding(.horizontal, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The row's click area stretches over the whole row, as the web's `after:inset-0`; the
        // chip and the marks take their own taps.
        .contentShape(Rectangle())
        .onTapGesture { toggleAnswer(!quickOpen) }
        .background(hovering ? Color.row : quickOpen ? Color.tab : Color.clear)
        .motion(Motion.feedback, value: hovering)
        .onHover { hovering = $0 }
        .modifier(ZoomSource(id: x.number, namespace: zoom))
    }

    /// The number and the question: the row's own button, which opens and closes the answer.
    private var rowButton: some View {
        Button { toggleAnswer(!quickOpen) } label: {
            if stacked {
                VStack(alignment: .leading, spacing: 4) {
                    RowNumber(number: x.number)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.trailing, actionsWidth + 4)
                    RowWording(text: x.q)
                }
            } else {
                HStack(alignment: .top, spacing: 12) {
                    RowNumber(number: x.number)
                        .frame(width: numberColumn, alignment: .leading)
                        .padding(.top, 2.5)
                    RowWording(text: x.q)
                }
            }
        }
        .buttonStyle(BareButtonStyle(ring: Rectangle()))
        .focused($rowFocused)
        .focusEffectDisabled()
        .accessibilityValue(Text(verbatim: quickOpen ? "Expanded" : "Collapsed"))
    }

    private var metaLine: some View {
        RowMeta(
            question: x, tier: tier, score: Progress.lastScore(drill), band: Progress.scoreBandOf(drill),
            hasNote: note != nil, waysOpen: waysOpen
        ) { waysOpen.toggle() }
    }

    @ViewBuilder private func wordings(inset: CGFloat) -> some View {
        if let variants = x.variants, !variants.isEmpty {
            Wordings(variants: variants, open: waysOpen)
                .frame(maxWidth: readingWidth, alignment: .leading)
                // A tap on the open wordings stays there and doesn't toggle the answer, as on the
                // web, where they sit above the row's stretched click area.
                .contentShape(Rectangle())
                .onTapGesture {}
                .padding(.leading, inset)
        }
    }

    // MARK: - Marks

    /// Crown, star, triangle: the student's original platform's order, then Open.
    private var actions: some View {
        HStack(spacing: 2) {
            ForEach(QuestionMeta.TAGS, id: \.id) { option in
                tagButton(option.id)
                if option.id == .mastered { starButton }
            }
            MarkButton(label: "Open question \(x.number)", tooltip: "Open question", toggle: nil) {
                openQuestion()
            } icon: { lit in
                RowMarks.open(lit: lit)
            }
        }
        // Icon-only controls stop growing here; VoiceOver and the Large Content Viewer name them.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { actionsWidth = $0 }
    }

    private func tagButton(_ id: QuestionMeta.Tag) -> some View {
        let on = tag == id
        let ui = TagUI.of(id)
        return MarkButton(label: ui.icon.accessibilityLabel(on: on), tooltip: ui.icon.tooltip(on: on), toggle: on) {
            toggleTag(id)
        } icon: { lit in
            RowMarks.tag(id, on: on, lit: lit)
        }
    }

    private var starButton: some View {
        MarkButton(label: StudyMark.star.accessibilityLabel(on: starred), tooltip: StudyMark.star.tooltip(on: starred), toggle: starred) {
            toggleStar()
        } icon: { lit in
            RowMarks.star(on: starred, lit: lit)
        }
    }

    /// The context menu: the swipe actions in their order (Star, Mastered, Weak), titled with their
    /// tooltips, then Open question.
    @ViewBuilder private var menu: some View {
        starAction
        tagAction(.mastered)
        tagAction(.weak)
        Divider()
        Button { openQuestion() } label: {
            Label("Open question", systemImage: "chevron.right")
        }
    }

    /// The swipe and context-menu twin of a tag button, with its tooltip as the title.
    private func tagAction(_ id: QuestionMeta.Tag) -> some View {
        let on = tag == id
        let ui = TagUI.of(id)
        let symbol = id == .mastered ? (on ? "crown" : "crown.fill") : "exclamationmark.triangle"
        return Button { toggleTag(id) } label: {
            Label(ui.icon.tooltip(on: on), systemImage: symbol)
        }
        .tint(Color(ui.mark))
    }

    private var starAction: some View {
        Button { toggleStar() } label: {
            Label(StudyMark.star.tooltip(on: starred), systemImage: starred ? "star.slash" : "star.fill")
        }
        .tint(Color.markStar)
    }

    // MARK: - The answer

    private var answer: some View {
        RowAnswer(answer: x.a, note: note)
            .frame(maxWidth: readingWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, stacked ? 0 : answerInset)
            .padding(.trailing, stacked ? 0 : 12)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: "Answer for \(x.number)"))
    }

    // MARK: - Actions

    private func toggleAnswer(_ open: Bool) {
        withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { onQuickToggle(open) }
    }

    private func toggleTag(_ id: QuestionMeta.Tag) {
        markChanges += 1
        withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) { progress.toggleTag(x.id, id) }
    }

    private func toggleStar() {
        markChanges += 1
        withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) { progress.toggleStar(x.id) }
    }

    private func openQuestion() {
        router.open(.question(number: x.number, list: list), state: ["fromList": true])
    }
}

// MARK: - Pieces

extension StudyMark {
    /// The mark as an SF Symbol, filled when on for the marks that fill (the triangle stays an
    /// outline, as `fills` says).
    func symbol(filled: Bool) -> String {
        let name = switch self {
        case .crown: "crown"
        case .star: "star"
        case .weak: "exclamationmark.triangle"
        }
        return filled && fills ? "\(name).fill" : name
    }
}

/// The row's type, in CSS px as points (the Mac too, against the web at Laptop L).
private enum RowType {
    /// `text-[12px] font-medium`: the number, "Ideal answer" and "Your note".
    static let label = Font.custom(TextStyle.Weight.medium.postScriptName, size: 12, relativeTo: .caption)
    /// `text-[15px] leading-[1.55] font-medium`: the question (Inter's own line is 1.21 em).
    static let question = Font.custom(TextStyle.Weight.medium.postScriptName, size: 15, relativeTo: .body)
    static let questionLineSpacing: CGFloat = 5
    /// `text-[15px] leading-relaxed`: the answer and the note.
    static let answer = Font.custom(TextStyle.Weight.regular.postScriptName, size: 15, relativeTo: .body)
    static let answerLineSpacing: CGFloat = 6
    /// `max-w-[60ch]` on the answer and the wordings, whose `ch` is the 16 px body's: Inter's "0"
    /// is 0.631 em, so 60 × 16 × 0.631.
    static let readingWidth: CGFloat = 606
}

/// Permanent number, the same under any filter.
private struct RowNumber: View {
    let number: String

    var body: some View {
        Text(verbatim: number)
            .font(RowType.label)
            .monospacedDigit()
            .foregroundStyle(.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct RowWording: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(RowType.question)
            .lineSpacing(RowType.questionLineSpacing)
            .foregroundStyle(.inkStrong)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Under the question: its meta line, its last drill score, "Your note", then the "N wordings" chip.
private struct RowMeta: View {
    let question: Question
    let tier: Relevance.Tier?
    let score: Int?
    let band: QuestionMeta.ScoreBand
    let hasNote: Bool
    let waysOpen: Bool
    let onWays: () -> Void

    var body: some View {
        MetaFlow(rowSpacing: 6) {
            QuestionMetaLine(question: question, tier: tier, hideWays: true)
            if let score {
                HStack(spacing: 6) {
                    ScoreDot(band: band)
                    Text(verbatim: "Last score \(score)/10")
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(score)))
                }
                .font(QuestionMetaLine.font)
                .foregroundStyle(.muted)
                .accessibilityElement(children: .combine)
            }
            if hasNote {
                HStack(spacing: 6) {
                    // lucide NotebookPen, `size-3.5` at a 1.75 stroke.
                    MetaSymbol("square.and.pencil", weight: .medium)
                    Text(verbatim: "Your note")
                }
                .font(QuestionMetaLine.font)
                .foregroundStyle(.muted)
                .accessibilityElement(children: .combine)
            }
            if let label = MetaIcons.wordingsLabel(question) {
                ToggleChip(icon: "bubble.left.and.bubble.right", label: label, open: waysOpen, onToggle: onWays)
            }
        }
    }
}

/// "Ideal answer" and the answer, then "Your note" and the note when there is one.
private struct RowAnswer: View {
    let answer: String
    let note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "Ideal answer")
                .font(RowType.label)
                .foregroundStyle(.muted)
                .padding(.bottom, 8)
            AnswerText(text: answer)
                .font(RowType.answer)
                .lineSpacing(RowType.answerLineSpacing)
                .foregroundStyle(.ink)
            if let note {
                Text(verbatim: "Your note")
                    .font(RowType.label)
                    .foregroundStyle(.muted)
                    .padding(.top, 20)
                    .padding(.bottom, 8)
                Text(verbatim: note)
                    .font(RowType.answer)
                    .lineSpacing(RowType.answerLineSpacing)
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
    }
}

/// The row's mark icons, drawn the same on the row and in its peek.
@MainActor private enum RowMarks {
    /// A tag in its mark color when on (the crown filled), else Ink, Ink Strong under the pointer.
    static func tag(_ id: QuestionMeta.Tag, on: Bool, lit: Bool) -> some View {
        let ui = TagUI.of(id)
        return MarkIcon(ui.icon, size: 26, filled: on && ui.filled)
            .foregroundStyle(on ? Color(ui.mark) : lit ? Color.inkStrong : .ink)
    }

    /// The star, filled in Star Fill with a Star outline when on (`.star-fill`).
    static func star(on: Bool, lit: Bool) -> some View {
        MarkIcon(.star, size: 26, filled: on, fillColor: Color.markStarFill)
            .foregroundStyle(on ? Color.markStar : lit ? Color.inkStrong : .ink)
    }

    /// lucide ChevronRight, `size-6` at a 1.75 stroke, Icon Muted (Ink Strong under the pointer).
    static func open(lit: Bool) -> some View {
        MetaSymbol("chevron.right", size: 24, weight: .medium)
            .foregroundStyle(lit ? Color.inkStrong : .iconMuted)
    }
}

/// The context menu's preview (iOS): the row as the web's quick open shows it on a phone, its top
/// part tinted (the number with the marks as they stand, the question, the meta line and the
/// closed wordings chip) over the Ideal answer and the note. Built from values, so it needs nothing
/// from the environment the preview may not carry.
private struct QuickOpenPeek: View {
    let question: Question
    let tier: Relevance.Tier?
    let starred: Bool
    let tag: QuestionMeta.Tag?
    let score: Int?
    let band: QuestionMeta.ScoreBand
    let note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 2) {
                    RowNumber(number: question.number)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.trailing, 2)
                    // Only the icons stop growing at xxxLarge, as on the row; the number scales on.
                    HStack(spacing: 2) {
                        mark(RowMarks.tag(.mastered, on: tag == .mastered, lit: false).markGrow(pressed: tag == .mastered))
                        mark(RowMarks.star(on: starred, lit: false).markGrow(pressed: starred))
                        mark(RowMarks.tag(.weak, on: tag == .weak, lit: false).markGrow(pressed: tag == .weak))
                        mark(RowMarks.open(lit: false))
                    }
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
                RowWording(text: question.q).padding(.top, 4)
                RowMeta(question: question, tier: tier, score: score, band: band, hasNote: note != nil, waysOpen: false) {}
                    .padding(.top, 4)
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .padding(.bottom, 14)
            .background(Color.tab)
            RowAnswer(answer: question.a, note: note)
                .padding(.horizontal, 12)
                .padding(.top, 12)
                .padding(.bottom, 24)
        }
        .frame(idealWidth: 375, maxWidth: 375, alignment: .leading)
        .background(Color.page)
    }

    private func mark(_ icon: some View) -> some View {
        icon.frame(minWidth: 44, minHeight: 44)
    }
}

/// One of the row's 44 pt round buttons: a mark (a toggle, with its pressed state) or Open. Under
/// the pointer its icon grows (the web's `.question-row-actions button:hover > .mark-icon`) and an
/// unpressed one darkens; a pressed mark grows a little more (`markGrow`). No system hover platter:
/// index.css gives the row's icons no hover circle.
private struct MarkButton<Icon: View>: View {
    let label: String
    let tooltip: String
    /// The pressed state of a mark; nil for Open, which isn't a toggle.
    let toggle: Bool?
    let action: () -> Void
    @ViewBuilder let icon: (_ lit: Bool) -> Icon

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            icon(hovering)
                .markGrow(pressed: toggle == true, lit: hovering)
                .motion(Motion.feedback, value: hovering)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Circle())
        }
        .buttonStyle(BareButtonStyle(ring: Circle()))
        .focusEffectDisabled()
        #if os(iOS)
        .hoverEffectDisabled()
        #endif
        .onHover { hovering = $0 }
        .help(tooltip)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityAddTraits(toggle == nil ? [] : toggle == true ? [.isToggle, .isSelected] : .isToggle)
        #if os(iOS)
        .accessibilityShowsLargeContentViewer { Text(verbatim: label) }
        #endif
    }
}

/// A button that draws only its label, so each control in a `List` row takes its own taps, with
/// DESIGN.md's focus ring (2 pt Progress Green, 3 pt outside, never animated) in `ring`'s shape.
private struct BareButtonStyle<Ring: InsettableShape>: ButtonStyle {
    let ring: Ring

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(FocusRing(ring: ring))
    }
}

private struct FocusRing<Ring: InsettableShape>: ViewModifier {
    let ring: Ring
    @Environment(\.isFocused) private var isFocused

    func body(content: Content) -> some View {
        content.overlay {
            if isFocused { ring.strokeBorder(Color.focus, lineWidth: 2).padding(-5) }
        }
    }
}

/// The zoom source of the question's page (plan §2), iOS only, when the destination set one.
private struct ZoomSource: ViewModifier {
    let id: String
    let namespace: Namespace.ID?

    func body(content: Content) -> some View {
        #if os(iOS)
        if let namespace {
            content.matchedTransitionSource(id: id, in: namespace)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

#Preview {
    @Previewable @State var open: String? = nil
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    let role = catalog.roles[0]
    List {
        ForEach(Array(catalog.all.prefix(12))) { x in
            QuestionRow(
                question: x,
                list: QuestionView(),
                tier: Relevance.tierOf(role, "comprehensive", x, in: catalog),
                quickOpen: open == x.id
            ) { open = $0 ? x.id : nil }
        }
    }
    .listStyle(.plain)
    .scrollContentBackground(.hidden)
    .background(Color.page)
    .environment(\.content, catalog)
    .environment(ProgressStore(fileURL: nil))
    .environment(Router())
}
