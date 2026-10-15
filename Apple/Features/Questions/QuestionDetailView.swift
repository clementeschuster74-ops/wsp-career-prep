import SwiftUI

// One question on its own page, as a study card (src/components/questions/QuestionDetail.tsx, fed by
// QuestionBank.tsx:441-518). `list` is the Question Bank list it was opened from, so Back, Next and
// Contents walk that same list (`QuestionWalk`, below, the web's choice of set, My questions, Your
// list or topic). The answer stays hidden until the student reveals it, so the card works for
// self-testing. Practicing with the Coach is their call: the drill opens beside the card on iPad
// and Mac (the web from 1024 px), full screen on iPhone, never on its own; a `drill` route opens
// it started, in the chat (Q-74). The page owns the drill's model, one per question, so an iPad
// crossing compact and regular (Split View, Stage Manager) moves the same drill between the dock
// and the cover without losing it.
//
// Order, top to bottom, as on the web: the page's top row (‹ Questions, Filters, Contents), then
// the card: the breadcrumb (topic / section / number) with the difficulty and Shortcuts, the
// question, the answer once revealed (Key points to remember, Your note, the Full answer and
// N wordings chips and what they open), the action row (Reveal answer at the left; Mastered, Star,
// Weak, Ask Coach and … at the right), then Back / N of M / Next. The card's side edges step too.
//
// Every width: what moved and why. The web's top row is the system navigation bar, per Apple's
// guidelines (the system back button and its edge swipe at every depth, the page's name as the
// title). Its "‹ Questions" is the bar's back button (its long-press history lists the levels
// under it); the title is the question's number, the web's aria-current crumb, inline on iOS,
// with the topic as the Mac window's subtitle; Filters and Contents are the bar's trailing items.
// The page's content then starts with the card, so the question is the first thing under the bar.
// The card's own breadcrumb stays as the web draws it.
//
// iPhone (the web at 375 px):
// - Filters and Contents are the web's icons (already icon-only at 375 px), Filters with its
//   count badge. Filters opens a sheet (medium and large detents) with the web panel's content
//   (the Browsing line, the filter buttons, Clear all) in place of the web's popover; Contents
//   opens a sheet with the web drawer's content (full width on the web's phone too).
// - Back / N of M / Next is a bar fixed at the bottom (`.safeAreaInset`), as the web fixes it
//   under 640 px, in the thumb's reach, above the home indicator.
// - The difficulty takes its own line under the breadcrumb when they don't fit side by side, as
//   at 375 px; Shortcuts and the card's side edges are not shown, as the web hides them on
//   phones (no hardware keyboard or pointer by default).
// - The drill is a full-screen cover, as the web's modal panel fills the phone's screen.
// Nothing else moved: the card's own components (the reveal button full width, the marks, the
// chips, the … menu) are the web's at 375 px.
//
// iPad and Mac follow the web at Laptop L: Filters and Contents are the bar's text items (the
// web's labels, Filters with its count), the Filters popover, the Contents drawer sliding in from
// the right edge (420 pt), Shortcuts, the card's edges on pointer hover, and the drill docked at
// the right edge beside the card, its left edge dragging it wider or narrower (340 pt to 60% of
// the window, arrow keys, Home and End, Return or a double click to reset; the width is
// remembered). Keys on every device with a keyboard: ← → step, Space or Return reveals or hides
// the answer, Escape closes the docked Coach; none while Contents is open or a field types. The
// Mac's back is also ⌘[.
//
// Previous, Next, Contents and filter changes stay on this screen (the web replaces its address):
// the route keeps the question first opened, and `router.replaceInPlace` records the one shown as
// the window's place, so a relaunch reopens it. Back (the system's button or swipe) returns to the
// list (`departed`): opened from the list it is a plain pop that keeps the list as it was;
// otherwise the list shows the walk's own view, as the web navigates to the list's address. A
// deleted question leaves with `leave(to:back:)`.
//
// Native touches: the system navigation bar on every width (back, the number as title, the Mac's
// topic subtitle, Filters and Contents as bar items); the Filters and Contents sheets, the note
// sheet and the Filters and Shortcuts popovers are the system's (no painted background: Liquid
// Glass at the medium detent and in popovers on iOS 26 and macOS 26); the panels, rows and fields
// inside keep the web look. The Contents drawer on iPad and Mac is the web's own and keeps its
// Surface; its topic select is the system's (`systemSelect()`).
struct QuestionDetailView: View {
    let number: String
    let list: QuestionView
    /// Open with the Coach's drill already started (the route's `drill`, the web's `?drill=1`).
    let drill: Bool

    init(number: String, list: QuestionView, drill: Bool = false) {
        self.number = number
        self.list = list
        self.drill = drill
        _current = State(initialValue: number)
        _view = State(initialValue: list)
        // Opened through navigation, the drill starts in the chat, never a saved voice preference.
        _drillMode = State(initialValue: drill ? .chat : nil)
    }

    @Environment(\.content) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roles
    @Environment(Router.self) private var router
    @Environment(CoachBridge.self) private var bridge
    @Environment(DraftStore.self) private var drafts
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The question on screen and the list being walked: the route's at first, then wherever
    /// Previous, Next, Contents and the filters have moved them.
    @State private var current: String
    @State private var view: QuestionView
    /// Opened from the list (QuestionRow's `fromList` state): Back is then a plain pop.
    @State private var fromList = false
    @State private var took = false
    @State private var left = false
    @State private var listOnEntry: QuestionView?

    /// The drill is open, starting this way (the student's choice; the panel's model keeps its own).
    @State private var drillMode: DrillMode?
    /// The open drill's model, one per question (`syncDrill`). It lives here, not in the panel, so
    /// moving between the dock and the cover keeps the conversation (native spec, decision 4).
    @State private var drillHolder = DrillHolder()
    private var drillModel: DrillPanelModel? { drillHolder.model }
    /// Bumped by Ask Coach while the drill is open: the drill's message box takes focus (Q-66).
    @State private var coachFocus = 0
    /// Each question starts with its answer hidden; these hold the id of the one on screen they're
    /// open for, so stepping closes them.
    @State private var shownFor: String?
    @State private var fullFor: String?
    @State private var waysFor: String?
    @State private var contentsOpen = false
    @State private var filtersOpen = false
    @State private var dialog: Dialog?
    @State private var confirm: Confirm?
    @State private var titleOpacity: Double = 1
    @State private var pageWidth: CGFloat = 0
    @FocusState private var focus: Field?
    @AccessibilityFocusState private var titleFocused: Bool

    enum Field: Hashable {
        case page, reveal, coach
    }

    /// The … menu's dialogs.
    enum Dialog: String, Identifiable {
        case note, set, edit, report
        var id: String { rawValue }
    }

    private var route: Route { .question(number: number, list: list, drill: drill) }

    var body: some View {
        Group {
            if let walk = QuestionWalk(number: current, view: view, role: roles.role, depth: roles.depth, state: progress.state, catalog: content) {
                page(walk)
            } else {
                // Not a question (or one just deleted): the list shows, as on the web.
                Color.page.onAppear { leave(to: view, back: true) }
            }
        }
        .onAppear(perform: arrive)
        .onDisappear {
            // The page is gone (Back, another destination): the drill stops with it, as the web
            // unmounts it with the page. On iPhone the drill's own full-screen cover is what hides
            // the page, so the drill goes on; it ends when the page leaves for good (`DrillHolder`).
            if regular { drillModel?.end() }
            departed()
        }
        // The web replaces its address on Back, Next, Contents and the filters: the window keeps
        // the question shown as its place (a relaunch reopens it) without rebuilding this screen.
        .onChange(of: current) { remember() }
        .onChange(of: view) { remember() }
        // The same screen given another route (a link while it shows): start over from it.
        .onChange(of: route) {
            current = number
            view = list
            drillMode = drill ? .chat : nil
        }
    }

    // MARK: - The page

