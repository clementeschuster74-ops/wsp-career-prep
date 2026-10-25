import SwiftUI

// The road to the interview (owner, 2026-10-23): the five stages of the path as stops on one line
// that ends at the interview, the first tile of Home's Your path phase; and the ring a stage's icon
// sits in, which Up next and the road share. Colors keep one job each: Progress Green fills a ring
// and checks a done stage, Prep Cyan rings the stage the student is on, the web's icon pastels say
// which stage a stop is.

extension ReadyPath.StageId {
    /// The stage's Phosphor glyph, as Your path draws it.
    var icon: String {
        switch self {
        case .story: "user-check"
        case .core: "target"
        case .depth: "stack"
        case .stories: "book-open-user"
        case .mocks: "chats-circle"
        }
    }
}

/// A stage's icon in its ring: the track, Progress Green as far as the stage has come, and a check
/// badge once it's done. Decorative; the row or tile around it says where the stage stands.
struct StageRing: View {
    let stage: ReadyPath.Stage
    var size: CGFloat = 52

    var body: some View {
        let line = max(3, size * 0.08)
        ZStack {
            Circle().stroke(stage.done ? Color.progress : Color.tab, lineWidth: line)
            Circle()
                .trim(from: 0, to: stage.done ? 1 : max(0, min(1, stage.fill)))
                .stroke(Color.progress, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            DuotoneIcon(stage.id.icon, size: size * 0.54, scales: false)
        }
        .padding(line / 2)
        .frame(width: size, height: size)
        .overlay(alignment: .bottomTrailing) {
            if stage.done {
                Image(icon: "lucide.check")
                    .font(.system(size: size * 0.22, weight: .heavy))
                    .foregroundStyle(.onInk)
                    .frame(width: size * 0.44, height: size * 0.44)
                    .background(Color.progress, in: .circle)
                    .overlay(Circle().strokeBorder(Color.surface, lineWidth: 2))
                    .offset(x: 4, y: 4)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Your path phase: the road to the interview, a stop per stage, each its icon in its ring (the
/// stage the student is on larger, ringed in Prep Cyan), joined by a line in Progress Green as far
/// as they've come, ending at the interview and its day.
///
/// Where every name fits whole under its stop (iPad, Mac), the road runs across as one button to
/// Your path, each name over where the stage stands, and the stage the student is on follows as its
/// own tile with its checklist (`StageHereTile`). Elsewhere (iPhone, accessibility sizes) it runs
/// down, each stop beside its words and a button to the stage, the stage the student is on open on
/// the road with what it takes and its checklist, so it shows once and no word is ever cut
/// (DESIGN.md, The Whole Words Rule).
struct PathTiles: View {
    let path: [ReadyPath.Stage]
    let here: ReadyPath.Stage?
    /// The checklist of the stage the student is on.
    let items: [ReadyPath.Item]
    /// The interview's day ("Oct 31"), when the student has set one.
    let interview: String?

    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The current stage's checklist shows; the student can fold it away (owner, 2026-10-23),
    /// remembered across launches and shared with the tile on iPad and Mac.
    @AppStorage(ChecklistFold.key) private var checklistOpen = true
    @State private var width: CGFloat = 0
    /// A column's width that holds the longest word of a name ("Technicals") whole.
    @ScaledMetric(relativeTo: .caption) private var nameWidth: CGFloat = 100

    private var across: Bool {
        !typeSize.isAccessibilitySize && width / CGFloat(path.count + 1) >= nameWidth
    }

    var body: some View {
        Group {
            if across {
                VStack(spacing: 12) {
                    roadButton
                    if let here {
                        StageHereTile(stage: here, items: items)
                    }
                }
            } else {
                column
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .homeCardSurface()
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Your path")
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width - 32 } action: { width = $0 }
    }

    private var hereIndex: Int {
        here.flatMap { h in path.firstIndex { $0.id == h.id } } ?? path.count
    }

    // MARK: Across

    private var roadButton: some View {
        Button {
            router.open(.yourPath())
        } label: {
            road
                .homeTile()
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your path")
        .accessibilityValue(value)
        .accessibilityAddTraits(.isButton)
    }

    private var value: String {
        var parts = [HomeRules.pathCount(path)]
        if let here { parts.append("You are on \(here.name): \(here.status)") }
        parts.append(interview.map { "Interview \($0)" } ?? "Interview")
        return parts.joined(separator: ". ")
    }

    /// The stops in a row over the line, each name and where it stands under its stop.
    private var road: some View {
        let count = path.count + 1
        return HStack(alignment: .top, spacing: 0) {
            ForEach(Array(path.enumerated()), id: \.element.id) { i, stage in
                VStack(spacing: 6) {
                    stop(stage, on: i == hereIndex)
                        .frame(height: 68)
                    label(stage.name, detail: stage.done ? "Done" : stage.status, on: i == hereIndex)
                }
                .frame(maxWidth: .infinity)
            }
            VStack(spacing: 6) {
                finish.frame(height: 68)
                label("Interview", detail: interview, on: false)
            }
            .frame(maxWidth: .infinity)
        }
        .background(alignment: .top) {
            // The line, from the first stop's centre to the interview's, solid as far as the stage
            // the student is on.
            GeometryReader { proxy in
                let step = proxy.size.width / CGFloat(count)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.tab)
                        .frame(width: step * CGFloat(count - 1), height: 4)
                    Capsule().fill(Color.progress)
                        .frame(width: step * CGFloat(min(hereIndex, path.count)), height: 4)
                }
                .offset(x: step / 2, y: 32)
            }
        }
    }

    /// Under a stop on the road: the name a word a line, whole, then where it stands.
    private func label(_ title: String, detail: String?, on: Bool) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: title.replacingOccurrences(of: " ", with: "\n"))
                .font(.inter(on ? .bold : .semibold, size: 12, relativeTo: .caption))
                .foregroundStyle(on ? Color.brand : Color.inkStrong)
                .fixedSize()
            if let detail {
                Text(verbatim: detail)
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
                    .monospacedDigit()
                    .foregroundStyle(.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 4)
    }

    // MARK: Down

    /// The stops down the tile, joined by the line, each beside its words; the stage the student is
    /// on open with its checklist; the interview at the end.
    private var column: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(path.enumerated()), id: \.element.id) { i, stage in
                let on = i == hereIndex
                Button {
                    router.open(.yourPath(stage: stage.id.rawValue))
                } label: {
                    row(index: i) {
                        stop(stage, on: on)
                    } words: {
                        words(stage.name, about: on ? stage.about : nil, detail: stage.done ? "Done" : stage.status, on: on)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(HomeRules.stageLabel(stage, here: on))
                .accessibilityAddTraits(.isButton)
                .overlay(alignment: .topTrailing) {
                    if on && !items.isEmpty {
                        ChecklistFold(open: $checklistOpen, stage: stage.name).padding(.top, 2)
                    }
                }
                if on && !items.isEmpty && checklistOpen {
                    checklist(stage)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
            }
            row(index: path.count) {
                finish
            } words: {
                words("Interview", about: nil, detail: interview, on: false)
            }
            .accessibilityElement(children: .combine)
        }
        // The checklist slides out from under its stage, not over the stops below.
        .clipped()
    }

    /// One stop: the line in from the stop before (solid once reached) and out to the next, the
    /// stop on it, the words beside.
    private func row(index i: Int, @ViewBuilder stop: () -> some View, @ViewBuilder words: () -> some View) -> some View {
        HStack(spacing: 14) {
            stop()
                .padding(.vertical, 6)
                .frame(width: 66)
                .frame(maxHeight: .infinity)
                .background {
                    VStack(spacing: 0) {
                        line(i == 0 ? nil : i <= hereIndex)
                        line(i == path.count ? nil : i < hereIndex)
                    }
                }
            words()
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// A stretch of the line: Progress Green once reached, Tab ahead, none before the first stop or
    /// after the last.
    private func line(_ reached: Bool?) -> some View {
        Rectangle()
            .fill(reached.map { $0 ? Color.progress : Color.tab } ?? Color.clear)
            .frame(width: 4)
    }

    /// The stage's checklist on the road, the line running on beside it.
    private func checklist(_ stage: ReadyPath.Stage) -> some View {
        HStack(alignment: .top, spacing: 14) {
            line(false)
                .frame(width: 66)
                .frame(maxHeight: .infinity)
            VStack(spacing: 0) {
                ForEach(items, id: \.id) { item in
                    Divider().overlay(Color.cardBorder)
                    ChecklistRow(item: item)
                }
            }
            .padding(.bottom, 8)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(stage.name) checklist")
    }

    private func words(_ title: String, about: String?, detail: String?, on: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if on {
                Text("You are here")
                    .font(.inter(.semibold, size: 12, relativeTo: .caption))
                    .foregroundStyle(.brand)
            }
            Text(verbatim: title)
                .font(.inter(on ? .bold : .semibold, size: on ? 17 : 15, relativeTo: .subheadline))
                .foregroundStyle(.inkStrong)
            if let about {
                Text(verbatim: about)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.cardBody)
            }
            if let detail {
                Text(verbatim: detail)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .monospacedDigit()
                    .foregroundStyle(.muted)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }

    // MARK: Stops

    @ViewBuilder private func stop(_ stage: ReadyPath.Stage, on: Bool) -> some View {
        if on {
            StageRing(stage: stage, size: 54)
                .background(Color.surface, in: .circle)
                .padding(5)
                .overlay(Circle().strokeBorder(Color.brand, lineWidth: 2.5))
        } else {
            StageRing(stage: stage, size: 40)
                .background(stage.done ? Color.progressSoft : Color.surface, in: .circle)
        }
    }

    /// The interview, the road's end.
    private var finish: some View {
        DuotoneIcon("briefcase", size: 22, scales: false)
            .frame(width: 40, height: 40)
            .background(Color.row, in: .circle)
    }
}

/// The chevron that folds the current stage's checklist away and back, its state kept on the device
/// under `key`. A 44 pt target; the chevron turns as the list slides.
struct ChecklistFold: View {
    static let key = "home.checklistOpen"
    @Binding var open: Bool
    let stage: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            withAnimation(Motion.resolved(.spring(duration: 0.3, bounce: 0), reduceMotion: reduceMotion)) { open.toggle() }
        } label: {
            Image(icon: "lucide.chevron-down")
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(.iconMuted)
                .rotationEffect(.degrees(open ? 180 : 0))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(stage) checklist")
        .accessibilityValue(open ? "Expanded" : "Collapsed")
        .help(open ? "Hide the checklist" : "Show the checklist")
    }
}

// MARK: - Your path at a glance

/// Home's iPhone path tile (owner, 2026-10-23, "Today"): the five stages as the web's numbered
/// marks on a line, each with its meter, then the stage the student is on and where it stands. The
/// whole tile opens Your path, where every stage's checklist is.
struct PathGlance: View {
    let path: [ReadyPath.Stage]
    let here: ReadyPath.Stage?

    @Environment(Router.self) private var router
    @ScaledMetric(relativeTo: .body) private var mark: CGFloat = 32

    var body: some View {
        Button {
            router.open(.yourPath())
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        title
                        Spacer(minLength: 8)
                        open
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        title
                        open
                    }
                }
                marks.padding(.top, 14)
                if let here {
                    let next = path.first { !$0.done && $0.id != here.id && $0.fill > 0 }
                    HStack(spacing: 6) {
                        Text(verbatim: here.name)
                            .font(.inter(.semibold, size: 13, relativeTo: .footnote))
                            .foregroundStyle(.inkStrong)
                        Text(verbatim: "You’re here")
                            .font(.inter(.medium, size: 11.5, relativeTo: .caption2))
                            .foregroundStyle(.brand)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 2)
                            .background(Color.brandSoft, in: .capsule)
                            .fixedSize()
                    }
                    .padding(.top, 12)
                    Text(verbatim: here.status + (next.map { " · then \($0.name), \($0.status)" } ?? ""))
                        .font(.inter(.regular, size: 12, relativeTo: .caption))
                        .monospacedDigit()
                        .foregroundStyle(.cardBody)
                        .padding(.top, 2)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(16)
        .homeCardSurface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your path, \(HomeRules.pathCount(path))")
        .accessibilityValue(here.map { "You’re here: \($0.name), \($0.status)" } ?? "")
        .accessibilityHint("Opens Your path")
        .accessibilityAddTraits(.isButton)
    }

    private var title: some View {
        Text("Your path")
            .font(.inter(.semibold, size: 14, relativeTo: .subheadline))
            .foregroundStyle(.inkStrong)
            .accessibilityAddTraits(.isHeader)
    }

    private var open: some View {
        HStack(spacing: 4) {
            Text(verbatim: HomeRules.pathCount(path) + " · Open")
            Image(icon: "lucide.arrow-right").accessibilityHidden(true)
        }
        .font(.inter(.medium, size: 12.5, relativeTo: .footnote))
        .foregroundStyle(.brand)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The marks spread across the tile on a hairline, each over its stage's meter.
    private var marks: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(path.enumerated()), id: \.element.id) { i, stage in
                if i > 0 { Spacer(minLength: 4) }
                VStack(spacing: 8) {
                    StageMark(stage: stage, n: i + 1, here: stage.id == here?.id)
                    Bar(value: stage.fill, height: 4).frame(width: mark + 8)
                }
            }
        }
        .background(alignment: .top) {
            Rectangle().fill(Color.cardBorder).frame(height: 2)
                .padding(.horizontal, mark / 2)
                .padding(.top, mark / 2 - 1)
        }
        .accessibilityHidden(true)
    }
}
