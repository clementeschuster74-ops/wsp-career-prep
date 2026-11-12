import SwiftUI

// Home's tiles (src/components/home/Home.tsx), the bento's one pattern (owner, 2026-10-29): a card
// that names itself inside, Title 2 at its top with at most one action at the end, over its rows
// or its own content; Pick up where you left off and By topic are instead a heading over a grid of
// tiles (`HomeGridSection`). Up next is what the hero used to offer instead; Pick up where you left
// off is Quick actions; Your progress is the score trend, Weak spots and Mock interviews, each a
// tile; By topic and Upcoming dates are files of their own.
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
        .homeGroupCard(.plain)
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

/// Home's tile faces (owner, 2026-11-08): the first screen in two blues ("a very light blue, some of
/// them, and then some of them a darker blue, like the jump back in"), the tiles under it white;
/// every corner the same, no outlines.
enum HomeTone {
    /// Brand Soft: the first screen's shortcut tiles and Up next.
    case soft
    /// Jump back in's face, Prep Cyan at 16% over Surface: the next step and Jump back in.
    case deep
    /// Surface: every tile under the first screen (HomeTile).
    case plain
}

extension View {
    /// A Home tile: its face, 20 pt continuous corners, no hairline.
    func homeGroupCard(_ tone: HomeTone = .soft) -> some View {
        background {
            let shape = RoundedRectangle(cornerRadius: Corner.card, style: .continuous)
            switch tone {
            case .soft: shape.fill(Color.brandSoft)
            case .deep: shape.fill(Color.brand.opacity(0.16)).background(shape.fill(Color.surface))
            case .plain: shape.fill(Color.surface)
            }
        }
    }
}

// MARK: - Grid sections

/// A section of tiles that stand on their own (Quick actions, By topic; owner, 2026-11-11: the
/// plain lists read as templates): its name in Title 2 over a `HomeGrid` of white tiles, two
/// columns on iPhone, one at accessibility sizes. No card around them: no card inside a card.
struct HomeGridSection<Content: View>: View {
    let title: String
    /// Between the tiles: the page's tile gap.
    let spacing: CGFloat
    @ViewBuilder let content: Content

    @Environment(\.dynamicTypeSize) private var typeSize
    /// Two columns on every iPhone at the usual sizes; at the larger ones a tile would break its
    /// words, so the grid drops to one column before that.
    @ScaledMetric(relativeTo: .headline) private var minTile: CGFloat = 150

    var body: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text(title)
                .textStyle(.title)
                .foregroundStyle(.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            HomeGrid(minWidth: typeSize.isAccessibilitySize ? .infinity : minTile, spacing: spacing) { content }
        }
        // More room above the heading than under it.
        .padding(.top, Space.tight)
        .accessibilityElement(children: .contain)
    }
}

/// A grid section's tile face: its icon at 22 pt in Prep Cyan at the top left, the words under it,
/// 16 pt inside, white, as tall as its row (`HomeGrid` offers the row's height).
struct HomeGridTile<Content: View>: View {
    let icon: String
    @ViewBuilder let content: Content

    @ScaledMetric(relativeTo: .headline) private var iconSize: CGFloat = 22

    var body: some View {
        VStack(alignment: .leading, spacing: Space.snug) {
            // In a square of its size, so every tile's words start at the same height.
            Image(icon: icon)
                .font(.system(size: iconSize))
                .foregroundStyle(.brand)
                .frame(width: iconSize, height: iconSize)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.hair) { content }
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .multilineTextAlignment(.leading)
        .padding(Space.base)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .homeGroupCard(.plain)
        .contentShape(.rect(cornerRadius: Corner.card, style: .continuous))
    }
}

// MARK: - Up next and Pick up where you left off

/// Up next's step: words only, the kind in the line under the title says what it opens (owner,
/// 2026-10-29: fewer icons).
private struct UpRow {
    let title: String
    let detail: String?
    let to: String
    /// VoiceOver's name for the row.
    let label: String

    init(_ o: HomeRules.Other) {
        title = o.step.title
        detail = o.meta
        to = o.step.action.to
        label = "\(o.step.detail): \(o.step.title)"
    }
}

/// One of Pick up where you left off's actions as a tile: its own icon, the title and its line;
/// the whole tile is the button.
private struct QuickTile: View {
    let quick: HomeRules.Quick

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog

