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
// and its marks. Added, as the platform's own interaction (not replacing the visible marks): Star
// on the leading swipe, Mastered and Weak on the trailing one, the same three marks in a context
// menu whose preview peeks at the answer. Tooltips are pointer-only, as on the web's touch layout.
// At accessibility text sizes (any device) the row takes this same stacked layout, so the question
// never shares its width with the number column and four 44 pt buttons; the mark icons stop
// growing at xxxLarge (VoiceOver names them, and iOS's Large Content Viewer shows them on a long
// press).
// iPad and Mac (the web at Laptop L): the desktop row: a 62 pt number column, the question beside
// it, the meta line and wordings under the question, the marks at the right on the question's
// first line, the answer indented under the question.
//
// In a `List` the row draws its own insets, page-colored background and full-width `.cardBorder`
// divider (the web's `divide-y`); the list gives the page gutter (BankColumn's padding) and the
// border above and below (`border-y`). When `\.questionZoom` is set, the row is the zoom source of
// its question's page on iOS.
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
    @FocusState private var rowFocused: Bool

    /// The web's `w-[62px]` number column; the meta indent (`ml-[74px]`) adds the 12 pt gap to the
    /// question, the answer's (`ml-[87px]`) also the row's 12 pt padding and 1 pt, so all three stay
    /// lined up with the question as the number grows.
    @ScaledMetric(relativeTo: .caption) private var numberColumn: CGFloat = 62
    private var metaInset: CGFloat { numberColumn + 12 }
    private var answerInset: CGFloat { numberColumn + 25 }
    /// `max-w-[60ch]` at 15 px Inter.
    @ScaledMetric(relativeTo: .body) private var readingWidth: CGFloat = 504

    private var x: Question { question }
    private var stacked: Bool { !regularWidth || dynamicTypeSize.isAccessibilitySize }
    private var starred: Bool { progress.state.starred[x.id] == true }
    private var tag: QuestionMeta.Tag? { progress.state.tags[x.id] }
    private var note: String? { progress.noteOf(x.id).flatMap { $0.isEmpty ? nil : $0 } }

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
        .sensoryFeedback(.selection, trigger: starred)
        .sensoryFeedback(.selection, trigger: tag)
        .sensoryFeedback(.selection, trigger: quickOpen)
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
            .contextMenu {
                tagAction(.mastered)
                starAction
                tagAction(.weak)
            } preview: {
                AnswerPeek(question: x, note: note)
            }
        #else
        content.contextMenu {
            tagAction(.mastered)
            starAction
            tagAction(.weak)
        }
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
                    number
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.trailing, actionsWidth + 4)
                    wording
                }
            } else {
                HStack(alignment: .top, spacing: 12) {
                    number
                        .frame(width: numberColumn, alignment: .leading)
                        .padding(.top, 2.5)
                    wording
                }
            }
        }
        .buttonStyle(BareButtonStyle(ring: Rectangle()))
        .focused($rowFocused)
        .focusEffectDisabled()
        .accessibilityValue(Text(verbatim: quickOpen ? "Expanded" : "Collapsed"))
    }

    /// Permanent number, the same under any filter.
    private var number: some View {
        Text(verbatim: x.number)
            .textStyle(.caption)
            .monospacedDigit()
            .foregroundStyle(.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var wording: some View {
        Text(verbatim: x.q)
            .font(.custom(TextStyle.Weight.medium.postScriptName, size: 15, relativeTo: .body))
            .lineSpacing(5)
            .foregroundStyle(.inkStrong)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var metaLine: some View {
        MetaFlow(rowSpacing: 6) {
            QuestionMetaLine(question: x, tier: tier, hideWays: true)
            if let score = Progress.lastScore(progress.drillHistory(x.id)) {
                HStack(spacing: 6) {
                    ScoreDot(band: Progress.scoreBandOf(progress.drillHistory(x.id)))
                    Text(verbatim: "Last score \(score)/10").monospacedDigit()
                }
                .font(Self.metaFont)
                .foregroundStyle(.muted)
                .accessibilityElement(children: .combine)
            }
            if note != nil {
                HStack(spacing: 6) {
                    MetaSymbol("square.and.pencil").foregroundStyle(.muted)
                    Text(verbatim: "Your note")
                }
                .font(Self.metaFont)
                .foregroundStyle(.muted)
                .accessibilityElement(children: .combine)
            }
            if let label = MetaIcons.wordingsLabel(x) {
                ToggleChip(icon: "bubble.left.and.bubble.right", label: label, open: waysOpen) { waysOpen.toggle() }
            }
        }
    }

    /// The web's `text-[13px] text-muted` (regular weight) for the score and "Your note".
    private static let metaFont = Font.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote)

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
                router.open(.question(number: x.number, list: list), state: ["fromList": true])
            } icon: { lit in
                MetaSymbol("chevron.right", size: 24, weight: .medium)
                    .foregroundStyle(lit ? Color.inkStrong : .iconMuted)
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
            MarkIcon(ui.icon, size: 26, filled: on && ui.filled)
                .foregroundStyle(on ? Color(ui.mark) : lit ? Color.inkStrong : .ink)
        }
    }

    private var starButton: some View {
        MarkButton(label: StudyMark.star.accessibilityLabel(on: starred), tooltip: StudyMark.star.tooltip(on: starred), toggle: starred) {
            toggleStar()
        } icon: { lit in
            MarkIcon(.star, size: 26, filled: starred, fillColor: Color.markStarFill)
                .foregroundStyle(starred ? Color.markStar : lit ? Color.inkStrong : .ink)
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
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "Ideal answer")
                .textStyle(.caption)
                .foregroundStyle(.muted)
                .padding(.bottom, 8)
            AnswerText(text: x.a)
                .font(AnswerPeek.answerFont)
                .lineSpacing(6)
                .foregroundStyle(.ink)
            if let note {
                Text(verbatim: "Your note")
                    .textStyle(.caption)
                    .foregroundStyle(.muted)
                    .padding(.top, 20)
                    .padding(.bottom, 8)
                Text(verbatim: note)
                    .font(AnswerPeek.answerFont)
                    .lineSpacing(6)
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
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
        withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) { progress.toggleTag(x.id, id) }
    }

    private func toggleStar() {
        withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) { progress.toggleStar(x.id) }
    }
}

