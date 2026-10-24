import SwiftUI

// The welcome (src/components/Welcome.tsx): a landing moment before the app, once per launch, when
// a window opens on Progress. The shell (Platform/AppShell.swift) decides when it shows (W-01: no
// link, nothing restored mid-task, not seen this launch) and draws it over the app; this file is
// what it shows. A new student (no name or skip saved, and no progress, goals or role from earlier
// use, W-02) gets the landing, then a short setup, one question at a time: their name, the role
// they're preparing for and the interview date, then "You're set" (W-04 to W-14). Anyone who has
// used the app before gets a welcome back, by name if they gave one, with the role in Bankers'
// Green; the role and the name can be changed there, and someone who never picked a role is asked
// for it first (W-16 to W-20). Its own full screen on Page: the logo (and setup's count) at the
// top, the content anchored a little below in a 760 pt column, so nothing jumps between steps
// (W-03, W-05); each step slides 12 pt in from the side it comes from while fading, a crossfade
// under Reduce Motion (W-06).
//
// iPhone presentation, against the web at 375 px: the web is already one column at that width and
// nothing moves, hides or reorders. What adapts is the shell and the input around the same layout:
// - The welcome covers the tab bar, as the web's covers its top bar and menu: nothing else is
//   reachable until the student goes in.
// - The buttons pin to the bottom edge on every step, above the home indicator and the keyboard
//   (the web's sticky action bar, W-07, made constant as the design prototype draws it): Continue
//   stays in one place between steps and in reach with the name's keyboard up.
// - The role choices are the web's six bordered cards (its radios), the chosen one Brand Soft
//   with a Brand border and a checkmark; choosing one sets the role at once and taps a selection
//   haptic. The Mac's is the system radio group.
// - The date is the system's calendar shown inline (from today on), not the web's date input:
//   nothing is saved until the student picks a day, so Continue waits as on the web.
// - The name is the system TextField with standard modifiers in the web's 48 pt Control Border
//   box: `.roundedBorder` would come out under the 44 pt touch rule (P-35, won't change).
// - Back is an arrow alone up to 400 pt wide, as on the web, and reads "Back" to VoiceOver.
// - Enter goes on and Escape follows the web's rules on a hardware keyboard (W-17); focus starts
//   on each step's field, chosen role or main button (W-22).
// iPad and Mac follow Laptop L: the same column with the web's wider sizes (the clamp()s read the
// window's width) and the labelled Back. On iPad the role cards are two columns from 640 pt, as
// the web's.
//
// Native touches: the system calendar; the system keyboard's Continue on the name; a selection
// haptic on each role; the system's large pills, pinned in the system's bottom bar (its scroll
// edge effect, no band of its own) above the keyboard on every step, so Continue stays put
// between steps (the design prototype, a change from the web, logged in web-fixes).

/// What the shell shows over the app until the student goes in: setup for a new student, or the
/// welcome back.
struct WelcomeView: View {
    /// Goes into the app (marks the welcome seen for this launch); the shell passes it.
    let onEnter: () -> Void

    @Environment(LearnerStore.self) private var learner
    @Environment(RoleStore.self) private var roles

    /// Decided once, as the web's `useState(() => isNew(…))`: setup doesn't turn into a welcome
    /// back when its role step saves a role.
    @State private var firstRun: Bool?
    /// role.ts `roleChosen()` when the welcome back opens.
    @State private var asksRole = false
    /// The landing's Get started leads into setup; setup's first Back returns to it.
    @State private var started = false

    init(onEnter: @escaping () -> Void) {
        self.onEnter = onEnter
    }

    var body: some View {
        ZStack {
            Color.page.ignoresSafeArea()
            if let firstRun {
                if !firstRun {
                    WelcomeReturn(asksRole: asksRole, onEnter: onEnter)
                } else if started {
                    WelcomeSetup(onEnter: onEnter, onLeave: { started = false })
                } else {
                    WelcomeLanding(onStart: { started = true })
                }
            }
        }
        // A modal over the app: VoiceOver and the accessibility audit keep to the welcome, not the
        // app and its bars behind it.
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .onAppear {
            guard firstRun == nil else { return }
            firstRun = Welcome.isNew(name: learner.learner.name, declined: learner.learner.declined, saved: saved)
            asksRole = !roles.roleChosen
        }
    }

    /// The web's storage keys that hold something from earlier use: the progress file, the goals
    /// and the role.
    private var saved: Set<String> {
        var keys: Set<String> = []
        if FileManager.default.fileExists(atPath: ProgressStore.defaultURL.path(percentEncoded: false)) {
            keys.insert(Progress.KEY)
        }
        if StoreFiles.defaults.object(forKey: GoalsStore.KEY) != nil { keys.insert(GoalsStore.KEY) }
        if roles.roleChosen { keys.insert(RoleStore.KEY) }
        return keys
    }
}

// MARK: - Rules

