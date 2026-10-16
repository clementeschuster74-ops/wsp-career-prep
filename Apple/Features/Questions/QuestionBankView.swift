import SwiftUI

// src/components/questions/QuestionBank.tsx: the Questions destination's root (the shell owns the
// NavigationStack and its `.navigationDestination`). The view tabs (Your list, All questions, My
// questions, Sets, Paper LBO), then the tab's content: Your list and All questions with their topic
// chips, search, the Mastered, Weak and Starred toggles, the Filters menu and its chips, and the
// questions as one continuous list with their count at the top (no pages or page size, Q-29); My
// questions with Add question; Sets (StudySetsView, each set pushed as StudySetScreen); Paper LBO
// (PaperLboView). Everything the list shows lives in `router.questionView`, as the web keeps it in
// the URL: a filter, search, sort or topic change replaces it (no push) and takes the list back to
// its top (Q-95). Opening a question (a row's Open) pushes `.question(number:list:)` with the list
// it steps through (QuestionRow does the push); coming back finds the list where it was, even if
// this root was re-created meanwhile (Q-28: the top row is kept per window in SceneStorage as the
// list scrolls). The rules are `enum QuestionBank` below, pinned to the web's rendered page by
// QuestionBankTests (Apple/scripts/goldens/question-bank.goldens.tsx).
//
// Built from SwiftUI's own controls, styled to the web: the view tabs are a segmented Picker (a menu
// Picker where five segments don't fit: 320 pt, accessibility sizes), the study states are
// button-style Toggles tinted in their colours when on, the empty states are ContentUnavailableView
// with the web's copy, and the list is a plain List. Layout, order, copy and colours stay the web's.
//
// iPhone (the web at 375 px, shots mobile/*/20-questions, 22-questions-mine, 24-paper-lbo), what
// moved and why:
// - The h1 "Questions" is not shown: the tab names the page, so the view tabs start under the bar
//   (clemente, 2026-10-16); the title stays for VoiceOver and back buttons. "Preparing for [role]"
//   is set in Profile and settings, not on this page (clemente, 2026-10-15).
// - The search box stays where the web's phone has it: full width under the Topic select, 44 pt
//   tall with 16 pt text, scrolling with the page, with the web's × clear button inside it. It is
//   the list's filter field, so it isn't the bar's `.searchable` drawer, which sat above the view
//   tabs and made the header jump between the tabs that have it and those that don't (senior
//   review, finding 9). The rest is the design prototype's compact header (clemente 08:15Z, "I
//   hate how empty it looks"): the view and Topic selects share one line, then Mastered, Weak
//   and Starred as the rows' marks alone (22:11Z) with the count and Filters at the line's end,
//   then the Filters chips
//   (accessibility sizes keep the stacked web layout): system toggles and buttons in the shared
//   outline's boxes (`outlineButton`) and Tab capsules, 44 pt on touch screens.
// - The view tabs are the system menu picker on phones (clemente, 22:12Z), with the full names.
//   The topic chips are ChapterTabs' phone "Topic" select, as on the web.
// - The empty state's "Search all questions" and "Clear filters" sit under the message as 44 pt
//   text buttons instead of running inline in the sentence (SwiftUI text can't hold buttons inline).
// - Paper LBO is the fifth tab in place (`view.paperLbo`), as the web's tab swaps the page under
//   the tabs: its header and tabs scroll with the tool, as on the web.
// iPad and Mac (the web at Laptop L): the web's page in its 1120 pt column: the tabs with full
// labels, the topic chips, then the toggles and Filters on one line. What moved and why: on Your
// list and All questions the search is the window toolbar's system field
// (`.searchable(placement: .toolbar)`), where iPad and Mac apps keep search; the system bar shows on
// iPad's root too, with the inline title "Questions" (the Mac's window title), so the web's h1 with
// its books icon is gone at every width.
//
// Native touches:
// - The system navigation bar on every device and the shell's Liquid Glass tab bar.
// - The questions count, My questions' count and the topic counts roll to a new number
//   (`.contentTransition(.numericText())`; a fade with Reduce Motion); a toggle's symbol fills in
//   with `.symbolEffect(.replace)`.
// - A selection tick (`.sensoryFeedback(.selection)`) when the student picks a view tab or a study
//   state (a tap counter, so a change made elsewhere never ticks).
// - Re-selecting Questions scrolls back to the top (LastPlace).

// MARK: - Rules

/// The Question Bank's list rules (QuestionBank.tsx), as plain values so they can be tested.
enum QuestionBank {
    /// The view tabs, in the web's order.
    enum ViewTab: String, CaseIterable, Identifiable, Sendable {
        case yours, all, mine, sets, lbo
        var id: String { rawValue }

        var label: String {
            switch self {
            case .yours: "Your list"
            case .all: "All questions"
            case .mine: QuestionBank.MINE
            case .sets: "Sets"
            case .lbo: "Paper LBO"
            }
        }

        /// The phone label (≤480 px on the web).
        var short: String? {
            switch self {
            case .all: "All"
            case .mine: "Mine"
            default: nil
            }
        }
    }

    static let MINE = "My questions"
    /// All questions' topic when the view names none.
    static let DEFAULT_TOPIC = "Accounting"
    /// A list with nothing narrowed, for links that start fresh (the web's `EMPTY_VIEW`).
    static let EMPTY_VIEW = QuestionView(yours: false)
    /// The list's first row (the header), which a filter change scrolls back to.
    static let topID = "question-bank-top"

    /// Which view a QuestionView shows and its topics: `chapter` is All questions' topic (also the
    /// web's `chapter` on Your list, which "Search all questions" and the All tab carry), and
    /// `listTopic` Your list's topic, nil for every topic.
    struct Scope: Hashable, Sendable {
        var tab: ViewTab
        var chapter: String
        var listTopic: String?
        var yours: Bool { tab == .yours }
        /// How Your list's topic goes in the view: the topic, or "all".
        var listTopicParam: String { listTopic ?? "all" }
    }

    /// One topic's results on All questions. Searching, each is headed by its topic and count; the
    /// first one from another topic gets "Also in other topics", and "No matches in {topic}." first
    /// when the current topic had none.
    struct TopicGroup: Hashable, Sendable {
        var chapter: String
        var questions: [Question]
        var heading = false
        var alsoIn = false
        var noMatches = false
    }

    /// What a list view shows: its questions in order (All questions' groups run one after the
    /// other), the topic choices with their unfiltered counts, and the student's own questions.
    struct Lists: Sendable {
        var scope: Scope
        var questions: [Question] = []
        var groups: [TopicGroup] = []
        var topics: [String] = []
        var counts: [String: Int] = [:]
        /// Your list's "All topics" count; nil on All questions, which has no such choice.
        var allCount: Int?
        var own: [Question] = []
    }

    /// A filter that's on, as the empty message and the chips name it.
    struct Chip: Hashable, Sendable {
        let key: String
        let label: String
    }

