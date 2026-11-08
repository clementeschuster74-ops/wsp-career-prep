import SwiftUI

// Sessions' lists (src/components/coach/SessionLists.tsx): the short one above the AI Coach start
// screen's composer (JumpBackIn), and the full overview at the top of the study library
// (SessionsOverview). Both read the student's study sessions and mock interviews (SessionItems),
// the For you picks (ForYou, from WeakLessons) and, for Mock interview, the suggested interviews
// (MockSuggestions).
//   JumpBackIn (C-07): three rows, as Chat's starters, each a different kind of step where there
//   are enough (the newest session to pick up, a session that teaches a weak spot, one new from
//   your list; for Mock, its suggestions with their length), each with its own icon. Where each
//   stands is said to VoiceOver only. See all sits at the first row's end, in Brand. While Study has
//   a search, the three sessions that match best; with none, nothing is drawn.
//   SessionsOverview (C-08): In progress (kind icon, title, next step, meter, when; three, then
//   Show all N / Show fewer), For you (the lesson's duotone icon and title), Finished (kind icon,
//   title, shaky count, score and day, arrow; the whole row opens it). An empty section is not
//   drawn.
//
// iPhone follows the web's phone rules (≤600 px): an In progress row puts the kind icon and the day
// on one line, the title and next step under them, then the meter; a Finished row puts the score
// and day under the title. iPad and Mac follow Laptop L: one line per row and two columns of cards.
// At accessibility sizes the phone layout is used everywhere, and every title wraps.

// MARK: - Logic (pinned by SessionListsTests against the web's render)

/// What the lists show, worked out from the student's progress, role and the bundled curriculum.
enum SessionLists {
    /// Where a row goes: a study session as the tutor starts it (the shell's `onOpenLesson`), a
    /// pushed screen (the web's `goTo`), or a suggested interview's setup (`openMockSetup`).
    enum Target: Hashable, Sendable {
        case lesson(String)
        case route(Route)
        case mockSetup(String)
    }

    /// A row's icon: a study session (BookOpen), a mock (UsersRound), a session that teaches a weak
    /// spot (Target), a new one (Compass).
    enum Icon: String, Hashable, Sendable {
        case study, mock, target, compass

        init(_ kind: SessionItems.Kind) { self = kind == .study ? .study : .mock }

        /// The `Image(icon:)` name.
        var symbol: String {
            switch self {
            case .study: "lucide.book-open"
            case .mock: "lucide.users-round"
            case .target: "lucide.target"
            case .compass: "lucide.compass"
            }
        }
    }

    /// One of the short list's action rows. `time` is a mock suggestion's length (with a clock);
    /// `hidden` is said to VoiceOver only (where it stands, and when).
    struct Row: Hashable, Sendable, Identifiable {
        let icon: Icon
        let key: String
        let title: String
        var time: String? = nil
        var hidden: String? = nil
        let target: Target

        var id: String { "\(icon.rawValue)-\(key)" }
    }

    /// The start screen's short list: its name (VoiceOver only), where See all goes (none while
    /// searching), and the rows.
    struct Shortlist: Hashable, Sendable {
        let title: String
        let seeAll: Route?
        let rows: [Row]
    }

    /// The study library's overview, each list in the order shown.
    struct Overview: Hashable, Sendable {
        let inProgress: [SessionItems.SessionItem]
        let forYou: [Lesson]
        let finished: [SessionItems.FinishedItem]
    }

    /// The short list's rows, and the sessions in progress the overview shows before Show all.
    static let SHOWN = 3

    static let IN_PROGRESS = "In progress"
    static let FOR_YOU = "For you"
    static let FINISHED = "Finished"

    /// The web's `/sessions`: the study library on its first topic, unfiltered.
    static let library = Route.studyLibrary(topic: nil, status: nil, q: "")

    /// The In progress list's toggle.
    static func toggle(all: Bool, count: Int) -> String {
        all ? "Show fewer" : "Show all \(count)"
    }

