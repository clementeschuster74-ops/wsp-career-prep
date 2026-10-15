import SwiftUI

// src/components/questions/QuestionBank.tsx: the Questions destination's root (the shell owns the
// NavigationStack and its `.navigationDestination`). The title and the role everything here is
// tailored to, the view tabs (Your list, All questions, My questions, Sets, Paper LBO), then the
// tab's content: Your list and All questions with their topic chips, search, the Mastered, Weak and
// Starred toggles, the Filters menu and its chips, and the questions as one continuous list with
// their count at the top (no pages or page size, Q-29); My questions with Add question; Sets
// (StudySetsView); Paper LBO (PaperLboView). Everything the list shows lives in
// `router.questionView`, as the web keeps it in the URL: a filter, search, sort or topic change
// replaces it (no push) and takes the list back to its top (Q-95). Opening a question (a row's
// Open) pushes `.question(number:list:)` with the list it steps through (QuestionRow does the push);
// coming back finds the list where it was, even if this root was re-created meanwhile (Q-28: the
// top row is kept per window in SceneStorage as the list scrolls). The rules are `enum QuestionBank` below, pinned to
// the web's rendered page by QuestionBankTests (Apple/scripts/goldens/question-bank.goldens.tsx).
//
// iPhone (the web at 375 px, shots mobile/*/20-questions, 22-questions-mine, 24-paper-lbo), what
// moved and why:
// - The h1 "Questions" with its icon becomes the navigation bar's large title (the system bar
//   replaces the web's phone top bar); "Preparing for [role]" stays on its own line under it, as
//   the web's phone header has it.
// - The search box stays where the web's phone has it: the toolbar's first item, full width under
//   the Topic select ("Search your list" / "Search all questions"), 44 pt tall with 16 pt text,
//   scrolling with the page, with the web's × clear button inside it. It is the list's filter
//   field, part of the page, so it isn't the navigation bar's `.searchable` drawer, which sat above
//   "Preparing for" and made the header jump between the tabs that have it and those that don't
//   (senior review, finding 9). Mastered, Weak, Starred and Filters follow on the next line,
//   wrapping as the web's do, and the Filters chips after them.
// - The view tabs keep the web's short labels (All, Mine) up to 480 pt wide, and its ≤360 pt
//   13 pt labels with 8 pt gaps, and stay on one line, scrolling sideways if they ever don't fit
//   (web fix: at 375 px the web wraps Paper LBO onto a second line). The topic chips are
//   ChapterTabs' phone "Topic" select, as on the web.
// - The empty state's "Search all questions" and "Clear filters" sit on their own line under the
//   message as 44 pt text buttons instead of running inline in the sentence (SwiftUI text can't
//   hold focusable buttons inline; the web's are 44 px buttons inside the line).
// - Paper LBO is pushed (Route.paperLbo, as the /paper-lbo link opens it), so the bar gets a back
//   button to the list; its header and tabs scroll with the tool, as on the web.
// Nothing else moved: the rows (QuestionRow's phone row), their order and the copy are the web's.
// The "N questions" line over the list stands in for the web's pager on every device (Q-29, the
// owner's one continuous list).
// iPad and Mac (the web at Laptop L): the web's page in its 1120 pt column: the h1 with the role
// picker at the right, the underline tabs with full labels, topic chips, then the search box
// (200 to 340 pt: it gives up width before anything wraps, as the web's `flex: 1 1 200px` does),
// the toggles and Filters on one line; no navigation bar on iPad's root. The view tabs and topic
// chips take the web's roving arrow keys (Home, End); every control shows the web's focus ring.
//
// Native touches:
// - The system navigation bar's large title on iPhone, and the shell's Liquid Glass tab bar.
// - The view tabs' underline slides to the selected tab (`matchedGeometryEffect`), as the web's
//   sliding indicator does; ChapterTabs' selected chip slides the same way. With Reduce Motion
//   both just change, as on the web.
// - The questions count, My questions' count and the topic counts roll to a new number
//   (`.contentTransition(.numericText())`; a fade with Reduce Motion).
// - A selection tick (`.sensoryFeedback(.selection)`) on a view tab and a study-state toggle.
// - Pointer hover on iPad (`.hoverEffect`) and the Mac; re-selecting Questions scrolls back to
//   the top (LastPlace).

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
        let tab: ViewTab = view.set != nil ? .sets : view.mine ? .mine : view.yours ? .yours : .all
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

    /// Where a view tab goes (Paper LBO is its own screen, nil here): Your list fresh; All questions
    /// keeps the search, filters and sort on the current topic; My questions; the list of sets.
    static func tabView(_ tab: ViewTab, _ view: QuestionView, _ scope: Scope) -> QuestionView? {
        switch tab {
        case .yours:
            return QuestionView(yours: true)
        case .all:
            var next = view
            next.yours = false
            next.mine = false
            next.topic = scope.chapter
            next.set = nil
            return next
        case .mine:
            return QuestionView(yours: false, mine: true)
        case .sets:
            return QuestionView(yours: false, set: "")
        case .lbo:
            return nil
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

    /// The toolbar's search box on iPad and Mac: 200 pt when its line is laid out (the web's
    /// `flex-basis`), then growing into what's left of the line, up to 340 pt.
    static let searchBasis: CGFloat = 200
    static let searchMax: CGFloat = 340

    /// The search box's width with `leftover` points free on its line.
    static func searchWidth(leftover: CGFloat) -> CGFloat {
        min(searchMax, searchBasis + max(0, leftover))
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
    /// The Paper LBO tab, which the shell shows for `Route.paperLbo` (the /paper-lbo link).
    let paperLbo: Bool

    init(paperLbo: Bool = false) {
        self.paperLbo = paperLbo
    }

    @Environment(Router.self) private var router
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roleStore
    @Environment(\.content) private var content
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The one row whose answer is open (the web's `quickId`).
    @State private var quickId: String?
    @State private var adding = false
    /// Your list's topic before a search started (the web's `searchedFrom` ref).
    @State private var searchedFrom: String?
    @State private var width: CGFloat = 0
    @State private var visible = VisibleRows()
    @State private var haystacks = SearchTexts()
    @State private var restored = false
    /// The list's top row as last scrolled (empty at the list's top), per window, so a re-created
    /// list (a size change, the shell rebuilt) comes back to the same place (Q-28).
    @SceneStorage("questionBank.top") private var savedTop = ""
    @Namespace private var underline
    @FocusState private var searchFocused: Bool
    /// The view tab with keyboard focus, and the one the arrow keys moved to (the web's roving tabs).
    @FocusState private var tabFocus: QuestionBank.ViewTab?
    @State private var tabRoving: QuestionBank.ViewTab?

    private var view: QuestionView { router.questionView }
    private var role: String { roleStore.role }
    private var depth: String { roleStore.depth }
    private var scope: QuestionBank.Scope { QuestionBank.scope(view, role, depth, in: content) }
    /// The web's `--workspace-gutter`: 12 pt on phones, clamp(28, 3.5vw, 64) wider.
    private var gutter: CGFloat { isRegularWidth ? min(max(28, width * 0.035), 64) : 12 }

    var body: some View {
        Group {
            if paperLbo {
                lboPage
            } else if view.set != nil {
                StudySetsView(view: Binding(get: { router.questionView }, set: { router.questionView = $0 })) {
                    header(.sets)
                }
            } else {
                listPage
            }
        }
        .background(.page)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .navigationTitle("Questions")
        #if os(iOS)
        .navigationBarTitleDisplayMode(isRegularWidth ? .inline : .large)
        // iPad shows the web's own header, as at Laptop L; a pushed question gets its bar back.
        .toolbar(isRegularWidth ? .hidden : .automatic, for: .navigationBar)
        #endif
        .sheet(isPresented: $adding) {
            MyQuestionSheet().presentationSizing(.form)
        }
    }

    // MARK: Header

    /// The title, the role, and the view tabs, over every view.
    private func header(_ selected: QuestionBank.ViewTab) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if isRegularWidth {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 24) {
                        title
                        Spacer(minLength: 0)
                        RolePicker()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        title
                        RolePicker()
                    }
                }
            } else {
                roleLine
            }
            viewTabs(selected)
                .padding(.top, isRegularWidth ? 32 : 16)
        }
        .padding(.top, isRegularWidth ? 47 : 4)
    }

    private var title: some View {
        HStack(spacing: 12) {
            Image(systemName: "books.vertical")
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(.brand)
                .frame(width: 25, height: 25)
                .accessibilityHidden(true)
            Text("Questions")
                .textStyle(.headline)
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// The phone header's "Preparing for [role]", on its own line under the bar's title
    /// (`.question-bank-header .role-picker`: one line, the select taking the rest).
    private var roleLine: some View {
        RolePicker(.field)
    }

    /// The web's underline tabs; the underline slides to the selected one (none with Reduce Motion).
    /// Only the selected tab (or the one the arrows reached) is a Tab stop; the arrow keys, Home and
    /// End move focus along the tabs, wrapping, without selecting (the web's `rovingTabs`).
    private func viewTabs(_ selected: QuestionBank.ViewTab) -> some View {
        let tabs = QuestionBank.ViewTab.allCases
        // The web's breakpoints by width: short labels ≤480 px, 13 px labels 8 px apart ≤360 px.
        let narrow = width > 0 ? width <= 480 : !isRegularWidth
        let small = width > 0 && width <= 360
        let stop = tabRoving ?? selected
        let row = HStack(spacing: small ? 8 : 24) {
            ForEach(tabs) { tab in
                ViewTabButton(
                    label: tab.label,
                    shown: narrow ? tab.short ?? tab.label : tab.label,
                    on: tab == selected,
                    small: small,
                    underline: underline
                ) { press(tab, selected) }
                .focusable(tab == stop || tab == tabFocus, interactions: .activate)
                .focused($tabFocus, equals: tab)
                .focusEffectDisabled()
            }
        }
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .home, .end]) { key in
            let step: ChapterTabRules.Step = switch key.key {
            case .rightArrow, .downArrow: .next
            case .leftArrow, .upArrow: .previous
            case .home: .first
            default: .last
            }
            guard let focused = tabFocus, let i = tabs.firstIndex(of: focused),
                  let to = ChapterTabRules.move(from: i, step, count: tabs.count) else { return .ignored }
            if tabs[to] == tabRoving { tabFocus = tabs[to] } else { tabRoving = tabs[to] }
            return .handled
        }
        .onChange(of: tabRoving) { _, target in
            if let target { tabFocus = target }
        }
        .onChange(of: tabFocus) { _, now in
            if now == nil { tabRoving = nil }
        }
        .animation(reduceMotion ? nil : Motion.reveal, value: selected)
        .sensoryFeedback(.selection, trigger: selected)
        // One line, scrolling sideways only if it can't fit (the web wraps Paper LBO at 375 px).
        // Unclipped, so a focused tab's ring shows whole.
        return ScrollView(.horizontal, showsIndicators: false) { row }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollClipDisabled()
        .frame(maxWidth: .infinity, alignment: .leading)
        // The hairline under the tabs; the selected tab's underline covers it (`-mb-px`).
        .background(alignment: .bottom) { rule }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Questions")
    }

    private func press(_ tab: QuestionBank.ViewTab, _ selected: QuestionBank.ViewTab) {
        guard QuestionBank.tabActs(tab, selected: selected, view) else { return }
        guard let next = QuestionBank.tabView(tab, view, scope) else {
            router.open(.paperLbo)
            return
        }
        // From the Paper LBO screen, back to the list under it.
        if paperLbo { router.select(.questions) }
        router.questionView = next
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
                    header(lists.scope.tab)
                    if lists.scope.tab == .mine {
                        mineTop(lists.own.count)
                    } else {
                        topics(lists)
                            .padding(.top, isRegularWidth ? 20 : 16)
                        toolbar
                            .padding(.top, isRegularWidth ? 16 : 12)
                        if !lists.questions.isEmpty {
                            Text(verbatim: QuestionBank.countLabel(lists.questions.count))
                                .font(bankFont(12.5, relativeTo: .footnote))
                                .monospacedDigit()
                                .foregroundStyle(.cardBody)
                                .rolling(lists.questions.count, reduceMotion: reduceMotion)
                                .padding(.top, 4)
                        }
                    }
                }
                // The toolbar's `pb-4` (`pb-3` on phones), then Your list's `mt-5` over its rows
                // (All questions' sections bring their own, an empty list its `mt-12`).
                .padding(.bottom, headerBottom(lists))
                .buttonStyle(.plain)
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
                EmptyListView(
                    title: "No questions of your own yet",
                    text: "Add ones from your interviews or notes. They work like the bank’s: reveal the answer, drill it with the Coach, mark it and leave notes."
                ) { addButton(14, padding: 20) }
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
                    .font(bankFont(13, relativeTo: .footnote))
                    .foregroundStyle(.cardBody)
            }
            if group.alsoIn {
                Text("Also in other topics")
                    .font(bankFont(12, .medium, relativeTo: .caption))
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
            .font(bankFont(15, .semibold, relativeTo: .subheadline))
            // `.app-workspace h2`: -0.015em.
            .tracking(-0.225)
            .foregroundStyle(.inkStrong)
            .accessibilityAddTraits(.isHeader)
        Spacer(minLength: 0)
        Text(verbatim: QuestionBank.countLabel(group.questions.count))
            .font(bankFont(11.5, relativeTo: .caption))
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

    /// Search, the study states, then one Filters menu with what's on as chips. On iPhone the search
    /// takes the full width with the rest on the lines under it (`max-[700px]:w-full`, `gap-1.5`).
    @ViewBuilder private var toolbar: some View {
        let label = scope.yours ? "Search your list" : "Search all questions"
        if isRegularWidth {
            toolbarItems(search: label)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                searchField(label)
                toolbarItems(search: nil)
            }
        }
    }

    /// The toolbar's flowing items, led by the search box when `search` (its label) is given.
    private func toolbarItems(search: String?) -> some View {
        let compact = !isRegularWidth
        return ToolbarFlow(spacing: compact ? 6 : 8, flexibleFirst: search != nil) {
            if let search {
                searchField(search).frame(minWidth: QuestionBank.searchBasis, maxWidth: QuestionBank.searchMax)
            }
            ForEach(QuestionMeta.TAGS, id: \.id) { option in
                tagToggle(option.id, label: option.label)
            }
            StateToggle(
                label: "Starred",
                hint: "Your saved questions",
                on: view.starred,
                color: .star,
                tint: Color.star.opacity(0.1),
                compact: compact
            ) {
                MarkIcon(.star, size: 14, filled: view.starred)
            } action: {
                update { $0.starred.toggle() }
            }
            filterMenu
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tagToggle(_ tag: QuestionMeta.Tag, label: String) -> some View {
        let ui = TagUI.of(tag)
        let on = view.tags.contains(tag)
        return StateToggle(
            label: label,
            hint: ui.hint,
            on: on,
            color: Color(ui.color),
            tint: Color(ui.tint).opacity(ui.tintOpacity),
            compact: !isRegularWidth
        ) {
            MarkIcon(ui.icon, size: 14, filled: on && ui.filled)
        } action: {
            update { $0.tags = QuestionBank.toggleTag(tag, in: $0.tags) }
        }
    }

    private var filterMenu: some View {
        typealias Option = FilterControls.FacetOption
        let facets = [
            FilterControls.Facet(
                key: "tiers", label: "Frequency", icon: AnyView(Image(systemName: "flame")),
                options: QuestionBank.tierOptions(depth).map { t in
                    Option(id: t.id.rawValue, label: t.label, icon: AnyView(TierIcon(tier: t.id)))
                },
                selected: view.tiers.map(\.rawValue)),
            FilterControls.Facet(
                key: "difficulties", label: "Difficulty", icon: AnyView(Image(systemName: "chart.bar")),
                options: QuestionMeta.DIFFICULTIES.map { d in
                    Option(id: d.id.rawValue, label: d.label, icon: AnyView(DifficultyIcon(level: d.id)))
                },
                selected: view.difficulties.map(\.rawValue)),
            FilterControls.Facet(
                key: "scores", label: "Score", icon: AnyView(Image(systemName: "gauge.with.dots.needle.33percent")),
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
            onClear: { router.questionView = QuestionBank.clearAll(view, scope) }
        )
    }

    private func chipIcon(_ key: String) -> AnyView? {
        if key == "concept" { return AnyView(Image(systemName: "scope")) }
        // Mirrored, as the Filters menu draws it: Lucide ArrowDownUp has the down arrow first.
        if key == "sort" { return AnyView(Image(systemName: "arrow.up.arrow.down").scaleEffect(x: -1, y: 1)) }
        if let tier = QuestionMeta.ListTier.allCases.first(where: { "tier-\($0.rawValue)" == key }) {
            return AnyView(TierIcon(tier: tier))
        }
        if let band = QuestionMeta.ScoreBand.allCases.first(where: { "score-\($0.rawValue)" == key }) {
            return AnyView(ScoreDot(band: band))
        }
        return Difficulty(rawValue: key).map { AnyView(DifficultyIcon(level: $0)) }
    }

    /// The web's ListSearch: a magnifier, the field and, with text in it, Clear search; Escape clears.
    /// 16 pt text on iPhone (the web's phone inputs), 13 pt wider; the focus ring rings the whole box.
    private func searchField(_ label: String) -> some View {
        let compact = !isRegularWidth
        return HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.searchIcon)
                .accessibilityHidden(true)
            TextField(label, text: Binding(get: { router.questionView.q }, set: { setQuery($0) }),
                      prompt: Text(label).foregroundStyle(Color.searchPlaceholder))
                .textFieldStyle(.plain)
                .font(bankFont(compact ? 16 : 13, relativeTo: compact ? .body : .footnote))
                .foregroundStyle(.ink)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .submitLabel(.search)
                .accessibilityLabel(label)
                .focused($searchFocused)
                .focusEffectDisabled()
                .onKeyPress(.escape) {
                    guard !view.q.isEmpty else { return .ignored }
                    setQuery("")
                    return .handled
                }
                .frame(maxWidth: .infinity, minHeight: fieldHeight)
            if !view.q.isEmpty {
                Button { setQuery("") } label: {
                    // The web's × (lucide X, size-3.5) at every size.
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(ClearSearchStyle(height: fieldHeight))
                .focusEffectDisabled()
                .accessibilityLabel("Clear search")
                // `enter-pop`: in from 0.92 with a fade (only the fade with Reduce Motion); it
                // goes at once, as the web's does.
                .transition(.asymmetric(
                    insertion: reduceMotion ? .opacity : .scale(scale: 0.92).combined(with: .opacity),
                    removal: .identity
                ))
            }
        }
        .padding(.leading, 10)
        .background(.surface, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.controlBorder))
        .focusRing(searchFocused, cornerRadius: 8)
        .motion(Motion.reveal, value: view.q.isEmpty)
    }

    private var fieldHeight: CGFloat {
        #if os(macOS)
        38
        #else
        44
        #endif
    }

    // MARK: My questions

    /// "N questions, private to you" with Add question; nothing over the empty state.
    @ViewBuilder private func mineTop(_ count: Int) -> some View {
        if count > 0 {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    mineCount(count)
                    Spacer(minLength: 0)
                    addButton(13.5, padding: 16)
                }
                VStack(alignment: .leading, spacing: 12) {
                    mineCount(count)
                    addButton(13.5, padding: 16)
                }
            }
            .padding(.top, 20)
            .padding(.bottom, 20)
        }
    }

    private func mineCount(_ count: Int) -> some View {
        Text(verbatim: QuestionBank.mineLine(count))
            .font(bankFont(13, relativeTo: .footnote))
            .foregroundStyle(.cardBody)
            .rolling(count, reduceMotion: reduceMotion)
    }

    /// The primary pill at the web's `min-h-11` (44 pt on the Mac too), with its own text size and
    /// side padding: 13.5 pt and 16 pt over the list, 14 pt and 20 pt in the empty state.
    private func addButton(_ size: CGFloat, padding: CGFloat) -> some View {
        Button { adding = true } label: {
            SwiftUI.Label("Add question", systemImage: "plus")
                .font(bankFont(size, .medium, relativeTo: .subheadline))
                // The pill's own 14 pt sides and 6 pt top and bottom, made up to the web's.
                .padding(.horizontal, padding - 14)
                .frame(minHeight: 32)
        }
        .buttonStyle(.primary)
    }

    // MARK: Empty

    private func emptyState(_ scope: QuestionBank.Scope) -> some View {
        let empty = QuestionBank.empty(view, scope, progress.state, in: content)
        return VStack(spacing: 4) {
            Text(verbatim: empty.text)
                .font(bankFont(13.5, relativeTo: .subheadline))
                .foregroundStyle(.cardBody)
                // `leading-normal`: 1.5 × 13.5 pt.
                .lineSpacing(4)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) { emptyActions(empty, scope, separated: true) }
                VStack(spacing: 0) { emptyActions(empty, scope, separated: false) }
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 448)
        .frame(maxWidth: .infinity)
        .padding(.top, 48)
        .modifier(BankColumn(gutter: gutter))
    }

    @ViewBuilder private func emptyActions(_ empty: QuestionBank.Empty, _ scope: QuestionBank.Scope, separated: Bool) -> some View {
        if empty.searchAll {
            linkButton("Search all questions") { router.questionView = QuestionBank.searchAll(view, scope) }
        }
        if separated && empty.searchAll && empty.clearFilters {
            Text(verbatim: "·").foregroundStyle(.cardBody).accessibilityHidden(true)
        }
        if empty.clearFilters {
            linkButton("Clear filters") { router.questionView = QuestionBank.clearFilters(view, scope, in: content) }
        }
    }

    private func linkButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(bankFont(13.5, .medium, relativeTo: .subheadline))
                .foregroundStyle(.inkStrong)
                .underline()
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(RingStyle(cornerRadius: 0))
        .focusEffectDisabled()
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

