import SwiftUI

// src/components/questions/QuestionBank.tsx: the Questions destination's root (the shell owns the
// NavigationStack and its `.navigationDestination`). The view tabs in the web's order (All
// questions, My questions, Sets, Paper LBO, Brain Teasers), then the tab's content: All questions
// (where a bare /questions opens) with its topic row, search, the Mastered, Weak and Starred
// toggles, the Filters menu and its chips, and the questions as one continuous list with their
// count at the top (no pages or page size, Q-29), the questions outside the role hidden behind
// "Show them"; My questions with Add question; Sets (StudySetsView, each set pushed as
// StudySetScreen); Paper LBO (PaperLboView); Brain Teasers (TeasersTab). Everything the
// list shows lives in `router.questionView`, as the web keeps it in the URL: a filter, search, sort
// or topic change replaces it (no push) and takes the list back to its top (Q-95). Opening a
// question (a row's Open) pushes `.question(number:list:)` with the list it steps through
// (QuestionRow does the push); coming back finds the list where it was, even if this root was
// re-created meanwhile (Q-28: the top row is kept per window in SceneStorage as the list scrolls).
// The Drills tab (and Redo Shaky, extra practice) is removed, as on the web (owner, 2026-10-22).
// A sealed drill (a question with `set` and `from`) is the question page alone (QuestionDetailView).
// The rules are `enum QuestionBank` below, pinned to the web's rendered page by QuestionBankTests
// (Apple/scripts/goldens/question-bank.goldens.tsx).
//
// Built from SwiftUI's own controls, styled to the web: the view tabs are a segmented Picker (short
// names on phones so the five fit at 320 pt, a select menu where they still don't: accessibility
// sizes), the study states are button-style Toggles tinted in their colours when on, the empty
// states are ContentUnavailableView with the web's copy, and the list is a plain List. Layout,
// order, copy and colours stay the web's.
//
// iPhone (the web at 375 px, shots mobile/*/20-questions, 22-questions-mine, 24-paper-lbo), what
// moved and why:
// - The h1 "Questions" is the bar's large title beside the profile chip, as Explore's (2026-11-11;
//   it was hidden from 2026-10-16), the view tabs pinned under it. "Preparing for [role]"
//   is set in Profile and settings, not on this page (clemente, 2026-10-15).
// - The search box stays where the web's phone has it: full width under the Topic select, 44 pt
//   tall with 16 pt text, scrolling with the page, with the web's × clear button inside it. It is
//   the list's filter field, so it isn't the bar's `.searchable` drawer, which sat above the view
//   tabs and made the header jump between the tabs that have it and those that don't (senior
//   review, finding 9). Under the Topic select: Mastered, Weak and Starred as the rows' marks alone
//   (22:11Z) with the count and Filters at the line's end, then the Filters chips (accessibility
//   sizes keep the stacked web layout): system toggles and buttons in the shared outline's boxes
//   (`outlineButton`) and Tab capsules, 44 pt on touch screens.
// - The topics are ChapterTabs' phone "Topic" select, as on the web's phones; iPad and Mac show
//   them as one segmented row by short name (TopicSegments), as the web does.
// - The empty state's "Clear filters" sits under the message as a 44 pt text button instead of
//   running inline in the sentence (SwiftUI text can't hold buttons inline); likewise Show them and
//   Hide them under their sentence.
// - Paper LBO is a tab in place (`view.paperLbo`), as the web's tab swaps the page under the tabs:
//   its header and tabs scroll with the tool, as on the web.
// iPad and Mac (the web at Laptop L): the web's page in its 1120 pt column: the tabs with full
// labels, the topic row, then the toggles and Filters on one line. What moved and why: on All
// questions the search is the window toolbar's system field (`.searchable(placement: .toolbar)`),
// where iPad and Mac apps keep search; the system bar shows on iPad's root too, with the inline
// title "Questions" (the Mac's window title), so the web's h1 with its books icon is gone at every
// width.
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

/// The Question Bank's rules (QuestionBank.tsx), as plain values so they can be tested.
enum QuestionBank {
    /// The view tabs, in the web's order (QuestionBank.tsx:617-642).
    enum ViewTab: String, CaseIterable, Identifiable, Sendable {
        case all, mine, sets, lbo, teasers
        var id: String { rawValue }

        var label: String {
            switch self {
            case .all: "All questions"
            case .mine: QuestionBank.MINE
            case .sets: "Sets"
            case .lbo: "Paper LBO"
            case .teasers: "Brain Teasers"
            }
        }

        /// The phone label (≤480 px on the web); nil where the name is already short.
        var short: String? {
            switch self {
            case .all: "All"
            case .mine: "Mine"
            case .lbo: "LBO"
            case .teasers: "Teasers"
            case .sets: nil
            }
        }
    }

    static let MINE = "My questions"
    /// All questions' topic when the view names none.
    static let DEFAULT_TOPIC = "Accounting"
    /// A list with nothing narrowed, for links that start fresh (the web's `EMPTY_VIEW`).
    static let EMPTY_VIEW = QuestionView()
    /// The list's first row (the header), which a filter change scrolls back to.
    static let topID = "question-bank-top"

