import SwiftUI

/// src/components/report/Dashboard.tsx. The Progress dashboard's smaller panels: this week against
/// the student's goal (with the Edit goals form) and their mock interviews. Each is a heading over
/// one card, like every section on the page; `Panel` and `Bar` are that heading-over-card and the
/// thin meter, which ReportCardView, ScoreTrendView and PlacementTestView use too.
///
/// iPhone layout (compared with the web at 375 px): the web's phone layout is already one column,
/// heading over card, and nothing in these two cards is secondary, so order and hierarchy stay:
/// "This week" with Edit goals on the right, then the count, the meter, "N to go by Saturday.", a
/// rule, the interview line (or "Add your interview: role, bank and date") and the plan line;
/// "Mock interviews" with "N completed" on the right, then the latest mock (date, title, average)
/// as one tappable row, and the full-width start or resume button. What moves: the Edit goals form
/// opens in a native sheet ("Edit goals", Cancel and Save in its bar) instead of growing inside the
/// card (FEATURES P-27), so the keyboard and the date picker get the whole screen and nothing below
/// on Progress jumps; "Add your interview…" opens the same sheet. iPad and Mac follow Laptop L: the
/// form replaces the card's content in place and the card eases to its height and back (P-87),
/// Escape cancels and Return in Bank saves, focus starts on the first field and returns to Edit
/// goals. The fields go two across when the form is 440 pt wide or more, one column otherwise and
/// at accessibility text sizes, as the web's container rule does.
///
/// Native touches: the Edit goals sheet is the system's, in its own material (no background of its
/// own); "Interviewing for" and "Weekly goal" are the system's selects (menu pickers: iOS 26's menu
/// button with up-down chevrons in the app's tint, macOS 26's pop-up button), under the web's
/// labels; a set interview date is the system's compact date picker. Bank keeps the web's field.

// MARK: - Panel and Bar

extension EnvironmentValues {
    /// True inside the iPhone Home list: each `Panel` is then one of its `Section`s.
    @Entry var panelsInList = false
}

/// A section of the page: its heading (with an optional action on the right) over one card, the
/// web's Panel. On the iPhone Home list (`panelsInList`) it is a `Section` with the heading as its
/// header and Surface rows; on iPad and Mac the heading sits over a `GroupBox` in the web's card
/// colours (Surface, a Card Border hairline, 12 pt corners).
struct Panel<Action: View, Content: View>: View {
    let title: String
    let action: Action
    let content: Content

    @Environment(\.panelsInList) private var inList

    init(title: String, @ViewBuilder action: () -> Action, @ViewBuilder content: () -> Content) {
        self.title = title
        self.action = action()
        self.content = content()
    }

    var body: some View {
        if inList {
            SwiftUI.Section {
                content
            } header: {
                heading
            }
            .listRowBackground(Color.surface)
            .listRowSeparatorTint(Color.cardBorder)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                heading
                GroupBox {
                    // One stack, so the frame holds the content as a whole, not each of its views.
                    VStack(alignment: .leading, spacing: 0) { content }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .backgroundStyle(.surface)
                .clipShape(.rect(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.cardBorder))
            }
            // The web's `aria-labelledby`: the section is named by its heading.
            .accessibilityElement(children: .contain)
            .accessibilityLabel(title)
        }
    }

    private var heading: some View {
        HStack(spacing: 12) {
            Text(title)
                .textStyle(.title)
                .foregroundStyle(.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            action
        }
        .textCase(nil)
        .frame(minHeight: 32)
    }
}

extension Panel where Action == EmptyView {
    init(title: String, @ViewBuilder content: () -> Content) {
        self.init(title: title, action: { EmptyView() }, content: content)
    }
}

/// A panel's rows (Weak spots, By topic, Recent): `List` rows with the system separators in the
/// iPhone Home list; in a card, between the web's Card Border hairlines.
struct PanelRows<Item, ID: Hashable, Row: View>: View {
    let items: [Item]
    let id: KeyPath<Item, ID>
    let row: (Item) -> Row

    @Environment(\.panelsInList) private var inList

    init(_ items: [Item], id: KeyPath<Item, ID>, @ViewBuilder row: @escaping (Item) -> Row) {
        self.items = items
        self.id = id
        self.row = row
    }

