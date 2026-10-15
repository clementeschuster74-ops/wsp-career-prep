import SwiftUI

/// src/components/report/StudyPlan.tsx. The study plan on Progress, under the interview date in
/// This week (DashboardView places `PlanLine(showsPlan:)` there, bound to `Router.showsPlan`): the
/// way in to the placement test, then the plan's current week, with the whole plan in a sheet (the
/// web's dialog at /progress?plan).
///
/// iPhone layout (compared with the web at 375 px): the plan line is already one row and stays as
/// it is (list-checks icon, then "Building your plan…", the test link, or "Week N of M · focus"
/// with View plan at the end), each link a full 44 pt tall, as the web's touch rule makes it. At
/// accessibility text sizes View plan drops under the week instead of squeezing it. The plan
/// dialog, which the web shows full screen at this width (its `max-[700px]` rule), becomes a native
/// sheet at the large detent with the same three bands: the header (title, "N weeks at G a week ·
/// made … · planned by …", the X), the scrolling body (summary, then the week rows between
/// hairlines, the current week's items under it with no indent, the web's `max-[430px]` rule) and
/// the footer (Retake the test, Update plan, Done) pinned under the scroll. Nothing moves behind a
/// tap that the web shows: the plan is already the detail behind View plan, and the current week's
/// first six items with "Show N more" are the web's own disclosure. At accessibility sizes a week's
/// label, focus and count stack, an item's number sits over its title, and the footer buttons stack,
/// right-aligned, as the web's footer row wraps. Swipe the sheet down or press the X or Done to close it.
///
/// iPad and Mac follow Laptop L: a 620 pt sheet with 24 pt side padding, items indented under their
/// week (76 pt), Show more at 66 pt; the X closes on Esc. Opening an item closes the sheet and
/// pushes the question (drill started) or the study session, as the web's links leave the dialog.
///
/// The web keys the line on `${building} ${!!plan}` so the building state and the plan fade in;
/// here the row is re-identified on the same key and fades in (Reduce Motion: the same fade, which
/// travels nowhere). "Building your plan…" is the web's live status: VoiceOver announces it.
///
/// Native touches: the plan sheet is the system's (no painted background; iOS 26 and macOS 26 draw
/// it), with swipe-down to close on iPhone and Esc on the X on iPad and Mac. Its bands, rows and
/// buttons inside keep the web look.

// MARK: - Rules

/// What the plan line and the plan sheet show, worked out the web's way, so the parity test can
/// pin it to StudyPlan.tsx's rendered text (Apple/scripts/goldens/study-plan.json).
enum StudyPlanRules {
    /// The current week's items shown before "Show N more" (`VISIBLE`).
    static let VISIBLE = 6
    static let VIEW_PLAN = "View plan"

    /// The plan line's state, in the web's order of precedence.
    enum Line: Hashable, Sendable {
        case building
        /// `index` is 0-based; `count` is the plan's weeks.
        case week(index: Int, count: Int, focus: String)
        case finishTest(answered: Int, of: Int)
        case planDays
        case takeTest
    }

    /// The role's plan, when it still applies to the goals' interview date (`planApplies`).
    static func appliedPlan(_ progress: Progress.State, role: String, interviewDate: String?, now: Double = Progress.now()) -> Progress.StudyPlan? {
        Plan.planApplies(progress.plan, role, interviewDate, now: now) ? progress.plan : nil
    }

    /// The plan line, or nil when there's no interview date or it has passed (PlanLine returns
    /// null).
    static func line(
        _ progress: Progress.State,
        role: String,
        interviewDate: String?,
        building: Bool,
        now: Double = Progress.now(),
        in catalog: Catalog
    ) -> Line? {
        guard let date = interviewDate, GoalsStore.daysUntil(date, now) >= 0 else { return nil }
        if building { return .building }
        if let plan = appliedPlan(progress, role: role, interviewDate: date, now: now) {
            let w = Plan.planWeek(plan, now: now)
            // A saved plan always has a week; one without any shows the test's line instead of
            // failing as `plan.weeks[w].focus` would on the web.
            if plan.weeks.indices.contains(w) {
                return .week(index: w, count: plan.weeks.count, focus: plan.weeks[w].focus)
            }
        }
        guard let test = progress.placement, test.role == role else { return .takeTest }
        // `!test.finishedAt`: a missing or zero finish time is a test still running.
        if (test.finishedAt ?? 0) == 0 {
            let items = Placement.testItems(test, progress.drills, in: catalog)
            return .finishTest(
                answered: items.filter { $0.result != nil }.count,
                of: items.filter { !$0.dropped }.count
            )
        }
        return .planDays
    }

