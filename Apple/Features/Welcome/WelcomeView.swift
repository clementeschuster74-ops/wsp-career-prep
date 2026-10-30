import SwiftUI

// The welcome (src/components/Welcome.tsx): a landing moment before the app, once per launch, when
// a window opens on Progress. The shell (Platform/AppShell.swift) decides when it shows (W-01: no
// link, nothing restored mid-task, not seen this launch) and draws it over the app; this file is
// what it shows. A new student (no name or skip saved, and no progress, goals or role from earlier
// use, W-02) gets the landing, then a short setup, one question at a time: their name, the role
// they're preparing for and the interview date, then "You're set" (W-04 to W-14). Anyone who has
// used the app before gets a welcome back, by name if they gave one; the name and the role can be
// changed there, and someone who never picked a role is asked for it first (W-16 to W-20).
//
// The "term sheet" (the 2026-10-29 redesign, Figma "Redesign · Welcome"): one Surface card holds
// the three terms, Prepared for, Role and Interview, and every screen is that card in a different
// state. A term waits empty and dimmed, is answered with a Prep Cyan label and a 2 pt rule, and
// locks to an ink value over a hairline. The landing and the finish anchor the heading and the
// card low above the main action; the questions lift the card to the top under a navigation row
// (Back, and Skip or Not sure yet), with the keyboard or the six roles or the calendar opening
// inside it. The finish draws a Prep Cyan swash under the card. A welcome back is the signed card
// under "Welcome back", its name and role rows opening their editors in place.
//
// iPhone presentation, against the web at 375 px:
// - The welcome covers the tab bar, as the web's covers its top bar and menu: nothing else is
//   reachable until the student goes in.
// - The main action pins to the bottom edge on every step, above the home indicator and the
//   keyboard (the web's sticky action bar, W-07), in the system's bottom bar (its scroll edge
//   effect, no band of its own), so Continue stays put between steps.
// - The role is a row of the card choosing among the web's six roles; choosing one sets the role at
//   once and taps a selection haptic. The Mac's choices are the same rows.
// - The date is the system's calendar shown inline (from today on), not the web's date input:
//   nothing is saved until the student picks a day, so Continue waits as on the web.
// - The name is the system TextField, its caret Prep Cyan, limited to 24 characters.
// - Enter goes on and Escape follows the web's rules on a hardware keyboard (W-17); focus starts
//   on each step's field, chosen role or main button (W-22).
// Motion (the spec beside the frames): the card rises 24 pt and fades in a beat after the heading,
// slides to the top as setup starts, each locked term thins its rule left to right, the roles and
// the calendar open inside the card, and the swash draws over 480 ms; a selection haptic on each
// lock and a success haptic on signing. Under Reduce Motion every move is a 150 ms crossfade and
// the swash appears whole.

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

    init(onEnter: @escaping () -> Void) {
        self.onEnter = onEnter
    }

    var body: some View {
        ZStack {
            Color.page.ignoresSafeArea()
            if let firstRun {
                if firstRun {
                    WelcomeSetup(onEnter: onEnter)
                } else {
                    WelcomeReturn(asksRole: asksRole, onEnter: onEnter)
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

    /// A term on the card: waiting (dimmed), being answered (Prep Cyan label, 2 pt rule) or
    /// locked (ink over a hairline).
    enum Term: Sendable {
        case empty, active, done
    }

    /// The three terms' states, top to bottom.
    struct Terms: Equatable, Sendable {
        var name: Term
        var role: Term
        var date: Term
    }

    /// The card in each setup step (nil is the landing): the answered terms lock, the asked one
    /// lights up, the rest wait. A skipped name never locks.
    static func terms(at step: Step?, named: Bool) -> Terms {
        let name: Term = named ? .done : .empty
        switch step {
        case nil: return Terms(name: .empty, role: .empty, date: .empty)
        case .name: return Terms(name: .active, role: .empty, date: .empty)
        case .role: return Terms(name: name, role: .active, date: .empty)
        case .date: return Terms(name: name, role: .done, date: .active)
        case .done: return Terms(name: name, role: .done, date: .done)
        }
    }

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

    /// Change name, or Add your name when there's none: what VoiceOver calls the name's row.
    static func nameButton(_ name: String) -> String {
        name.isEmpty ? "Add your name" : "Change name"
    }

    /// The interview as the card shows it ("Fri, Nov 20", with the year when it isn't this
    /// year's); nil for no date, or a saved one that isn't one (the web prints "Invalid Date").
    static func interviewText(_ interviewDate: String?, now: Date = Date()) -> String? {
        guard let interviewDate, let date = day(interviewDate) else { return nil }
        let calendar = localCalendar()
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        return formatted(date, sameYear ? "EEE, MMM d" : "EEE, MMM d, y")
    }

    /// The finish in words, which VoiceOver reads for the signed card: the role, and the interview
    /// when there is one.
    static func doneLine(role: String, interviewDate: String?, now: Date = Date()) -> String {
        guard let when = interviewText(interviewDate, now: now) else { return "Preparing for \(role)." }
        return "Preparing for \(role). Interview on \(when)."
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

// MARK: - Setup

/// The landing, then name, role and interview date one at a time, then the finish. Back keeps each
/// answer (W-13); the role is saved as it's chosen, the date and name when the date step is done
/// (W-12). Escape does nothing on the landing, so setup is never skipped by accident.
private struct WelcomeSetup: View {
    let onEnter: () -> Void

    @Environment(\.content) private var catalog
    @Environment(LearnerStore.self) private var learner
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goals
    /// RootView injects `Plan.Builder.shared` with the other stores; a preview without it falls
    /// back to the shared one (the same instance) rather than trapping.
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The landing's Get started leads into setup; setup's first Back returns to it.
    @State private var started = false
    @State private var at = 0
    /// The name given (or "" when skipped), kept through Back.
    @State private var name = ""
    @State private var draft = ""
    @State private var date = ""
    /// The swash, drawn once the finish has settled.
    @State private var signed = false
    @FocusState private var focus: WelcomeFocus?

    /// nil on the landing.
    private var current: Welcome.Step? { started ? Welcome.Step.allCases[at] : nil }
    /// The landing and the finish sit low with their heading; the questions lift the card.
    private var anchored: Bool { current == nil || current == .done }

    var body: some View {
        let terms = Welcome.terms(at: current, named: !name.isEmpty)
        WelcomeStage(anchored: anchored) {
            topBar
        } heading: {
            if current == .done {
                GreetingText(lead: "You’re set", name: name)
            } else {
                DisplayText(text: "Welcome to Wall Street Prep Interview Prep.")
            }
        } sheet: {
            TermSheet {
                NameLine(state: terms.name, shown: name, draft: $draft, focus: $focus, submit: saveName)
                TermRow(
                    label: "Role", value: terms.role == .empty ? .placeholder("Your role") : .text(roles.role),
                    state: terms.role
                )
                if current == .role { RoleChoices(focus: $focus) }
                TermRow(
                    label: "Interview", value: interviewValue, state: terms.date, rule: current == .done
                )
                if current == .date { DateCalendar(date: $date, focus: $focus) }
                if current == .done { Signature(drawn: signed) }
            }
            // The landing's card is a preview of the setup, not yet something to read or touch; the
            // signed card reads as the finish in words, one element.
            .accessibilityHidden(current == nil)
            .accessibilityElement(children: current == .done ? .ignore : .contain)
            .accessibilityLabel(current == .done ? signedSummary : "")
        } actions: {
            actions
        }
        .task(id: current) {
            switch current {
            case nil: focus = .main
            case .name: focus = .name
            case .role: focus = .role(roles.role)
            case .date: focus = .date
            case .done: focus = .main
            }
        }
        .task(id: current) {
            guard current == .done else {
                signed = false
                return
            }
            // A beat after the finish arrives, the swash signs the card.
            try? await Task.sleep(for: .milliseconds(250))
            signed = true
        }
        // A selection haptic on each lock, a success haptic on signing; Back is silent.
        .sensoryFeedback(trigger: at) { old, new in
            guard started, new > old else { return nil }
            return new == Welcome.Step.done.rawValue ? .success : .selection
        }
    }

    /// "Prepared for John. Preparing for Private Equity. Interview on Sat, Oct 31."
    private var signedSummary: String {
        let line = Welcome.doneLine(role: roles.role, interviewDate: goals.goals.interviewDate)
        return name.isEmpty ? line : "Prepared for \(name). \(line)"
    }

    private var interviewValue: TermRow.Value {
        switch current {
        case .date: date.isEmpty ? .placeholder("Your date") : .text(Welcome.interviewText(date) ?? "")
        case .done: .text(Welcome.interviewText(goals.goals.interviewDate) ?? "Not set")
        default: .placeholder("Your date")
        }
    }

    @ViewBuilder private var topBar: some View {
        if anchored {
            LogoBar().transition(.opacity)
        } else {
            WelcomeNav(back: { go(-1) }) {
                switch current {
                case .name:
                    Button { skip() } label: { Text(verbatim: "Skip") }.pillButton(.tertiary)
                case .date:
                    Button { saveDate(nil) } label: { Text(verbatim: "Not sure yet") }.pillButton(.tertiary)
                default:
                    EmptyView()
                }
            }
            .transition(.opacity)
        }
    }

    @ViewBuilder private var actions: some View {
        switch current {
        case nil:
            MainPill(title: "Get started", action: start).focused($focus, equals: .main)
        case .name:
            MainPill(title: "Continue", enabled: !LearnerStore.cleanName(draft).isEmpty, action: saveName)
        case .role:
            MainPill(title: "Continue") {
                // Continuing keeps the role shown, even the default.
                roles.setRole(roles.role)
                go(1)
            }
            .keyboardShortcut(.defaultAction)
        case .date:
            MainPill(title: "Continue", enabled: !date.isEmpty) { saveDate(date) }
                .keyboardShortcut(.defaultAction)
        case .done:
            MainPill(title: "Go to Home", action: onEnter)
                .keyboardShortcut(.defaultAction)
                .focused($focus, equals: .main)
        }
    }

    private func start() {
        move { started = true }
    }

    private func skip() {
        name = ""
        go(1)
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
        guard next >= 0 else { return move { started = false } }
        if next == Welcome.Step.name.rawValue { draft = name }
        if next == Welcome.Step.date.rawValue { date = goals.goals.interviewDate ?? "" }
        move { at = next }
    }

    /// The card moves over the navigation spring, or crossfades under Reduce Motion.
    private func move(_ change: () -> Void) {
        withAnimation(SheetMotion.resolved(Motion.navigation, reduceMotion), change)
    }
}

// MARK: - Welcome back

/// Every later landing: a welcome back, by name if there is one, over the signed card. Enter goes
/// in, and Escape too; the name's row and the role's row open their editors in place. Someone who
/// never picked a role is asked for it first, with no way past it (W-18).
private struct WelcomeReturn: View {
    enum Showing: Hashable {
        case greet, role, name
    }

    let onEnter: () -> Void

    @Environment(LearnerStore.self) private var learner
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goals
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showing: Showing
    /// The change that was opened, so focus goes back to its row; none on arrival.
    @State private var from: Showing?
    @State private var draft = ""
    @FocusState private var focus: WelcomeFocus?

    init(asksRole: Bool, onEnter: @escaping () -> Void) {
        self.onEnter = onEnter
        _showing = State(initialValue: asksRole ? .role : .greet)
    }

    var body: some View {
        let name = learner.learner.name
        WelcomeStage(anchored: showing == .greet) {
            topBar
        } heading: {
            GreetingText(lead: "Welcome back", name: name)
        } sheet: {
            TermSheet {
                if showing == .name {
                    NameLine(state: .active, shown: name, draft: $draft, focus: $focus, submit: saveName)
                } else {
                    row(
                        label: "Prepared for", value: name.isEmpty ? .prompt("Add your name") : .text(name),
                        opens: .name, accessibility: Welcome.nameButton(name), focusID: .changeName)
                }
                row(
                    label: "Role", value: .text(roles.role), state: showing == .role ? .active : .done,
                    opens: .role, accessibility: "Change role", focusID: .changeRole)
                if showing == .role { RoleChoices(focus: $focus) }
                TermRow(
                    label: "Interview",
                    value: .text(Welcome.interviewText(goals.goals.interviewDate) ?? "Not set"),
                    state: .done, rule: false)
            }
        } actions: {
            actions
        }
        .escapeKey(escape)
        .task(id: showing) {
            switch showing {
            // On arrival Let's go takes focus; back from a change, the row that opened it.
            case .greet: focus = from == .role ? .changeRole : from == .name ? .changeName : .main
            case .role: focus = .role(roles.role)
            case .name: focus = .name
            }
        }
    }

    /// The name or the role: a button with a chevron on the welcome back, a plain row while an
    /// editor is open.
    @ViewBuilder private func row(
        label: String, value: TermRow.Value, state: Welcome.Term = .done, opens: Showing,
        accessibility: String, focusID: WelcomeFocus
    ) -> some View {
        if showing == .greet {
            Button { open(opens) } label: {
                // The whole row is the target, not only its words.
                TermRow(label: label, value: value, state: state, chevron: true).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .focused($focus, equals: focusID)
            .accessibilityLabel(accessibility)
            .accessibilityValue(valueText(value))
        } else {
            TermRow(label: label, value: value, state: state)
        }
    }

    private func valueText(_ value: TermRow.Value) -> String {
        switch value {
        case .text(let text), .placeholder(let text), .prompt(let text): text
        }
    }

    @ViewBuilder private var topBar: some View {
        if showing == .name {
            WelcomeNav(back: nil) {
                // Escape is Cancel here too.
                Button(action: back) { Text(verbatim: "Cancel") }
                    .pillButton(.tertiary)
                    .keyboardShortcut(.cancelAction)
            }
            .transition(.opacity)
        } else {
            // The role has nothing to cancel (the first question can't even be left).
            LogoBar().transition(.opacity)
        }
    }

    @ViewBuilder private var actions: some View {
        switch showing {
        case .greet:
            MainPill(title: "Let’s go", action: onEnter)
                .keyboardShortcut(.defaultAction)
                .focused($focus, equals: .main)
        case .role:
            MainPill(title: "Continue") {
                roles.setRole(roles.role)
                back()
            }
            .keyboardShortcut(.defaultAction)
        case .name:
            MainPill(title: "Continue", enabled: !LearnerStore.cleanName(draft).isEmpty, action: saveName)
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
        move { showing = next }
    }

    private func back() {
        move { showing = .greet }
    }

    private func saveName() {
        let clean = LearnerStore.cleanName(draft)
        guard !clean.isEmpty else { return }
        learner.setLearner(LearnerStore.Learner(name: clean, declined: false))
        onEnter()
    }

    private func move(_ change: () -> Void) {
        withAnimation(SheetMotion.resolved(Motion.navigation, reduceMotion), change)
    }
}

// MARK: - The term sheet

/// The card: Surface, 24 pt corners and the question card's soft shadow (Figma Elevation/Question
/// card: 0 1 2 at 6% and 0 8 24 -8 at 8%), holding the terms.
private struct TermSheet<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.top, Space.hair)
            .padding(.bottom, Space.loose)
            .padding(.horizontal, Space.loose)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                let shape = RoundedRectangle(cornerRadius: Corner.question, style: .continuous)
                ZStack {
                    // A shape 8 pt in from the card casts the -8 spread: the shadow stays under
                    // the card and shows below it.
                    shape.fill(.black).padding(Space.tight)
                        .shadow(color: .black.opacity(scheme == .dark ? 0.3 : 0.08), radius: 16, y: 8)
                    shape.fill(.surface)
                        .shadow(color: .black.opacity(scheme == .dark ? 0.2 : 0.06), radius: 2, y: 1)
                }
            }
    }
}

/// A term's rule: a hairline, which the active term draws over with a 2 pt Prep Cyan line from the
/// left; locking thins it back to the hairline, left to right (220 ms). Under Reduce Motion the
/// line only fades.
private struct TermRule: View {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Rectangle().fill(Color.cardBorder).frame(height: 1)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.brand).frame(height: 2)
                    .scaleEffect(x: active || reduceMotion ? 1 : 0, anchor: active ? .leading : .trailing)
                    .opacity(active || !reduceMotion ? 1 : 0)
            }
            .animation(SheetMotion.resolved(Motion.disclosure, reduceMotion), value: active)
            .accessibilityHidden(true)
    }
}