    /// The empty message and which of its buttons show.
    struct Empty: Hashable, Sendable {
        var text: String
        var searchAll: Bool
        var clearFilters: Bool
    }

    // MARK: Reading the view

    static func scope(_ view: QuestionView, _ role: String, _ depth: String, in catalog: Catalog) -> Scope {
        scope(view, fullList: Relevance.yourList(role, depth, in: catalog))
    }

    private static func scope(_ view: QuestionView, fullList: [Relevance.ListTopic]) -> Scope {
        let tab: ViewTab = view.paperLbo == true ? .lbo : view.set != nil ? .sets : view.mine ? .mine : view.yours ? .yours : .all
        // All questions shows one topic at a time (an old link's topic=all falls back to the
        // default); on your list a topic is a filter, and the list opens on its first topic.
        let urlTopic = view.topic == "all" ? nil : view.topic
        let listTopic: String? = tab != .yours || view.topic == "all" ? nil : urlTopic ?? fullList.first?.topic
        return Scope(tab: tab, chapter: urlTopic ?? DEFAULT_TOPIC, listTopic: listTopic)
    }

    /// The search as the list matches it: trimmed, then normalized.
    static func query(_ raw: String) -> String {
        Utils.normalize(Utils.trim(raw))
    }

    /// A question's topic: an own question's chosen one, else its section's.
    static func topicOf(_ x: Question, _ p: Progress.State, in catalog: Catalog) -> String? {
        Progress.isOwn(x) ? p.mine[x.id]?.topic : catalog.topic(of: x)
    }

    /// Whether a question passes the view's filters and the (normalized) search. `haystack` is
    /// `Questions.searchText`, or a cache of it.
    static func passes(
        _ x: Question, _ view: QuestionView, _ q: String, _ role: String, _ depth: String, _ p: Progress.State,
        in catalog: Catalog, haystack: (Question) -> String = Questions.searchText
    ) -> Bool {
        if !view.tiers.isEmpty {
            let tier = Relevance.tierOf(role, depth, x, in: catalog).rawValue
            guard view.tiers.contains(where: { $0.rawValue == tier }) else { return false }
        }
        if !view.difficulties.isEmpty, !view.difficulties.contains(x.difficulty) { return false }
        if !view.scores.isEmpty, !view.scores.contains(Progress.scoreBandOf(p.drills[x.id])) { return false }
        if !view.tags.isEmpty, !view.tags.contains(where: { p.tags[x.id] == $0 }) { return false }
        if view.starred, p.starred[x.id] != true { return false }
        if let concept = view.concept, !concept.isEmpty, !Focus.conceptsOf(x, in: catalog).contains(concept) { return false }
        return q.isEmpty || haystack(x).utf8.firstRange(of: q.utf8) != nil
    }

    /// What the view shows (QuestionBank.tsx:157-220, 717-737).
    static func lists(
        _ view: QuestionView, _ role: String, _ depth: String, _ p: Progress.State,
        in catalog: Catalog, haystack: (Question) -> String = Questions.searchText
    ) -> Lists {
        let fullList = Relevance.yourList(role, depth, in: catalog)
        let scope = Self.scope(view, fullList: fullList)
        let own = Progress.ownQuestions(p.mine)
        let q = query(view.q)
        var out = Lists(scope: scope, own: own)

        // Each topic's questions for the role: always, usually, (sometimes,) the rest, then their own.
        func topicQuestions(_ topic: String) -> [Question] {
            Relevance.topicQuestionsFor(role, depth, topic, in: catalog) + own.filter { p.mine[$0.id]?.topic == topic }
        }
        func matches(_ x: Question) -> Bool { passes(x, view, q, role, depth, p, in: catalog, haystack: haystack) }
        func order(_ xs: [Question]) -> [Question] {
            QuestionOrder.orderQuestions(xs, view.sort, role, depth, p.drills, { topicOf($0, p, in: catalog) }, in: catalog)
        }

        switch scope.tab {
        case .yours:
            // Its topics (or the one picked), each always, usually, then sometimes, filtered, as one
            // list in the chosen sort.
            let inScope = fullList.filter { scope.listTopic == nil || $0.topic == scope.listTopic }
            out.questions = order(inScope.flatMap { Relevance.listQuestions($0).filter(matches) })
            out.topics = fullList.map(\.topic)
            for t in fullList { out.counts[t.topic] = Relevance.listQuestions(t).count }
            out.allCount = fullList.reduce(0) { $0 + Relevance.listQuestions($1).count }
        case .all:
            // A search looks in every topic: the current one first, then the rest in the role's order.
            let byRole = Curriculum.chaptersFor(role, in: catalog)
            let chapter = scope.chapter
            let chapters = q.isEmpty ? [chapter] : [chapter] + byRole.filter { $0 != chapter }
            var groups = chapters
                .map { TopicGroup(chapter: $0, questions: order(topicQuestions($0).filter(matches))) }
                .filter { !$0.questions.isEmpty }
            for i in groups.indices where !q.isEmpty {
                groups[i].heading = true
                let first = groups[i].chapter != chapter && (i == 0 || groups[i - 1].chapter == chapter)
                groups[i].alsoIn = first
                groups[i].noMatches = first && i == 0
            }
            out.groups = groups
            out.questions = groups.flatMap(\.questions)
            out.topics = byRole
            for c in byRole { out.counts[c] = topicQuestions(c).count }
        case .mine:
            out.questions = own
        case .sets, .lbo:
            break
        }
        return out
    }

    /// The Frequency options: Sometimes asked only at Comprehensive depth.
    static func tierOptions(_ depth: String) -> [QuestionMeta.TierLabel] {
        QuestionMeta.LIST_TIERS.filter { depth == "comprehensive" || $0.id != .sometimes }
    }

    /// Every filter that's on, in the web's order (the Browsing line's, less the search): the
    /// concept, frequency, difficulty, score, tags, then Starred.
    static func filterChips(_ view: QuestionView, in catalog: Catalog) -> [Chip] {
        var chips: [Chip] = []
        if let id = view.concept, !id.isEmpty, let concept = Focus.CONCEPTS(in: catalog)[id] {
            chips.append(Chip(key: "concept", label: "Testing: \(concept.title)"))
        }
        chips += QuestionMeta.LIST_TIERS.filter { view.tiers.contains($0.id) }
            .map { Chip(key: "tier-\($0.id.rawValue)", label: $0.label) }
        chips += QuestionMeta.DIFFICULTIES.filter { view.difficulties.contains($0.id) }
            .map { Chip(key: $0.id.rawValue, label: $0.label) }
        chips += QuestionMeta.SCORE_BANDS.filter { view.scores.contains($0.id) }
            .map { Chip(key: "score-\($0.id.rawValue)", label: $0.id == .none ? $0.label : "Score \($0.label)") }
        chips += QuestionMeta.TAGS.filter { view.tags.contains($0.id) }
            .map { Chip(key: "tag-\($0.id.rawValue)", label: $0.label) }
        if view.starred { chips.append(Chip(key: "starred", label: "Starred")) }
        return chips
    }