/// The welcome's decisions and copy as plain values, so they can be tested (WelcomeViewTests).
enum Welcome {
    /// Setup's steps, in order. The three questions are counted; the finish isn't.
    enum Step: Int, CaseIterable, Sendable {
        case name, role, date, done
    }

    static let ASKED = 3
    /// A name longer than this (in characters as people see them) steps the greeting down.
    static let LONG_NAME = 12

    /// New means nothing saved yet: no name or skip, and no progress, goals or role from earlier
    /// use. `saved` holds the web's storage keys that have a value.
    static func isNew(name: String, declined: Bool, saved: Set<String>) -> Bool {
        if !name.isEmpty || declined { return false }
        return ![Progress.KEY, GoalsStore.KEY, RoleStore.KEY].contains { saved.contains($0) }
    }

    /// "Welcome back, Clemente.": the lead, the name but its last character, then the last
    /// character with the full stop, which stay together on one line.
    struct Greeting: Equatable, Sendable {
        var head: String
        var last: String
        /// A long name steps the size down.
        var long: Bool

        var text: String { head + last + "." }
        /// What never wraps apart.
        var kept: String { last + "." }
    }

    static func greeting(lead: String, name: String) -> Greeting {
        let letters = LearnerStore.graphemes(name)
        return Greeting(
            head: lead + (name.isEmpty ? "" : ", " + letters.dropLast().joined()),
            last: letters.last ?? "",
            long: letters.count > LONG_NAME
        )
    }

    /// The name field's limit: the first 24 characters as people see them (an emoji is one).
    static func limitName(_ text: String) -> String {
        String(text.prefix(LearnerStore.NAME_MAX))
    }

    /// Change name, or Add your name when there's none.
    static func nameButton(_ name: String) -> String {
        name.isEmpty ? "Add your name" : "Change name"
    }

    /// The finish's line: the role, and the interview when there is one ("Fri, Nov 20", with the
    /// year when it isn't this year's).
    static func doneLine(role: String, interviewDate: String?, now: Date = Date()) -> String {
        // A saved date that isn't one is left out (the web prints "Invalid Date").
        guard let interviewDate, let date = day(interviewDate) else { return "Preparing for \(role)." }
        let calendar = localCalendar()
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        return "Preparing for \(role). Interview on \(formatted(date, sameYear ? "EEE, MMM d" : "EEE, MMM d, y"))."
    }

    /// A `YYYY-MM-DD` date as local midnight; nil when it isn't shaped like one.
    static func day(_ text: String) -> Date? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), (1...31).contains(d)
        else { return nil }
        return localCalendar().date(from: DateComponents(year: y, month: m, day: d))
    }

    /// A day as `YYYY-MM-DD` where the student is (the date input's value).
    static func dayText(_ date: Date) -> String {
        formatted(date, "yyyy-MM-dd")
    }

    /// The date after a tap on the iOS calendar, which holds a set of days with at most the chosen
    /// one in it: the day just added (the later one, should there be two), or none when the chosen
    /// day was tapped again.
    static func pick(_ days: Set<DateComponents>, previous: String, calendar: Calendar = .current) -> String {
        let texts = Set(days.compactMap { calendar.date(from: $0).map(dayText) })
        return texts.subtracting([previous]).max() ?? (texts.isEmpty ? "" : previous)
    }

    /// CSS `clamp(low, preferred, high)`.
    static func clamp(_ low: CGFloat, _ preferred: CGFloat, _ high: CGFloat) -> CGFloat {
        min(max(low, preferred), high)
    }

    /// The date step done: the interview date saved as Progress saves it (a new date rebuilds the
    /// plan), then the name, or that it was skipped, kept from here on.
    @MainActor static func finishDate(
        _ date: String?,
        name: String,
        role: String,
        goals: GoalsStore,
        learner: LearnerStore,
        planner: Plan.Builder,
        in catalog: Catalog
    ) {
        var next = goals.goals
        next.interviewDate = date
        planner.saveGoals(goals.goals, next, role, in: catalog)
        learner.setLearner(LearnerStore.Learner(name: name, declined: name.isEmpty))
    }

    private static func localCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    private static func formatted(_ date: Date, _ format: String) -> String {
        let calendar = localCalendar()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}

// MARK: - The landing

/// A placeholder until the full landing page lands: its Get started leads into setup (W-04).
/// Escape does nothing here, so setup is never skipped by accident.
private struct WelcomeLanding: View {
    let onStart: () -> Void
    @FocusState private var focus: WelcomeFocus?

    var body: some View {
        WelcomeScreen {
            DisplayText(text: "Welcome to Wall Street Prep Interview Prep.")
        } actions: {
            StepActions {
                Button(action: onStart) { PillText(title: "Get started", kind: .big, arrow: true) }
                    .pillButton(.primary)
                    .keyboardShortcut(.defaultAction)
                    .focused($focus, equals: .main)
            }
        }
        .task { focus = .main }
    }
}

// MARK: - Setup

