import SwiftUI

/// The Paper LBO, Questions' last tab (src/components/questions/PaperLbo.tsx): a fictional buyout
/// to work in your head. The title with New case and an optional timer, the difficulty, the case as
/// a tinted brief, the two estimates as figure-sized fields, then the solution (returns first, the
/// grade, the workings, a sensitivity grid). The case is saved on this device as it changes, and
/// follows saves from other windows.
///
/// It scrolls itself, so the Question Bank shows it as the tab's whole content, not inside another
/// vertical scroll view.
///
/// iPhone (clemente, 2026-10-16: "show everything without scrolling, … make it a pop up"; the
/// design prototype's Paper LBO): the page itself, no card. One row holds Difficulty (the shared
/// pop-up menu, each level with its blurb), New case and the timer; then the brief, the two
/// estimates side by side, Check answer and Show solution, and Assumptions & scoring, a row that
/// opens a sheet. The solution's Show calculations and returns sensitivity open as sheets too, and
/// its steps are tighter. The keyboard carries Check answer above it, and the scroll view keeps
/// the focused field in sight. At accessibility sizes it is the web's phone card in one scrolling
/// column: the buttons and fields stack, Difficulty is a menu picker, and the disclosures open in
/// place, so no label truncates.
/// iPad and Mac (Laptop L): the web's 960 pt card, the estimates and the solution figures side by side.
///
/// Custom, because SwiftUI has none: the sensitivity worksheet is a `Grid` of buttons (a `Table`
/// collapses to its first column in compact widths and can't hold row headers or picked cells).
///
/// Native touches:
/// - Difficulty is a segmented `Picker` in Bankers' Green (iPhone: the shared `systemSelect` menu).
///   With estimates typed, picking a level asks first; Keep working puts the picker back on the
///   case's level.
/// - "Replace your estimates with a new … case?" (New case or another level with estimates typed)
///   is a system alert with the web's copy and its two buttons, both always shown (iOS 26 turns a
///   confirmation dialog into a popover without its cancel button): Replace, destructive, and Keep
///   working, the cancel and the default action, so Return and Escape keep the estimates as the
///   web's focused Keep working does. Closing it any way but Replace gives focus back to the
///   control that asked.
/// - The estimates are system text fields with the web's border and the system's focus.
/// - "Assumptions & scoring", "Show calculations" and "See returns sensitivity" are `DisclosureGroup`s
///   (the web's `<details>`), sheets with medium and large detents on iPhone; the grid's cells are
///   borderless buttons.
struct PaperLboView: View {
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var draft: PaperLbo.LboDraft
    /// The saved case as UserDefaults holds it, watched so another window's save replaces this one's.
    @AppStorage private var saved: String?
    @State private var saveFailed = false
    @State private var errors = LboEstimateErrors()
    /// The question asking to replace the typed estimates with a new case.
    @State private var replacing = LboReplaceQuestion()
    /// The level the Difficulty picker shows while it asks; nil shows the case's own.
    @State private var levelChoice: PaperLbo.LboLevel?
    @State private var timer = PaperLboTimer()
    @State private var assumptionsOpen = false
    @State private var width: CGFloat = 0
    @FocusState private var focus: LboFocus?
    @AccessibilityFocusState private var spoken: LboSpoken?

    /// Where the case is saved: the standard defaults, or a throwaway suite in previews.
    private let defaults: UserDefaults

    /// What the page shows above the card, scrolling with it (the Question Bank's title, role and
    /// tabs, as the web's /paper-lbo page has them over the tool).
    private let top: AnyView?

    init(defaults: UserDefaults = StoreFiles.defaults, top: AnyView? = nil) {
        self.defaults = defaults
        self.top = top
        _draft = State(initialValue: PaperLbo.readDraft(from: defaults))
        _saved = AppStorage(PaperLbo.LBO_KEY, store: defaults)
    }

    private var lboCase: PaperLbo.LboCase { PaperLbo.caseFor(draft.caseId) ?? PaperLbo.LBO_CASES[0] }
    private var level: PaperLbo.LboLevel { PaperLbo.levelOf(lboCase.id) }
    private var solved: Bool { draft.status != .draft }
    private var compact: Bool { !isRegularWidth }
    private var large: Bool { typeSize.isAccessibilitySize }
    /// iPhone below the accessibility sizes: the work fits one screen (clemente, 2026-10-16), so
    /// the card's frame goes, Difficulty is a pop-up menu beside New case and the timer, the
    /// estimates sit side by side, and Assumptions & scoring opens as a sheet.
    private var oneScreen: Bool { compact && !large }
    /// The web's `--workspace-gutter`: 12 pt on phones, clamp(28, 3.5vw, 64) wider.
    private var gutter: CGFloat { compact ? 12 : min(max(28, width * 0.035), 64) }

