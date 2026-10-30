import SwiftUI

// Your next step, Home's hero (src/components/home/Home.tsx `NextStep`, with the stage track from
// `StatStrip`): one compact card ringed in Prep Cyan on Brand Soft, the first thing seen. Top to
// bottom: "Your next step" with the way to Path; the step's name large over where the stage stands,
// with the stage's picture from Path beside it; the five stages as a track (the one you're on lit);
// and one Brand pill, "Start mock": a mock interview on what's left of the stage. What else to do
// (the web's "Or instead") is Up next. The AI's reason isn't shown (the web's choice).
//
// Native touches: one accessibility name per button, Dynamic Type that wraps every line (the picture
// goes under the name), the AI's pick asked once per change, a second after it settles.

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

    init(data: HomeData) {
        self.data = data
    }

    var body: some View {
        let steps = NextStep.candidates(data.here, data.hereItems, in: catalog)
        let request = requests.body(role: data.role, progress: data.progress, goals: goals.goals, catalog: catalog) {
            NextStep.requestBody(steps, learner)
        }
        let pickId = asked?.body == request ? asked?.pickId : NextStep.cachedPick(request)?.pick?.id
        let picked = steps.first { $0.id == pickId } ?? steps.first
        let hero = HomeRules.hero(data.here, data.hereItems, picked: picked, in: catalog)
        VStack(alignment: .leading, spacing: 0) {
            header
            stage(hero)
                .padding(.top, 10)
            StageTrail(path: data.path, here: data.here)
                .padding(.top, 14)
            start(hero)
                .padding(.top, Space.base)
        }
        // 18 pt inside the 1.5 pt ring.
        .padding(19.5)
        .background(Color.brandSoft, in: .rect(cornerRadius: Corner.question, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Corner.question, style: .continuous).strokeBorder(Color.brand, lineWidth: 1.5))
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
    }

    /// The student model the AI is sent with each list.
    private var learner: OrderedJSON {
        Learner.learnerModel(role: data.role, progress: data.progress, goals: goals.goals, in: catalog)
    }

    /// "Your next step", and the way to the whole path (the web's strip opens Path on the stage). The
    /// row is 24 pt tall; Path keeps its 44 pt to touch, over the space around the row.
    private var header: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.hair))
            : AnyLayout(HStackLayout(spacing: Space.snug))
        return layout {
            Text("Your next step")
                .textStyle(.title)
                .foregroundStyle(.inkStrong)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            SectionLink(title: "Path") { router.open(.yourPath(stage: data.here?.id.rawValue)) }
                .padding(.vertical, -10)
                .accessibilityLabel("Path, \(HomeRules.stageName(data.path, here: data.here))")
        }
        .frame(minHeight: 24)
    }

    /// The step's name, and under it the stage (unless the name already is it: Your Story, Stories)
    /// and where it stands; the stage's picture, 72 pt tall, at the trailing edge (under them at
    /// accessibility sizes, and none for a stage drawn with an icon).
    private func stage(_ hero: HomeRules.Hero) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.snug))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.snug))
        return layout {
            VStack(alignment: .leading, spacing: Space.hair) {
                Text(verbatim: hero.title)
                    .textStyle(.largeTitle)
                    .foregroundStyle(.inkStrong)
                Text(verbatim: data.here.map { $0.name == hero.title ? $0.status : "\($0.name) · \($0.status)" } ?? ReadyPath.standing(data.path))
                    .textStyle(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.muted)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let art = data.here.flatMap({ PathArt.image(of: $0.id) }) {
                Image(art)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 72)
                    .accessibilityHidden(true)
            }
        }
    }

    /// The one action: a mock interview on what's left of the stage.
    private func start(_ hero: HomeRules.Hero) -> some View {
        Button {
            if hero.numbers.isEmpty {
                router.openAddress(hero.to, in: catalog)
            } else {
                CoachMode.openMockList(hero.title, hero.numbers, in: catalog, router: router)
            }
        } label: {
            Text("Start mock").frame(maxWidth: .infinity)
        }
        .pillButton(.brand, size: .large)
        .accessibilityLabel(hero.label)
    }
}

/// The five stages as a track (Home.tsx `StageTrail`): a Progress Green check once done, the one
/// you're on larger and in Prep Cyan, the rest muted; the line green as far as the stages done, and
/// after the current one filled as far as it has come. Decorative: the card's name says where the
/// stage stands, so it keeps its size at every text size.
struct StageTrail: View {
    let path: [ReadyPath.Stage]
    let here: ReadyPath.Stage?

    // Fixed, not scaled with the text: five glyphs and their lines have to fit the card's width at
    // the largest sizes, and the track is decorative.
    private let icon: CGFloat = 20
    private let current: CGFloat = 26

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