/// One view tab (`viewTab`): medium 14 (13 at ≤360 pt), Ink Strong when selected, Muted otherwise
/// (Ink Strong under the pointer), its text in the top 29 pt (30 on touch) over the `pb-[14px]`,
/// and the 2 pt Bankers' Green underline that slides between tabs along its bottom: 43 pt tall, 44
/// on touch, where it's also at least 44 pt wide (the web's touch rule).
private struct ViewTabButton: View {
    let label: String
    let shown: String
    let on: Bool
    let small: Bool
    let underline: Namespace.ID
    let action: () -> Void

    @State private var hovering = false

    private var touch: Bool {
        #if os(macOS)
        false
        #else
        true
        #endif
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Text(verbatim: shown)
                    .font(bankFont(small ? 13 : 14, .medium, relativeTo: .subheadline))
                    .foregroundStyle(on || hovering ? Color.inkStrong : .muted)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: touch ? 44 : nil, minHeight: touch ? 30 : 29)
                Color.clear.frame(height: 12)
                ZStack {
                    Color.clear.frame(height: 2)
                    if on {
                        Rectangle().fill(.brand).frame(height: 2)
                            .matchedGeometryEffect(id: "underline", in: underline)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RingStyle(cornerRadius: 0))
        .onHover { hovering = $0 }
        .motion(Motion.feedback, value: hovering)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
    }
}