    /// The chips beside Filters: the search box, the tags and Starred show their own state, so only
    /// the concept, frequency, difficulty and score, then the sort when it isn't the default.
    static func menuChips(_ view: QuestionView, in catalog: Catalog) -> [Chip] {
        var chips = filterChips(view, in: catalog).filter { $0.key != "starred" && !$0.key.hasPrefix("tag-") }
        if view.sort != .number, let sort = QuestionMeta.SORTS.first(where: { $0.id == view.sort }) {
            chips.append(Chip(key: "sort", label: sort.label))
        }
        return chips
    }

    /// The empty message (QuestionBank.tsx:520-575): how to fill an empty starred or tagged view,
    /// otherwise what emptied it (the list or topic, the search and each filter on).
    static func empty(_ view: QuestionView, _ scope: Scope, _ p: Progress.State, in catalog: Catalog) -> Empty {
        let q = query(view.q)
        let labels = filterChips(view, in: catalog).map(\.label)
        let hint: String? = if view.starred && p.starred.isEmpty {
            "No starred questions yet. Star a question to save it here."
        } else if !view.tags.isEmpty && !p.tags.values.contains(where: { view.tags.contains($0) }) {
            "No questions marked \(QuestionMeta.TAGS.filter { view.tags.contains($0.id) }.map(\.label).joined(separator: " or ")) yet. Mark one from its row in the list."
        } else {
            nil
        }
        let place = scope.yours
            ? scope.listTopic.map { " on your list in \($0)" } ?? " on your list"
            : q.isEmpty ? " in \(scope.chapter)" : ""
        let matched = [
            q.isEmpty ? nil : "“\(Utils.trim(view.q))”",
            labels.isEmpty ? nil : "these filters: \(labels.joined(separator: ", "))",
        ].compactMap { $0 }.joined(separator: " with ")
        let searchAll = scope.yours && !q.isEmpty
        return Empty(
            text: hint ?? "No questions\(place) match \(matched.isEmpty ? "these filters" : matched).",
            searchAll: searchAll,
            clearFilters: !labels.isEmpty || !searchAll
        )
    }

    // MARK: Changing the view

    /// A change to the list (the web's `update`): it keeps the view it's on and its topic, then
    /// applies `patch`.
    static func updated(_ view: QuestionView, _ scope: Scope, _ patch: (inout QuestionView) -> Void) -> QuestionView {
        var next = view
        next.yours = scope.yours
        next.topic = scope.yours ? scope.listTopicParam : scope.chapter
        patch(&next)
        return next
    }

    /// Every filter and the search off (the web's `cleared`); the sort stays.
    static func clear(_ view: inout QuestionView) {
        view.q = ""
        view.tiers = []
        view.difficulties = []
        view.scores = []
        view.tags = []
        view.starred = false
        view.concept = nil
    }

    /// The empty state's Clear filters: with filters on it clears them and keeps the search;
    /// otherwise it clears the search too.
    static func clearFilters(_ view: QuestionView, _ scope: Scope, in catalog: Catalog) -> QuestionView {
        let keep = !filterChips(view, in: catalog).isEmpty
        return updated(view, scope) { next in
            let q = next.q
            clear(&next)
            if keep { next.q = q }
        }
    }

    /// The Filters menu's Clear all: every filter off and the default sort; the search stays.
    static func clearAll(_ view: QuestionView, _ scope: Scope) -> QuestionView {
        updated(view, scope) { next in
            let q = next.q
            clear(&next)
            next.q = q
            next.sort = .number
        }
    }

    /// The empty state's Search all questions: All questions with the same search, nothing else.
    static func searchAll(_ view: QuestionView, _ scope: Scope) -> QuestionView {
        var next = EMPTY_VIEW
        next.q = view.q
        next.topic = scope.chapter
        return next
    }

    /// Typing in the search (QuestionBank.tsx:133-142). On your list the first character
    /// remembers the topic and searches every topic; clearing goes back to the remembered topic.
    static func search(_ view: QuestionView, _ scope: Scope, _ q: String, searchedFrom: String?)
        -> (view: QuestionView, searchedFrom: String?) {
        guard scope.yours else { return (updated(view, scope) { $0.q = q }, searchedFrom) }
        var from = searchedFrom
        if !q.isEmpty && view.q.isEmpty { from = scope.listTopicParam }
        let next = updated(view, scope) { next in
            next.q = q
            next.topic = q.isEmpty ? from ?? scope.listTopicParam : "all"
        }
        return (next, q.isEmpty ? nil : from)
    }

    /// A facet option pressed: it alone, or nothing if it was already on (the web's `toggledIn`).
    static func toggling(_ key: String, _ id: String, in view: inout QuestionView) {
        switch key {
        case "tiers":
            view.tiers = view.tiers.map(\.rawValue).contains(id) ? [] : QuestionMeta.ListTier(rawValue: id).map { [$0] } ?? []
        case "difficulties":
            view.difficulties = view.difficulties.map(\.rawValue).contains(id) ? [] : Difficulty(rawValue: id).map { [$0] } ?? []
        case "scores":
            view.scores = view.scores.map(\.rawValue).contains(id) ? [] : QuestionMeta.ScoreBand(rawValue: id).map { [$0] } ?? []
        default:
            break
        }
    }

    /// The tags with one added or taken away (Mastered and Weak can both be on).
    static func toggleTag(_ tag: QuestionMeta.Tag, in tags: [QuestionMeta.Tag]) -> [QuestionMeta.Tag] {
        tags.contains(tag) ? tags.filter { $0 != tag } : tags + [tag]
    }

    /// A chip's × (`menuChips` keys).
    static func removing(_ key: String, in view: inout QuestionView) {
        switch key {
        case "concept": view.concept = nil
        case "sort": view.sort = .number
        case _ where key.hasPrefix("tier-"): view.tiers.removeAll { "tier-\($0.rawValue)" == key }
        case _ where key.hasPrefix("score-"): view.scores.removeAll { "score-\($0.rawValue)" == key }
        default: view.difficulties.removeAll { $0.rawValue == key }
        }
    }

    /// Whether pressing a view tab does anything: not on the selected tab, except Sets inside a set,
    /// which goes back to the list of sets.
    static func tabActs(_ tab: ViewTab, selected: ViewTab, _ view: QuestionView) -> Bool {
        tab != selected || (tab == .sets && !(view.set ?? "").isEmpty)
    }