    var body: some View {
        let c = lboCase
        let result = PaperLbo.calculateLbo(c)!
        let moic = PaperLbo.parseEstimate(draft.moicInput, .moic)
        let irr = PaperLbo.parseEstimate(draft.irrInput, .irr)
        let grade: PaperLbo.Grade? = draft.status == .checked
            ? moic.flatMap { m in irr.map { i in PaperLbo.gradeLbo(result, m, i) } }
            : nil

        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                if let top { top }
                VStack(alignment: .leading, spacing: 0) {
                    header
                        .id(LboAnchor.top)
                    if !oneScreen {
                        difficulty
                            .padding(.top, 20)
                    }
                    if saveFailed {
                        Text(verbatim: "This case couldn’t be saved on this device. Your work stays here until you leave.")
                            .textStyle(.body)
                            .foregroundStyle(.cardBody)
                            .lboNotice()
                            .padding(.top, 16)
                            .transition(Motion.transition(reduceMotion: reduceMotion))
                    }
                    LboBrief(c: c)
                        .padding(.top, oneScreen ? 12 : compact ? 16 : 24)
                    if solved {
                        LboSolution(
                            c: c, result: result, revealed: draft.status == .revealed,
                            checked: draft.status == .checked, moic: moic, irr: irr, grade: grade,
                            spoken: $spoken, next: { nextCase(level) }
                        )
                        .id(c.id)
                        .padding(.top, oneScreen ? 16 : 32)
                        .transition(Motion.transition(reduceMotion: reduceMotion))
                    } else {
                        estimates(c)
                            .padding(.top, oneScreen ? 16 : 32)
                    }
                }
                // The web's `card` (`rounded-2xl border border-card-border bg-surface`), `px-11 pt-9
                // pb-10`, on phones `px-5 pt-5 pb-6`, at most 960 pt, centered in the page's
                // 1120 pt column with its gutter, `mt-6` under the tabs and the page's `pb-16`.
                // One screen on iPhone: the page itself, no card (the design prototype's Paper LBO).
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, oneScreen ? 8 : compact ? 20 : 44)
                .padding(.top, oneScreen ? 0 : compact ? 20 : 36)
                .padding(.bottom, oneScreen ? 0 : compact ? 24 : 40)
                .background(oneScreen ? Color.clear : Color.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(oneScreen ? Color.clear : Color.cardBorder))
                .frame(maxWidth: 960, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, gutter)
                .padding(.top, oneScreen ? 12 : 24)
                .padding(.bottom, oneScreen ? 24 : 64)
                .motion(Motion.disclosure, value: solved)
                .motion(Motion.reveal, value: saveFailed)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            // Fits without scrolling on iPhone, so it only moves when something needs the room
            // (the keyboard, a larger text size).
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: draft.caseId) {
                withAnimation(Motion.resolved(Motion.navigation, reduceMotion: reduceMotion)) {
                    proxy.scrollTo(LboAnchor.top, anchor: .top)
                }
            }
        }
        .background(.page)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: draft.moicInput) { _, text in clampEstimate(.moic, text) }
        .onChange(of: draft.irrInput) { _, text in clampEstimate(.irr, text) }
        // Another window's save replaces this one's case, so the two never disagree.
        .onChange(of: saved) { _, raw in
            let incoming = PaperLbo.parseDraft(raw) ?? PaperLbo.newDraft()
            if incoming != draft { draft = incoming }
        }
        .modifier(LboPausesInBackground { if timer.status == .running { timer = timer.halted(.paused) } })
        // "It resets when you leave", with the rest of what the web loses on leaving: a pending
        // confirmation and the field errors. The case itself is saved.
        .onDisappear {
            timer = PaperLboTimer()
            replacing = LboReplaceQuestion()
            levelChoice = nil
            errors = LboEstimateErrors()
        }
        .onChange(of: saveFailed) { _, failed in
            if failed {
                AccessibilityNotification.Announcement("This case couldn’t be saved on this device. Your work stays here until you leave.").post()
            }
        }
        .sensoryFeedback(trigger: solved) { _, nowSolved in
            guard nowSolved else { return nil }
            if let grade { return grade.moic && grade.irr ? SensoryFeedback.success : SensoryFeedback.impact(weight: .medium) }
            return SensoryFeedback.impact(weight: .light)
        }
    }

    // MARK: Header: title, timer, New case

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            if oneScreen {
                // The title is the Question Bank's Paper LBO tab above; Difficulty, New case and
                // the timer share a row, wrapping only where it is too narrow.
                Flow(spacing: 8) {
                    HStack(spacing: 6) {
                        Text(verbatim: "Difficulty")
                            .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                            .foregroundStyle(.muted)
                            .accessibilityHidden(true)
                        // Sized to the widest level, so picking one never moves New case or the timer.
                        ZStack(alignment: .leading) {
                            ForEach(PaperLbo.LBO_LEVELS) { l in
                                HStack(spacing: 4) {
                                    Text(verbatim: l.label)
                                    Image(icon: "lucide.chevron-down").imageScale(.small)
                                }
                                .hidden()
                            }
                            levelControl(levelPicker.systemSelect("Difficulty", value: levelLabel))
                        }
                        .font(.inter(.medium, size: 14, relativeTo: .subheadline))
                    }
                    if !solved {
                        newCaseButton
                        timerButton
                    }
                }
                // The page's heading for VoiceOver: the Question Bank's tab names it on screen.
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: "Paper LBO"))
                .accessibilityAddTraits(.isHeader)
                if timer.status != .idle { timerReadout }
            } else {
                fullHeader
            }
        }
    }

    private var fullHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            // The title and a running timer share a line while both fit (not at 320 pt or AX sizes).
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    title
                    Spacer(minLength: 0)
                    if timer.status != .idle { timerReadout }
                }
                VStack(alignment: .leading, spacing: 8) {
                    title
                    if timer.status != .idle { timerReadout }
                }
            }
            if !solved {
                let buttons = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                    : AnyLayout(HStackLayout(spacing: 10))
                buttons {
                    newCaseButton
                    timerButton
                }
            }
        }
    }

    private var newCaseButton: some View {
        Button { askNextCase(level, from: .newCase) } label: { Text(verbatim: "New case").pillLabel() }
            .pillButton(.secondary)
            .focused($focus, equals: .newCase)
            .accessibilityFocused($spoken, equals: .newCase)
            .modifier(replaceQuestion { $0 == .newCase })
    }

    private var timerButton: some View {
        Button { toggleTimer() } label: {
            // Sized to the widest label, so Start, Pause and Resume never move the row.
            ZStack {
                Text(verbatim: "Resume timer").hidden()
                Text(verbatim: timer.status == .running ? "Pause timer"
                    : timer.status == .paused ? "Resume timer" : "Start timer")
            }
            .pillLabel()
        }
        .pillButton(.secondary)
        .accessibilityHint(Text(verbatim: "Optional. It resets when you leave and pauses when this window is in the background."))
    }

    private var title: some View {
        Text(verbatim: "Paper LBO")
            .textStyle(.headline)
            .foregroundStyle(.inkStrong)
            .accessibilityAddTraits(.isHeader)
    }

    private var timerReadout: some View {
        TimelineView(.animation(minimumInterval: 0.25, paused: timer.status != .running)) { _ in
            let seconds = timer.seconds(at: .now)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: "Practice time")
                    .textStyle(.label)
                    .foregroundStyle(.muted)
                Text(verbatim: PaperLboFormat.clock(seconds))
                    .textStyle(.title)
                    .monospacedDigit()
                    .foregroundStyle(.inkStrong)
                Text(verbatim: timer.status == .running ? "Running" : timer.status == .paused ? "Paused" : "Stopped")
                    .textStyle(.label)
                    .foregroundStyle(.muted)
            }
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Difficulty

    /// "Difficulty", the web's three-level switch (Foundation, Standard, Advanced) as a segmented
    /// picker, and the level's blurb, flowing as the web's `flex-wrap` row: one line at Laptop L
    /// when it fits; on iPhone the picker fills its own row, as the web's phone rule has it.
    private var blurb: String { PaperLbo.LBO_LEVELS.first { $0.id == level }?.blurb ?? "" }
    private var levelLabel: String {
        PaperLbo.LBO_LEVELS.first { $0.id == (levelChoice ?? level) }?.label ?? ""
    }

    /// The Difficulty picker: the level picked while it asks, then the case's own (the new one
    /// after Replace, the old one after Keep working: a real state change, so the control
    /// follows). In the one-screen menu each level carries its blurb.
    @ViewBuilder private var levelPicker: some View {
        if oneScreen {
            levelRows(row: { l in
                VStack(alignment: .leading) {
                    Text(verbatim: l.label)
                    Text(verbatim: l.blurb)
                }
            })
        } else {
            levelRows(row: { l in Text(verbatim: l.label) })
        }
    }

    private func levelRows<Row: View>(@ViewBuilder row: @escaping (PaperLbo.LevelInfo) -> Row) -> some View {
        let picked = Binding<PaperLbo.LboLevel>(
            get: { levelChoice ?? level },
            set: { to in
                guard to != level else { return }
                levelChoice = to
                askNextCase(to, from: .level(to))
                if replacing.ask == nil { levelChoice = nil }
            }
        )
        return Picker(selection: picked) {
            ForEach(PaperLbo.LBO_LEVELS) { l in
                row(l).tag(l.id)
            }
        } label: {
            Text(verbatim: "Difficulty")
        }
        .labelsHidden()
    }

    /// The Difficulty control's shared behaviour, whichever form it takes.
    private func levelControl(_ control: some View) -> some View {
        control
            .tint(.brand)
            .focused($focus, equals: .levels)
            .accessibilityFocused($spoken, equals: .levels)
            .accessibilityHint(Text(verbatim: blurb))
            .sensoryFeedback(.selection, trigger: level)
            .modifier(replaceQuestion { $0 != .newCase })
    }

    private var difficulty: some View {
        let title = Text(verbatim: "Difficulty")
            .font(.inter(.medium, size: 13.5, relativeTo: .subheadline))
            .foregroundStyle(.inkStrong)
            .accessibilityHidden(true)
        let about = Text(verbatim: blurb)
            .font(.inter(.regular, size: 13.5, relativeTo: .subheadline))
            .foregroundStyle(.muted)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityHidden(true)
        let levels = levelControl(Group {
            // At accessibility sizes three segments would truncate, so the same picker is a menu.
            if large {
                levelPicker.pickerStyle(.menu)
            } else {
                levelPicker.pickerStyle(.segmented)
                    .fixedSize(horizontal: !compact, vertical: false)
            }
        })
        return Group {
            if compact {
                VStack(alignment: .leading, spacing: 10) {
                    title
                    levels
                    about
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        title
                        levels
                        about.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 16) {
                            title
                            levels
                        }
                        about
                    }
                }
            }
        }
    }

    // MARK: Replace confirmation

    /// The web's question: "Replace your estimates with a new case?", naming the level when it's
    /// another one ("… a new Advanced case?").
    nonisolated static func replaceTitle(_ to: PaperLbo.LboLevel, current: PaperLbo.LboLevel) -> String {
        let label = PaperLbo.LBO_LEVELS.first { $0.id == to }?.label ?? ""
        let named = to == current ? "" : "\(label) "
        return "Replace your estimates with a new \(named)case?"
    }

    // MARK: Estimates form

    private func estimates(_ c: PaperLbo.LboCase) -> some View {
        let hint = "Enter IRR as 15 for 15%, and decimals with a point: 2.5."
        // Side by side on one screen (the prototype's two columns), stacked on other phones.
        let fields = !oneScreen && (compact || large) ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
            : AnyLayout(HStackLayout(alignment: .top, spacing: oneScreen ? 12 : 24))
        return VStack(alignment: .leading, spacing: 0) {
            fields {
                LboEstimateField(
                    label: "Estimated MOIC", unit: "×",
                    text: Binding(get: { draft.moicInput }, set: { estimate(.moic, $0) }),
                    error: errors.moic ? "Enter a MOIC of 0 or more, like 2.5." : nil,
                    hint: hint, field: .moic, focus: $focus, submit: check
                )
                LboEstimateField(
                    label: "Estimated IRR", unit: "%",
                    text: Binding(get: { draft.irrInput }, set: { estimate(.irr, $0) }),
                    error: errors.irr ? "Enter an IRR of −100 or more, like 15." : nil,
                    hint: hint, field: .irr, focus: $focus, submit: check
                )
            }
            Text(verbatim: hint)
                .textStyle(.caption)
                .foregroundStyle(.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .accessibilityHidden(true)

            if oneScreen {
                actions.padding(.top, 16)
                assumptions(c).padding(.top, 12)
            } else {
                assumptions(c).padding(.top, 24)
                actions.padding(.top, 24)
            }
        }
        #if os(iOS)
        // The keyboard covers the actions on a phone, so Check answer rides above it.
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button { check() } label: { Text(verbatim: "Check answer").fontWeight(.semibold) }
            }
        }
        #endif
    }

    /// "Assumptions & scoring": a disclosure, a sheet on one screen.
    private func assumptions(_ c: PaperLbo.LboCase) -> some View {
        LboDisclosure(title: "Assumptions & scoring", isExpanded: $assumptionsOpen, closingRule: true) {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: PaperLboFormat.assumptions(c))
                Text(verbatim: "Shortcuts: 2× in 3 years ≈ 26% a year, 2× in 5 ≈ 15%, 2.5× in 5 ≈ 20%, 3× in 5 ≈ 25%."
                    + ((c.growthPercent ?? 0) != 0 ? " Growth over 5 years: 5% ≈ 1.28×, 8% ≈ 1.47×, 10% ≈ 1.61×." : ""))
                Text(verbatim: "Within range means ±0.10× MOIC and ±1 percentage point IRR.")
            }
            .textStyle(.body)
            .foregroundStyle(.muted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 16)
        }
    }

    /// Check answer and Show solution.
    private var actions: some View {
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Button { check() } label: {
                Text(verbatim: "Check answer").pillLabel(.medium, sides: 0)
                    .frame(maxWidth: compact ? CGFloat.infinity : nil)
            }
            .pillButton(.brand)
            Button { finish(.revealed) } label: {
                Text(verbatim: "Show solution").pillLabel()
                    .frame(maxWidth: compact ? CGFloat.infinity : nil)
                    #if os(iOS)
                    // Check answer's height: the filled pill's large size, 47 pt on a phone (the
                    // outline's own floor is 44).
                    .frame(minHeight: 47)
                    #endif
            }
            .pillButton(.secondary)
        }
    }

    // MARK: Actions

    private func update(_ next: PaperLbo.LboDraft) {
        draft = next
        saveFailed = !PaperLbo.saveDraft(next, to: defaults)
    }

    private func estimate(_ kind: PaperLbo.EstimateKind, _ value: String) {
        // The field's value as typed, saved only within the web's maxLength of 80 (UTF-16 units,
        // as `parseDraft` counts). Longer text is trimmed by `.onChange` in a later update: trimmed
        // in this one, the stored text would equal the last render's and the field would keep
        // showing the extra characters.
        var next = draft
        if kind == .moic { next.moicInput = value } else { next.irrInput = value }
        if value.utf16.count > 80 { draft = next } else { update(next) }
        if kind == .moic { errors.moic = false } else { errors.irr = false }
    }

    private func clampEstimate(_ kind: PaperLbo.EstimateKind, _ value: String) {
        guard value.utf16.count > 80 else { return }
        var text = value
        while text.utf16.count > 80 { text.removeLast() }
        estimate(kind, text)
    }

    private func nextCase(_ to: PaperLbo.LboLevel) {
        update(PaperLbo.newDraft(PaperLbo.nextCaseId(to, after: to == level ? lboCase.id : nil)))
        errors = LboEstimateErrors()
        timer = PaperLboTimer()
        assumptionsOpen = false
        // A keyboard user lands in the first field, as on the web; a phone keeps its keyboard down
        // so the new case can be read first.
        if !compact { Task { focus = .moic } }
    }

    /// Typed estimates are only replaced once confirmed.
    private func askNextCase(_ to: PaperLbo.LboLevel, from asker: LboAsker) {
        if solved || (Utils.trim(draft.moicInput).isEmpty && Utils.trim(draft.irrInput).isEmpty) {
            return nextCase(to)
        }
        // The web's inline Keep working / Replace group, as the system's alert.
        replacing.open(to, from: asker)
    }

    /// The replace question, shown from the control that asked when `asked` matches it.
    private func replaceQuestion(asked matches: @escaping (LboAsker) -> Bool) -> LboReplaceDialog {
        LboReplaceDialog(
            title: replacing.ask.map { Self.replaceTitle($0.level, current: level) } ?? "",
            isPresented: Binding(
                get: { replacing.ask.map { matches($0.asker) } ?? false },
                // Keep working, Escape or a tap outside: focus goes back to the control that asked,
                // as the web's Keep working does (PaperLbo.tsx:258). After Replace there is none.
                set: { shown in
                    guard !shown else { return }
                    levelChoice = nil
                    guard let asker = replacing.close() else { return }
                    Task {
                        focus = asker == .newCase ? LboFocus.newCase : LboFocus.levels
                        spoken = asker == .newCase ? LboSpoken.newCase : LboSpoken.levels
                    }
                }
            ),
            onReplace: {
                levelChoice = nil
                if let to = replacing.replace() { nextCase(to) }
            }
        )
    }

    private func finish(_ status: PaperLbo.LboDraft.Status) {
        timer = timer.halted(.stopped)
        replacing = LboReplaceQuestion()
        focus = nil
        var next = draft
        next.status = status
        update(next)
        Task { spoken = .solution }
    }

    private func check() {
        let next = LboEstimateErrors(
            moic: PaperLbo.parseEstimate(draft.moicInput, .moic) == nil,
            irr: PaperLbo.parseEstimate(draft.irrInput, .irr) == nil
        )
        errors = next
        if next.moic { focus = .moic; return }
        if next.irr { focus = .irr; return }
        finish(.checked)
    }

    private func toggleTimer() {
        timer = timer.status == .running ? timer.halted(.paused) : timer.started(at: .now)
    }
}