    @ViewBuilder private func page(_ walk: QuestionWalk) -> some View {
        let x = walk.open
        HStack(alignment: .top, spacing: 0) {
            main(walk)
                .frame(maxWidth: .infinity)
            if regular, let drillModel {
                CoachDock(pageWidth: pageWidth) {
                    drillPanel(walk, drillModel)
                }
                .padding(.leading, min(40, max(20, pageWidth * 0.025)))
                .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            }
        }
        .motion(Motion.disclosure, value: drillModel == nil)
        .background(Color.page)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
        .overlay {
            if regular && contentsOpen {
                ContentsDrawer(onClose: { contentsOpen = false }) {
                    contents(walk, chrome: false)
                }
            }
        }
        .onKeyPress(.escape) {
            guard regular, drillMode != nil, !contentsOpen else { return .ignored }
            endDrill()
            return .handled
        }
        .onChange(of: x.id) { stepped() }
        .onChange(of: DrillSlot.Key(question: x.id, open: drillMode != nil), initial: true) { syncDrill(x) }
        // The bar names the question (the web's aria-current crumb); the Mac adds its topic.
        .navigationTitle(Text(verbatim: x.number))
        #if os(macOS)
        .navigationSubtitle(Text(verbatim: walk.chapterOf(x)))
        #endif
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                filtersButton(walk)
                contentsButton()
            }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: Binding(get: { contentsOpen && !regular }, set: { contentsOpen = $0 })) {
            contents(walk, chrome: true)
                .presentationDetents([.medium, .large])
        }
        // Growing to regular width dismisses the cover to dock the drill, so only a compact dismiss
        // closes it.
        .fullScreenCover(isPresented: Binding(get: { drillModel != nil && !regular }, set: { if !$0, !regular { drillMode = nil } })) {
            if let drillModel { drillPanel(walk, drillModel) }
        }
        #endif
        .sheet(item: $dialog) { which in
            switch which {
            case .note: NoteSheet(question: x, note: progress.noteOf(x.id) ?? "")
            case .set: AddToSetSheet(question: x)
            case .edit:
                if let own = progress.state.mine[x.id] { MyQuestionSheet(question: own) }
            case .report: ReportProblemSheet(question: x)
            }
        }
        .confirm($confirm)
        .sensoryFeedback(.selection, trigger: progress.state.starred[x.id] == true)
        .sensoryFeedback(.selection, trigger: progress.state.tags[x.id])
        .sensoryFeedback(.impact(weight: .light), trigger: shownFor)
    }

    /// The question's column: the card centered in the room under the bar, and on iPhone
    /// the bottom bar.
    @ViewBuilder private func main(_ walk: QuestionWalk) -> some View {
        GeometryReader { outer in
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(spacing: 0) {
                        QuestionCard(
                            walk: walk,
                            revealed: shownFor == walk.open.id,
                            fullOpen: fullFor == walk.open.id,
                            waysOpen: waysFor == walk.open.id,
                            drilling: drillMode != nil,
                            titleOpacity: titleOpacity,
                            titleFocused: $titleFocused,
                            focus: $focus,
                            onReveal: { setRevealed(walk.open.id, $0) },
                            onFull: { fullFor = fullFor == walk.open.id ? nil : walk.open.id },
                            onWays: { waysFor = waysFor == walk.open.id ? nil : walk.open.id },
                            onCoach: { openDrill() },
                            onTopic: { leave(to: walk.topicView, back: false) },
                            onStep: { go(walk, to: $0) },
                            onDialog: { dialog = $0 },
                            onDelete: { askDelete(walk) }
                        )
                        // The card sits centered in the room under the bar, as the web's
                        // `margin-block: auto`; a revealed answer grows it from there.
                        .frame(minHeight: max(0, outer.size.height - 24 - (regular ? 48 : 0)))
                        .padding(.vertical, 12)
                    }
                    .id("top")
                    .frame(maxWidth: 900)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, regular ? min(64, max(28, outer.size.width * 0.035)) : 12)
                    .padding(.bottom, regular ? 48 : 0)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: walk.open.id) { scroller.scrollTo("top", anchor: .top) }
            }
        }
        .background(Color.page)
        .focusable()
        .focused($focus, equals: .page)
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) { step(walk, by: -1) }
        .onKeyPress(.rightArrow) { step(walk, by: 1) }
        .onKeyPress(keys: [.space, .return]) { _ in
            guard !contentsOpen, focus == .page else { return .ignored }
            setRevealed(walk.open.id, shownFor != walk.open.id)
            return .handled
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !regular {
                StepsBar(walk: walk, revealed: shownFor == walk.open.id, onStep: { go(walk, to: $0) })
            }
        }
    }

    // MARK: - Filters and Contents

    /// The bar's Filters: the web's icon on iPhone (as at 375 px), its "Filters" label on iPad and
    /// Mac, with the count of filters on either way.
    private func filtersButton(_ walk: QuestionWalk) -> some View {
        let on = walk.filters.count
        return barButton(open: filtersOpen) {
            filtersOpen.toggle()
        } label: {
            HStack(spacing: 8) {
                if regular {
                    Text(verbatim: "Filters")
                } else {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 17, weight: .medium))
                        .accessibilityHidden(true)
                }
                if on > 0 {
                    Text(verbatim: "\(on)")
                        .font(webFont(10.5, .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(.onInk)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(Capsule().fill(.inkStrong))
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityLabel(Text(verbatim: on > 0 ? "Filters (\(on) on)" : "Filters"))
        .accessibilityValue(Text(verbatim: filtersOpen ? "Expanded" : "Collapsed"))
        .popover(isPresented: Binding(get: { filtersOpen && regular }, set: { filtersOpen = $0 }), arrowEdge: .top) {
            FiltersPanel(walk: walk, position: walk.position, apply: { patch in refilter(walk, patch) })
                .padding(16)
                .frame(width: min(640, max(300, pageWidth - 48)), alignment: .leading)
                .presentationCompactAdaptation(.popover)
        }
        .sheet(isPresented: Binding(get: { filtersOpen && !regular }, set: { filtersOpen = $0 })) {
            NavigationStack {
                ScrollView {
                    FiltersPanel(walk: walk, position: walk.position, apply: { patch in refilter(walk, patch) })
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .navigationTitle(Text(verbatim: "Filters"))
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "xmark") { filtersOpen = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    /// The bar's Contents: the web's icon on iPhone, its "Contents" label on iPad and Mac.
    private func contentsButton() -> some View {
        barButton(open: false) {
            contentsOpen = true
        } label: {
            if regular {
                Text(verbatim: "Contents")
            } else {
                Image(systemName: "list.number")
                    .font(.system(size: 17, weight: .medium))
                    .accessibilityHidden(true)
            }
        }
        .accessibilityLabel(Text(verbatim: "Contents"))
    }

    /// A bar button: the system's text item on iPad and Mac; on iPhone the web's icon button as
    /// built (44 pt, the top row's tint when pressed or open).
    @ViewBuilder private func barButton<Face: View>(open: Bool, action: @escaping () -> Void, @ViewBuilder label: () -> Face) -> some View {
        if regular {
            Button(action: action, label: label)
        } else {
            Button(action: action) {
                label()
                    .font(webFont(13.5))
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(TopRowStyle(muted: false, open: open))
        }
    }

    private func contents(_ walk: QuestionWalk, chrome: Bool) -> some View {
        ContentsPanel(
            walk: walk,
            chrome: chrome,
            onPick: { x in
                contentsOpen = false
                go(walk, to: x)
            },
            onSwitch: { topic, x in
                contentsOpen = false
                switchTopic(walk, topic, x)
            },
            onClose: { contentsOpen = false }
        )
    }

    // MARK: - The drill

    private func drillPanel(_ walk: QuestionWalk, _ model: DrillPanelModel) -> some View {
        let x = walk.open
        var onNext: (() -> Void)?
        if let y = walk.neighbor(1) {
            onNext = {
                drillMode = DrillMode.loadDrillMode()
                go(walk, to: y)
            }
        }
        return DrillPanel(
            model: model,
            onClose: endDrill,
            // The AI Coach knows only the bank's questions.
            onOpenInCoach: Progress.isOwn(x) ? nil : {
                // Leaving for the Chat closes the drill, as leaving the page unmounts it on the web
                // (QuestionDetail.tsx:681-685); on iPhone the cover would stay over the new tab.
                drillMode = nil
                bridge.openCoach(.question(id: x.number, answerShown: shownFor == x.id))
            },
            // The next question's drill starts the way they were answering (e.g. still talking).
            onNext: onNext,
            // Another question picked in the panel opens here, the panel staying open; one outside
            // this list opens in its own topic, as from Contents.
            onSwitchQuestion: { y in
                if walk.list.contains(where: { $0.id == y.id }) {
                    go(walk, to: y)
                } else {
                    switchTopic(walk, walk.chapterOf(y), y)
                }
            },
            focusComposer: coachFocus
        )
        // Each question's drill is its own panel, as the web keys it by question.
        .id(ObjectIdentifier(model))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Coach"))
    }

    // MARK: - Actions

    /// Takes the route's one-time `fromList` mark and the keyboard focus, once.
    private func arrive() {
        guard !took else { return }
        took = true
        fromList = router.takeState([String: Bool].self, for: route)?["fromList"] == true
        listOnEntry = router.questionView
        if focus == nil { focus = .page }
        titleFocused = true
    }

    /// The window's place for this screen: the question and list shown now (the route's own when
    /// nothing has moved, which forgets the move).
    private func remember() {
        let shown: Route = current == number && view == list ? route : .question(number: current, list: view)
        router.replaceInPlace(route, with: shown)
    }

    /// Popped by the system's back button: the list shows the walk's own view unless the student
    /// came from the list (then it is as they left it).
    private func departed() {
        guard !left, !fromList, router.questionView == listOnEntry else { return }
        let shown = (router.paths[.questions] ?? []).contains { if case .question = $0 { true } else { false } }
        guard !shown, let walk = QuestionWalk(number: current, view: view, role: roles.role, depth: roles.depth, state: progress.state, catalog: content) else { return }
        router.questionView = walk.backView
    }

    /// Back to the list showing `target`. Going back (`back`) from a question opened from the list
    /// leaves the list as it was, the web's history Back.
    private func leave(to target: QuestionView, back: Bool) {
        guard !left else { return }
        left = true
        if !(fromList && back) { router.questionView = target }
        if case .question? = router.paths[.questions]?.last { router.paths[.questions]?.removeLast() }
    }

    private func step(_ walk: QuestionWalk, by offset: Int) -> KeyPress.Result {
        guard !contentsOpen, let y = walk.neighbor(offset) else { return .ignored }
        go(walk, to: y)
        return .handled
    }

    /// Another question in the walk (or the same one under changed filters).
    private func go(_ walk: QuestionWalk, to x: Question, keepState: Bool = true, _ patch: (inout QuestionView) -> Void = { _ in }) {
        if !keepState { fromList = false }
        let next = walk.place(for: x, patch)
        if next != view { view = next }
        if x.number != current { current = x.number }
    }

    private func refilter(_ walk: QuestionWalk, _ patch: (inout QuestionView) -> Void) {
        go(walk, to: walk.open, keepState: false, patch)
    }

    /// A question from another topic (Contents, the drill's picker): that topic becomes the walk.
    private func switchTopic(_ walk: QuestionWalk, _ topic: String, _ x: Question) {
        fromList = false
        view = walk.switchView(topic, x)
        current = x.number
    }

    /// A new question on screen: its answer starts closed at once, and only its text fades in.
    private func stepped() {
        guard !reduceMotion else { return }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { titleOpacity = 0 }
        Task { withAnimation(Motion.feedback) { titleOpacity = 1 } }
    }

    private func setRevealed(_ id: String, _ show: Bool) {
        if show { progress.recordReveal(id) } else if focus == nil { focus = .reveal }
        withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) {
            shownFor = show ? id : nil
        }
    }

    /// Opens the Coach; already open, it stays and its message box takes focus (the web's
    /// `focusInput`). The answer hides while the Coach asks for one.
    private func openDrill() {
        guard drillMode == nil else {
            coachFocus += 1
            return
        }
        shownFor = nil
        drillMode = .chat
    }

    /// Makes, keeps or ends the drill's model as the question and the open state change
    /// (`DrillSlot`): a new one for each question, as the web keys the panel by question
    /// (QuestionDetail.tsx:561), started the way `drillMode` says.
    private func syncDrill(_ x: Question) {
        switch DrillSlot.change(model: drillModel?.base.id, open: drillMode != nil, question: x.id) {
        case .keep:
            return
        case .end:
            drillModel?.end()
            drillHolder.model = nil
        case .make:
            drillModel?.end()
            drillHolder.model = DrillPanelModel(
                question: x, startMode: drillMode ?? .chat, catalog: content, progress: progress, drafts: drafts)
        }
    }

    /// Closes the Coach; focus goes back to the button that opened it.
    private func endDrill() {
        drillMode = nil
        focus = .coach
    }

    private func askDelete(_ walk: QuestionWalk) {
        guard let own = progress.state.mine[walk.open.id] else { return }
        confirm = Confirm(
            title: "Delete \(own.number)?",
            message: "It goes from this browser with your note, marks, sets and drill history on it.",
            action: "Delete",
            role: .destructive
        ) {
            let back = walk.backView
            progress.deleteMine(own.id)
            leave(to: back, back: true)
        }
    }
}

// MARK: - The drill's model

/// Holds the question page's drill model in the page's state, and ends the drill when SwiftUI drops
/// that state: the page has left for good (Back, its stack cleared), not merely gone under the
/// drill's own full-screen cover on iPhone, which keeps the state.
@Observable final class DrillHolder {
    var model: DrillPanelModel?

    deinit {
        guard let model else { return }
        Task { @MainActor in model.end() }
    }
}

/// What the question page does with its drill model when the question on screen or the drill's open
/// state changes. Nothing else changes it, so moving between the dock and the cover (a size-class
/// change) keeps the same model.
enum DrillSlot: Equatable {
    case keep, make, end

    struct Key: Equatable {
        let question: String
        let open: Bool
    }

    /// `model` is the question the current model drills, if there is one.
    static func change(model: String?, open: Bool, question: String) -> DrillSlot {
        guard open else { return model == nil ? .keep : .end }
        return model == question ? .keep : .make
    }
}

// MARK: - The walk

/// Which list the question page steps through and everything said about it (QuestionBank.tsx
/// 441-518, Apple/docs/questions-spec.md §6.1): a set in its order when the question is in it, My
/// questions, Your list as filtered and sorted, or the topic as All questions lists it. The open
/// question always stays in its own walk, even when it no longer matches the filters. Pure, so the
/// parity test pins it to the web (Apple/scripts/goldens/question-walk.goldens.tsx).
struct QuestionWalk {
    static let MINE = "My questions"

    /// One filter in the Browsing line, removable there.
    enum Chip: Hashable, Sendable {
        case concept, query
        case tier(QuestionMeta.ListTier)
        case difficulty(Difficulty)
        case score(QuestionMeta.ScoreBand)
        case tag(QuestionMeta.Tag)
        case starred
    }

    struct Filter: Hashable, Sendable {
        let chip: Chip
        let key: String
        let label: String
    }

    let catalog: Catalog
    let role: String
    let depth: String
    let state: Progress.State
    /// The list's view as the route gave it (the web's address).
    let view: QuestionView
    let open: Question
    let list: [Question]
    /// Where the open question is in `list`; nil when a link names a topic it isn't in (the web's
    /// -1, where its page fails; the view walks the question alone then).
    let index: Int?
    let fromSet: Bool
    let fromMine: Bool
    let fromYours: Bool
    let chapter: String
    let listTopic: String?
    /// The Browsing line's scope: "Set: …", "My questions", "Your list: …", "Your list" or the topic.
    let scope: String
    /// The filters behind the walk, in the web's order; none for a set or My questions.
    let filters: [Filter]
    /// Whether the Filters panel offers the filter buttons (not for a set or My questions).
    let controls: Bool
    /// Whether anything narrows the walk, so "Show all in …" is offered.
    let showAll: Bool
    private let own: [Question]
    private let query: String

    init?(number: String, view: QuestionView, role: String, depth: String, state: Progress.State, catalog: Catalog) {
        let own = Progress.ownQuestions(state.mine)
        let lower = number.lowercased()
        guard let open = catalog.question(number: number) ?? own.first(where: { $0.number.lowercased() == lower }) else { return nil }
        let topicOf = { (x: Question) in Self.topicOf(x, state, catalog) }
        let q = Utils.normalize(Utils.trim(view.q))
        let matches = { (x: Question) in Self.passes(x, view, q, role, depth, state, catalog) }
        let order = { (xs: [Question]) in
            QuestionOrder.orderQuestions(xs, view.sort, role, depth, state.drills, topicOf, in: catalog)
        }

        // My questions steps through them all; an own question without a topic is only there.
        let mineView = Progress.isOwn(open) && (view.mine || topicOf(open) == nil)
        let yours = !mineView && view.yours
        let urlTopic = Self.urlTopic(view)
        let chapter = urlTopic ?? topicOf(open) ?? "Accounting"
        let fullList = Relevance.yourList(role, depth, in: catalog)
        let listTopic: String? = !yours ? nil : view.topic == "all" ? nil : (urlTopic ?? fullList.first?.topic)

        let set = view.set.flatMap { $0.isEmpty ? nil : state.sets[$0] }
        let inSet = set.map { s in s.items.compactMap { id in catalog.question(id: id) ?? own.first { $0.id == id } } } ?? []
        let fromSet = inSet.contains { $0.id == open.id }
        let keep = { (x: Question) in x.id == open.id || matches(x) }
        let yourWalk = order(fullList.filter { listTopic == nil || $0.topic == listTopic }
            .flatMap { Relevance.listQuestions($0).filter(keep) })
        let fromYours = yours && yourWalk.contains { $0.id == open.id }
        let fromMine = !fromSet && mineView
        let list = fromSet ? inSet
            : fromMine ? own
            : fromYours ? yourWalk
            : order(Self.topicQuestions(chapter, role, depth, own, state, catalog).filter(keep))

        self.catalog = catalog
        self.role = role
        self.depth = depth
        self.state = state
        self.view = view
        self.open = open
        self.own = own
        self.query = q
        self.list = list
        self.index = list.firstIndex { $0.id == open.id }
        self.fromSet = fromSet
        self.fromMine = fromMine
        self.fromYours = fromYours
        self.chapter = chapter
        self.listTopic = listTopic
        if let set, fromSet {
            scope = "Set: \(set.name)"
        } else if fromMine {
            scope = Self.MINE
        } else {
            scope = yours ? listTopic.map { "Your list: \($0)" } ?? "Your list" : chapter
        }
        let plain = !fromSet && !fromMine
        filters = plain ? Self.filters(view, q, catalog) : []
        controls = plain
        let narrowed = !q.isEmpty || !view.tiers.isEmpty || !view.difficulties.isEmpty || !view.scores.isEmpty
            || !view.tags.isEmpty || view.starred || !(view.concept ?? "").isEmpty
        showAll = narrowed && plain
    }

    /// Contents' topic for this walk: "My questions" or the topic.
    var topic: String { fromMine ? Self.MINE : chapter }

    /// "1 of 232", with thousands separators.
    var position: String {
        guard let index else { return "1 of 1" }
        return "\((index + 1).formatted()) of \(list.count.formatted())"
    }

    /// The question `offset` places away in the walk, if there is one.
    func neighbor(_ offset: Int) -> Question? {
        guard let index else { return nil }
        let at = index + offset
        return list.indices.contains(at) ? list[at] : nil
    }

    /// The topic label Contents shows for a question.
    func chapterOf(_ x: Question) -> String {
        fromMine ? Self.MINE : Self.topicOf(x, state, catalog) ?? Self.MINE
    }

    /// Another topic's questions under the same filters, for Contents (tier-then-number order).
    func listFor(_ topic: String) -> [Question] {
        Self.topicQuestions(topic, role, depth, own, state, catalog)
            .filter { Self.passes($0, view, query, role, depth, state, catalog) }
    }

    /// The list view showing `x` in this walk, with `patch` applied (the web's `go`).
    func place(for x: Question, _ patch: (inout QuestionView) -> Void = { _ in }) -> QuestionView {
        var v = view
        if fromSet {
            v.set = view.set
        } else if fromMine {
            v.mine = true
            v.set = nil
        } else if fromYours {
            v.yours = true
            v.topic = listTopic ?? "all"
            v.set = nil
        } else {
            v.yours = false
            v.topic = chapter
            v.set = nil
        }
        patch(&v)
        return v
    }

    /// `x` opened from another topic: All questions for that topic, with the same filters.
    func switchView(_ topic: String, _ x: Question) -> QuestionView {
        place(for: x) {
            $0.topic = topic
            $0.yours = false
            $0.mine = false
            $0.set = nil
        }
    }

    /// "Show all in …": every filter and the search dropped, the sort kept.
    var showAllView: QuestionView { place(for: open, Self.showAll) }

    static func showAll(_ v: inout QuestionView) {
        v.q = ""
        v.tiers = []
        v.difficulties = []
        v.scores = []
        v.tags = []
        v.starred = false
        v.concept = nil
    }

    /// The walk with one filter taken off.
    func removing(_ chip: Chip) -> QuestionView {
        place(for: open) { Self.remove(chip, from: &$0) }
    }

    static func remove(_ chip: Chip, from v: inout QuestionView) {
        switch chip {
        case .concept: v.concept = nil
        case .query: v.q = ""
        case .tier(let t): v.tiers.removeAll { $0 == t }
        case .difficulty(let d): v.difficulties.removeAll { $0 == d }
        case .score(let b): v.scores.removeAll { $0 == b }
        case .tag(let t): v.tags.removeAll { $0 == t }
        case .starred: v.starred = false
        }
    }

    /// The list Back returns to (the web's `onBack` without the list's history mark).
    var backView: QuestionView {
        if fromMine { return QuestionView(yours: false, mine: true) }
        var v = view
        if !fromSet { v.topic = fromYours ? listTopic ?? "all" : chapter }
        v.set = fromSet ? view.set : nil
        return v
    }

    /// The breadcrumb's topic: All questions for it with nothing narrowed, or My questions for an
    /// own question without one.
    var topicView: QuestionView {
        Self.topicOf(open, state, catalog).map { QuestionView(yours: false, topic: $0) } ?? QuestionView(yours: false, mine: true)
    }

    // MARK: Rules

    static func topicOf(_ x: Question, _ state: Progress.State, _ catalog: Catalog) -> String? {
        Progress.isOwn(x) ? state.mine[x.id]?.topic : catalog.topic(of: x)
    }

    static func urlTopic(_ view: QuestionView) -> String? {
        guard let topic = view.topic, !topic.isEmpty, topic != "all" else { return nil }
        return topic
    }

    /// A topic's questions for the role (always, usually, sometimes, the rest), then the student's
    /// own in it; none for a topic off the role's list.
    static func topicQuestions(_ topic: String, _ role: String, _ depth: String, _ own: [Question], _ state: Progress.State, _ catalog: Catalog) -> [Question] {
        guard Curriculum.chaptersFor(role, in: catalog).contains(topic) else { return [] }
        return Relevance.topicQuestionsFor(role, depth, topic, in: catalog) + own.filter { state.mine[$0.id]?.topic == topic }
    }

    /// Whether a question passes the view's filters and search (`q` already normalized).
    static func passes(_ x: Question, _ view: QuestionView, _ q: String, _ role: String, _ depth: String, _ state: Progress.State, _ catalog: Catalog) -> Bool {
        if !view.tiers.isEmpty {
            let tier = Relevance.tierOf(role, depth, x, in: catalog).rawValue
            guard view.tiers.contains(where: { $0.rawValue == tier }) else { return false }
        }
        if !view.difficulties.isEmpty, !view.difficulties.contains(x.difficulty) { return false }
        if !view.scores.isEmpty, !view.scores.contains(Progress.scoreBandOf(state.drills[x.id])) { return false }
        if !view.tags.isEmpty, !view.tags.contains(where: { state.tags[x.id] == $0 }) { return false }
        if view.starred, state.starred[x.id] != true { return false }
        if let concept = view.concept, !concept.isEmpty, !Focus.conceptsOf(x, in: catalog).contains(concept) { return false }
        return Questions.matchesSearch(x, q)
    }

    /// The Browsing line's filters, in the web's order: concept, search, tier, difficulty, score,
    /// tags, Starred.
    static func filters(_ view: QuestionView, _ q: String, _ catalog: Catalog) -> [Filter] {
        var out: [Filter] = []
        if let id = view.concept, !id.isEmpty, let concept = Focus.CONCEPTS(in: catalog)[id] {
            out.append(Filter(chip: .concept, key: "concept", label: "Testing: \(concept.title)"))
        }
        if !q.isEmpty { out.append(Filter(chip: .query, key: "q", label: "“\(Utils.trim(view.q))”")) }
        for t in QuestionMeta.LIST_TIERS where view.tiers.contains(t.id) {
            out.append(Filter(chip: .tier(t.id), key: "tier-\(t.id.rawValue)", label: t.label))
        }
        for d in QuestionMeta.DIFFICULTIES where view.difficulties.contains(d.id) {
            out.append(Filter(chip: .difficulty(d.id), key: d.id.rawValue, label: d.label))
        }
        for b in QuestionMeta.SCORE_BANDS where view.scores.contains(b.id) {
            out.append(Filter(chip: .score(b.id), key: "score-\(b.id.rawValue)", label: b.id == QuestionMeta.ScoreBand.none ? b.label : "Score \(b.label)"))
        }
        for t in QuestionMeta.TAGS where view.tags.contains(t.id) {
            out.append(Filter(chip: .tag(t.id), key: "tag-\(t.id.rawValue)", label: t.label))
        }
        if view.starred { out.append(Filter(chip: .starred, key: "starred", label: "Starred")) }
        return out
    }

    /// The Filters panel's buttons: one option per facet (picking the one on turns it off); tags
    /// add up.
    static func toggle(_ key: String, _ id: String, in v: inout QuestionView) {
        func toggled<T: RawRepresentable & Equatable>(_ list: [T]) -> [T] where T.RawValue == String {
            list.contains { $0.rawValue == id } ? [] : T(rawValue: id).map { [$0] } ?? list
        }
        switch key {
        case "tiers": v.tiers = toggled(v.tiers)
        case "difficulties": v.difficulties = toggled(v.difficulties)
        case "scores": v.scores = toggled(v.scores)
        case "tags":
            guard let tag = QuestionMeta.Tag(rawValue: id) else { return }
            if v.tags.contains(tag) { v.tags.removeAll { $0 == tag } } else { v.tags.append(tag) }
        default: break
        }
    }
}

// MARK: - The card

/// The study card: where it sits, the question, the answer once revealed, the student's actions,
/// then (iPad and Mac) the way through the list.
private struct QuestionCard: View {
    let walk: QuestionWalk
    let revealed: Bool
    let fullOpen: Bool
    let waysOpen: Bool
    let drilling: Bool
    let titleOpacity: Double
    var titleFocused: AccessibilityFocusState<Bool>.Binding
    var focus: FocusState<QuestionDetailView.Field?>.Binding
    let onReveal: (Bool) -> Void
    let onFull: () -> Void
    let onWays: () -> Void
    let onCoach: () -> Void
    let onTopic: () -> Void
    let onStep: (Question) -> Void
    let onDialog: (QuestionDetailView.Dialog) -> Void
    let onDelete: () -> Void

    @Environment(ProgressStore.self) private var progress
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var stageWidth: CGFloat = 300
    @State private var hovering = false
    /// The title grows with Dynamic Type from its width-based size.
    @ScaledMetric(relativeTo: .title) private var typeScale: CGFloat = 1
    /// `max-w-[66ch]` at the answer's 16 px.
    @ScaledMetric(relativeTo: .body) private var readingWidth: CGFloat = 560

    private var x: Question { walk.open }
    private var note: String { progress.noteOf(x.id) ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            stage
            if revealed {
                answer.transition(.opacity)
            }
            actions
            if regular {
                StepsRow(walk: walk, revealed: revealed, onStep: onStep)
                    .padding(.top, 16)
            }
        }
        .padding(.horizontal, regular ? 32 : 20)
        .padding(.top, regular ? 14 : 6)
        .padding(.bottom, regular ? 20 : 16)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.surface)
                .shadow(color: shadowColor, radius: 1, y: 1)
                .shadow(color: shadowColor, radius: 14, y: 10)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.cardBorder, lineWidth: 1)
        }
        .overlay {
            if regular { edges }
        }
        .onHover { hovering = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: x.q))
    }

    /// The web's two-layer card shadow, ink at 4% (22% black in the dark).
    private var shadowColor: Color {
        colorScheme == .dark ? Color.onInk.opacity(0.22) : Color.inkStrong.opacity(0.04)
    }

    // MARK: Header

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                crumb.fixedSize()
                difficulty
                Spacer(minLength: 0)
                if regular { ShortcutsButton().padding(.trailing, -10) }
            }
            VStack(alignment: .leading, spacing: 0) {
                crumb
                HStack(spacing: 16) {
                    difficulty
                    Spacer(minLength: 0)
                    if regular { ShortcutsButton().padding(.trailing, -10) }
                }
            }
        }
        .font(webFont(13))
        .foregroundStyle(.muted)
    }

    /// Topic / section / number: the topic opens the topic's list, the section truncates.
    private var crumb: some View {
        HStack(spacing: 8) {
            Button(action: onTopic) {
                Text(verbatim: walk.chapterOf(x))
                    .frame(minHeight: 44)
            }
            .buttonStyle(CrumbStyle())
            .layoutPriority(2)
            if let section = Sessions.findLesson(x.lesson, in: walk.catalog)?.section.title {
                Text(verbatim: "/").foregroundStyle(.iconFaint).accessibilityHidden(true)
                Text(verbatim: section)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(section)
            }
            Text(verbatim: "/").foregroundStyle(.iconFaint).accessibilityHidden(true)
            Text(verbatim: x.number)
                .font(webFont(13, .semibold))
                .foregroundStyle(.inkStrong)
                .fixedSize()
                .layoutPriority(2)
                .accessibilityAddTraits(.isSelected)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Breadcrumb"))
    }

    private var difficulty: some View {
        HStack(spacing: 6) {
            DifficultyIcon(level: x.difficulty)
            Text(verbatim: QuestionMeta.DIFFICULTIES.first { $0.id == x.difficulty }?.label ?? "")
        }
        .frame(minHeight: 44)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    // MARK: The question

    private var titleSize: CGFloat { min(32, max(24, 14 + 0.026 * stageWidth)) }

    private var stage: some View {
        let w = stageWidth
        let size = titleSize
        let lines: CGFloat = regular ? 4 : 6
        return Text(verbatim: x.q)
            .font(.custom(TextStyle.Weight.semibold.postScriptName, size: size, relativeTo: .title))
            .tracking(-0.025 * size)
            .lineSpacing(size * 0.04)
            .multilineTextAlignment(.center)
            .foregroundStyle(.inkStrong)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 620)
            .padding(.horizontal, min(24, max(0, w * 0.03)))
            .frame(minHeight: revealed ? 0 : lines * size * 1.25 * typeScale)
            .frame(maxWidth: .infinity)
            .padding(.top, revealed ? min(32, max(20, w * 0.03)) : min(104, max(56, w * 0.13)))
            .padding(.bottom, revealed ? min(32, max(28, w * 0.04)) : min(120, max(64, w * 0.15)))
            .opacity(titleOpacity)
            .textSelection(.enabled)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHeading(.h1)
            .accessibilityFocused(titleFocused)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { stageWidth = $0 }
    }

    // MARK: The answer

    private var answer: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let points = x.keyPoints, !points.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    CardLabel(text: "Key points to remember")
                    KeyPointList(points: points)
                }
                .frame(maxWidth: readingWidth, alignment: .leading)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: "Key points to remember"))
            }
            if !note.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    CardLabel(text: "Your note")
                    Text(verbatim: note)
                        .font(webFont(15))
                        .lineSpacing(6)
                        .foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: readingWidth, alignment: .leading)
                .padding(.top, 20)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: "Your note"))
            }
            HStack(spacing: 8) {
                ToggleChip(icon: "doc.text", label: "Full answer", open: fullOpen, onToggle: onFull)
                if let label = MetaIcons.wordingsLabel(x) {
                    ToggleChip(icon: "bubble.left.and.bubble.right", label: label, open: waysOpen, onToggle: onWays)
                }
            }
            .padding(.top, 20)
            if fullOpen {
                VStack(alignment: .leading, spacing: 10) {
                    CardLabel(text: "Ideal answer")
                    AnswerText(text: x.a)
                        .font(webFont(16))
                        .lineSpacing(16 * 0.65 - 4)
                        .foregroundStyle(.ink)
                }
                .frame(maxWidth: readingWidth, alignment: .leading)
                .padding(.top, 20)
                .transition(Motion.transition(reduceMotion: reduceMotion))
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: "Ideal answer"))
            }
            if let variants = x.variants, !variants.isEmpty {
                Wordings(variants: variants, open: waysOpen, style: .page)
                    .frame(maxWidth: readingWidth, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 24)
        .overlay(alignment: .top) { Rectangle().fill(.cardBorder).frame(height: 1) }
    }

    // MARK: Actions

    /// Reveal (primary, solid green) at the left; the marks, the Coach and the menu at the right.
    /// On iPhone, Reveal fills the width and the icons wrap under it, as at 375 px.
    private var actions: some View {
        Group {
            if regular {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        revealButton
                        Spacer(minLength: 0)
                        marks
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        revealButton
                        marks.frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            } else {
                VStack(spacing: 6) {
                    revealButton
                    marks.frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
    }

    private var revealButton: some View {
        Button { onReveal(!revealed) } label: {
            HStack(spacing: 8) {
                Image(systemName: revealed ? "eye.slash" : "eye")
                    .font(.system(size: 15, weight: .medium))
                    .accessibilityHidden(true)
                Text(verbatim: revealed ? "Hide answer" : "Reveal answer")
            }
            .font(webFont(14.5, revealed ? .medium : .semibold))
            .padding(.leading, revealed ? 12 : 16)
            .padding(.trailing, revealed ? 16 : 20)
            .frame(maxWidth: !regular && !revealed ? .infinity : nil)
            .frame(minHeight: !regular && !revealed ? 48 : 44)
        }
        .buttonStyle(RevealStyle(revealed: revealed))
        .focused(focus, equals: .reveal)
        .accessibilityValue(Text(verbatim: revealed ? "Expanded" : "Collapsed"))
    }

    /// Crown, star, triangle: the student's original platform's order, then the Coach and the menu.
    private var marks: some View {
        HStack(spacing: 0) {
            ForEach(QuestionMeta.TAGS, id: \.id) { option in
                tagButton(option.id)
                if option.id == .mastered { starButton }
            }
            CardIconButton(label: "Ask Coach about this question", tooltip: "Ask Coach", toggle: nil, open: drilling, action: onCoach) { _ in
                CoachMark(size: 30).foregroundStyle(.brand)
            }
            .focused(focus, equals: .coach)
            .accessibilityValue(Text(verbatim: drilling ? "Expanded" : "Collapsed"))
            moreMenu
        }
        .padding(.trailing, -10)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func tagButton(_ id: QuestionMeta.Tag) -> some View {
        let on = progress.state.tags[x.id] == id
        let ui = TagUI.of(id)
        return CardIconButton(label: ui.icon.accessibilityLabel(on: on), tooltip: ui.icon.tooltip(on: on), toggle: on, open: false) {
            withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) { progress.toggleTag(x.id, id) }
        } icon: { lit in
            MarkIcon(ui.icon, size: 30, filled: on && ui.filled)
                .foregroundStyle(on ? Color(ui.mark) : lit ? Color.inkStrong : .iconMuted)
        }
    }

    private var starButton: some View {
        let starred = progress.state.starred[x.id] == true
        return CardIconButton(label: StudyMark.star.accessibilityLabel(on: starred), tooltip: StudyMark.star.tooltip(on: starred), toggle: starred, open: false) {
            withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) { progress.toggleStar(x.id) }
        } icon: { lit in
            MarkIcon(.star, size: 30, filled: starred, fillColor: Color.markStarFill)
                .foregroundStyle(starred ? Color.markStar : lit ? Color.inkStrong : .iconMuted)
        }
    }

    /// "…": Leave a note, Add to set and Report a problem; on the student's own question, Edit and
    /// Delete in place of Report.
    private var moreMenu: some View {
        Menu {
            ForEach(QuestionMoreAction.actions(own: progress.state.mine[x.id] != nil), id: \.self) { action in
                Button(action.label(hasNote: !note.isEmpty), systemImage: action.symbol, role: action == .delete ? .destructive : nil) {
                    switch action {
                    case .note: onDialog(.note)
                    case .set: onDialog(.set)
                    case .edit: onDialog(.edit)
                    case .delete: onDelete()
                    case .report: onDialog(.report)
                    }
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(.brand)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(Text(verbatim: "More actions"))
    }

    // MARK: Edges

    /// The card's side edges step back and next for the pointer (32 pt strips, shown while the
    /// card is pointed at); the keyboard has the buttons and the arrow keys.
    private var edges: some View {
        HStack(spacing: 0) {
            if let prev = walk.neighbor(-1) {
                CardEdge(side: .leading, shown: hovering) { onStep(prev) }
            }
            Spacer(minLength: 0)
            if let next = walk.neighbor(1) {
                CardEdge(side: .trailing, shown: hovering) { onStep(next) }
            }
        }
        .accessibilityHidden(true)
    }
}

/// `.question-card-label`: 13 pt semibold Muted.
private struct CardLabel: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(webFont(13, .semibold))
            .foregroundStyle(.muted)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One of the card's 44 pt round icon buttons: a mark (a toggle), the Coach. Under the pointer the
/// icon grows (`.mark-icon`) and an unpressed mark darkens.
private struct CardIconButton<Icon: View>: View {
    let label: String
    let tooltip: String
    let toggle: Bool?
    let open: Bool
    let action: () -> Void
    @ViewBuilder let icon: (_ lit: Bool) -> Icon

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            icon(hovering)
                .markGrow(pressed: toggle == true, lit: hovering || open)
                .motion(Motion.feedback, value: hovering)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(RingButtonStyle(ring: Circle()))
        .focusEffectDisabled()
        .onHover { hovering = $0 }
        .help(tooltip)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityAddTraits(toggle == nil ? [] : toggle == true ? [.isToggle, .isSelected] : .isToggle)
        #if os(iOS)
        .accessibilityShowsLargeContentViewer { Text(verbatim: label) }
        #endif
    }
}

/// A side edge of the card: a chevron in a full-height strip, quiet until the card is pointed at,
/// tinted under the pointer.
private struct CardEdge: View {
    let side: HorizontalEdge
    let shown: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: side == .leading ? "chevron.left" : "chevron.right")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(hovering ? Color.inkStrong : .iconMuted)
                .frame(width: 32)
                .frame(maxHeight: .infinity)
                .background {
                    UnevenRoundedRectangle(
                        topLeadingRadius: side == .leading ? 15 : 0, bottomLeadingRadius: side == .leading ? 15 : 0,
                        bottomTrailingRadius: side == .trailing ? 15 : 0, topTrailingRadius: side == .trailing ? 15 : 0,
                        style: .continuous
                    )
                    .fill(hovering ? Color.row : .clear)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .opacity(shown ? 1 : 0)
        .motion(Motion.feedback, value: shown)
        .motion(Motion.feedback, value: hovering)
        .onHover { hovering = $0 }
        .padding(1)
    }
}

// MARK: - Back / N of M / Next

/// Inside the card at its foot (iPad and Mac): Back at the left, the position in the middle, Next
/// at the right, over a hairline.
private struct StepsRow: View {
    let walk: QuestionWalk
    let revealed: Bool
    let onStep: (Question) -> Void

    var body: some View {
        HStack(spacing: 12) {
            StepButton(kind: .back, target: walk.neighbor(-1), primary: false, fill: false, onStep: onStep)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: walk.position)
                .font(webFont(13))
                .monospacedDigit()
                .foregroundStyle(.muted)
                .lineLimit(1)
                .fixedSize()
            StepButton(kind: .next, target: walk.neighbor(1), primary: revealed, fill: false, onStep: onStep)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.top, 16)
        .overlay(alignment: .top) { Rectangle().fill(.cardBorder).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Previous and next question"))
    }
}

/// iPhone: the same, as a bar fixed at the bottom of the screen, buttons sharing the width.
private struct StepsBar: View {
    let walk: QuestionWalk
    let revealed: Bool
    let onStep: (Question) -> Void

    var body: some View {
        HStack(spacing: 10) {
            StepButton(kind: .back, target: walk.neighbor(-1), primary: false, fill: true, onStep: onStep)
            Text(verbatim: walk.position)
                .font(webFont(13))
                .monospacedDigit()
                .foregroundStyle(.muted)
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: 64)
            StepButton(kind: .next, target: walk.neighbor(1), primary: revealed, fill: true, onStep: onStep)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 16)
        .background(.surface)
        .overlay(alignment: .top) { Rectangle().fill(.cardBorder).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Previous and next question"))
    }
}

private struct StepButton: View {
    enum Kind { case back, next }
    let kind: Kind
    let target: Question?
    /// Next once the answer is showing: the main action.
    let primary: Bool
    /// iPhone's bar: the buttons share the width, 48 pt tall.
    let fill: Bool
    let onStep: (Question) -> Void

    var body: some View {
        Button { if let target { onStep(target) } } label: {
            HStack(spacing: 8) {
                if kind == .back { arrow("arrow.left") }
                Text(verbatim: kind == .back ? "Back" : "Next")
                if kind == .next { arrow("arrow.right") }
            }
            .font(webFont(14, primary && target != nil ? .semibold : .medium))
            .padding(.leading, kind == .back ? 12 : 16)
            .padding(.trailing, kind == .back ? 16 : 12)
            .frame(maxWidth: fill ? .infinity : nil)
            .frame(minHeight: fill ? 48 : 44)
        }
        .buttonStyle(StepStyle(primary: primary && target != nil))
        .disabled(target == nil)
        .accessibilityLabel(Text(verbatim: label))
    }

    private var label: String {
        guard let target else { return kind == .back ? "Back" : "Next" }
        return kind == .back ? "Back to the previous question: \(target.q)" : "Next question: \(target.q)"
    }

    private func arrow(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 13, weight: .semibold))
            .accessibilityHidden(true)
    }
}