    /// Where a view tab goes: Your list fresh; All questions keeps the search, filters and sort on
    /// the current topic (fresh from Paper LBO, as from the web's /paper-lbo); My questions; the
    /// list of sets; Paper LBO.
    static func tabView(_ tab: ViewTab, _ view: QuestionView, _ scope: Scope) -> QuestionView {
        switch tab {
        case .yours:
            return QuestionView(yours: true)
        case .all:
            var next = view
            next.yours = false
            next.mine = false
            next.topic = scope.chapter
            next.set = nil
            next.paperLbo = nil
            return next
        case .mine:
            return QuestionView(yours: false, mine: true)
        case .sets:
            return QuestionView(yours: false, set: "")
        case .lbo:
            return QuestionView(yours: false, paperLbo: true)
        }
    }

    /// The list a question opened from this view steps through (the web's `openQuestion`): all of
    /// My questions; your list as filtered; or, on All questions, the question's own topic with the
    /// same search and filters (from another topic's search results it browses that topic).
    static func openView(_ x: Question, _ view: QuestionView, _ scope: Scope, _ p: Progress.State, in catalog: Catalog) -> QuestionView {
        switch scope.tab {
        case .mine:
            return QuestionView(yours: false, mine: true)
        case .yours:
            var next = view
            next.yours = true
            next.topic = scope.listTopicParam
            return next
        default:
            var next = view
            next.topic = topicOf(x, p, in: catalog)
            return next
        }
    }

    /// "1 question", "315 questions".
    static func countLabel(_ n: Int) -> String {
        "\(n.formatted()) \(n == 1 ? "question" : "questions")"
    }

    /// My questions' line over the list.
    static func mineLine(_ n: Int) -> String {
        "\(n) \(n == 1 ? "question" : "questions"), private to you"
    }

    // MARK: Keeping the list's place (Q-28)

    /// The first shown row that's on screen: what the list scrolls back to. With the header first in
    /// `ids` and on screen, that's the header, which `restoreTarget` leaves at the top.
    static func topVisible(_ ids: [String], _ visible: Set<String>) -> String? {
        ids.first { visible.contains($0) }
    }

    /// The row to scroll back to when the list is built again: the one kept, if the list still
    /// shows it.
    static func restoreTarget(saved: String, ids: [String]) -> String? {
        !saved.isEmpty && ids.contains(saved) ? saved : nil
    }
}

// MARK: - The page