// MARK: - Timer and formatting (pure, pinned by PaperLboViewTests)

/// The optional practice timer: it counts while running and keeps what it counted when paused or
/// stopped. Times come from the monotonic clock, so a clock change never moves it.
struct PaperLboTimer: Equatable {
    enum Status: Equatable { case idle, running, paused, stopped }

    var status = Status.idle
    var counted = Duration.zero
    var since: ContinuousClock.Instant?

    func elapsed(at now: ContinuousClock.Instant) -> Duration {
        counted + (since.map { max(.zero, now - $0) } ?? .zero)
    }

    func seconds(at now: ContinuousClock.Instant) -> Int {
        Int(elapsed(at: now).components.seconds)
    }

    /// Paused or stopped, keeping the time so far; an idle timer stays idle.
    func halted(_ to: Status, at now: ContinuousClock.Instant = .now) -> PaperLboTimer {
        status == .idle ? self : PaperLboTimer(status: to, counted: elapsed(at: now), since: nil)
    }

    func started(at now: ContinuousClock.Instant) -> PaperLboTimer {
        PaperLboTimer(status: .running, counted: counted, since: now)
    }
}

/// The web's number formats: en-US, grouped, rounding half away from zero as `toLocaleString` does.
enum PaperLboFormat {
    private static let enUS = Locale(identifier: "en_US")