// MARK: - Shortcuts

/// "Shortcuts" on the card's header (iPad and Mac): a small popover listing the page's keys.
private struct ShortcutsButton: View {
    @State private var open = false

    var body: some View {
        Button { open.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: "keyboard")
                    .font(.system(size: 13, weight: .regular))
                    .accessibilityHidden(true)
                Text(verbatim: "Shortcuts")
            }
            .font(webFont(12.5))
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
        }
        .buttonStyle(TopRowStyle(muted: true, open: open))
        .accessibilityValue(Text(verbatim: open ? "Expanded" : "Collapsed"))
        .popover(isPresented: $open, arrowEdge: .top) {
            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 10) {
                GridRow {
                    HStack(spacing: 4) {
                        Kbd(text: "←").accessibilityLabel(Text(verbatim: "Left arrow"))
                        Kbd(text: "→").accessibilityLabel(Text(verbatim: "Right arrow"))
                    }
                    Text(verbatim: "Previous or next question")
                }
                GridRow {
                    Kbd(text: "Space")
                    Text(verbatim: "Reveal or hide the answer")
                }
                GridRow {
                    Kbd(text: "Esc")
                    Text(verbatim: "Close the Coach")
                }
            }
            .font(webFont(13))
            .foregroundStyle(.ink)
            .padding(16)
            .fixedSize()
            .presentationCompactAdaptation(.popover)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: "Keyboard shortcuts"))
        }
    }
}

