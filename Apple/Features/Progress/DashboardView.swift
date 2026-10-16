import SwiftUI

/// src/components/report/Dashboard.tsx. The Progress dashboard's smaller panels: this week against
/// the student's goal (with the Edit goals form) and their mock interviews. Each is a heading over
/// one card, like every section on the page; `Panel`, `PanelRows` and `Bar` are that section, its
/// rows and the thin meter, which ReportCardView, ScoreTrendView and PlacementTestView use too.
///
/// iPhone layout (compared with the web at 375 px): the web's phone layout is already one column,
/// heading over card, and nothing in these two cards is secondary, so order and hierarchy stay:
/// "This week" with Edit goals on the right, then the count, the meter, "N to go by Saturday.", a
/// rule, the interview line (or "Add your interview: role, bank and date") and the plan line;
/// "Mock interviews" with "N completed" on the right, then the latest mock (date, title, average)
/// as one tappable row, and the full-width start or resume button. What moves: the Edit goals form
/// opens in a sheet ("Edit goals", Cancel and Save in its bar, at the medium detent) instead of
/// growing inside the card (FEATURES P-27), so the keyboard and the date picker get the room and
/// nothing below on Home jumps; "Add your interview…" opens the same form. iPad and Mac open it as
/// a popover from Edit goals (the spec's choice; Slide Over falls back to the sheet), so the card
/// keeps its size (P-87 has nothing to animate). Escape cancels; Return in Bank saves, as does
/// ⌘Return on iPad and Return on the Mac; focus starts on the first field and returns to Edit goals.
///
/// Native touches: the goals form is the system's `Form` (menu pickers for "Interviewing for" and
/// "Weekly goal", a labeled text field for Bank with "Optional", the compact date picker with a
/// clear button) in a sheet or popover; one success haptic on Save; system meters; `GroupBox`
/// cards on iPad and Mac and list sections on the iPhone Home.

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
    @Environment(\.dynamicTypeSize) private var typeSize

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
        // At accessibility sizes the action goes under the title, so the title keeps the width
        // and never breaks mid-word ("Practice" beside "30 days"); Dynamic Type, not a tap.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Text(title)
                .textStyle(.title)
                .foregroundStyle(.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            action
        }
        .textCase(nil)
        // In the Home list a header without a control is 28 pt; one with a control (See all,
        // Edit goals) is its 44 pt target, since a list hit-tests a header only inside its bounds.
        .frame(minHeight: inList ? (Action.self == EmptyView.self ? 28 : 44) : 32)
    }
}

extension EdgeInsets {
    /// A card's padding in the iPhone Home list: 14 above and below, 16 at the sides.
    static let homeCard = EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)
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

/// A thin meter, the system's progress view in the web's bar: a 6 pt round track in ink at 10%
/// with a Meter green fill (`h-1.5 rounded-full bg-ink/10` and `bg-meter`, Dashboard.tsx:51-53).
/// The system's linear style draws its own grey track at its own height, so the bar carries the
/// web's. Decorative, as on the web: the figure beside it is what VoiceOver reads.
struct Bar: View {
    let value: Double
    /// The web's `h-1.5`; the placement runner's is `h-1`.
    var height: CGFloat = 6

