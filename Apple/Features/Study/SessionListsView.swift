import SwiftUI

// Sessions' lists (src/components/coach/SessionLists.tsx): the short one above the AI Coach start
// screen's composer (JumpBackIn), and the full overview at the top of the study library
// (SessionsOverview). Both read the student's study sessions and mock interviews (SessionItems),
// the For you picks (ForYou, from WeakLessons) and, for Mock interview, the suggested interviews
// (MockSuggestions).
//   JumpBackIn (C-24 to C-27, C-55): up to three sessions to pick up, study and mock, each "progress
//   (study) or next step (mock) · relative day", then two suggestions for the picked type, green:
//   Study's "For you · N concepts" (open the session), Mock's "20 min · Standard" (open its setup).
//   Titled Jump back in, else For you (Study) or A good place to start (Mock); See all opens the
//   study library, or All interviews for Mock with nothing in progress. While Study has a search,
//   up to four Matching sessions ("N concepts") or the no-match line. CoachStartView passes the
//   query, already settled while dictating.
//   SessionsOverview (S-03 to S-07): Pick up where you left off (badge, title, next step, progress
//   and meter, when; three, then Show all N / Show fewer; empty line), For you, from your drills
//   and mocks (up to four cards; empty line), Finished (check, title, meta, Open / Review N shaky /
//   See feedback; empty line).
//
// iPhone presentation, against the web at 375 px: both lists are already one column there and
// keep it, in the web's order, with nothing hidden or moved behind a tap. JumpBackIn is the same
// short list of action rows as the web's. In the overview, the web's phone rules (≤600 px) apply:
// each Pick up row stacks into three lines (the badge with the day at its end, then the title and
// next step, then the progress and its meter) and drops the trailing arrow; the For you cards are
// one column; a Finished row's action pill wraps to its own line only when the check, the meta
// and the pill no longer fit on one (the title wraps in what is left, as the web's flex-1 does).
// The rows open on a tap as on the web. iPad and Mac follow Laptop L: the Pick up rows are the
// web's five-column grid (badge, title and next step, meter, when, arrow) and the cards two
// columns. At accessibility sizes every row stacks and its title wraps instead of truncating, so
// nothing is cut off.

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

    /// One of the short list's action rows.
    struct Row: Hashable, Sendable, Identifiable {
        let kind: SessionItems.Kind
        let key: String
        let title: String
        let meta: String
        /// Bankers' Green meta: a suggestion, not something in progress.
        let suggestion: Bool
        let target: Target

        var id: String { "\(suggestion ? "pick" : "item")-\(kind.rawValue)-\(key)" }
    }

    /// The start screen's short list: its title, where See all goes (none while searching), the
    /// rows, and the no-match line.
    struct Shortlist: Hashable, Sendable {
        let title: String
        let seeAll: Route?
        let rows: [Row]
        let empty: String?
    }

    /// The study library's overview, each list in the order shown.
    struct Overview: Hashable, Sendable {
        let inProgress: [SessionItems.SessionItem]
        let forYou: [Lesson]
        let finished: [SessionItems.FinishedItem]
    }

    /// The overview shows this many sessions in progress before Show all.
    static let SHOWN = 3

    static let NO_MATCH = "No study session matches. Send it and the Coach will answer."
    static let PICK_UP = "Pick up where you left off"
    static let PICK_UP_EMPTY = "Sessions you start show up here."
    static let FOR_YOU = "For you, from your drills and mocks"
    static let FOR_YOU_EMPTY = "Nothing to suggest right now."
    static let FINISHED = "Finished"
    static let FINISHED_EMPTY = "Sessions you finish show up here."

    /// The web's `/sessions`: the study library on its first topic, unfiltered.
    static let library = Route.studyLibrary(topic: nil, status: nil, q: "")

    /// "10 concepts": how many concepts a session teaches.
    static func concepts(_ lessonId: String, in catalog: Catalog) -> String {
        "\(Syllabus.syllabusFor(lessonId, in: catalog).count) concepts"
    }

    /// A Pick up row's badge.
    static func badge(_ kind: SessionItems.Kind) -> String {
        kind == .study ? "Study" : "Mock"
    }

    /// Beside Pick up where you left off: "4 in progress", nothing when none is.
    static func aside(_ count: Int) -> String? {
        count > 0 ? "\(count) in progress" : nil
    }

    /// The Pick up list's toggle.
    static func toggle(all: Bool, count: Int) -> String {
        all ? "Show fewer" : "Show all \(count)"
    }

    /// `JumpBackIn`'s list for the picked session type and the composer's text (trimmed).
    static func jumpBackIn(
        _ type: CoachMode.SessionType,
        _ query: String,
        _ progress: Progress.State,
        _ role: String,
        now: Double = Progress.now(),
        in catalog: Catalog
    ) -> Shortlist {
        if type == .study && !query.isEmpty {
            let rows = Sessions.matchingLessons(query, in: catalog).prefix(4).map { lesson in
                Row(kind: .study, key: lesson.id, title: lesson.title, meta: concepts(lesson.id, in: catalog),
                    suggestion: false, target: .lesson(lesson.id))
            }
            return Shortlist(title: "Matching sessions", seeAll: nil, rows: rows, empty: rows.isEmpty ? NO_MATCH : nil)
        }
        let inProgress = SessionItems.sessionItems(progress, role, now: now, in: catalog).inProgress
        let suggestions: [Row]
        switch type {
        case .study:
            let weak = WeakLessons.useWeakLessons(progress, in: catalog)
            suggestions = ForYou.forYouSessions(role, progress, weak, 4, in: catalog)
                .filter { pick in !inProgress.contains { $0.id == pick.lesson.id } }
                .prefix(2)
                .map { pick in
                    Row(kind: .study, key: pick.lesson.id, title: pick.lesson.title,
                        meta: "For you · \(concepts(pick.lesson.id, in: catalog))",
                        suggestion: true, target: .lesson(pick.lesson.id))
                }
        case .mock:
            let lists = Mock.Lists(drills: progress.drills, starred: progress.starred)
            suggestions = MockSuggestions.suggestionsFor(
                role, { Mock.sourceQuestions($0, role, lists, in: catalog).count }, progress.drills, in: catalog
            )
            .prefix(2)
            .map { s in
                Row(kind: .mock, key: s.id, title: s.title,
                    meta: "\(s.time) · \(Mock.DIFFICULTIES[s.setup.difficulty]?.label ?? "")",
                    suggestion: true, target: .mockSetup(s.id))
            }
        }
        let items = inProgress.prefix(3).map { item in
            Row(kind: item.kind, key: item.id, title: item.title,
                meta: "\(item.kind == .study ? item.progress : item.next) · \(Utils.relativeDay(item.at, now))",
                suggestion: false, target: .route(item.to))
        }
        return Shortlist(
            title: !inProgress.isEmpty ? "Jump back in" : type == .study ? "For you" : "A good place to start",
            seeAll: type == .study || !inProgress.isEmpty ? library : .mockHome,
            rows: items + suggestions,
            empty: nil
        )
    }

    /// `SessionsOverview`'s lists.
    static func overview(
        _ progress: Progress.State, _ role: String, now: Double = Progress.now(), in catalog: Catalog
    ) -> Overview {
        let items = SessionItems.sessionItems(progress, role, now: now, in: catalog)
        let weak = WeakLessons.useWeakLessons(progress, in: catalog)
        return Overview(
            inProgress: items.inProgress,
            forYou: ForYou.forYouSessions(role, progress, weak, 4, in: catalog).map(\.lesson),
            finished: items.finished
        )
    }

    /// The row's icon: Lucide BookOpen for a study session, UsersRound for a mock.
    static func systemImage(_ kind: SessionItems.Kind) -> String {
        kind == .study ? "book" : "person.2"
    }
}

