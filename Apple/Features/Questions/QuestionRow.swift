import SwiftUI

// One question in a list (src/components/questions/QuestionRow.tsx): All questions, My
// questions and a set's questions. Tapping the row shows its Ideal answer (and the student's note)
// inline, the top part tinted while open; only one row per list is open, which the list owns
// (`quickOpen` / `onQuickToggle`, the web's `quickId`). Its "N wordings" chip drops down the other
// wordings under the meta line, as the web's does (owner, 2026-10-23: the chip named by its count,
// in the meta line's colors; the tags explained and the last result were "not necessary"). The
// crown and triangle tag it Mastered or Weak (the student's call; its score,
// shown read-only, comes only from drills), the star saves it and the chevron opens its page.
// Escape inside the row closes the answer and puts focus back on the row.
//
// iPhone (the web at 375 px, its `max-width: 700px` rules, in the design prototype's one row
// format): the number and its last score share a 44 pt first line with Mastered, Star, Weak and
// Open at the right; the question runs full width under it, then the meta line with the wordings
// chip at its end, then the wordings; the answer opens full width under the
// row. Nothing else moved behind a tap: the row already leads with the question and its marks. Tooltips are pointer-only, as on the web's touch layout.
// At accessibility text sizes (any device) the row takes this same stacked layout, so the question
// never shares its width with the number column and four 44 pt buttons; the mark icons stop
// growing at xxxLarge (VoiceOver names them, and iOS's Large Content Viewer shows them on a long
// press).
// iPad and Mac (the web at Laptop L): the desktop row: a 62 pt number column, the question beside
// it, the meta line and wordings under the question, the marks at the right on the question's
// first line, the answer indented under the question.
//
// Built from SwiftUI's own controls: the row is a plain List row, the number and question its
// `.plain` button, the marks the web's own glyphs (crown, star, triangle, filled in their colours
// when on, the star's gold fill under its outline as the web's) in borderless buttons, with the
// system's focus effect and pointer hover.
//
// Native touches:
// - Swipe actions (iOS): Star on the leading edge, Mastered and Weak on the trailing one, titled
//   with the buttons' own tooltips. A context menu offers Star, Mastered and Weak, the swipe
//   actions in their order (HIG: match top menu actions to swipe actions), then Open question
//   after a divider. On iOS its preview is the row as the web's quick open shows it (the tinted
//   question with its marks and meta line over the Ideal answer and note), up to the phone's
//   375 pt. VoiceOver gets the same three as actions on the row (and Open question on the stacked
//   row, whose Open button is in its open answer). Every one of these stays a visible button.
// - One `.sensoryFeedback(.selection)` per mark the student changes, from the button, the swipe or
//   the menu alike (a tap counter, so a change made elsewhere, or a second trigger, never buzzes).
// - A mark's symbol fills in with `.symbolEffect(.replace)`, and a pressed mark is a little larger
//   (the web's `.mark-icon`, 1 to 1.18). The last result is its band, never a number.
// - Motion through Shared/Design/Motion.swift: the answer opens its room at once and drops into it
//   (`dropReveal`); the wordings grow open and shut, the rows below sliding with them
//   (`disclosure`; owner, 2026-10-23: no "kickback"); a mark changes with the snappy control spring;
//   with Reduce Motion all of them only fade.
// - The row is the `navigationTransition(.zoom)` source of its page on iPad (`\.questionZoom`); the
//   iPhone pushes the page plainly (`plainBack`).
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
    /// "Not asked for Private Equity", set when the question is never asked for the role and shown
    /// only on request.
    let notAsked: String?
    let quickOpen: Bool
    let onQuickToggle: (Bool) -> Void

    init(
        question: Question, list: QuestionView, tier: Relevance.Tier?, notAsked: String? = nil, quickOpen: Bool,
        onQuickToggle: @escaping (Bool) -> Void
    ) {
        self.question = question
        self.list = list
        self.tier = tier
        self.notAsked = notAsked
        self.quickOpen = quickOpen
        self.onQuickToggle = onQuickToggle
    }

    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router
    @Environment(\.questionZoom) private var zoom
    @Environment(\.isRegularWidth) private var regularWidth
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var detailsOpen = false
    /// Details is on screen: from its opening until it has finished closing.
    @State private var detailsShown = false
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
    /// The row's own side padding on iPhone (the page gutter, 20 pt), inside its tint and rules so
    /// they run edge to edge; the iPad's column brings its own gutter.
    private var sidePadding: CGFloat { regularWidth ? 0 : Space.gutter }
    private var starred: Bool { progress.state.starred[x.id] == true }
    private var tag: QuestionMeta.Tag? { progress.state.tags[x.id] }
    private var note: String? { progress.noteOf(x.id).flatMap { $0.isEmpty ? nil : $0 } }
    private var drill: Progress.DrillRecord? { progress.drillHistory(x.id) }

    var body: some View {
        let content = VStack(spacing: 0) {
            main
            if quickOpen {
                answer.dropReveal()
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
        // No swipe actions: a sideways swipe changes tabs (owner, 2026-11-08); the marks are the
        // row's buttons and its long-press menu.
        content
            .contextMenu { menu } preview: {
                QuickOpenPeek(
                    question: x, tier: tier, starred: starred, tag: tag,
                    score: lastScore, band: Progress.scoreBandOf(drill), note: note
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
                // Redesign (Figma 10): one ID line, the number with its last result and its
                // frequency and difficulty glyphs, the three marks at its trailing edge; the
                // question under it in full. The wordings live on the question's page.
                ZStack(alignment: .topTrailing) {
                    rowButton
                    actions
                }
                .padding(.horizontal, sidePadding)
                .padding(.bottom, Space.base)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center, spacing: 4) {
                        HStack(alignment: .top, spacing: 4) {
                            VStack(alignment: .leading, spacing: 0) {
                                rowButton
                                metaLine.padding(.top, 4).padding(.leading, metaInset)
                            }
                            .padding(.top, 20)
                            .padding(.trailing, 8)
                            actions.padding(.top, 10)
                        }
                        openButton
                    }
                    details(inset: metaInset)
                }
                .padding(.bottom, 20)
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
                VStack(alignment: .leading, spacing: 0) {
                    // The number, its last result, frequency and difficulty, the note's glyph; the
                    // marks' room kept at the right, so a long line wraps under them.
                    Flow(spacing: Space.tight, rowSpacing: 2) {
                        RowNumber(number: x.number)
                        if let score = lastScore {
                            RowScore(score: score, band: Progress.scoreBandOf(drill))
                        }
                        QuestionMetaLine(question: x, tier: tier, notAsked: notAsked, hideWays: true)
                        if note != nil { NoteGlyph() }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.trailing, actionsWidth + 4)
                    RowWording(text: x.q)
                }
            } else {
                HStack(alignment: .top, spacing: 12) {
                    RowNumber(number: x.number)
                        .frame(width: numberColumn, alignment: .leading)
                        .padding(.top, 2.5)
                    RowWording(text: x.q, compact: false)
                }
            }
        }
        #if os(macOS)
        // Borderless keeps the Mac's focus ring. The phone keeps the plain button: under
        // `.borderless` the Mac measured the chip 2.8 pt off once the wordings opened (P-67, the
        // frame-stability test); why the system style moves it isn't known.
        .buttonStyle(.borderless)
        #else
        .buttonStyle(.plain)
        #endif
        .focused($rowFocused)
        .accessibilityValue(Text(verbatim: quickOpen ? "Expanded" : "Collapsed"))
        // The swipe actions and the context menu's marks, for VoiceOver. The stacked row has no
        // Open button (only its open answer does), so VoiceOver opens the page from the row too.
        .accessibilityActions {
            starAction
            tagAction(.mastered)
            tagAction(.weak)
            if stacked {
                Button("Open question \(x.number)") { openQuestion() }
            }
        }
    }

    /// The last drill score; none on the student's own questions, whose line is "Yours" and the
    /// difficulty.
    private var lastScore: Int? { Progress.isOwn(x) ? nil : Progress.lastScore(drill) }

    private var metaLine: some View {
        RowMeta(
            question: x, tier: tier, notAsked: notAsked, score: stacked ? nil : lastScore, band: Progress.scoreBandOf(drill),
            hasNote: note != nil, detailsOpen: detailsOpen
        ) {
            Motion.instantly {
                if !detailsOpen { detailsShown = true }
                detailsOpen.toggle()
            }
        }
    }


    /// The wordings drop-down, growing open under the chip and shut again.
    @ViewBuilder private func details(inset: CGFloat) -> some View {
        if detailsShown {
            Wordings(variants: x.variants ?? [], open: true)
                .frame(maxWidth: readingWidth, alignment: .leading)
                // A tap on the open details stays there and doesn't toggle the answer, as the web's
                // wordings sit above the row's stretched click area.
                .contentShape(Rectangle())
                .onTapGesture {}
                .padding(.leading, inset)
                .disclosure(open: detailsOpen) { detailsShown = false }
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
        }
        .font(stacked ? RowType.markPhone : RowType.mark)
        .fontWeight(RowType.markWeight)
        // Icon-only controls stop growing here; VoiceOver and the Large Content Viewer name them.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { actionsWidth = $0 }
    }

    /// Open, the row's way to its page: at the row's right, centred on the question.
    private var openButton: some View {
        MarkButton(label: "Open question \(x.number)", tooltip: "Open question", toggle: nil) {
            openQuestion()
        } icon: {
            RowMarks.open
        }
        .font(RowType.mark)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func tagButton(_ id: QuestionMeta.Tag) -> some View {
        let on = tag == id
        let ui = TagUI.of(id)
        return MarkButton(label: ui.icon.accessibilityLabel(on: on), tooltip: ui.icon.tooltip(on: on), toggle: on) {
            toggleTag(id, tick: false)
        } icon: {
            RowMarks.tag(id, on: on)
        }
    }

    private var starButton: some View {
        MarkButton(label: StudyMark.star.accessibilityLabel(on: starred), tooltip: StudyMark.star.tooltip(on: starred), toggle: starred) {
            toggleStar(tick: false)
        } icon: {
            RowMarks.star(on: starred)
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
            Label("Open question", icon: "lucide.chevron-right")
        }
    }

    /// The swipe and context-menu twin of a tag button, with its tooltip as the title and the
    /// symbol of what it does: filled to mark, the outline to unmark (as Star).
    private func tagAction(_ id: QuestionMeta.Tag) -> some View {
        let on = tag == id
        let ui = TagUI.of(id)
        let symbol = on || !ui.icon.fills ? ui.icon.symbol : ui.icon.symbol + ".fill"
        return Button { toggleTag(id) } label: {
            Label(ui.icon.tooltip(on: on), icon: symbol)
        }
        .tint(Color(ui.mark))
    }

    private var starAction: some View {
        Button { toggleStar() } label: {
            Label(StudyMark.star.tooltip(on: starred), icon: starred ? "web.star" : "web.star.fill")
        }
        .tint(Color.markStar)
    }

    // MARK: - The answer

    private var answer: some View {
        VStack(alignment: .leading, spacing: 0) {
            RowAnswer(answer: x.a, note: note, compact: stacked)
                .frame(maxWidth: readingWidth, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if stacked {
                // The chevron that opened the page is gone from the row; the open answer offers it.
                Button("Open question") { openQuestion() }
                    .pillButton(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, Space.tight)
            }
        }
        .padding(.horizontal, stacked ? sidePadding : 0)
        .padding(.leading, stacked ? 0 : answerInset)
        .padding(.trailing, stacked ? 0 : 12)
        .padding(.top, 12)
        .padding(.bottom, stacked ? Space.base : 24)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Answer for \(x.number)"))
    }

    // MARK: - Actions

    /// The row's room opens and closes at once (`dropReveal` says why); what opens drops into it.
    private func toggleAnswer(_ open: Bool) {
        Motion.instantly { onQuickToggle(open) }
    }

    /// `tick`: the row's own haptic, for the menu and VoiceOver; a mark button ticks itself.
    private func toggleTag(_ id: QuestionMeta.Tag, tick: Bool = true) {
        if tick { markChanges += 1 }
        withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) { progress.toggleTag(x.id, id) }
    }

    private func toggleStar(tick: Bool = true) {
        if tick { markChanges += 1 }
        withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) { progress.toggleStar(x.id) }
    }

    private func openQuestion() {
        router.open(.question(number: x.number, list: list), state: ["fromList": true])
    }
}