    static func fixed(_ n: Double, _ digits: Int) -> String {
        n.formatted(.number.locale(enUS).precision(.fractionLength(digits)).rounded(rule: .toNearestOrAwayFromZero))
    }

    static func upTo(_ n: Double, _ digits: Int) -> String {
        n.formatted(.number.locale(enUS).precision(.fractionLength(0...digits)).rounded(rule: .toNearestOrAwayFromZero))
    }

    static func money(_ n: Double) -> String { "$\(upTo(n, 2))m" }
    static func multiple(_ n: Double) -> String { "\(fixed(n, 1))×" }
    static func moic(_ n: Double) -> String { "\(fixed(n, 2))×" }
    static func pct(_ n: Double, _ digits: Int = 0) -> String { "\(fixed(n, digits))%" }

    /// A fee like 2.5% keeps its decimal; 2% and 3% don't.
    static func feePct(_ fee: Double) -> String {
        pct(fee, fee.truncatingRemainder(dividingBy: 1) != 0 ? 1 : 0)
    }

    static func clock(_ seconds: Int) -> String {
        let pad = { (n: Int) in n < 10 ? "0\(n)" : "\(n)" }
        return "\(pad(seconds / 60)):\(pad(seconds % 60))"
    }

    /// What the case leaves out, so a student knows not to look for it.
    static func assumptions(_ c: PaperLbo.LboCase) -> String {
        (c.growthPercent ?? 0) != 0
            ? "Repayment is cumulative and EBITDA compounds once a year. Fees add to the equity invested and earn nothing. No extra cash at exit or interim distributions."
            : "Repayment is cumulative. No extra cash at exit, transaction fees, or interim distributions."
    }
}

