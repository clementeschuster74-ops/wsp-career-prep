import SwiftUI

// The welcome (src/components/Welcome.tsx): a landing moment before the app, once per launch, when
// a window opens on Home. The shell (Platform/AppShell.swift) decides when it shows (W-01: no link,
// nothing restored mid-task, not seen this launch) and draws it over the app; this file is what it
// shows. A new student (no name or skip saved, and no progress, goals or role from earlier use,
// W-02), or one whose setup was left unfinished (it restarts with the answers given so far chosen),
// gets the onboarding; anyone who has used the app before gets a welcome back (W-16 to W-20).
//
// The onboarding (owner 2026-10-31: "a more premium intro page… a full on onboarding", after
// Duolingo and Brilliant; the log-in waits for real accounts):
// 1. The intro: three pages to swipe, each one of the Path page's illustrations asking its question
//    in a bubble, a Display line and one sentence of what the app does, the page dots under them and
//    Get started always in reach.
// 2. Four questions, one a screen: a heading, the web's explainer under it (W-23) and the answer.
//    The name (Skip), the role as six chunky cards with the role's always-asked count, the interview
//    date on the system calendar (Not sure yet), and a weekly goal as four chunky cards. A progress
//    bar fills along the top beside Back.
// 3. The plan: "You're set, {name}." over a card of the answers, then the five stages of the path to
//    ready as the Path page's nodes, each with where it stands for the role, the first marked Start
//    here. Start preparing goes to Home.
// The welcome back: the illustration of the stage the student is on, "Welcome back, {name}.", a card
// of the name and the role (each opens its question in place), the interview and the path's five
// nodes, then Let's go. Someone who never picked a role is asked for it first (W-18).
//
// iPhone presentation:
// - The welcome covers the tab bar, as the web's covers its top bar and menu: nothing else is
//   reachable until the student goes in.
// - The main action is the chunky Brand button pinned to the bottom edge on every screen, above the
//   home indicator and the keyboard (W-07), so it stays put between steps.
// - The chosen role and goal are bold Prep Cyan on Brand Soft with a Brand border and lip, no check
//   (the owner's rule for choices the app draws); choosing one saves it at once with a selection
//   haptic.
// - The date is the system's calendar shown inline (from today on): nothing is saved until the
//   student picks a day, so Continue waits as on the web.
// - The name is the system TextField, its caret Prep Cyan, limited to 24 characters; it wraps
//   rather than scrolls sideways, and Return goes on.
// - Enter goes on and Escape follows the web's rules on a hardware keyboard (W-17); focus starts on
//   each step's field, chosen card or main button (W-22).
// Motion: the screen rises 24 pt as it first shows, each step slides 12 pt and fades in (W-06), the
// plan's stages rise one after another; a selection haptic on each step forward and a success
// haptic on the plan. Under Reduce Motion every change is a 150 ms crossfade and nothing travels.

/// What the shell shows over the app until the student goes in: the onboarding for a new student,
/// or the welcome back.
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
            // Logged in (SignInView), a returning student goes straight to Home: only first-run
            // setup, or a missing role, still shows here.
            if firstRun == false && !asksRole { onEnter() }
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
        if StoreFiles.defaults.bool(forKey: Welcome.SETUP_KEY) { keys.insert(Welcome.SETUP_KEY) }
        return keys
    }
}

// MARK: - Rules

/// The welcome's decisions and copy as plain values, so they can be tested (WelcomeViewTests).
enum Welcome {
    /// The onboarding's questions, in order, then the plan. The questions are counted; the plan
    /// isn't.
    enum Step: Int, CaseIterable, Sendable {
        case name, role, date, goal, done
    }

    static let ASKED = 4
    /// A name longer than this (in characters as people see them) steps the greeting down.
    static let LONG_NAME = 12

    /// The questions' headings and explainers (W-23).
    static let NAME = "What should we call you?"
    static let NAME_LINE = "It greets you each time you open the app. Saved on this device only."
    static let ROLE = "What are you preparing for?"
    static let ROLE_LINE = "It shapes your question list and your level. You can change it any time."
    static let DATE = "When is your interview?"
    static let DATE_LINE = "Home counts down to it, and the placement test plans your weeks around it."
    static let GOAL = "Set a weekly goal"
    static let GOAL_LINE = "Questions and concepts practiced, Sunday to Saturday. You can change it on Home."

    /// An intro page: one of the Path page's illustrations (its bubble asks the question it asks
    /// there, `PathArt.asks`), a line and what it means.
    struct Page: Hashable, Sendable {
        var art: String
        var title: String
        var line: String
    }

    /// The intro. No count: it would change once the bank loads.
    static let pages = [
        Page(art: "path-your-story", title: "Practice your interview out loud.",
             line: "Every question comes with an ideal answer, from Wall Street Prep’s own curriculum."),
        Page(art: "path-financial-analysis", title: "Know what gets asked.",
             line: "Every question is rated by how often it comes up for your role, so the most asked come first."),
        Page(art: "path-football-field", title: "See where you stand.",
             line: "Each answer is scored on its key points, from Shaky to Nailed It. Mock interviews put it all together."),
    ]

