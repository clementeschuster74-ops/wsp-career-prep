import SwiftUI

// Your next step, Home's hero (src/components/home/Home.tsx `NextStep`, with the stage track from
// `StatStrip`): one card ringed in Prep Cyan on Brand Soft, the first thing seen. Its top is one
// button: the five stages as a track (the one you're on lit), the step's name, where the stage
// stands, and "Start mock →", a mock interview on what's left of the stage. Under a hairline, what
// else to do instead (the web's "Or instead"): study sessions and suggested mock interviews, the AI
// picking which leads. The AI's reason isn't shown (the web's choice).
//
// Native touches: one accessibility name per button, Dynamic Type that wraps every line, the AI's
// picks asked once per change, a second after it settles.

extension ReadyPath.StageId {
    /// The stage's Phosphor glyph (stages.ts `STAGE_ICON`); Your Story is a plain person, since a
    /// tick would read as done.
    var icon: String {
        switch self {
        case .story: "user"
        case .core: "target"
        case .depth: "stack"
        case .stories: "book-open-user"
        case .mocks: "chats-circle"
        }
    }
}

struct HomeHero: View {
    let data: HomeData
    let others: [HomeRules.Other]
    /// How many of `others` to show: up to three on iPhone (fewer, or none, when the screen is
    /// short), five on iPad and Mac.
    let limit: Int
    /// Height to spare on the first screen, shared by the rows (the web's rows spread out).
    var extra: CGFloat = 0

    @Environment(GoalsStore.self) private var goals
    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog

    private struct Asked: Equatable {
        let body: String
        let pickId: String?
    }
    @State private var asked: Asked?
    @State private var askedOthers: Asked?
    @State private var requests = RequestMemo()
    @State private var otherRequests = RequestMemo()

    init(data: HomeData, others: [HomeRules.Other], limit: Int, extra: CGFloat = 0) {
        self.data = data
        self.others = others
        self.limit = limit
        self.extra = extra
    }

    var body: some View {
        let steps = NextStep.candidates(data.here, data.hereItems, in: catalog)
        let request = requests.body(role: data.role, progress: data.progress, goals: goals.goals, catalog: catalog) {
            NextStep.requestBody(steps, learner)
        }
        let otherRequest = otherRequests.body(role: data.role, progress: data.progress, goals: goals.goals, catalog: catalog) {
            NextStep.requestBody(others.map(\.step), learner)
        }
        let pickId = asked?.body == request ? asked?.pickId : NextStep.cachedPick(request)?.pick?.id
        let othersPick = askedOthers?.body == otherRequest
            ? askedOthers?.pickId
            : NextStep.cachedPick(otherRequest, list: HomeRules.OTHERS_LIST)?.pick?.id
        let picked = steps.first { $0.id == pickId } ?? steps.first
        let hero = HomeRules.hero(data.here, data.hereItems, picked: picked, in: catalog)
        let rows = Array(HomeRules.leading(others, pickId: othersPick).prefix(limit))
        VStack(alignment: .leading, spacing: 0) {
            // The heading, and the way to the whole path (the web's strip opens Path on the stage).
            HStack(spacing: 12) {
                Text("Your next step")
                    .textStyle(.title)
                    .foregroundStyle(.inkStrong)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                // Path's own destination, which opens on the step to do next (in this stage).
                SectionLink(title: "Path") { router.goToPage(.path) }
                    .accessibilityLabel("Path, \(HomeRules.stageName(data.path, here: data.here))")
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            face(hero)
            if !rows.isEmpty {
                VStack(spacing: 0) {
                    ForEach(rows, id: \.step.id) { other in
                        Rectangle().fill(Color.brand.opacity(0.2)).frame(height: 1)
                        OtherRow(other: other)
                            .padding(.vertical, extra / CGFloat(rows.count) / 2)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 4)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Or instead")
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.surface)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.brandSoft.opacity(0.6)))
        }
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.brand, lineWidth: 1.5))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Your next step")
        .task(id: request) {
            guard !steps.isEmpty, NextStep.cachedPick(request) == nil else { return }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let reply = await NextStep.askNextStep(request)
            guard !Task.isCancelled else { return }
            asked = Asked(body: request, pickId: reply?.id)
        }
        .task(id: otherRequest) {
            guard !others.isEmpty, NextStep.cachedPick(otherRequest, list: HomeRules.OTHERS_LIST) == nil else { return }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let reply = await NextStep.askNextStep(otherRequest, list: HomeRules.OTHERS_LIST)
            guard !Task.isCancelled else { return }
            askedOthers = Asked(body: otherRequest, pickId: reply?.id)
        }
    }

    /// The student model the AI is sent with each list.
    private var learner: OrderedJSON {
        Learner.learnerModel(role: data.role, progress: data.progress, goals: goals.goals, in: catalog)
    }

    /// The step: the stage track, its name, where the stage stands, and the call to action.
    private func face(_ hero: HomeRules.Hero) -> some View {
        Button {
            if hero.numbers.isEmpty {
                router.openAddress(hero.to, in: catalog)
            } else {
                CoachMode.openMockList(hero.title, hero.numbers, in: catalog, router: router)
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                StageTrail(path: data.path, here: data.here)
                Text(verbatim: hero.title)
                    .font(.inter(.semibold, size: 24, relativeTo: .title2))
                    .tracking(-0.4)
                    .foregroundStyle(.inkStrong)
                    .padding(.top, 16)
                // The stage, unless the title already is it (Your Story, Stories), then where it stands.
                Text(verbatim: data.here.map { $0.name == hero.title ? $0.status : "\($0.name) · \($0.status)" } ?? ReadyPath.standing(data.path))
                    .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                    .monospacedDigit()
                    .foregroundStyle(.cardBody)
                    .padding(.top, 4)
                HStack(spacing: 6) {
                    Text("Start mock")
                    Image(icon: "lucide.arrow-right")
                        .accessibilityHidden(true)
                }
                .font(.inter(.semibold, size: 16, relativeTo: .body))
                .foregroundStyle(.brand)
                // No 44 pt box of its own: the whole face is the button.
                .padding(.top, 12)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hero.label)
        .accessibilityAddTraits(.isButton)
    }
}