/// Name, role and interview date, one at a time, then the finish. Back keeps each answer (W-13);
/// the role is saved as it's chosen, the date and name when the date step is done (W-12).
private struct WelcomeSetup: View {
    let onEnter: () -> Void
    let onLeave: () -> Void

    @Environment(\.content) private var catalog
    @Environment(LearnerStore.self) private var learner
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goals
    /// RootView injects `Plan.Builder.shared` with the other stores; a preview without it falls
    /// back to the shared one (the same instance) rather than trapping.
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var at = 0
    /// The side the step came from: 1 forward, -1 back.
    @State private var from = 1
    /// The name given (or "" when skipped), kept through Back.
    @State private var name = ""
    @State private var draft = ""
    @State private var date = ""
    @FocusState private var focus: WelcomeFocus?

    private var step: Welcome.Step { Welcome.Step.allCases[at] }

    var body: some View {
        WelcomeScreen {
            StepCount(at: at)
        } content: {
            content.stepIn(at, from: from, reduceMotion: reduceMotion)
        } actions: {
            actions.stepIn(at, from: from, reduceMotion: reduceMotion)
        }
        .task(id: at) {
            switch step {
            case .name: focus = .name
            case .role: focus = .role(roles.role)
            case .date: focus = .date
            case .done: focus = .main
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .name: NameField(draft: $draft, focus: $focus, submit: saveName)
        case .role: RoleQuestion(focus: $focus)
        case .date: DateField(date: $date, focus: $focus)
        case .done:
            VStack(alignment: .leading, spacing: 0) {
                GreetingText(lead: "You’re set", name: name)
                Subline(text: Welcome.doneLine(role: roles.role, interviewDate: goals.goals.interviewDate))
                    .padding(.top, 24)
            }
        }
    }

    private var actions: some View {
        StepActions {
            switch step {
            case .name:
                Button(action: saveName) { PillText(title: "Continue", kind: .big) }
                    .pillButton(.primary)
                    .disabled(LearnerStore.cleanName(draft).isEmpty)
                Button {
                    name = ""
                    go(1)
                } label: {
                    PillText(title: "Skip", kind: .small)
                }
                .pillButton(.quiet)
            case .role:
                Button {
                    // Continuing keeps the role shown, even the default.
                    roles.setRole(roles.role)
                    go(1)
                } label: {
                    PillText(title: "Continue", kind: .big)
                }
                .pillButton(.primary)
                .keyboardShortcut(.defaultAction)
            case .date:
                Button { saveDate(date) } label: { PillText(title: "Continue", kind: .big) }
                    .pillButton(.primary)
                    .keyboardShortcut(.defaultAction)
                    .disabled(date.isEmpty)
                Button { saveDate(nil) } label: { PillText(title: "Not sure yet", kind: .small) }
                    .pillButton(.quiet)
            case .done:
                Button(action: onEnter) { PillText(title: "Go to Home", kind: .big, arrow: true) }
                    .pillButton(.primary)
                    .keyboardShortcut(.defaultAction)
                    .focused($focus, equals: .main)
            }
            BackButton { go(-1) }
                .layoutValue(key: PushedToEnd.self, value: true)
        }
    }

    private func saveName() {
        let clean = LearnerStore.cleanName(draft)
        guard !clean.isEmpty else { return }
        name = clean
        go(1)
    }

    private func saveDate(_ next: String?) {
        if let next, next.isEmpty { return }
        Welcome.finishDate(next, name: name, role: roles.role, goals: goals, learner: learner,
                           planner: injectedPlanner ?? .shared, in: catalog)
        go(1)
    }

    /// One step on or back; back from the first returns to the landing. Each step opens with its
    /// answer as saved or given so far.
    private func go(_ by: Int) {
        let next = at + by
        guard next >= 0 else { return onLeave() }
        if next == Welcome.Step.name.rawValue { draft = name }
        if next == Welcome.Step.date.rawValue { date = goals.goals.interviewDate ?? "" }
        from = by
        withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { at = next }
    }
}

// MARK: - Welcome back

/// Every later landing: a welcome back, by name if there is one, with the role it's set up for.
/// Enter goes in, and Escape too; the role and name can be changed here. Someone who never picked a
/// role is asked for it first, with no way past it (W-18).
private struct WelcomeReturn: View {
    enum Showing: Hashable {
        case greet, role, name
    }

    let onEnter: () -> Void

    @Environment(LearnerStore.self) private var learner
    @Environment(RoleStore.self) private var roles
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showing: Showing
    /// The change that was opened, so focus goes back to its button; none on arrival.
    @State private var from: Showing?
    @State private var draft = ""
    @FocusState private var focus: WelcomeFocus?

    init(asksRole: Bool, onEnter: @escaping () -> Void) {
        self.onEnter = onEnter
        _showing = State(initialValue: asksRole ? .role : .greet)
    }