/// `.question-keys kbd`: a key cap.
private struct Kbd: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(webFont(12, .medium))
            .foregroundStyle(.inkStrong)
            .padding(.horizontal, 6)
            .frame(minWidth: 24, minHeight: 22)
            .background(RoundedRectangle(cornerRadius: 6).fill(.page))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.cardBorderHover, lineWidth: 1))
    }
}

// MARK: - Filters panel and the Browsing line

/// The question page's Filters: which list this is (the Browsing line, its filters removable, Show
/// all) and the list's own filter buttons, so filters change without going back to the list.
private struct FiltersPanel: View {
    let walk: QuestionWalk
    let position: String
    let apply: ((inout QuestionView) -> Void) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            BrowsingLine(
                scope: walk.scope,
                filters: walk.filters,
                position: position,
                onRemove: { chip in apply { QuestionWalk.remove(chip, from: &$0) } },
                onShowAll: showAll
            )
            if walk.controls {
                VStack(alignment: .leading, spacing: 12) {
                    FilterButtons(
                        facets: facets,
                        starred: walk.view.starred,
                        onToggle: { key, id in apply { QuestionWalk.toggle(key, id, in: &$0) } },
                        onStarred: { apply { $0.starred.toggle() } }
                    )
                    if on > 0 {
                        Button("Clear all") {
                            apply {
                                $0.tiers = []
                                $0.difficulties = []
                                $0.scores = []
                                $0.tags = []
                                $0.starred = false
                            }
                        }
                        .buttonStyle(LinkTextStyle(size: 12))
                    }
                }
                .padding(.top, 12)
                .overlay(alignment: .top) { Rectangle().fill(.cardBorder).frame(height: 1) }
            }
        }
        .sensoryFeedback(.selection, trigger: walk.view)
    }

    /// "Show all in …": every filter and the search dropped, the sort kept, the question kept.
    private var showAll: (() -> Void)? {
        guard walk.showAll else { return nil }
        let apply = apply
        return { apply(QuestionWalk.showAll) }
    }

    private var on: Int {
        let v = walk.view
        return v.tiers.count + v.difficulties.count + v.scores.count + v.tags.count + (v.starred ? 1 : 0)
    }

    /// Frequency, Difficulty, Score and Your tags, as the list page's facets (Sometimes asked only
    /// at Comprehensive depth).
    private var facets: [FilterControls.Facet] {
        let v = walk.view
        return [
            FilterControls.Facet(
                key: "tiers", label: "Frequency",
                options: QuestionMeta.LIST_TIERS.filter { walk.depth == "comprehensive" || $0.id != .sometimes }
                    .map { .init(id: $0.id.rawValue, label: $0.label, icon: AnyView(TierIcon(tier: $0.id))) },
                selected: v.tiers.map(\.rawValue)),
            FilterControls.Facet(
                key: "difficulties", label: "Difficulty",
                options: QuestionMeta.DIFFICULTIES.map { .init(id: $0.id.rawValue, label: $0.label, icon: AnyView(DifficultyIcon(level: $0.id))) },
                selected: v.difficulties.map(\.rawValue)),
            FilterControls.Facet(
                key: "scores", label: "Score",
                options: QuestionMeta.SCORE_BANDS.map { .init(id: $0.id.rawValue, label: $0.label, icon: AnyView(ScoreDot(band: $0.id))) },
                selected: v.scores.map(\.rawValue)),
            FilterControls.Facet(
                key: "tags", label: "Your tags",
                options: QuestionMeta.TAGS.map { .init(id: $0.id.rawValue, label: $0.label, icon: AnyView(TagIcon(tag: $0.id, on: v.tags.contains($0.id)))) },
                selected: v.tags.map(\.rawValue)),
        ]
    }
}