    /// The line's text (the week's, before View plan).
    static func label(_ line: Line) -> String {
        switch line {
        case .building: "Building your plan…"
        case .week(let index, let count, let focus): "Week \(index + 1) of \(count) · \(focus)"
        case .finishTest(let answered, let of): "Finish the placement test (\(answered) of \(of))"
        case .planDays: "Plan the days to your interview"
        case .takeTest: "Plan it: take the placement test"
        }
    }

    /// "Your plan to Tue, Nov 24".
    static func title(_ plan: Progress.StudyPlan) -> String {
        "Your plan to \(Plan.formatDay(plan.interviewDate))"
    }

    /// "6 weeks at 20 a week · made Thu, Oct 15 · planned by AI".
    static func meta(_ plan: Progress.StudyPlan) -> String {
        let n = plan.weeks.count
        let by = plan.by == .ai ? "planned by AI" : "planned by rules (the AI planner wasn’t available)"
        return "\(n) \(n == 1 ? "week" : "weeks") at \(jsNumber(plan.weeklyGoal)) a week · made \(Plan.formatDay(plan.createdAt)) · \(by)"
    }

    /// One week of the plan as its row shows it.
    struct WeekRow: Hashable, Sendable {
        var index: Int
        var current: Bool
        var items: [Plan.PlanItem]
        /// "Week 2".
        var label: String
        /// The focus, with " · this week" on the current one.
        var focus: String
        /// "3 of 20 done" up to this week, the planned sessions and questions after it.
        var status: String
    }

    /// Every week's row and the current week (0-based).
    static func weeks(_ plan: Progress.StudyPlan, _ progress: Progress.State, now: Double = Progress.now(), in catalog: Catalog) -> (now: Int, rows: [WeekRow]) {
        let current = Plan.planWeek(plan, now: now)
        let rows = plan.weeks.indices.map { i -> WeekRow in
            let w = plan.weeks[i]
            let items = Plan.weekItems(plan, i, progress, in: catalog)
            return WeekRow(
                index: i,
                current: i == current,
                items: items,
                label: "Week \(i + 1)",
                focus: w.focus + (i == current ? " · this week" : ""),
                status: status(w, items: items, index: i, current: current)
            )
        }
        return (current, rows)
    }

    /// The count at a week's end: done so far up to the current week, what's planned after it (a
    /// zero count left out, as the web's `filter(Boolean)` does).
    static func status(_ week: PlanSchema.PlanWeek, items: [Plan.PlanItem], index: Int, current: Int) -> String {
        if index <= current {
            return "\(items.filter(\.done).count) of \(items.count) done"
        }
        let s = week.sessions.count, q = week.questions.count
        return [
            s > 0 ? "\(s) \(s == 1 ? "session" : "sessions")" : nil,
            q > 0 ? "\(q) \(q == 1 ? "question" : "questions")" : nil,
        ]
        .compactMap { $0 }
        .joined(separator: " · ")
    }

    /// An item's number (questions only) and title: the question, or "Study: " and the lesson. A
    /// question number the bank doesn't have reads as the web's does, as a study item.
    static func itemText(_ item: Plan.PlanItem, in catalog: Catalog) -> (number: String?, title: String) {
        if item.kind == .question, let x = catalog.question(number: item.id) {
            return (x.number, x.q)
        }
        return (nil, "Study: \(Sessions.findLesson(item.id, in: catalog)?.lesson.title ?? item.id)")
    }

    /// "Show 14 more" / "Show fewer", or nil when the week has six items or fewer.
    static func moreLabel(count: Int, all: Bool) -> String? {
        guard count > VISIBLE else { return nil }
        return all ? "Show fewer" : "Show \(count - VISIBLE) more"
    }