    var body: some View {
        WelcomeScreen(onActions: showing == .greet) {
            content.stepIn(showing, from: showing == .greet ? -1 : 1, reduceMotion: reduceMotion)
        } actions: {
            actions.stepIn(showing, from: showing == .greet ? -1 : 1, reduceMotion: reduceMotion)
        }
        .escapeKey(escape)
        .task(id: showing) {
            switch showing {
            // On arrival Let's go takes focus; back from a change, the button that opened it.
            case .greet: focus = from == .role ? .changeRole : from == .name ? .changeName : .main
            case .role: focus = .role(roles.role)
            case .name: focus = .name
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch showing {
        case .role: RoleQuestion(focus: $focus)
        case .name: NameField(draft: $draft, focus: $focus, submit: saveName)
        case .greet:
            VStack(alignment: .leading, spacing: 0) {
                GreetingText(lead: "Welcome back", name: learner.learner.name)
                // The role in green, as it shows when chosen.
                Subline(preparingFor: roles.role)
                    .padding(.top, 24)
            }
        }
    }

    private var actions: some View {
        StepActions {
            switch showing {
            case .role:
                Button {
                    roles.setRole(roles.role)
                    back()
                } label: {
                    PillText(title: "Continue", kind: .big)
                }
                .pillButton(.primary)
                .keyboardShortcut(.defaultAction)
            case .name:
                Button(action: saveName) { PillText(title: "Continue", kind: .big) }
                    .pillButton(.primary)
                    .disabled(LearnerStore.cleanName(draft).isEmpty)
                // Escape is Cancel here too.
                Button(action: back) { PillText(title: "Cancel", kind: .small) }
                    .pillButton(.quiet)
                    .keyboardShortcut(.cancelAction)
            case .greet:
                Button(action: onEnter) { PillText(title: "Let’s go", kind: .big, arrow: true) }
                    .pillButton(.primary)
                    .keyboardShortcut(.defaultAction)
                    .focused($focus, equals: .main)
                // Outlined, so they read as buttons; together when a narrow screen wraps them.
                ChangeButtons {
                    Button { open(.role) } label: { PillText(title: "Change role", kind: .change) }
                        .pillButton(.secondary)
                        .focused($focus, equals: .changeRole)
                    Button { open(.name) } label: {
                        PillText(title: Welcome.nameButton(learner.learner.name), kind: .change)
                    }
                    .pillButton(.secondary)
                    .focused($focus, equals: .changeName)
                }
            }
        }
    }

    /// Escape: in from the greeting, back from a change of role; the first role question can't be
    /// skipped (the name's Cancel carries its own).
    private var escape: (() -> Void)? {
        switch showing {
        case .greet: return onEnter
        case .role: return from == nil ? nil : { back() }
        case .name: return nil
        }
    }

    private func open(_ next: Showing) {
        if next == .name { draft = learner.learner.name }
        from = next
        withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { showing = next }
    }

    private func back() {
        withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { showing = .greet }
    }

    private func saveName() {
        let clean = LearnerStore.cleanName(draft)
        guard !clean.isEmpty else { return }
        learner.setLearner(LearnerStore.Learner(name: clean, declined: false))
        onEnter()
    }
}

// MARK: - The steps

/// The name, asked by setup and by Change name on the welcome back: the full name as typed, up to
/// 24 characters as people count them; saved trimmed with repeated spaces collapsed (W-08, W-09).
private struct NameField: View {
    @Binding var draft: String
    var focus: FocusState<WelcomeFocus?>.Binding
    let submit: () -> Void

    private let hint = "Saved on this device only. You can change it here on the welcome screen next time."

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            QuestionHeading(text: "What should we call you?")
            TextField("", text: $draft)
                .textFieldStyle(.plain)
                .font(.inter(.regular, size: 18, relativeTo: .title3))
                .foregroundStyle(.inkStrong)
                .autocorrectionDisabled()
                #if os(iOS)
                .textContentType(.givenName)
                #endif
                .submitLabel(.continue)
                .onSubmit(submit)
                .focused(focus, equals: .name)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                // The column's width, as the hint under it, so the two line up (onboarding shots).
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(RoundedRectangle(cornerRadius: 8).fill(.surface))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.controlBorder, lineWidth: 1))
                .accessibilityLabel("What should we call you?")
                .accessibilityHint(hint)
                .padding(.top, 32)
                .onChange(of: draft) { _, next in
                    let cut = Welcome.limitName(next)
                    if cut != next { draft = cut }
                }
            Text(verbatim: hint)
                .font(.inter(.regular, size: 13, relativeTo: .footnote))
                .foregroundStyle(.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
                .accessibilityHidden(true)
        }
    }
}

/// The role, the same setting as the "Preparing for" picker: choosing one sets it (W-10).
private struct RoleQuestion: View {
    var focus: FocusState<WelcomeFocus?>.Binding

