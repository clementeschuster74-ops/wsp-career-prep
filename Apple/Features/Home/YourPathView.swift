import SwiftUI

// Path (src/components/home/PathMap.tsx, at /path): the five stages to ready as a winding map,
// Scott's Duolingo-style path. Each stage opens with a banner that stays at the top while you
// scroll through it (the web's blue running into lime, its name, the pass bar, where it stands),
// its checklist as round, pressable steps snaking down the page, and a trophy closing it. The step
// to do next (the same pick as Home's next step) is blue under a "Start" bubble. Every step opens
// its drill or mock: the order is a suggestion. In the bends the curve leaves on the left, Scott's
// pictures ask an example question. Names wrap as far as they need, never cut.
//
// A place of its own: the iPad and Mac sidebar's row after Home, an Explore row on iPhone, and
// pushed from Home's track. It opens on the stage a link names, else on the step to do next.
//
// Native touches: the system navigation bar and large title, banners pinned as section headers,
// steps that sink as they're pressed (instantly with Reduce Motion), one accessibility name per
// step. The web's Start bubble bobs; here it holds still (DESIGN.md: nothing loops but the orb).

struct YourPathView: View {
    /// The stage to scroll to (`ReadyPath.StageId` raw value), from Home's track.
    let stage: String?

    @Environment(ProgressStore.self) private var progressStore
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goals
    @Environment(\.content) private var catalog
    @Environment(\.isRegularWidth) private var isRegularWidth
    @State private var width: CGFloat = 0
    @State private var requests = RequestMemo()

    // Explicit: the environment values are private.
    init(stage: String?) {
        self.stage = stage
    }

    var body: some View {
        let data = HomeData(progressStore.state, role: roles.role, from: ReadyPath.PATH, allStages: true, in: catalog)
        // The step to do next, the same as Home's: the AI's pick among the unfinished items of the
        // stage the student is on (as Home last asked it), else the first of them.
        let steps = NextStep.candidates(data.here, data.hereItems, in: catalog)
        let request = requests.body(role: data.role, progress: data.progress, goals: goals.goals, catalog: catalog) {
            NextStep.requestBody(steps, Learner.learnerModel(role: data.role, progress: data.progress, goals: goals.goals, in: catalog))
        }
        let pick = NextStep.cachedPick(request)?.pick?.id
        let next = (steps.first { $0.id == pick } ?? steps.first).map { String($0.id.dropFirst("path:".count)) }
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                    // iPhone, as the web's phones: the title with the role picker on its row.
                    if !isRegularWidth {
                        HStack(spacing: Space.snug) {
                            PageTitle(title: "Path")
                            Spacer(minLength: 0)
                            RolePicker().frame(maxWidth: 240)
                        }
                        .padding(.top, Space.hair)
                    }
                    ForEach(Array(data.path.enumerated()), id: \.element.id) { i, s in
                        SwiftUI.Section {
                            PathStageSteps(
                                stage: s, n: i, items: data.items[s.id] ?? [], next: next, width: width
                            )
                            .padding(.top, 48)
                            .padding(.bottom, 56)
                        } header: {
                            PathBanner(stage: s, n: i + 1, here: s.id == data.here?.id, narrow: width < 420)
                                .padding(.top, 12)
                                .id(s.id.rawValue)
                        }
                    }
                }
                .frame(maxWidth: 700)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                .padding(.horizontal, isRegularWidth ? 28 : 16)
                .padding(.bottom, 48)
                .frame(maxWidth: .infinity)
            }
            .background(.page)
            .navigationTitle("Path")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: isRegularWidth ? nil : .title)
            #endif
            .task {
                // The stage a link names, else the step to do next, once the page has laid out.
                try? await Task.sleep(for: .milliseconds(150))
                if let stage {
                    proxy.scrollTo(stage, anchor: .top)
                } else if let next {
                    proxy.scrollTo(next, anchor: .center)
                }
            }
        }
    }
}

