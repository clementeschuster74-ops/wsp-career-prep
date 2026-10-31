import SwiftUI

// Home's tiles (src/components/home/Home.tsx), the bento's one pattern (owner, 2026-10-29): a card
// that names itself inside, Title 2 at its top with at most one action at the end, over its rows
// or its own content. Up next is what the hero used to offer instead; Pick up where you left off
// is Quick actions; Your progress is the counts, the score trend, Weak spots and Mock interviews,
// each a tile; By topic and Upcoming dates are files of their own.
//
// Native touches: whole-row buttons with one accessibility name, the system's header trait.

/// A bento tile: Card fill, a hairline, 20 pt continuous corners, 16 pt inside, its title in Title
/// 2 at the top with at most one action at the end (under it at accessibility sizes). With `rows`,
/// the content is `HomeRow`s, which carry their own 16 pt sides and run to the tile's edges with
/// hairlines between them.
struct HomeTile<Trailing: View, Content: View>: View {
    let title: String
    let rows: Bool
    let trailing: Trailing
    let content: Content

    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: String, rows: Bool = false, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.title = title
        self.rows = rows
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        let header = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.hair))
            : AnyLayout(HStackLayout(spacing: Space.snug))
        VStack(alignment: .leading, spacing: rows ? Space.hair : Space.snug) {
            header {
                Text(title)
                    .textStyle(.title)
                    .foregroundStyle(.inkStrong)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                // The action keeps its 44 pt to touch over the space around the 24 pt line.
                trailing.padding(.vertical, -10)
            }
            .frame(minHeight: 24)
            .padding(.horizontal, Space.base)
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, rows ? 0 : Space.base)
        }
        // A row's own 12 pt and these 4 make the 16 under the last row.
        .padding(.top, Space.base)
        .padding(.bottom, rows ? Space.hair : Space.base)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .homeGroupCard()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

extension HomeTile where Trailing == EmptyView {
    init(_ title: String, rows: Bool = false, @ViewBuilder content: () -> Content) {
        self.init(title, rows: rows, trailing: { EmptyView() }, content: content)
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
    /// A tile's card (Figma "Card group"): Surface fill (Home.tsx `bg-surface`), a hairline, 20 pt
    /// continuous corners.
    func homeGroupCard() -> some View {
        background(Color.surface, in: .rect(cornerRadius: Corner.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(Color.cardBorder))
    }
}

// MARK: - Up next and Pick up where you left off

/// One row of Up next or Pick up where you left off: words only, the kind in the line under the
/// title says what it opens (owner, 2026-10-29: fewer icons).
private struct UpRow {
    let title: String
    let detail: String?
    let to: String
    /// VoiceOver's name for the row.
    let label: String

    init(_ q: HomeRules.Quick) {
        title = q.title
        detail = q.detail
        to = q.to
        label = q.detail.map { "\(q.title), \($0)" } ?? q.title
    }

    init(_ o: HomeRules.Other) {
        title = o.step.title
        detail = o.meta
        to = o.step.action.to
        label = "\(o.step.detail): \(o.step.title)"
    }
}

/// The rows of one tile.
private struct UpRows: View {
    let rows: [UpRow]

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog

    var body: some View {
        HomeRowGroup {
            ForEach(rows, id: \.to) { row in
                HomeRow(title: row.title, action: { router.openAddress(row.to, in: catalog) }) {
                    if let detail = row.detail { Text(verbatim: detail) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.label)
                .accessibilityAddTraits(.isButton)
            }
        }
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
        HomeTile("Up next", rows: true) {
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
        HomeTile(continuing ? "Pick up where you left off" : "Quick actions", rows: true) {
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
/// achievement. The last tile of the page.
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
        HomeTile("Achievements") {
            SectionLink(title: "View all") { router.open(.achievements) }
        } content: {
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

/// Your progress (Home.tsx): the four counts, the score trend, Weak spots and Mock interviews, each
/// a tile, 12 pt apart (16 on iPad and Mac). By topic follows as a tile of its own.
struct YourProgressSection: View {
    let data: HomeData
    let counts: HomeRules.Counts
    let weak: [Focus.WeakConcept]
    let mocks: [Progress.MockInterview]
    let spacing: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            CountsGrid(counts: counts)
            ScoreTrendView(progress: data.progress)
                .environment(\.bentoTiles, true)
            WeakSpots(weak: weak)
            MockHistory(mocks: mocks, role: data.role)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Your progress")
    }
}
