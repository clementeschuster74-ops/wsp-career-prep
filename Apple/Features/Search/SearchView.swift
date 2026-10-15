import SwiftUI

// Search across the student's history (src/components/search/SearchDialog.tsx). With nothing typed
// it lists the 8 most recent study sessions, mock interviews and chats under Recent (SR-03). A query
// finds study sessions by title and their saved conversations by what was said, mock interviews by
// their transcripts and Coach chats by title, grouped as Study sessions, Mock interviews and Chats,
// each counted, empty groups left out (SR-04, SR-08). Each row has its kind's icon, the title, the
// topic (study) or role (mock), the date, and the matching snippet under it, every word of the
// query highlighted (SR-14, SR-16). A conversation or transcript match opens at the matching
// message. Nothing yet says "Nothing to search yet"; no match says so with a hint (SR-10, SR-11).
// The result count is announced to VoiceOver (SR-12).
//
// iPhone (the web at 375 px, its `max-sm` / touch rules): the Search tab (`Tab(role: .search)`),
// full screen, in place of the web's palette dialog: no dialog chrome (backdrop, card, Close
// button, `esc` hint, key-hint footer), the system search field in place of the dialog's input
// ("Search your history"), and the rows full width in a plain `List` on the page background. With
// nothing typed the tab first shows what the web's phone menu listed under its Search row (up to
// three Pinned and three History rows, Sidebar.swift's `ChatHistorySections`, with Pin and Unpin
// on the "…" button, a swipe and a context menu), then the dialog's own Recent; a query shows the
// dialog's groups. Moved compared with the web at 375 px: the phone menu's two short lists moved
// here, since iPhone has no menu (the tab bar holds the destinations) and this is where the search
// that finds the rest already is; the Pinned and History lists come first because they are what
// the student chose to keep and was just doing, the search's Recent after them. As on the web's
// phone layout, the row's topic or role is hidden (the date always shows, the title gets the room;
// the topic shows on the session itself, one tap away), the first row is the current one and the
// keyboard's Search key opens it, as Enter does on the web. At accessibility text sizes a row's
// title wraps to three lines and its date moves under it. The field is the tab view's (the shell's
// `searchable` with `.tabViewSearchActivation(.searchTabSelection)` on the `TabView`), so iOS 26
// shows it in the bottom glass bar, focused as the Search tab opens (⌘K too), as the web's palette
// always opens on a focused field; dismissing it returns to the tab it came from.
// Nothing yet, and no match, use the system empty-state layout (`ContentUnavailableView`) with the
// web's copy and the dialog's search icon, here and in the palette.
// Native touches: the bottom search field; the system empty state.
//
// iPad and Mac (the web at Laptop L): the web's palette, `searchPalette()` on the shell's root
// while `Router.searching` (the sidebar's Search row, ⌘K): a 640 pt card 15% from the top over a
// dimmed backdrop, at most 560 pt or 70% of the window tall, the field with its search icon, the
// results, and on the Mac the `esc` hint and the footer's key hints (↑ ↓ navigate, ↵ open, esc
// close, SR-17). On iPad, a touch screen, the web's pointer-coarse rules apply: a 44 pt Close
// button in place of the `esc` hint, no footer. Arrow keys move (wrapping), Home and End jump,
// Return opens, Escape and a click on the backdrop close (SR-09); the pointer over a row makes it
// current, as on the web.

/// The search's results and rules, pure: what the web's SearchDialog computes on each render.
enum SearchResults {
    enum Kind: String, Hashable, Sendable {
        case study, mock, chat

        /// Lucide's BookOpen, MessagesSquare and MessageSquareText, as the sidebar draws them.
        var symbol: String {
            switch self {
            case .study: "book"
            case .mock: "bubble.left.and.bubble.right"
            case .chat: "text.bubble"
            }
        }
    }

    /// What a row opens (the web's `onOpenSession`, `onOpenConversation`, `onOpenMock`,
    /// `onOpenChat`).
    enum Target: Hashable, Sendable {
        case session(lesson: String)
        /// A saved conversation of a study session, at the message that matched.
        case conversation(lesson: String, id: String, at: Int)
        case mock(id: String)
        case chat(id: String)
    }