// MARK: - Pieces

extension StudyMark {
    /// The web's drawing of the mark, sized and coloured as a symbol: its outline over its fill
    /// twin, a light tint of the same colour, so an on crown reads two-tone like the gold star
    /// (owner, 2026-11-08: polish the marks). The triangle stays an outline, as `fills` says.
    func image(filled: Bool) -> some View {
        Image(icon: symbol)
            .background {
                if filled && fills { Image(icon: symbol + ".fill").opacity(0.3) }
            }
    }
}

/// The row's type, in CSS px as points (the Mac too, against the web at Laptop L).
private enum RowType {
    /// `text-[13px] font-medium`: the number.
    static let label = Font.custom(TextStyle.Weight.medium.postScriptName, size: 13, relativeTo: .footnote)
    /// `text-[15px] leading-[1.55] font-medium`: the question (Inter's own line is 1.21 em).
    static let question = Font.custom(TextStyle.Weight.medium.postScriptName, size: 15, relativeTo: .body)
    static let questionLineSpacing: CGFloat = 5
    /// The marks at 28 pt, scaling with Title 2 (owner, 2026-10-22: bigger than the web's 26 px).
    static let mark = Font.custom(TextStyle.Weight.regular.postScriptName, size: 28, relativeTo: .title2)
    /// The redesign's 22 pt marks on iPhone (Figma 10), each in a 44 pt target.
    static let markPhone = Font.custom(TextStyle.Weight.regular.postScriptName, size: 24, relativeTo: .title3)
    /// The marks' stroke: medium, a step above lucide's regular so the outlines hold up beside the
    /// question's text (owner, 2026-11-07: "a little stronger"). Off they are Icon Muted outlines,
    /// so an unmarked list reads as its questions and a marked row stands out (2026-11-11; they
    /// were semibold Ink, which outweighed the text).
    static let markWeight = Font.Weight.medium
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
        // Proportional figures: Inter's tabular set widens the hyphen ("ACC - 1").
        Text(verbatim: number)
            .font(RowType.label)
            .foregroundStyle(.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct RowWording: View {
    let text: String
    /// The redesign's Body 17 on iPhone; the desktop row keeps its 15 pt.
    var compact = true

    var body: some View {
        Text(verbatim: text)
            .font(compact ? TextStyle.body.font : RowType.question)
            .lineSpacing(compact ? 3 : RowType.questionLineSpacing)
            .foregroundStyle(.inkStrong)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Under the question: its meta icons, the "N wordings" chip as plain text, then the last drill's
/// band ring and the note's icon, their words in tooltips and for VoiceOver (QuestionRow.tsx's
/// order, 810f0655).
private struct RowMeta: View {
    let question: Question
    let tier: Relevance.Tier?
    let notAsked: String?
    let score: Int?
    let band: QuestionMeta.ScoreBand
    let hasNote: Bool
    let detailsOpen: Bool
    let onDetails: () -> Void

    var body: some View {
        Flow(spacing: 12, rowSpacing: 6) {
            QuestionMetaLine(question: question, tier: tier, notAsked: notAsked, hideWays: true)
            if let wordings = MetaIcons.wordingsLabel(question) {
                ToggleChip(icon: "lucide.messages-square", label: wordings, open: detailsOpen, onToggle: onDetails)
            }
            if let score { RowScore(score: score, band: band) }
            if hasNote {
                // lucide NotebookPen, 16 px at a 1.75 stroke.
                MetaSymbol("lucide.notebook-pen", size: 16, weight: .semibold)
                    .foregroundStyle(.iconMuted)
                    .frame(minHeight: 28)
                    .help("Your note")
                    .accessibilityElement()
                    .accessibilityLabel("Your note")
            }
        }
    }
}

/// The note's pen glyph on a row's ID line; VoiceOver hears "Your note".
private struct NoteGlyph: View {
    var body: some View {
        // lucide NotebookPen, 16 px at a 1.75 stroke.
        MetaSymbol("lucide.notebook-pen", size: 16, weight: .semibold)
            .foregroundStyle(.iconMuted)
            .frame(minHeight: 28)
            .help("Your note")
            .accessibilityElement()
            .accessibilityLabel("Your note")
    }
}

/// The last drill's band as its ring alone; the band's name ("Almost There") is its tooltip and
/// VoiceOver label.
private struct RowScore: View {
    let score: Int
    let band: QuestionMeta.ScoreBand

    var body: some View {
        let label = QuestionMeta.bandLabel(Double(score))
        ScoreDot(band: band)
            .frame(minHeight: 28)
            .help(label)
            .accessibilityElement()
            .accessibilityLabel(label)
    }
}

/// The answer, then the student's note beside its NotebookPen icon when there is one (no labels:
/// QuestionRow.tsx:214-228; VoiceOver hears "Your note").
private struct RowAnswer: View {
    let answer: String
    let note: String?
    /// iPhone: the redesign's Body 17.
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AnswerText(text: answer)
                .font(compact ? TextStyle.body.font : RowType.answer)
                .lineSpacing(compact ? 4 : RowType.answerLineSpacing)
                .foregroundStyle(.ink)
            if let note {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    MetaSymbol("lucide.notebook-pen", size: 16, weight: .semibold)
                        .foregroundStyle(.iconMuted)
                    Text(verbatim: note)
                        .font(compact ? TextStyle.body.font : RowType.answer)
                        .lineSpacing(compact ? 4 : RowType.answerLineSpacing)
                        .foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .padding(.top, 20)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text(verbatim: "Your note: \(note)"))
            }
        }
    }
}

/// The row's mark symbols, drawn the same on the row and in its peek, as the filter row and the
/// card draw them: a tag in its mark colour when on (the crown filled), else Icon Muted; the star
/// gold when on (`StarMark`), else Icon Muted; the chevron in Icon Muted.
@MainActor private enum RowMarks {
    static func tag(_ id: QuestionMeta.Tag, on: Bool) -> some View {
        let ui = TagUI.of(id)
        return ui.icon.image(filled: on && ui.filled)
            .foregroundStyle(on ? Color(ui.mark) : .iconMuted)
    }

