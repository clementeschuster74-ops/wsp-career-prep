import SwiftUI

// Home (the web's Progress), the landing page (src/components/report/ReportCard.tsx): the next thing to do, practice
// over time (Activity), and how ready the student is for the role they're preparing for, from how
// they've drilled (Readiness). Low scores themselves are found with the Question Bank's Score
// filter; this page stays high level. The placement test (/progress/test) is its own screen, the
// `.placementTest()` route the shell pushes (P-01); the plan dialog (/progress?plan) is the
// window's `Router.showsPlan`, opened from This week's plan line.
//
// Order, as on the web (P-65), in three groups set apart by space: the greeting; today (Practice,
// the recommended next step, This week; on iPhone the role, the next step and Recent lead, below);
// where you stand (Your level, Score trend, Mock interviews); what to work on (Weak spots, By
// topic).
//
// iPhone presentation, against the web at 375 px: this page is the Home tab (clemente's mockup;
// the spec's "Home and Explore", owner questions H1 and H2). Its title "Home" is hidden (kept for
// VoiceOver, back buttons and the app switcher), so the page starts right under the bar with the
// greeting and the role line.
// - The web's top row (P-04) leaves the page: the "…" Progress actions are the navigation bar's
//   item, then, a fixed space apart, the student's initials (the web's profile button), which open
//   Profile and settings in a sheet with a close button. No wordmark: the bar isn't titled with
//   the app's name (HIG toolbars).
// - One column, as the system's inset grouped list: each panel is a section, its heading the
//   section's header and its card the section's rows (Weak spots, By topic and Recent a row each).
//   What moved, and why: the mockup puts who you are preparing as, what to do and what
//   you just did one tap from launch. So the greeting with the role line under it (the role and
//   the level from Your level; it opens the role choice in a sheet, HomeParts), then
//   Recommended next step (text over its button), then Recent (the search's two newest, with
//   "See all" opening Search; the search's empty line with no history), then every Progress panel in the iPhone
//   Progress order: This week, Practice, Your level (level, ladder, goal line, then the two gauges
//   side by side), Score trend, Mock interviews, Weak spots, By topic. The next step and This week
//   stay above Practice (the senior review's decision 3, clemente, 2026-10-15): for a new student
//   the grid is empty and pushed the Start button under the tab bar. Whole sections move, each with its own spacing, copy
//   and behavior; VoiceOver reads them in the order shown, and the greeting keeps its one-time
//   focus (P-03).
// - By topic is the web's own stacked phone row (its ≤701 px container rules), not the table: the
//   topic name, then the level cell with "Avg" on the right, then the to-goal bar with the next
//   step's pill on the right in a steady 8.5rem / 10rem column; with nothing practiced the score and
//   bar drop out and the pill sits beside the level. At accessibility text sizes each pair stacks.
//   A card 335 pt or narrower (iPad Slide Over) gives the bar and the pill lines of their own, as
//   the web's smallest rule does. The column header is hidden, as on the web. The whole row opens
//   the topic on Your list, as the web's stretched link does.
// - "How your level is worked out" (the web's popover under the info button) opens as a system
//   sheet (no painted background: Liquid Glass at the medium detent) with the same text; "N of M
//   concepts understood" shows its explainer in a popover on a tap, since a touch screen has no
//   hover, and takes a 44 pt tall tap area without changing its look.
// - The info button beside "Your level" is 44 pt on iPhone and iPad, as the web's touch rule makes
//   every workspace button (index.css, `pointer: coarse`); the Mac's is the system's size.
// iPad and Mac follow Laptop L, in the web's order (Practice before the next step), with no role
// card, Recent or profile button (the sidebar has the profile), and one move:
// the system navigation bar shows (no longer hidden to draw the web's own header row, per Apple's
// guidelines that the system bar and its back button stay on every screen), with the inline title
// "Home" (the Mac's window title), and the "…" Progress actions move from the page's top-right
// row into its trailing item, page-level actions belonging in the toolbar (HIG toolbars); the role
// is set in Profile and settings. The greeting stays the page's first heading
// (h1, its one-time VoiceOver focus kept). Then the 1120 pt column,
// Next step two thirds beside This week, Your level's two columns, Score trend beside Mock
// interviews, and By topic as the web's five-column table (Topic, Level, Avg, To goal, Next step)
// once its card is as wide as the web's container rule (702 pt); the explainers are popovers and
// pointer tooltips (`.help`). Both popovers are the system's (Liquid Glass, no painted background),
// with the web's text.
//
// Native touches: the large title "Home", the iPhone list, `GroupBox` cards on iPad and Mac, bar
// items, system sheets and popovers, system meters; scores roll.
struct ReportCardView: View {
    @Environment(ProgressStore.self) private var progressStore
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goalsStore
    @Environment(LearnerStore.self) private var learnerStore
    @Environment(Router.self) private var router
    @Environment(\.content) private var content
    @Environment(\.isRegularWidth) private var isRegularWidth
    /// False while the welcome covers the app: the greeting's focus waits for it (P-03).
    @Environment(\.shellRevealed) private var revealed