/// Prepared for: the name at Large Title over its rule. Answered, an ink name; asked, the system
/// text field with a Prep Cyan caret, limited to 24 characters (W-08, W-09); waiting or skipped,
/// "Your name", dimmed.
private struct NameLine: View {
    let state: Welcome.Term
    /// The name as given, shown while the field isn't open.
    let shown: String
    @Binding var draft: String
    var focus: FocusState<WelcomeFocus?>.Binding
    let submit: () -> Void

    private let hint = "Saved on this device only. You can change it here on the welcome screen next time."

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "Prepared for")
                .textStyle(.callout)
                .foregroundStyle(state == .active ? Color.brand : .muted)
            value
                .padding(.bottom, 14)
            TermRule(active: state == .active)
        }
        .padding(.top, Space.gutter)
    }

    @ViewBuilder private var value: some View {
        if state == .active {
            TextField("", text: $draft, prompt: Text(verbatim: "Your name").foregroundStyle(Color.placeholder))
                .textStyle(.largeTitle)
                .foregroundStyle(.inkStrong)
                .tint(.brand)
                .autocorrectionDisabled()
                #if os(iOS)
                .textContentType(.givenName)
                #endif
                .submitLabel(.continue)
                .onSubmit(submit)
                .focused(focus, equals: .name)
                .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
                // The padded line is the target, not only the text.
                .contentShape(.rect)
                .onTapGesture { focus.wrappedValue = .name }
                .accessibilityLabel("What should we call you?")
                .accessibilityHint(hint)
                .onChange(of: draft) { _, next in
                    let cut = Welcome.limitName(next)
                    if cut != next { draft = cut }
                }
        } else {
            Text(verbatim: shown.isEmpty ? "Your name" : shown)
                .textStyle(.largeTitle)
                .foregroundStyle(shown.isEmpty ? Color.placeholder : .inkStrong)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
        }
    }
}