    /// Which tab a QuestionView shows (QuestionBank.tsx:100-125): a bare view, which is a bare
    /// /questions, is All questions; so is a question opened from Teasers.
    static func tab(of view: QuestionView) -> ViewTab {
        if view.paperLbo == true { return .lbo }
        if view.teasers != nil { return .teasers }
        if view.set != nil { return .sets }
        if view.mine { return .mine }
        return .all
    }

    /// Which tab a QuestionView shows and the topic All questions is on: `chapter` is also the topic
    /// a tab carries to All questions.
    struct Scope: Hashable, Sendable {
        var tab: ViewTab
        var chapter: String
        /// The All tab of the topics: every topic, each headed by its name (topic=all).
        var all = false
    }

    /// The All tab's name in the topics, and the walk's scope from it.
    static let ALL = "All topics"


    /// One topic's results on All questions. Under All, and for other topics' search results, each
    /// is headed by its topic and count.
    struct TopicGroup: Hashable, Sendable {
        var chapter: String
        var questions: [Question]
        var heading = false
    }

    /// What a list view shows: its questions in order (All questions' groups run one after the
    /// other), the topic choices with how many questions the filters and search leave in each, the
    /// student's own questions, and how many matches the role hides.
    struct Lists: Sendable {
        var scope: Scope
        var questions: [Question] = []
        var groups: [TopicGroup] = []
        var topics: [String] = []
        var counts: [String: Int] = [:]
        var own: [Question] = []
        /// Matches never asked for the role, behind "Show them" (0 once they're shown).
        var hidden = 0
    }

    /// A filter that's on, as the empty message and the chips name it.
    struct Chip: Hashable, Sendable {
        let key: String
        let label: String
    }

    /// The empty message, when nothing is starred or tagged yet; otherwise the empty state is an
    /// icon and its one button, Clear filters.
    struct Empty: Hashable, Sendable {
        var text: String?
    }

    // MARK: Reading the view

