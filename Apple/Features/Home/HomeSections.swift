import SwiftUI

// Home's titled sections (src/components/home/Home.tsx), in the redesign's one pattern (Figma
// "Redesign · Home"): a Title 1 heading, 40 pt of space above it and 12 below, over a grouped card
// of rows or one card of its own. Up next is what the hero used to offer instead; Pick up where you
// left off is Quick actions; Your progress holds the counts, the score trend, Weak spots and Mock
// interviews; By topic and Upcoming dates are files of their own.
//
// Native touches: whole-row buttons with one accessibility name, the system's header trait.

/// A section's heading: Title 1 at the left, at most one action at the right.
struct HomeSectionHeader<Trailing: View>: View {
    let title: String
    let trailing: Trailing

    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: String, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.trailing = trailing()
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.hair))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Space.snug))
        layout {
            Text(title)
                .textStyle(.title1)
                .foregroundStyle(.inkStrong)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            trailing
        }
        .frame(minHeight: 32)
    }
}

extension HomeSectionHeader where Trailing == EmptyView {
    init(_ title: String) {
        self.init(title, trailing: { EmptyView() })
    }
}

/// A heading's action: the tertiary pill (Prep Cyan words, 44 pt tall), its text flush with the
/// edge it sits on.
struct SectionLink: View {
    let title: String
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(title, action: action)
            .pillButton(.tertiary)
            .padding(typeSize.isAccessibilitySize ? .leading : .trailing, -8)
    }
}

extension View {
    /// A grouped card (Figma "Card group"): Card fill, a hairline, 20 pt continuous corners.
    func homeGroupCard() -> some View {
        background(Color.card, in: .rect(cornerRadius: Corner.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(Color.cardBorder))
    }
}

// MARK: - Up next and Pick up where you left off

/// One row of Up next or Pick up where you left off.
private struct UpRow {
    let icon: String
    let title: String
    let detail: String?
    let to: String
    /// VoiceOver's name for the row.
    let label: String

    init(_ q: HomeRules.Quick) {
        icon = q.icon
        title = q.title
        detail = q.detail
        to = q.to
        label = q.detail.map { "\(q.title), \($0)" } ?? q.title
    }

    init(_ o: HomeRules.Other) {
        icon = o.kind == .study ? "lucide.book-open" : "lucide.users-round"
        title = o.step.title
        detail = o.meta
        to = o.step.action.to
        label = "\(o.step.detail): \(o.step.title)"
    }
}

/// The rows of one grouped card.
private struct UpRows: View {
    let rows: [UpRow]

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog

    var body: some View {
        HomeRowGroup {
            ForEach(rows, id: \.to) { row in
                HomeRow(title: row.title, icon: row.icon, action: { router.openAddress(row.to, in: catalog) }) {
                    if let detail = row.detail { Text(verbatim: detail) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.label)
                .accessibilityAddTraits(.isButton)
            }
        }
        .homeGroupCard()
    }
}

/// Up next (the hero's "Or instead", Home.tsx `useOtherSteps`): the plan's other steps, study
/// sessions not started and the mock interviews AI Coach suggests, the AI's pick leading. It ends
/// the first screen on iPhone. Nothing to offer: no section.
struct UpNextSection: View {
    let data: HomeData
    let others: [HomeRules.Other]
    /// How many of `others` to show: three on iPhone, five on iPad and Mac.
    let limit: Int

    @Environment(GoalsStore.self) private var goals
    @Environment(\.content) private var catalog

    private struct Asked: Equatable {
        let body: String
        let pickId: String?
    }
    @State private var asked: Asked?
    @State private var requests = RequestMemo()

    init(data: HomeData, others: [HomeRules.Other], limit: Int) {
        self.data = data
        self.others = others
        self.limit = limit
    }