    /// Where an item opens: a study session (/sessions/<id>) or the question with its drill
    /// started (/questions/<number>?drill=1, on the list such a link reads: all questions).
    static func destination(_ item: Plan.PlanItem) -> Route {
        switch item.kind {
        case .session:
            return .studySession(lesson: item.id)
        case .question:
            var list = QuestionView()
            list.yours = false
            return .question(number: item.id.uppercased(), list: list, drill: true)
        }
    }

    /// A number as JavaScript writes it in text: whole numbers without a decimal point.
    static func jsNumber(_ x: Double) -> String {
        if x.isFinite, x == x.rounded(), abs(x) < 1e15 { return String(Int64(x)) }
        return String(x)
    }
}

// MARK: - Plan line

/// The plan line in This week (`PlanLine`). Hidden without an interview date still ahead.
/// `showsPlan` is the web's `?plan`: DashboardView binds it to `Router.showsPlan`, so a
/// /progress?plan link and the placement test's "See your plan" open the sheet; it stays set until
/// the sheet closes, so a plan still building opens once it's made, as the web's dialog does.
/// Without a binding (previews) the line keeps its own.
struct PlanLine: View {
    @Environment(\.content) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goals
    /// RootView injects `Plan.Builder.shared`; a preview without it uses the shared one.
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let showsPlan: Binding<Bool>?
    @State private var ownShowsPlan = false

    init(showsPlan: Binding<Bool>? = nil) {
        self.showsPlan = showsPlan
    }

    private var planner: Plan.Builder { injectedPlanner ?? .shared }

    var body: some View {
        let state = progress.state
        let role = roles.role
        let date = goals.goals.interviewDate
        let building = planner.building
        let plan = StudyPlanRules.appliedPlan(state, role: role, interviewDate: date)
        if let line = StudyPlanRules.line(state, role: role, interviewDate: date, building: building, in: content) {
            // Keyed, so building the plan and the plan itself fade in.
            let key = "\(building) \(plan != nil)"
            ZStack(alignment: .leading) {
                row(line)
                    .id(key)
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion), value: key)
            .onChange(of: building) { _, now in
                // The web's role="status": said once as the build starts.
                if now { AccessibilityNotification.Announcement(StudyPlanRules.label(.building)).post() }
            }
            .sheet(isPresented: sheetShown(plan != nil)) {
                if let plan {
                    StudyPlanSheet(plan: plan, onClose: { setShown(false) })
                }
            }
        }
    }

    private func row(_ line: StudyPlanRules.Line) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: "checklist")
                .font(.system(size: 14, weight: .regular))
                .frame(width: 16, height: 16)
                .foregroundStyle(.iconMuted)
                .accessibilityHidden(true)
            switch line {
            case .building:
                Text(StudyPlanRules.label(line))
                    .fixedSize(horizontal: false, vertical: true)
            case .week:
                weekLine(line)
            case .finishTest, .takeTest:
                PlanLink(title: StudyPlanRules.label(line)) { router.open(.placementTest()) }
            case .planDays:
                PlanLink(title: StudyPlanRules.label(line)) {
                    planner.replan(roles.role, goals.goals, in: content)
                }
            }
        }
        .font(inter(.regular, 13, .footnote))
        .foregroundStyle(.ink)
    }

    @ViewBuilder private func weekLine(_ line: StudyPlanRules.Line) -> some View {
        let text = Text(StudyPlanRules.label(line))
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        let view = PlanLink(title: StudyPlanRules.VIEW_PLAN, size: 12.5) { setShown(true) }
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                text
                view
            }
        } else {
            HStack(spacing: 8) {
                text
                view.layoutPriority(1)
            }
        }
    }

    private func sheetShown(_ hasPlan: Bool) -> Binding<Bool> {
        Binding(
            get: { hasPlan && (showsPlan?.wrappedValue ?? ownShowsPlan) },
            set: { setShown($0) }
        )
    }

    private func setShown(_ shown: Bool) {
        if let showsPlan { showsPlan.wrappedValue = shown } else { ownShowsPlan = shown }
    }
}

/// The plan line's links: ink text with a Card Border Hover underline that turns ink on hover.
private struct PlanLink: View {
    let title: String
    var size: CGFloat = 13
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(inter(.regular, size, .footnote))
                .foregroundStyle(.ink)
                .underline(color: hovering ? Color.ink : Color.cardBorderHover)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                #if os(iOS)
                .frame(minHeight: 44)
                #endif
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .motion(Motion.feedback, value: hovering)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
    }
}