    var body: some View {
        Button {
            router.openAddress(quick.to, in: catalog)
        } label: {
            HomeGridTile(icon: quick.icon) {
                Text(verbatim: quick.title)
                    .textStyle(.title)
                    .foregroundStyle(.inkStrong)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = quick.detail {
                    Text(verbatim: detail)
                        .textStyle(.callout)
                        .foregroundStyle(.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        // The shortcut tiles' press: the system's plain dimming, and the pointer's highlight.
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(quick.detail.map { "\(quick.title), \($0)" } ?? quick.title)
        .accessibilityAddTraits(.isButton)
    }
}

/// Up next (the hero's "Or instead", Home.tsx `useOtherSteps`): of the plan's other steps, study
/// sessions not started and the mock interviews AI Coach suggests, the one the AI picks (the first
/// until it answers), as one card with a picture (the owner's mockup, 2026-11-01). It ends the
/// first screen on iPhone. Nothing to offer: no section.
struct UpNextSection: View {
    let data: HomeData
    let others: [HomeRules.Other]

    @Environment(GoalsStore.self) private var goals
    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(\.dynamicTypeSize) private var typeSize

    private struct Asked: Equatable {
        let body: String
        let pickId: String?
    }
    @State private var asked: Asked?
    @State private var requests = RequestMemo()

    init(data: HomeData, others: [HomeRules.Other]) {
        self.data = data
        self.others = others
    }

    var body: some View {
        let learner = Learner.learnerModel(role: data.role, progress: data.progress, goals: goals.goals, in: catalog)
        let request = requests.body(role: data.role, progress: data.progress, goals: goals.goals, catalog: catalog) {
            NextStep.requestBody(others.map(\.step), learner)
        }
        let pick = asked?.body == request ? asked?.pickId : NextStep.cachedPick(request, list: HomeRules.OTHERS_LIST)?.pick?.id
        if let next = HomeRules.leading(others, pickId: pick).first {
            card(UpRow(next))
                .task(id: request) {
                    guard NextStep.cachedPick(request, list: HomeRules.OTHERS_LIST) == nil else { return }
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    let reply = await NextStep.askNextStep(request, list: HomeRules.OTHERS_LIST)
                    guard !Task.isCancelled else { return }
                    asked = Asked(body: request, pickId: reply?.id)
                }
        }
    }

    /// "Up next", the step's name in Title and its kind under it, the picture and the chevron. At
    /// accessibility sizes no picture, and the chevron ends a line under the words, which get the
    /// card's whole width so no word breaks.
    private func card(_ row: UpRow) -> some View {
        Button {
            router.openAddress(row.to, in: catalog)
        } label: {
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .trailing, spacing: Space.tight) {
                        words(row)
                        HomeChevron(prominent: true)
                    }
                } else {
                    HStack(spacing: Space.hair) {
                        HStack(alignment: .top, spacing: Space.snug) {
                            words(row)
                            picture
                        }
                        HomeChevron(prominent: true)
                            .padding(.leading, Space.snug)
                    }
                }
            }
            .multilineTextAlignment(.leading)
            // The chevron 12 pt from the edge, as the shortcut tiles'.
            .padding([.vertical, .leading], Space.base)
            .padding(.trailing, Space.snug)
            .frame(maxWidth: .infinity, alignment: .leading)
            .homeGroupCard()
            .contentShape(.rect(cornerRadius: Corner.card, style: .continuous))
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Up next: \(row.label)")
        .accessibilityAddTraits(.isButton)
    }

    private func words(_ row: UpRow) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Up next")
                .textStyle(.callout)
                .foregroundStyle(.muted)
                .padding(.bottom, Space.tight)
            Text(verbatim: row.title)
                .textStyle(.title)
                .foregroundStyle(.inkStrong)
            if let detail = row.detail {
                Text(verbatim: detail)
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var picture: some View {
        Image("home-upnext")
            .resizable()
            .scaledToFit()
            .frame(height: 82)
            .accessibilityHidden(true)
    }
}

/// Pick up where you left off (Home.tsx `QuickActions`): back into what's unfinished (Jump back in,
/// Resume your mock), then the resume. The resume row is the AI's pick of where the resume goes next
/// (a job being applied to, a bank followed, the interview's bank or the score), from the student
/// model, like Up next. Before anything is started, the first two rows are Quick actions' others
/// (Drill a topic, Start a mock), and the heading says so. A step Up next offers isn't offered twice.
/// Each is a tile of its own (`QuickTile`) in a grid under the heading.
struct PickUpSection: View {
    let data: HomeData
    let quick: [HomeRules.Quick]
    /// What Up next offers, so none of it shows here too.
    let others: [HomeRules.Other]
    let spacing: CGFloat

    @Environment(\.content) private var catalog
    @Environment(GoalsStore.self) private var goals
    @Environment(ApplicationsStore.self) private var tracker

    private struct Asked: Equatable {
        let body: String
        let pickId: String?
    }
    @State private var asked: Asked?
    @State private var requests = RequestMemo()

    init(data: HomeData, quick: [HomeRules.Quick], others: [HomeRules.Other], spacing: CGFloat) {
        self.data = data
        self.quick = quick
        self.others = others
        self.spacing = spacing
    }

    var body: some View {
        let steps = HomeRules.resumeSteps(tracker.applications, goals: goals.goals)
        // The memo keys on progress, role and goals; the tracker's entries go in by the steps.
        let request = requests.body(role: data.role + steps.map(\.id).joined(), progress: data.progress, goals: goals.goals, catalog: catalog) {
            NextStep.requestBody(steps, Learner.learnerModel(role: data.role, progress: data.progress, goals: goals.goals, in: catalog))
        }
        let pickId = asked?.body == request ? asked?.pickId : NextStep.cachedPick(request, list: HomeRules.RESUME_LIST)?.pick?.id
        let resume = steps.first { $0.id == pickId } ?? steps[0]
        let resumeRow = HomeRules.Quick(icon: "lucide.file-text", title: resume.title, detail: nil, to: resume.action.to)
        let offered = Set(others.map(\.step.action.to))
        var seen = offered
        let tiles = (quick + [resumeRow]).filter { seen.insert($0.to).inserted }
        let continuing = quick.contains { $0.title == HomeRules.JUMP_BACK || $0.title == HomeRules.RESUME_MOCK }
        HomeGridSection(title: continuing ? "Pick up where you left off" : "Quick actions", spacing: spacing) {
            ForEach(tiles, id: \.to) { QuickTile(quick: $0) }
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

/// Jump back in as a thick, friendly chunky button: a rocket, the words in Prep Cyan on Brand Soft,
/// and what it continues under them.
struct JumpBackButton: View {
    let quick: HomeRules.Quick

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button {
            router.openAddress(quick.to, in: catalog)
        } label: {
            HStack(spacing: Space.snug) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: quick.title)
                    if let detail = quick.detail {
                        Text(verbatim: detail)
                            .textStyle(.callout)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Decoration: none at accessibility sizes, where the rocket grows with the text and
                // squeezed the words until they broke mid-word (as Up next's picture).
                if !typeSize.isAccessibilitySize {
                    DuotoneIcon("rocket-launch", fill: .surface, outline: .brand, size: 36)
                }
            }
            .padding(.vertical, Space.tight)
        }
        .buttonStyle(ChunkyButtonStyle(height: 72, secondary: true))
    }
}

// MARK: - Achievements

/// Achievements (Achievements.tsx `AchievementsCard`): how many are earned and, once some are, the
/// latest three as emblems; then, under a hairline, the one nearest to earned by name: its emblem
/// in outline, how it's earned and how far along it is (owner, 2026-11-11: not three empty
/// hexagons). Before any is earned, the count is one line over that one. View all opens every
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
                if earned > 0 {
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
                        if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                        // 16 pt between the emblems where they fit, 8 in the narrow iPad rail.
                        ViewThatFits(in: .horizontal) {
                            emblems(card.shown, spacing: Space.base)
                            emblems(card.shown, spacing: Space.tight)
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel("Latest earned")
                    }
                } else {
                    Text("0 of \(badges.count) earned")
                        .textStyle(.callout)
                        .monospacedDigit()
                        .foregroundStyle(.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let nearest = card.next?.badge ?? card.first {
                    nextRow(nearest, part: card.next?.part)
                        // Under the emblems, a hairline; under the one-line count, just room.
                        .padding(.top, earned > 0 ? Space.base : 0)
                        .overlay(alignment: .top) {
                            if earned > 0 { Rectangle().fill(Color.cardBorder).frame(height: 1) }
                        }
                        .padding(.top, earned > 0 ? Space.base : Space.snug)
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

    /// The badge nearest to earned: its emblem in outline beside its name, how it's earned, and,
    /// once it has progress, the bar with how far along.
    private func nextRow(_ b: Badges.Status, part: Double?) -> some View {
        let count = part.map { _ in "\(b.have ?? 0) of \(b.need ?? 0)" }
        return HStack(alignment: .top, spacing: 14) {
            // Decoration: none at accessibility sizes, where it grows into a large empty outline.
            if !typeSize.isAccessibilitySize {
                BadgeEmblem(id: b.id, kind: b.kind, earned: false, size: 44)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: b.name)
                    .textStyle(.title)
                    .foregroundStyle(.inkStrong)
                Text(verbatim: b.detail)
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                if let part, let count {
                    HStack(spacing: Space.tight) {
                        Bar(value: part, height: 6)
                        Text(verbatim: count)
                            .textStyle(.callout)
                            .monospacedDigit()
                            .foregroundStyle(.muted)
                            .fixedSize()
                    }
                    .padding(.top, Space.tight)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Next: \(b.name)")
        .accessibilityValue(count ?? "")
        .accessibilityHint(b.detail)
    }
}

// MARK: - Your progress

/// Your progress (Home.tsx): the score trend, Weak spots and Mock interviews, each a tile, 12 pt
/// apart (16 on iPad and Mac); no counts (owner, 2026-11-08: "not necessary"). By topic follows as
/// a tile of its own.
struct YourProgressSection: View {
    let data: HomeData
    let weak: [Focus.WeakConcept]
    let mocks: [Progress.MockInterview]
    let spacing: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ScoreTrendView(progress: data.progress)
            WeakSpots(weak: weak)
            MockHistory(mocks: mocks, role: data.role)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Your progress")
    }
}