    /// A weekly goal offered, one of `GoalsStore.WEEKLY_GOALS`, with its word.
    struct Goal: Hashable, Sendable {
        var count: Int
        var name: String
    }

    static let GOALS = [
        Goal(count: 10, name: "Light"),
        Goal(count: 20, name: "Steady"),
        Goal(count: 30, name: "Serious"),
        Goal(count: 50, name: "Intense"),
    ]

    /// The progress bar on each step: a fifth more each step, full on the plan.
    static func progress(_ step: Step) -> Double {
        Double(step.rawValue + 1) / Double(ASKED + 1)
    }

    /// How many of the bank's questions are always asked for the role.
    static func alwaysAsked(_ role: String, in catalog: Catalog) -> Int {
        catalog.tiers.values.filter { $0[role] == .always }.count
    }

    /// Set when the intro's Get started is tapped, cleared by Start preparing: while it is there,
    /// setup was left unfinished and starts again (the role saves as it is chosen, the rest as the
    /// steps go, so what is saved can't tell).
    static let SETUP_KEY = "welcome-setup"

    /// New means nothing saved yet: no name or skip, and no progress, goals or role from earlier
    /// use, or a setup left unfinished. `saved` holds the web's storage keys that have a value.
    static func isNew(name: String, declined: Bool, saved: Set<String>) -> Bool {
        if saved.contains(SETUP_KEY) { return true }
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

    /// The interview and how soon: "Fri, Nov 20 · in 20 days", "… · tomorrow", "… · today", just
    /// the day once it has passed; nil for no date.
    static func interviewWhen(_ interviewDate: String?, now: Date = Date()) -> String? {
        guard let interviewDate, let text = interviewText(interviewDate, now: now) else { return nil }
        let days = GoalsStore.daysUntil(interviewDate, now.timeIntervalSince1970 * 1000)
        switch days {
        case 2...: return "\(text) · in \(days) days"
        case 1: return "\(text) · tomorrow"
        case 0: return "\(text) · today"
        default: return text
        }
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

    /// A weekly goal chosen: saved as Home's stepper saves it.
    @MainActor static func saveGoal(_ goal: Int, role: String, goals: GoalsStore, planner: Plan.Builder, in catalog: Catalog) {
        var next = goals.goals
        next.weeklyGoal = goal
        planner.saveGoals(goals.goals, next, role, in: catalog)
    }

    private static func localCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    private static func formatted(_ date: Date, _ format: String) -> String {
        DateText.string(date, format)
    }
}

// MARK: - Onboarding

/// The intro, then name, role, interview date and weekly goal one at a time, then the plan. Back
/// keeps each answer (W-13); the role and the goal are saved as they're chosen, the date and name
/// when the date step is done (W-12). Escape does nothing on the intro, so setup is never skipped
/// by accident. Left unfinished, it restarts next time with what was saved already chosen.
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
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The intro's Get started leads into the questions; the first Back returns to it.
    @State private var started = false
    @State private var at = 0
    @State private var forward = true
    /// The name given (or "" when skipped), kept through Back.
    @State private var name = ""
    @State private var draft = ""
    @State private var date = ""
    @FocusState private var focus: WelcomeFocus?
    /// The step whose heading VoiceOver reads on arrival (0 the intro, else the step's number).
    @AccessibilityFocusState private var headed: Int?

    /// nil on the intro.
    private var current: Welcome.Step? { started ? Welcome.Step.allCases[at] : nil }
    private var page: Int { current.map { $0.rawValue + 1 } ?? 0 }
    private var planner: Plan.Builder { injectedPlanner ?? .shared }

    var body: some View {
        WelcomeStage(centered: current == nil, page: page, forward: forward) {
            topBar
        } content: {
            content
        } actions: {
            actions
        }
        .environment(\.headingFocus, HeadingFocus(focus: $headed, page: page))
        // A name saved before setup was left carries over.
        .onAppear {
            guard name.isEmpty, draft.isEmpty else { return }
            name = learner.learner.name
            draft = name
        }
        .task(id: current) {
            headed = page
            switch current {
            case nil, .done: focus = .main
            case .name: focus = .name
            case .role: focus = .role(roles.role)
            case .date: focus = .date
            case .goal: focus = .goal(goals.goals.weeklyGoal)
            }
        }
        // A selection haptic on each step forward, a success haptic on the plan; Back is silent.
        .sensoryFeedback(trigger: at) { old, new in
            guard started, new > old else { return nil }
            return new == Welcome.Step.done.rawValue ? .success : .selection
        }
    }

    @ViewBuilder private var content: some View {
        switch current {
        case nil:
            IntroPager(pages: Welcome.pages)
        case .name:
            Asking(title: Welcome.NAME, line: Welcome.NAME_LINE) {
                NameField(draft: $draft, focus: $focus, submit: saveName)
            }
        case .role:
            Asking(title: Welcome.ROLE, line: Welcome.ROLE_LINE) {
                RoleChoices(focus: $focus)
            }
        case .date:
            Asking(title: Welcome.DATE, line: Welcome.DATE_LINE) {
                DateCalendar(date: $date, focus: $focus)
            }
        case .goal:
            Asking(title: Welcome.GOAL, line: Welcome.GOAL_LINE) {
                GoalChoices(focus: $focus) { goal in
                    Welcome.saveGoal(goal, role: roles.role, goals: goals, planner: planner, in: catalog)
                }
            }
        case .done:
            PlanReveal(name: name)
        }
    }

    @ViewBuilder private var topBar: some View {
        switch current {
        case nil, .done:
            LogoBar()
        case let step?:
            WelcomeNav(back: { go(-1) }, step: step) {
                // The bar keeps one length on every step: the slot is as wide as its widest
                // action, empty or not. At accessibility sizes the action sits under the bar
                // instead, so the slot is not held.
                ZStack(alignment: .trailing) {
                    if !typeSize.isAccessibilitySize {
                        Button(action: {}) { Text(verbatim: "Not sure yet") }.pillButton(.tertiary).hidden()
                    }
                    switch step {
                    case .name:
                        Button(action: skip) { Text(verbatim: "Skip") }.pillButton(.tertiary)
                    case .date:
                        Button { saveDate(nil) } label: { Text(verbatim: "Not sure yet") }.pillButton(.tertiary)
                    default:
                        EmptyView()
                    }
                }
            }
        }
    }

    @ViewBuilder private var actions: some View {
        switch current {
        case nil:
            MainButton(title: "Get started", action: start).focused($focus, equals: .main)
        case .name:
            MainButton(title: "Continue", enabled: !LearnerStore.cleanName(draft).isEmpty, action: saveName)
        case .role:
            MainButton(title: "Continue") {
                // Continuing keeps the role shown, even the default.
                roles.setRole(roles.role)
                go(1)
            }
            .keyboardShortcut(.defaultAction)
        case .date:
            MainButton(title: "Continue", enabled: !date.isEmpty) { saveDate(date) }
                .keyboardShortcut(.defaultAction)
        case .goal:
            MainButton(title: "Continue") { go(1) }
                .keyboardShortcut(.defaultAction)
        case .done:
            MainButton(title: "Start preparing") {
                StoreFiles.defaults.removeObject(forKey: Welcome.SETUP_KEY)
                onEnter()
            }
            .keyboardShortcut(.defaultAction)
            .focused($focus, equals: .main)
        }
    }

    private func start() {
        StoreFiles.defaults.set(true, forKey: Welcome.SETUP_KEY)
        forward = true
        move { started = true }
    }

    /// Skip keeps what was typed in the field, so Back finds it.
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
                           planner: planner, in: catalog)
        go(1)
    }

    /// One step on or back; back from the first returns to the intro. Each step opens with its
    /// answer as saved or given so far.
    private func go(_ by: Int) {
        let next = at + by
        forward = by > 0
        guard next >= 0 else { return move { started = false } }
        if next == Welcome.Step.date.rawValue { date = goals.goals.interviewDate ?? "" }
        move { at = next }
    }

    /// Steps move over the navigation spring, or crossfade under Reduce Motion.
    private func move(_ change: () -> Void) {
        withAnimation(SheetMotion.resolved(Motion.navigation, reduceMotion), change)
    }
}