    /// The workspace's width, inside any safe-area insets (sets the gutter and breakpoints).
    @State private var width: CGFloat = 0
    /// The column's own width, as proposed inside the gutters and the 1120 cap: what the side by
    /// side panels and the By topic table divide. Measured from the proposal, never from the
    /// content, so a wide child can't feed back into it and push the page past the window.
    @State private var column: CGFloat = 0
    /// The greeting takes VoiceOver focus once, when the page first shows (P-03).
    @State private var greeted = false
    @AccessibilityFocusState private var greetingFocused: Bool

    /// The shell's `openLesson`, for Recent's study sessions (as the Search tab opens them).
    let onOpenLesson: ((String) -> Void)?

    // Explicit: the private state would make the memberwise init file-private.
    init(onOpenLesson: ((String) -> Void)? = nil) {
        self.onOpenLesson = onOpenLesson
    }

    /// The web's breakpoints are on the viewport, which beside the sidebar is the workspace plus
    /// the sidebar's 240 pt.
    private var viewport: CGFloat { isRegularWidth ? width + 240 : width }
    private var lg: Bool { isRegularWidth && viewport >= 1024 }
    private var md: Bool { isRegularWidth && viewport >= 768 }
    /// The workspace gutter: 12 pt on phones, clamp(28px, 3.5vw, 64px) of the viewport wider.
    private var gutter: CGFloat { isRegularWidth ? min(64, max(28, viewport * 0.035)) : 12 }