/// "Browsing: Accounting · Hard · Always asked — 12 of 45 · Show all in Accounting": which list
/// Back, Next and Contents walk. Without `onRemove` (in Contents) the line only reports.
private struct BrowsingLine: View {
    let scope: String
    let filters: [QuestionWalk.Filter]
    let position: String
    var onRemove: ((QuestionWalk.Chip) -> Void)? = nil
    var onShowAll: (() -> Void)? = nil

    var body: some View {
        WrapLayout(spacing: 8, lineSpacing: 6) {
            Text(verbatim: "Browsing:")
            Text(verbatim: scope).font(webFont(12.5, .medium)).foregroundStyle(.inkStrong)
            ForEach(filters, id: \.key) { f in chip(f) }
            Text(verbatim: "—").accessibilityHidden(true)
            Text(verbatim: position).monospacedDigit()
            if let onShowAll {
                Text(verbatim: "·").accessibilityHidden(true)
                Button("Show all in \(scope)", action: onShowAll)
                    .buttonStyle(LinkTextStyle(size: 12.5, color: .inkStrong))
            }
        }
        .font(webFont(12.5))
        .foregroundStyle(.muted)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Browsing"))
    }

    private func chip(_ f: QuestionWalk.Filter) -> some View {
        HStack(spacing: 6) {
            icon(f.chip)
            Text(verbatim: f.label)
            if let onRemove {
                Button { onRemove(f.chip) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.iconMuted)
                        .frame(width: 16, height: 16)
                        // The web's 16 px ×: the target grows to 44 pt around it.
                        .padding(14)
                        .contentShape(Rectangle())
                        .padding(-14)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: "Remove \(f.label)"))
            }
        }
        .font(webFont(12))
        .foregroundStyle(.ink)
        .padding(.leading, 10)
        .padding(.trailing, onRemove == nil ? 10 : 4)
        .frame(minHeight: 24)
        .background(Capsule().fill(.tab))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func icon(_ chip: QuestionWalk.Chip) -> some View {
        switch chip {
        case .concept:
            Image(systemName: "scope").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
        case .query: EmptyView()
        case .tier(let t): TierIcon(tier: t)
        case .difficulty(let d): DifficultyIcon(level: d)
        case .score(let b): ScoreDot(band: b)
        case .tag(let t): TagIcon(tag: t, on: true)
        case .starred:
            MarkIcon(.star, size: 14, lineWidth: 2).foregroundStyle(.star)
        }
    }
}

