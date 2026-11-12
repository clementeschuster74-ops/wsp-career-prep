import SwiftUI

// Explore, the iPhone tab for the destinations the tab bar doesn't hold: the student's career desk
// (owner, 2026-11-11: the grouped list of five links left half the screen empty and said nothing).
// "Career tools": Resume Builder as the largest tile, with the student's resume drawn as the
// library draws it; Applications and Networking side by side with their counts. "Learning
// resources": Your path with how far along and the step to do next, and Books. Every line comes
// from the destination's own store as the tab shows (`ExploreRules`), and a store with nothing
// says so. iPad and Mac list these destinations in the sidebar instead.
//
// The shell owns the tab's stack (its path is `[Page]`, so a tile is `NavigationLink(value: page)`)
// and its destinations; this is the stack's root.
//
// Native touches: the large title, the profile's initials in the bar, the tiles' plain press and
// pointer highlight, one VoiceOver name per tile.
struct ExploreView: View {
    @Environment(ApplicationsStore.self) private var tracker
    @Environment(ProgressStore.self) private var progressStore
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goals
    @Environment(\.content) private var catalog
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var requests = RequestMemo()

    private let library = ResumeLibrary.shared
    private let contacts = CrmStore.shared

    /// Two columns at the usual sizes, one before a tile would break its words (as Home's grid).
    @ScaledMetric(relativeTo: .headline) private var minTile: CGFloat = 150

    /// Between tiles, as on Home.
    private let gap = Space.snug

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: gap) {
                section("Career tools") {
                    ResumeTile(library: library)
                    HomeGrid(minWidth: typeSize.isAccessibilitySize ? .infinity : minTile, spacing: gap) {
                        applications
                        networking
                    }
                }
                section("Learning resources") {
                    path
                    ExploreTile(page: .books, icon: "lucide.book-open", title: "Books", lines: [ExploreRules.noBooks], inline: true)
                }
            }
            .padding(.horizontal, Space.base)
            .padding(.bottom, Space.base)
        }
        .background(.page)
        .navigationTitle("Explore")
        .hidesTabBarOnScroll()
        .solidBar()
        .toolbar {
            ProfileBarItem()
        }
    }

    /// A heading in Title 2 over its tiles, as Home's grid sections: no card around them.
    private func section<Tiles: View>(_ title: String, @ViewBuilder tiles: () -> Tiles) -> some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text(title)
                .textStyle(.title)
                .foregroundStyle(.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: gap) { tiles() }
        }
        .padding(.top, Space.tight)
    }

    private var applications: some View {
        let count = ExploreRules.applications(tracker.applications.count)
        return ExploreTile(
            page: .applications, icon: "lucide.briefcase-business", title: "Applications", count: count,
            // The bank, then when, each on its own line: joined, the narrow tile broke them mid-phrase.
            lines: ExploreRules.nextDate(tracker.applications)?.components(separatedBy: " · ") ?? []
        )
    }

    private var networking: some View {
        // Records it can't open aren't "no contacts": Networking shows why.
        contacts.error.isEmpty
            ? ExploreTile(page: .networking, icon: "lucide.users-round", title: "Networking",
                          count: ExploreRules.contacts(contacts.data.contacts.filter { !$0.archived }.count))
            : ExploreTile(page: .networking, icon: "lucide.users-round", title: "Networking", lines: [ExploreRules.crmUnreadable])
    }

    /// Path's own reading: every stage's checklist, and the step it marks Start.
    private var path: some View {
        let data = HomeData(progressStore.state, role: roles.role, from: ReadyPath.PATH, allStages: true, in: catalog)
        let steps = NextStep.candidates(data.here, data.hereItems, in: catalog)
        let request = requests.body(role: data.role, progress: data.progress, goals: goals.goals, catalog: catalog) {
            NextStep.requestBody(steps, Learner.learnerModel(role: data.role, progress: data.progress, goals: goals.goals, in: catalog))
        }
        let done = ExploreRules.pathSteps(data.path.flatMap { data.items[$0.id] ?? [] })
        let next = ExploreRules.nextStep(steps, pick: NextStep.cachedPick(request)?.pick?.id)
        return ExploreTile(
            page: .path, icon: "lucide.route", title: "Your path", lines: [next, done.line].compactMap { $0 },
            fill: done.fill, art: data.here.flatMap { PathArt.image(of: $0.id) }
        )
    }
}