    var body: some View {
        ProgressView(value: Double(DashboardRules.fill(value)), total: 100)
            .progressViewStyle(MeterStyle(height: height))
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

    @Environment(\.panelsInList) private var inList
    @State private var editing = false
    /// Counts saves, for the one success haptic.
    @State private var saves = 0
    @FocusState private var editFocused: Bool

    init(progress: Progress.State) {
        self.progress = progress
    }

    var body: some View {
        let goals = goalsStore.goals
        let done = Activity.practiceThisWeek(progress, in: catalog)
        Panel(title: "This week") {
            Button("Edit goals", action: open)
                .pillButton(.quiet)
                .focused($editFocused)
                .sensoryFeedback(.success, trigger: saves)
                // A popover on iPad and Mac; where the width is compact (iPhone, iPad Slide Over)
                // the system shows it as a sheet.
                .popover(isPresented: $editing, arrowEdge: .bottom) {
                    GoalsForm(onSave: save, onCancel: close)
                        .presentationDetents([.medium, .large])
                }
        } content: {
            summary(goals: goals, done: done)
                .listRowInsets(inList ? .homeCard : nil)
        }
    }

    @ViewBuilder
    private func summary(goals: GoalsStore.Goals, done: Int) -> some View {
        let left = goals.weeklyGoal - done
        VStack(alignment: .leading, spacing: 0) {
            Text("\(Text(String(done)).font(.inter(.semibold, size: 20, relativeTo: .title3)).foregroundStyle(.inkStrong)) of \(String(goals.weeklyGoal)) questions and concepts")
                .font(.inter(.regular, size: 13, relativeTo: .footnote))
                .foregroundStyle(.cardBody)
                .monospacedDigit()
                .contentTransition(.numericText())
                .fixedSize(horizontal: false, vertical: true)
            Bar(value: Double(done) / Double(goals.weeklyGoal))
                .padding(.top, 8)
            Text(left > 0 ? "\(left) to go by Saturday." : "Weekly goal reached.")
                .font(.inter(.regular, size: 12, relativeTo: .caption))
                .foregroundStyle(.cardBody)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(icon: "lucide.calendar-days")
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 16, height: 16)
                        .foregroundStyle(.iconMuted)
                        .accessibilityHidden(true)
                    if let date = goals.interviewDate {
                        Text(GoalsStore.interviewLine(date, goals.bank))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minHeight: 32, alignment: .leading)
                    } else {
                        // The web's underlined text link, opening the same form.
                        Button(action: open) {
                            Text("Add your interview: role, bank and date")
                                .underline(color: .cardBorderHover)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                // index.css: buttons are 44 tall on phones and touch screens.
                                #if os(iOS)
                                .frame(minHeight: 44)
                                #endif
                        }
                        .buttonStyle(.borderless)
                        .tint(.ink)
                    }
                }
                // The plan dialog is the window's /progress?plan, so a link or the placement
                // test's "See your plan" opens it too.
                PlanLine(showsPlan: Bindable(router).showsPlan)
            }
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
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
        editing = true
    }

    /// Closing the form puts focus back on Edit goals, which opened it.
    private func close() {
        editing = false
        Task { @MainActor in editFocused = true }
    }

    /// A new role, bank, date or weekly goal rebuilds the plan from that role's test.
    private func save(_ next: GoalsStore.Goals, _ nextRole: String) {
        let was = goalsStore.goals
        let roleChanged = nextRole != roles.role
        roles.setRole(nextRole)
        (injectedPlanner ?? Plan.Builder.shared).saveGoals(was, next, nextRole, roleChanged: roleChanged, in: catalog)
        saves += 1
        close()
    }
}

// MARK: - The goals form

/// What the plan is tailored to (the role, which is the app's one role setting, and the bank), then
/// the date and the weekly goal, as a system form. On iPhone and iPad it sits in a navigation stack
/// titled "Edit goals" with Cancel and Save in its bar (⌘Return saves, Escape cancels); on the Mac
/// it is a columns form with Cancel and Save under it (Return saves, Escape cancels).
private struct GoalsForm: View {
    let onSave: (GoalsStore.Goals, String) -> Void
    let onCancel: () -> Void

    @Environment(GoalsStore.self) private var goalsStore
    @Environment(RoleStore.self) private var roles

    @State private var role = ""
    @State private var bank = ""
    @State private var date = ""
    @State private var weekly = GoalsStore.DEFAULT.weeklyGoal
    @State private var loaded = false
    @FocusState private var focus: Field?

    private enum Field: Hashable { case role, bank }

    var body: some View {
        #if os(macOS)
        VStack(alignment: .trailing, spacing: 20) {
            fields
                .formStyle(.columns)
            HStack(spacing: 8) {
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: submit)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440)
        .onAppear(perform: load)
        #else
        NavigationStack {
            fields
                .formStyle(.grouped)
                .navigationTitle("Edit goals")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", action: onCancel)
                            .keyboardShortcut(.cancelAction)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", action: submit)
                            .keyboardShortcut(.return, modifiers: .command)
                    }
                }
        }
        // The popover's size on iPad; a sheet sizes itself.
        .frame(idealWidth: 400, idealHeight: 440)
        .onAppear(perform: load)
        #endif
    }

    private var fields: some View {
        Form {
            Picker("Interviewing for", selection: $role) {
                ForEach(Curriculum.ROLES, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.menu)
            .focused($focus, equals: .role)
            LabeledContent {
                TextField("Bank", text: $bank, prompt: Text("e.g. Goldman Sachs"))
                    .labelsHidden()
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textContentType(.organizationName)
                    .multilineTextAlignment(.trailing)
                    #endif
                    .focused($focus, equals: .bank)
                    .onSubmit(submit)
                    .onChange(of: bank) { _, now in
                        if now.utf16.count > GoalsStore.MAX_BANK { bank = Progress.slice(now, GoalsStore.MAX_BANK) }
                    }
            } label: {
                Text("Bank")
                Text("Optional")
            }
            LabeledContent("Interview date") {
                InterviewDateField(date: $date)
            }
            Picker("Weekly goal", selection: $weekly) {
                ForEach(GoalsStore.WEEKLY_GOALS, id: \.self) { Text("\($0) a week").tag($0) }
            }
            .pickerStyle(.menu)
        }
    }

    /// The saved goals and role, once, as the form opens on its first field.
    private func load() {
        guard !loaded else { return }
        loaded = true
        role = roles.role
        bank = goalsStore.goals.bank
        date = goalsStore.goals.interviewDate ?? ""
        weekly = goalsStore.goals.weeklyGoal
        focus = .role
    }

    private func submit() {
        onSave(GoalsStore.Goals(interviewDate: date.isEmpty ? nil : date, bank: Utils.trim(bank), weeklyGoal: weekly), role)
    }
}