    var body: some View {
        page
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width - $0.safeAreaInsets.leading - $0.safeAreaInsets.trailing
            } action: { width = $0 }
            .background(.page)
            // Leaving Progress leaves /progress?plan on the web: a plan dialog asked for and not shown
            // yet (no plan, or no date) doesn't open later by surprise.
            .onDisappear { router.showsPlan = false }
            .navigationTitle(Page.progress.label)
            #if os(iOS)
            // One compact bar. On iPhone the greeting takes the hidden title's place (below).
            .toolbarTitleDisplayMode(.inline)
            #endif
            // The "…" Progress actions are the bar's trailing item (the Mac's toolbar), page-level
            // actions belonging in the toolbar (HIG toolbars). On iPhone the profile's initials follow,
            // a fixed space apart, without glass of their own; iPad and Mac have the sidebar's.
            .toolbar {
                ScreenControls { ProgressMenu() }
                #if os(iOS)
                if !isRegularWidth {
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                    ProfileBarItem()
                }
                #endif
            }
    }

    @ViewBuilder private var page: some View {
        let progress = progressStore.state
        let role = roles.role
        let card = Readiness.reportCard(role, roles.depth, progress.drills, in: content)
        let weak = WeakLessons.useWeakLessons(progress, in: content)
        let returning = ReportCardRules.returning(progress)
        let first = ReportCardRules.firstName(Student.studentName(learnerStore.learner.name))
        let steps = NextStep.nextSteps(card, progress, role, goalsStore.goals, weak, in: content)
        let learner = NextStep.learnerSummary(card, progress, role, goalsStore.goals, weak, in: content)
        let nextStep = NextStepPanel(steps: steps, body: NextStep.requestBody(steps, learner), wide: isRegularWidth)

        #if os(iOS)
        if !isRegularWidth {
            // iPhone Home (clemente's mockup): one grouped list. The greeting, the role, the next step
            // and recent work lead, then This week and Practice (decision 3) and the rest in order.
            List {
                // One first row: the greeting, then the role and its level, which opens the role
                // choice (the design thread's Home, 2026-10-16: no separate "Preparing for" card).
                // Text on the page, not a card; both wrap at large text.
                SwiftUI.Section {
                    // No gap: the role line's 44 pt target holds the space under the greeting.
                    VStack(alignment: .leading, spacing: 0) {
                        greetingLine(returning: returning, first: first)
                            .fixedSize(horizontal: false, vertical: true)
                        RoleLine(level: card.overall.level.rawValue)
                    }
                    .listRowInsets(.vertical, 0)
                }
                .listRowBackground(Color.clear)
                nextStep
                RecentActivity(onOpenLesson: onOpenLesson)
                ThisWeek(progress: progress)
                PracticeView(progress: progress)
                Panel(title: "Your level", action: {
                    HowItWorks(role: role)
                }, content: {
                    LevelBody(measure: card.overall, twoColumns: false)
                })
                ScoreTrendView(progress: progress)
                MockSummary(progress: progress)
                WeakSpots(weak: weak)
                Panel(title: "By topic") {
                    TopicTable(
                        grades: card.topics,
                        progress: progress,
                        table: false,
                        rowWidth: 0,
                        actionColumn: Self.actionColumn(card: width - 32)
                    )
                }
            }
            .listStyle(.insetGrouped)
            // The first screen is a whole page (clemente, 2026-10-16, "like Instagram", "show
            // everything possible"): the greeting and role, the next step, Recent and This week
            // above the tab bar on a 390 x 844 phone, the rest a scroll away. The design thread's
            // spacing makes that room: 12 between sections, 28 pt headers, 14/16 card padding.
            .listSectionSpacing(12)
            .environment(\.defaultMinListHeaderHeight, 28)
            // No empty band above the greeting where the hidden title was: the list's own top
            // margin is the only gap under the bar (clemente, 2026-10-16, "show everything possible").
            .contentMargins(.top, 4, for: .scrollContent)
            .scrollContentBackground(.hidden)
            .environment(\.panelsInList, true)
            // The visible "Home" goes (clemente, 2026-10-16, "same here for home"); the greeting,
            // the page's first row, wraps whole at any name and size. The title stays for
            // VoiceOver, back buttons and the app switcher.
            .toolbar(removing: .title)
        } else {
            cards(progress: progress, role: role, card: card, weak: weak, returning: returning, first: first, nextStep: nextStep)
        }
        #else
        cards(progress: progress, role: role, card: card, weak: weak, returning: returning, first: first, nextStep: nextStep)
        #endif
    }

    /// iPad and Mac: the web's page at Laptop L, the panels as cards in its order and columns.
    private func cards(
        progress: Progress.State, role: String, card: Readiness.ReportCard, weak: [WeakLessons.Entry],
        returning: Bool, first: String, nextStep: NextStepPanel
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear
                    .frame(height: 0)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { column = $0 }
                greeting(returning: returning, first: first)

                // The web's order on iPad and Mac: Practice, then the next step beside this week.
                PracticeView(progress: progress)
                    .padding(.top, 40)
                pair(lead: { nextStep }, trail: { ThisWeek(progress: progress) })
                    .padding(.top, 32)

                // Where you stand: the level for the role, always with what it's based on.
                Panel(title: "Your level", action: {
                    HowItWorks(role: role)
                }, content: {
                    LevelBody(measure: card.overall, twoColumns: md)
                })
                .padding(.top, 48)

                pair(lead: {
                    ScoreTrendView(progress: progress)
                }, trail: {
                    MockSummary(progress: progress)
                })
                .padding(.top, 32)

                // What to work on.
                WeakSpots(weak: weak)
                    .padding(.top, 48)

                Panel(title: "By topic") {
                    TopicTable(
                        grades: card.topics,
                        progress: progress,
                        table: column >= 702,
                        rowWidth: max(0, column - 42),
                        actionColumn: Self.actionColumn(card: column)
                    )
                }
                .padding(.top, 32)
            }
            // Both bounds on each frame: the column takes the width offered (at most 1120) even if
            // a child asks for more, so no child can widen the scroll content past the window and
            // hold it there through the measured widths (the Mac's cut-off Progress).
            .frame(minWidth: 0, maxWidth: 1120, alignment: .leading)
            .padding(.horizontal, gutter)
            .padding(.top, 40)
            .padding(.bottom, 64)
            .frame(minWidth: 0, maxWidth: .infinity)
        }
    }

    /// The stacked By topic row's steady action column: 10rem, 8.5rem when the card is 381 pt or
    /// narrower, none at 335 or narrower (index.css's container rules).
    private static func actionColumn(card: CGFloat) -> CGFloat? {
        card <= 335 ? nil : card <= 381 ? 136 : 160
    }

    // MARK: Greeting

    /// "Welcome, John" / "Welcome back, John" and the line under it (P-02). The web's
    /// clamp(36px, 8vw, 60px) and clamp(20px, 3.4vw, 26px).
    private func greeting(returning: Bool, first: String) -> some View {
        let big = min(60, max(36, viewport * 0.08))
        let sub = min(26, max(20, viewport * 0.034))
        return VStack(alignment: .leading, spacing: 8) {
            greetingLine(returning: returning, first: first, size: big)
                .fixedSize(horizontal: false, vertical: true)
            Text(ReportCardRules.subline(returning: returning))
                .font(.inter(.regular, size: sub, relativeTo: .title2))
                .foregroundStyle(.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The greeting itself, the page's first heading: display size on iPad and Mac; on iPhone 20 pt
    /// semibold over the role line, the role line and the next step right under it saying the
    /// rest (clemente, 2026-10-16, compact top; logged in web-fixes).
    private func greetingLine(returning: Bool, first: String, size: CGFloat? = nil) -> some View {
        Text(verbatim: ReportCardRules.greeting(returning: returning, first: first))
            .font(.inter(.semibold, size: size ?? 20, relativeTo: size == nil ? .title3 : .largeTitle))
            .tracking(size.map { -0.025 * $0 } ?? -0.3)
            .foregroundStyle(.inkStrong)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHeading(.h1)
            .accessibilityFocused($greetingFocused)
            .task(id: revealed) {
                // Opening on Progress starts VoiceOver on the greeting, as a question's page does on
                // its title; once, so coming back from another page leaves focus where the student put
                // it. Not behind the welcome: it waits until the app shows.
                guard revealed, !greeted else { return }
                greeted = true
                try? await Task.sleep(for: .milliseconds(500))
                greetingFocused = true
            }
    }

    /// Two panels in the web's `lg:grid-cols-3`: the first spans two columns beside the third, the
    /// same height; narrower, one over the other (`gap-y-8`).
    @ViewBuilder
    private func pair<Lead: View, Trail: View>(@ViewBuilder lead: () -> Lead, @ViewBuilder trail: () -> Trail) -> some View {
        if lg && column > 0 {
            let third = max(0, (column - 48) / 3)
            HStack(alignment: .top, spacing: 24) {
                lead().frame(width: third * 2 + 24).frame(maxHeight: .infinity, alignment: .top)
                trail().frame(width: third).frame(maxHeight: .infinity, alignment: .top)
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 32) {
                lead()
                trail()
            }
        }
    }
}

// MARK: - Rules

/// The page's decisions as plain values, so ReportCardViewTests can hold them to the web's
/// rendered page (Apple/scripts/goldens/report-card.json).
enum ReportCardRules {
    /// Anything practiced, studied, talked through or interviewed: the greeting says "back".
    nonisolated static func returning(_ p: Progress.State) -> Bool {
        !p.drills.isEmpty || !p.sessions.isEmpty || !p.conversations.isEmpty || !p.mocks.isEmpty
    }

    /// `useStudentName().split(' ')[0]`.
    nonisolated static func firstName(_ name: String) -> String {
        name.split(separator: " ", omittingEmptySubsequences: false).first.map(String.init) ?? ""
    }

    nonisolated static func greeting(returning: Bool, first: String) -> String {
        "\(returning ? "Welcome back" : "Welcome"), \(first)"
    }

    nonisolated static func subline(returning: Bool) -> String {
        returning ? "Pick up where you left off." : "Start with the next step below."
    }

    /// The top level, the goal.
    nonisolated static var goal: String { Readiness.LEVELS[Readiness.LEVELS.count - 1].rawValue }

    /// The line under the ladder: "Goal: Managing Director." then what's left.
    nonisolated static func goalLine(_ m: Readiness.Measure) -> String {
        "Goal: \(goal). \(Readiness.goalText(m))"
    }

    /// `Math.round` for the non-negative values here.
    nonisolated static func round(_ x: Double) -> Int { Int((x).rounded(.toNearestOrAwayFromZero)) }

    /// A rung's fill in percent: full below the current level, at least 4% on it, empty above.
    nonisolated static func ladderFill(_ i: Int, index: Int, progress: Double) -> Int {
        i < index ? 100 : i == index ? max(4, round(progress * 100)) : 0
    }

    nonisolated static func coverage(_ m: Readiness.Measure) -> String { "\(round(m.coverage * 100))%" }
    nonisolated static func coverageDetail(_ m: Readiness.Measure) -> String {
        "\(m.practiced) of \(m.total) always- and usually-asked questions"
    }
    nonisolated static func strength(_ m: Readiness.Measure) -> String {
        m.strength.map { String(format: "%.1f", $0) } ?? "—"
    }
    nonisolated static let STRENGTH_DETAIL = "Average latest score on them"

    nonisolated static func weakNote(any: Bool) -> String {
        any
            ? "Ideas you've missed on more than one question. Study them with the tutor."
            : "Ideas you miss on more than one question show up here, each with the study session that teaches it."
    }

    nonisolated static var topicsNote: String {
        "Each topic on your list and its next step toward \(goal)."
    }

    nonisolated static let CONCEPTS_NOTE = "Ideas behind these questions you’ve shown you understand, in a study session or your drills"

    /// The level cell's first line, and whether it is the muted "Not graded" / "Not tested".
    nonisolated static func levelText(_ t: Readiness.TopicGrade) -> (text: String, muted: Bool) {
        if !t.graded { return ("Not graded", true) }
        if t.practiced > 0 { return (t.level.rawValue, false) }
        return ("Not tested", true)
    }

    nonisolated static func countText(_ t: Readiness.TopicGrade) -> String {
        t.graded
            ? "\(t.practiced) of \(t.total) practiced"
            : "\(t.extraPracticed) of \(t.extra) \(QuestionMeta.TIER_LABEL[.sometimes]!.label.lowercased())"
    }

    /// The topic's concepts understood, over every study session of the topic.
    nonisolated static func concepts(_ topic: String, _ p: Progress.State, in catalog: Catalog) -> Focus.Understood {
        Focus.conceptsUnderstood(
            Curriculum.sections(topic, in: catalog).flatMap { $0.lessons.map(\.id) },
            p.drills, p.sessions, in: catalog
        )
    }

    nonisolated static func conceptsText(_ u: Focus.Understood) -> String? {
        u.total > 0 ? "\(u.understood) of \(u.total) concepts understood" : nil
    }

    /// The average shown: a graded topic's strength to one decimal; nil shows a dash.
    nonisolated static func average(_ t: Readiness.TopicGrade) -> String? {
        guard t.graded, let s = t.strength else { return nil }
        return String(format: "%.1f", s)
    }

    nonisolated static func started(_ t: Readiness.TopicGrade) -> Bool { t.practiced + t.extraPracticed > 0 }

    nonisolated static func toGoal(_ t: Readiness.TopicGrade) -> String { "\(round(t.goalProgress * 100))% to goal" }

    /// `useRecommendedStep`'s choice: the AI's pick with its reason when it names one of the steps,
    /// otherwise the rules' first.
    nonisolated static func recommended(_ steps: [NextStep.Step], pickId: String?, reason: String?) -> (step: NextStep.Step, reason: String?)? {
        if let pickId, let reason, let chosen = steps.first(where: { $0.id == pickId }) {
            return (chosen, reason)
        }
        return steps.first.map { ($0, nil) }
    }
}

// MARK: - Navigation

extension Router {
    /// The web's `navigate(to)` for an in-app address a step or action carries.
    fileprivate func go(_ to: String, in catalog: Catalog) {
        openLink(DeepLinks.Location(to), in: catalog)
    }
}

// MARK: - Recommended next step

/// The one thing to do next (NextStep): the AI's pick with why, or the rules' first step (P-17).
/// The AI is asked a second after what it would be asked settles, at most once per request (the
/// pick is cached in NextStep), and never blocks the rule-based step, which shows meanwhile.
private struct NextStepPanel: View {
    let steps: [NextStep.Step]
    /// `requestBody(steps, learner)`: what the AI is asked, and the cache's key.
    let body_: String
    let wide: Bool

    init(steps: [NextStep.Step], body: String, wide: Bool) {
        self.steps = steps
        self.body_ = body
        self.wide = wide
    }

    @Environment(Router.self) private var router
    @Environment(\.content) private var content
    @Environment(\.panelsInList) private var inList

    private struct Asked: Equatable {
        let body: String
        let pickId: String?
        let reason: String?
    }
    @State private var asked: Asked?

    var body: some View {
        let cached = NextStep.cachedPick(body_)?.pick
        let pick: (id: String?, reason: String?) =
            asked?.body == body_ ? (asked?.pickId, asked?.reason) : (cached?.id, cached?.reason)
        let chosen = ReportCardRules.recommended(steps, pickId: pick.id, reason: pick.reason)
        Group {
            if !inList {
                Panel(title: "Recommended next step", action: { EmptyView() }, content: {
                    if let chosen { stepContent(chosen.step, reason: chosen.reason) }
                })
            } else {
                // The iPhone Home list (the prototype's compact top): the heading is the card's Brand kicker, not
                // a header row above it, still a heading to VoiceOver.
                SwiftUI.Section {
                    if let chosen {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Recommended next step")
                                .font(.inter(.semibold, size: 13, relativeTo: .footnote))
                                .foregroundStyle(.brand)
                                .accessibilityAddTraits(.isHeader)
                            stepContent(chosen.step, reason: chosen.reason)
                        }
                        .listRowInsets(.homeCard)
                    }
                }
                .listRowBackground(Color.surface)
            }
        }
        .task(id: body_) {
            if NextStep.cachedPick(body_) != nil { return }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let reply = await NextStep.askNextStep(body_)
            guard !Task.isCancelled else { return }
            asked = Asked(body: body_, pickId: reply?.id, reason: reply?.reason)
        }
    }

    @ViewBuilder
    private func stepContent(_ step: NextStep.Step, reason: String?) -> some View {
        let text = VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: step.title)
                .font(.inter(.semibold, size: 18, relativeTo: .headline))
                .foregroundStyle(.inkStrong)
            Text(verbatim: step.detail)
                .font(.inter(.regular, size: 13, relativeTo: .footnote))
                .foregroundStyle(.cardBody)
                .padding(.top, 4)
            if let reason {
                Text("\(Text(verbatim: reason)) \(Text("· Picked by AI").foregroundStyle(.muted))")
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.cardBody)
                    .padding(.top, 8)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)

        let button = Button {
            router.go(step.action.to, in: content)
        } label: {
            HStack(spacing: 8) {
                Text(verbatim: step.action.label)
                Image(icon: "lucide.arrow-right")
                    .accessibilityHidden(true)
            }
            // Full width in the iPhone Home card, the one next action in thumb reach (design
            // prototype's Home); its own width elsewhere, as on the web.
            .frame(maxWidth: inList ? .infinity : nil)
            // The web's `text-[14px]` on this one button, where the other pills are 13. It sits on
            // the label, because `pillButton` sets the pill's own font inside itself.
            .font(.inter(.medium, size: 14, relativeTo: .subheadline))
        }
        .pillButton(.primary)

        // The web's `flex-wrap`: the text's 320 px basis beside the button where there's room.
        if wide {
            HStack(alignment: .center, spacing: 16) {
                text
                button
            }
            .frame(maxHeight: .infinity)
        } else {
            // 12 above the button in the Home list's tighter card (design thread, 2026-10-16).
            VStack(alignment: .leading, spacing: inList ? 12 : 16) {
                text
                button
            }
        }
    }
}