    static func star(on: Bool) -> some View {
        StarMark(on: on, offStyle: AnyShapeStyle(Color.iconMuted))
    }

    /// lucide ChevronRight at a 1.75 stroke (regular), 22 pt beside the 28 pt marks.
    static var open: some View {
        // Icon Muted, as the web's `text-icon-muted`.
        MetaSymbol("lucide.chevron-right", size: 22, weight: .semibold)
            .foregroundStyle(.iconMuted)
    }
}

/// The web's `.star-fill` star (index.css:1435-1443), on the rows, the bank's and Contents' Starred
/// toggles and the question page's Filters: on, a Mark Star outline over a Mark Star Fill fill; off,
/// the outline alone in the surrounding colour. The web's outline over its fill twin, as one glyph
/// has no two colours.
struct StarMark: View {
    let on: Bool
    /// The outline's colour when off: the surrounding colour, or another (the bank's Icon Muted).
    var offStyle = AnyShapeStyle(HierarchicalShapeStyle.primary)

    var body: some View {
        Image(icon: StudyMark.star.symbol)
            .foregroundStyle(on ? AnyShapeStyle(Color.markStar) : offStyle)
            .background {
                if on {
                    Image(icon: StudyMark.star.symbol + ".fill")
                        .foregroundStyle(Color.markStarFill)
                        .accessibilityHidden(true)
                }
            }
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
                        mark(RowMarks.tag(.mastered, on: tag == .mastered).markGrow(pressed: tag == .mastered))
                        mark(RowMarks.star(on: starred).markGrow(pressed: starred))
                        mark(RowMarks.tag(.weak, on: tag == .weak).markGrow(pressed: tag == .weak))
                        mark(RowMarks.open)
                    }
                    .font(RowType.mark)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
                RowWording(text: question.q).padding(.top, 4)
                RowMeta(question: question, tier: tier, notAsked: nil, score: score, band: band, hasNote: note != nil, detailsOpen: false) {}
                    .padding(.top, 4)
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .padding(.bottom, 14)
            .background(Color.tab)
            RowAnswer(answer: question.a, note: note, compact: true)
                .padding(.horizontal, 12)
                .padding(.top, 12)
                .padding(.bottom, 24)
        }
        // Up to the phone's 375 pt, narrower on a zoomed 320 pt screen.
        .frame(maxWidth: 375, alignment: .leading)
        .background(Color.page)
    }

    private func mark(_ icon: some View) -> some View {
        icon.frame(minWidth: 44, minHeight: 44)
    }
}

