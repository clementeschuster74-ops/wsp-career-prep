import SwiftUI

// Your path (src/components/home/Home.tsx `YourPath`, at /home/path): the five stages to ready,
// each with its checklist. The stage the student is on starts open; the others fold to a line (a
// done one says so), opened on demand. A stage named in the address (`#core`, from Home's strip) is
// scrolled to, open. A row opens exactly what it counts, as a sealed drill that returns here, or a
// mock interview's setup.
//
// iPhone layout, against the web at 375 px: the page is a screen pushed on the Home tab, its large
// title "Your path" with the sub-line under it, then Up next, then the stages as one column along
// the web's line: a circle (a check once done, else its number, filled for the stage you are on)
// and the stage's card. On a phone the icon goes and "You’re here" wraps under the text, as on the
// web; a checklist row puts where it stands under the title. iPad and Mac keep the web's 860 pt
// column with the icon and the pill beside the text.
//
// Native touches: the system navigation bar and large title, a disclosure that animates (not with
// Reduce Motion) and reads as expanded or collapsed, 44 pt rows, Dynamic Type that stacks them.

struct YourPathView: View {
    /// The stage to open and scroll to (`ReadyPath.StageId` raw value).
    let stage: String?

    @Environment(ProgressStore.self) private var progressStore
    @Environment(RoleStore.self) private var roles
    @Environment(\.content) private var catalog
    @Environment(\.isRegularWidth) private var isRegularWidth

    // Explicit: the environment values are private.
    init(stage: String?) {
        self.stage = stage
    }

    var body: some View {
        let progress = progressStore.state
        let data = HomeData(progress, role: roles.role, from: ReadyPath.YOUR_PATH, allStages: true, in: catalog)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(HomeRules.pathSubline(role: data.role, data.path))
                        .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                        .monospacedDigit()
                        .foregroundStyle(.cardBody)
                    UpNextCard(stage: data.here, items: data.hereItems, progress: progress, role: data.role)
                        .padding(.top, 20)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(data.path.enumerated()), id: \.element.id) { i, s in
                            PathStage(
                                stage: s, n: i + 1, last: i == data.path.count - 1, here: s.id == data.here?.id,
                                named: stage == s.id.rawValue, items: data.items[s.id] ?? []
                            )
                            .id(s.id.rawValue)
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Your path to ready")
                    .padding(.top, 24)
                }
                .frame(maxWidth: 860, alignment: .leading)
                .padding(.horizontal, isRegularWidth ? 28 : 16)
                .padding(.top, 8)
                .padding(.bottom, 64)
                .frame(maxWidth: .infinity)
            }
            .background(.page)
            .navigationTitle("Your path")
            .task {
                // The stage a link names, after the page has laid out.
                guard let stage else { return }
                try? await Task.sleep(for: .milliseconds(150))
                proxy.scrollTo(stage, anchor: .top)
            }
        }
    }
}

/// One stage of the path: a circle on the line, and beside it the stage as a card with its
/// checklist, each item opening where to work on it (Home.tsx:479-560).
private struct PathStage: View {
    let stage: ReadyPath.Stage
    let n: Int
    let last: Bool
    let here: Bool
    /// The address named this stage.
    let named: Bool
    let items: [ReadyPath.Item]

    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open: Bool

    init(stage: ReadyPath.Stage, n: Int, last: Bool, here: Bool, named: Bool, items: [ReadyPath.Item]) {
        self.stage = stage
        self.n = n
        self.last = last
        self.here = here
        self.named = named
        self.items = items
        _open = State(initialValue: here || named)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            // The circle, and the line down to the next stage.
            VStack(spacing: 4) {
                StageMark(stage: stage, n: n, here: here)
                if !last {
                    Rectangle().fill(Color.cardBorder).frame(width: 2).frame(maxHeight: .infinity)
                }
            }
            card
                .padding(.bottom, last ? 0 : 16)
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Button {
                withAnimation(reduceMotion ? nil : Motion.reveal) { open.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Image(icon: "lucide.chevron-down")
                        .font(.system(size: 14, weight: .medium))
                        .rotationEffect(.degrees(open ? 180 : 0))
                        .accessibilityHidden(true)
                    Text(HomeRules.checklistToggle(open: open, count: items.count))
                }
                .font(.inter(.medium, size: 12.5, relativeTo: .caption))
                .foregroundStyle(.inkStrong)
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? "Expanded" : "Collapsed")
            if open {
                VStack(spacing: 0) {
                    ForEach(items, id: \.id) { ChecklistRow(item: $0) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("\(stage.name) checklist")
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.cardBorder))
    }

    /// The icon (beside the text on wide screens only), the name, what it takes and where it stands,
    /// and "You’re here" for the stage the student is on.
    private var header: some View {
        let pill = Text("You’re here")
            .font(.inter(.medium, size: 11.5, relativeTo: .caption))
            .foregroundStyle(.brand)
            .padding(.horizontal, 10)
            .padding(.vertical, 2)
            .background(Color.brandSoft, in: .capsule)
        return HStack(alignment: .top, spacing: 12) {
            if isRegularWidth {
                DuotoneIcon(Self.icon(stage.id), fill: Curriculum.iconFill(row: n - 1))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: stage.name)
                    .font(.inter(.semibold, size: 16, relativeTo: .headline))
                    .foregroundStyle(.inkStrong)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: stage.about)
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
                    .foregroundStyle(.cardBody)
                Text(verbatim: stage.done ? "Done" : stage.status)
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
                    .monospacedDigit()
                    .foregroundStyle(.muted)
                // On a phone it wraps under the text, which keeps its width.
                if here && !isRegularWidth { pill.padding(.top, 6) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if here && isRegularWidth { pill }
        }
    }

    /// Each stage's Phosphor glyph.
    private static func icon(_ id: ReadyPath.StageId) -> String {
        switch id {
        case .story: "user-check"
        case .core: "target"
        case .depth: "stack"
        case .stories: "book-open-user"
        case .mocks: "chats-circle"
        }
    }
}

/// An item as one row of its stage's checklist, the whole row the button: a check on the left
/// (empty until done), its title, where it stands, then the arrow (Home.tsx:560-600).
private struct ChecklistRow: View {
    let item: ReadyPath.Item

    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog

    var body: some View {
        Button {
            router.openAddress(item.to, in: catalog)
        } label: {
            HStack(spacing: 12) {
                check
                // A long title wraps to a second line rather than being cut off; where it does not
                // fit beside where it stands, that goes under it.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        title.frame(maxWidth: .infinity, alignment: .leading)
                        detail
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        title
                        detail
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Image(icon: "lucide.arrow-right")
                    .font(.system(size: 16))
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.title): \(item.detail)\(item.done ? " (done)" : "")")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private var check: some View {
        if item.done {
            Image(icon: "lucide.check")
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(.onInk)
                .frame(width: 16, height: 16)
                .background(Color.progress, in: .circle)
                .accessibilityHidden(true)
        } else {
            Circle().strokeBorder(Color.iconFaint, lineWidth: 2)
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
        }
    }

    private var title: some View {
        Text(verbatim: item.title)
            .font(.inter(.medium, size: 14, relativeTo: .subheadline))
            .foregroundStyle(.inkStrong)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var detail: some View {
        Text(verbatim: item.detail)
            .font(.inter(.regular, size: 12.5, relativeTo: .caption))
            .monospacedDigit()
            .foregroundStyle(.cardBody)
            .multilineTextAlignment(.leading)
    }
}