    /// The kind in words, for VoiceOver: "study session" or "mock interview".
    static func spokenKind(_ kind: SessionItems.Kind) -> String {
        kind == .study ? "study session" : "mock interview"
    }

    /// A Finished row's label: its verb, title, kind, score and day.
    static func spoken(_ item: SessionItems.FinishedItem) -> String {
        "\(item.action): \(item.title), \(spokenKind(item.kind)), \(item.meta)"
    }

    /// `JumpBackIn`'s list for the picked session type and the composer's text (trimmed); nil when
    /// there is nothing to show.
    static func jumpBackIn(
        _ type: CoachMode.SessionType,
        _ query: String,
        _ progress: Progress.State,
        _ role: String,
        now: Double = Progress.now(),
        in catalog: Catalog
    ) -> Shortlist? {
        if type == .study && !query.isEmpty {
            let rows = Sessions.matchingLessons(query, in: catalog).prefix(SHOWN).map { lesson in
                Row(icon: .study, key: lesson.id, title: lesson.title, target: .lesson(lesson.id))
            }
            return rows.isEmpty ? nil : Shortlist(title: "Matching sessions", seeAll: nil, rows: Array(rows))
        }
        let inProgress = SessionItems.sessionItems(progress, role, now: now, in: catalog).inProgress
        let started = inProgress.map { item in
            Row(icon: Icon(item.kind), key: item.id, title: item.title,
                hidden: "\(item.kind == .study ? item.progress : item.next), \(Utils.relativeDay(item.at, now))",
                target: .route(item.to))
        }
        let suggested: [Row]
        switch type {
        case .study:
            let weak = WeakLessons.useWeakLessons(progress, in: catalog)
            suggested = ForYou.forYouSessions(role, progress, weak, 6, in: catalog)
                .filter { pick in !inProgress.contains { $0.id == pick.lesson.id } }
                .map { pick in
                    let teachesWeak = weak.contains { $0.lesson == pick.lesson.id && !$0.concepts.isEmpty }
                    return Row(icon: teachesWeak ? .target : .compass, key: pick.lesson.id,
                               title: pick.lesson.title, target: .lesson(pick.lesson.id))
                }
        case .mock:
            let lists = Mock.Lists(drills: progress.drills, starred: progress.starred)
            suggested = MockSuggestions.suggestionsFor(
                role, { Mock.sourceQuestions($0, role, lists, in: catalog).count }, progress.drills, in: catalog
            )
            .map { Row(icon: .mock, key: $0.id, title: $0.title, time: $0.time, target: .mockSetup($0.id)) }
        }
        let all = started + suggested
        // The first of each icon, in order, then the rest of the list fills any row left.
        var rows = Array(all.enumerated().filter { i, r in all.firstIndex { $0.icon == r.icon } == i }
            .map(\.element).prefix(SHOWN))
        for r in all where rows.count < SHOWN && !rows.contains(r) { rows.append(r) }
        if rows.isEmpty { return nil }
        return Shortlist(
            title: !inProgress.isEmpty ? "Jump back in" : type == .study ? "For you" : "A good place to start",
            seeAll: type == .study || !inProgress.isEmpty ? library : .mockHome,
            rows: rows
        )
    }

    /// `SessionsOverview`'s lists; For you leaves out what's already in progress.
    static func overview(
        _ progress: Progress.State, _ role: String, now: Double = Progress.now(), in catalog: Catalog
    ) -> Overview {
        let items = SessionItems.sessionItems(progress, role, now: now, in: catalog)
        let weak = WeakLessons.useWeakLessons(progress, in: catalog)
        let forYou = ForYou.forYouSessions(role, progress, weak, 6, in: catalog)
            .filter { pick in !items.inProgress.contains { $0.id == pick.lesson.id } }
            .prefix(4)
            .map(\.lesson)
        return Overview(inProgress: items.inProgress, forYou: Array(forYou), finished: items.finished)
    }
}

// MARK: - Jump back in (C-07)