    static func scope(_ view: QuestionView) -> Scope {
        // All questions shows one topic, or every topic under the All tab (topic=all).
        let all = view.topic == "all"
        return Scope(tab: tab(of: view), chapter: (all ? nil : view.topic) ?? DEFAULT_TOPIC, all: all)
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
    /// `Questions.searchText`, or a cache of it. Options within a filter add up; filters narrow
    /// together.
    static func passes(
        _ x: Question, _ view: QuestionView, _ q: String, _ role: String, _ p: Progress.State,
        in catalog: Catalog, haystack: (Question) -> String = Questions.searchText
    ) -> Bool {
        if !view.tiers.isEmpty {
            let tier = Relevance.tierOf(role, x, in: catalog).rawValue
            guard view.tiers.contains(where: { $0.rawValue == tier }) else { return false }
        }
        if !view.difficulties.isEmpty, !view.difficulties.contains(x.difficulty) { return false }
        if !view.scores.isEmpty, !view.scores.contains(Progress.scoreBandOf(p.drills[x.id])) { return false }
        if !view.tags.isEmpty, !view.tags.contains(where: { p.tags[x.id] == $0 }) { return false }
        if view.starred, p.starred[x.id] != true { return false }
        if let concept = view.concept, !concept.isEmpty, !Focus.conceptsOf(x, in: catalog).contains(concept) { return false }
        return q.isEmpty || Utils.includes(haystack(x), q)
    }

    /// All questions hides what's never asked for the role (the student's own stay), behind
    /// "Show them".
    static func visible(_ x: Question, _ view: QuestionView, _ role: String, in catalog: Catalog) -> Bool {
        view.outside == true || Progress.isOwn(x) || Relevance.tierOf(role, x, in: catalog) != .other
    }

    /// What the view shows (QuestionBank.tsx:131-222).
    static func lists(
        _ view: QuestionView, _ role: String, _ p: Progress.State,
        in catalog: Catalog, haystack: (Question) -> String = Questions.searchText
    ) -> Lists {
        let scope = Self.scope(view)
        let own = Progress.ownQuestions(p.mine)
        let q = query(view.q)
        var out = Lists(scope: scope, own: own)

        // Each topic's questions for the role: always, usually, sometimes, the rest, then their own.
        func topicQuestions(_ topic: String) -> [Question] {
            Relevance.topicQuestionsFor(role, topic, in: catalog) + own.filter { p.mine[$0.id]?.topic == topic }
        }
        func matches(_ x: Question) -> Bool { passes(x, view, q, role, p, in: catalog, haystack: haystack) }
        func shown(_ x: Question) -> Bool { visible(x, view, role, in: catalog) }
        func order(_ xs: [Question]) -> [Question] {
            QuestionOrder.orderQuestions(xs, view.sort, role, p.drills, { topicOf($0, p, in: catalog) }, in: catalog)
        }

        switch scope.tab {
        case .all:
            // A search looks in every topic: the current one first, then the rest in the role's order.
            let byRole = Curriculum.chaptersFor(role, in: catalog)
            let chapter = scope.chapter
            let chapters = scope.all ? byRole : q.isEmpty ? [chapter] : [chapter] + byRole.filter { $0 != chapter }
            // Each topic sorted and matched once per call; it was up to three times a topic, per
            // keystroke. `hidden` counts the matches the role leaves out.
            var matched: [String: (shown: [Question], hidden: Int)] = [:]
            func match(_ c: String) -> (shown: [Question], hidden: Int) {
                if let m = matched[c] { return m }
                let all = topicQuestions(c).filter { matches($0) }
                let inRole = all.filter { shown($0) }
                let m = (shown: inRole, hidden: all.count - inRole.count)
                matched[c] = m
                return m
            }
            var groups = chapters
                .map { TopicGroup(chapter: $0, questions: order(match($0).shown)) }
                .filter { !$0.questions.isEmpty }
            for i in groups.indices {
                groups[i].heading = scope.all || (!q.isEmpty && groups[i].chapter != chapter)
            }
            out.groups = groups
            out.questions = groups.flatMap(\.questions)
            out.topics = byRole
            for c in byRole { out.counts[c] = match(c).shown.count }
            // What these filters and this search would show if the role's never-asked ones weren't hidden.
            if view.outside != true {
                out.hidden = chapters.reduce(0) { n, c in n + match(c).hidden }
            }
        case .mine:
            out.questions = own
        case .sets, .lbo, .teasers:
            break
        }
        return out
    }

    /// The footer under the list about what the role leaves out (QuestionBank.tsx:895-925): how many
    /// are hidden with Show them, or that they’re shown, tagged, with Hide them.
    struct OutsideNote: Hashable, Sendable {
        var text: String
        var button: String
    }

    static func outsideNote(_ view: QuestionView, hidden: Int, role: String) -> OutsideNote? {
        let showing = view.outside == true
        guard hidden > 0 || showing else { return nil }
        if showing {
            return OutsideNote(text: "Showing questions outside your role too, tagged “\(notAsked(role))”.", button: "Hide them")
        }
        let text = query(view.q).isEmpty
            ? "\(hidden) \(hidden == 1 ? "question" : "questions") outside your role \(hidden == 1 ? "is" : "are") hidden."
            : "\(hidden) more \(hidden == 1 ? "match" : "matches") outside your role."
        return OutsideNote(text: text, button: "Show them")
    }

    /// How many are outside the role: the hidden ones, or (once shown) those listed, each tagged.
    static func outsideCount(_ lists: Lists, _ view: QuestionView, _ role: String, in catalog: Catalog) -> Int {
        view.outside == true
            ? lists.questions.count { notAskedTag($0, view, role, in: catalog) != nil }
            : lists.hidden
    }

    /// The tag on a never-asked question when they're shown.
    static func notAsked(_ role: String) -> String { "Not asked for \(role)" }

    /// A row's "Not asked for …" tag: only on the questions the role never asks, once shown.
    static func notAskedTag(_ x: Question, _ view: QuestionView, _ role: String, in catalog: Catalog) -> String? {
        view.outside == true && !Progress.isOwn(x) && Relevance.tierOf(role, x, in: catalog) == .other ? notAsked(role) : nil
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
    /// otherwise what emptied it (the topic, the search and each filter on).
    static func empty(_ view: QuestionView, _ scope: Scope, _ p: Progress.State, in catalog: Catalog) -> Empty {
        if view.starred && p.starred.isEmpty { return Empty(text: "No starred questions yet.") }
        if !view.tags.isEmpty && !p.tags.values.contains(where: { view.tags.contains($0) }) {
            return Empty(text: "No questions marked \(QuestionMeta.TAGS.filter { view.tags.contains($0.id) }.map(\.label).joined(separator: " or ")) yet.")
        }
        return Empty(text: nil)
    }

    // MARK: Changing the view

    /// A change to the list (the web's `update`): it keeps the view it's on and its topic, then
    /// applies `patch`.
    static func updated(_ view: QuestionView, _ scope: Scope, _ patch: (inout QuestionView) -> Void) -> QuestionView {
        var next = view
        next.topic = scope.all ? "all" : scope.chapter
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

    /// Typing in the search (QuestionBank.tsx:139): the list's query, nothing else.
    static func search(_ view: QuestionView, _ scope: Scope, _ q: String) -> QuestionView {
        updated(view, scope) { $0.q = q }
    }

    /// A facet option pressed: added to the facet if it was off, taken out if it was on. Every facet
    /// is multi-select, so options add up (Hard or Medium); the facets narrow together. The options
    /// stay in the facet's usual order, as the address reads them back.
    static func toggling(_ key: String, _ id: String, in view: inout QuestionView) {
        func toggled<T: RawRepresentable & Hashable>(_ options: [T], _ all: [T]) -> [T] where T.RawValue == String {
            guard let option = T(rawValue: id) else { return options }
            let next = options.contains(option) ? options.filter { $0 != option } : options + [option]
            return all.filter(next.contains)
        }
        switch key {
        case "tiers": view.tiers = toggled(view.tiers, QuestionMeta.LIST_TIERS.map(\.id))
        case "difficulties": view.difficulties = toggled(view.difficulties, QuestionMeta.DIFFICULTIES.map(\.id))
        case "scores": view.scores = toggled(view.scores, QuestionMeta.SCORE_BANDS.map(\.id))
        case "tags": view.tags = toggled(view.tags, QuestionMeta.TAGS.map(\.id))
        default: break
        }
    }

    /// The tags with one added or taken away (Mastered and Weak can both be on).
    static func toggleTag(_ tag: QuestionMeta.Tag, in tags: [QuestionMeta.Tag]) -> [QuestionMeta.Tag] {
        var view = QuestionView()
        view.tags = tags
        toggling("tags", tag.rawValue, in: &view)
        return view.tags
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

    /// Whether pressing a view tab does anything: not on the selected tab, except where the tab
    /// goes back to its start: Sets inside a set, Brain Teasers in a game or an earlier week.
    static func tabActs(_ tab: ViewTab, selected: ViewTab, _ view: QuestionView) -> Bool {
        guard tab == selected else { return true }
        switch tab {
        case .sets: return !(view.set ?? "").isEmpty
        case .teasers: return view.teasers != TeasersView()
        default: return false
        }
    }

    /// Where a view tab goes (QuestionBank.tsx:617-642): All questions keeps
    /// the search, filters and sort on the current topic (fresh from Paper LBO, as from the web's
    /// /paper-lbo); My questions; the list of sets; Paper LBO; Brain Teasers at this week.
    static func tabView(_ tab: ViewTab, _ view: QuestionView, _ scope: Scope) -> QuestionView {
        switch tab {
        case .all:
            var next = view
            next.teasers = nil
            next.mine = false
            next.topic = scope.all ? "all" : scope.chapter
            next.set = nil
            next.paperLbo = nil
            next.drillSet = nil
            next.from = nil
            return next
        case .mine:
            return QuestionView(mine: true)
        case .sets:
            return QuestionView(set: "")
        case .lbo:
            return QuestionView(paperLbo: true)
        case .teasers:
            return QuestionView(teasers: TeasersView())
        }
    }

    /// The list a question opened from this view steps through (the web's `openQuestion`): all of
    /// My questions, or, on All questions, the question's own topic with the same search and filters
    /// (from another topic's search results it browses that topic).
    static func openView(_ x: Question, _ view: QuestionView, _ scope: Scope, _ p: Progress.State, in catalog: Catalog) -> QuestionView {
        if scope.tab == .mine { return QuestionView(mine: true) }
        var next = view
        // From All, it browses All.
        next.topic = scope.all ? "all" : topicOf(x, p, in: catalog)
        return next
    }

    /// "1 question", "315 questions".
    static func countLabel(_ n: Int) -> String {
        "\(n.formatted()) \(n == 1 ? "question" : "questions")"
    }


    // MARK: A sealed drill

    /// What a sealed drill's set is called, for its header and summary (QuestionBank.tsx:1066-1085).
    static func sealedName(_ set: DrillSet, in catalog: Catalog) -> String {
        switch set {
        case .core(let topic): DrillOrder.setName(topic, .always, in: catalog)
        case .depth(let topic): DrillOrder.setName(topic, .usually, in: catalog)
        case .lesson(let topic, let lesson): Sessions.findLesson(lesson, in: catalog)?.lesson.title ?? topic
        case .starred: "Starred Questions"
        case .story: "Your Story"
        case .stories: "Behavioral Stories"
        }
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
    /// My questions' start: the Add a question form in place, until it saves.
    @State private var draft = MyQuestionModel()
    @FocusState private var draftFocus: MyQuestionModel.Field?
    @State private var draftSaves = 0
    @State private var draftFailures = 0
    @State private var width: CGFloat = 0
    @State private var visible = VisibleRows()
    @State private var haystacks = SearchTexts()
    @State private var restored = false
    /// Counts the student's own picks (a view tab, a study-state toggle), so the selection tick
    /// never fires on a change made elsewhere (a link, Clear filters).
    @State private var picks = 0
    /// The list's top row as last scrolled (empty at the list's top), per window, so a re-created
    /// list (a size change, the shell rebuilt) comes back to the same place (Q-28).
    @SceneStorage("questionBank.top") private var savedTop = ""

    private var view: QuestionView { router.questionView }
    private var role: String { roleStore.role }
    private var scope: QuestionBank.Scope { QuestionBank.scope(view) }
    /// The web's `--workspace-gutter`: 12 pt on phones, clamp(28, 3.5vw, 64) wider.
    /// iPhone below the accessibility sizes: the design prototype's compact header (one scope line,
    /// the three states in a row, the count beside Filters).
    private var dense: Bool { !isRegularWidth && !typeSize.isAccessibilitySize }
    private var gutter: CGFloat { isRegularWidth ? min(max(28, width * 0.035), 64) : Space.gutter }

    var body: some View {
        Group {
            switch scope.tab {
            // These two scroll under the bar from its edge, so the bar is the page's own colour
            // with the hairline once scrolled; the others keep their tabs pinned above the list.
            case .lbo:
                lboPage.solidBar()
            case .sets:
                StudySetsView { header(.sets, inList: true) }.solidBar()
            case .teasers:
                TeasersTab { header(.teasers) }
            case .all, .mine:
                listPage
                    // iPad and Mac: All questions' search is the toolbar's field.
                    .modifier(ToolbarSearch(
                        enabled: isRegularWidth && scope.tab == .all,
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
        // iPhone: the tab root's large title beside the profile chip, as Explore's (2026-11-11),
        // on the page's colour with no scroll edge blur, so no row ever shows through the band.
        .navigationBarTitleDisplayMode(isRegularWidth ? .inline : .large)
        .scrollEdgeEffectHidden(true, for: .top)
        .toolbarBackground(Color.page, for: .navigationBar)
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

    private var searchLabel: String { "Search all questions" }

    // MARK: Header

    /// The view tabs, over every view, under the bar's title "Questions" (hidden on iPhone, where the
    /// tab names the page; VoiceOver still reads it).
    private func header(_ selected: QuestionBank.ViewTab, inList: Bool = false) -> some View {
        viewTabs(selected, inList: inList)
            .padding(.top, isRegularWidth ? 24 : 4)
    }

    /// The web's view tabs as the system's segmented control. On phones the short names (All, Mine,
    /// LBO, Teasers) so the six fit one line at 320 pt, as the web does at ≤480 px, each segment
    /// still reading its full name; where even those don't fit (accessibility text sizes) the
    /// select menu (the web's panel) with the full names.
    ///
    /// A segmented control must not sit in a List row on the Mac: its accessibility override walks into
    /// the row's table cell and loops the view graph (the app hangs at launch). There `inList` falls
    /// back to the select menu; the lists put the tabs above the List instead.
    private func viewTabs(_ selected: QuestionBank.ViewTab, inList: Bool = false) -> some View {
        let picked = Binding<QuestionBank.ViewTab>(
            get: { selected },
            set: { tab in
                picks += 1
                press(tab, selected)
            }
        )
        func picker(short: Bool) -> some View {
            Picker("Questions", selection: picked) {
                ForEach(QuestionBank.ViewTab.allCases) { tab in
                    Text(verbatim: short ? tab.short ?? tab.label : tab.label)
                        .accessibilityLabel(Text(verbatim: tab.label))
                        .tag(tab)
                }
            }
            .labelsHidden()
        }
        #if os(macOS)
        let fixed = !typeSize.isAccessibilitySize && !inList
        #else
        let fixed = !typeSize.isAccessibilitySize
        #endif
        return Group {
            // Phones: a segmented control's ideal width is six equal segments of the widest name, wider
            // than the phone even where the names fit, so `ViewThatFits` would always pick the menu. The
            // page's own width decides: 56 pt a segment holds "Teasers", with the page margins.
            if !isRegularWidth {
                // iPhone: the redesign's underline tabs in equal shares, so nothing shifts as the
                // selection moves; at large text they scroll, the selected one in view. The row runs
                // to the screen's edges (the page gutter is its inset), so a scrolled tab slides off
                // the screen rather than being cut at the gutter.
                UnderlineTabs(
                    tabs: QuestionBank.ViewTab.allCases.map { (value: $0, title: $0.short ?? $0.label) },
                    selection: picked,
                    label: "Questions",
                    spoken: Dictionary(uniqueKeysWithValues: QuestionBank.ViewTab.allCases.map { ($0, $0.label) }),
                    inset: Space.gutter,
                    bleed: 48,
                    fitted: true
                )
                .padding(.horizontal, -Space.gutter)
            } else {
                ViewThatFits(in: .horizontal) {
                    // The web's tabs keep their own widths at the column's leading edge.
                    if isRegularWidth && fixed {
                        picker(short: false).pickerStyle(.segmented).fixedSize(horizontal: true, vertical: false)
                    }
                    if isRegularWidth && fixed {
                        picker(short: true).pickerStyle(.segmented).fixedSize(horizontal: true, vertical: false)
                    }
                    // The shared select: the web's menu panel behind a 44 pt label.
                    SelectButton(title: "Questions", selection: picked, options: QuestionBank.ViewTab.allCases.map { (value: $0, label: $0.label) })
                }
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

    // MARK: All questions, My questions

    private var listPage: some View {
        let lists = QuestionBank.lists(view, role, progress.state, in: content, haystack: haystacks.text)
        let ids = lists.questions.map(\.id)
        return VStack(spacing: 0) {
            // Outside the List: a segmented control in a List row hangs the Mac app.
            header(lists.scope.tab)
                .frame(maxWidth: 1120, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, gutter)
                .padding(.bottom, 8)
            if lists.scope.tab == .mine && lists.own.isEmpty {
                mineStart
            } else {
                listBody(lists, ids)
            }
        }
        .sensoryFeedback(.error, trigger: draftFailures)
        .sensoryFeedback(.success, trigger: draftSaves)
    }

    private func listBody(_ lists: QuestionBank.Lists, _ ids: [String]) -> some View {
        ScrollViewReader { proxy in
            List {
                VStack(alignment: .leading, spacing: 0) {
                    if lists.scope.tab == .mine {
                        mineTop
                    } else {
                        topics(lists)
                            .padding(.top, isRegularWidth ? 20 : 8)
                        tools(lists)
                            .padding(.top, isRegularWidth ? 16 : 12)
                        if !dense && !lists.questions.isEmpty {
                            countLine(lists).padding(.top, 8)
                        }
                    }
                }
                // The toolbar's `pb-4` (`pb-3` on phones); All questions' sections bring their own
                // `mt-5`, an empty list its `mt-12`.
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
            .hidesTabBarOnScroll()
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
            // Saved when the scroll comes to rest: saving per row passed redrew the whole page.
            .onScrollPhaseChange { _, phase in
                guard phase == .idle else { return }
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
        return isRegularWidth ? 16 : Space.tight
    }

    @ViewBuilder private func listContent(_ lists: QuestionBank.Lists) -> some View {
        switch lists.scope.tab {
        case .mine:
            rows(lists.own, lists.scope)
        default:
            drillStarred(lists)
            if lists.groups.isEmpty {
                emptyState(lists.scope)
            } else {
                ForEach(lists.groups, id: \.chapter) { group in
                    groupHeading(group)
                    rows(group.questions, lists.scope)
                }
            }
            outsideFooter(lists)
        }
    }

    /// Starred questions as a sealed drill, returning to this list (QuestionBank.tsx:373-383, 810-816).
    @ViewBuilder private func drillStarred(_ lists: QuestionBank.Lists) -> some View {
        let set = view.starred
            ? DrillOrder.drillSetQuestions(role, .starred, starred: progress.state.starred, mine: progress.state.mine, in: content)
            : []
        if let first = set.first {
            let from = Routes.questionsUrl(QuestionBank.updated(view, lists.scope) { _ in })
            Button("Drill Starred") {
                router.openLink(DeepLinks.Location(DrillOrder.drillSetUrl(.starred, first.number, from: from)), in: content)
            }
            .pillButton(.secondary)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.top, 16)
            .modifier(BankColumn(gutter: gutter))
        }
    }

    /// Questions never asked for the role: hidden, one click from showing, tagged when shown
    /// (QuestionBank.tsx:895-925).
    @ViewBuilder private func outsideFooter(_ lists: QuestionBank.Lists) -> some View {
        if let note = QuestionBank.outsideNote(view, hidden: lists.hidden, role: role) {
            // The eye and how many; the whole sentence is its name and tooltip.
            let showing = view.outside == true
            let shown = QuestionBank.outsideCount(lists, view, role, in: content)
            Button { update { $0.outside = showing ? nil : true } } label: {
                HStack(spacing: 6) {
                    MetaSymbol(showing ? "lucide.eye" : "lucide.eye-off", size: 16, weight: .semibold)
                    if shown > 0 { Text(verbatim: shown.formatted()).monospacedDigit() }
                }
                .font(.inter(.regular, size: 13, relativeTo: .footnote))
                .foregroundStyle(.muted)
                .padding(.horizontal, 8)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Text(verbatim: "\(note.text) \(note.button)"))
            .help(Text(verbatim: "\(note.text) \(note.button)"))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 24)
            .modifier(BankColumn(gutter: gutter))
        }
    }

    private func rows(_ questions: [Question], _ scope: QuestionBank.Scope) -> some View {
        ForEach(questions) { x in
            QuestionRow(
                question: x,
                list: QuestionBank.openView(x, view, scope, progress.state, in: content),
                tier: Relevance.tierOf(role, x, in: content),
                notAsked: QuestionBank.notAskedTag(x, view, role, in: content),
                quickOpen: quickId == x.id
            ) { on in quickId = on ? x.id : nil }
            // `divide-y border-y border-card-border`: a rule under every row, and over the first.
            .overlay(alignment: .bottom) { rule }
            .overlay(alignment: .top) { if x.id == questions.first?.id { rule } }
            .onAppear { visible.ids.insert(x.id) }
            .onDisappear { visible.ids.remove(x.id) }
            // iPhone: the row pads its own sides, so its tint and rules run edge to edge.
            .modifier(BankColumn(gutter: isRegularWidth ? gutter : 0))
        }
    }

    /// Each All questions section's `mt-5` (`mt-8` when headed): under All, and for other topics'
    /// search results, its topic's heading and count.
    @ViewBuilder private func groupHeading(_ group: QuestionBank.TopicGroup) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if group.heading {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 16) { groupTitle(group) }
                    VStack(alignment: .leading, spacing: 2) { groupTitle(group) }
                }
                .padding(.bottom, 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, group.heading ? 32 : isRegularWidth ? 20 : 0)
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
        // The count alone, its unit for VoiceOver.
        Text(verbatim: group.questions.count.formatted())
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
            .monospacedDigit()
            .foregroundStyle(.cardBody)
            .accessibilityLabel(QuestionBank.countLabel(group.questions.count))
    }

    // MARK: Topics and toolbar

    /// Every topic, with how many questions the filters and search leave in it: one segmented row
    /// by short name on iPad and Mac, the "Topic" select on iPhone, as the web's phones show it.
    @ViewBuilder private func topics(_ lists: QuestionBank.Lists) -> some View {
        // All first, with every topic's count; selected when the list is on every topic.
        let total = lists.topics.reduce(0) { $0 + (lists.counts[$1] ?? 0) }
        let value = lists.scope.all ? nil : lists.scope.chapter
        if isRegularWidth && !typeSize.isAccessibilitySize {
            TopicSegments(
                value: value, topics: lists.topics, counts: lists.counts,
                all: (total, { update { $0.topic = "all" } }), onChange: setChapter)
        } else {
            ChapterTabs(
                value: value,
                onChange: { setChapter($0) },
                order: lists.topics,
                all: .init(label: "All", count: total, onSelect: { update { $0.topic = "all" } }),
                count: { lists.counts[$0] ?? 0 }
            )
        }
    }

    /// "66 questions", rolling to its new number.
    private func countLine(_ lists: QuestionBank.Lists) -> some View {
        Text(verbatim: QuestionBank.countLabel(lists.questions.count))
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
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
                if !dense { searchField(searchLabel) }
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
                    }), beside: AnyView(searchField(searchLabel)))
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
            HStack(spacing: 4) { tagIcons }
            filterMenu()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Mastered, Starred and Weak as the rows' marks alone at every width, 44 pt toggles, drawn as
    /// the rows and the card draw them: Icon Muted at the regular stroke when off; on, the mark's
    /// colour (the crown and star filled) and a little bigger (`markGrow`), with no circle behind it
    /// (owner, 2026-10-23: "make them bigger when selected, not those spheres"). The 44 pt box stays
    /// put, so nothing around it moves. Each keeps its name and hint.
    @ViewBuilder private var tagIcons: some View {
        // Mastered, Starred, Weak: the order the web's group has them.
        tagIcon(.mastered)
        tagIcon("Starred", hint: "Your saved questions", on: view.starred, color: .markStar) {
            update { $0.starred.toggle() }
        } icon: {
            StarMark(on: view.starred, offStyle: AnyShapeStyle(Color.iconMuted))
        }
        tagIcon(.weak)
    }

    private func tagIcon(_ id: QuestionMeta.Tag) -> some View {
        let ui = TagUI.of(id)
        let on = view.tags.contains(id)
        let label = QuestionMeta.TAGS.first { $0.id == id }?.label ?? ""
        return tagIcon(label, hint: ui.hint, on: on, color: Color(ui.mark)) {
            update { $0.tags = QuestionBank.toggleTag(id, in: $0.tags) }
        } icon: {
            ui.icon.image(filled: on && ui.filled)
        }
    }


    /// The marks' 28 pt glyph (the rows' size) in a 44 pt box, which is also the target (the toggle
    /// draws no padding of its own here), growing with the text as the rows' marks do.
    @ScaledMetric(relativeTo: .title2) private var tagGlyph: CGFloat = 24
    @ScaledMetric(relativeTo: .title2) private var tagBox: CGFloat = 44

    private func tagIcon<Icon: View>(_ label: String, hint: String, on: Bool, color: Color, toggle: @escaping () -> Void, @ViewBuilder icon: () -> Icon) -> some View {
        let image = icon()
        return Toggle(isOn: Binding(get: { on }, set: { _ in
            picks += 1
            toggle()
        })) {
            Label { Text(verbatim: label) } icon: {
                image
                    // The rows' mark weight (`RowType.markWeight`).
                    .font(.system(size: tagGlyph, weight: .medium))
                    .foregroundStyle(on ? color : Color.iconMuted)
                    .contentTransition(.symbolEffect(.replace))
                    .markGrow(pressed: on)
                    .frame(width: max(44, tagBox), height: max(44, tagBox))
                    .contentShape(.rect)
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

    /// The Filters sheet's option glyphs at its 17 pt row text's size (they scale with it).
    private static let optionGlyph: CGFloat = 18

    private func filterMenu(lead: AnyView? = nil, beside: AnyView? = nil) -> some View {
        typealias Option = FilterControls.FacetOption
        let facets = [
            FilterControls.Facet(
                key: "tiers", label: "Frequency", icon: AnyView(MetaSymbol("lucide.flame", size: 16, weight: .semibold)),
                options: QuestionMeta.LIST_TIERS.map { t in
                    Option(id: t.id.rawValue, label: t.label, icon: AnyView(TierIcon(tier: t.id, size: Self.optionGlyph)))
                },
                selected: view.tiers.map(\.rawValue)),
            FilterControls.Facet(
                key: "difficulties", label: "Difficulty", icon: AnyView(MetaSymbol("lucide.chart-no-axes-column-increasing", size: 16, weight: .semibold)),
                options: QuestionMeta.DIFFICULTIES.map { d in
                    Option(id: d.id.rawValue, label: d.label, icon: AnyView(DifficultyIcon(level: d.id, size: Self.optionGlyph)))
                },
                selected: view.difficulties.map(\.rawValue)),
            FilterControls.Facet(
                key: "scores", label: "Score", icon: AnyView(MetaSymbol("lucide.gauge", size: 16, weight: .semibold)),
                options: QuestionMeta.SCORE_BANDS.map { b in
                    Option(id: b.id.rawValue, label: b.label, icon: AnyView(ScoreDot(band: b.id, size: Self.optionGlyph)))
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
            lead: lead,
            beside: beside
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
            // The placeholder is "Search"; the field keeps its full name (ListSearch.tsx).
            TextField(label, text: Binding(get: { router.questionView.q }, set: { setQuery($0) }),
                      prompt: Text("Search").foregroundStyle(Color.searchPlaceholder))
                .textFieldStyle(.plain)
                .focused($searching)
                .textStyle(.body)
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
                    MetaSymbol("lucide.x", size: 14, weight: .semibold)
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
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.searchIcon)
                .frame(width: searchIcon)
                .padding(.leading, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(.rect)
                .onTapGesture { searching = true }
                .accessibilityHidden(true)
        }
        .background(.surface, in: RoundedRectangle(cornerRadius: Corner.tile, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Corner.tile, style: .continuous).strokeBorder(.controlBorder))
        .motion(Motion.reveal, value: view.q.isEmpty)
    }

    // MARK: My questions

    /// Add question alone at the right, the one way to add more.
    private var mineTop: some View {
        addButton
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.top, 20)
            .padding(.bottom, 20)
    }

    /// The web's primary pill with its plus, its Label `.chip` as in `stateToggle` (it sits in a
    /// List row).
    private var addButton: some View {
        Button("Add question") { adding = true }
            .pillButton(.primary)
    }

    /// No questions of their own yet: the Add a question form is the screen (`MyQuestionFields`,
    /// the sheet's own fields and model), under its heading, with Add question as the 3D primary
    /// at its end. Nothing to search or filter yet, so no toolbar. Once saved, the list shows it.
    private var mineStart: some View {
        MyQuestionFields(model: draft, focus: $draftFocus) {
            SwiftUI.Section {
                Text("Add a question an interviewer asked you")
                    .textStyle(.title1)
                    .foregroundStyle(.inkStrong)
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // In line with the fields' labels.
                    .listRowBackground(Color.clear)
            }
        } bottom: {
            SwiftUI.Section {
                Button(action: saveDraft) {
                    Text(verbatim: MyQuestionForm.submitLabel(nil)).frame(maxWidth: .infinity)
                }
                .buttonStyle(ChunkyButtonStyle())
                .disabled(draft.saving || draft.saved)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        // A fresh form for each draft, so its fields start from the new model.
        .id(ObjectIdentifier(draft))
        // Tighter than the sheet, so the first screen ends with Difficulty and Topic.
        .listSectionSpacing(.compact)
        .hidesTabBarOnScroll()
    }

    private func saveDraft() {
        switch draft.save(to: progress, in: content) {
        case .saved(let mine):
            draftSaves += 1
            draftFocus = nil
            // The list takes the form's place; a later start begins blank.
            draft = MyQuestionModel()
            AccessibilityNotification.Announcement("Added \(mine.number)").post()
        case .invalid(let key):
            draftFailures += 1
            draftFocus = draft.flag(key)
        case .busy:
            break
        }
    }

    // MARK: Empty

    /// Nothing starred or tagged yet says so; otherwise the filters emptied it: an icon (named "No
    /// matching questions" for VoiceOver) and the way out, Clear filters.
    private func emptyState(_ scope: QuestionBank.Scope) -> some View {
        let empty = QuestionBank.empty(view, scope, progress.state, in: content)
        return ContentUnavailableView {
            if let text = empty.text {
                Text(verbatim: text)
                    .font(.inter(.regular, size: 13.5, relativeTo: .subheadline))
                    .foregroundStyle(.cardBody)
            } else {
                Image(icon: "lucide.search-x")
                    .font(.system(size: 32, weight: .regular))
                    .foregroundStyle(.iconMuted)
                    .accessibilityLabel("No matching questions")
            }
        } actions: {
            Button("Clear filters") { router.questionView = QuestionBank.clearFilters(view, scope, in: content) }
                .pillButton(.secondary)
        }
        .frame(maxWidth: 448)
        .modifier(BankColumn(gutter: gutter))
    }

    // MARK: Changes

    /// A change to the list: it replaces the list state (no push), keeping the view and its topic.
    private func update(_ patch: (inout QuestionView) -> Void) {
        router.questionView = QuestionBank.updated(view, scope, patch)
    }

    private func setQuery(_ q: String) {
        router.questionView = QuestionBank.search(view, scope, q)
    }

    private func setChapter(_ topic: String) {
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
            content.searchable(text: text, placement: .toolbar, prompt: Text("Search"))
                .accessibilityLabel(Text(verbatim: prompt))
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