/// A study-state toggle in its bordered group (Mastered, Weak, Starred): colored with a tint when
/// on, ink otherwise with the row hover; its tooltip says what it shows.
private struct StateToggle<Icon: View>: View {
    let label: String
    let hint: String
    let on: Bool
    let color: Color
    let tint: Color
    let compact: Bool
    @ViewBuilder let icon: () -> Icon
    let action: () -> Void

    @State private var hovering = false

    /// 44 pt on iPhone (the web's touch rule, no group padding); on iPad 38 pt in a 3 pt group,
    /// 44 pt in all, and its hit area takes the group's padding too; the web's 30 pt on the Mac.
    private var height: CGFloat {
        #if os(macOS)
        30
        #else
        compact ? 44 : 38
        #endif
    }

    /// The group's `p-[3px]` inside its 1 pt border (`p-0` on phones). The border is drawn inside
    /// the group here, so the Mac adds it to the padding to keep the web's 38 pt group.
    private var groupPadding: CGFloat {
        #if os(macOS)
        4
        #else
        compact ? 0 : 3
        #endif
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                icon()
                Text(verbatim: label)
                    .font(bankFont(12.5, .medium, relativeTo: .footnote))
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, compact ? 8 : 10)
            .frame(minHeight: height)
            .foregroundStyle(on ? color : hovering ? Color.inkStrong : .ink)
            .background(on ? tint : hovering ? Color.row : .clear, in: RoundedRectangle(cornerRadius: 6))
            #if os(iOS)
            .contentShape(Rectangle().inset(by: -groupPadding))
            #else
            .contentShape(Rectangle())
            #endif
        }
        .buttonStyle(RingStyle(cornerRadius: 6))
        .focusEffectDisabled()
        .onHover { hovering = $0 }
        .motion(Motion.feedback, value: hovering)
        .padding(groupPadding)
        .background(.surface, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.controlBorder))
        .help(hint)
        .accessibilityHint(Text(verbatim: hint))
        .accessibilityAddTraits(on ? [.isToggle, .isSelected] : .isToggle)
        .sensoryFeedback(.selection, trigger: on)
    }
}