/// Above the start screen's composer: three rows, each a different kind of step; while searching
/// Study, the sessions that match.
struct JumpBackIn: View {
    let type: CoachMode.SessionType
    let query: String
    let onOpenLesson: (String) -> Void

    init(type: CoachMode.SessionType, query: String, onOpenLesson: @escaping (String) -> Void) {
        self.type = type
        self.query = query
        self.onOpenLesson = onOpenLesson
    }

    var body: some View {
        // Only Study reads the text, so typing in Mock interview doesn't rebuild its lists.
        JumpBackInList(type: type, query: type == .study ? query : "", onOpenLesson: onOpenLesson)
            .equatable()
    }
}

private struct JumpBackInList: View, Equatable {
    let type: CoachMode.SessionType
    let query: String
    let onOpenLesson: (String) -> Void

    @Environment(\.content) private var catalog
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roles
    @Environment(Router.self) private var router

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.type == b.type && a.query == b.query
    }

    var body: some View {
        if let list = SessionLists.jumpBackIn(type, query, progress.state, roles.role, in: catalog) {
            ActionList(title: list.title) {
                ForEach(list.rows) { row in
                    HStack(spacing: 8) {
                        ActionRow(icon: row.icon.symbol, title: row.title, time: row.time, hidden: row.hidden) {
                            open(row.target)
                        }
                        // See all at the first row's end (owner, 2026-11-08: "at the top"), so the list keeps Chat's three lines.
                        if row == list.rows.first, let seeAll = list.seeAll {
                            SeeAllButton { router.open(seeAll) }
                        }
                    }
                }
            }
        }
    }

    private func open(_ target: SessionLists.Target) {
        switch target {
        case .lesson(let id): onOpenLesson(id)
        case .route(let route): router.open(route)
        case .mockSetup(let id): CoachMode.openMockSetup(id, router: router)
        }
    }
}

/// `.coach-see-all`: "See all" and an arrow in 15 pt medium Brand, at least 44 pt tall.
private struct SeeAllButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text("See all")
                Image(icon: "lucide.arrow-right")
                    .font(.system(size: 15, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .font(.inter(.medium, size: 15, relativeTo: .subheadline))
            .foregroundStyle(.brand)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .contentShape(.rect(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.borderless)
        .fixedSize()
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
    }
}

// MARK: - Sessions overview (C-08)

/// The study library's overview: everything in progress, For you, and what's finished. A section
/// with nothing in it isn't drawn.
struct SessionsOverview: View {
    let onOpenLesson: (String) -> Void

    init(onOpenLesson: @escaping (String) -> Void) {
        self.onOpenLesson = onOpenLesson
    }

    @State private var all = false

    @Environment(\.content) private var catalog
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roles
    @Environment(Router.self) private var router
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The web's desktop layout: Laptop L width, short of the accessibility sizes.
    private var wide: Bool { regular && !typeSize.isAccessibilitySize }

    var body: some View {
        let now = Progress.now()
        let lists = SessionLists.overview(progress.state, roles.role, now: now, in: catalog)
        VStack(alignment: .leading, spacing: 28) {
            if !lists.inProgress.isEmpty {
                SessionOverviewSection(title: SessionLists.IN_PROGRESS) { inProgress(lists.inProgress, now: now) }
            }
            if !lists.forYou.isEmpty {
                SessionOverviewSection(title: SessionLists.FOR_YOU) { forYou(lists.forYou) }
            }
            if !lists.finished.isEmpty {
                SessionOverviewSection(title: SessionLists.FINISHED) { finished(lists.finished) }
            }
        }
        .padding(.top, 40)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: In progress

    private func inProgress(_ items: [SessionItems.SessionItem], now: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SessionBorderedList {
                ForEach(Array(items.prefix(all ? items.count : SessionLists.SHOWN).enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Rectangle().fill(.cardBorder).frame(height: 1).accessibilityHidden(true) }
                    SessionInProgressRow(item: item, when: Utils.relativeDay(item.at, now), wide: wide) {
                        router.open(item.to)
                    }
                    // The rows Show all adds fade in where they sit; nothing above them moves.
                    .transition(.opacity)
                }
            }
            if items.count > SessionLists.SHOWN {
                Button {
                    withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { all.toggle() }
                } label: {
                    // "Show all 5" and "Show fewer" swap in place.
                    Text(SessionLists.toggle(all: all, count: items.count))
                        .animation(nil, value: all)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .sessionLink()
            }
        }
    }

    // MARK: For you

    private func forYou(_ lessons: [Lesson]) -> some View {
        let columns = wide ? 2 : 1
        let rows = stride(from: 0, to: lessons.count, by: columns).map { Array(lessons[$0..<min($0 + columns, lessons.count)]) }
        // `.study-cards`: a 12 pt grid; a row's cards share its height.
        return SwiftUI.Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            ForEach(rows, id: \.first!.id) { row in
                GridRow {
                    ForEach(row) { lesson in
                        SessionForYouCard(lesson: lesson) { onOpenLesson(lesson.id) }
                    }
                    if row.count < columns {
                        Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    }
                }
            }
        }
    }

    // MARK: Finished

    private func finished(_ items: [SessionItems.FinishedItem]) -> some View {
        SessionBorderedList {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Rectangle().fill(.cardBorder).frame(height: 1).accessibilityHidden(true) }
                SessionFinishedRow(item: item, wide: wide) { router.open(item.to) }
            }
        }
    }
}