/// A term: its label at Callout, its value at Title 2 on the right, over its rule. At accessibility
/// sizes the label stacks over the value. With a chevron the term opens an editor (the welcome back).
private struct TermRow: View {
    enum Value {
        /// An answer: ink.
        case text(String)
        /// What an unanswered term will hold ("Your role"): dimmed.
        case placeholder(String)
        /// A call to answer ("Add your name"): Prep Cyan.
        case prompt(String)
    }

    let label: String
    let value: Value
    let state: Welcome.Term
    var chevron = false
    var rule = true

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: Space.hair) {
                        labelText
                        HStack(spacing: Space.snug) {
                            valueText.frame(maxWidth: .infinity, alignment: .leading)
                            chevronMark
                        }
                    }
                } else {
                    HStack(spacing: Space.snug) {
                        labelText.layoutPriority(1)
                        valueText.frame(maxWidth: .infinity, alignment: .trailing)
                        chevronMark
                    }
                }
            }
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, minHeight: 59, alignment: .leading)
            if rule { TermRule(active: state == .active) }
        }
        // One element for VoiceOver: "Role, Investment Banking".
        .accessibilityElement(children: .combine)
    }

    private var labelText: some View {
        Text(verbatim: label)
            .textStyle(.callout)
            .foregroundStyle(state == .active ? Color.brand : .muted)
            .fixedSize(horizontal: true, vertical: false)
    }

    private var valueText: some View {
        let (text, color): (String, Color) = switch value {
        case .text(let text): (text, .inkStrong)
        case .placeholder(let text): (text, .placeholder)
        case .prompt(let text): (text, .brand)
        }
        return Text(verbatim: text)
            .textStyle(.title)
            .foregroundStyle(color)
            .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
    }

    @ViewBuilder private var chevronMark: some View {
        if chevron {
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.muted)
                .accessibilityHidden(true)
        }
    }
}