    var body: some View {
        if inList {
            ForEach(items, id: id, content: row)
        } else {
            let first = items.first?[keyPath: id]
            VStack(spacing: 0) {
                ForEach(items, id: id) { item in
                    if item[keyPath: id] != first {
                        Divider().overlay(Color.cardBorder)
                    }
                    row(item)
                }
            }
        }
    }
}

/// A thin meter, the system's linear progress view in Meter green: the number beside it says how
/// it's going, the fill just how full. Decorative, as on the web: the figure beside it is what
/// VoiceOver reads.
struct Bar: View {
    let value: Double

    var body: some View {
        ProgressView(value: Double(DashboardRules.fill(value)), total: 100)
            .progressViewStyle(.linear)
            .tint(.meter)
            .motion(Motion.morph, value: value)
            .accessibilityHidden(true)
    }
}

// MARK: - This week

struct ThisWeek: View {
    let progress: Progress.State

    @Environment(\.content) private var catalog
    @Environment(GoalsStore.self) private var goalsStore
    @Environment(RoleStore.self) private var roles
    /// RootView injects `Plan.Builder.shared` with the other stores; a preview without it falls
    /// back to the shared one (the same instance) rather than trapping.
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?
    @Environment(Router.self) private var router
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var editing = false
    @State private var linkHover = false
    @FocusState private var editFocused: Bool

    init(progress: Progress.State) {
        self.progress = progress
    }

    var body: some View {
        let goals = goalsStore.goals
        let done = Activity.practiceThisWeek(progress, in: catalog)
        Panel(title: "This week") {
            if !editing {
                Button("Edit goals", action: open)
                    .buttonStyle(.quiet)
                    .focused($editFocused)
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                if editing && isRegularWidth {
                    GoalsForm(inSheet: false, onSave: save, onCancel: close)
                        .transition(.opacity)
                } else {
                    summary(goals: goals, done: done)
                        .transition(.opacity)
                }
            }
            // The card eases to the form's height and back, so the page below doesn't jump.
            .clipped()
        }
        .sheet(isPresented: sheetShown) {
            NavigationStack {
                ScrollView {
                    GoalsForm(inSheet: true, onSave: save, onCancel: close)
                        .padding(20)
                }
                .navigationTitle("Edit goals")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
            }
            .presentationSizing(.form)
        }
    }

    /// On iPhone the form is a sheet; on iPad and Mac it's inline, as on the web.
    private var sheetShown: Binding<Bool> {
        Binding(
            get: { editing && !isRegularWidth },
            set: { shown in if !shown && editing { close() } }
        )
    }

    @ViewBuilder
    private func summary(goals: GoalsStore.Goals, done: Int) -> some View {
        let left = goals.weeklyGoal - done
        VStack(alignment: .leading, spacing: 0) {
            Text("\(Text(String(done)).font(inter(.semibold, 20, .title3)).foregroundStyle(.inkStrong)) of \(String(goals.weeklyGoal)) questions and concepts")
                .font(inter(.regular, 13, .footnote))
                .foregroundStyle(.cardBody)
                .monospacedDigit()
                .contentTransition(.numericText())
                .fixedSize(horizontal: false, vertical: true)
            Bar(value: Double(done) / Double(goals.weeklyGoal))
                .padding(.top, 8)
            Text(left > 0 ? "\(left) to go by Saturday." : "Weekly goal reached.")
                .font(inter(.regular, 12, .caption))
                .foregroundStyle(.cardBody)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "calendar")
                        .font(.system(size: 14, weight: .regular))
                        .frame(width: 16, height: 16)
                        .foregroundStyle(.iconMuted)
                        .accessibilityHidden(true)
                    if let date = goals.interviewDate {
                        Text(GoalsStore.interviewLine(date, goals.bank))
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Button(action: open) {
                            Text("Add your interview: role, bank and date")
                                .underline(color: linkHover ? Color.ink : Color.cardBorderHover)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                // index.css: buttons are 44 tall on phones and touch screens.
                                #if os(iOS)
                                .frame(minHeight: 44)
                                #endif
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        // The web's hover:decoration-ink.
                        .onHover { linkHover = $0 }
                        .motion(Motion.feedback, value: linkHover)
                    }
                }
                // The plan dialog is the window's /progress?plan, so a link or the placement
                // test's "See your plan" opens it too.
                PlanLine(showsPlan: Bindable(router).showsPlan)
            }
            .font(inter(.regular, 13, .footnote))
            .foregroundStyle(.ink)
            .padding(.top, 12)
            .overlay(alignment: .top) {
                Rectangle().fill(.cardBorder).frame(height: 1)
            }
            .padding(.top, 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func open() {
        withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { editing = true }
    }

    /// Closing the form puts focus back on Edit goals, which it replaced.
    private func close() {
        withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { editing = false }
        Task { @MainActor in editFocused = true }
    }

    /// A new role, bank, date or weekly goal rebuilds the plan from that role's test.
    private func save(_ next: GoalsStore.Goals, _ nextRole: String) {
        let was = goalsStore.goals
        let roleChanged = nextRole != roles.role
        roles.setRole(nextRole)
        (injectedPlanner ?? Plan.Builder.shared).saveGoals(was, next, nextRole, roleChanged: roleChanged, in: catalog)
        close()
    }
}

// MARK: - The goals form

/// What the plan is tailored to (the role, which is the app's one role setting, and the bank), then
/// the date and the weekly goal: equal fields two across (one when narrow), with Cancel and Save
/// under them on the right; in the iPhone sheet those two sit in its bar. The selects are the
/// system's menu pickers, named by their labels (drawn above them), 44 pt tall on iPhone and iPad.
private struct GoalsForm: View {
    let inSheet: Bool
    let onSave: (GoalsStore.Goals, String) -> Void
    let onCancel: () -> Void

