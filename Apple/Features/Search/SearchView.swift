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
// iPhone (the web at 375 px, its `max-sm` / touch rules): the Search tab (a plain tab, 77b469c),
// full screen, in place of the web's palette dialog: no dialog chrome (backdrop, card, Close
// button, `esc` hint, key-hint footer), the system search field in place of the dialog's input
// ("Search your history"), and the rows full width in a plain `List` on the page background. With
// nothing typed the tab first shows what the web's phone menu listed under its Search row (up to
// three Pinned and three History rows, Sidebar.swift's `ChatHistorySections`, with Pin and Unpin
// on the "…" button, a swipe and a context menu) in place of the dialog's own Recent, which listed
// the same rows again (owner, 2026-10-23: nitpick everything); a query shows the dialog's groups.
// Moved compared with the web at 375 px: the phone menu's two short lists moved here, since iPhone
// has no menu (the tab bar holds the destinations) and this is where the search that finds the rest
// already is. A row's title
// gets the line's width, with the kind in words, the topic or role and the date on a second line
// (the design prototype; the web's phone layout hides the topic). The first row is the current
// one and the keyboard's Search key opens it, as Enter does on the web. A row's title and snippet
// wrap, never cut (The Whole Words Rule). The field is the Search tab's (the shell's
// `searchable` on this tab's stack, always shown at the top of the page, as the tab is one of five
// equal tabs with no separate search button: clemente, 2026-10-16), focused as the Search tab opens
// (⌘K too), as the web's palette always opens on a focused field.
// Nothing yet, and no match, use the system empty-state layout (`ContentUnavailableView`) with the
// web's copy and, as on the web, no icon, at every width.
// Native touches: the system empty state.
//
// iPad and Mac (the web at Laptop L): the sidebar's Search row, ⌘K and Home's "See all" show this
// list in the detail column under the system search field in the toolbar, focused as it opens, in
// place of the web's palette (AppShell's `searchStack`; web-fixes, "iPad and Mac, Search"). The
// rows show the topic or role and the date at the title line's end, and under the title when
// they don't fit with it (the web cuts the topic at 40%; the rule here is whole words). The sidebar
// lists Pinned and History, so with nothing typed the list is the palette's Recent alone. Return
// in the field opens the first row, as Enter does on the web. The results are a system selection
// list in place of the palette's own keys (SR-09): Tab from the field, then the arrow keys, Home
// and End move the selection, and Return opens it, as a double click does on the Mac and a tap on
// iPad; the first row is tinted until a row is selected. The palette's key-hint footer goes
// (SR-17): the Mac's menus show the shortcuts, and the list's keys are the system's.

/// The search's results and rules, pure: what the web's SearchDialog computes on each render.
enum SearchResults {
    enum Kind: String, Hashable, Sendable {
        case study, mock, chat

        /// Lucide's BookOpen, MessagesSquare and MessageSquareText, the web's own glyphs.
        var symbol: String {
            switch self {
            case .study: "lucide.book-open"
            case .mock: "lucide.messages-square"
            case .chat: "lucide.message-square-text"
            }
        }