// MARK: - Contents

/// Every question in the walk, searchable, the current one marked; another topic can be looked at
/// without leaving this question until one is picked.
private struct ContentsPanel: View {
    let walk: QuestionWalk
    /// In a sheet (iPhone): a navigation bar with the title and Close, in place of the web's header.
    let chrome: Bool
    let onPick: (Question) -> Void
    let onSwitch: (String, Question) -> Void
    let onClose: () -> Void

    @Environment(ProgressStore.self) private var progress
    @Environment(\.isRegularWidth) private var regular
    @State private var query = ""
    /// Narrows only this panel; picking still steps through the full walk after.
    @State private var starredOnly = false
    @State private var shownTopic: String?
    @FocusState private var findFocused: Bool
    @ScaledMetric(relativeTo: .caption) private var numberColumn: CGFloat = 62

    private var topic: String { shownTopic ?? walk.topic }
    private var otherTopic: Bool { topic != walk.topic }

    var body: some View {
        if chrome {
            NavigationStack {
                panel
                    .navigationTitle(Text(verbatim: "Contents"))
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close", systemImage: "xmark", action: onClose)
                                .accessibilityLabel(Text(verbatim: "Close contents"))
                        }
                    }
            }
        } else {
            VStack(spacing: 0) {
                HStack {
                    Text(verbatim: "Contents")
                        .font(webFont(15, .semibold))
                        .foregroundStyle(.inkStrong)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.iconMuted)
                            .frame(width: touchScreen ? 44 : 28, height: touchScreen ? 44 : 28)
                    }
                    .buttonStyle(ContentsRowStyle(current: false))
                    .padding(.trailing, touchScreen ? -8 : 0)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityLabel(Text(verbatim: "Close contents"))
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 12)
                panel
            }
            .background(.surface)
            .task { findFocused = true }
        }
    }

    private var panel: some View {
        let shownList = otherTopic ? walk.listFor(topic) : walk.list
        let q = Utils.normalize(Utils.trim(query))
        let shownIndices = shownList.indices.filter { i in
            let x = shownList[i]
            return (!starredOnly || progress.state.starred[x.id] == true)
                && (q.isEmpty || Utils.normalize("\(x.number) \(x.q)").utf8.firstRange(of: q.utf8) != nil)
        }
        let items = shownIndices.indices.map { n in
            ContentsItem(n: n, i: shownIndices[n], x: shownList[shownIndices[n]])
        }
        let multiTopic = Set(shownList.map(walk.chapterOf)).count > 1
        let count = shownList.count
        return VStack(alignment: .leading, spacing: 0) {
            topicPicker
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
            BrowsingLine(
                scope: otherTopic ? topic : walk.scope,
                filters: walk.filters,
                position: "\(count.formatted()) \(count == 1 ? "question" : "questions")"
            )
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
            HStack(spacing: 8) {
                findField
                starredToggle
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            ScrollViewReader { scroller in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(items) { item in
                            let n = item.n
                            let i = item.i
                            let x = item.x
                            let chapter = walk.chapterOf(x)
                            if multiTopic && q.isEmpty && (n == 0 || walk.chapterOf(items[n - 1].x) != chapter) {
                                Text(verbatim: chapter)
                                    .font(webFont(11.5, .medium))
                                    .foregroundStyle(.muted)
                                    .padding(.horizontal, 8)
                                    .padding(.top, 16)
                                    .padding(.bottom, 4)
                                    .accessibilityAddTraits(.isHeader)
                            }
                            row(x, current: !otherTopic && i == walk.index) {
                                if otherTopic { onSwitch(topic, x) } else { onPick(x) }
                            }
                            .id(x.id)
                        }
                        if items.isEmpty {
                            Text(verbatim: starredOnly && q.isEmpty ? "No starred questions in this list yet." : "No question matches that.")
                                .font(webFont(13))
                                .foregroundStyle(.cardBody)
                                .padding(.horizontal, 8)
                                .padding(.top, 16)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                .onAppear { scroller.scrollTo(walk.open.id, anchor: .center) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ x: Question, current: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(verbatim: x.number)
                    .font(webFont(12, .medium))
                    .monospacedDigit()
                    .foregroundStyle(.muted)
                    .lineLimit(1)
                    .frame(width: numberColumn, alignment: .leading)
                Text(verbatim: x.q)
                    .font(webFont(13, current ? .medium : .regular))
                    .foregroundStyle(current ? Color.inkStrong : .ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if progress.state.starred[x.id] == true {
                    MarkIcon(.star, size: 14, filled: true, fillColor: Color.markStar)
                        .foregroundStyle(.markStar)
                        .accessibilityHidden(false)
                        .accessibilityLabel(Text(verbatim: "Starred"))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .frame(minHeight: touchScreen ? 44 : 0)
        }
        .buttonStyle(ContentsRowStyle(current: current))
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    /// The web's topic `<select>` (named "Topic") as the system's: the walk's own scope first when
    /// it isn't a topic (My questions), then every topic in order, the current one checked.
    private var topicPicker: some View {
        let topics = walk.catalog.chapters.map(\.name)
        let options = (topics.contains(walk.topic) ? [] : [walk.topic]) + topics
        return Picker("Topic", selection: Binding(get: { topic }, set: { shownTopic = $0 })) {
            ForEach(options, id: \.self) { Text(verbatim: $0).tag($0) }
        }
        .systemSelect()
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var findField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.searchIcon)
                .accessibilityHidden(true)
            TextField(text: $query, prompt: Text(verbatim: "Find a question or number").foregroundStyle(Color.searchPlaceholder)) {
                Text(verbatim: "Find a question")
            }
            .textFieldStyle(.plain)
            .font(webFont(regular ? 13 : 16))
            .foregroundStyle(.ink)
            .focused($findFocused)
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .autocorrectionDisabled()
        }
        .padding(.horizontal, 12)
        .frame(minHeight: touchScreen ? 44 : 36)
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(findFocused ? Color.focus : .controlBorder, lineWidth: findFocused ? 2 : 1))
    }

    private var starredToggle: some View {
        Button { starredOnly.toggle() } label: {
            HStack(spacing: 6) {
                MarkIcon(.star, size: 14, filled: starredOnly, fillColor: Color.markStarFill, lineWidth: 2)
                Text(verbatim: "Starred")
            }
            .font(webFont(12.5, starredOnly ? .medium : .regular))
            .foregroundStyle(starredOnly ? Color.star : .ink)
            .padding(.horizontal, 10)
            .frame(minHeight: touchScreen ? 44 : 36)
            .background(RoundedRectangle(cornerRadius: 8).fill(starredOnly ? Color.star.opacity(0.1) : .clear))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(starredOnly ? Color.star : .controlBorder, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityAddTraits(starredOnly ? [.isToggle, .isSelected] : .isToggle)
    }
}

/// One row Contents shows: its place among the rows shown (`n`), the question's place in the list
/// (`i`), and the question.
private struct ContentsItem: Identifiable {
    let n: Int
    let i: Int
    let x: Question
    var id: String { x.id }
}

/// The web's Contents drawer (iPad and Mac): 420 pt at the right edge over a dimmed page, sliding
/// in; a press outside or Escape closes it.
private struct ContentsDrawer<Panel: View>: View {
    let onClose: () -> Void
    @ViewBuilder let panel: Panel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        ZStack(alignment: .trailing) {
            // The web's `backdrop:bg-black/25`.
            Color.scrim.opacity(shown ? 1 : 0)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
                .accessibilityHidden(true)
            if shown {
                panel
                    .frame(width: 420)
                    .frame(maxHeight: .infinity)
                    .overlay(alignment: .leading) { Rectangle().fill(.cardBorder).frame(width: 1) }
                    .shadow(color: Color.inkStrong.opacity(0.1), radius: 16, x: -4)
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing))
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text(verbatim: "Contents"))
                    .accessibilityAddTraits(.isModal)
            }
        }
        .onAppear { withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { shown = true } }
        .onKeyPress(.escape) {
            onClose()
            return .handled
        }
    }
}

// MARK: - The docked Coach

/// The Coach docked at the right edge beside the card (iPad and Mac): full height, the page's
/// background, a hairline at its left edge, and that edge a grip that drags its width (340 pt to
/// 60% of the window; ← → move it 16 pt, 48 with Shift; Home and End go to the narrowest and widest;
/// Return or a double click resets). The width is remembered.
private struct CoachDock<Content: View>: View {
    let pageWidth: CGFloat
    @ViewBuilder let content: Content

    @AppStorage("coach-panel-width") private var saved: Double?
    @State private var dragFrom: CGFloat?
    @State private var dragging: CGFloat?
    @State private var hovering = false
    @FocusState private var gripFocused: Bool

    private var maxWidth: CGFloat { CoachWidth.maxWidth(pageWidth) }
    private func fit(_ w: CGFloat) -> CGFloat { CoachWidth.fit(w, window: pageWidth) }
    private var width: CGFloat { dragging ?? CoachWidth.shown(saved: saved, window: pageWidth) }

    var body: some View {
        content
            .frame(width: width)
            .frame(maxHeight: .infinity)
            .background(.page)
            .overlay(alignment: .leading) {
                Rectangle().fill(.cardBorder).frame(width: 1)
            }
            .overlay(alignment: .leading) { grip }
    }

    private var grip: some View {
        let lit = hovering || gripFocused || dragging != nil
        return ZStack(alignment: .leading) {
            Rectangle().fill(lit ? Color.focus : .clear).frame(width: 3)
            RoundedRectangle(cornerRadius: 1)
                .fill(.cardBorderHover)
                .frame(width: 2, height: 28)
                .offset(x: 5)
        }
        .frame(width: 12)
        .frame(maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        #if os(macOS)
        .pointerStyle(.columnResize)
        #endif
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    let from = dragFrom ?? width
                    dragFrom = from
                    dragging = fit(from - value.translation.width)
                }
                .onEnded { _ in
                    if let dragging { saved = Double(dragging) }
                    dragging = nil
                    dragFrom = nil
                }
        )
        .onTapGesture(count: 2) { saved = nil }
        .focusable()
        .focused($gripFocused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.leftArrow, .rightArrow, .home, .end, .return]) { press in
            let step: CGFloat = press.modifiers.contains(.shift) ? 48 : 16
            switch press.key {
            case .leftArrow: saved = Double(fit(width + step))
            case .rightArrow: saved = Double(fit(width - step))
            case .home: saved = Double(CoachWidth.MIN)
            case .end: saved = Double(maxWidth)
            default: saved = nil
            }
            return .handled
        }
        .help("Drag to resize. Arrow keys work too; double-click resets.")
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: "Coach width"))
        .accessibilityValue(Text(verbatim: "\(Int(width))"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: saved = Double(fit(width + 16))
            case .decrement: saved = Double(fit(width - 16))
            @unknown default: break
            }
        }
    }
}