    struct Row: Hashable, Sendable, Identifiable {
        let key: String
        let kind: Kind
        let title: String
        /// The topic (study) or role (mock); nil when there is none to show.
        let meta: String?
        /// Last activity, in milliseconds since 1970; no date shows when it is nil or 0, as on the web.
        let at: Double?
        /// The text around a match inside a message, when that is what matched.
        let snippet: String?
        let target: Target

        var id: String { kind.rawValue + key }
    }

    struct ResultGroup: Hashable, Sendable, Identifiable {
        let label: String
        let rows: [Row]
        var id: String { label }
    }

    /// One run of a highlighted text: a word of the query, or the text between.
    struct Part: Hashable, Sendable {
        let text: String
        let mark: Bool
    }

    /// The keys that move the current row, by the web's `KeyboardEvent.key` names.
    enum Key: String, Hashable, Sendable {
        case down = "ArrowDown", up = "ArrowUp", home = "Home", end = "End"
    }

    static let GROUPS: [(Kind, String)] = [
        (.study, "Study sessions"),
        (.mock, "Mock interviews"),
        (.chat, "Chats"),
    ]

    /// The query as the dialog reads it: trimmed with JavaScript's white space.
    static func query(_ raw: String) -> String { Utils.trim(raw) }

    /// What the list shows for `rawQuery`: the matches, grouped, or with nothing typed the 8 most
    /// recent study sessions, mock interviews and chats, newest first. Groups with no rows are left
    /// out.
    static func groups(
        _ rawQuery: String,
        _ progress: Progress.State,
        _ chats: [CoachChats.Chat],
        in catalog: Catalog
    ) -> [ResultGroup] {
        let q = query(rawQuery)
        let studied = HistorySearch.studyHistory(progress, in: catalog)
        let lastStudied = Dictionary(studied.map { ($0.id, $0.at) }, uniquingKeysWith: { _, last in last })
        func chatRow(_ c: CoachChats.Chat) -> Row {
            Row(key: c.id, kind: .chat, title: c.title, meta: nil, at: c.at, snippet: nil, target: .chat(id: c.id))
        }
        guard q.isEmpty else {
            let study = HistorySearch.searchHistory(q, progress.conversations, in: catalog).flatMap { r -> [Row] in
                guard !r.conversations.isEmpty else {
                    return [Row(
                        key: r.lesson.id, kind: .study, title: r.lesson.title, meta: shown(r.chapter),
                        at: lastStudied[r.lesson.id], snippet: nil, target: .session(lesson: r.lesson.id)
                    )]
                }
                return r.conversations.map { h in
                    Row(
                        key: h.conversation.id, kind: .study, title: r.lesson.title, meta: shown(r.chapter),
                        at: h.conversation.updatedAt, snippet: snippet(h.snippet),
                        target: .conversation(lesson: r.lesson.id, id: h.conversation.id, at: h.at)
                    )
                }
            }
            let mocks = HistorySearch.searchMocks(q, progress.mocks).map { h in
                Row(
                    key: h.mock.id, kind: .mock, title: Progress.mockTitle(h.mock), meta: shown(h.mock.role),
                    at: h.mock.updatedAt, snippet: snippet(h.snippet), target: .mock(id: h.mock.id)
                )
            }
            let found: [Kind: [Row]] = [.study: study, .mock: mocks, .chat: HistorySearch.searchChats(q, chats).map(chatRow)]
            return GROUPS.compactMap { kind, label in
                let rows = found[kind] ?? []
                return rows.isEmpty ? nil : ResultGroup(label: label, rows: rows)
            }
        }
        let study: [Row] = studied.map { s in
            Row(
                key: s.id, kind: .study, title: s.title, meta: shown(HistorySearch.chapterOf(s.id, in: catalog)),
                at: s.at, snippet: nil, target: .session(lesson: s.id)
            )
        }
        let mocks: [Row] = HistorySearch.mockHistory(progress).map { m in
            Row(
                key: m.id, kind: .mock, title: m.title, meta: shown(progress.mocks[m.id]?.role),
                at: m.at, snippet: nil, target: .mock(id: m.id)
            )
        }
        let all: [Row] = study + mocks + chats.map(chatRow)
        let recent = Array(all.stableSorted { ($0.at ?? 0) > ($1.at ?? 0) }.prefix(8))
        return recent.isEmpty ? [] : [ResultGroup(label: "Recent", rows: recent)]
    }