        /// One row's kind in words, for the iPhone row's second line.
        var label: String {
            switch self {
            case .study: "Study session"
            case .mock: "Mock interview"
            case .chat: "Chat"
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

    /// The iPhone row's second line: the kind in words, the topic or role, the date, each when it
    /// has one ("Study session · Accounting · Today", "Chat · Oct 12").
    static func phoneLine(
        _ row: Row, now: Double = Progress.now(), timeZone: TimeZone = .current, locale: Locale = .current
    ) -> String {
        let date = row.at.flatMap { $0 == 0 ? nil : shortDate($0, now: now, timeZone: timeZone, locale: locale) }
        return [row.kind.label, row.meta, date].compactMap { $0 }.joined(separator: " · ")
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

    /// Opens a row's target (App.tsx's `SearchDialog` handlers); the navigation closes Search
    /// (`Router.navigations`). A study session opens through `openLesson`, the shell's (fresh, as
    /// App.tsx's `openLesson`).
    @MainActor static func open(
        _ target: Target, router: Router, bridge: CoachBridge, openLesson: (String) -> Void
    ) {
        switch target {
        case .session(let lesson): openLesson(lesson)
        case .conversation(let lesson, let id, let at): router.open(.studySession(lesson: lesson, conversation: id, at: at))
        case .mock(let id): router.open(.mock(id: id))
        case .chat(let id): bridge.openCoach(.thread(id: id))
        }
    }
}

// MARK: - The list

/// Search's list: the Search tab at compact width, the detail column at regular width. The shell
/// puts it in a `NavigationStack` and owns the field (`.searchable` on the `TabView`, or in the
/// detail column's toolbar), bound to `query`, with its Search key or Return opening
/// `SearchResults.firstTarget` (AppShell).
struct SearchView: View {
    /// The search field's text.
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
    @Environment(\.isRegularWidth) private var regular

    /// The row the iPad and Mac list selects (a row's id); nil until a click or an arrow key.
    @State private var selected: String?

    var body: some View {
        let groups = SearchResults.groups(query, progress.state, chatStore.chats, in: content)
        let rows = groups.flatMap(\.rows)
        let q = SearchResults.query(query)
        // A query on iPhone: the groups as Title 1 headings over grouped cards (Figma 91). iPad and
        // Mac, and iPhone's empty field (Pinned and History), stay the system list.
        Group {
            if !regular && !q.isEmpty {
                phoneResults(groups, query: q)
            } else {
                list(groups, rows: rows, query: q)
            }
        }
        .onChange(of: q) { selected = nil }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(.page)
        // Nothing yet, or no match: the system empty-state layout with the web's copy. With no
        // rows there is no history either, so Pinned and History are empty too.
        .overlay {
            if rows.isEmpty { SearchEmptyView(query: query) }
        }
        .navigationTitle("Search")
        // The web's polite status: read at low priority, so it doesn't cut off VoiceOver's echo
        // of the typing.
        .onChange(of: SearchResults.announcement(query, count: rows.count)) { _, text in
            guard !text.isEmpty else { return }
            var line = AttributedString(text)
            line.accessibilitySpeechAnnouncementPriority = .low
            AccessibilityNotification.Announcement(line).post()
        }
    }

    /// iPad and Mac: a selection list, so the system moves the selection with the arrow keys (Home
    /// and End too) and opens it with Return, a double click on the Mac or a tap on iPad.
    private func list(_ groups: [SearchResults.ResultGroup], rows: [SearchResults.Row], query q: String) -> some View {
        List(selection: regular ? $selected : nil) {
            // iPhone: the phone menu's Pinned and History, in place of Recent, which listed the same
            // rows again under them. On iPad and Mac the sidebar lists them, so Recent stays there.
            let history = q.isEmpty && !regular
            if history { ChatHistorySections(onOpenLesson: { openLesson($0) }) }
            ForEach(searchGroupsIndexed(history ? [] : groups)) { entry in
                SwiftUI.Section {
                    ForEach(Array(entry.group.rows.enumerated()), id: \.element.id) { offset, row in
                        result(row, first: entry.start + offset == 0, query: q)
                            .tag(row.id)
                            .listRowInsets(EdgeInsets(top: 0, leading: 6, bottom: 0, trailing: 6))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }
                } header: {
                    SearchGroupHeader(label: entry.group.label, count: q.isEmpty ? nil : entry.group.rows.count)
                        .padding(.horizontal, 6)
                        // The list's own header inset would put it 16 pt right of its rows.
                        .listRowInsets(EdgeInsets())
                }
            }
        }
        .listStyle(.plain)
        .contextMenu(forSelectionType: String.self, menu: { _ in EmptyView() }) { ids in
            if let row = rows.first(where: { ids.contains($0.id) }) { open(row.target) }
        }
    }

    /// iPhone's results: each group a Title 1 heading with its count over one grouped card of
    /// rows, hairlines between them from the text's leading edge.
    private func phoneResults(_ groups: [SearchResults.ResultGroup], query q: String) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(searchGroupsIndexed(groups)) { entry in
                    SearchGroupHeader(label: entry.group.label, count: entry.group.rows.count)
                        .padding(.top, entry.start == 0 ? Space.base : Space.section)
                        .padding(.bottom, Space.snug)
                    VStack(spacing: 0) {
                        ForEach(Array(entry.group.rows.enumerated()), id: \.element.id) { offset, row in
                            if offset > 0 {
                                Rectangle().fill(Color.cardBorder).frame(height: 1).padding(.leading, Space.base + 22 + 14)
                            }
                            SearchRowView(row: row, query: q, current: entry.start + offset == 0, wide: false) { open(row.target) }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Corner.card, style: .continuous))
                    .homeGroupCard()
                }
            }
            .padding(.horizontal, Space.gutter)
            .padding(.bottom, Space.loose)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    /// One result: a button on iPhone, the selection list's row on iPad and Mac.
    @ViewBuilder
    private func result(_ row: SearchResults.Row, first: Bool, query q: String) -> some View {
        if regular {
            SearchRowLabel(row: row, query: q, current: isCurrent(row, first: first), wide: true)
                .accessibilityElement(children: .combine)
        } else {
            SearchRowView(row: row, query: q, current: first, wide: false) { open(row.target) }
        }
    }

    /// The tinted row: the first, the one the Search key or Return in the field opens, until a row
    /// is selected; then the selected row on iPad, and none on the Mac, where the system draws the
    /// selection.
    private func isCurrent(_ row: SearchResults.Row, first: Bool) -> Bool {
        #if os(macOS)
        return selected == nil && first
        #else
        return selected.map { $0 == row.id } ?? first
        #endif
    }

    private func open(_ target: SearchResults.Target) {
        SearchResults.open(target, router: router, bridge: bridge, openLesson: { openLesson($0) })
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

// MARK: - Pieces

/// One result as a button: the Search tab's rows and Home's Recent (HomeParts).
struct SearchRowView: View {
    let row: SearchResults.Row
    let query: String
    let current: Bool
    let wide: Bool
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            SearchRowLabel(row: row, query: query, current: current, wide: wide)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(current ? [.isSelected] : [])
    }
}

/// One result: the kind's icon, the title, the topic or role, the date, and the matching snippet
/// under them; tinted while it is the current row. A row of the iPad and Mac selection list, and
/// the inside of `SearchRowView`. Wide (iPad and Mac), the topic or role and the date sit at the
/// title line's end, as on the web's palette. On iPhone they go on a second line with the kind in
/// words, "Study session · Accounting · Today" (the design prototype's Search and Home Recent), so
/// the kind isn't told by the icon alone and the topic the web's phone layout drops has room.
struct SearchRowLabel: View {
    let row: SearchResults.Row
    let query: String
    let current: Bool
    let wide: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Increased on the Mac's selected row, the system's vivid highlight.
    @Environment(\.backgroundProminence) private var prominence

    // Explicit: the private environment values would make the memberwise init file-private.
    init(row: SearchResults.Row, query: String, current: Bool, wide: Bool) {
        self.row = row
        self.query = query
        self.current = current
        self.wide = wide
    }

    var body: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        HStack(alignment: wide ? .center : .top, spacing: wide ? 12 : 14) {
            // The web's 16 px icon at stroke 1.75 (SearchDialog.tsx:257-259); on iPhone Row v2's
            // 22 pt plain glyph in Muted.
            MetaSymbol(row.kind.symbol, size: wide ? 16 : 22, weight: .semibold)
                .foregroundStyle(style(wide ? .iconMuted : .muted, .secondary))
                .frame(minWidth: wide ? 0 : 22, minHeight: wide ? 0 : 24)
            VStack(alignment: .leading, spacing: 2) {
                if !wide {
                    title
                    Text(verbatim: SearchResults.phoneLine(row))
                        .textStyle(.callout)
                        .foregroundStyle(style(.muted, .secondary))
                        .fixedSize(horizontal: false, vertical: true)
                } else if stacked {
                    titleOverDetails
                } else {
                    // The topic or role and the date at the title's end; under it when they don't
                    // fit with the whole title.
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            title
                            details
                        }
                        titleOverDetails
                    }
                }
                if let snippet = row.snippet {
                    marked(snippet)
                        .font(wide ? .inter(.regular, size: 13, relativeTo: .caption) : TextStyle.callout.font)
                        .foregroundStyle(style(.muted, .secondary))
                }
            }
        }
        .padding(.horizontal, wide ? 10 : Space.base)
        .padding(.vertical, wide ? 8 : 14)
        .frame(maxWidth: .infinity, minHeight: wide ? 44 : 60, alignment: .leading)
        // A grouped card's row is square inside the card's own corners.
        .background(current ? Color(.tab) : Color.clear, in: RoundedRectangle(cornerRadius: wide ? Corner.row : 0))
        .contentShape(RoundedRectangle(cornerRadius: wide ? Corner.row : 0))
    }