/// A button drawn by its label alone (no press dimming, as on the web), with DESIGN.md's focus
/// ring around it when it has keyboard focus.
private struct RingStyle: ButtonStyle {
    let cornerRadius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        RingFace(label: configuration.label, cornerRadius: cornerRadius)
    }
}

private struct RingFace<Label: View>: View {
    let label: Label
    let cornerRadius: CGFloat
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        label.focusRing(isFocused, cornerRadius: cornerRadius)
    }
}

/// The search box's clear button: 28 pt with a rounded Row hover (`size-7`, `mr-1` on the Mac), a
/// 44 pt target on touch.
private struct ClearSearchStyle: ButtonStyle {
    let height: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        ClearSearchFace(label: configuration.label, height: height)
    }
}

private struct ClearSearchFace<Label: View>: View {
    let label: Label
    let height: CGFloat
    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    var body: some View {
        label
            .foregroundStyle(hovering ? Color.inkStrong : .searchIcon)
            .frame(width: 28, height: 28)
            .background(hovering ? Color.row : .clear, in: RoundedRectangle(cornerRadius: 4))
            .focusRing(isFocused, cornerRadius: 4)
            .motion(Motion.feedback, value: hovering)
            .onHover { hovering = $0 }
            #if os(macOS)
            .padding(.trailing, 4)
            .frame(height: height)
            #else
            .frame(width: 44, height: height)
            #endif
            .contentShape(Rectangle())
    }
}