    @Environment(RoleStore.self) private var roles
    @Environment(\.welcomeSize) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            QuestionHeading(text: "What are you preparing for?")
            Subline(text: "It shapes your question list and your level. You can change it any time.")
                .padding(.top, 16)
            RoleList(focus: focus)
                .frame(maxWidth: 560, alignment: .leading)
                .padding(.top, size.width >= 640 ? 32 : 24)
                .sensoryFeedback(.selection, trigger: roles.role)
        }
    }
}

/// The six roles, one tap each. On iOS, the web's six bordered cards (Welcome.tsx:347-352): one
/// column 6 pt apart on a phone (`gap-1.5`), two columns 8 pt apart from 640 pt wide
/// (`sm:grid-cols-2 sm:gap-2`), one again at accessibility text sizes. The columns follow the
/// welcome's width, never a tap. Plain buttons in a lazy grid, so the welcome's scroll view holds
/// them at their own height (a `List` here would need measuring). On the Mac, the system's radio
/// group.
private struct RoleList: View {
    var focus: FocusState<WelcomeFocus?>.Binding

    @Environment(RoleStore.self) private var roles
    @Environment(\.welcomeSize) private var size
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        #if os(iOS)
        let wide = size.width >= 640
        let gap: CGFloat = wide ? 8 : 6
        let columns = wide && !typeSize.isAccessibilitySize ? 2 : 1
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gap), count: columns), spacing: gap) {
            ForEach(Curriculum.ROLES, id: \.self) { role in
                row(role)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("What are you preparing for?")
        #else
        Picker(
            "What are you preparing for?",
            selection: Binding(get: { roles.role }, set: { roles.setRole($0) })
        ) {
            ForEach(Curriculum.ROLES, id: \.self) { role in
                Text(verbatim: role)
                    .font(.inter(.regular, size: 15, relativeTo: .body))
                    .foregroundStyle(.ink)
                    .tag(role)
            }
        }
        .labelsHidden()
        .pickerStyle(.radioGroup)
        .focused(focus, equals: .role(roles.role))
        #endif
    }

    #if os(iOS)
    /// One role: its own card, filled Brand Soft with a Bankers' Green border and name when chosen
    /// (`border-brand bg-brand-soft text-brand`, Welcome.tsx:352-371). The weight and the check's
    /// room never change, so choosing a role never rewraps its name.
    private func row(_ role: String) -> some View {
        let chosen = role == roles.role
        return Button {
            roles.setRole(role)
        } label: {
            HStack(spacing: 12) {
                Text(verbatim: role)
                    .font(.inter(.regular, size: 15, relativeTo: .body))
                    .foregroundStyle(chosen ? Color.brand : Color.ink)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(icon: "lucide.check")
                    .fontWeight(.semibold)
                    .foregroundStyle(.brand)
                    .opacity(chosen ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            // Both cards in a row take the taller one's height.
            .frame(minHeight: 44, maxHeight: .infinity)
            .background(chosen ? Color.brandSoft : Color.surface, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(chosen ? Color.brand : Color.cardBorder))
            .contentShape(.rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .focused(focus, equals: .role(role))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
    #endif
}

/// The interview date, the same one Home counts down to, from today on; optional (W-11). The
/// system's calendar, shown inline, writes only the student's own pick, so Continue waits for it as
/// the web's empty input does. On iOS it is the multiple-date calendar keeping one day, the one
/// system calendar with nothing chosen until a tap (tapping the chosen day clears it). The Mac has
/// no such calendar: its calendar always shows a day (today until the student picks one) and
/// records only a change, so while nothing is chosen a "Today" link under it picks today in one
/// click; the month arrows only browse.
private struct DateField: View {
    @Binding var date: String
    var focus: FocusState<WelcomeFocus?>.Binding
    @Environment(\.calendar) private var calendar

    private let explainer = "Home counts down to it, and the placement test plans your weeks around it."

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            QuestionHeading(text: "When is your interview?")
            Subline(text: explainer)
                .padding(.top, 16)
            picker
                .padding(.top, 32)
        }
    }

    private var picker: some View {
        let today = calendar.startOfDay(for: Date(timeIntervalSince1970: Progress.now() / 1000))
        #if os(iOS)
        let days = Binding(
            get: { Set(Welcome.day(date).map { [calendar.dateComponents([.calendar, .era, .year, .month, .day], from: $0)] } ?? []) },
            set: { date = Welcome.pick($0, previous: date, calendar: calendar) })
        return MultiDatePicker("When is your interview?", selection: days, in: today...)
            .labelsHidden()
            // The prototype's calendar card (Surface, Card Border, 20 pt corners): the system
            // calendar's own inset reads as part of the card instead of a shifted column.
            .padding(8)
            .background(.surface, in: RoundedRectangle(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.cardBorder) }
            .frame(maxWidth: 400)
            .focused(focus, equals: .date)
            .accessibilityHint(explainer)
        #else
        return VStack(alignment: .leading, spacing: 8) {
            DatePicker(
                "When is your interview?",
                selection: Binding(get: { Welcome.day(date) ?? today }, set: { date = Welcome.dayText($0) }),
                in: today...,
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .labelsHidden()
            .focused(focus, equals: .date)
            .accessibilityHint(explainer)
            // The calendar shows today already chosen, so clicking it changes nothing.
            if date.isEmpty {
                Button("Today") { date = Welcome.dayText(today) }
                    .buttonStyle(.link)
            }
        }
        .frame(maxWidth: 400, alignment: .leading)
        #endif
    }
}

// MARK: - The frame

/// What can hold focus on the welcome.
private enum WelcomeFocus: Hashable {
    case main, name, date, role(String), changeRole, changeName
}

extension EnvironmentValues {
    /// The welcome's own size, for the web's clamp()s and its 640 px (`sm`) and 400 px rules.
    @Entry var welcomeSize: CGSize = .zero
}

/// The welcome's own full screen: the logo (and setup's count) at the top, the content anchored a
/// little below so it stays put as the steps change, and the buttons pinned to the bottom on every
/// step (the design prototype), so the main action stays in one place, in reach, between steps.
/// One calm fade in, none under Reduce Motion.
private struct WelcomeScreen<Aside: View, Content: View, Actions: View>: View {
    private let aside: Aside
    private let content: Content
    private let actions: Actions
    /// A short step sits on its buttons, the logo alone at the top, instead of hanging under the
    /// logo over an empty middle (owner, 2026-10-23, on the welcome back: "reduce the space").
    private let onActions: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var size = CGSize.zero
    @State private var bottomInset: CGFloat = 0
    /// The buttons' bar, which the page's room ends at.
    @State private var barHeight: CGFloat = 0
    @State private var shown = false

    init(
        onActions: Bool = false,
        @ViewBuilder aside: () -> Aside, @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions
    ) {
        self.onActions = onActions
        self.aside = aside()
        self.content = content()
        self.actions = actions()
    }

    var body: some View {
        let wide = size.width >= 640
        let gutter: CGFloat = wide ? 32 : 16
        // The web's pt-7, mt-[clamp(32px,12vh,152px)], pb-8.
        // The height with the bottom inset added back: the keyboard is part of that inset, so the
        // name step's heading keeps the other steps' drop with the keyboard up (onboarding shots:
        // it sat 80 px higher), while a shorter window still lowers it.
        // At accessibility sizes the step starts 32 under the logo, so more of it shows above the
        // pinned buttons; the rest scrolls clear of them (the bar insets the scroll content).
        let drop = typeSize.isAccessibilitySize ? 32 : Welcome.clamp(32, (size.height + bottomInset) * 0.12, 152)
        // At accessibility sizes a step is tall anyway, so it starts under the logo and scrolls.
        let low = onActions && !typeSize.isAccessibilitySize
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 16) {
                    Logo(height: wide ? 28 : 24)
                    Spacer(minLength: 0)
                    aside
                }
                .frame(minHeight: 44)
                if low { Spacer(minLength: drop) }
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, low ? 0 : drop)
                // A tall window (iPad, Mac) centres the step instead: set on its buttons it sat at
                // the foot of an empty screen.
                if low && wide { Spacer(minLength: 0) }
            }
            .padding(.top, 28)
            .padding(.bottom, 32)
            .frame(maxWidth: 760, alignment: .leading)
            .padding(.horizontal, gutter)
            .frame(maxWidth: .infinity)
            // As tall as the room above the buttons, so the spacer can set the step on them.
            .frame(minHeight: low ? max(0, size.height - barHeight) : 0, alignment: .top)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        // The system's bottom bar: the step scrolls under it with the scroll edge effect.
        .safeAreaBar(edge: .bottom, spacing: 0) {
            actions
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 16)
                // pb-[max(1rem, safe-area)]: the home indicator's room counts toward it.
                .padding(.bottom, max(16 - bottomInset, 0))
                .frame(maxWidth: 760, alignment: .leading)
                .padding(.horizontal, gutter)
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
        }
        .opacity(shown ? 1 : 0)
        .background(.page)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
        .environment(\.welcomeSize, size)
        .onAppear {
            if reduceMotion {
                shown = true
            } else {
                withAnimation(Motion.disclosure) { shown = true }
            }
        }
    }
}