    /// The web's token, or on the system's vivid selection the system style, which adapts to it.
    private func style(_ token: Color, _ system: HierarchicalShapeStyle) -> AnyShapeStyle {
        prominence == .increased ? AnyShapeStyle(system) : AnyShapeStyle(token)
    }

    private var titleOverDetails: some View {
        VStack(alignment: .leading, spacing: 2) {
            title
            details
        }
    }

    private var title: some View {
        marked(row.title)
            // The web's 14 px on wide screens; on iPhone Title 2 over its Callout line (Figma 91).
            .font(wide ? .inter(.regular, size: 14, relativeTo: .subheadline) : TextStyle.title.font)
            .foregroundStyle(style(.inkStrong, .primary))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var details: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if let meta = row.meta {
                Text(meta)
            }
            if let at = row.at, at != 0 {
                Text(SearchResults.shortDate(at))
                    .fixedSize()
            }
        }
        .font(.inter(.regular, size: 13, relativeTo: .caption))
        .foregroundStyle(style(.muted, .secondary))
    }

    /// The text with every word of the query in Prep Cyan on Brand Soft.
    private func marked(_ text: String) -> Text {
        var out = AttributedString()
        for part in SearchResults.marked(text, query) {
            var piece = AttributedString(part.text)
            if part.mark {
                piece.backgroundColor = Color(.brandSoft)
                piece.foregroundColor = wide ? Color(.inkStrong) : Color(.brand)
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
    @Environment(\.isRegularWidth) private var regular
    private var wide: Bool { regular }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(label)
                .textStyle(wide ? .calloutMedium : .title1)
                .foregroundStyle(wide ? Color.muted : Color.inkStrong)
            if let count {
                Text(String(count))
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                    .monospacedDigit()
            }
        }
        .textCase(nil)
        .padding(.horizontal, wide ? 10 : 0)
        .padding(.top, wide ? 6 : 0)
        .padding(.bottom, wide ? 4 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Nothing to list: nothing yet, or no matches with a hint. The empty-state layout of the
/// redesign (Figma 92): a 48 pt glyph, the title in Title 1, the hint in Body, in Muted.
private struct SearchEmptyView: View {
    let query: String

    var body: some View {
        let copy = SearchResults.empty(query)
        VStack(spacing: Space.snug) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48, weight: .medium))
                .foregroundStyle(.muted)
                .accessibilityHidden(true)
            Text(copy.title)
                .textStyle(.title1)
                .foregroundStyle(.inkStrong)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(copy.detail)
                .textStyle(.body)
                .foregroundStyle(.muted)
                .multilineTextAlignment(.center)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Space.gutter)
        .frame(maxWidth: 420)
        .accessibilityElement(children: .combine)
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