/// A stage's banner (PathMap.tsx `Banner`): its name and pass bar at the left, how far along at
/// the right as a thin white meter and a bare count, with the triangle and a number when some are
/// Shaky, and a check once it's done. The words for all of it are VoiceOver's.
private struct PathBanner: View {
    let stage: ReadyPath.Stage
    let n: Int
    let here: Bool
    /// Under 420 pt: a shorter meter, and the check's room only once it's done.
    let narrow: Bool

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: stage.name)
                    .font(.inter(.bold, size: 19, relativeTo: .title3))
                if !stage.about.isEmpty {
                    Text(verbatim: stage.about)
                        .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                if stage.shaky > 0 {
                    HStack(spacing: 4) {
                        Image(icon: "web.weak")
                            .font(.system(size: 16, weight: .semibold))
                        Text(String(stage.shaky))
                    }
                }
                Capsule().fill(Color.onGrid.opacity(0.3))
                    .frame(width: narrow ? 48 : 80, height: 6)
                    .overlay(alignment: .leading) {
                        GeometryReader { g in
                            Capsule().fill(Color.onGrid).frame(width: g.size.width * stage.fill)
                        }
                    }
                    .clipShape(Capsule())
                Text("\(stage.have)/\(stage.total)")
            }
            .font(.inter(.bold, size: 13, relativeTo: .footnote))
            .monospacedDigit()
            .fixedSize()
            // The check's place stays (but on the narrowest banners), so the count never moves
            // onto the lime corner, where white can't be read.
            if stage.done || !narrow {
                ZStack {
                    if stage.done {
                        Circle().fill(Color.pathDone)
                        Image(icon: "lucide.check")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Color.pathDoneIcon)
                    }
                }
                .frame(width: 36, height: 36)
            }
        }
        .foregroundStyle(.onGrid)
        .shadow(color: .black.opacity(0.18), radius: 1, y: 1)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(
            LinearGradient(
                stops: [.init(color: .pathBanner, location: 0.9), .init(color: .pathDone, location: 1)],
                startPoint: .bottomLeading, endPoint: .topTrailing
            ),
            in: .rect(cornerRadius: 12, style: .continuous)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stage.name)\(here ? ", you’re here" : "")")
        .accessibilityValue("Stage \(n): \(stage.status)\(stage.done ? ", done" : "")")
        .accessibilityAddTraits(.isHeader)
    }
}

/// The three faces a step can have (PathMap.tsx `FACE`): its face, the darker lip under it and
/// its icon's color.
enum PathFace {
    case done, next, open

    var face: Color { self == .done ? .pathDone : self == .next ? .pathNext : .pathOpen }
    var lip: Color { self == .done ? .pathDoneLip : self == .next ? .pathNextLip : .pathOpenLip }
    var icon: Color { self == .done ? .pathDoneIcon : self == .next ? .onGrid : .pathOpenIcon }
}

/// A stage's steps on the curve, then its trophy. Each step sits right of the centre line by a
/// bulge that repeats every four steps; Scott's pictures sit in the hollows on the left.
private struct PathStageSteps: View {
    let stage: ReadyPath.Stage
    /// The stage's place, 0 to 4: the big icons alternate lime and blue.
    let n: Int
    let items: [ReadyPath.Item]
    /// The id of the item to do next.
    let next: String?
    let width: CGFloat

    @Environment(\.content) private var catalog

    /// How far each step sits right of the centre line, at the path's full 700 pt, repeating.
    private static let BULGE: [CGFloat] = [0, 48, 80, 48]

    /// The centre line, a little left of the middle (further left on a phone, where names need room).
    private var center: CGFloat { width * (width >= 520 ? 0.46 : 0.38) }
    private func offset(_ x: CGFloat) -> CGFloat { x / 700 * width }