// MARK: - Pieces

/// The control that asked for a new case: New case, or the Difficulty picker set to a level.
enum LboAsker: Hashable { case newCase, level(PaperLbo.LboLevel) }

/// "Replace your estimates with a new … case?" while it's open: the level asked for and the
/// control that asked. Replace takes the level and leaves nothing to refocus; any other close
/// hands back the control that asked. The dialog runs a button's action before it closes, so
/// Replace always comes first.
struct LboReplaceQuestion {
    struct Ask: Equatable {
        let level: PaperLbo.LboLevel
        let asker: LboAsker
    }

    private(set) var ask: Ask?

    mutating func open(_ level: PaperLbo.LboLevel, from asker: LboAsker) {
        ask = Ask(level: level, asker: asker)
    }

    /// Replace: the level to start.
    mutating func replace() -> PaperLbo.LboLevel? {
        defer { ask = nil }
        return ask?.level
    }

    /// Closed without Replace: the control that asked, to get focus back.
    mutating func close() -> LboAsker? {
        defer { ask = nil }
        return ask?.asker
    }
}

/// The replace question as the system's confirmation dialog on the control it's attached to.
private struct LboReplaceDialog: ViewModifier {
    let title: String
    let isPresented: Binding<Bool>
    let onReplace: @MainActor () -> Void

    func body(content: Content) -> some View {
        content.alert(Text(verbatim: title), isPresented: isPresented) {
            Button("Replace", role: .destructive, action: onReplace)
            Button("Keep working", role: .cancel) {}
                .keyboardShortcut(.defaultAction)
        }
    }
}
private enum LboFocus: Hashable { case moic, irr, newCase, levels }
private enum LboSpoken: Hashable { case solution, newCase, levels }
private enum LboAnchor: Hashable { case top }

private struct LboEstimateErrors: Equatable {
    var moic = false
    var irr = false
}

/// The case as one tinted paragraph, its figures in strong ink.
private struct LboBrief: View {
    @Environment(\.isRegularWidth) private var isRegularWidth
    let c: PaperLbo.LboCase

    var body: some View {
        brief
            // 16.5 pt on a phone (the prototype's bigger brief, clemente 07:26Z).
            .font(isRegularWidth ? TextStyle.body.font : .inter(.regular, size: 16.5, relativeTo: .body))
            .lineSpacing(5)
            .foregroundStyle(.cardBody)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, isRegularWidth ? 24 : 16)
            .padding(.vertical, isRegularWidth ? 20 : 16)
            .background(.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.cardBorder))
    }

    private var brief: Text {
        let f = PaperLboFormat.self
        let fees: Text = if let fee = c.feePercent, fee != 0 {
            Text(" Fees of \(strong("\(f.feePct(fee)) of entry EV")) are paid with equity.")
        } else {
            Text(verbatim: "")
        }
        let growth: Text = if let g = c.growthPercent, g != 0 {
            Text("EBITDA grows \(strong("\(f.pct(g)) a year")).")
        } else {
            Text(verbatim: "EBITDA stays flat.")
        }
        let opening = Text("Buy a business with \(strong("\(f.money(c.ebitda)) EBITDA")) at \(strong("\(f.multiple(c.entryMultiple)) EBITDA")). Debt funds \(strong("\(f.pct(c.debtPercent)) of entry EV")).")
        let exit = Text(" Exit after \(strong("\(c.years) years")) at \(strong("\(f.multiple(c.exitMultiple)) EBITDA")), having repaid \(strong("\(f.pct(c.repaymentPercent)) of initial debt")). ")
        return Text("\(opening)\(fees)\(exit)\(growth)")
    }

    private func strong(_ s: String) -> Text {
        Text(verbatim: s).fontWeight(.semibold).foregroundStyle(.inkStrong).monospacedDigit()
    }
}

/// One estimate: a figure-sized field with its unit in a divided suffix slot, so × reads as the
/// multiple's unit and not as a clear button.
private struct LboEstimateField: View {
    @Environment(\.isRegularWidth) private var isRegularWidth
    let label: String
    let unit: String
    @Binding var text: String
    let error: String?
    let hint: String
    let field: LboFocus
    var focus: FocusState<LboFocus?>.Binding
    let submit: @MainActor () -> Void

