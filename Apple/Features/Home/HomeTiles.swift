import SwiftUI

// Home's bento tiles (owner, 2026-10-23), the pieces the four phases add to the web's cards: each
// phase's heading, the streak sheet the bar opens, the stage the student is on (with its
// checklist) under the road, Achievements, and Mock interviews as Statistics' last count. Every
// tile is one button with one accessibility name, or a card of rows that are.

/// A phase's heading: Today needs none (the greeting is it); Your path, Where you stand and Your
/// record each start with one, a link on the right where the phase has a page of its own. Pinned
/// while its phase scrolls by.
struct PhaseHeader<Trailing: View>: View {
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
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            // A section title in the web's weight (semibold), a size under the greeting's.
            Text(title)
                .font(.inter(.semibold, size: 20, relativeTo: .title3))
                .tracking(-0.3)
                .foregroundStyle(.inkStrong)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            trailing
        }
        .padding(.top, 8)
        .padding(.bottom, 8)
        .frame(minHeight: 48, alignment: .bottom)
    }
}

extension PhaseHeader where Trailing == EmptyView {
    init(_ title: String) {
        self.init(title, trailing: { EmptyView() })
    }
}

/// The link at a phase heading's end: "1 of 5 stages done" and a chevron, in Prep Cyan.
struct PhaseLink: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title).monospacedDigit()
                Image(icon: "lucide.chevron-right")
                    .font(.system(size: 15, weight: .semibold))
                    .accessibilityHidden(true)
            }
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

// MARK: - Practice streak

extension View {
    /// "Practice streak": the run, the week and the reminder, in a sheet on iPhone and a popover on
    /// iPad and Mac, as tall as what it holds.
    func streakSheet(isPresented: Binding<Bool>, progress: Progress.State, next: ReadyPath.Item?) -> some View {
        modifier(StreakSheet(open: isPresented, progress: progress, next: next))
    }
}

private struct StreakSheet: ViewModifier {
    @Binding var open: Bool
    let progress: Progress.State
    let next: ReadyPath.Item?
    /// The sheet's content height, so the sheet is as tall as what it holds.
    @State private var fitted: CGFloat = 320

    func body(content: Content) -> some View {
        content.popover(isPresented: $open, arrowEdge: .top) {
            NavigationStack {
                ScrollView {
                    StreakDetail(progress: progress, next: next, onOpen: { open = false })
                        .padding(16)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fitted = $0 }
                }
                .navigationTitle("Practice streak")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { open = false }
                    }
                }
            }
            .frame(minWidth: 320, idealWidth: 360, minHeight: 280)
            // Bar and drag indicator are about 60 pt; a larger text size grows it, and it scrolls
            // from the large detent rather than clipping.
            .presentationDetents([.height(fitted + 60), .large])
            .presentationDragIndicator(.visible)
            .presentationCompactAdaptation(.sheet)
        }
    }
}

// MARK: - Your path

/// The stage the student is on, outlined in Prep Cyan: its ring, "You are here", what it takes, then
/// its checklist, each row opening where to work on it. The heading opens Your path on the stage.
struct StageHereTile: View {
    let stage: ReadyPath.Stage
    let items: [ReadyPath.Item]

    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(ChecklistFold.key) private var open = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 4) {
            Button {
                router.open(.yourPath(stage: stage.id.rawValue))
            } label: {
                HStack(spacing: 14) {
                    StageRing(stage: stage, size: 60)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("You are here")
                            .font(.inter(.semibold, size: 13, relativeTo: .footnote))
                            .foregroundStyle(.brand)
                        Text(verbatim: stage.name)
                            .font(.inter(.bold, size: 19, relativeTo: .title3))
                            .foregroundStyle(.inkStrong)
                        Text(verbatim: stage.about)
                            .font(.inter(.regular, size: 13, relativeTo: .footnote))
                            .foregroundStyle(.muted)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(HomeRules.stageLabel(stage, here: true))
            .accessibilityHint("\(stage.about). Opens Your path")
            .accessibilityAddTraits(.isButton)
                if !items.isEmpty { ChecklistFold(open: $open, stage: stage.name) }
            }
            if open {
                VStack(spacing: 0) {
                    ForEach(items, id: \.id) { item in
                        Divider().overlay(Color.cardBorder)
                        ChecklistRow(item: item)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("\(stage.name) checklist")
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .clipped()
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.surface, in: .rect(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.brand, lineWidth: 1.5))
    }
}

// MARK: - Your record

/// Achievements as a row tile: the trophy, how many are earned, a Progress Green bar of them.
/// Opens the achievements.
struct AchievementsTile: View {
    let badges: [Badges.Status]

    @Environment(Router.self) private var router

    var body: some View {
        let earned = badges.filter(\.earned).count
        Button {
            router.open(.achievements)
        } label: {
            // A row: the trophy beside the name and count, the bar under both.
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    DuotoneIcon("trophy", size: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Achievements")
                            .font(.inter(.semibold, size: 15, relativeTo: .subheadline))
                            .foregroundStyle(.inkStrong)
                        Text("\(earned) of \(badges.count) earned")
                            .font(.inter(.regular, size: 13, relativeTo: .footnote))
                            .monospacedDigit()
                            .foregroundStyle(.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(icon: "lucide.chevron-right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.muted)
                }
                Bar(value: badges.isEmpty ? 0 : Double(earned) / Double(badges.count), height: 6, tint: .progress)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .homeTile()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Achievements")
        .accessibilityValue("\(earned) of \(badges.count) earned")
        .accessibilityAddTraits(.isButton)
    }
}