/// `Section` in SessionLists.tsx (`.coach-start-section`): a 15 pt semibold heading, 10 pt over its
/// content, fading in when it appears (`enter-fade`).
private struct SessionOverviewSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    @State private var entered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.inter(.semibold, size: 15, relativeTo: .subheadline))
                .foregroundStyle(.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(entered ? 1 : 0)
        .motion(Motion.reveal, value: entered)
        .onAppear { entered = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

/// `.study-list`: rows in one Card-filled list with a hairline border, 12 pt corners.
private struct SessionBorderedList<Rows: View>: View {
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(spacing: 0) { rows() }
            .background(Color.card, in: shape)
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.cardBorder, lineWidth: 1) }
    }
}

/// `.study-kind`: a session's kind as its 20 pt muted icon.
private struct SessionKindIcon: View {
    let kind: SessionItems.Kind

    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 20

    var body: some View {
        Image(icon: SessionLists.Icon(kind).symbol)
            .font(.system(size: size * 0.9, weight: .semibold))
            .foregroundStyle(.iconMuted)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// `.study-row`: the kind icon, the title over its next step, the meter, when, and an arrow.
/// Laptop L: one line of five columns. Phone width and accessibility sizes: the icon and the day on
/// one line, then the title and next step, then the meter, with no arrow. The progress in words is
/// said to VoiceOver only.
private struct SessionInProgressRow: View {
    let item: SessionItems.SessionItem
    let when: String
    let wide: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SwiftUI.Group {
                if wide {
                    HStack(spacing: 16) {
                        SessionKindIcon(kind: item.kind)
                        titles.frame(maxWidth: .infinity, alignment: .leading)
                        track.frame(width: 140)
                        whenText.frame(width: 88, alignment: .trailing)
                        Image(icon: "lucide.arrow-right")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.iconMuted)
                            .frame(width: 16)
                            .accessibilityHidden(true)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .center, spacing: 16) {
                            SessionKindIcon(kind: item.kind)
                            Spacer(minLength: 0)
                            whenText
                        }
                        titles
                        track
                    }
                }
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        // The system's press and focus effect, and (iPad) its pointer highlight for the web's hover.
        .buttonStyle(.borderless)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.kind == .study ? "Study session" : "Mock interview"): \(item.title), \(item.next)")
        .accessibilityValue("\(item.progress), \(when)")
        .accessibilityAddTraits(.isButton)
    }

    /// The title (14 pt semibold) over its next step (13 pt), both wrapping, never truncated.
    private var titles: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.title)
                .font(.inter(.semibold, size: 14, relativeTo: .subheadline))
                .foregroundStyle(.inkStrong)
            Text(item.next)
                .font(.inter(.regular, size: 13, relativeTo: .footnote))
                .foregroundStyle(.cardBody)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// A 6 pt Tab-colored track filled in Meter.
    private var track: some View {
        ProgressView(value: item.share)
            .progressViewStyle(MeterStyle(track: .tab))
    }

    private var whenText: some View {
        Text(when)
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
            .foregroundStyle(.cardBody)
            .multilineTextAlignment(.trailing)
    }
}