    /// The web shows a topic or role only when it has text.
    private static func shown(_ meta: String?) -> String? {
        meta.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// A match's snippet, with only a few words before the match so it stays in view on a phone:
    /// at most 24 characters (UTF-16 code units) before it, cut with "…".
    static func snippet(_ s: HistorySearch.Snippet) -> String {
        let before = s.before.utf16
        guard before.count > 24 else { return s.before + s.match + s.after }
        let tail = String(decoding: Array(before.suffix(24)), as: UTF16.self)
        let trimmed = String(String.UnicodeScalarView(tail.unicodeScalars.drop(while: Utils.isJSSpace)))
        return "…" + trimmed + s.match + s.after
    }

    /// `text` with every word of the query marked, as the web's `Marked` splits it: the words,
    /// longest first, matched anywhere and in any case. Empty runs are left out.
    static func marked(_ text: String, _ query: String) -> [Part] {
        let words = query.unicodeScalars
            .split(whereSeparator: Utils.isJSSpace)
            .map { String(String.UnicodeScalarView($0)) }
        guard !words.isEmpty else { return text.isEmpty ? [] : [Part(text: text, mark: false)] }
        let pattern = words
            .stableSorted { $0.utf16.count > $1.utf16.count }
            .map(NSRegularExpression.escapedPattern(for:))
            .joined(separator: "|")
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return [Part(text: text, mark: false)]
        }
        let ns = text as NSString
        var parts: [Part] = []
        var at = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) where match.range.length > 0 {
            if match.range.location > at {
                parts.append(Part(text: ns.substring(with: NSRange(location: at, length: match.range.location - at)), mark: false))
            }
            parts.append(Part(text: ns.substring(with: match.range), mark: true))
            at = match.range.location + match.range.length
        }
        if at < ns.length { parts.append(Part(text: ns.substring(from: at), mark: false)) }
        return parts
    }

    /// "Today", "Yesterday", or a short date ("Oct 6"; with the year when it isn't this year's).
    /// Days are counted between local midnights and rounded as `Math.round` does.
    static func shortDate(
        _ at: Double, now: Double = Progress.now(), timeZone: TimeZone = .current, locale: Locale = .current
    ) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        func day(_ t: Double) -> Date { Date(timeIntervalSince1970: t / 1000) }
        func midnight(_ t: Double) -> Double { calendar.startOfDay(for: day(t)).timeIntervalSince1970 * 1000 }
        let days = ((midnight(now) - midnight(at)) / 86_400_000 + 0.5).rounded(.down)
        if days == 0 { return "Today" }
        if days == 1 { return "Yesterday" }
        var style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: timeZone).month(.abbreviated).day()
        if calendar.component(.year, from: day(at)) != calendar.component(.year, from: day(now)) {
            style = style.year()
        }
        return day(at).formatted(style)
    }

    /// Where `key` moves the current row of `count`: down and up wrap, Home and End jump. nil when
    /// there are no rows.
    static func move(_ key: Key, from current: Int, count: Int) -> Int? {
        let last = count - 1
        guard last >= 0 else { return nil }
        switch key {
        case .down: return current < last ? current + 1 : 0
        case .up: return current > 0 ? current - 1 : last
        case .home: return 0
        case .end: return last
        }
    }

    /// What VoiceOver hears as the results change: nothing with nothing typed.
    static func announcement(_ rawQuery: String, count: Int) -> String {
        query(rawQuery).isEmpty ? "" : "\(count) \(count == 1 ? "result" : "results")"
    }

    /// The empty list's two lines.
    static func empty(_ rawQuery: String) -> (title: String, detail: String) {
        let q = query(rawQuery)
        return q.isEmpty
            ? ("Nothing to search yet", "Your study sessions, mock interviews and chats will show up here.")
            : ("No matches for “\(q)”", "Try a topic, a session title or a word from one of your answers.")
    }

    /// What the Search key opens, as Enter does on the web before any arrow key: the first row
    /// listed, the one the list marks current. nil when nothing is listed.
    static func firstTarget(
        _ rawQuery: String,
        _ progress: Progress.State,
        _ chats: [CoachChats.Chat],
        in catalog: Catalog
    ) -> Target? {
        groups(rawQuery, progress, chats, in: catalog).first?.rows.first?.target
    }

    /// Opens a row's target and closes the palette (App.tsx's `SearchDialog` handlers). A study
    /// session opens through `openLesson`, the shell's (fresh, as App.tsx's `openLesson`).
    @MainActor static func open(
        _ target: Target, router: Router, bridge: CoachBridge, openLesson: (String) -> Void
    ) {
        router.searching = false
        switch target {
        case .session(let lesson): openLesson(lesson)
        case .conversation(let lesson, let id, let at): router.open(.studySession(lesson: lesson, conversation: id, at: at))
        case .mock(let id): router.open(.mock(id: id))
        case .chat(let id): bridge.openCoach(.thread(id: id))
        }
    }
}