struct QuestionBankView: View {
    @Environment(Router.self) private var router
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roleStore
    @Environment(\.content) private var content
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The one row whose answer is open (the web's `quickId`).
    @State private var quickId: String?
    @State private var adding = false
    /// Your list's topic before a search started (the web's `searchedFrom` ref).
    @State private var searchedFrom: String?
    @State private var width: CGFloat = 0
    @State private var visible = VisibleRows()
    @State private var haystacks = SearchTexts()
    @State private var restored = false
    /// Counts the student's own picks (a view tab, a study-state toggle), so the selection tick
    /// never fires on a change made elsewhere (a link, Clear filters, a fresh Your list).
    @State private var picks = 0
    /// The list's top row as last scrolled (empty at the list's top), per window, so a re-created
    /// list (a size change, the shell rebuilt) comes back to the same place (Q-28).
    @SceneStorage("questionBank.top") private var savedTop = ""

    private var view: QuestionView { router.questionView }
    private var role: String { roleStore.role }
    private var depth: String { roleStore.depth }
    private var scope: QuestionBank.Scope { QuestionBank.scope(view, role, depth, in: content) }
    /// The web's `--workspace-gutter`: 12 pt on phones, clamp(28, 3.5vw, 64) wider.
    /// iPhone below the accessibility sizes: the design prototype's compact header (one scope line,
    /// the three states in a row, the count beside Filters).
    private var dense: Bool { !isRegularWidth && !typeSize.isAccessibilitySize }
    private var gutter: CGFloat { isRegularWidth ? min(max(28, width * 0.035), 64) : 12 }

    var body: some View {
        Group {
            if view.paperLbo == true {
                lboPage
            } else if view.set != nil {
                StudySetsView { header(.sets) }
            } else {
                listPage
                    // iPad and Mac: Your list's and All questions' search is the toolbar's field.
                    .modifier(ToolbarSearch(
                        enabled: isRegularWidth && (scope.tab == .yours || scope.tab == .all),
                        prompt: searchLabel,
                        text: Binding(get: { router.questionView.q }, set: { setQuery($0) })
                    ))
            }
        }
        .background(.page)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .sensoryFeedback(.selection, trigger: picks)
        .navigationTitle("Questions")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        // iPhone: no visible title (clemente, 2026-10-16: "its obvious"); the tab names the page and
        // the title stays for VoiceOver and back buttons, so the view tabs start under the bar.
        .toolbar(removing: isRegularWidth ? nil : .title)
        // The tab root's profile initials on iPhone.
        .toolbar {
            if !isRegularWidth {
                ProfileBarItem()
            }
        }
        #endif
        .sheet(isPresented: $adding) {
            MyQuestionSheet()
        }
    }

    private var searchLabel: String { scope.yours ? "Search your list" : "Search all questions" }

    // MARK: Header

    /// The view tabs, over every view, under the bar's title "Questions" (hidden on iPhone, where the
    /// tab names the page; VoiceOver still reads it).
    private func header(_ selected: QuestionBank.ViewTab) -> some View {
        viewTabs(selected)
            .padding(.top, isRegularWidth ? 24 : 4)
    }

    /// The web's view tabs as the system's segmented control, or its menu picker where five
    /// segments don't fit (accessibility sizes). Phones always show the menu, with the full names
    /// (clemente, 22:12Z); a narrow regular width keeps the web's short labels, each segment still
    /// reading its full name.
    private func viewTabs(_ selected: QuestionBank.ViewTab) -> some View {
        // The web's breakpoint for the short labels: ≤480 px.
        let narrow = isRegularWidth && width > 0 && width <= 480
        let picked = Binding<QuestionBank.ViewTab>(
            get: { selected },
            set: { tab in
                picks += 1
                press(tab, selected)
            }
        )
        let picker = Picker("Questions", selection: picked) {
            ForEach(QuestionBank.ViewTab.allCases) { tab in
                Text(verbatim: narrow ? tab.short ?? tab.label : tab.label)
                    .accessibilityLabel(Text(verbatim: tab.label))
                    .tag(tab)
            }
        }
        .labelsHidden()
        return Group {
            if isRegularWidth {
                // The web's tabs keep their own widths at the column's leading edge.
                ViewThatFits(in: .horizontal) {
                    picker.pickerStyle(.segmented).fixedSize(horizontal: true, vertical: false)
                    picker.pickerStyle(.menu)
                }
            } else {
                // The shared select: the system menu behind a 44 pt label (the plain menu
                // picker's button is 34 pt tall).
                picker.systemSelect("Questions", value: selected.label)
            }
        }
        .tint(.brand)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func press(_ tab: QuestionBank.ViewTab, _ selected: QuestionBank.ViewTab) {
        guard QuestionBank.tabActs(tab, selected: selected, view) else { return }
        router.questionView = QuestionBank.tabView(tab, view, scope)
    }

    // MARK: Paper LBO

    private var lboPage: some View {
        // The header and tabs scroll with the tool, as on the web's page.
        PaperLboView(top: AnyView(
            header(.lbo)
                .frame(maxWidth: 1120, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, gutter)
        ))
    }

    // MARK: Your list, All questions, My questions

    private var listPage: some View {
        let lists = QuestionBank.lists(view, role, depth, progress.state, in: content, haystack: haystacks.text)
        let ids = lists.questions.map(\.id)
        return ScrollViewReader { proxy in
            List {
                VStack(alignment: .leading, spacing: 0) {
                    if lists.scope.tab == .mine {
                        header(lists.scope.tab)
                        mineTop(lists.own.count)
                    } else {
                        if dense {
                            // The prototype's scope line: the view select, then the topic's, which
                            // truncates rather than wrapping when its name is long.
                            HStack(spacing: 16) {
                                viewTabs(lists.scope.tab).fixedSize(horizontal: true, vertical: false)
                                topics(lists).lineLimit(1)
                            }
                            .padding(.top, 4)
                        } else {
                            header(lists.scope.tab)
                            topics(lists)
                                .padding(.top, isRegularWidth ? 20 : 16)
                        }
                        tools(lists)
                            .padding(.top, isRegularWidth ? 16 : 12)
                        if !dense && !lists.questions.isEmpty {
                            countLine(lists).padding(.top, 8)
                        }
                    }
                }
                // The toolbar's `pb-4` (`pb-3` on phones), then Your list's `mt-5` over its rows
                // (All questions' sections bring their own, an empty list its `mt-12`).
                .padding(.bottom, headerBottom(lists))
                // A List row with several default-styled buttons fires all of them on one tap
                // (iOS); borderless keeps each of the header's controls its own target.
                .buttonStyle(.borderless)
                .onAppear { visible.ids.insert(QuestionBank.topID) }
                .onDisappear { visible.ids.remove(QuestionBank.topID) }
                .id(QuestionBank.topID)
                .modifier(BankColumn(gutter: gutter))

                listContent(lists)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            .contentMargins(.bottom, 64, for: .scrollContent)
            .onAppear {
                guard !restored else { return }
                restored = true
                guard let id = QuestionBank.restoreTarget(saved: savedTop, ids: ids) else { return }
                proxy.scrollTo(id, anchor: .top)
            }
            // Kept as the student scrolls (not when the screen goes), so a root re-created before
            // the old one disappears still finds it. The header on screen keeps the list's top.
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, _ in
                let top = QuestionBank.topVisible([QuestionBank.topID] + ids, visible.ids) ?? ""
                if top != savedTop { savedTop = top }
            }
            // A filter, search, sort, topic or tab change starts the list from its top (Q-95).
            .onChange(of: router.questionView) {
                savedTop = ""
                proxy.scrollTo(QuestionBank.topID, anchor: .top)
            }
        }
    }

    private func headerBottom(_ lists: QuestionBank.Lists) -> CGFloat {
        guard lists.scope.tab != .mine else { return 0 }
        let toolbar: CGFloat = isRegularWidth ? 16 : 12
        return toolbar + (lists.scope.yours && !lists.questions.isEmpty ? 20 : 0)
    }

    @ViewBuilder private func listContent(_ lists: QuestionBank.Lists) -> some View {
        switch lists.scope.tab {
        case .mine:
            if lists.own.isEmpty {
                ContentUnavailableView {
                    Text(verbatim: "No questions of your own yet")
                        .font(.inter(.semibold, size: 15, relativeTo: .headline))
                        .foregroundStyle(.inkStrong)
                } description: {
                    Text(verbatim: "Add ones from your interviews or notes. They work like the bank’s: reveal the answer, drill it with the Coach, mark it and leave notes.")
                        .font(.inter(.regular, size: 13.5, relativeTo: .subheadline))
                        .foregroundStyle(.cardBody)
                } actions: {
                    addButton
                }
                .frame(maxWidth: 448)
                .modifier(BankColumn(gutter: gutter))
            } else {
                rows(lists.own, lists.scope)
            }
        case .yours:
            if lists.questions.isEmpty {
                emptyState(lists.scope)
            } else {
                rows(lists.questions, lists.scope)
            }
        default:
            if lists.groups.isEmpty {
                emptyState(lists.scope)
            } else {
                ForEach(lists.groups, id: \.chapter) { group in
                    groupHeading(group, lists.scope.chapter)
                    rows(group.questions, lists.scope)
                }
            }
        }
    }

    private func rows(_ questions: [Question], _ scope: QuestionBank.Scope) -> some View {
        ForEach(questions) { x in
            QuestionRow(
                question: x,
                list: QuestionBank.openView(x, view, scope, progress.state, in: content),
                tier: Relevance.tierOf(role, depth, x, in: content),
                quickOpen: quickId == x.id
            ) { on in quickId = on ? x.id : nil }
            // `divide-y border-y border-card-border`: a rule under every row, and over the first.
            .overlay(alignment: .bottom) { rule }
            .overlay(alignment: .top) { if x.id == questions.first?.id { rule } }
            .onAppear { visible.ids.insert(x.id) }
            .onDisappear { visible.ids.remove(x.id) }
            .modifier(BankColumn(gutter: gutter))
        }
    }

    /// Each All questions section's `mt-5`; searching, its topic's heading and count, with the other
    /// topics' results set apart.
    @ViewBuilder private func groupHeading(_ group: QuestionBank.TopicGroup, _ chapter: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // The section's `mt-5` and its first line's own top margin collapse on the web, so the
            // larger one is the gap: 20 over "No matches", 32 over a first "Also in other topics".
            if group.noMatches {
                Text("No matches in \(chapter).")
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.cardBody)
            }
            if group.alsoIn {
                Text("Also in other topics")
                    .font(.inter(.medium, size: 12, relativeTo: .caption))
                    .foregroundStyle(.muted)
                    .padding(.top, group.noMatches ? 32 : 0)
                    .padding(.bottom, 4)
            }
            if group.heading {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 16) { groupTitle(group) }
                    VStack(alignment: .leading, spacing: 2) { groupTitle(group) }
                }
                .padding(.bottom, 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, group.alsoIn && !group.noMatches ? 32 : 20)
        .id("group-\(group.chapter)")
        .modifier(BankColumn(gutter: gutter))
    }

    @ViewBuilder private func groupTitle(_ group: QuestionBank.TopicGroup) -> some View {
        Text(verbatim: group.chapter)
            .font(.inter(.semibold, size: 15, relativeTo: .subheadline))
            // `.app-workspace h2`: -0.015em.
            .tracking(-0.225)
            .foregroundStyle(.inkStrong)
            .accessibilityAddTraits(.isHeader)
        Spacer(minLength: 0)
        Text(verbatim: QuestionBank.countLabel(group.questions.count))
            .font(.inter(.regular, size: 11.5, relativeTo: .caption))
            .monospacedDigit()
            .foregroundStyle(.cardBody)
    }