/// The intro: three pages side by side to swipe, the page dots under them. Each page is one of the
/// Path page's illustrations with the question it asks there in a bubble, a Display line and a
/// sentence. Nothing turns the pages but the student.
private struct IntroPager: View {
    let pages: [Welcome.Page]
    @State private var at: Int? = 0
    @Environment(\.headingFocus) private var headingFocus

    var body: some View {
        VStack(alignment: .leading, spacing: Space.base) {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(pages.indices, id: \.self) { i in
                        IntroPage(page: pages[i])
                            // One heading takes VoiceOver's focus: the first page's.
                            .environment(\.headingFocus, i == 0 ? headingFocus : nil)
                            .padding(.horizontal, Space.gutter)
                            .containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $at)
            .scrollIndicators(.hidden)
            PageDots(count: pages.count, at: Binding(get: { at ?? 0 }, set: { at = $0 }))
                .padding(.horizontal, Space.gutter)
        }
        // The pages run to the window's edges, so a swipe isn't cut at the gutter.
        .padding(.horizontal, -Space.gutter)
    }
}

private struct IntroPage: View {
    let page: Welcome.Page

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                Image(page.art)
                    .resizable()
                    .scaledToFit()
                    // About the picture's own size (2x art), so it stays sharp.
                    .frame(maxWidth: .infinity, maxHeight: 200)
                    .padding(.top, 40)
                if let asks = PathArt.asks(page.art) {
                    // The bubble hugs its words, up to two thirds of the page.
                    HStack(spacing: 0) {
                        AsksBubble(text: asks)
                        Spacer(minLength: 120)
                    }
                }
            }
            .accessibilityHidden(true)
            DisplayText(text: page.title)
                .padding(.top, Space.loose)
            Text(verbatim: page.line)
                .textStyle(.body)
                .foregroundStyle(.cardBody)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.snug)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The question an illustration asks, as the Path page's bubble: Card Body words on Surface inside