    private var compact: Bool { !isRegularWidth }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: label)
                .font(compact ? .inter(.medium, size: 15, relativeTo: .subheadline) : TextStyle.label.font)
                .foregroundStyle(.inkStrong)
                .accessibilityHidden(true)
            HStack(spacing: 0) {
                TextField(label, text: $text, prompt: Text(verbatim: ""))
                    .textFieldStyle(.plain)
                    // The visible label above is hidden from VoiceOver, so the field carries it.
                    .accessibilityLabel(Text(verbatim: label))
                    // 24 pt figures on a phone, so the 60 pt field holds them with room to spare.
                    .font(compact ? .inter(.semibold, size: 24, relativeTo: .title) : TextStyle.headline.font)
                    .tracking(compact ? 0 : TextStyle.headline.tracking)
                    .monospacedDigit()
                    .foregroundStyle(.inkStrong)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    // Not the decimal pad: it has no minus sign for a negative IRR, and in many
                    // regions its separator is a comma, which isn't a number here.
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    #endif
                    .focused(focus, equals: field)
                    .onSubmit { submit() }
                    .padding(.leading, 18)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                    .accessibilityHint(Text(verbatim: error.map { "\($0) \(hint)" } ?? hint))
                Text(verbatim: unit)
                    .textStyle(.title)
                    .foregroundStyle(.muted)
                    .frame(width: 52)
                    .frame(minHeight: 32)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(.cardBorder).frame(width: 1)
                    }
                    .accessibilityHidden(true)
            }
            .background(.surface, in: RoundedRectangle(cornerRadius: 10))
            // The web's field border (Weak while invalid); focus is the system's.
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(error != nil ? Color.weak : Color.controlBorder))
            if let error {
                Text(verbatim: error)
                    .textStyle(.caption)
                    .foregroundStyle(.weak)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The solution: returns first, the grade, the workings, the sensitivity grid and Next case.
private struct LboSolution: View {
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize

    let c: PaperLbo.LboCase
    let result: PaperLbo.LboResult
    let revealed: Bool
    let checked: Bool
    let moic: Double?
    let irr: Double?
    let grade: PaperLbo.Grade?
    var spoken: AccessibilityFocusState<LboSpoken?>.Binding
    let next: @MainActor () -> Void

    @State private var calculationsOpen = false

    private var compact: Bool { !isRegularWidth }
    private var large: Bool { typeSize.isAccessibilitySize }
    /// iPhone below the accessibility sizes: tighter steps, so the solution fits with the case.
    private var tight: Bool { compact && !large }

    var body: some View {
        let f = PaperLboFormat.self
        VStack(alignment: .leading, spacing: 0) {
            LboHairline()
            Text("\(Text(verbatim: "Solution").fontWeight(.semibold))\(Text(verbatim: revealed ? " · viewed, unscored" : ""))")
                .textStyle(.label)
                .foregroundStyle(.muted)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(spoken, equals: .solution)
                .padding(.top, tight ? 16 : 24)

            let figures = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 24))
            figures {
                LboFigure(label: "MOIC", value: f.moic(result.moic))
                LboFigure(label: "Annual IRR", value: f.pct(result.irrPercent, 2))
            }
            .padding(.top, 12)

            if checked {
                if let grade, let moic, let irr {
                    let grades = compact || large ? AnyLayout(VStackLayout(spacing: 12))
                        : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                    grades {
                        LboGrade(ok: grade.moic, label: "Your MOIC: \(f.moic(moic))", review: "Review the equity calculation.")
                        LboGrade(ok: grade.irr, label: "Your IRR: \(f.pct(irr, 2))", review: "Review the annual return.")
                    }
                    .padding(.top, tight ? 12 : 20)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text(verbatim: "Your estimates"))
                } else {
                    Text(verbatim: "The saved estimates couldn’t be read, so this solution is unscored.")
                        .textStyle(.body)
                        .foregroundStyle(.cardBody)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 20)
                }
            }

            LboDisclosure(title: "Show calculations", isExpanded: $calculationsOpen, closingRule: false) {
                calculations
            }
            .padding(.top, tight ? 16 : 24)

            LboSensitivityView(c: c)
                .id(c.id)

            Button { next() } label: {
                Text(verbatim: "Next case").frame(maxWidth: compact ? CGFloat.infinity : nil)
            }
            .pillButton(.brand)
            .padding(.top, tight ? 16 : 28)
        }
    }

    private var calculations: some View {
        let f = PaperLboFormat.self
        var entry: [LboWorkingRow] = [
            LboWorkingRow(name: "Entry enterprise value", how: "\(f.money(c.ebitda)) × \(f.multiple(c.entryMultiple))", value: result.entryEV),
            LboWorkingRow(name: "Initial debt", how: "\(f.money(result.entryEV)) × \(f.pct(c.debtPercent))", value: result.initialDebt),
        ]
        let fee = c.feePercent ?? 0
        if fee != 0 {
            entry.append(LboWorkingRow(name: "Transaction fees", how: "\(f.money(result.entryEV)) × \(f.feePct(fee))", value: result.fees))
        }
        entry.append(LboWorkingRow(
            name: "Sponsor equity invested",
            how: fee != 0
                ? "\(f.money(result.entryEV)) + \(f.money(result.fees)) − \(f.money(result.initialDebt))"
                : "\(f.money(result.entryEV)) − \(f.money(result.initialDebt))",
            value: result.entryEquity
        ))
        var exit: [LboWorkingRow] = [
            LboWorkingRow(name: "Debt repaid", how: "\(f.money(result.initialDebt)) × \(f.pct(c.repaymentPercent))", value: result.debtRepaid),
            LboWorkingRow(name: "Remaining debt", how: "\(f.money(result.initialDebt)) − \(f.money(result.debtRepaid))", value: result.exitDebt),
        ]
        if let g = c.growthPercent, g != 0 {
            exit.append(LboWorkingRow(name: "Exit EBITDA", how: "\(f.money(c.ebitda)) × \(f.fixed(1 + g / 100, 2))^\(c.years)", value: result.exitEbitda))
        }
        exit.append(LboWorkingRow(name: "Exit enterprise value", how: "\(f.money(result.exitEbitda)) × \(f.multiple(c.exitMultiple))", value: result.exitEV))
        exit.append(LboWorkingRow(name: "Sponsor equity at exit", how: "\(f.money(result.exitEV)) − \(f.money(result.exitDebt))", value: result.exitEquity))

        let columns = compact || large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 24))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 32))
        let exponent = Text(verbatim: "1/\(c.years)").font(TextStyle.caption.font).baselineOffset(6)
        return VStack(alignment: .leading, spacing: 0) {
            columns {
                LboWorkings(title: "Entry capital structure", rows: entry, note: nil)
                LboWorkings(title: "Exit and returns", rows: exit,
                            note: "Debt repayment reduces exit debt; it is not added again as cash.")
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("MOIC: \(Text(verbatim: f.moic(result.moic)).fontWeight(.semibold).foregroundStyle(.inkStrong))   \(Text(verbatim: "\(f.money(result.exitEquity)) ÷ \(f.money(result.entryEquity))").foregroundStyle(.muted))")
                Text("Annual IRR: \(Text(verbatim: f.pct(result.irrPercent, 2)).fontWeight(.semibold).foregroundStyle(.inkStrong))   \(Text("\(Text(verbatim: "[(\(f.upTo(result.moic, 4)))"))\(exponent)\(Text(verbatim: " − 1] × 100%"))").foregroundStyle(.muted))")
                    .accessibilityLabel(Text(verbatim: "Annual IRR: \(f.pct(result.irrPercent, 2)). \(f.upTo(result.moic, 4)) to the power of 1 over \(c.years), minus 1, times 100%"))
                Text(verbatim: PaperLboFormat.assumptions(c))
                    .foregroundStyle(.muted)
            }
            .textStyle(.body)
            .monospacedDigit()
            .foregroundStyle(.cardBody)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 24)
            .padding(.bottom, 8)
        }
    }
}