extension WelcomeScreen where Aside == EmptyView {
    init(onActions: Bool = false, @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions) {
        self.init(onActions: onActions, aside: { EmptyView() }, content: content, actions: actions)
    }
}

/// A quiet count in the top bar, so nothing moves when it goes: three short bars, green up to the
/// current step, and "N of 3"; invisible on the finish (W-05).
private struct StepCount: View {
    let at: Int
    @Environment(\.welcomeSize) private var size

    var body: some View {
        let counted = at < Welcome.ASKED
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(0..<Welcome.ASKED, id: \.self) { i in
                    Capsule()
                        .fill(i <= at ? Color.meter : Color.ink.opacity(0.1))
                        .frame(width: size.width >= 640 ? 24 : 16, height: 6)
                }
            }
            .motion(Motion.feedback, value: at)
            .accessibilityHidden(true)
            Text(verbatim: "\(min(at + 1, Welcome.ASKED)) of \(Welcome.ASKED)")
                .font(.inter(.regular, size: 13, relativeTo: .footnote))
                .foregroundStyle(.muted)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
        }
        .opacity(counted ? 1 : 0)
        .accessibilityHidden(!counted)
    }
}

/// The buttons under a step: the main action first, always in the same place, then the quiet
/// option, then Back at the row's end; they wrap on a narrow screen (W-07).
private struct StepActions<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.welcomeSize) private var size

    var body: some View {
        // The web's 48 pt pills: the system's large buttons.
        WrapRow(spacing: size.width >= 640 ? 12 : 8) { content }
            .controlSize(.large)
    }
}