    @Environment(GoalsStore.self) private var goalsStore
    @Environment(RoleStore.self) private var roles
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var role = ""
    @State private var bank = ""
    @State private var date = ""
    @State private var weekly = GoalsStore.DEFAULT.weeklyGoal
    @State private var loaded = false
    @FocusState private var focus: Field?

    private enum Field: Hashable { case role, bank }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            fields
            if !inSheet {
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    // The web's `min-h-11 px-4` and `min-h-11 px-5`, on every size (the Mac's
                    // pills are shorter by default).
                    Button(action: onCancel) { formButton("Cancel") }.buttonStyle(.quiet)
                    Button(action: submit) { formButton("Save") }.buttonStyle(.primary)
                }
                .padding(.top, 20)
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            role = roles.role
            bank = goalsStore.goals.bank
            date = goalsStore.goals.interviewDate ?? ""
            weekly = goalsStore.goals.weeklyGoal
            // Opening the form starts on its first field.
            focus = .role
        }
        .onKeyPress(.escape) {
            onCancel()
            return .handled
        }
        .toolbar {
            if inSheet {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: submit) }
            }
        }
    }

    /// A form button's label: 44 tall with the pill's 6 above and below, 6 more each side.
    private func formButton(_ title: String) -> some View {
        Text(title).padding(.horizontal, 6).frame(minHeight: 32)
    }

    private func submit() {
        onSave(GoalsStore.Goals(interviewDate: date.isEmpty ? nil : date, bank: Utils.trim(bank), weeklyGoal: weekly), role)
    }

    @ViewBuilder
    private var fields: some View {
        if typeSize.isAccessibilitySize {
            oneColumn
        } else {
            // The web's `@[440px]:grid-cols-2`, at most 560 wide.
            ViewThatFits(in: .horizontal) {
                Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                    GridRow {
                        roleField
                        bankField
                    }
                    GridRow {
                        dateField
                        weeklyField
                    }
                }
                .frame(minWidth: 440, maxWidth: 560, alignment: .leading)
                oneColumn
            }
        }
    }

    private var oneColumn: some View {
        VStack(alignment: .leading, spacing: 16) {
            roleField
            bankField
            dateField
            weeklyField
        }
        .frame(maxWidth: 560, alignment: .leading)
    }

    private var roleField: some View {
        FormField(label: "Interviewing for") {
            Picker("Interviewing for", selection: $role) {
                ForEach(Curriculum.ROLES, id: \.self) { Text($0).tag($0) }
            }
            .systemSelect()
            .focused($focus, equals: .role)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var bankField: some View {
        FormField(label: "Bank", hint: "Optional") {
            TextField("Bank", text: $bank, prompt: Text("e.g. Goldman Sachs").foregroundStyle(.mutedFaint))
                .textFieldStyle(.plain)
                .labelsHidden()
                .autocorrectionDisabled()
                #if os(iOS)
                .textContentType(.organizationName)
                #endif
                .focused($focus, equals: .bank)
                .onSubmit(submit)
                .onChange(of: bank) { _, now in
                    if now.utf16.count > GoalsStore.MAX_BANK { bank = Progress.slice(now, GoalsStore.MAX_BANK) }
                }
                .fieldBox()
                .accessibilityLabel("Bank")
                .accessibilityHint("Optional")
        }
    }

    private var dateField: some View {
        FormField(label: "Interview date") {
            DateField(date: $date)
        }
    }

    private var weeklyField: some View {
        FormField(label: "Weekly goal") {
            Picker("Weekly goal", selection: $weekly) {
                ForEach(GoalsStore.WEEKLY_GOALS, id: \.self) { Text("\($0) a week").tag($0) }
            }
            .systemSelect()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A labeled field: the label (and a quiet hint beside it) over the control.
private struct FormField<Control: View>: View {
    let label: String
    var hint: String?
    @ViewBuilder let control: Control

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(label).font(inter(.medium, 12.5, .footnote))
                if let hint {
                    Text(hint).font(inter(.regular, 12.5, .footnote)).foregroundStyle(.muted)
                }
            }
            .foregroundStyle(.ink)
            .accessibilityHidden(true)
            control
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The web's `<input type="date">`, which may be empty (no interview yet). Empty, it shows the
/// field with the browser's "mm/dd/yyyy" and a tap starts it on today; set, it is the system's
/// compact date picker (named "Interview date") with a clear button beside it.
private struct DateField: View {
    @Binding var date: String

    var body: some View {
        if let value = DashboardRules.date(from: date) {
            HStack(spacing: 8) {
                DatePicker(
                    "Interview date",
                    selection: Binding(get: { value }, set: { date = DashboardRules.dayKey($0) }),
                    displayedComponents: .date
                )
                .datePickerStyle(.compact)
                .labelsHidden()
                Spacer(minLength: 0)
                Button {
                    date = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.iconMuted)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear interview date")
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        } else {
            Button {
                date = Activity.dayKey(Progress.now())
            } label: {
                Text("mm/dd/yyyy")
                    .foregroundStyle(.mutedFaint)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fieldBox()
                    .contentShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Interview date")
            .accessibilityValue("None")
        }
    }
}

private extension View {
    /// The web's `FIELD`: 44 tall, 8 radius, Control Border hairline (Card Border Hover under the
    /// pointer), Surface fill, 12 inside, 14 Ink Strong.
    func fieldBox() -> some View {
        modifier(FieldBox())
    }
}

private struct FieldBox: ViewModifier {
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .font(inter(.regular, 14, .subheadline))
            .foregroundStyle(.inkStrong)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(.surface, in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(hovering ? Color.cardBorderHover : Color.controlBorder)
            )
            .onHover { hovering = $0 }
    }
}

// MARK: - Mock interviews

struct MockSummary: View {
    let progress: Progress.State

    @Environment(Router.self) private var router
    @State private var hovering = false

    init(progress: Progress.State) {
        self.progress = progress
    }

    var body: some View {
        let s = DashboardRules.summary(progress)
        Panel(title: "Mock interviews") {
            if let completed = s.completed {
                Text(completed)
                    .font(inter(.regular, 12, .caption))
                    .foregroundStyle(.cardBody)
                    .monospacedDigit()
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                if let latest = s.latest {
                    Button {
                        router.open(.mock(id: latest.id))
                    } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(latest.line)
                                .font(inter(.regular, 12, .caption))
                                .foregroundStyle(.cardBody)
                            Text(latest.title)
                                .font(inter(.medium, 13.5, .footnote))
                                .foregroundStyle(.inkStrong)
                                .padding(.top, 2)
                            Text("\(Text(latest.score).font(inter(.semibold, 20, .title3)).foregroundStyle(.inkStrong))/10 average")
                                .font(inter(.regular, 13, .footnote))
                                .foregroundStyle(.cardBody)
                                .monospacedDigit()
                                .padding(.top, 4)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(hovering ? Color.row : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering = $0 }
                    .motion(Motion.feedback, value: hovering)
                    .padding(.horizontal, -8)
                } else {
                    Text(DashboardRules.MOCK_INTRO)
                        .font(inter(.regular, 13, .footnote))
                        .foregroundStyle(.cardBody)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button {
                    router.open(s.ongoing.map { Route.mock(id: $0) } ?? .mockSetup())
                } label: {
                    HStack(spacing: 8) {
                        Text(s.button)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 13, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                    .font(TextStyle.label.font)
                    .foregroundStyle(.inkStrong)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.secondary)
                .padding(.top, 16)
            }
        }
    }
}

// MARK: - Rules

/// The panels' pure logic, pinned to the web by Apple/Tests/DashboardTests.swift.
enum DashboardRules {
    static let MOCK_INTRO = "A realistic interview for your role, with feedback at the end."

    struct Latest: Hashable, Sendable {
        let id: String
        /// "Latest · Today", "Latest · 3 days ago", "Latest · Oct 6".
        let line: String
        let title: String
        /// The average to one decimal, or "—" without scored answers.
        let score: String
    }

    /// What the Mock interviews card shows.
    struct Summary: Hashable, Sendable {
        /// "N completed", or nil with none finished.
        let completed: String?
        /// The latest finished mock.
        let latest: Latest?
        /// The mock still going, which the button resumes.
        let ongoing: String?
        let button: String
    }

    static func summary(_ p: Progress.State, now: Double = Progress.now()) -> Summary {
        let mocks = Progress.mocksByDate(p)
        let ongoing = mocks.first { !$0.done }
        let finished = mocks.filter(\.done)
        let latest = finished.first.map { m in
            Latest(
                id: m.id,
                line: "Latest · \(relative(m.updatedAt, now: now))",
                title: Progress.mockTitle(m),
                score: mockScore(m).map(Mock.toFixed1) ?? "—"
            )
        }
        return Summary(
            completed: finished.isEmpty ? nil : "\(finished.count) completed",
            latest: latest,
            ongoing: ongoing?.id,
            button: ongoing == nil ? "Start a mock interview" : "Resume your mock interview"
        )
    }

    /// The mean of every scored answer in every round, or nil without any.
    static func mockScore(_ m: Progress.MockInterview) -> Double? {
        let scores = m.rounds.flatMap { $0.answers.map(\.score) }
        return scores.isEmpty ? nil : scores.reduce(0, +) / Double(scores.count)
    }

    /// Today, Yesterday, N days ago, else the short date ("Oct 6"), where the student is.
    static func relative(_ t: Double, now: Double = Progress.now()) -> String {
        let days = -GoalsStore.daysUntil(Activity.dayKey(t), now)
        if days <= 0 { return "Today" }
        if days == 1 { return "Yesterday" }
        if days < 7 { return "\(days) days ago" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "MMM d"
        return formatter.string(from: Date(timeIntervalSince1970: t / 1000))
    }

    /// The meter's fill in whole percent: `Math.round(clamp(value, 0, 1) * 100)`.
    static func fill(_ value: Double) -> Int {
        let v = value.isNaN ? 0 : min(1, max(0, value))
        return Int((v * 100 + 0.5).rounded(.down))
    }

    /// A `YYYY-MM-DD` date as local midnight, for the date picker; nil when empty or unreadable.
    static func date(from key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// The picker's date as `YYYY-MM-DD`, where the student is.
    static func dayKey(_ date: Date) -> String {
        Activity.dayKey(date.timeIntervalSince1970 * 1000)
    }
}

/// Inter at an exact web size, scaling with Dynamic Type from `relativeTo`.
private func inter(_ weight: TextStyle.Weight, _ size: CGFloat, _ relativeTo: Font.TextStyle) -> Font {
    .custom(weight.postScriptName, size: size, relativeTo: relativeTo)
}

// MARK: - Previews

#Preview {
    let progress = ProgressStore(fileURL: nil)
    let goals = GoalsStore(defaults: nil)
    ScrollView {
        VStack(spacing: 40) {
            ThisWeek(progress: progress.state)
            MockSummary(progress: progress.state)
        }
        .padding(16)
    }
    .background(.page)
    .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
    .environment(progress)
    .environment(goals)
    .environment(RoleStore(defaults: nil))
    .environment(Plan.Builder(progress: progress, goals: goals, client: .shared))
    .environment(Router())
}