/// The web's `<input type="date">`, which may be empty (no interview yet), on the Welcome's day
/// helpers (`Welcome.day`, `Welcome.dayText`). Set, it is the system's compact date picker with a
/// clear button beside it; empty, the web's field with "mm/dd/yyyy", a button that starts it on today.
struct InterviewDateField: View {
    @Binding var date: String

    var body: some View {
        if let value = Welcome.day(date) {
            HStack(spacing: 4) {
                DatePicker(
                    "Interview date",
                    selection: Binding(get: { value }, set: { date = Welcome.dayText($0) }),
                    displayedComponents: .date
                )
                .datePickerStyle(.compact)
                .labelsHidden()
                // The quiet pill as an icon: 44 pt on iPhone and iPad.
                Button {
                    date = ""
                } label: {
                    Label("Clear interview date", icon: "lucide.x")
                }
                .labelStyle(.iconOnly)
                .pillButton(.quiet)
            }
        } else {
            Button {
                date = Welcome.dayText(Date(timeIntervalSince1970: Progress.now() / 1000))
            } label: {
                // The web's field: 14 pt Ink Strong on Surface in the Control Border box
                // (Dashboard.tsx:216-217).
                Text(verbatim: "mm/dd/yyyy")
                    .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                    .foregroundStyle(.inkStrong)
            }
            .outlineButton(.box, border: .controlBorder)
            // Named for what it does: the row's own label is already "Interview date", and two
            // elements with one name in a row leave VoiceOver, Voice Control and UI tests guessing
            // which is the button.
            .accessibilityLabel("Set interview date")
        }
    }
}

// MARK: - Mock interviews

struct MockSummary: View {
    let progress: Progress.State

    @Environment(Router.self) private var router

    init(progress: Progress.State) {
        self.progress = progress
    }

    var body: some View {
        let s = DashboardRules.summary(progress)
        Panel(title: "Mock interviews") {
            if let completed = s.completed {
                Text(completed)
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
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
                                .font(.inter(.regular, size: 12, relativeTo: .caption))
                                .foregroundStyle(.cardBody)
                            Text(latest.title)
                                .font(.inter(.medium, size: 13.5, relativeTo: .footnote))
                                .foregroundStyle(.inkStrong)
                                .padding(.top, 2)
                            Text("\(Text(latest.score).font(.inter(.semibold, size: 20, relativeTo: .title3)).foregroundStyle(.inkStrong))/10 average")
                                .font(.inter(.regular, size: 13, relativeTo: .footnote))
                                .foregroundStyle(.cardBody)
                                .monospacedDigit()
                                .padding(.top, 4)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.borderless)
                    #if os(iOS)
                    .hoverEffect(.highlight)
                    #endif
                    .padding(.horizontal, -8)
                } else {
                    Text(DashboardRules.MOCK_INTRO)
                        .font(.inter(.regular, size: 13, relativeTo: .footnote))
                        .foregroundStyle(.cardBody)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button {
                    router.open(s.ongoing.map { Route.mock(id: $0) } ?? .mockSetup())
                } label: {
                    HStack(spacing: 8) {
                        Text(s.button)
                        Image(icon: "lucide.arrow-right")
                            .font(.system(size: 13, weight: .medium))
                            .accessibilityHidden(true)
                    }
                    // The web's `font-medium text-ink-strong` on this one secondary pill. Both sit
                    // on the label, because `pillButton` sets the pill's own font and tint inside.
                    .fontWeight(.medium)
                    .foregroundStyle(.inkStrong)
                    .frame(maxWidth: .infinity)
                }
                .pillButton(.secondary)
                .controlSize(.large)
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