/// The six roles, one tap each, under the Role term: the chosen one bold Prep Cyan on Brand Soft,
/// no check (the owner's rule for rows the app draws itself). Choosing one sets the role at once
/// (W-10, the same setting as the "Preparing for" picker) and taps a selection haptic.
private struct RoleChoices: View {
    var focus: FocusState<WelcomeFocus?>.Binding

    @Environment(RoleStore.self) private var roles
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Space.hair) {
            ForEach(Curriculum.ROLES, id: \.self) { role in
                row(role)
            }
        }
        .padding(.vertical, Space.snug)
        .transition(.opacity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("What are you preparing for?")
        .sensoryFeedback(.selection, trigger: roles.role)
        .animation(SheetMotion.resolved(Motion.control, reduceMotion), value: roles.role)
    }

    private func row(_ role: String) -> some View {
        let chosen = role == roles.role
        return Button {
            roles.setRole(role)
        } label: {
            Text(verbatim: role)
                .textStyle(chosen ? .title : .bodyMedium)
                .foregroundStyle(chosen ? Color.brand : .inkStrong)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 14)
                .padding(.vertical, Space.snug)
                .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                .background(chosen ? Color.brandSoft : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .focused(focus, equals: .role(role))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// The interview date, the same one Home counts down to, from today on; optional (W-11). The
/// system's calendar, shown inline under the Interview term, writes only the student's own pick, so
/// Continue waits for it as the web's empty input does. On iOS it is the multiple-date calendar
/// keeping one day, the one system calendar with nothing chosen until a tap (tapping the chosen day
/// clears it). The Mac has no such calendar: its calendar always shows a day (today until the
/// student picks one) and records only a change, so while nothing is chosen a "Today" link under it
/// picks today in one click; the month arrows only browse.
private struct DateCalendar: View {
    @Binding var date: String
    var focus: FocusState<WelcomeFocus?>.Binding
    @Environment(\.calendar) private var calendar

    private let explainer = "Home counts down to it, and the placement test plans your weeks around it."

    var body: some View {
        picker
            .padding(.top, Space.tight)
            .transition(.opacity)
    }

    private var picker: some View {
        let today = calendar.startOfDay(for: Date(timeIntervalSince1970: Progress.now() / 1000))
        #if os(iOS)
        let days = Binding(
            get: { Set(Welcome.day(date).map { [calendar.dateComponents([.calendar, .era, .year, .month, .day], from: $0)] } ?? []) },
            set: { date = Welcome.pick($0, previous: date, calendar: calendar) })
        return MultiDatePicker("When is your interview?", selection: days, in: today...)
            .labelsHidden()
            // Its natural height: given the page's room it would stretch its weeks to fill it.
            .fixedSize(horizontal: false, vertical: true)
            // The design's calendar card (Surface, Card Border, 20 pt corners): the system
            // calendar's own inset reads as part of the card instead of a shifted column.
            .padding(Space.tight)
            .background(.surface, in: RoundedRectangle(cornerRadius: Corner.card, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(.cardBorder) }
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

/// The signing: a Prep Cyan swash drawn left to right over 480 ms (ease-out) above a hairline, under
/// the last term. Under Reduce Motion it appears whole.
private struct Signature: View {
    let drawn: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Color.cardBorder).frame(height: 1).offset(y: 52)
            Stroke()
                .trim(from: 0, to: drawn || reduceMotion ? 1 : 0)
                .stroke(Color.brand, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                .opacity(drawn || !reduceMotion ? 1 : 0)
        }
        .frame(height: 80)
        .animation(reduceMotion ? SheetMotion.crossfade : SheetMotion.swash, value: drawn)
        .accessibilityHidden(true)
    }

    /// The Figma swash (Signature 52:44), 302 by 80, stretched to the card's width.
    private struct Stroke: Shape {
        func path(in rect: CGRect) -> Path {
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: rect.minX + x / 302.094 * rect.width, y: rect.minY + y / 80 * rect.height)
            }
            var path = Path()
            path.move(to: point(0.094, 46.118))
            path.addCurve(to: point(82.094, 20.118), control1: point(32.094, 48.118), control2: point(50.094, 22.118))
            path.addCurve(to: point(134.094, 42.118), control1: point(110.094, 18.118), control2: point(106.094, 42.118))
            path.addCurve(to: point(238.094, 24.118), control1: point(168.094, 42.118), control2: point(194.094, 26.118))
            path.addCurve(to: point(298.094, 26.118), control1: point(260.094, 23.118), control2: point(280.094, 24.118))
            return path
        }
    }
}

// MARK: - The frame

/// What can hold focus on the welcome.
private enum WelcomeFocus: Hashable {
    case main, name, date, role(String), changeRole, changeName
}

/// The card's motion, from the Figma spec ("Welcome: the term sheet"): the rise and the moves use
/// the app's springs, the swash is its own 480 ms ease-out, and under Reduce Motion every move is
/// a 150 ms crossfade.
private enum SheetMotion {
    static let crossfade = Animation.easeInOut(duration: 0.15)
    static let swash = Animation.easeOut(duration: 0.48)

    static func resolved(_ animation: Animation, _ reduceMotion: Bool) -> Animation {
        reduceMotion ? crossfade : animation
    }
}

/// The welcome's full screen on Page: a top bar (the logo, or the navigation row), the heading and
/// the card, and the main action pinned to the bottom on every step so it stays in one place, in
/// reach, above the keyboard. `anchored` sits the heading and card low above the action (the
/// landing, the finish, the welcome back); otherwise the card sits at the top under the bar.
/// It's one scroll view, so a tall card (the six roles, the calendar, large text) scrolls clear of
/// the bars instead of shrinking. The heading fades in, then the card rises 24 pt a beat later,
/// once.
private struct WelcomeStage<Top: View, Heading: View, Sheet: View, Actions: View>: View {
    let anchored: Bool
    private let top: Top
    private let heading: Heading
    private let sheet: Sheet
    private let actions: Actions

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The scroll view's room, and the bars that take some of it.
    @State private var room: CGFloat = 0
    @State private var topBar: CGFloat = 0
    @State private var bottomBar: CGFloat = 0
    @State private var headingIn = false
    @State private var sheetIn = false

    init(
        anchored: Bool,
        @ViewBuilder top: () -> Top, @ViewBuilder heading: () -> Heading,
        @ViewBuilder sheet: () -> Sheet, @ViewBuilder actions: () -> Actions
    ) {
        self.anchored = anchored
        self.top = top()
        self.heading = heading()
        self.sheet = sheet()
        self.actions = actions()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if anchored {
                    heading
                        .opacity(headingIn ? 1 : 0)
                        .transition(.opacity)
                    Color.clear.frame(height: 32)
                }
                sheet
                    .opacity(sheetIn ? 1 : 0)
                    .offset(y: sheetIn || reduceMotion ? 0 : 24)
            }
            .padding(.bottom, anchored ? Space.section : Space.base)
            .padding(.horizontal, Space.gutter)
            .frame(maxWidth: Self.column + 2 * Space.gutter)
            .frame(maxWidth: .infinity)
            .frame(minHeight: max(0, room - topBar - bottomBar), alignment: anchored ? .bottom : .top)
            // Under Reduce Motion the card doesn't travel: each layout is its own view and they
            // crossfade.
            .id(reduceMotion ? anchored : true)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        // Page behind the scrolling content, so the bars' edge effect fades into Page, not white,
        // and soft, so the card's shadow isn't cut by a hairline above the action.
        .background(.page)
        .scrollEdgeEffectStyle(.soft, for: .all)
        .safeAreaBar(edge: .top, spacing: 0) {
            ZStack { top }
                .frame(maxWidth: Self.column + 2 * Space.gutter)
                .frame(maxWidth: .infinity)
                .opacity(headingIn ? 1 : 0)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topBar = $0 }
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            actions
                .padding(.horizontal, Space.gutter)
                .padding(.bottom, Space.base)
                .frame(maxWidth: Self.column + 2 * Space.gutter)
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomBar = $0 }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
        .task {
            if reduceMotion {
                withAnimation(SheetMotion.crossfade) { headingIn = true; sheetIn = true }
                return
            }
            withAnimation(.easeOut(duration: 0.25)) { headingIn = true }
            try? await Task.sleep(for: .milliseconds(140))
            withAnimation(Motion.morph) { sheetIn = true }
        }
    }

    /// The column's width: the phone's, or a centred one on an iPad or a Mac.
    private static var column: CGFloat { 560 }
}