/// One of the row's 44 pt buttons, and the question card's: a mark (a toggle, with its pressed
/// state), Open or Ask Coach. A pressed mark is a little larger (`markGrow`, none with Reduce
/// Motion) and its symbol fills in with the system's replace effect; each press of a mark ticks
/// once (a selection haptic), on the rows and the card alike.
struct MarkButton<Icon: View>: View {
    let label: String
    let tooltip: String
    /// The pressed state of a mark; nil for Open, which isn't a toggle.
    let toggle: Bool?
    let action: () -> Void
    @ViewBuilder let icon: () -> Icon

    /// The student's presses of a mark, so a change made elsewhere (a pull, a menu) never ticks here.
    @State private var presses = 0

    var body: some View {
        Button {
            if toggle != nil { presses += 1 }
            action()
        } label: {
            icon()
                .contentTransition(.symbolEffect(.replace))
                .markGrow(pressed: toggle == true)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.borderless)
        .sensoryFeedback(.selection, trigger: presses)
        .help(tooltip)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityAddTraits(toggle == nil ? [] : toggle == true ? [.isToggle, .isSelected] : .isToggle)
        #if os(iOS)
        .accessibilityShowsLargeContentViewer { Text(verbatim: label) }
        #endif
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
                tier: Relevance.tierOf(role, x, in: catalog),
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