/// The toolbar's items left to right, wrapping onto new lines, each line centered vertically. The
/// last item (Filters with its chips) takes the rest of its line, so its chips flow beside it. With
/// `flexibleFirst` (iPad and Mac), the first item, the search box, is laid out at its 200 pt basis
/// and then grows into what's left of its line, up to 340 pt (the web's `flex: 1 1 200px`).
private struct ToolbarFlow: Layout {
    var spacing: CGFloat
    var flexibleFirst = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, arrange(bounds.width, subviews).frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        guard flexibleFirst, width.isFinite, !subviews.isEmpty else {
            let plain = lay(width, subviews, first: nil)
            return (plain.frames, plain.size)
        }
        // The first line's right edge with the search at its basis; what's left of it goes to the search.
        let basis = lay(width, subviews, first: QuestionBank.searchBasis)
        let line = basis.lines.first ?? []
        let right = line.map { basis.frames[$0].maxX }.max() ?? 0
        let grown = lay(width, subviews, first: QuestionBank.searchWidth(leftover: width - right))
        return (grown.frames, grown.size)
    }

    /// The items in lines, the first one proposed `first` wide when given.
    private func lay(_ width: CGFloat, _ subviews: Subviews, first: CGFloat?) -> (frames: [CGRect], size: CGSize, lines: [[Int]]) {
        var frames: [CGRect] = []
        var lines: [[Int]] = [[]]
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, widest: CGFloat = 0
        for (i, view) in subviews.enumerated() {
            let last = i == subviews.count - 1
            func measure(_ room: CGFloat) -> CGSize {
                if i == 0, let first { return view.sizeThatFits(ProposedViewSize(width: first, height: nil)) }
                let proposal = ProposedViewSize(width: room.isFinite ? room : nil, height: nil)
                if last { return view.sizeThatFits(proposal) }
                let ideal = view.sizeThatFits(.unspecified)
                return ideal.width > room ? view.sizeThatFits(proposal) : ideal
            }
            var size = measure(width - x)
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
        return (frames, CGSize(width: width.isFinite ? width : widest, height: bottom), lines)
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
    /// DESIGN.md's focus ring: 2 pt Progress Green, 3 pt outside the control, never animated.
    func focusRing(_ on: Bool, cornerRadius: CGFloat) -> some View {
        overlay {
            if on {
                RoundedRectangle(cornerRadius: cornerRadius == 0 ? 0 : cornerRadius + 5)
                    .strokeBorder(.focus, lineWidth: 2)
                    .padding(-5)
                    .allowsHitTesting(false)
            }
        }
    }

    /// A count that rolls to its new number, or fades with Reduce Motion.
    func rolling(_ value: Int, reduceMotion: Bool) -> some View {
        contentTransition(reduceMotion ? .opacity : .numericText(value: Double(value)))
            .motion(Motion.control, value: value)
    }
}

/// Inter at an exact web size, scaling with Dynamic Type.
private func bankFont(_ size: CGFloat, _ weight: TextStyle.Weight = .regular, relativeTo style: Font.TextStyle) -> Font {
    .custom(weight.postScriptName, size: size, relativeTo: style)
}

#Preview {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    NavigationStack {
        QuestionBankView()
    }
    .environment(\.content, catalog)
    .environment(ProgressStore(fileURL: nil))
    .environment(RoleStore(defaults: nil))
    .environment(Router())
}