/// Change role and Change name: kept together, wrapping only when even the pair doesn't fit.
private struct ChangeButtons<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.welcomeSize) private var size

    var body: some View {
        WrapRow(spacing: size.width >= 640 ? 12 : 8) { content }
    }
}

/// Back: an arrow and "Back", the arrow alone up to 400 pt wide (it still reads "Back").
private struct BackButton: View {
    let action: () -> Void
    @Environment(\.welcomeSize) private var size
    /// The arrow grows with the text it sits beside.
    @ScaledMetric(relativeTo: .body) private var arrowSize: CGFloat = 14

    var body: some View {
        let narrow = size.width <= 400
        Button(action: action) {
            HStack(spacing: 6) {
                Image(icon: "lucide.arrow-left")
                    .font(.system(size: arrowSize, weight: .medium))
                    .accessibilityHidden(true)
                if !narrow { Text(verbatim: "Back") }
            }
            .font(.inter(.regular, size: 15, relativeTo: .body))
        }
        .pillButton(.quiet)
        .accessibilityLabel("Back")
    }
}

/// A pill's label at the welcome's 15 pt (medium for the main action), with its arrow.
private struct PillText: View {
    enum Kind {
        /// The main action: medium.
        case big
        /// The quiet ones beside it (Skip, Not sure yet, Cancel).
        case small
        /// Change role and Change name, outlined.
        case change
    }

    let title: String
    let kind: Kind
    var arrow = false
    /// The arrow grows with the text it sits beside.
    @ScaledMetric(relativeTo: .body) private var arrowSize: CGFloat = 14

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: title)
            if arrow {
                Image(icon: "lucide.arrow-right")
                    .font(.system(size: arrowSize, weight: .medium))
                    .accessibilityHidden(true)
            }
        }
        .font(.inter(kind == .big ? .medium : .regular, size: 15, relativeTo: .body))
    }
}

// MARK: - Type

/// Display, for the welcome itself: clamp(52px, 9vw, 96px), a long name's clamp(40px, 7vw, 80px).
private struct DisplayText: View {
    let text: String
    var long = false
    @Environment(\.welcomeSize) private var size
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let web = long ? Welcome.clamp(40, size.width * 0.07, 80) : Welcome.clamp(52, size.width * 0.09, 96)
        Text(verbatim: text)
            .font(.inter(.semibold, size: web, relativeTo: .largeTitle))
            // `leading-[1.02]`: Inter's own leading is about 1.21. At accessibility sizes the
            // tight leading cut the glyphs' tops and tails (the audit's "Text clipped"): Inter's own.
            .lineHeight(.multiple(factor: typeSize.isAccessibilitySize ? 1.21 : 1.02))
            .tracking(-0.04 * web)
            .foregroundStyle(.inkStrong)
            // A long single-word name can still be wider than the column: shrink rather than clip.
            // Never at accessibility sizes, where the shrink would undo the reader's size (the
            // audit's "partially unsupported"); there the heading wraps at full size.
            .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : 0.5)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            // Already display size: it grows with the reader's size up to xxxLarge (about 61 pt on
            // a phone) and holds there, never smaller a step up, so its longest word ("Interview")
            // stays whole at every accessibility size (P-70).
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// "Welcome back, Clemente.": a long name steps the size down, and the full stop stays with the
/// name's last letter, so it never sits alone on a line (W-15).
private struct GreetingText: View {
    let lead: String
    let name: String

    var body: some View {
        let greeting = Welcome.greeting(lead: lead, name: name)
        // A word joiner keeps the last letter and the full stop together.
        DisplayText(text: greeting.head + greeting.last + "\u{2060}.", long: greeting.long)
            .accessibilityLabel(greeting.text)
    }
}

/// A setup question: clamp(34px, 5vw, 56px), semibold.
private struct QuestionHeading: View {
    let text: String
    @Environment(\.welcomeSize) private var size