// MARK: - Plan sheet

/// The whole plan (`PlanDialog`): header, the weeks with the current one's items, and the footer.
private struct StudyPlanSheet: View {
    let plan: Progress.StudyPlan
    let onClose: () -> Void

    @Environment(\.content) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goals
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var all = false
    /// The sheet's width. The web's `max-[700px]` (16 pt gutter, full screen) and `max-[430px]` (no
    /// indent) rules read the viewport: a phone's sheet fills it, so its width stands in for it; an
    /// iPad form sheet or a Mac sheet is the desktop dialog, which keeps the 24 pt gutter.
    @State private var width: CGFloat = 620
    @ScaledMetric(relativeTo: .footnote) private var labelWidth: CGFloat = 64

    private var planner: Plan.Builder { injectedPlanner ?? .shared }
    private var gutter: CGFloat {
        #if os(macOS)
        24
        #else
        // A phone's sheet is at most 440 pt wide in portrait; an iPad form sheet is wider than 500.
        width < 500 ? 16 : 24
        #endif
    }
    private var narrow: Bool { width <= 430 }
    private var stacked: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        let weeks = StudyPlanRules.weeks(plan, progress.state, in: content)
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(plan.summary)
                        .font(inter(.regular, 13, .footnote))
                        .lineSpacing(3)
                        .foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(weeks.rows, id: \.index) { w in
                            weekRow(w)
                                .overlay(alignment: .top) { hairline }
                        }
                    }
                    .padding(.top, 16)
                }
                .padding(.horizontal, gutter)
                .padding(.top, 16)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .overlay(alignment: .top) { hairline }
            footer
                .overlay(alignment: .top) { hairline }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        #if os(iOS)
        .presentationDetents([.large])
        #else
        .frame(minWidth: 480, idealWidth: 620, maxWidth: 620, minHeight: 420, idealHeight: 720, maxHeight: 860)
        #endif
        .presentationSizing(.form)
    }

    private var hairline: some View {
        Rectangle().fill(.cardBorder).frame(height: 1)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(StudyPlanRules.title(plan))
                    .font(inter(.semibold, 18, .headline))
                    .tracking(-0.015 * 18)
                    .foregroundStyle(.inkStrong)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(StudyPlanRules.meta(plan))
                    .font(inter(.regular, 12.5, .caption))
                    .foregroundStyle(.cardBody)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            CloseButton(action: onClose)
        }
        .padding(.horizontal, gutter)
        .padding(.top, 20)
        .padding(.bottom, 16)
    }

    // MARK: Weeks

    private func weekRow(_ w: StudyPlanRules.WeekRow) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            weekHeader(w)
            if w.current {
                let shown = all ? w.items : Array(w.items.prefix(StudyPlanRules.VISIBLE))
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(shown, id: \.self) { item in
                        PlanRow(item: item) { open(item) }
                    }
                }
                .padding(.top, 8)
                .padding(.leading, narrow || stacked ? 0 : 76)
                if let more = StudyPlanRules.moreLabel(count: w.items.count, all: all) {
                    Button(more) {
                        withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { all.toggle() }
                    }
                    .buttonStyle(.quiet)
                    .padding(.top, 4)
                    .padding(.leading, narrow || stacked ? -2 : 66)
                }
            }
        }
        .padding(.vertical, 12)
        .font(inter(.regular, 13, .footnote))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func weekHeader(_ w: StudyPlanRules.WeekRow) -> some View {
        let label = Text(w.label)
            .font(inter(w.current ? .semibold : .regular, 13, .footnote))
            .foregroundStyle(w.current ? Color.inkStrong : Color.muted)
        let focus = Text(w.focus)
            .font(inter(w.current ? .medium : .regular, 13, .footnote))
            .foregroundStyle(w.current ? Color.inkStrong : Color.ink)
            .fixedSize(horizontal: false, vertical: true)
        let status = Text(w.status)
            .font(inter(.regular, 12, .caption))
            .foregroundStyle(.cardBody)
            .monospacedDigit()
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: 2) {
                    label
                    focus
                    status
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    label.frame(width: labelWidth, alignment: .leading)
                    focus.frame(maxWidth: .infinity, alignment: .leading)
                    status.fixedSize()
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Footer

    private var footer: some View {
        let buttons = Group {
            Button("Retake the test") {
                onClose()
                // The web's /progress/test?new: the start page, even over a finished test.
                router.open(.placementTest(new: true))
            }
            .buttonStyle(.secondary)
            Button(planner.building ? "Updating…" : "Update plan") {
                planner.replan(roles.role, goals.goals, in: content)
            }
            .buttonStyle(.secondary)
            .disabled(planner.building)
            Button("Done", action: onClose)
                .buttonStyle(.primary)
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                buttons
            }
            VStack(alignment: .trailing, spacing: 8) {
                buttons
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.horizontal, gutter)
        .padding(.vertical, 14)
    }

    private func open(_ item: Plan.PlanItem) {
        onClose()
        router.open(StudyPlanRules.destination(item))
    }
}