// MARK: - Your level

private struct LevelBody: View {
    let measure: Readiness.Measure
    let twoColumns: Bool

    var body: some View {
        let level = VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: measure.level.rawValue)
                .font(.inter(.semibold, size: 22, relativeTo: .title2))
                .foregroundStyle(.inkStrong)
            Ladder(index: measure.levelIndex, progress: measure.progress)
                .padding(.top, 12)
            // The goal is the top level; the others are milestones on the way.
            Text("\(Text("Goal: \(ReportCardRules.goal).").font(.inter(.medium, size: 13, relativeTo: .footnote)).foregroundStyle(.inkStrong)) \(Text(verbatim: Readiness.goalText(measure)))")
                .font(.inter(.regular, size: 13, relativeTo: .footnote))
                .foregroundStyle(.cardBody)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 560, alignment: .leading)
                .padding(.top, 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        // What the level rests on.
        let gauges = HStack(alignment: .top, spacing: 24) {
            LevelFigure(
                label: "Coverage",
                value: ReportCardRules.coverage(measure),
                share: measure.coverage,
                detail: ReportCardRules.coverageDetail(measure)
            )
            LevelFigure(
                label: "Strength",
                value: ReportCardRules.strength(measure),
                share: (measure.strength ?? 0) / 10,
                detail: ReportCardRules.STRENGTH_DETAIL
            )
        }

        if twoColumns {
            HStack(alignment: .center, spacing: 40) {
                level
                gauges.frame(maxWidth: 300)
            }
        } else {
            VStack(alignment: .leading, spacing: 20) {
                level
                gauges
            }
        }
    }
}