/// The docked Coach's width rules (QuestionDetail.tsx:604-615): 340 pt at the narrowest, 60% of
/// the window at the widest; without a remembered width, 30% of the window between 340 and 440.
enum CoachWidth {
    static let MIN: CGFloat = 340

    static func maxWidth(_ window: CGFloat) -> CGFloat { max(MIN, (window * 0.6).rounded()) }

    static func fit(_ width: CGFloat, window: CGFloat) -> CGFloat {
        min(maxWidth(window), max(MIN, width.rounded()))
    }

    /// The width shown: the remembered one (340 or more) within the window's 60%, else the default.
    static func shown(saved: Double?, window: CGFloat) -> CGFloat {
        if let saved, saved >= Double(MIN) { return min(CGFloat(saved), maxWidth(window)) }
        return min(min(440, max(MIN, window * 0.3)), maxWidth(window))
    }
}

/// The question's … menu, in the web's order: Leave a note (Edit your note once there is one), Add
/// to set…, then Report a problem; on the student's own question, Edit and Delete in its place.
enum QuestionMoreAction: Hashable, Sendable {
    case note, set, edit, delete, report

    static func actions(own: Bool) -> [QuestionMoreAction] {
        own ? [.note, .set, .edit, .delete] : [.note, .set, .report]
    }

    func label(hasNote: Bool) -> String {
        switch self {
        case .note: hasNote ? "Edit your note" : "Leave a note"
        case .set: "Add to set…"
        case .edit: "Edit question"
        case .delete: "Delete question"
        case .report: "Report a problem"
        }
    }

    var symbol: String {
        switch self {
        case .note: "square.and.pencil"
        case .set: "text.badge.plus"
        case .edit: "pencil.line"
        case .delete: "trash"
        case .report: "flag"
        }
    }
}

// MARK: - Note