    var body: some View {
        let learner = Learner.learnerModel(role: data.role, progress: data.progress, goals: goals.goals, in: catalog)
        let request = requests.body(role: data.role, progress: data.progress, goals: goals.goals, catalog: catalog) {
            NextStep.requestBody(others.map(\.step), learner)
        }
        let pick = asked?.body == request ? asked?.pickId : NextStep.cachedPick(request, list: HomeRules.OTHERS_LIST)?.pick?.id
        // Heading to its card: 10 pt, a little closer than the rest, so the first screen holds it.
        VStack(alignment: .leading, spacing: 10) {
            HomeSectionHeader("Up next")
            UpRows(rows: HomeRules.leading(others, pickId: pick).prefix(limit).map(UpRow.init))
        }
        .task(id: request) {
            guard !others.isEmpty, NextStep.cachedPick(request, list: HomeRules.OTHERS_LIST) == nil else { return }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let reply = await NextStep.askNextStep(request, list: HomeRules.OTHERS_LIST)
            guard !Task.isCancelled else { return }
            asked = Asked(body: request, pickId: reply?.id)
        }
    }
}

/// Pick up where you left off (Home.tsx `QuickActions`): back into what's unfinished (Jump back in,
/// Resume your mock), then the resume. The resume row is the AI's pick of where the resume goes next
/// (a job being applied to, a bank followed, the interview's bank or the score), from the student
/// model, like Up next. Before anything is started, the first two rows are Quick actions' others
/// (Drill a topic, Start a mock), and the heading says so. A step Up next offers isn't offered twice.
struct PickUpSection: View {
    let data: HomeData
    let quick: [HomeRules.Quick]
    /// What Up next offers, so none of it shows here too.
    let others: [HomeRules.Other]

    @Environment(\.content) private var catalog
    @Environment(GoalsStore.self) private var goals
    @Environment(ApplicationsStore.self) private var tracker

    private struct Asked: Equatable {
        let body: String
        let pickId: String?
    }
    @State private var asked: Asked?
    @State private var requests = RequestMemo()

    init(data: HomeData, quick: [HomeRules.Quick], others: [HomeRules.Other]) {
        self.data = data
        self.quick = quick
        self.others = others
    }

