import SwiftUI

// Home's titled sections (src/components/home/Home.tsx): Quick actions, Achievements and Your
// progress, each a heading in the Title style (one action at its end where the web has one) over
// full-width cards. Upcoming dates is its own file.
//
// Native touches: whole-row buttons with one accessibility name, the system's header trait.

/// A section's heading: its title at the left, at most one action at the right.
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
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        layout {
            Text(title)
                .font(.inter(.semibold, size: 20, relativeTo: .title3))
                .tracking(-0.3)
                .foregroundStyle(.inkStrong)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            trailing
        }
        .frame(minHeight: 44)
    }
}

extension HomeSectionHeader where Trailing == EmptyView {
    init(_ title: String) {
        self.init(title, trailing: { EmptyView() })
    }
}

/// A heading's action: its name in Prep Cyan, 44 pt tall.
struct SectionLink: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.inter(.medium, size: 15, relativeTo: .subheadline))
                .foregroundStyle(.brand)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

extension View {
    /// A tile's face: Home's card surface with 16 pt inside.
    func homeTile() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .homeCardSurface()
    }
}

// MARK: - Quick actions

/// Quick actions (Home.tsx `QuickActions`): back into what's unfinished, a mock interview, and the
/// resume, each a row with what it opens. The resume row is the AI's pick of where the resume goes
/// next (a job being applied to, a bank followed, the interview's bank or the score), from the
/// student model, like Your next step.
struct QuickActionsSection: View {
    let data: HomeData
    let quick: [HomeRules.Quick]

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(GoalsStore.self) private var goals
    @Environment(ApplicationsStore.self) private var tracker

    private struct Asked: Equatable {
        let body: String
        let pickId: String?
    }
    @State private var asked: Asked?
    @State private var requests = RequestMemo()

    init(data: HomeData, quick: [HomeRules.Quick]) {
        self.data = data
        self.quick = quick
    }

    var body: some View {
        let steps = HomeRules.resumeSteps(tracker.applications, goals: goals.goals)
        // The memo keys on progress, role and goals; the tracker's entries go in by the steps.
        let request = requests.body(role: data.role + steps.map(\.id).joined(), progress: data.progress, goals: goals.goals, catalog: catalog) {
            NextStep.requestBody(steps, Learner.learnerModel(role: data.role, progress: data.progress, goals: goals.goals, in: catalog))
        }
        let pickId = asked?.body == request ? asked?.pickId : NextStep.cachedPick(request, list: HomeRules.RESUME_LIST)?.pick?.id
        let resume = steps.first { $0.id == pickId } ?? steps[0]
        let rows = quick + [HomeRules.Quick(icon: "lucide.file-text", title: resume.title, detail: resume.detail, to: resume.action.to)]
        content(rows)
            .task(id: request) {
                guard NextStep.cachedPick(request, list: HomeRules.RESUME_LIST) == nil else { return }
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                let reply = await NextStep.askNextStep(request, list: HomeRules.RESUME_LIST)
                guard !Task.isCancelled else { return }
                asked = Asked(body: request, pickId: reply?.id)
            }
    }

    private func content(_ rows: [HomeRules.Quick]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HomeSectionHeader("Quick actions")
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    if i > 0 { Divider().overlay(Color.cardBorder) }
                    HomeRow(title: row.title, icon: row.icon, action: { router.openAddress(row.to, in: catalog) }) {
                        if let detail = row.detail { Text(verbatim: detail) }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(row.detail.map { "\(row.title), \($0)" } ?? row.title)
                    .accessibilityAddTraits(.isButton)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
            .homeCardSurface()
        }
    }
}

// MARK: - Achievements

/// Achievements (Achievements.tsx `AchievementsCard`): how many are earned, the latest three as
/// emblems (before any, the first three to earn, greyed), and the one you're nearest with how far
/// along it is (or the next first to earn, by name). View all opens every achievement.
struct AchievementsSection: View {
    let badges: [Badges.Status]

    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let earned = badges.filter(\.earned).count
        let card = HomeRules.achievementsCard(badges)
        // At accessibility sizes the count goes over the emblems, which keep the card's width.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 16))
        VStack(alignment: .leading, spacing: 8) {
            HomeSectionHeader("Achievements") {
                SectionLink(title: "View all") { router.open(.achievements) }
            }
            VStack(alignment: .leading, spacing: 0) {
                layout {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(String(earned))
                            .font(.inter(.bold, size: 28, relativeTo: .title))
                            .contentTransition(.numericText())
                            .foregroundStyle(.inkStrong)
                        Text("of \(badges.count)")
                            .font(.inter(.regular, size: 13, relativeTo: .footnote))
                            .foregroundStyle(.cardBody)
                    }
                    .monospacedDigit()
                    .fixedSize()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(earned) of \(badges.count) earned")
                    if !card.shown.isEmpty {
                        HStack(spacing: 8) {
                            ForEach(card.shown) { b in
                                BadgeEmblem(id: b.id, kind: b.kind, earned: b.earned, size: 48)
                                    .frame(maxWidth: .infinity)
                                    .accessibilityElement(children: .ignore)
                                    .accessibilityLabel(b.name)
                                    .help(b.name)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(earned > 0 ? "Latest earned" : "First to earn")
                    }
                }
                if let next = card.next {
                    nextRow(next.badge) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(verbatim: next.badge.name)
                                .foregroundStyle(.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(next.badge.have ?? 0)/\(next.badge.need ?? 0)")
                                .monospacedDigit()
                                .foregroundStyle(.muted)
                        }
                        Bar(value: next.part, height: 6)
                            .padding(.top, 6)
                    }
                } else if let first = card.first {
                    nextRow(first) {
                        Text(verbatim: first.name).foregroundStyle(.ink)
                    }
                    .accessibilityHint(first.detail)
                }
            }
            .homeTile()
        }
    }

    /// The badge to earn next, greyed, with what's said about it.
    private func nextRow(_ b: Badges.Status, @ViewBuilder words: () -> some View) -> some View {
        HStack(spacing: 10) {
            BadgeEmblem(id: b.id, kind: b.kind, earned: false, size: 24)
            VStack(alignment: .leading, spacing: 0) { words() }
                .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 12)
        .overlay(alignment: .top) { Rectangle().fill(Color.cardBorder).frame(height: 1) }
        .padding(.top, 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Next: \(b.name)")
    }
}

// MARK: - Your progress

/// Your progress (Home.tsx, under the tiles): weak spots, mock interviews, the score trend and each
/// topic, every card at its own height.
struct YourProgressSection: View {
    let data: HomeData
    let weak: [Focus.WeakConcept]
    let mocks: [Progress.MockInterview]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HomeSectionHeader("Your progress")
            VStack(spacing: 12) {
                WeakSpots(weak: weak)
                MockHistory(mocks: mocks, role: data.role)
                ScoreTrendView(progress: data.progress)
                ByTopic(topics: data.report.card.topics, progress: data.progress)
            }
        }
    }
}