// MARK: - Jump back in (C-24 to C-27, C-55)

/// Above the start screen's composer: up to three sessions to pick up (study and mock), then two
/// suggestions for the picked type; while searching Study, the sessions that match.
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
        let list = SessionLists.jumpBackIn(type, query, progress.state, roles.role, in: catalog)
        ActionList(title: list.title) {
            ForEach(list.rows) { row in
                ActionRow(
                    systemImage: SessionLists.systemImage(row.kind),
                    title: row.title,
                    meta: row.meta,
                    suggestion: row.suggestion
                ) { open(row.target) }
            }
            if let empty = list.empty {
                // `.coach-action-empty`: 12/14 padding, 13.5 pt Card Body.
                Text(empty)
                    .font(sessionFont(13.5, .regular, .subheadline))
                    .foregroundStyle(.cardBody)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 12)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } action: {
            if let seeAll = list.seeAll {
                Button("See all") { router.open(seeAll) }
                    .buttonStyle(SessionLinkStyle())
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

// MARK: - Sessions overview (S-03 to S-07)

/// The study library's overview: everything in progress, For you, and what's finished.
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
        VStack(alignment: .leading, spacing: 0) {
            SessionOverviewSection(title: SessionLists.PICK_UP, aside: SessionLists.aside(lists.inProgress.count)) {
                pickUp(lists.inProgress, now: now)
            }
            .padding(.top, 40)
            SessionOverviewSection(title: SessionLists.FOR_YOU) {
                forYou(lists.forYou)
            }
            .padding(.top, 28)
            SessionOverviewSection(title: SessionLists.FINISHED) {
                finished(lists.finished)
            }
            .padding(.top, 28)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Pick up where you left off (S-03, S-04)

    @ViewBuilder private func pickUp(_ items: [SessionItems.SessionItem], now: Double) -> some View {
        if items.isEmpty {
            SessionEmptyLine(text: SessionLists.PICK_UP_EMPTY)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                SessionBorderedList {
                    ForEach(Array(items.prefix(all ? items.count : SessionLists.SHOWN).enumerated()), id: \.element.id) { index, item in
                        if index > 0 { Divider().overlay(Color.cardBorder) }
                        SessionPickUpRow(item: item, when: Utils.relativeDay(item.at, now), wide: wide) {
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
                    }
                    .buttonStyle(SessionLinkStyle())
                }
            }
        }
    }

    // MARK: For you (S-05)

    @ViewBuilder private func forYou(_ lessons: [Lesson]) -> some View {
        if lessons.isEmpty {
            SessionEmptyLine(text: SessionLists.FOR_YOU_EMPTY)
        } else {
            let columns = wide ? 2 : 1
            let rows = stride(from: 0, to: lessons.count, by: columns).map { Array(lessons[$0..<min($0 + columns, lessons.count)]) }
            // `.study-cards`: a 12 pt grid; a row's cards share its height.
            SwiftUI.Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                ForEach(rows, id: \.first!.id) { row in
                    GridRow {
                        ForEach(row) { lesson in
                            SessionForYouCard(
                                lesson: lesson,
                                concepts: SessionLists.concepts(lesson.id, in: catalog)
                            ) { onOpenLesson(lesson.id) }
                        }
                        if row.count < columns {
                            Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                        }
                    }
                }
            }
        }
    }

    // MARK: Finished (S-06, S-07)

    @ViewBuilder private func finished(_ items: [SessionItems.FinishedItem]) -> some View {
        if items.isEmpty {
            SessionEmptyLine(text: SessionLists.FINISHED_EMPTY)
        } else {
            SessionBorderedList {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Divider().overlay(Color.cardBorder) }
                    SessionFinishedRow(item: item) { router.open(item.to) }
                }
            }
        }
    }
}

