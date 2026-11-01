import SwiftUI

// Your next step, Home's hero (src/components/home/Home.tsx `NextStep`, with the stages from
// `StatStrip`): the bento's lead tile, ringed in Prep Cyan on Brand Soft, the first thing seen. Top
// to bottom: "Your next step" with the way to Path; the step's name over where the stage stands and
// the five stages as the Path page's small nodes (no line between them, owner 2026-10-29), with the
// stage's picture from Path beside them; and one Brand button on its lip, "Start mock": a mock
// interview on what's left of the stage. What else to do (the web's "Or instead") is Up next. The AI's reason isn't shown (the
// web's choice).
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
                .padding(.top, Space.tight)
            start(hero)
                .padding(.top, Space.snug)
        }
        // 16 pt inside the 1.5 pt ring, as every tile.
        .padding(17.5)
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
    /// and where it stands, then the five stages; the stage's picture, 64 pt tall, at the trailing
    /// edge (under them at accessibility sizes, and none for a stage drawn with an icon).
    private func stage(_ hero: HomeRules.Hero) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.snug))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.snug))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: hero.title)
                    .textStyle(.headline)
                    .foregroundStyle(.inkStrong)
                Text(verbatim: data.here.map { $0.name == hero.title ? $0.status : "\($0.name) · \($0.status)" } ?? ReadyPath.standing(data.path))
                    .textStyle(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.muted)
                StageTrail(path: data.path, here: data.here)
                    .padding(.top, 6)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let art = data.here.flatMap({ PathArt.image(of: $0.id) }) {
                Image(art)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 64)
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
        .buttonStyle(ChunkyButtonStyle())
        .accessibilityLabel(hero.label)
    }
}

/// The five stages as small nodes in a row, no line between them (owner 2026-10-29), drawn as the
/// Path page's steps (PathMap.tsx `FACE`, Duolingo's path; owner 2026-10-31: "push the UI further"):
/// a lime face with a check once done, the Path Next face with the stage's glyph on the one you're
/// on, grey ahead, each on its darker lip. Decorative: the tile's words say where the stage stands,
/// so it keeps its size at every text size.
struct StageTrail: View {
    let path: [ReadyPath.Stage]
    let here: ReadyPath.Stage?

    // Fixed, not scaled with the text: the row has to fit the tile's text column at the largest
    // sizes, and it is decorative.
    private let node: CGFloat = 24

    var body: some View {
        HStack(spacing: Space.tight) {
            ForEach(path, id: \.id) { mark($0) }
        }
        .accessibilityHidden(true)
    }

    private func mark(_ stage: ReadyPath.Stage) -> some View {
        StageNode(stage: stage, look: stage.done ? .done : stage.id == here?.id ? .next : .open, size: node)
    }
}

/// One stage as the Path page draws a step: its face on a darker lip, a check once done, else the
/// stage's glyph. Fixed in size (decorative: the words beside it say where the stage stands).
struct StageNode: View {
    let stage: ReadyPath.Stage
    let look: PathFace
    let size: CGFloat

    var body: some View {
        let lip = (size / 8).rounded()
        ZStack {
            Circle().fill(look.lip).offset(y: lip)
            Circle().fill(look.face)
            if stage.done {
                Image(icon: "lucide.check")
                    .font(.system(size: size * 0.46, weight: .heavy))
                    .foregroundStyle(look.icon)
            } else {
                DuotoneIcon(stage.id.icon, outline: look.icon, size: size * 0.58, scales: false)
            }
        }
        .frame(width: size, height: size)
        .padding(.bottom, lip)
    }
}