// MARK: - Tiles

/// Resume Builder, the tab's largest tile: the student's resume as the library draws it (or a
/// blank page with nothing of theirs yet) beside the name and where it stands.
private struct ResumeTile: View {
    let library: ResumeLibrary

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var pageWidth: CGFloat = 76
    @ScaledMetric(relativeTo: .headline) private var iconSize: CGFloat = 22

    var body: some View {
        let resumes = library.resumes
        let shown = ExploreRules.shownResume(resumes, defaultID: library.defaultID)
        let parts = shown.map { ResumeLibraryView.titleParts(ResumeLibraryView.title($0)) }
        let lines = library.phase == .recovery ? [ExploreRules.resumeRecovery]
            : shown.map { ExploreRules.resumeLines($0, in: resumes) } ?? [ExploreRules.noResume]
        // At accessibility sizes the page goes above the words, so they keep the tile's width.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.snug))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.base))
        NavigationLink(value: Page.resume) {
            layout {
                // Above the words at accessibility sizes, the page stays a page, not a poster.
                page(shown).frame(width: typeSize.isAccessibilitySize ? 112 : pageWidth)
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text("Resume Builder")
                        .textStyle(.title1)
                        .foregroundStyle(.inkStrong)
                    if let parts {
                        Text(verbatim: parts.name)
                            .textStyle(.bodyMedium)
                            .foregroundStyle(.inkStrong)
                        if !parts.rest.isEmpty {
                            Text(verbatim: parts.rest).textStyle(.callout).foregroundStyle(.muted)
                        }
                    }
                    ForEach(lines, id: \.self) { line in
                        Text(verbatim: line).textStyle(.callout).foregroundStyle(.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .exploreTileFace()
        }
        .exploreTilePress()
        .accessibilityLabel(
            (["Resume Builder"] + [parts.map { [$0.name, $0.rest].filter { !$0.isEmpty }.joined(separator: " ") }].compactMap { $0 } + lines)
                .joined(separator: ", ")
        )
    }

    /// The resume's first page on white paper, as the library's tiles draw it; with none of the
    /// student's own, the library's blank page with the upload arrow.
    @ViewBuilder private func page(_ resume: JSONValue?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        if let resume {
            ResumePageSketch(resume: resume)
                .clipShape(shape)
                .overlay { shape.strokeBorder(Color.cardBorder, lineWidth: 1) }
        } else {
            shape.fill(Color.surface)
                .overlay { shape.strokeBorder(Color.cardBorder, lineWidth: 1) }
                .aspectRatio(ResumePageSketch.page.width / ResumePageSketch.page.height, contentMode: .fit)
                .overlay {
                    Image(icon: "lucide.upload")
                        .font(.system(size: min(iconSize, 32)))
                        .foregroundStyle(.brand)
                }
                .accessibilityHidden(true)
        }
    }
}

/// A destination's tile, Home's grid tile face: its 22 pt Prep Cyan icon at the top left, the
/// title, then a big number when there is something to count, the status lines, a meter, and a
/// picture at the trailing side (Path's illustration, hidden at accessibility sizes). The whole
/// tile is the link.
private struct ExploreTile: View {
    let page: Page
    let icon: String
    let title: String
    var count: ExploreRules.Count?
    var lines: [String] = []
    var fill: Double?
    var art: String?
    /// A short tile (Books): the status on the title's line, at its end.
    var inline = false

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .headline) private var iconSize: CGFloat = 22
    @ScaledMetric(relativeTo: .body) private var artHeight: CGFloat = 72

    var body: some View {
        NavigationLink(value: page) {
            HStack(alignment: .center, spacing: Space.base) {
                VStack(alignment: .leading, spacing: Space.tight) {
                    // The icon leads the title on one line, so the whole desk fits the first
                    // screen; at accessibility sizes it goes above, so the title keeps the width.
                    let header = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.tight))
                        : AnyLayout(HStackLayout(alignment: .center, spacing: Space.tight))
                    header {
                        Image(icon: icon)
                            .font(.system(size: iconSize))
                            .foregroundStyle(.brand)
                            .frame(width: iconSize, height: iconSize)
                            .accessibilityHidden(true)
                        Text(title)
                            .textStyle(.title)
                            .foregroundStyle(.inkStrong)
                            .fixedSize(horizontal: false, vertical: true)
                        if inlined {
                            Spacer(minLength: Space.tight)
                            Text(verbatim: shownLines.joined(separator: " "))
                                .textStyle(.callout)
                                .foregroundStyle(.muted)
                                .multilineTextAlignment(.trailing)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if !inlined { details }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if let art, !typeSize.isAccessibilitySize {
                    Image(art)
                        .resizable()
                        .scaledToFit()
                        .frame(height: artHeight)
                        .accessibilityHidden(true)
                }
            }
            .exploreTileFace()
        }
        .exploreTilePress()
        .accessibilityLabel(
            ([title] + [count.map { c in c.number.map { "\($0) \(c.words)" } ?? c.words }].compactMap { $0 } + extraLines)
                .map { $0.replacingOccurrences(of: " · ", with: ", ") }
                .joined(separator: ", ")
        )
    }

    private var inlined: Bool { inline && !typeSize.isAccessibilitySize }

    /// The big number, the status lines and the meter, under the title.
    private var details: some View {
        VStack(alignment: .leading, spacing: Space.hair) {
            if let number = count?.number {
                Text(verbatim: "\(number)")
                    .textStyle(.largeTitle)
                    .monospacedDigit()
                    .foregroundStyle(.inkStrong)
                    .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(number)))
                    .motion(Motion.control, value: number)
            }
            ForEach(shownLines, id: \.self) { line in
                Text(verbatim: line).textStyle(.callout).foregroundStyle(.muted)
            }
            if let fill {
                Bar(value: fill).padding(.top, Space.hair)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// With nothing to count yet, what the destination is for (its sidebar blurb) follows "No
    /// contacts yet", so the tile says why to open it.
    private var extraLines: [String] {
        count != nil && count?.number == nil ? lines + [page.blurb] : lines
    }

    private var shownLines: [String] {
        [count?.words].compactMap { $0 } + extraLines
    }
}

private extension View {
    /// Home's white tile: Surface, 20 pt continuous corners, 16 pt inside, as tall as its row.
    func exploreTileFace() -> some View {
        padding(Space.base)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .homeGroupCard(.plain)
            .contentShape(.rect(cornerRadius: Corner.card, style: .continuous))
    }

    /// Home's tile press: the system's plain dimming and the pointer's highlight, one element.
    func exploreTilePress() -> some View {
        buttonStyle(.plain)
            #if os(iOS)
            .hoverEffect(.highlight)
            #endif
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
    }
}

#Preview {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    NavigationStack {
        ExploreView()
            .navigationDestination(for: Page.self) { Text($0.label) }
    }
    .environment(\.content, catalog)
    .environment(ProgressStore(fileURL: nil))
    .environment(RoleStore(defaults: nil))
    .environment(GoalsStore(defaults: nil))
    .environment(ApplicationsStore(defaults: nil))
    .environment(LearnerStore(defaults: nil))
    .environment(AppearanceStore(defaults: nil))
}