/// `Section` in SessionLists.tsx (`.coach-start-section`): a 13 pt heading with an optional note
/// at its end, 10 pt over its content, fading in when it appears (`enter-fade`).
private struct SessionOverviewSection<Content: View>: View {
    let title: String
    var aside: String? = nil
    @ViewBuilder let content: () -> Content

    @State private var entered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title)
                    .font(sessionFont(13, .semibold, .footnote))
                    .foregroundStyle(.cardBody)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if let aside {
                    Text(aside)
                        .font(sessionFont(12.5, .regular, .footnote))
                        .monospacedDigit()
                        .foregroundStyle(.cardBody)
                }
            }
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

/// A section's empty line: 13.5 pt Card Body.
private struct SessionEmptyLine: View {
    let text: String

    var body: some View {
        Text(text)
            .font(sessionFont(13.5, .regular, .subheadline))
            .foregroundStyle(.cardBody)
            .fixedSize(horizontal: false, vertical: true)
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

/// `.study-row`: the badge, the title over its next step, the progress over its meter, when, and an
/// arrow. Laptop L: one line of five columns. Phone width (≤600 px) and accessibility sizes: the
/// badge with the day at its end, the title, then the meter, and no arrow.
private struct SessionPickUpRow: View {
    let item: SessionItems.SessionItem
    let when: String
    let wide: Bool
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            SwiftUI.Group {
                if wide {
                    HStack(spacing: 16) {
                        badge.frame(width: 64, alignment: .leading)
                        titles.frame(maxWidth: .infinity, alignment: .leading)
                        meter.frame(width: 140)
                        whenText.frame(width: 88, alignment: .trailing)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.iconMuted)
                            .frame(width: 16)
                            .accessibilityHidden(true)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 16) {
                            badge
                            Spacer(minLength: 0)
                            whenText
                        }
                        titles
                        meter
                    }
                }
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(SessionRowStyle())
    }