// MARK: - iPhone: the Search tab

/// The Search tab's content (iPhone, and iPad in a compact window). The shell puts it in the
/// tab's `NavigationStack` and owns the field: `.searchable` on the `TabView`, bound to `query`,
/// with its Search key opening `SearchResults.firstTarget` (AppShell's CompactShell).
struct SearchView: View {
    /// The tab's search field text.
    @Binding var query: String
    /// Opens a study session fresh: the shell's `openLesson`. Without one, the session's route opens.
    let onOpenLesson: ((String) -> Void)?

    init(query: Binding<String>, onOpenLesson: ((String) -> Void)? = nil) {
        _query = query
        self.onOpenLesson = onOpenLesson
    }

    @Environment(ProgressStore.self) private var progress
    @Environment(ChatStore.self) private var chatStore
    @Environment(Router.self) private var router
    @Environment(CoachBridge.self) private var bridge
    @Environment(\.content) private var content

    var body: some View {
        let groups = SearchResults.groups(query, progress.state, chatStore.chats, in: content)
        let rows = groups.flatMap(\.rows)
        let q = SearchResults.query(query)
        List {
            if q.isEmpty { ChatHistorySections(onOpenLesson: { openLesson($0) }) }
            ForEach(searchGroupsIndexed(groups)) { entry in
                SwiftUI.Section {
                    ForEach(Array(entry.group.rows.enumerated()), id: \.element.id) { offset, row in
                        // The first row is the current one: the Search key opens it.
                        SearchRowView(
                            row: row, query: q, current: entry.start + offset == 0, showsMeta: false
                        ) { SearchResults.open(row.target, router: router, bridge: bridge, openLesson: { openLesson($0) }) }
                        .listRowInsets(EdgeInsets(top: 0, leading: 6, bottom: 0, trailing: 6))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }
                } header: {
                    SearchGroupHeader(label: entry.group.label, count: q.isEmpty ? nil : entry.group.rows.count)
                        .padding(.horizontal, 6)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(.page)
        // Nothing yet, or no match: the system empty-state layout with the web's copy. With no
        // rows there is no history either, so Pinned and History are empty too.
        .overlay {
            if rows.isEmpty { SearchEmptyView(query: query) }
        }
        .navigationTitle("Search")
        .onChange(of: SearchResults.announcement(query, count: rows.count)) { _, text in
            if !text.isEmpty { AccessibilityNotification.Announcement(text).post() }
        }
    }

    private func openLesson(_ id: String) {
        if let onOpenLesson { onOpenLesson(id) } else { router.open(.studySession(lesson: id)) }
    }
}

/// A group with the flat index of its first row, for the current row across groups.
private struct IndexedGroup: Identifiable {
    let group: SearchResults.ResultGroup
    let start: Int
    var id: String { group.id }
}

private func searchGroupsIndexed(_ groups: [SearchResults.ResultGroup]) -> [IndexedGroup] {
    var start = 0
    return groups.map { group in
        defer { start += group.rows.count }
        return IndexedGroup(group: group, start: start)
    }
}

// MARK: - iPad and Mac: the palette

extension View {
    /// The web's search palette over this view while `Router.searching`, at regular width (iPad,
    /// Mac). The shell applies it to its root, so it covers the sidebar and the workspace;
    /// `onOpenLesson` is the shell's `openLesson` (without one, the session's route opens).
    func searchPalette(onOpenLesson: ((String) -> Void)? = nil) -> some View {
        modifier(SearchPaletteModifier(onOpenLesson: onOpenLesson))
    }
}

private struct SearchPaletteModifier: ViewModifier {
    let onOpenLesson: ((String) -> Void)?
    @Environment(Router.self) private var router
    @Environment(\.isRegularWidth) private var regularWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let showing = regularWidth && router.searching
        content
            .overlay {
                GeometryReader { geo in
                    ZStack(alignment: .top) {
                        if showing {
                            // The web's backdrop: ink at 30% (black at 50% in dark mode). `onInk` is
                            // the web's ink (#0f1318) in dark mode, `inkStrong` in light.
                            Rectangle()
                                .fill(colorScheme == .dark ? Color(.onInk).opacity(0.5) : Color(.inkStrong).opacity(0.3))
                                .ignoresSafeArea()
                                .onTapGesture { router.searching = false }
                                .accessibilityHidden(true)
                                .transition(.opacity)
                            SearchPalette(windowHeight: geo.size.height, windowWidth: geo.size.width, onOpenLesson: onOpenLesson)
                                .padding(.horizontal, 16)
                                .padding(.top, geo.size.height * 0.15)
                                .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.opacity.combined(with: .scale(scale: 0.98)))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                .allowsHitTesting(showing)
            }
            .animation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion), value: showing)
    }
}

/// The palette's card: the field, the results (or the empty text) and, on the Mac, the key hints.
private struct SearchPalette: View {
    let windowHeight: CGFloat
    let windowWidth: CGFloat
    let onOpenLesson: ((String) -> Void)?

    @Environment(ProgressStore.self) private var progress
    @Environment(ChatStore.self) private var chatStore
    @Environment(Router.self) private var router
    @Environment(CoachBridge.self) private var bridge
    @Environment(\.content) private var content
    @Environment(\.colorScheme) private var colorScheme

    @State private var query = ""
    @State private var active = 0
    @State private var listHeight: CGFloat = 0
    @FocusState private var fieldFocused: Bool

    var body: some View {
        let groups = SearchResults.groups(query, progress.state, chatStore.chats, in: content)
        let rows = groups.flatMap(\.rows)
        let current = min(active, rows.count - 1)
        let q = SearchResults.query(query)
        let maxHeight = min(560, windowHeight * 0.7)
        let cardWidth = min(640, windowWidth - 32)
        // The title line's width (card, list and row padding, icon and gap); the topic or role takes
        // at most 40% of it, as on the web.
        let metaMax = max(0, (cardWidth - 16 - 20 - 16 - 12) * 0.4)
        // The web's rgb(15 19 24): `inkStrong` in light mode, `onInk` in dark.
        let shade = colorScheme == .dark ? Color(.onInk) : Color(.inkStrong)

        VStack(spacing: 0) {
            field(rows: rows, current: current)
            Rectangle().fill(.cardBorder).frame(height: 1)
            if rows.isEmpty {
                // As tall as its content in the card, not the card's full height.
                SearchEmptyView(query: query)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(searchGroupsIndexed(groups)) { entry in
                                VStack(alignment: .leading, spacing: 0) {
                                    SearchGroupHeader(label: entry.group.label, count: q.isEmpty ? nil : entry.group.rows.count)
                                    ForEach(Array(entry.group.rows.enumerated()), id: \.element.id) { offset, row in
                                        let i = entry.start + offset
                                        SearchRowView(row: row, query: q, current: i == current, showsMeta: true, metaMax: metaMax) {
                                            open(row.target)
                                        }
                                        .id(row.id)
                                        // The web's onMouseMove: the pointer moving over a row makes it current.
                                        .onContinuousHover { phase in
                                            if case .active = phase, i != current { active = i }
                                        }
                                    }
                                }
                                .accessibilityElement(children: .contain)
                                .accessibilityLabel(entry.group.label)
                            }
                        }
                        .padding(8)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(maxHeight: listHeight)
                    .onChange(of: current) { _, now in
                        if rows.indices.contains(now) { proxy.scrollTo(rows[now].id) }
                    }
                }
                .accessibilityLabel("Results")
            }
            #if os(macOS)
            footer
            #endif
        }
        .frame(maxWidth: 640)
        .background(.surface, in: RoundedRectangle(cornerRadius: 12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.cardBorder))
        .shadow(color: shade.opacity(0.28), radius: 20, y: 16)
        .shadow(color: shade.opacity(0.06), radius: 3, y: 2)
        // Caps the card's height; the card itself hugs its content.
        .frame(maxHeight: maxHeight, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Search your study history")
        .accessibilityAddTraits(.isModal)
        .onChange(of: SearchResults.announcement(query, count: rows.count)) { _, text in
            if !text.isEmpty { AccessibilityNotification.Announcement(text).post() }
        }
        #if os(macOS)
        .onExitCommand { router.searching = false }
        #endif
        .task { fieldFocused = true }
    }

    private func open(_ target: SearchResults.Target) {
        SearchResults.open(target, router: router, bridge: bridge) { id in
            if let onOpenLesson { onOpenLesson(id) } else { router.open(.studySession(lesson: id)) }
        }
    }

    private func field(rows: [SearchResults.Row], current: Int) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.searchIcon)
                .frame(width: 18)
                .accessibilityHidden(true)
            TextField("", text: $query, prompt: Text("Search your history").foregroundStyle(.searchPlaceholder))
                .textFieldStyle(.plain)
                .font(.inter(.regular, size: 16, relativeTo: .body))
                .foregroundStyle(.inkStrong)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .focused($fieldFocused)
                .accessibilityLabel("Search")
                .onChange(of: query) { active = 0 }
                .onKeyPress(keys: [.downArrow, .upArrow, .home, .end]) { press in
                    let key: SearchResults.Key = switch press.key {
                    case .downArrow: .down
                    case .upArrow: .up
                    case .home: .home
                    default: .end
                    }
                    guard let to = SearchResults.move(key, from: current, count: rows.count) else { return .ignored }
                    active = to
                    return .handled
                }
                .onKeyPress(.escape) {
                    router.searching = false
                    return .handled
                }
                .onSubmit {
                    if rows.indices.contains(current) { open(rows[current].target) }
                }
            #if os(macOS)
            Kbd("esc").padding(.trailing, 8)
            #else
            Button {
                router.searching = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16))
                    .frame(width: 44, height: 44)
                    .contentShape(.rect(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.muted)
            .hoverEffect(.highlight)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Close search")
            #endif
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .frame(minHeight: 52)
    }

    #if os(macOS)
    /// ↑ ↓ navigate, ↵ open, esc close.
    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle().fill(.cardBorder).frame(height: 1)
            HStack(spacing: 16) {
                HStack(spacing: 6) {
                    HStack(spacing: 2) {
                        Kbd("↑")
                        Kbd("↓")
                    }
                    Text("navigate")
                }
                HStack(spacing: 6) {
                    Kbd("↵")
                    Text("open")
                }
                HStack(spacing: 6) {
                    Kbd("esc")
                    Text("close")
                }
                Spacer(minLength: 0)
            }
            .font(.inter(.regular, size: 12, relativeTo: .caption))
            .foregroundStyle(.muted)
            .padding(.horizontal, 16)
            .frame(minHeight: 36)
        }
    }
    #endif
}