// MARK: - Pieces

/// The context menu's peek: the question and its Ideal answer (and the note), as the row reveals it.
private struct AnswerPeek: View {
    let question: Question
    let note: String?

    static let answerFont = Font.custom(TextStyle.Weight.regular.postScriptName, size: 15, relativeTo: .body)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: question.number)
                .textStyle(.caption)
                .monospacedDigit()
                .foregroundStyle(.muted)
            Text(verbatim: question.q)
                .font(.custom(TextStyle.Weight.medium.postScriptName, size: 15, relativeTo: .body))
                .lineSpacing(5)
                .foregroundStyle(.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            Text(verbatim: "Ideal answer")
                .textStyle(.caption)
                .foregroundStyle(.muted)
                .padding(.top, 16)
                .padding(.bottom, 8)
            AnswerText(text: question.a)
                .font(Self.answerFont)
                .lineSpacing(6)
                .foregroundStyle(.ink)
            if let note {
                Text(verbatim: "Your note")
                    .textStyle(.caption)
                    .foregroundStyle(.muted)
                    .padding(.top, 20)
                    .padding(.bottom, 8)
                Text(verbatim: note)
                    .font(Self.answerFont)
                    .lineSpacing(6)
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(width: 360, alignment: .leading)
        .background(Color.page)
    }
}

/// One of the row's 44 pt round buttons: a mark (a toggle, with its pressed state) or Open. Under
/// the pointer its icon grows (the web's `.question-row-actions button:hover > .mark-icon`) and an
/// unpressed one darkens; a pressed mark grows a little more (`markGrow`).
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