    /// `.study-badge`: a Row-filled pill, 12 pt medium Bankers' Green.
    private var badge: some View {
        Text(SessionLists.badge(item.kind))
            .font(sessionFont(12, .medium, .caption))
            .foregroundStyle(.brand)
            .padding(.vertical, 3)
            .padding(.horizontal, 9)
            .background(Color.row, in: Capsule())
            .fixedSize()
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.title)
                .font(sessionFont(14, .semibold, .subheadline))
                .foregroundStyle(.inkStrong)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            Text(item.next)
                .font(sessionFont(12.5, .regular, .footnote))
                .foregroundStyle(.cardBody)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
        }
        .multilineTextAlignment(.leading)
    }

    /// `.study-row-meter`: the progress over a 6 pt Tab-colored track filled in Meter.
    private var meter: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(item.progress)
                .font(sessionFont(12, .regular, .caption))
                .monospacedDigit()
                .foregroundStyle(.cardBody)
            Capsule()
                .fill(Color.tab)
                .frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { geometry in
                        Capsule()
                            .fill(Color.meter)
                            .frame(width: geometry.size.width * min(max(item.share, 0), 1))
                    }
                }
                .clipShape(Capsule())
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var whenText: some View {
        Text(when)
            .font(sessionFont(12.5, .regular, .footnote))
            .foregroundStyle(.cardBody)
            .multilineTextAlignment(.trailing)
    }
}

/// `.study-card`: the title with its concept count at the end, then two lines of the intro, the
/// whole card one button.
private struct SessionForYouCard: View {
    let lesson: Lesson
    let concepts: String
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 2) { title; count }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        title.frame(maxWidth: .infinity, alignment: .leading)
                        count
                    }
                }
                Text(lesson.intro)
                    .font(sessionFont(13, .regular, .footnote))
                    .lineSpacing(13 * 0.24)
                    .foregroundStyle(.cardBody)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .buttonStyle(SessionCardStyle())
    }

    private var title: some View {
        Text(lesson.title)
            .font(sessionFont(14, .semibold, .subheadline))
            .foregroundStyle(.inkStrong)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var count: some View {
        Text(concepts)
            .font(sessionFont(12, .regular, .caption))
            .monospacedDigit()
            .foregroundStyle(.cardBody)
            .fixedSize()
    }
}

/// `.study-done`: a filled check, the title, its meta, and the action pill (Open, Review N shaky
/// concepts, See feedback). At phone width the pill wraps under the title when the line is full.
private struct SessionFinishedRow: View {
    let item: SessionItems.FinishedItem
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        SwiftUI.Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) { check; title }
                    meta
                    button
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { check; title; meta; button }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) { check; title; meta }
                        button
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) { check; title }
                        meta
                        button
                    }
                }
            }
        }
        .padding(.vertical, 10)
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private var check: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 18))
            .foregroundStyle(.status)
            .accessibilityLabel("Finished")
    }

    /// `min-w-0 flex-1`: no width of its own when the line is measured (flex-basis 0), so the pill
    /// wraps only when the check, meta and pill don't fit, and the title wraps in what is left.
    private var title: some View {
        Text(item.title)
            .font(sessionFont(14, .regular, .subheadline))
            .foregroundStyle(.inkStrong)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    private var meta: some View {
        Text(item.meta)
            .font(sessionFont(12.5, .regular, .footnote))
            .foregroundStyle(.cardBody)
            .fixedSize(horizontal: typeSize.isAccessibilitySize ? false : true, vertical: true)
    }

    /// `.study-done-action`: a hairline pill, 12.5 pt medium; 36 pt tall on the Mac, 44 pt on touch.
    private var button: some View {
        Button(action: action) {
            Text(item.action)
                .font(sessionFont(12.5, .medium, .footnote))
                .foregroundStyle(.inkStrong)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
        }
        .buttonStyle(SessionDoneStyle())
        .accessibilityLabel("\(item.action): \(item.title)")
    }
}