    // MARK: Topics and toolbar

    @ViewBuilder private func topics(_ lists: QuestionBank.Lists) -> some View {
        if lists.scope.yours {
            // Your list's topics, with how many questions each has on it; the first by default.
            ChapterTabs(
                value: lists.scope.listTopic,
                onChange: { setChapter($0) },
                order: lists.topics,
                all: ChapterTabs.All(label: "All topics", count: lists.allCount, onSelect: { update { $0.topic = "all" } }),
                count: { lists.counts[$0] ?? 0 }
            )
        } else {
            // Every topic, with how many questions it has.
            ChapterTabs(
                value: lists.scope.chapter,
                onChange: { setChapter($0) },
                order: lists.topics,
                count: { lists.counts[$0] ?? 0 }
            )
        }
    }

    /// "66 questions", rolling to its new number.
    private func countLine(_ lists: QuestionBank.Lists) -> some View {
        Text(verbatim: QuestionBank.countLabel(lists.questions.count))
            .font(.inter(.regular, size: 12.5, relativeTo: .footnote))
            .monospacedDigit()
            .foregroundStyle(.cardBody)
            // One line, never squeezed: a compressed count broke inside "questions".
            .lineLimit(1)
            .fixedSize()
            .rolling(lists.questions.count, reduceMotion: reduceMotion)
    }

    /// The study states, then one Filters menu with what's on as chips. On iPhone the search leads,
    /// at the full width with the rest on the lines under it (`max-[700px]:w-full`): the three
    /// states in a row, then the count with Filters at the line's end and the chips under them (the
    /// design prototype's count bar). On iPad and Mac it's the toolbar's search field.
    @ViewBuilder private func tools(_ lists: QuestionBank.Lists) -> some View {
        if isRegularWidth {
            toolbarItems
        } else {
            VStack(alignment: .leading, spacing: 10) {
                searchField(searchLabel)
                if dense {
                    // The three marks alone at the line's start, the count and Filters at its end
                    // (clemente 22:11Z, the prototype's "Tag icons on their own"). Always a count
                    // slot (empty with no questions), so Filters keeps its place. From xLarge text
                    // the row can't hold the count too, so it takes its own line under them (keyed
                    // to Dynamic Type, never to a measured width).
                    let countBelow = typeSize >= .xLarge
                    filterMenu(lead: AnyView(HStack(spacing: 4) {
                        tagIcons
                        Spacer(minLength: 8)
                        if !countBelow && !lists.questions.isEmpty { countLine(lists) }
                    }))
                    if countBelow && !lists.questions.isEmpty { countLine(lists) }
                } else {
                    toolbarItems
                }
            }
        }
    }