// MARK: - Pieces

/// One result: the kind's icon, the title, the topic or role (wide screens), the date, and the
/// matching snippet under them; tinted while it is the current row. Also Home's Recent (HomeParts).
struct SearchRowView: View {
    let row: SearchResults.Row
    let query: String
    let current: Bool
    let showsMeta: Bool
    var metaMax: CGFloat = .infinity
    let open: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // Explicit: the private environment value would make the memberwise init file-private.
    init(
        row: SearchResults.Row, query: String, current: Bool, showsMeta: Bool,
        metaMax: CGFloat = .infinity, open: @escaping () -> Void
    ) {
        self.row = row
        self.query = query
        self.current = current
        self.showsMeta = showsMeta
        self.metaMax = metaMax
        self.open = open
    }

    var body: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        Button(action: open) {
            HStack(spacing: 12) {
                Image(systemName: row.kind.symbol)
                    .font(.system(size: 14))
                    .foregroundStyle(.iconMuted)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    if stacked {
                        VStack(alignment: .leading, spacing: 2) {
                            title(lines: 3)
                            details
                        }
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            title(lines: 1)
                            details
                        }
                    }
                    if let snippet = row.snippet {
                        marked(snippet)
                            .font(.inter(.regular, size: 12.5, relativeTo: .caption))
                            .foregroundStyle(.muted)
                            .lineLimit(stacked ? 3 : 1)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(current ? Color(.tab) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(current ? [.isSelected] : [])
    }

    private func title(lines: Int) -> some View {
        marked(row.title)
            .font(.inter(.regular, size: 14, relativeTo: .subheadline))
            .foregroundStyle(.inkStrong)
            .lineLimit(lines)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var details: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if showsMeta, let meta = row.meta {
                Text(meta)
                    .lineLimit(1)
                    .frame(maxWidth: metaMax, alignment: .trailing)
                    .fixedSize(horizontal: true, vertical: false)
            }
            if let at = row.at, at != 0 {
                Text(SearchResults.shortDate(at))
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .font(.inter(.regular, size: 12, relativeTo: .caption))
        .foregroundStyle(.muted)
    }

    /// The text with every word of the query on Bankers' Green Soft.
    private func marked(_ text: String) -> Text {
        var out = AttributedString()
        for part in SearchResults.marked(text, query) {
            var piece = AttributedString(part.text)
            if part.mark {
                piece.backgroundColor = Color(.brandSoft)
                piece.foregroundColor = Color(.inkStrong)
            }
            out += piece
        }
        return Text(out)
    }
}

/// A group's label, with its count once something is typed.
private struct SearchGroupHeader: View {
    let label: String
    let count: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(label)
                .font(.inter(.medium, size: 12, relativeTo: .caption))
                .foregroundStyle(.muted)
            if let count {
                Text(String(count))
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
                    .foregroundStyle(.mutedFaint)
                    .monospacedDigit()
            }
        }
        .textCase(nil)
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Nothing to list: nothing yet, or no matches with a hint. The system empty-state layout
/// (`ContentUnavailableView`) with the web's copy and the dialog's search icon.
private struct SearchEmptyView: View {
    let query: String

    var body: some View {
        let copy = SearchResults.empty(query)
        ContentUnavailableView {
            Label(copy.title, systemImage: "magnifyingglass")
        } description: {
            Text(copy.detail)
        }
    }
}

/// A key cap, as the web's `Kbd`.
private struct Kbd: View {
    let key: String

    init(_ key: String) { self.key = key }

    var body: some View {
        Text(key)
            .font(.inter(.medium, size: 11, relativeTo: .caption2))
            .foregroundStyle(.muted)
            .padding(.horizontal, 4)
            .frame(minWidth: 20, minHeight: 20)
            .background(.page, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.cardBorder))
    }
}

#Preview("Search tab") {
    @Previewable @State var query = ""
    let router = Router()
    let chats = ChatStore(fileURL: nil)
    NavigationStack {
        SearchView(query: $query)
    }
    .searchable(text: $query, prompt: Text("Search your history"))
    .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
    .environment(ProgressStore(fileURL: nil))
    .environment(chats)
    .environment(router)
    .environment(CoachBridge(router: router, chats: chats))
}

#Preview("Palette") {
    let router = Router()
    let chats = ChatStore(fileURL: nil)
    Color(.page)
        .searchPalette()
        .onAppear { router.searching = true }
        .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
        .environment(ProgressStore(fileURL: nil))
        .environment(chats)
        .environment(router)
        .environment(CoachBridge(router: router, chats: chats))
}