    var body: some View {
        let steps = HomeRules.resumeSteps(tracker.applications, goals: goals.goals)
        // The memo keys on progress, role and goals; the tracker's entries go in by the steps.
        let request = requests.body(role: data.role + steps.map(\.id).joined(), progress: data.progress, goals: goals.goals, catalog: catalog) {
            NextStep.requestBody(steps, Learner.learnerModel(role: data.role, progress: data.progress, goals: goals.goals, in: catalog))
        }
        let pickId = asked?.body == request ? asked?.pickId : NextStep.cachedPick(request, list: HomeRules.RESUME_LIST)?.pick?.id
        let resume = steps.first { $0.id == pickId } ?? steps[0]
        let resumeRow = HomeRules.Quick(icon: "lucide.file-text", title: resume.title, detail: resume.detail, to: resume.action.to)
        let offered = Set(others.map(\.step.action.to))
        var seen = offered
        let rows = (quick + [resumeRow]).filter { seen.insert($0.to).inserted }.map(UpRow.init)
        let continuing = quick.contains { $0.title == HomeRules.JUMP_BACK || $0.title == HomeRules.RESUME_MOCK }
        VStack(alignment: .leading, spacing: Space.snug) {
            HomeSectionHeader(continuing ? "Pick up where you left off" : "Quick actions")
            UpRows(rows: rows)
        }
        .task(id: request) {
            guard NextStep.cachedPick(request, list: HomeRules.RESUME_LIST) == nil else { return }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let reply = await NextStep.askNextStep(request, list: HomeRules.RESUME_LIST)
            guard !Task.isCancelled else { return }
            asked = Asked(body: request, pickId: reply?.id)
        }
    }
}

// MARK: - Achievements

/// Achievements (Achievements.tsx `AchievementsCard`): how many are earned, the latest three as
/// emblems (before any, the first three to earn, greyed), and under a hairline the one you're
/// nearest with how far along it is (or the next first to earn, by name). View all opens every
/// achievement. The last section of the page.
struct AchievementsSection: View {
    let badges: [Badges.Status]

    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let earned = badges.filter(\.earned).count
        let card = HomeRules.achievementsCard(badges)
        // At accessibility sizes the count goes over the emblems, which keep the card's width.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.snug))
            : AnyLayout(HStackLayout(spacing: Space.tight))
        VStack(alignment: .leading, spacing: Space.snug) {
            HomeSectionHeader("Achievements") {
                SectionLink(title: "View all") { router.open(.achievements) }
            }
            VStack(alignment: .leading, spacing: 0) {
                layout {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(String(earned))
                            .textStyle(.largeTitle)
                            .contentTransition(.numericText())
                            .foregroundStyle(.inkStrong)
                        Text("of \(badges.count) earned")
                            .textStyle(.callout)
                            .foregroundStyle(.muted)
                    }
                    .monospacedDigit()
                    .fixedSize()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(earned) of \(badges.count) earned")
                    if !card.shown.isEmpty {
                        if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                        // 16 pt between the emblems where they fit, 8 in the narrow iPad rail.
                        ViewThatFits(in: .horizontal) {
                            emblems(card.shown, spacing: Space.base)
                            emblems(card.shown, spacing: Space.tight)
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(earned > 0 ? "Latest earned" : "First to earn")
                    }
                }
                if let next = card.next {
                    nextRow(next.badge) {
                        HStack(alignment: .firstTextBaseline, spacing: Space.tight) {
                            Text(verbatim: next.badge.name)
                                .textStyle(.title)
                                .foregroundStyle(.inkStrong)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(next.badge.have ?? 0) of \(next.badge.need ?? 0)")
                                .textStyle(.callout)
                                .monospacedDigit()
                                .foregroundStyle(.muted)
                        }
                        Bar(value: next.part, height: 6)
                            .padding(.top, Space.tight)
                    }
                } else if let first = card.first {
                    nextRow(first) {
                        Text(verbatim: first.name)
                            .textStyle(.title)
                            .foregroundStyle(.inkStrong)
                    }
                    .accessibilityHint(first.detail)
                }
            }
            .padding(Space.gutter)
            .frame(maxWidth: .infinity, alignment: .leading)
            .homeGroupCard()
        }
    }

    /// The latest emblems in a row.
    private func emblems(_ shown: [Badges.Status], spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            ForEach(shown) { b in
                BadgeEmblem(id: b.id, kind: b.kind, earned: b.earned, size: 52)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(b.name)
                    .help(b.name)
            }
        }
    }

    /// The badge to earn next, under a hairline, with what's said about it.
    private func nextRow(_ b: Badges.Status, @ViewBuilder words: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) { words() }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, Space.base)
            .overlay(alignment: .top) { Rectangle().fill(Color.cardBorder).frame(height: 1) }
            .padding(.top, Space.base)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Next: \(b.name)")
    }
}

// MARK: - Your progress

/// Your progress (Home.tsx): the four counts in one card, the score trend in its card, then Weak
/// spots and Mock interviews, each a Title 2 subheading over its rows. By topic follows as a
/// section of its own.
struct YourProgressSection: View {
    let data: HomeData
    let counts: HomeRules.Counts
    let weak: [Focus.WeakConcept]
    let mocks: [Progress.MockInterview]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.snug) {
            HomeSectionHeader("Your progress")
            CountsGrid(counts: counts)
            ScoreTrendView(progress: data.progress)
                .environment(\.bentoTiles, true)
            WeakSpots(weak: weak)
            MockHistory(mocks: mocks, role: data.role)
        }
    }
}

/// A subheading over its card (Weak spots, Mock interviews): Title 2, with the 12 pt that parts it
/// from the card above and 8 over its own card.
struct HomeSubsection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text(title)
                .textStyle(.title)
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Space.snug)
            content
        }
    }
}