/// One thing to do instead: a study session (the book) or a mock interview (the people), its name,
/// what kind it is, and the chevron.
private struct OtherRow: View {
    let other: HomeRules.Other

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog

    var body: some View {
        HomeRow(
            title: other.step.title,
            icon: other.kind == .study ? "lucide.book-open" : "lucide.users-round",
            action: { router.openAddress(other.step.action.to, in: catalog) }
        ) {
            Text(verbatim: other.meta)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(other.step.detail): \(other.step.title)")
        .accessibilityAddTraits(.isButton)
    }
}

/// The five stages as a track (Home.tsx `StageTrail`): a Progress Green check once done, the one
/// you're on larger and in Prep Cyan, the rest muted; the line green as far as the stages done, and
/// after the current one filled as far as it has come. Decorative: the card's name says where the
/// stage stands.
struct StageTrail: View {
    let path: [ReadyPath.Stage]
    let here: ReadyPath.Stage?

    @ScaledMetric(relativeTo: .body) private var icon: CGFloat = 20
    @ScaledMetric(relativeTo: .body) private var current: CGFloat = 26

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(path.enumerated()), id: \.element.id) { i, stage in
                if i > 0 {
                    let before = path[i - 1]
                    if before.id == here?.id {
                        Bar(value: before.fill, height: 3)
                    } else {
                        Capsule().fill(before.done ? Color.progress : Color.ink.opacity(0.1)).frame(height: 3)
                    }
                }
                mark(stage)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func mark(_ stage: ReadyPath.Stage) -> some View {
        if stage.done {
            Image(icon: "lucide.check")
                .font(.system(size: icon * 0.6, weight: .bold))
                .foregroundStyle(.onInk)
                .frame(width: icon, height: icon)
                .background(Color.progress, in: .circle)
        } else if stage.id == here?.id {
            DuotoneIcon(stage.id.icon, fill: .brand, outline: .brand, size: current, scales: false)
        } else {
            DuotoneIcon(stage.id.icon, fill: Color.iconMuted.opacity(0.2), outline: .iconMuted, size: icon, scales: false)
        }
    }
}