/// The header's X: a 32 pt square (44 pt on iPhone and iPad) that fills on hover; Esc presses it.
private struct CloseButton: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(hovering ? Color.inkStrong : Color.iconMuted)
                .frame(width: side, height: side)
                .background {
                    if hovering { RoundedRectangle(cornerRadius: 6).fill(.row) }
                }
                .contentShape(.rect(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .accessibilityLabel("Close")
        .onHover { hovering = $0 }
        .motion(Motion.feedback, value: hovering)
    }

    private var side: CGFloat {
        #if os(macOS)
        32
        #else
        44
        #endif
    }
}

/// One item of the week: a study session or a question, ticked once done (`PlanRow`).
private struct PlanRow: View {
    let item: Plan.PlanItem
    let onOpen: () -> Void

    @Environment(\.content) private var content
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var numberWidth: CGFloat = 52
    @State private var hovering = false

    var body: some View {
        let text = StudyPlanRules.itemText(item, in: content)
        Button(action: onOpen) {
            HStack(alignment: typeSize.isAccessibilitySize ? .firstTextBaseline : .center, spacing: 10) {
                mark
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 0) {
                        if let number = text.number { numberText(number) }
                        titleText(text.title)
                    }
                } else {
                    if let number = text.number {
                        numberText(number).frame(width: numberWidth, alignment: .leading)
                    }
                    titleText(text.title)
                }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
            .background {
                if hovering { RoundedRectangle(cornerRadius: 6).fill(.row) }
            }
            .contentShape(.rect(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -8)
        .onHover { hovering = $0 }
        .motion(Motion.feedback, value: hovering)
        .accessibilityLabel([item.done ? "Done:" : nil, text.number, text.title].compactMap { $0 }.joined(separator: " "))
    }

    @ViewBuilder private var mark: some View {
        if item.done {
            Image(systemName: "checkmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.meter)
                .frame(width: 14, height: 14)
        } else {
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(.cardBorderHover, lineWidth: 1.5)
                .frame(width: 14, height: 14)
        }
    }

    private func numberText(_ number: String) -> some View {
        Text(number)
            .font(inter(.regular, 11.5, .caption))
            .tracking(0.02 * 11.5)
            .foregroundStyle(.muted)
    }

    private func titleText(_ title: String) -> some View {
        Text(title)
            .font(inter(.regular, 13, .footnote))
            .strikethrough(item.done, color: Color.cardBorderHover)
            .foregroundStyle(item.done ? Color.muted : Color.ink)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var minHeight: CGFloat {
        #if os(macOS)
        36
        #else
        44
        #endif
    }
}

private func inter(_ weight: TextStyle.Weight, _ size: CGFloat, _ relativeTo: Font.TextStyle) -> Font {
    .custom(weight.postScriptName, size: size, relativeTo: relativeTo)
}

#Preview {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    let progress = ProgressStore(fileURL: nil)
    let goals = GoalsStore(defaults: nil)
    PlanLine()
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.page)
        .environment(\.content, catalog)
        .environment(progress)
        .environment(RoleStore(defaults: nil))
        .environment(goals)
        .environment(Plan.Builder(progress: progress, goals: goals, client: .shared))
        .environment(Router())
}