/// The logo at the top left, with the heading and the card low on the page.
private struct LogoBar: View {
    var body: some View {
        Logo(height: 21.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.gutter)
            .padding(.vertical, Space.base)
    }
}

/// The navigation row above a question: Back (a Surface circle) leading, a tertiary action
/// trailing (Skip, Not sure yet, Cancel), then 12 pt of air above the card.
private struct WelcomeNav<Trailing: View>: View {
    let back: (() -> Void)?
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 0) {
            if let back {
                Button(action: back) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.inkStrong)
                        .frame(width: 44, height: 44)
                        .background(.surface, in: Circle())
                        .overlay { Circle().strokeBorder(.cardBorder) }
                        .shadow(color: .black.opacity(0.06), radius: 4, y: 2)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.leading, Space.base)
        .padding(.trailing, Space.snug)
        .padding(.bottom, Space.snug)
        .frame(minHeight: 44 + Space.snug)
    }
}

/// The screen's main action: Ink Strong, the large 52 pt pill across the column.
private struct MainPill: View {
    let title: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: title).frame(maxWidth: .infinity)
        }
        .pillButton(.primary, size: .large)
        .disabled(!enabled)
    }
}

// MARK: - Type

/// Display, for the welcome itself; a long name steps down to Large Title.
private struct DisplayText: View {
    let text: String
    var long = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Text(verbatim: text)
            .textStyle(long ? .largeTitle : .display)
            // Figma's 44 pt line for 40 pt type; at accessibility sizes Inter's own leading, which
            // the tighter one cut the glyphs' tops and tails (the audit's "Text clipped").
            .lineHeight(.multiple(factor: typeSize.isAccessibilitySize ? 1.21 : 1.1))
            .foregroundStyle(.inkStrong)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            // Already display size: it grows with the reader's size up to xxxLarge (about 47 pt)
            // and holds there, never smaller a step up, so its longest word ("Interview") stays
            // whole at every accessibility size (P-70).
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

// MARK: - Helpers

private extension View {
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

#Preview("Welcome") {
    previewStores(WelcomeView(onEnter: {}))
}

#Preview("Setup") {
    previewStores(WelcomeSetup(onEnter: {}))
}