/// a 2 pt Card Border.
private struct AsksBubble: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .textStyle(.callout)
            .foregroundStyle(.cardBody)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.surface, in: .rect(cornerRadius: Corner.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Corner.control, style: .continuous).strokeBorder(Color.cardBorder, lineWidth: 2))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// Which page shows: the current one a Brand capsule, the others small dots. A tap goes to the next
/// page (round to the first); VoiceOver adjusts it.
private struct PageDots: View {
    let count: Int
    @Binding var at: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == at ? Color.brand : .cardBorderHover)
                    .frame(width: i == at ? 22 : 8, height: 8)
            }
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
        .onTapGesture { turn(to: (at + 1) % count) }
        .animation(SheetMotion.resolved(Motion.control, reduceMotion), value: at)
        .accessibilityElement()
        .accessibilityLabel("Page")
        .accessibilityValue("\(at + 1) of \(count)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: turn(to: min(count - 1, at + 1))
            case .decrement: turn(to: max(0, at - 1))
            @unknown default: break
            }
        }
    }

    private func turn(to page: Int) {
        withAnimation(SheetMotion.resolved(Motion.navigation, reduceMotion)) { at = page }
    }
}

/// A question screen: the question as a heading, its explainer under it, then the answer.
private struct Asking<Answer: View>: View {
    let title: String
    let line: String
    @ViewBuilder let answer: Answer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title)
                .textStyle(.headline)
                .foregroundStyle(.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .headingFocused()
            Text(verbatim: line)
                .textStyle(.callout)
                .foregroundStyle(.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.tight)
            answer
                .padding(.top, Space.loose)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The plan: "You're set", a card of the answers, then the path to ready, its five stages rising
/// one after another, each with where it stands for the role and the first marked Start here.
private struct PlanReveal: View {
    let name: String

    @Environment(\.content) private var catalog
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goals
    @Environment(ProgressStore.self) private var progress
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var shown = false

    var body: some View {
        let data = HomeData(progress.state, role: roles.role, in: catalog)
        VStack(alignment: .leading, spacing: 0) {
            GreetingText(lead: "You’re set", name: name)
            TermSheet {
                TermRow(label: "Role", value: .text(roles.role))
                TermRow(label: "Interview", value: .text(Welcome.interviewWhen(goals.goals.interviewDate) ?? "Not set"))
                TermRow(label: "Weekly goal", value: .text("\(goals.goals.weeklyGoal) a week"), rule: false)
            }
            .padding(.top, Space.loose)
            Text(verbatim: "Your path")
                .textStyle(.title1)
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Space.loose)
            VStack(alignment: .leading, spacing: Space.snug) {
                ForEach(Array(data.path.enumerated()), id: \.element.id) { i, stage in
                    row(stage, here: data.here)
                        .opacity(shown ? 1 : 0)
                        .offset(y: shown || reduceMotion ? 0 : 12)
                        .animation(reduceMotion ? SheetMotion.crossfade : Motion.morph.delay(0.15 + Double(i) * 0.07), value: shown)
                }
            }
            .padding(.top, Space.snug)
        }
        .onAppear { shown = true }
    }

    private func row(_ stage: ReadyPath.Stage, here: ReadyPath.Stage?) -> some View {
        let next = stage.id == here?.id
        let startHere = Text(verbatim: "Start here").textStyle(.label).foregroundStyle(.brand)
        return HStack(spacing: Space.base) {
            StageNode(stage: stage, look: stage.done ? .done : next ? .next : .open, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: stage.name)
                    .textStyle(.title)
                    .foregroundStyle(.inkStrong)
                Text(verbatim: stage.status)
                    .textStyle(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.muted)
                // At accessibility sizes it has no room beside the words: under them.
                if next && typeSize.isAccessibilitySize { startHere }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if next && !typeSize.isAccessibilitySize { startHere }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Welcome back

/// Every later landing: a welcome back, by name if there is one, over the card of the student's
/// terms and path. Enter goes in, and Escape too; the name's row and the role's row open their
/// questions in place. Someone who never picked a role is asked for it first, with no way past it
/// (W-18).
private struct WelcomeReturn: View {
    enum Showing: Int, Hashable {
        case greet, role, name
    }

    let onEnter: () -> Void

    @Environment(\.content) private var catalog
    @Environment(LearnerStore.self) private var learner
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goals
    @Environment(ProgressStore.self) private var progress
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
        WelcomeStage(centered: showing == .greet, page: showing.rawValue, forward: showing != .greet) {
            topBar
        } content: {
            switch showing {
            case .greet:
                greet
            case .role:
                Asking(title: Welcome.ROLE, line: Welcome.ROLE_LINE) { RoleChoices(focus: $focus) }
            case .name:
                Asking(title: Welcome.NAME, line: Welcome.NAME_LINE) {
                    NameField(draft: $draft, focus: $focus, submit: saveName)
                }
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

    private var greet: some View {
        let name = learner.learner.name
        let data = HomeData(progress.state, role: roles.role, in: catalog)
        return VStack(alignment: .leading, spacing: 0) {
            StageArt(stage: data.here)
            GreetingText(lead: "Welcome back", name: name)
                .padding(.top, Space.loose)
            TermSheet {
                row(label: "Prepared for", value: name.isEmpty ? .prompt("Add your name") : .text(name),
                    opens: .name, accessibility: Welcome.nameButton(name), focusID: .changeName)
                row(label: "Role", value: .text(roles.role), opens: .role, accessibility: "Change role", focusID: .changeRole)
                TermRow(label: "Interview", value: .text(Welcome.interviewWhen(goals.goals.interviewDate) ?? "Not set"))
                PathRow(path: data.path, here: data.here)
            }
            .padding(.top, Space.loose)
        }
    }

    /// The name or the role: the whole row a button with a chevron.
    private func row(label: String, value: TermRow.Value, opens: Showing, accessibility: String, focusID: WelcomeFocus) -> some View {
        Button { open(opens) } label: {
            TermRow(label: label, value: value, chevron: true).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focused($focus, equals: focusID)
        .accessibilityLabel(accessibility)
        .accessibilityValue(value.text)
    }

    @ViewBuilder private var topBar: some View {
        if showing == .name {
            WelcomeNav(back: nil, step: nil) {
                // Escape is Cancel here too.
                Button(action: back) { Text(verbatim: "Cancel") }
                    .pillButton(.tertiary)
                    .keyboardShortcut(.cancelAction)
            }
        } else {
            // The role has nothing to cancel (the first question can't even be left).
            LogoBar()
        }
    }

    @ViewBuilder private var actions: some View {
        switch showing {
        case .greet:
            MainButton(title: "Let’s go", action: onEnter)
                .keyboardShortcut(.defaultAction)
                .focused($focus, equals: .main)
        case .role:
            MainButton(title: "Continue") {
                roles.setRole(roles.role)
                back()
            }
            .keyboardShortcut(.defaultAction)
        case .name:
            MainButton(title: "Continue", enabled: !LearnerStore.cleanName(draft).isEmpty, action: saveName)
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

/// The picture of the stage the student is on (its first Path illustration), or its node, large,
/// for a stage drawn with an icon; a lime trophy once every stage is done.
private struct StageArt: View {
    let stage: ReadyPath.Stage?

    var body: some View {
        Group {
            if let art = stage.flatMap({ PathArt.image(of: $0.id) }) {
                Image(art)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 168)
            } else if let stage {
                StageNode(stage: stage, look: .next, size: 96)
            } else {
                ZStack {
                    Circle().fill(PathFace.done.lip).offset(y: 12)
                    Circle().fill(PathFace.done.face)
                    Image(icon: "lucide.trophy")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(PathFace.done.icon)
                }
                .frame(width: 96, height: 96)
                .padding(.bottom, 12)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

/// The path on the welcome back's card: "Your path", and the five nodes over the stage the student
/// is on.
private struct PathRow: View {
    let path: [ReadyPath.Stage]
    let here: ReadyPath.Stage?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At accessibility sizes the label stacks over the trail, as TermRow's does.
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.snug))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Space.snug))
        layout {
            Text(verbatim: "Your path")
                .textStyle(.callout)
                .foregroundStyle(.muted)
                .fixedSize(horizontal: !stacked, vertical: false)
            VStack(alignment: stacked ? .leading : .trailing, spacing: 6) {
                StageTrail(path: path, here: here)
                Text(verbatim: here?.name ?? ReadyPath.standing(path))
                    .textStyle(.callout)
                    .foregroundStyle(.inkStrong)
                    .multilineTextAlignment(stacked ? .leading : .trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: stacked ? .leading : .trailing)
        }
        .padding(.vertical, 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your path")
        .accessibilityValue(here.map { "\($0.name), \($0.status)" } ?? ReadyPath.standing(path))
    }
}

// MARK: - Answers

/// The name: Large Title in a Surface field with a 2 pt border, Prep Cyan while it's being typed in,
/// its caret Prep Cyan, limited to 24 characters (W-08, W-09).
private struct NameField: View {
    @Binding var draft: String
    var focus: FocusState<WelcomeFocus?>.Binding
    let submit: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Corner.tile, style: .continuous)
        let active = focus.wrappedValue == .name
        let name = Welcome.limitName(draft.trimmingCharacters(in: .whitespaces))
        VStack(alignment: .leading, spacing: Space.loose) {
        // Vertical, so a long name wraps instead of scrolling sideways; Return is caught below.
        TextField("", text: $draft, prompt: Text(verbatim: "Your name").foregroundStyle(Color.placeholder), axis: .vertical)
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
            .padding(.horizontal, Space.base)
            .padding(.vertical, Space.snug)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(Color.surface, in: shape)
            .overlay(shape.strokeBorder(active ? Color.brand : .controlBorder, lineWidth: active ? 2 : 1))
            // The whole field is the target, not only the text.
            .contentShape(shape)
            .onTapGesture { focus.wrappedValue = .name }
            .animation(Motion.feedback, value: active)
            .accessibilityLabel(Welcome.NAME)
            .onChange(of: draft) { _, next in
                // A vertical field types Return as a line break: it submits instead.
                let cut = Welcome.limitName(next.filter { !$0.isNewline })
                if cut != next { draft = cut }
                if next.last?.isNewline == true { submit() }
            }
            // What the name is for: the greeting it makes, live as it's typed.
            if !name.isEmpty {
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text(verbatim: "Your welcome screen")
                        .textStyle(.label)
                        .foregroundStyle(.muted)
                    Text(verbatim: Welcome.greeting(lead: "Welcome back", name: name).text)
                        .textStyle(.title1)
                        .foregroundStyle(.inkStrong)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .transition(.opacity)
            }
        }
        .animation(Motion.crossfade, value: name.isEmpty)
    }
}

/// The six roles as chunky cards, each with how many questions are always asked for it. Choosing
/// one sets the role at once (W-10, the same setting as the "Preparing for" picker) and taps a
/// selection haptic.
private struct RoleChoices: View {
    var focus: FocusState<WelcomeFocus?>.Binding

    @Environment(\.content) private var catalog
    @Environment(RoleStore.self) private var roles

    var body: some View {
        VStack(spacing: Space.tight) {
            ForEach(Curriculum.ROLES, id: \.self) { role in
                row(role)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Welcome.ROLE)
        .sensoryFeedback(.selection, trigger: roles.role)
    }

    private func row(_ role: String) -> some View {
        let chosen = role == roles.role
        let asked = Welcome.alwaysAsked(role, in: catalog)
        return Button {
            roles.setRole(role)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: role)
                    .textStyle(chosen ? .title : .bodyMedium)
                    .foregroundStyle(chosen ? Color.brand : .inkStrong)
                if asked > 0 {
                    Text(verbatim: "\(asked) always asked")
                        .textStyle(.callout)
                        .monospacedDigit()
                        .foregroundStyle(chosen ? Color.brand : .muted)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(ChoiceStyle(chosen: chosen))
        .focused(focus, equals: .role(role))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// Four weekly goals as chunky cards: the word, and how many a week. Choosing one saves it at once.
private struct GoalChoices: View {
    var focus: FocusState<WelcomeFocus?>.Binding
    let choose: (Int) -> Void

    @Environment(GoalsStore.self) private var goals
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let goal = goals.goals.weeklyGoal
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: Space.snug))
        VStack(spacing: Space.tight) {
            ForEach(Welcome.GOALS, id: \.count) { option in
                let chosen = option.count == goal
                Button { choose(option.count) } label: {
                    layout {
                        Text(verbatim: option.name)
                            .textStyle(chosen ? .title : .bodyMedium)
                            .foregroundStyle(chosen ? Color.brand : .inkStrong)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: "\(option.count) a week")
                            .textStyle(.callout)
                            .monospacedDigit()
                            .foregroundStyle(chosen ? Color.brand : .muted)
                    }
                }
                .buttonStyle(ChoiceStyle(chosen: chosen))
                .focused(focus, equals: .goal(option.count))
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Welcome.GOAL)
        .sensoryFeedback(.selection, trigger: goal)
    }
}

/// A chunky choice (Duolingo's): Surface inside a 2 pt Card Border on a Card Border lip, sinking
/// onto it while pressed; chosen, Brand Soft inside a Brand border on a Brand lip.
private struct ChoiceStyle: ButtonStyle {
    let chosen: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let lip: CGFloat = 4

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: Corner.tile, style: .continuous)
        configuration.label
            .padding(.horizontal, Space.base)
            .padding(.vertical, Space.snug)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(chosen ? Color.brandSoft : .surface, in: shape)
            .overlay(shape.strokeBorder(chosen ? Color.brand : .cardBorder, lineWidth: 2))
            .contentShape(shape)
            .offset(y: pressed ? lip : 0)
            .padding(.bottom, lip)
            .background(alignment: .bottom) {
                shape.fill(chosen ? Color.brand : .cardBorder).padding(.top, lip)
            }
            #if os(iOS)
            .hoverEffect(.highlight)
            #endif
            .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: pressed)
            .animation(SheetMotion.resolved(Motion.control, reduceMotion), value: chosen)
    }
}

/// The interview date, the same one Home counts down to, from today on; optional (W-11). The
/// system's calendar, shown inline, writes only the student's own pick, so Continue waits for it as
/// the web's empty input does. On iOS it is the multiple-date calendar keeping one day, the one
/// system calendar with nothing chosen until a tap (tapping the chosen day clears it). The Mac has
/// no such calendar: its calendar always shows a day (today until the student picks one) and records
/// only a change, so while nothing is chosen a "Today" link under it picks today in one click; the
/// month arrows only browse.
private struct DateCalendar: View {
    @Binding var date: String
    var focus: FocusState<WelcomeFocus?>.Binding
    @Environment(\.calendar) private var calendar

    var body: some View {
        let today = calendar.startOfDay(for: Date(timeIntervalSince1970: Progress.now() / 1000))
        #if os(iOS)
        let days = Binding(
            get: { Set(Welcome.day(date).map { [calendar.dateComponents([.calendar, .era, .year, .month, .day], from: $0)] } ?? []) },
            set: { date = Welcome.pick($0, previous: date, calendar: calendar) })
        MultiDatePicker(Welcome.DATE, selection: days, in: today...)
            .labelsHidden()
            // Its natural height: given the page's room it would stretch its weeks to fill it.
            .fixedSize(horizontal: false, vertical: true)
            // A calendar card (Surface, Card Border, 20 pt corners): the system calendar's own
            // inset reads as part of the card instead of a shifted column.
            .padding(Space.tight)
            .background(.surface, in: RoundedRectangle(cornerRadius: Corner.card, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(.cardBorder, lineWidth: 2) }
            .frame(maxWidth: 400)
            .focused(focus, equals: .date)
        #else
        VStack(alignment: .leading, spacing: 8) {
            DatePicker(
                Welcome.DATE,
                selection: Binding(get: { Welcome.day(date) ?? today }, set: { date = Welcome.dayText($0) }),
                in: today...,
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .labelsHidden()
            .focused(focus, equals: .date)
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

// MARK: - The card

/// The card: Surface, 24 pt corners and the question card's soft shadow (Figma Elevation/Question
/// card: 0 1 2 at 6% and 0 8 24 -8 at 8%), holding the terms.
private struct TermSheet<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, Space.loose)
            .padding(.vertical, Space.hair)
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

/// A term: its label at Callout, its value at Title on the right, over a hairline. At accessibility
/// sizes the label stacks over the value. With a chevron the term opens its question.
private struct TermRow: View {
    enum Value {
        /// An answer: ink.
        case text(String)
        /// A call to answer ("Add your name"): Prep Cyan.
        case prompt(String)

        var text: String {
            switch self {
            case .text(let text), .prompt(let text): text
            }
        }
    }

    let label: String
    let value: Value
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
            if rule {
                Rectangle().fill(Color.cardBorder).frame(height: 1).accessibilityHidden(true)
            }
        }
        // One element for VoiceOver: "Role, Investment Banking".
        .accessibilityElement(children: .combine)
    }

    private var labelText: some View {
        Text(verbatim: label)
            .textStyle(.callout)
            .foregroundStyle(.muted)
            .fixedSize(horizontal: true, vertical: false)
    }

    private var valueText: some View {
        let color: Color = if case .prompt = value { .brand } else { .inkStrong }
        return Text(verbatim: value.text)
            .textStyle(.title)
            .foregroundStyle(color)
            .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var chevronMark: some View {
        if chevron {
            Image(icon: "lucide.chevron-right")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.iconMuted)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - The frame

/// What can hold focus on the welcome.
private enum WelcomeFocus: Hashable {
    case main, name, date, role(String), goal(Int), changeRole, changeName
}

/// Under Reduce Motion every move is a 150 ms crossfade.
private enum SheetMotion {
    static let crossfade = Animation.easeInOut(duration: 0.15)

    static func resolved(_ animation: Animation, _ reduceMotion: Bool) -> Animation {
        reduceMotion ? crossfade : animation
    }
}

/// The welcome's full screen on Page: a top bar (the logo, or Back with the progress bar), the
/// content, and the main action pinned to the bottom on every screen so it stays in one place, in
/// reach, above the keyboard. `centered` sits the content in the middle of the room (the intro and
/// the welcome back); otherwise it starts at the top under the bar. It's one scroll view, so tall
/// content (the six roles, the calendar, large text) scrolls clear of the bars instead of
/// shrinking. A new `page` slides in 12 pt from the side it comes from as the old one fades; the
/// whole screen rises 24 pt as it first shows.
private struct WelcomeStage<Top: View, Content: View, Actions: View>: View {
    let centered: Bool
    let page: Int
    let forward: Bool
    private let top: Top
    private let content: Content
    private let actions: Actions

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The scroll view's room, and the bars that take some of it.
    @State private var room: CGFloat = 0
    @State private var topBar: CGFloat = 0
    @State private var bottomBar: CGFloat = 0
    @State private var shown = false

    init(
        centered: Bool, page: Int, forward: Bool,
        @ViewBuilder top: () -> Top, @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions
    ) {
        self.centered = centered
        self.page = page
        self.forward = forward
        self.top = top()
        self.content = content()
        self.actions = actions()
    }

    var body: some View {
        ScrollView {
            ZStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) { content }
                    .id(page)
                    .transition(slide)
            }
            .padding(.top, Space.tight)
            .padding(.bottom, Space.loose)
            .padding(.horizontal, Space.gutter)
            .frame(maxWidth: Self.column + 2 * Space.gutter)
            .frame(maxWidth: .infinity)
            .frame(minHeight: max(0, room - topBar - bottomBar), alignment: centered ? .center : .top)
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        // Page behind the scrolling content, so the bars' edge effect fades into Page, not white,
        // and soft, so a card's shadow isn't cut by a hairline above the action.
        .background(.page)
        .scrollEdgeEffectStyle(.soft, for: .all)
        .safeAreaBar(edge: .top, spacing: 0) {
            ZStack { top }
                .frame(maxWidth: Self.column + 2 * Space.gutter)
                .frame(maxWidth: .infinity)
                .opacity(shown ? 1 : 0)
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
            withAnimation(reduceMotion ? SheetMotion.crossfade : Motion.morph) { shown = true }
        }
    }

    /// In from the side it comes from, out as a fade; only a fade under Reduce Motion.
    private var slide: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(insertion: .opacity.combined(with: .offset(x: forward ? 12 : -12)), removal: .opacity)
    }

    /// The column's width: the phone's, or a centred one on an iPad or a Mac.
    private static var column: CGFloat { 560 }
}

/// The logo at the top left.
private struct LogoBar: View {
    var body: some View {
        Logo(height: 21.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.gutter)
            .padding(.vertical, Space.base)
    }
}

/// The row above a question: Back leading, the progress bar through the questions, and a tertiary
/// action trailing (Skip, Not sure yet, Cancel).
private struct WelcomeNav<Trailing: View>: View {
    let back: (() -> Void)?
    /// The question shown, for the progress bar; nil shows none.
    let step: Welcome.Step?
    @ViewBuilder let trailing: Trailing

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // With a progress bar at accessibility sizes the action drops under the bar, so the bar
        // keeps its width.
        let below = step != nil && typeSize.isAccessibilitySize
        VStack(alignment: .trailing, spacing: 0) {
            row(trailing: !below)
            if below { trailing }
        }
        .padding(.leading, Space.hair)
        .padding(.trailing, Space.snug)
        .padding(.vertical, Space.hair)
        .frame(minHeight: 52)
    }

    private func row(trailing showTrailing: Bool) -> some View {
        HStack(spacing: Space.tight) {
            if let back {
                Button(action: back) {
                    // The app's one Back glyph (`BackItem`).
                    Image(icon: "lucide.chevron-left")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.inkStrong)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
            }
            if let step {
                ProgressView(value: Welcome.progress(step))
                    .progressViewStyle(MeterStyle(track: .tab, height: 10, fill: .brand))
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Setup")
                    .accessibilityValue("Step \(step.rawValue + 1) of \(Welcome.ASKED)")
            } else {
                Spacer(minLength: 0)
            }
            if showTrailing { trailing }
        }
    }
}

/// The screen's main action: the chunky Brand button across the column, the large pill's 52 pt.
private struct MainButton: View {
    let title: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: title).frame(maxWidth: .infinity)
        }
        .buttonStyle(ChunkyButtonStyle(height: 52))
        .disabled(!enabled)
    }
}

// MARK: - Type

/// Display, for the welcome's lines; a long name steps down to Large Title.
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
            .headingFocused()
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

/// Where VoiceOver lands on a new setup step: its heading (the setup sets it, nothing else does).
private struct HeadingFocus {
    var focus: AccessibilityFocusState<Int?>.Binding
    var page: Int
}

private extension EnvironmentValues {
    @Entry var headingFocus: HeadingFocus?
}

private extension View {
    /// Takes VoiceOver's focus when the setup reaches this heading's step.
    func headingFocused() -> some View {
        modifier(HeadingFocused())
    }
}

private struct HeadingFocused: ViewModifier {
    @Environment(\.headingFocus) private var heading

    func body(content: Content) -> some View {
        if let heading {
            content.accessibilityFocused(heading.focus, equals: heading.page)
        } else {
            content
        }
    }
}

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