    var body: some View {
        let art = PathArt.placed(stage.id, count: items.count)
        VStack(alignment: .leading, spacing: 20) {
            ForEach(Array(items.enumerated()), id: \.element.id) { j, item in
                let look: PathFace = item.done ? .done : item.id == next ? .next : .open
                PathNode(
                    stage: stage.id, item: item, look: look,
                    x: center + offset(Self.BULGE[j % 4]), width: width,
                    art: art[j], artX: center * 0.52, n: n, phone: width < 520
                )
                .padding(.top, look == .next ? 24 : 0)
                .id(item.id)
            }
            trophy(x: center + offset(Self.BULGE[items.count % 4]))
                .padding(.top, 6)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(stage.name) steps")
    }

    /// The stage's end: a trophy, lime once the stage is done.
    private func trophy(x: CGFloat) -> some View {
        let f: PathFace = stage.done ? .done : .open
        return ZStack {
            Circle().fill(f.lip).offset(y: 7)
            Circle().fill(f.face)
            Image(icon: "lucide.trophy")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(f.icon)
        }
        .frame(width: 80, height: 80)
        .padding(.leading, max(0, x - 40))
        .frame(height: 87, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stage.done ? "\(stage.name) complete" : "\(stage.name) trophy, not yet earned")
    }
}

/// One step: a round, pressable button on the curve (a check once done, else a star), its name to
/// the right, filling the room to the path's edge; the name is part of the button. The step to do
/// next carries the Start bubble and a soft ring.
private struct PathNode: View {
    let stage: ReadyPath.StageId
    let item: ReadyPath.Item
    let look: PathFace
    /// The step's centre, from the path's left edge.
    let x: CGFloat
    let width: CGFloat
    let art: PathArt?
    let artX: CGFloat
    let n: Int
    let phone: Bool

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog

    var body: some View {
        let start = look == .next
        let name = HomeRules.itemName(stage, item, in: catalog)
        ZStack(alignment: .topLeading) {
            Button {
                router.openAddress(item.to, in: catalog)
            } label: {
                HStack(spacing: 16) {
                    PathCircle(look: look)
                    Text(verbatim: item.title)
                        .font(.inter(.semibold, size: 15, relativeTo: .subheadline))
                        .foregroundStyle(.inkStrong)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: max(60, width - x - 50), alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(PathPress())
            .overlay(alignment: .topLeading) {
                if start { StartBubble().offset(x: 34 - 40, y: -46).allowsHitTesting(false) }
            }
            .padding(.leading, max(0, x - 34))
            .help(item.task)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(name): \(item.detail)\(item.done ? ", done" : "")\(start ? ". Start here" : "")")
            .accessibilityAddTraits(.isButton)
        }
        .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
        // Drawn over the row, as the web's absolutely placed picture: it adds nothing to its height.
        .overlay {
            if let art {
                PathPicture(art: art, n: n, phone: phone)
                    .position(x: artX, y: 37)
            }
        }
    }
}

/// The step's round, pressable face: its lip under it, sinking as it's pressed.
private struct PathCircle: View {
    let look: PathFace
    @Environment(\.isPressedPath) private var pressed

    var body: some View {
        ZStack {
            Circle().fill(look.lip).offset(y: 6)
            Circle().fill(look.face)
                .overlay {
                    Image(icon: look == .done ? "lucide.check" : "lucide.star.fill")
                        .font(.system(size: 28, weight: look == .done ? .heavy : .regular))
                        .foregroundStyle(look.icon)
                }
                .offset(y: pressed ? 5 : 0)
        }
        .frame(width: 68, height: 68)
        .background {
            if look == .next {
                Circle().stroke(Color.pathNext.opacity(0.2), lineWidth: 4).padding(-8)
            }
        }
        .accessibilityHidden(true)
    }
}

extension EnvironmentValues {
    @Entry var isPressedPath = false
}

/// Presses a step's face down onto its lip (instant under Reduce Motion).
private struct PathPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.isPressedPath, configuration.isPressed)
            .animation(reduceMotion ? nil : Motion.feedback, value: configuration.isPressed)
    }
}