/// The four levels in a row, the current one marked and filled as far as they've come toward the
/// next (P-45). Each rung is the system meter (`Bar`).
private struct Ladder: View {
    let index: Int
    let progress: Double

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At accessibility sizes four columns are too narrow for "Managing Director": the levels
        // stack, each a full-width bar over its whole name (Dynamic Type, not a tap).
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 6))
        layout {
            ForEach(Array(Readiness.LEVELS.enumerated()), id: \.element) { i, level in
                VStack(alignment: .leading, spacing: 6) {
                    Bar(value: Double(ReportCardRules.ladderFill(i, index: index, progress: progress)) / 100)
                    Text(verbatim: level.rawValue)
                        .font(.inter(i == index ? .medium : .regular, size: 11.5, relativeTo: .caption))
                        .foregroundStyle(i == index ? Color.inkStrong : Color.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(i == index ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Levels")
    }
}

/// A figure with a thin bar under it: the number says how it's going, the bar how full (P-48).
private struct LevelFigure: View {
    let label: String
    let value: String
    let share: Double
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(.inter(.regular, size: 12, relativeTo: .caption))
                .foregroundStyle(.cardBody)
            Text(verbatim: value)
                .font(.inter(.semibold, size: 20, relativeTo: .title3))
                .monospacedDigit()
                .foregroundStyle(.inkStrong)
                .contentTransition(.numericText())
            Bar(value: share)
                .padding(.top, 6)
            Text(verbatim: detail)
                .font(.inter(.regular, size: 11.5, relativeTo: .caption))
                .foregroundStyle(.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// How the level is worked out (P-49): the info button at the top right of Your level. A popover on
/// iPad and Mac, as on the web; a sheet on iPhone.
private struct HowItWorks: View {
    let role: String
    @Environment(\.isRegularWidth) private var isRegularWidth
    @State private var open = false

    var body: some View {
        // The quiet pill as an icon: 44 pt on iPhone and iPad (index.css's touch rule), the Mac's
        // own size there.
        Button {
            open.toggle()
        } label: {
            Label {
                Text("How your level is worked out")
            } icon: {
                // The web's Info at 16 px, stroke 2, in Icon Muted.
                Image(icon: "lucide.info")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.iconMuted)
            }
        }
        .labelStyle(.iconOnly)
        .pillButton(.quiet)
        .popover(isPresented: Binding(get: { open && isRegularWidth }, set: { open = $0 }), arrowEdge: .bottom) {
            ScrollView {
                LevelExplanation(role: role).padding(16)
            }
            .frame(width: 340)
            .frame(maxHeight: 520)
        }
        .sheet(isPresented: Binding(get: { open && !isRegularWidth }, set: { open = $0 })) {
            NavigationStack {
                ScrollView {
                    LevelExplanation(role: role)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                }
                .navigationTitle("How your level is worked out")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    // The system's close button, as the plan sheet has (Esc presses it).
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { open = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }
}

/// The popover's text, the web's copy exactly.
private struct LevelExplanation: View {
    let role: String

    private func strong(_ s: String) -> Text {
        Text(s).font(.inter(.medium, size: 12.5, relativeTo: .caption)).foregroundStyle(.inkStrong)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your level rests on the \(strong("always- and usually-asked questions")) for \(Text(verbatim: role)), the same list Questions opens on.")
            Text("\(strong("Coverage")) is how many of them you’ve practiced. \(strong("Strength")) is your average latest score on those.")
            Text("The levels:")
            VStack(alignment: .leading, spacing: 4) {
                Text("Analyst: 25% covered, averaging 6+")
                Text("Associate: 60% covered, averaging 7.5+")
                Text("Managing Director: every always-asked question practiced with none under 5, 90% of the usually-asked ones, averaging \(Text(verbatim: "\(Readiness.GOAL_AVERAGE)"))+ (at Comprehensive depth, also a quarter of the sometimes-asked ones)")
            }
            Text("Managing Director is the goal; the others are milestones on the way. Each topic’s next step gets you closer to it: practice its questions, then raise your average, then (at Comprehensive depth) practice some of its sometimes-asked ones.")
            Text("Each topic gets its level the same way, from its own questions. A topic with only sometimes-asked questions for your role isn’t graded.")
        }
        .font(.inter(.regular, size: 12.5, relativeTo: .caption))
        .foregroundStyle(.cardBody)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Weak spots

/// Concepts missed across drills and mock interviews, each with the study session that teaches it
/// (P-55, P-56).
private struct WeakSpots: View {
    let weak: [WeakLessons.Entry]
    @Environment(Router.self) private var router
    @Environment(\.panelsInList) private var inList

    var body: some View {
        Panel(title: "Weak spots") {
            Text(ReportCardRules.weakNote(any: !weak.isEmpty))
                .font(.inter(.regular, size: 12, relativeTo: .caption))
                .foregroundStyle(.cardBody)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !weak.isEmpty {
                // The web's mt-2 in a card; in the list, the system's row spacing.
                PanelRows(weak, id: \.lesson, row: row)
                    .padding(.top, inList ? 0 : 8)
            }
        }
    }

    private func row(_ entry: WeakLessons.Entry) -> some View {
        let concepts = Text(verbatim: entry.concepts.joined(separator: " · "))
            .font(.inter(.regular, size: 13.5, relativeTo: .subheadline))
            .foregroundStyle(.ink)
            .fixedSize(horizontal: false, vertical: true)
        let study = Button {
            router.open(.studySession(lesson: entry.lesson))
        } label: {
            HStack(spacing: 6) {
                Text("Study it")
                Image(icon: "lucide.arrow-right")
                    .font(.system(size: 12, weight: .medium))
                    .accessibilityHidden(true)
            }
        }
        .pillButton(.secondary)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                concepts.frame(maxWidth: .infinity, alignment: .leading)
                study
            }
            VStack(alignment: .leading, spacing: 8) {
                concepts
                study
            }
        }
        // In the list, the system's row insets.
        .padding(.vertical, inList ? 0 : 10)
    }
}

// MARK: - By topic

/// Each topic on the list and its next step toward the goal (P-58 to P-62): the web's table where
/// its card is wide enough, its stacked phone rows otherwise. The note, the header and the rows are
/// separate views, so in the iPhone Home list each is its own row.
private struct TopicTable: View {
    let grades: [Readiness.TopicGrade]
    let progress: Progress.State
    let table: Bool
    /// The rows' width, for the table's fractional columns.
    let rowWidth: CGFloat
    let actionColumn: CGFloat?

    /// The table's columns: minmax(9rem, 1fr) 132px 56px minmax(104px, 0.5fr) 10rem, gap 16.
    private var columns: TopicColumns {
        let free = max(0, rowWidth - 132 - 56 - 160 - 4 * 16)
        return TopicColumns(name: max(144, free * 2 / 3), goal: max(104, free / 3))
    }

    @Environment(\.panelsInList) private var inList

    var body: some View {
        Text(ReportCardRules.topicsNote)
            .font(.inter(.regular, size: 12, relativeTo: .caption))
            .foregroundStyle(.cardBody)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        if table {
            HStack(spacing: 16) {
                Text("Topic").frame(width: columns.name, alignment: .leading)
                Text("Level").frame(width: 132, alignment: .leading)
                Text("Avg").frame(width: 56, alignment: .leading)
                Text("To goal").frame(width: columns.goal, alignment: .leading)
                Text("Next step").frame(width: 160, alignment: .trailing)
            }
            .font(.inter(.regular, size: 11.5, relativeTo: .caption))
            .foregroundStyle(.muted)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .accessibilityHidden(true)
        }
        PanelRows(grades, id: \.topic) { grade in
            TopicRow(grade: grade, progress: progress, columns: table ? columns : nil, actionColumn: actionColumn)
        }
        // The last row's padding sits on the card's own in a card.
        .padding(.bottom, inList ? 0 : -8)
    }
}

private struct TopicColumns {
    let name: CGFloat
    let goal: CGFloat
}

/// A topic on the list, opening it on Your list. The level, with how many of its always- and
/// usually-asked questions are practiced and how many of its concepts are understood, the average
/// on them, then one thing to do: whichever of practicing more or scoring higher holds the topic
/// back, opening Your list on just those questions. A topic with only sometimes-asked questions for
/// the role (Comprehensive depth) isn't graded; its action is practicing those.
private struct TopicRow: View {
    let grade: Readiness.TopicGrade
    let progress: Progress.State
    /// The table's column widths; nil stacks the row (phones).
    let columns: TopicColumns?
    /// The stacked row's second column, `minmax(max-content, 10rem)`: every bar the same length.
    /// nil on the narrowest cards (≤335), where the bar and the pill take lines of their own.
    let actionColumn: CGFloat?

    @Environment(Router.self) private var router
    @Environment(\.content) private var content
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The pill's arrow grows with its text.
    @ScaledMetric(relativeTo: .footnote) private var arrowSize: CGFloat = 12
    @Environment(\.panelsInList) private var inList

    private var t: Readiness.TopicGrade { grade }

    var body: some View {
        let action = NextStep.topicAction(t, progress.drills)
        let concepts = ReportCardRules.concepts(t.topic, progress, in: content)
        let avg = ReportCardRules.average(t)
        let started = ReportCardRules.started(t)

        SwiftUI.Group {
            if let columns {
                HStack(alignment: .center, spacing: 16) {
                    name.frame(width: columns.name, alignment: .leading)
                    levelCell(concepts).frame(width: 132, alignment: .leading)
                    average(avg, label: false).frame(width: 56, alignment: .leading)
                    SwiftUI.Group {
                        if started { goal } else { dash }
                    }
                    .frame(width: columns.goal, alignment: .leading)
                    next(action).frame(width: 160, alignment: .trailing)
                }
                .padding(.vertical, 12)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    name
                    if actionColumn == nil {
                        // Empty cells drop out; the bar and the pill each take the full width.
                        if avg == nil {
                            levelCell(concepts)
                        } else {
                            pairRow(levelCell(concepts), average(avg, label: true))
                        }
                        if started { goal }
                        next(action).frame(maxWidth: .infinity, alignment: .trailing)
                    } else if avg == nil && !started {
                        pairRow(levelCell(concepts), next(action))
                    } else {
                        pairRow(levelCell(concepts), average(avg, label: true).opacity(avg == nil ? 0 : 1).accessibilityHidden(avg == nil))
                        pairRow(SwiftUI.Group { if started { goal } }, next(action))
                    }
                }
                // In the list, the system's row insets.
                .padding(.vertical, inList ? 0 : 14)
            }
        }
        // The name is the row's link, stretched over it; the actions sit above it.
        .contentShape(.rect)
        .onTapGesture(perform: openTopic)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .contain)
    }

    /// Two cells side by side, the second at the end, the first wrapping in what's left (the web's
    /// grid); one over the other at accessibility text sizes.
    @ViewBuilder
    private func pairRow(_ a: some View, _ b: some View) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                a
                b
            }
        } else {
            HStack(alignment: .center, spacing: 12) {
                a.frame(maxWidth: .infinity, alignment: .leading)
                b.frame(minWidth: actionColumn ?? 0, alignment: .trailing)
            }
        }
    }

    private func openTopic() {
        var view = QuestionView()
        view.yours = true
        view.topic = t.topic
        router.go(Routes.questionsUrl(view), in: content)
    }

    private var name: some View {
        Button(action: openTopic) {
            Text(verbatim: t.topic)
                .font(.inter(.medium, size: 14, relativeTo: .subheadline))
                .foregroundStyle(.inkStrong)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
    }

    /// The milestone reached, with how many of the topic's questions are practiced under it.
    private func levelCell(_ concepts: Focus.Understood) -> some View {
        let level = ReportCardRules.levelText(t)
        return VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: level.text)
                .font(.inter(level.muted ? .regular : .medium, size: 13, relativeTo: .footnote))
                .foregroundStyle(level.muted ? Color.muted : Color.inkStrong)
            Text(verbatim: ReportCardRules.countText(t))
                .font(.inter(.regular, size: 11.5, relativeTo: .caption))
                .monospacedDigit()
                .foregroundStyle(.muted)
            if let text = ReportCardRules.conceptsText(concepts) {
                ConceptsNote(text: text)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The average; the stacked row labels it "Avg" once the header is gone.
    private func average(_ avg: String?, label: Bool) -> some View {
        HStack(spacing: 0) {
            if label { Text("Avg ").foregroundStyle(.muted) }
            if let avg {
                Text(verbatim: avg).foregroundStyle(.ink)
            } else {
                Text(verbatim: "—").foregroundStyle(.muted)
            }
        }
        .font(.inter(.regular, size: 13, relativeTo: .footnote))
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(avg.map { "Average score \($0)" } ?? "Average score none yet")
    }

    private var goal: some View {
        VStack(alignment: .leading, spacing: 4) {
            Bar(value: t.goalProgress)
            Text(verbatim: ReportCardRules.toGoal(t))
                .font(.inter(.regular, size: 11.5, relativeTo: .caption))
                .monospacedDigit()
                .foregroundStyle(.muted)
        }
        .accessibilityElement(children: .combine)
    }

    private var dash: some View {
        Text(verbatim: "—")
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
            .foregroundStyle(.muted)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func next(_ action: NextStep.Action?) -> some View {
        if let action {
            Button {
                router.go(action.to, in: content)
            } label: {
                HStack(spacing: 6) {
                    Text(verbatim: action.label)
                    Image(icon: "lucide.arrow-right")
                        .font(.system(size: arrowSize, weight: .medium))
                        .accessibilityHidden(true)
                }
            }
            .pillButton(.secondary)
            .accessibilityLabel("\(action.label): \(t.topic)")
        } else {
            HStack(spacing: 4) {
                Image(icon: "lucide.check")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.levelEasy)
                    .accessibilityHidden(true)
                Text("Done")
                    .font(.inter(.medium, size: 12, relativeTo: .caption))
                    .foregroundStyle(.inkStrong)
            }
            .frame(minHeight: 44)
        }
    }
}

/// "N of M concepts understood" with its explainer (P-60): a pointer tooltip on iPad and Mac, and a
/// popover on a tap or a keyboard press everywhere.
private struct ConceptsNote: View {
    let text: String
    @State private var shown = false

    var body: some View {
        Button {
            shown.toggle()
        } label: {
            Text(verbatim: text)
                .font(.inter(.regular, size: 11.5, relativeTo: .caption))
                .monospacedDigit()
                .foregroundStyle(.muted)
                .underline(pattern: .dot)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                #if os(iOS)
                // Web fix: the web's line is an 11.5 px span under 44 tall. A real 44 pt frame,
                // inside its own row (a hit shape padded past the row never gets the touch); the
                // text keeps its size.
                .frame(minHeight: 44, alignment: .leading)
                #endif
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .help(ReportCardRules.CONCEPTS_NOTE)
        .accessibilityHint(ReportCardRules.CONCEPTS_NOTE)
        .popover(isPresented: $shown, arrowEdge: .bottom) {
            // The web's Tooltip text, at most 240 wide, in the system's popover.
            Text(ReportCardRules.CONCEPTS_NOTE)
                .textStyle(.caption)
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 240, alignment: .leading)
                .padding(12)
                .presentationCompactAdaptation(.popover)
        }
    }
}

#Preview {
    @Previewable @State var router = Router()
    let chats = ChatStore(fileURL: nil)
    NavigationStack {
        ReportCardView()
    }
    .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
    .environment(ProgressStore(fileURL: nil))
    .environment(RoleStore(defaults: nil))
    .environment(GoalsStore(defaults: nil))
    .environment(LearnerStore(defaults: nil))
    .environment(DraftStore(defaults: nil))
    .environment(AppearanceStore(defaults: nil))
    .environment(chats)
    .environment(CoachBridge(router: router, chats: chats))
    .environment(router)
}