// MARK: - Styles

/// The web's Inter at an exact size, scaled with Dynamic Type.
private func sessionFont(_ size: CGFloat, _ weight: TextStyle.Weight, _ style: Font.TextStyle) -> Font {
    .custom(weight.postScriptName, size: size, relativeTo: style)
}

/// `.coach-start-link`: 13 pt medium Bankers' Green, underlined on hover, with a 44 pt hit area
/// that doesn't push the line apart (`min-height: 44px; margin-block: -12px`).
private struct SessionLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SessionLinkBody(configuration: configuration)
    }
}

private struct SessionLinkBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(sessionFont(13, .medium, .footnote))
            .foregroundStyle(.brand)
            .underline(hovering || configuration.isPressed)
            .frame(minHeight: 44)
            // The 44 pt hit area is set before the negative padding, so it keeps its full height.
            .contentShape(Rectangle())
            .padding(.vertical, -12)
            .overlay {
                if isFocused {
                    RoundedRectangle(cornerRadius: 6).inset(by: -3).strokeBorder(Color.focus, lineWidth: 2)
                }
            }
            .focusEffectDisabled()
            .onHover { hovering = $0 }
    }
}

/// A Pick up row: Row fill on hover and press, the focus ring inside the list.
private struct SessionRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SessionRowBody(configuration: configuration)
    }
}

private struct SessionRowBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    var body: some View {
        configuration.label
            .background(hovering || configuration.isPressed ? Color.row : Color.clear)
            .overlay {
                if isFocused { Rectangle().inset(by: 2).strokeBorder(Color.focus, lineWidth: 2) }
            }
            .focusEffectDisabled()
            .onHover { hovering = $0 }
            .motion(Motion.feedback, value: hovering || configuration.isPressed)
    }
}

/// A For you card: Card fill and Card Border, Row fill and Card Border Hover on hover and press.
private struct SessionCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SessionCardBody(configuration: configuration)
    }
}

private struct SessionCardBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let lit = hovering || configuration.isPressed
        configuration.label
            .background(lit ? Color.row : Color.card, in: shape)
            .overlay { shape.strokeBorder(lit ? Color.cardBorderHover : Color.cardBorder, lineWidth: 1) }
            .contentShape(shape)
            .overlay {
                if isFocused { shape.inset(by: -5).strokeBorder(Color.focus, lineWidth: 2) }
            }
            .focusEffectDisabled()
            .onHover { hovering = $0 }
            .motion(Motion.feedback, value: lit)
    }
}

/// A Finished row's action pill.
private struct SessionDoneStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SessionDoneBody(configuration: configuration)
    }
}

private struct SessionDoneBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    private var height: CGFloat {
        #if os(macOS)
        36
        #else
        44
        #endif
    }

    var body: some View {
        configuration.label
            .padding(.horizontal, 14)
            .frame(minHeight: height)
            .background(hovering || configuration.isPressed ? Color.row : Color.clear, in: Capsule())
            .overlay { Capsule().strokeBorder(Color.cardBorderHover, lineWidth: 1) }
            .contentShape(Capsule())
            .overlay {
                if isFocused { Capsule().inset(by: -3).strokeBorder(Color.focus, lineWidth: 2) }
            }
            .focusEffectDisabled()
            .onHover { hovering = $0 }
            .motion(Motion.feedback, value: hovering || configuration.isPressed)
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