private struct LboFigure: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: label)
                .textStyle(.label)
                .foregroundStyle(.muted)
            // The answer outranks the page title, as on the web (44 px, 34 px on phones).
            Text(verbatim: value)
                .textStyle(.display)
                .monospacedDigit()
                .foregroundStyle(.inkStrong)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct LboGrade: View {
    let ok: Bool
    let label: String
    let review: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: label)
                .monospacedDigit()
                .foregroundStyle(.muted)
            Text(verbatim: ok ? "Within range" : review)
                .fontWeight(.semibold)
                .foregroundStyle(.inkStrong)
        }
        .textStyle(.body)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.page, in: UnevenRoundedRectangle(bottomTrailingRadius: 8, topTrailingRadius: 8))
        .overlay(alignment: .leading) {
            Rectangle().fill(ok ? Color.progress : Color.weak).frame(width: 2)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct LboWorkingRow {
    let name: String
    let how: String
    let value: Double
}

private struct LboWorkings: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let rows: [LboWorkingRow]
    let note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title)
                .textStyle(.title)
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 8)
            ForEach(rows.indices, id: \.self) { i in
                row(rows[i], last: i == rows.count - 1)
                if i < rows.count - 1 { LboHairline() }
            }
            if let note {
                Text(verbatim: note)
                    .textStyle(.body)
                    .foregroundStyle(.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ r: LboWorkingRow, last: Bool) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
        return layout {
            Text("\(Text(verbatim: r.name).fontWeight(last ? .semibold : .regular).foregroundStyle(last ? Color.inkStrong : Color.cardBody)) \(Text(verbatim: "(\(r.how))").foregroundStyle(.muted))")
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: typeSize.isAccessibilitySize ? nil : CGFloat.infinity, alignment: .leading)
            Text(verbatim: PaperLboFormat.money(r.value))
                .fontWeight(.semibold)
                .foregroundStyle(.inkStrong)
        }
        .textStyle(.body)
        .monospacedDigit()
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

/// MOIC and IRR as the exit multiple and the debt repaid move around the case; pick a cell to read it.
private struct LboSensitivityView: View {
    let c: PaperLbo.LboCase
    private let sensitivity: PaperLbo.Sensitivity
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var picked: Pick?
    @State private var open = false

    private struct Pick: Equatable {
        let exitMultiple: Double
        let repaymentPercent: Double
    }

    init(c: PaperLbo.LboCase) {
        self.c = c
        sensitivity = PaperLbo.lboSensitivity(c)
    }

    private var selected: PaperLbo.SensitivityCell {
        let cells = sensitivity.rows.flatMap(\.cells)
        let match = cells.first { x in
            if let picked { return x.exitMultiple == picked.exitMultiple && x.repaymentPercent == picked.repaymentPercent }
            return x.base
        }
        return match ?? cells[4]
    }

    private func reading(_ r: PaperLbo.LboResult?) -> String {
        guard let r else { return "Outside this model" }
        return "\(PaperLboFormat.moic(r.moic)) MOIC · \(PaperLboFormat.pct(r.irrPercent, 2)) Annual IRR"
    }