    var body: some View {
        let points = Welcome.clamp(34, size.width * 0.05, 56)
        Text(verbatim: text)
            .font(.inter(.semibold, size: points, relativeTo: .largeTitle))
            // `leading-[1.08]`.
            .lineHeight(.multiple(factor: 1.08))
            .tracking(-0.035 * points)
            .foregroundStyle(.inkStrong)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The line under a heading: clamp(18px, 2vw, 22px) in Card Body, at most 34 characters wide.
private struct Subline: View {
    private let text: String
    private let role: String?

    @Environment(\.welcomeSize) private var size
    @Environment(\.dynamicTypeSize) private var typeSize

    init(text: String) {
        self.text = text
        role = nil
    }

    /// "Preparing for <role>.", the role in Bankers' Green.
    init(preparingFor role: String) {
        text = "Preparing for \(role)."
        self.role = role
    }

    var body: some View {
        let points = Welcome.clamp(18, size.width * 0.02, 22)
        line(points)
            .font(.inter(.regular, size: points, relativeTo: .title3))
            .foregroundStyle(.cardBody)
            .lineSpacing(points * (1.375 - 1.21))
            .fixedSize(horizontal: false, vertical: true)
            // 34ch; at accessibility sizes the line takes the column instead.
            .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : points * 20.4, alignment: .leading)
    }

    private func line(_ points: CGFloat) -> Text {
        guard let role else { return Text(verbatim: text) }
        let chosen = Text(verbatim: role).font(.inter(.medium, size: points, relativeTo: .title3)).foregroundStyle(.brand)
        return Text("Preparing for \(chosen).")
    }
}

// MARK: - Layout and helpers

/// Marks the subview a `WrapRow` pushes to the end of its line (the web's `ml-auto`).
private struct PushedToEnd: LayoutValueKey {
    static let defaultValue = false
}

/// The web's `flex flex-wrap items-center gap-*`: subviews in a row, onto the next line when the
/// row is full, each line centred vertically.
private struct WrapRow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = lines(proposal.width ?? .infinity, subviews)
        let used = rows.map { row in
            row.reduce(0) { $0 + $1.size.width } + spacing * CGFloat(max(row.count - 1, 0))
        }.max() ?? 0
        let height = rows.reduce(0) { $0 + ($1.map { $0.size.height }.max() ?? 0) }
            + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? used, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(bounds.width, subviews) {
            let height = line.map { $0.size.height }.max() ?? 0
            var x = bounds.minX
            for (n, item) in line.enumerated() {
                if n == line.count - 1, subviews[item.index][PushedToEnd.self] {
                    x = max(x, bounds.maxX - item.size.width)
                }
                subviews[item.index].place(
                    at: CGPoint(x: x, y: y + (height - item.size.height) / 2),
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + spacing
            }
            y += height + spacing
        }
    }

    private func lines(_ width: CGFloat, _ subviews: Subviews) -> [[(index: Int, size: CGSize)]] {
        var lines: [[(index: Int, size: CGSize)]] = [[]]
        var x: CGFloat = 0
        for index in subviews.indices {
            var size = subviews[index].sizeThatFits(.unspecified)
            if size.width > width {
                size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil))
                size.width = min(size.width, width)
            }
            if !lines[lines.count - 1].isEmpty, x + spacing + size.width > width {
                lines.append([])
                x = 0
            }
            x += (lines[lines.count - 1].isEmpty ? 0 : spacing) + size.width
            lines[lines.count - 1].append((index: index, size: size))
        }
        return lines.filter { !$0.isEmpty }
    }
}

private extension View {
    /// Each step slides in from the side it comes from (a calm 12 pt) while fading; the step it
    /// replaces goes at once. Under Reduce Motion it only fades.
    func stepIn(_ key: some Hashable, from: Int, reduceMotion: Bool) -> some View {
        id(key).transition(.asymmetric(
            insertion: reduceMotion ? .opacity : .opacity.combined(with: .offset(x: CGFloat(from) * 12)),
            removal: .identity
        ))
    }

    /// Escape on a hardware keyboard runs `action`; nil leaves Escape alone.
    func escapeKey(_ action: (() -> Void)?) -> some View {
        background {
            if let action {
                Button("", action: action)
                    .keyboardShortcut(.cancelAction)
                    .opacity(0)
                    .frame(width: 0, height: 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

// MARK: - Previews

/// In-memory stores, one of each, so the planner saves into the goals the screen reads.
@MainActor private func previewStores(_ view: some View) -> some View {
    let progress = ProgressStore(fileURL: nil)
    let goals = GoalsStore(defaults: nil)
    return view
        .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
        .environment(LearnerStore(defaults: nil))
        .environment(RoleStore(defaults: nil))
        .environment(goals)
        .environment(progress)
        .environment(Plan.Builder(progress: progress, goals: goals, client: .shared))
}

#Preview("Welcome back") {
    previewStores(WelcomeView(onEnter: {}))
}

#Preview("Setup") {
    previewStores(WelcomeSetup(onEnter: {}, onLeave: {}))
}