    /// The study-state toggles, then Filters and its chips, in one flow as the web's flex-wrap: a
    /// narrow screen or large text puts them two and one, Filters after Starred. The web's "Your
    /// tags" group has no container here (a layout can't flow a container's children); each toggle
    /// keeps its name and hint.
    private var toolbarItems: some View {
        ToolbarFlow(spacing: isRegularWidth ? 8 : 6) {
            stateToggles
            filterMenu()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ScaledMetric(relativeTo: .footnote) private var toggleIcon: CGFloat = 14

    @ViewBuilder private var stateToggles: some View {
        ForEach(QuestionMeta.TAGS, id: \.id) { option in
            let ui = TagUI.of(option.id)
            let on = view.tags.contains(option.id)
            stateToggle(option.label, hint: ui.hint, on: on, color: Color(ui.color), tint: Color(ui.tint).opacity(ui.tintOpacity)) {
                update { $0.tags = QuestionBank.toggleTag(option.id, in: $0.tags) }
            } icon: {
                ui.icon.image(filled: false)
            }
        }
        stateToggle("Starred", hint: "Your saved questions", on: view.starred, color: .star, tint: Color.star.opacity(0.1)) {
            update { $0.starred.toggle() }
        } icon: {
            Image(icon: StudyMark.star.symbol)
        }
    }

    /// iPhone: Mastered, Weak and Starred as the rows' marks alone, 44 pt toggles in a circle: Icon
    /// Muted when off; on, the mark's colour (the crown and star filled, as on the rows) on the
    /// state's soft tint, drawn inside the same fixed circle so nothing moves or grows on a tap.
    /// Each keeps its name and hint; only colours change.
    @ViewBuilder private var tagIcons: some View {
        ForEach(QuestionMeta.TAGS, id: \.id) { option in
            let ui = TagUI.of(option.id)
            let on = view.tags.contains(option.id)
            tagIcon(option.label, hint: ui.hint, on: on, color: Color(ui.mark), fill: Color(ui.tint).opacity(ui.tintOpacity)) {
                update { $0.tags = QuestionBank.toggleTag(option.id, in: $0.tags) }
            } icon: {
                ui.icon.image(filled: on && ui.filled)
            }
        }
        tagIcon("Starred", hint: "Your saved questions", on: view.starred, color: .markStar, fill: Color.star.opacity(0.1)) {
            update { $0.starred.toggle() }
        } icon: {
            StarMark(on: view.starred, offStyle: AnyShapeStyle(Color.iconMuted))
        }
    }

    /// The marks' 24 pt glyph in the prototype's 44 pt circle, which is also the target (the toggle
    /// draws no padding of its own here), growing with the text as the rows' marks do.
    @ScaledMetric(relativeTo: .title2) private var tagGlyph: CGFloat = 24
    @ScaledMetric(relativeTo: .title2) private var tagBox: CGFloat = 44

    private func tagIcon<Icon: View>(_ label: String, hint: String, on: Bool, color: Color, fill: Color, toggle: @escaping () -> Void, @ViewBuilder icon: () -> Icon) -> some View {
        let image = icon()
        return Toggle(isOn: Binding(get: { on }, set: { _ in
            picks += 1
            toggle()
        })) {
            Label { Text(verbatim: label) } icon: {
                image
                    .font(.system(size: tagGlyph, weight: .regular))
                    .foregroundStyle(on ? color : Color.iconMuted)
                    .frame(width: max(44, tagBox), height: max(44, tagBox))
                    .background(Circle().fill(on ? fill : .clear))
                    .contentShape(Circle())
            }
        }
        // Not the system `.button` style: on, it adds its own padded capsule (44 pt off, 58 on).
        .toggleStyle(ChipToggleStyle())
        .buttonStyle(.borderless)
        .labelStyle(.iconOnly)
        .help(hint)
        // The icon-only label leaves the toggle unnamed in a List row, so it names itself: the
        // filter it is ("Weak"), not the rows' "Mark as weak".
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityIdentifier("questions.filter.\(label.lowercased())")
        .accessibilityHint(Text(verbatim: hint))
    }

    /// A study state as a toggle in the shared outline's box (the web's `stateGroup`,
    /// QuestionBank.tsx:577-583), with the rows' outline marks: Ink on Surface inside a Control
    /// Border rule; on, the state's soft tint with no rule under the state's colour (the design
    /// prototype's `.chip.m-on`). Only its colours change. Its tooltip says what it shows. Its Label is `.chip`: in a List row the automatic
    /// style is the row's (an accent icon in the row's icon column), which shrank these buttons to
    /// their icons with the title hidden.
    private func stateToggle<Icon: View>(_ label: String, hint: String, on: Bool, color: Color, tint: Color, toggle: @escaping () -> Void, @ViewBuilder icon: () -> Icon) -> some View {
        let image = icon()
        return Toggle(isOn: Binding(get: { on }, set: { _ in
            picks += 1
            toggle()
        })) {
            // The web's 14 px icon at a 1.75 stroke, not the label's size and weight.
            Label { Text(verbatim: label) } icon: { image.font(.system(size: toggleIcon, weight: .regular)) }
                .labelStyle(.chip)
                .font(.inter(.medium, size: 12.5, relativeTo: .footnote))
                .contentTransition(.symbolEffect(.replace))
                // Inside the label: the outline sets Ink on it.
                .foregroundStyle(on ? color : Color.ink)
        }
        .toggleStyle(ChipToggleStyle())
        .outlineButton(.box, fill: on ? tint : nil, border: on ? .clear : .controlBorder)
        // Whole words: a state too wide for the room left starts the next line (ToolbarFlow).
        .lineLimit(1)
        .fixedSize()
        .help(hint)
        .accessibilityHint(Text(verbatim: hint))
    }

    private func filterMenu(lead: AnyView? = nil) -> some View {
        typealias Option = FilterControls.FacetOption
        let facets = [
            FilterControls.Facet(
                key: "tiers", label: "Frequency", icon: AnyView(MetaSymbol("flame", size: 16, weight: .regular)),
                options: QuestionBank.tierOptions(depth).map { t in
                    Option(id: t.id.rawValue, label: t.label, icon: AnyView(TierIcon(tier: t.id)))
                },
                selected: view.tiers.map(\.rawValue)),
            FilterControls.Facet(
                key: "difficulties", label: "Difficulty", icon: AnyView(MetaSymbol("lucide.chart-no-axes-column-increasing", size: 16, weight: .regular)),
                options: QuestionMeta.DIFFICULTIES.map { d in
                    Option(id: d.id.rawValue, label: d.label, icon: AnyView(DifficultyIcon(level: d.id)))
                },
                selected: view.difficulties.map(\.rawValue)),
            FilterControls.Facet(
                key: "scores", label: "Score", icon: AnyView(MetaSymbol("lucide.gauge", size: 16, weight: .regular)),
                options: QuestionMeta.SCORE_BANDS.map { b in
                    Option(id: b.id.rawValue, label: b.label, icon: AnyView(ScoreDot(band: b.id)))
                },
                selected: view.scores.map(\.rawValue)),
        ]
        let chips = QuestionBank.menuChips(view, in: content).map { chip in
            FilterControls.FilterChip(key: chip.key, label: chip.label, icon: chipIcon(chip.key)) {
                update { QuestionBank.removing(chip.key, in: &$0) }
            }
        }
        return FilterMenu(
            facets: facets,
            sort: FilterControls.SortMenu(
                options: QuestionMeta.SORTS.map { Option(id: $0.id.rawValue, label: $0.label) },
                value: view.sort.rawValue,
                onChange: { id in update { $0.sort = QuestionMeta.SortId(rawValue: id) ?? .number } }),
            chips: chips,
            onToggle: { key, id in update { QuestionBank.toggling(key, id, in: &$0) } },
            onClear: { router.questionView = QuestionBank.clearAll(view, scope) },
            lead: lead
        )
    }

    private func chipIcon(_ key: String) -> AnyView? {
        if key == "concept" { return AnyView(MetaSymbol("lucide.goal")) }
        // Mirrored, as the Filters menu draws it: Lucide ArrowDownUp has the down arrow first.
        if key == "sort" { return AnyView(Image(icon: "lucide.arrow-down-up")) }
        if let tier = QuestionMeta.ListTier.allCases.first(where: { "tier-\($0.rawValue)" == key }) {
            return AnyView(TierIcon(tier: tier))
        }
        if let band = QuestionMeta.ScoreBand.allCases.first(where: { "score-\($0.rawValue)" == key }) {
            return AnyView(ScoreDot(band: band))
        }
        return Difficulty(rawValue: key).map { AnyView(DifficultyIcon(level: $0)) }
    }

    @FocusState private var searching: Bool
    @ScaledMetric(relativeTo: .footnote) private var searchIcon: CGFloat = 13

    /// iPhone's search, in the page where the web's phone has it (the web's ListSearch): a
    /// magnifier, the field and, with text in it, the clear button; Escape clears. 44 pt tall with
    /// the web's 16 pt phone text; a search field to VoiceOver. A TextField's touch area is its text
    /// line however tall its frame, so a hidden tap layer behind the content, which also draws the
    /// magnifier (a sibling of the field stayed in the tree as an unnamed node, hidden or not),
    /// focuses it from anywhere in the box; nothing sits over the field or the clear button.
    private func searchField(_ label: String) -> some View {
        HStack(spacing: 6) {
            TextField(label, text: Binding(get: { router.questionView.q }, set: { setQuery($0) }),
                      prompt: Text(label).foregroundStyle(Color.searchPlaceholder))
                .textFieldStyle(.plain)
                .focused($searching)
                .font(.inter(.regular, size: 16, relativeTo: .body))
                .foregroundStyle(.ink)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .submitLabel(.search)
                .accessibilityLabel(label)
                .accessibilityAddTraits(.isSearchField)
                .onKeyPress(.escape) {
                    guard !view.q.isEmpty else { return .ignored }
                    setQuery("")
                    return .handled
                }
                .frame(maxWidth: .infinity)
            if !view.q.isEmpty {
                Button { setQuery("") } label: {
                    // The web's plain X, 14 px at a 2 stroke (ListSearch.tsx:33).
                    MetaSymbol("xmark", size: 14, weight: .medium)
                        .foregroundStyle(.searchIcon)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Clear search")
                .transition(.opacity)
            }
        }
        .padding(.leading, 10 + searchIcon + 6)
        .frame(minHeight: 44)
        .background(alignment: .leading) {
            Image(icon: "lucide.search")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.searchIcon)
                .frame(width: searchIcon)
                .padding(.leading, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(.rect)
                .onTapGesture { searching = true }
                .accessibilityHidden(true)
        }
        .background(.surface, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.controlBorder))
        .motion(Motion.reveal, value: view.q.isEmpty)
    }

    // MARK: My questions

    /// "N questions, private to you" with Add question; nothing over the empty state.
    @ViewBuilder private func mineTop(_ count: Int) -> some View {
        if count > 0 {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    mineCount(count)
                    Spacer(minLength: 0)
                    addButton
                }
                VStack(alignment: .leading, spacing: 12) {
                    mineCount(count)
                    addButton
                }
            }
            .padding(.top, 20)
            .padding(.bottom, 20)
        }
    }