/// "START" over the step to do next, with its tail toward it.
private struct StartBubble: View {
    var body: some View {
        Text("START")
            .font(.inter(.bold, size: 13, relativeTo: .footnote))
            .tracking(0.6)
            .foregroundStyle(.brand)
            .fixedSize()
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.surface, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.cardBorder, lineWidth: 2))
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Color.surface)
                    .frame(width: 10, height: 10)
                    .overlay(alignment: .bottomTrailing) {
                        Rectangle().fill(Color.cardBorder).frame(width: 2)
                    }
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Color.cardBorder).frame(height: 2)
                    }
                    .rotationEffect(.degrees(45))
                    .offset(y: 5)
            }
            .frame(width: 80)
            .accessibilityHidden(true)
    }
}

/// A picture in a bend's hollow (PathMap.tsx `STAGE_ART`): Scott's illustration asking an example
/// question in a speech bubble, or a stage's big icon. The bubble goes on a phone, where the
/// picture shrinks.
struct PathArt: Hashable {
    let image: String?
    let icon: String?
    let say: String?
    /// The bend (1-based step) it's pinned to, else the next bend in order.
    var node: Int?

    private static let ART: [ReadyPath.StageId: [PathArt]] = [
        .story: [PathArt(image: "path-your-story", icon: nil, say: "Walk me through your resume.")],
        .core: [
            PathArt(image: "path-financial-analysis", icon: nil, say: "What is EBITDA, and why is it so widely used?"),
            PathArt(image: "path-ev-ebitda-vs-pe", icon: nil, say: "Why is EV/EBITDA used more often than P/E?"),
            PathArt(image: "path-stock-vs-cash", icon: nil, say: "Why would an acquirer pay with stock instead of cash?"),
            PathArt(image: "path-deal-youve-followed", icon: nil, say: "Tell me about a deal you’ve followed."),
        ],
        .depth: [
            PathArt(image: "path-profitable-bankruptcy", icon: nil, say: "How can a profitable company go bankrupt?", node: 3),
            PathArt(image: "path-deferred-tax-liability", icon: nil, say: "What is a deferred tax liability?", node: 7),
            PathArt(image: "path-football-field", icon: nil, say: "What is a football field chart?", node: 11),
        ],
        .stories: [PathArt(image: nil, icon: "book-open-user", say: nil)],
        .mocks: [PathArt(image: nil, icon: "chats-circle", say: nil)],
    ]

    /// Each picture's step: the 3rd, the 7th, the 11th… (a short stage, its middle); past the
    /// stage's last bend there's no room for it.
    static func placed(_ stage: ReadyPath.StageId, count: Int) -> [Int: PathArt] {
        var bends = (0..<count).filter { $0 % 4 == 2 }
        if bends.isEmpty { bends = [count / 2] }
        var out: [Int: PathArt] = [:]
        for (k, a) in (ART[stage] ?? []).enumerated() {
            let row = a.node.map { n in bends.first { $0 == n - 1 } } ?? (k < bends.count ? bends[k] : nil)
            if let row { out[row] = a }
        }
        return out
    }

    /// The stage's first illustration, for Home's hero; none for a stage drawn with an icon.
    static func image(of stage: ReadyPath.StageId) -> String? {
        ART[stage]?.lazy.compactMap(\.image).first
    }

    /// The question an illustration asks in its bubble, for the welcome's intro.
    static func asks(_ image: String) -> String? {
        ART.values.lazy.flatMap { $0 }.first { $0.image == image }?.say
    }
}

private struct PathPicture: View {
    let art: PathArt
    let n: Int
    let phone: Bool

    var body: some View {
        VStack(spacing: 12) {
            if let say = art.say, !phone {
                Text(verbatim: say)
                    .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                    .foregroundStyle(.cardBody)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(width: 200, alignment: .leading)
                    .background(Color.surface, in: .rect(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.cardBorder, lineWidth: 2))
            }
            if let image = art.image {
                Image(image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: phone ? 88 : 200, maxHeight: 125)
            } else if let icon = art.icon {
                DuotoneIcon(icon, fill: n % 2 == 1 ? .pathNext : .pathDone, outline: .inkStrong, size: phone ? 72 : 120, scales: false)
            }
        }
        .fixedSize()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