/// "Leave a note" (or edit it): a private note on the question. Saved on Save; Delete note clears
/// one already saved; saving it blank removes it.
private struct NoteSheet: View {
    let question: Question
    let note: String

    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @State private var draft: String
    @FocusState private var focused: Bool
    @ScaledMetric(relativeTo: .body) private var fieldHeight: CGFloat = 130

    init(question: Question, note: String) {
        self.question = question
        self.note = note
        _draft = State(initialValue: note)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    TextEditor(text: $draft)
                        .font(webFont(regular ? 14 : 16))
                        .foregroundStyle(.ink)
                        .scrollContentBackground(.hidden)
                        .focused($focused)
                        .frame(minHeight: fieldHeight)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(alignment: .topLeading) {
                            if draft.isEmpty {
                                Text(verbatim: "What to remember, a mistake you made, how you'd say it…")
                                    .font(webFont(regular ? 14 : 16))
                                    .foregroundStyle(Color.placeholder)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 14)
                                    .accessibilityHidden(true)
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: 8).fill(.surface))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(focused ? Color.focus : .controlBorder, lineWidth: focused ? 2 : 1))
                        .accessibilityLabel(Text(verbatim: "Note"))
                        .accessibilityHint(Text(verbatim: Self.hint))
                        .onChange(of: draft) { _, text in
                            let kept = Progress.slice(text, Progress.LIMITS.note)
                            if kept != text { draft = kept }
                        }
                    Text(verbatim: Self.hint)
                        .font(webFont(12))
                        .foregroundStyle(.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityHidden(true)
                    if !note.isEmpty {
                        Button { save("") } label: {
                            Text(verbatim: "Delete note").foregroundStyle(.weak)
                        }
                        .buttonStyle(.quiet)
                        .padding(.top, 14)
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(Text(verbatim: "Your note on \(question.number)"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(draft) }
                        .keyboardShortcut(.return, modifiers: .command)
                }
            }
        }
        .tint(.brand)
        .presentationSizing(.form)
        .interactiveDismissDisabled(draft != note)
        .task { if !focused { focused = true } }
    }

    @Environment(\.isRegularWidth) private var regular

    static let hint = "Private to you and saved on this device. The Coach sees it when you practice this question."

    private func save(_ text: String) {
        progress.setNote(question.id, text)
        dismiss()
    }
}

// MARK: - Styles and pieces

/// The iPhone bar's Filters and Contents and the card's Shortcuts (the web's top-row buttons): no fill at rest, Row Tint
/// and Ink Strong under the pointer or a finger, a 10 pt radius.
private struct TopRowStyle: ButtonStyle {
    let muted: Bool
    var open = false

    func makeBody(configuration: Configuration) -> some View {
        TopRowLabel(configuration: configuration, muted: muted, open: open)
    }
}

private struct TopRowLabel: View {
    let configuration: ButtonStyleConfiguration
    let muted: Bool
    let open: Bool
    @State private var hovering = false

    var body: some View {
        let lit = hovering || configuration.isPressed || open
        configuration.label
            .foregroundStyle(lit ? Color.inkStrong : muted ? .muted : .ink)
            .background(RoundedRectangle(cornerRadius: 10).fill(lit ? Color.row : .clear))
            .contentShape(Rectangle())
            .motion(Motion.feedback, value: lit)
            .onHover { hovering = $0 }
            .modifier(FocusRing(ring: RoundedRectangle(cornerRadius: 10)))
    }
}

/// The breadcrumb's topic: Muted, Ink Strong and underlined under the pointer.
private struct CrumbStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CrumbLabel(configuration: configuration)
    }
}

private struct CrumbLabel: View {
    let configuration: ButtonStyleConfiguration
    @State private var hovering = false

    var body: some View {
        let lit = hovering || configuration.isPressed
        configuration.label
            .foregroundStyle(lit ? Color.inkStrong : .muted)
            .underline(lit)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .modifier(FocusRing(ring: RoundedRectangle(cornerRadius: 4)))
    }
}

/// Reveal answer: a solid Bankers' Green pill; Hide answer: a quiet Row Tint pill.
private struct RevealStyle: ButtonStyle {
    let revealed: Bool

    func makeBody(configuration: Configuration) -> some View {
        RevealLabel(configuration: configuration, revealed: revealed)
    }
}

private struct RevealLabel: View {
    let configuration: ButtonStyleConfiguration
    let revealed: Bool
    @State private var hovering = false

    var body: some View {
        let lit = hovering || configuration.isPressed
        configuration.label
            .foregroundStyle(revealed ? Color.ink : .page)
            .background {
                if revealed {
                    Capsule().fill(lit ? Color.tab : .row)
                } else {
                    Capsule().fill(.brand).brightness(lit ? -0.05 : 0)
                }
            }
            .contentShape(Capsule())
            .motion(Motion.feedback, value: lit)
            .onHover { hovering = $0 }
            .modifier(FocusRing(ring: Capsule()))
    }
}

/// Back and Next: a Surface pill with a Hairline Hover outline; Next once the answer shows is the
/// solid green one. Disabled at the ends, faded to 40%.
private struct StepStyle: ButtonStyle {
    let primary: Bool

    func makeBody(configuration: Configuration) -> some View {
        StepLabel(configuration: configuration, primary: primary)
    }
}

private struct StepLabel: View {
    let configuration: ButtonStyleConfiguration
    let primary: Bool
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        let lit = isEnabled && (hovering || configuration.isPressed)
        configuration.label
            .foregroundStyle(primary ? Color.page : .inkStrong)
            .background {
                if primary {
                    Capsule().fill(.brand).brightness(lit ? -0.05 : 0)
                } else {
                    Capsule().fill(lit ? Color.row : .surface)
                        .overlay(Capsule().strokeBorder(.cardBorderHover, lineWidth: 1))
                }
            }
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.4)
            .motion(Motion.feedback, value: lit)
            .motion(Motion.feedback, value: primary)
            .onHover { hovering = $0 }
            .modifier(FocusRing(ring: Capsule()))
    }
}

/// A Contents row: Tab fill when current, Row Tint under the pointer.
private struct ContentsRowStyle: ButtonStyle {
    let current: Bool

    func makeBody(configuration: Configuration) -> some View {
        ContentsRowLabel(configuration: configuration, current: current)
    }
}

private struct ContentsRowLabel: View {
    let configuration: ButtonStyleConfiguration
    let current: Bool
    @State private var hovering = false

    var body: some View {
        let lit = hovering || configuration.isPressed
        configuration.label
            .background(RoundedRectangle(cornerRadius: 6).fill(current ? Color.tab : lit ? .row : .clear))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .modifier(FocusRing(ring: RoundedRectangle(cornerRadius: 6)))
    }
}

/// A text link (Show all in …, Clear all): underlined under the pointer.
private struct LinkTextStyle: ButtonStyle {
    let size: CGFloat
    var color: Color = .muted

    func makeBody(configuration: Configuration) -> some View {
        LinkTextLabel(configuration: configuration, size: size, color: color)
    }
}

private struct LinkTextLabel: View {
    let configuration: ButtonStyleConfiguration
    let size: CGFloat
    let color: Color
    @State private var hovering = false

    var body: some View {
        let lit = hovering || configuration.isPressed
        configuration.label
            .font(webFont(size))
            .foregroundStyle(lit ? Color.inkStrong : color)
            .underline(lit)
            #if os(iOS)
            .frame(minHeight: 44)
            #endif
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .modifier(FocusRing(ring: RoundedRectangle(cornerRadius: 4)))
    }
}

/// A button drawing only its label, with DESIGN.md's focus ring in `ring`'s shape.
private struct RingButtonStyle<Ring: InsettableShape>: ButtonStyle {
    let ring: Ring

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(FocusRing(ring: ring))
    }
}

/// DESIGN.md's ring: 2 pt Progress Green, 3 pt outside the control, never animated.
private struct FocusRing<Ring: InsettableShape>: ViewModifier {
    let ring: Ring
    @Environment(\.isFocused) private var isFocused

    func body(content: Content) -> some View {
        content
            .focusEffectDisabled()
            .overlay {
                if isFocused { ring.strokeBorder(Color.focus, lineWidth: 2).padding(-5) }
            }
    }
}

/// Lays its items out left to right and wraps them, each line's items centered on one another (the
/// web's `flex flex-wrap items-center`).
private struct WrapLayout: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, arrange(bounds.width, subviews).frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var lines: [[(index: Int, size: CGSize)]] = [[]]
        var x: CGFloat = 0
        for (index, view) in subviews.enumerated() {
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0 && x + size.width > width {
                lines.append([])
                x = 0
            }
            lines[lines.count - 1].append((index, size))
            x += size.width + spacing
        }
        var frames = Array(repeating: CGRect.zero, count: subviews.count)
        var y: CGFloat = 0, widest: CGFloat = 0
        for line in lines where !line.isEmpty {
            let height = line.map(\.size.height).max() ?? 0
            var x: CGFloat = 0
            for item in line {
                frames[item.index] = CGRect(x: x, y: y + (height - item.size.height) / 2, width: item.size.width, height: item.size.height)
                x += item.size.width + spacing
            }
            widest = max(widest, x - spacing)
            y += height + lineSpacing
        }
        return (frames, CGSize(width: max(widest, 0), height: max(y - lineSpacing, 0)))
    }
}

/// The web's 44 px minimum for controls on phones and touch screens (index.css:2250-2257): every
/// iPhone and iPad; the Mac keeps the web's pointer sizes.
#if os(iOS)
private let touchScreen = true
#else
private let touchScreen = false
#endif

/// Inter at a web pixel size, scaling with Dynamic Type.
private func webFont(_ size: CGFloat, _ weight: TextStyle.Weight = .regular) -> Font {
    .custom(weight.postScriptName, size: size, relativeTo: size >= 15 ? .body : size >= 13 ? .subheadline : .caption)
}

#Preview {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    let router = Router()
    NavigationStack {
        QuestionDetailView(number: "ACC-1", list: QuestionView())
    }
    .environment(\.content, catalog)
    .environment(ProgressStore(fileURL: nil))
    .environment(RoleStore(defaults: nil))
    .environment(DraftStore(defaults: nil))
    .environment(router)
    .environment(CoachBridge(router: router, chats: ChatStore(fileURL: nil)))
}