/// `.study-card`: the lesson's duotone icon and its title; nothing to read past the name. The whole
/// card is one button.
private struct SessionForYouCard: View {
    let lesson: Lesson
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                LessonIcon(icon: lesson.icon, fill: .tab, box: 36)
                Text(lesson.title)
                    .font(.inter(.semibold, size: 14, relativeTo: .subheadline))
                    .foregroundStyle(.inkStrong)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            // `.study-card`: Card fill, Card Border, 12 pt corners.
            .background(Color.card, in: .rect(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.cardBorder, lineWidth: 1) }
            .contentShape(.rect(cornerRadius: 12, style: .continuous))
        }
        // The system's press and focus effect, and (iPad) its pointer highlight for the web's hover.
        .buttonStyle(.borderless)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
    }
}

/// `.study-done`: the kind icon, the title, a shaky count and the score and day, and an arrow; the
/// whole row is the button, named with its verb ("See feedback", "Open", "Review 2 shaky
/// concepts"). Phone width and accessibility sizes put the shaky count, score and day under the
/// title.
private struct SessionFinishedRow: View {
    let item: SessionItems.FinishedItem
    let wide: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: wide ? .center : .top, spacing: 16) {
                SessionKindIcon(kind: item.kind)
                if wide {
                    title.frame(maxWidth: .infinity, alignment: .leading)
                    meta
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        title
                        meta
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Image(icon: "lucide.arrow-right")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.iconMuted)
                    .frame(width: 16)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SessionLists.spoken(item))
        .accessibilityAddTraits(.isButton)
    }

    private var title: some View {
        Text(item.title)
            .font(.inter(.regular, size: 14, relativeTo: .subheadline))
            .foregroundStyle(.inkStrong)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// `.study-done-meta`: the shaky count (the weak triangle in Shaky), then the score and day.
    private var meta: some View {
        HStack(spacing: 10) {
            if item.shaky > 0 {
                HStack(spacing: 4) {
                    MetaSymbol(StudyMark.weak.symbol, size: 14)
                    Text("\(item.shaky)").monospacedDigit()
                }
                .foregroundStyle(.shaky)
            }
            Text(item.meta)
                .foregroundStyle(.cardBody)
        }
        .font(.inter(.regular, size: 13, relativeTo: .footnote))
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Styles

private extension View {
    /// `.coach-start-link`: 13 pt medium Prep Cyan on the system's borderless button. The label
    /// carries the 44 pt hit area; the negative margin keeps it from pushing the line apart
    /// (`min-height: 44px; margin-block: -12px`).
    func sessionLink() -> some View {
        buttonStyle(.borderless)
            .tint(.brand)
            .font(.inter(.medium, size: 13, relativeTo: .footnote))
            .padding(.vertical, -12)
    }
}

#Preview("Sessions overview") {
    let router = Router()
    ScrollView {
        SessionsOverview(onOpenLesson: { router.open(.studySession(lesson: $0)) })
            .padding(.horizontal, 12)
    }
    .background(.page)
    .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
    .environment(router)
    .environment(ProgressStore(fileURL: nil))
    .environment(RoleStore(defaults: nil))
}

#Preview("Jump back in") {
    let router = Router()
    JumpBackIn(type: .study, query: "", onOpenLesson: { router.open(.studySession(lesson: $0)) })
        .padding(12)
        .background(.page)
        .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
        .environment(router)
        .environment(ProgressStore(fileURL: nil))
        .environment(RoleStore(defaults: nil))
}