    private func mineCount(_ count: Int) -> some View {
        Text(verbatim: QuestionBank.mineLine(count))
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
            .foregroundStyle(.cardBody)
            .rolling(count, reduceMotion: reduceMotion)
    }

    /// The web's primary pill with its plus, its Label `.chip` as in `stateToggle` (it sits in a
    /// List row).
    private var addButton: some View {
        Button { adding = true } label: {
            Label("Add question", icon: "lucide.plus")
                .labelStyle(.chip)
        }
        .pillButton(.primary)
    }

    // MARK: Empty

    /// The web's sentence for what emptied the list (no title or icon, as on the web), with its
    /// Search all questions and Clear filters.
    private func emptyState(_ scope: QuestionBank.Scope) -> some View {
        let empty = QuestionBank.empty(view, scope, progress.state, in: content)
        return ContentUnavailableView {
            EmptyView()
        } description: {
            Text(verbatim: empty.text)
                .font(.inter(.regular, size: 13.5, relativeTo: .subheadline))
                .foregroundStyle(.cardBody)
        } actions: {
            if empty.searchAll {
                emptyAction("Search all questions") { router.questionView = QuestionBank.searchAll(view, scope) }
            }
            if empty.clearFilters {
                emptyAction("Clear filters") { router.questionView = QuestionBank.clearFilters(view, scope, in: content) }
            }
        }
        .frame(maxWidth: 448)
        .modifier(BankColumn(gutter: gutter))
    }

    private func emptyAction(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.inter(.medium, size: 13.5, relativeTo: .subheadline))
                .foregroundStyle(.inkStrong)
                .underline()
                .frame(minHeight: 44)
        }
        .buttonStyle(.borderless)
    }

    // MARK: Changes

    /// A change to the list: it replaces the list state (no push), keeping the view and its topic.
    private func update(_ patch: (inout QuestionView) -> Void) {
        router.questionView = QuestionBank.updated(view, scope, patch)
    }

    private func setQuery(_ q: String) {
        let next = QuestionBank.search(view, scope, q, searchedFrom: searchedFrom)
        searchedFrom = next.searchedFrom
        router.questionView = next.view
    }

    private func setChapter(_ topic: String) {
        searchedFrom = nil
        update { $0.topic = topic }
    }

    private var rule: some View {
        Rectangle().fill(.cardBorder).frame(height: 1).accessibilityHidden(true)
    }
}

// MARK: - Pieces

/// Which rows are on screen. A plain reference, so rows coming and going don't redraw the page.
private final class VisibleRows {
    var ids: Set<String> = []
}

/// The search text of each bank question, worked out once (the web caches it too). Own questions
/// are read fresh, since the student can edit them.
private final class SearchTexts {
    private var texts: [String: String] = [:]

    func text(_ x: Question) -> String {
        if Progress.isOwn(x) { return Questions.searchText(x) }
        if let text = texts[x.id] { return text }
        let text = Questions.searchText(x)
        texts[x.id] = text
        return text
    }
}

/// The system search field in the toolbar (iPad, Mac), on the views that search; none elsewhere.
private struct ToolbarSearch: ViewModifier {
    let enabled: Bool
    let prompt: String
    let text: Binding<String>

    func body(content: Content) -> some View {
        if enabled {
            content.searchable(text: text, placement: .toolbar, prompt: Text(verbatim: prompt))
        } else {
            content
        }
    }
}

/// The toolbar's items left to right, wrapping onto new lines, each line centered vertically (the
/// web's `flex-wrap items-center`; SwiftUI has no wrapping layout). Each takes its own width, the
/// next line when that doesn't fit beside the others, and the line's when it is wider (large text).
/// The last item (Filters with its chips) takes the rest of its line, so its chips flow beside it;
/// the Filters button keeps its own width, so where it doesn't fit there the menu starts the next
/// line.
private struct ToolbarFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, arrange(bounds.width, subviews).frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var lines: [[Int]] = [[]]
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, widest: CGFloat = 0
        for (i, view) in subviews.enumerated() {
            let last = i == subviews.count - 1
            func measure(_ room: CGFloat) -> CGSize {
                let proposal = ProposedViewSize(width: room.isFinite ? room : nil, height: nil)
                if last { return view.sizeThatFits(proposal) }
                let ideal = view.sizeThatFits(.unspecified)
                return ideal.width > room ? view.sizeThatFits(proposal) : ideal
            }
            // Beside others an item is measured at its own width, so it wraps rather than squeezes.
            var size = measure(x > 0 && !last ? .infinity : width - x)
            if x > 0 && x + size.width > width + 0.5 {
                y += lineHeight + spacing
                x = 0
                lineHeight = 0
                lines.append([])
                size = measure(width)
            }
            frames.append(CGRect(x: x, y: y, width: size.width, height: size.height))
            lines[lines.count - 1].append(i)
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
            widest = max(widest, x - spacing)
        }
        // `items-center`: each item centered on its line.
        for line in lines {
            let height = line.map { frames[$0].height }.max() ?? 0
            for i in line { frames[i].origin.y += (height - frames[i].height) / 2 }
        }
        let bottom = frames.map(\.maxY).max() ?? 0
        return (frames, CGSize(width: width.isFinite ? width : widest, height: bottom))
    }
}

/// A toggle drawn as a plain button in the surrounding button style (the shared outline), with
/// the toggle trait and its on state added so VoiceOver and UI tests still read a toggle (a Button
/// alone reads as a plain button). The system's `.button` toggle style adds its own selected
/// capsule around that outline, so an on state showed two surfaces.
private struct ChipToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: { configuration.label }
            .accessibilityAddTraits(configuration.isOn ? [.isToggle, .isSelected] : .isToggle)
    }
}

/// One list row in the web's page column: `max-w-[1120px]` centered inside the gutter, on the page
/// color, with no system insets or separators (the rules are drawn by hand).
private struct BankColumn: ViewModifier {
    let gutter: CGFloat

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: 1120)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, gutter)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.page)
            .listRowSeparator(.hidden)
            .listSectionSeparator(.hidden)
    }
}

private extension View {
    /// A count that rolls to its new number, or fades with Reduce Motion.
    func rolling(_ value: Int, reduceMotion: Bool) -> some View {
        contentTransition(reduceMotion ? .opacity : .numericText(value: Double(value)))
            .motion(Motion.control, value: value)
    }
}

#Preview {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    NavigationStack {
        QuestionBankView()
    }
    .environment(\.content, catalog)
    .environment(ProgressStore(fileURL: nil))
    .environment(RoleStore(defaults: nil))
    .environment(LearnerStore(defaults: nil))
    .environment(GoalsStore(defaults: nil))
    .environment(AppearanceStore(defaults: nil))
    .environment(Router())
}