    var body: some View {
        let f = PaperLboFormat.self
        LboDisclosure(title: "See returns sensitivity", isExpanded: $open, closingRule: false) {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: ((c.growthPercent ?? 0) != 0
                    ? "EBITDA grows \(f.pct(c.growthPercent ?? 0)) a year over the \(c.years)-year hold."
                    : "EBITDA stays at \(f.money(c.ebitda)) over the \(c.years)-year hold.")
                    + " Only the exit multiple and debt repayment vary.")
                    .textStyle(.body)
                    .foregroundStyle(.muted)
                    .fixedSize(horizontal: false, vertical: true)

                ScrollView(.horizontal) {
                    grid
                        .padding(4)
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.cardBorder))
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: "Returns sensitivity"))
                .accessibilityHint(Text(verbatim: "MOIC and annual IRR by exit multiple and repayment of initial debt"))

                status
            }
            .padding(.bottom, 8)
        }
    }

    private var grid: some View {
        let f = PaperLboFormat.self
        let sel = selected
        return Grid(alignment: .center, horizontalSpacing: 4, verticalSpacing: 4) {
            // Modifiers go on the cells: a modified GridRow stops being a row of columns.
            GridRow {
                Text(verbatim: "Debt repaid / Exit multiple")
                    .fontWeight(.semibold)
                    .foregroundStyle(.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 120, alignment: .leading)
                    .padding(.vertical, 8)
                    .gridColumnAlignment(.leading)
                    .accessibilityHidden(true)
                ForEach(sensitivity.exits, id: \.self) { m in
                    Text("\(Text(verbatim: "\(f.multiple(m)) exit").fontWeight(.semibold).foregroundStyle(.inkStrong))\(Text(verbatim: m == c.exitMultiple ? " (base)" : "").foregroundStyle(.muted))")
                        .padding(.vertical, 8)
                        .accessibilityHidden(true)
                }
            }
            ForEach(sensitivity.rows, id: \.repaymentPercent) { r in
                Rectangle().fill(.cardBorder).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                GridRow {
                    Text("\(Text(verbatim: "\(f.pct(r.repaymentPercent)) repaid").fontWeight(.semibold).foregroundStyle(.inkStrong))\(Text(verbatim: r.repaymentPercent == c.repaymentPercent ? " (base)" : "").foregroundStyle(.muted))")
                        .frame(maxWidth: 120, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityHidden(true)
                    ForEach(r.cells, id: \.exitMultiple) { x in
                        cell(x, selected: x == sel)
                    }
                }
            }
        }
        .textStyle(.label)
        .monospacedDigit()
        .sensoryFeedback(.selection, trigger: picked)
    }

    private func cell(_ x: PaperLbo.SensitivityCell, selected: Bool) -> some View {
        let f = PaperLboFormat.self
        return Button {
            picked = Pick(exitMultiple: x.exitMultiple, repaymentPercent: x.repaymentPercent)
        } label: {
            VStack(spacing: 2) {
                if let r = x.result {
                    Text(verbatim: f.moic(r.moic))
                        .textStyle(.title)
                        .foregroundStyle(.inkStrong)
                    Text(verbatim: "\(f.pct(r.irrPercent, 2)) IRR")
                    if x.base {
                        Text(verbatim: "Base case").fontWeight(.semibold)
                    }
                } else {
                    Text(verbatim: "Outside this model")
                        .multilineTextAlignment(.center)
                }
            }
            .foregroundStyle(selected ? Color.inkStrong : Color.muted)
            .padding(.horizontal, 8)
            .frame(minWidth: 96, minHeight: 72)
            .background(selected ? Color.brandSoft : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                if selected { RoundedRectangle(cornerRadius: 8).strokeBorder(.brand, lineWidth: 1.5) }
            }
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.borderless)
        .disabled(x.result == nil)
        .opacity(x.result == nil ? 0.5 : 1)
        .accessibilityLabel(Text(verbatim: "Exit \(f.multiple(x.exitMultiple)), \(f.pct(x.repaymentPercent)) repaid: \(reading(x.result))\(x.base ? ", base case" : "")"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var status: some View {
        let f = PaperLboFormat.self
        let sel = selected
        // One layout per size, never chosen by the picked cell's text: stacked on a phone and at
        // accessibility sizes, so picking a cell never moves Reset to base case.
        return Group {
            if !isRegularWidth || typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) { statusText(sel); resetButton(sel) }
            } else {
                HStack(spacing: 16) { statusText(sel); Spacer(minLength: 0); resetButton(sel) }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        // The web's polite live region: the picked cell's reading is spoken once it changes.
        .onChange(of: picked) {
            let now = selected
            if !now.base, now.result != nil {
                AccessibilityNotification.Announcement("Exit \(f.multiple(now.exitMultiple)), \(f.pct(now.repaymentPercent)) repaid: \(reading(now.result))").post()
            }
        }
    }

    @ViewBuilder private func statusText(_ sel: PaperLbo.SensitivityCell) -> some View {
        let f = PaperLboFormat.self
        if !sel.base, sel.result != nil {
            Text("Exit \(f.multiple(sel.exitMultiple)), \(f.pct(sel.repaymentPercent)) repaid: \(Text(verbatim: reading(sel.result)).fontWeight(.semibold).foregroundStyle(.inkStrong))")
                .textStyle(.body)
                .foregroundStyle(.cardBody)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func resetButton(_ sel: PaperLbo.SensitivityCell) -> some View {
        if !sel.base {
            Button { picked = nil } label: { Text(verbatim: "Reset to base case").pillLabel(size: 13.5, sides: 2) }
                .pillButton(.secondary)
        }
    }
}

/// The web's `<details>`, a system disclosure group: its 48 pt summary row under a hairline (and
/// over one, for the form's).
private struct LboDisclosure<Content: View>: View {
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize

    let title: String
    @Binding var isExpanded: Bool
    let closingRule: Bool
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LboHairline()
            // iPhone below the accessibility sizes keeps the page on one screen: the row opens its
            // content as a sheet (clemente: "make it a pop up").
            if !isRegularWidth && !typeSize.isAccessibilitySize {
                Button { isExpanded = true } label: {
                    HStack {
                        label
                        Image(icon: "lucide.chevron-right")
                            .imageScale(.small)
                            .foregroundStyle(.muted)
                            .accessibilityHidden(true)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .sheet(isPresented: $isExpanded) {
                    NavigationStack {
                        ScrollView {
                            content
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(20)
                        }
                        .navigationTitle(Text(verbatim: title))
                        #if os(iOS)
                        .navigationBarTitleDisplayMode(.inline)
                        #endif
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(role: .close) { isExpanded = false }
                            }
                        }
                    }
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }
            } else {
                DisclosureGroup(isExpanded: $isExpanded) {
                    content
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                } label: {
                    label
                }
            }
            if closingRule { LboHairline() }
        }
    }

    /// `text-[14px] font-semibold` (PaperLbo.tsx:582).
    private var label: some View {
        Text(verbatim: title)
            .font(.inter(.semibold, size: 14, relativeTo: .subheadline))
            .foregroundStyle(.inkStrong)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
    }
}

private struct LboHairline: View {
    var body: some View {
        Rectangle().fill(.cardBorder).frame(height: 1).accessibilityHidden(true)
    }
}

/// Pauses the timer when the app leaves the foreground, or on the Mac when its window stops being
/// the active one (the web's blur and visibilitychange).
private struct LboPausesInBackground: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
    @Environment(\.appearsActive) private var appearsActive
    #endif
    let pause: @MainActor () -> Void

    func body(content: Content) -> some View {
        #if os(macOS)
        content
            .onChange(of: scenePhase) { _, phase in if phase != .active { pause() } }
            .onChange(of: appearsActive) { _, active in if !active { pause() } }
        #else
        content
            .onChange(of: scenePhase) { _, phase in if phase != .active { pause() } }
        #endif
    }
}

private extension View {
    /// An inline notice: hairline-bordered, full width.
    func lboNotice() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.cardBorder))
    }
}

#Preview {
    PaperLboView(defaults: UserDefaults(suiteName: "PaperLboView preview") ?? .standard)
}

extension View {
    /// Questions' pills at the web's own sizes (Paper LBO's `min-h-11 px-5 text-[14px]`,
    /// PaperLbo.tsx:43; the Sets' `px-4 text-[13.5px]`), set inside the label, where it wins over
    /// the pill's label size; `sides` widens the outline's 14 pt to the web's 20 (`px-5`), or 16
    /// (`px-4`) with 2. The system's filled pill keeps its own sides (`sides: 0`).
    func pillLabel(_ weight: WSPPrep.TextStyle.Weight = .regular, size: CGFloat = 14, sides: CGFloat = 6) -> some View {
        font(.inter(weight, size: size, relativeTo: .subheadline))
            .padding(.horizontal, sides)
    }
}
