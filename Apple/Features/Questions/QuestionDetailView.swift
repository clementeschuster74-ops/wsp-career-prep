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
// Order, top to bottom, as on the web: the bar (back to Questions, Filters, Contents), then the
// card, one fixed frame in every state: its top row (the breadcrumb, or on iPhone the number and
// topic, with the difficulty, the last-result chip and the Note chip), the question with a quiet
// "Other wordings" toggle under it, and once revealed the answer as one reading column (Key points,
// the Coaching tip, then three disclosures that open on their own: Full answer, How to structure
// it, Your past attempts), scrolling inside the card and fading at its edges; then the action row
// (Reveal answer at the left; Mastered, Star, Weak, Ask Coach and … at the right: the marks silver
// until set, Ask Coach and … always Prep Cyan, owner 2026-10-24; Ask Coach opens the regular AI
// Coach chat with the question attached, owner 2026-10-29), then Back / N of M / Next. The card's
// side edges step too. The note opens in a panel
// docked at the right (a sheet on iPhone).
//
// Built from system components. The web's top row is the navigation bar (the system back button
// and its edge swipe, its long-press history; the question's number as the title, the web's
// aria-current crumb, with the topic as the Mac window's subtitle), with Filters and Contents as
// its trailing items. Each opens one popover that is a sheet with medium and large detents in
// compact width. Contents is a searchable plain List with the topic as a select (the web's menu panel) and Starred
// as a button Toggle; Reveal, Back and Next are system pill buttons; the marks are the web's
// glyphs in borderless buttons, as on the list's rows; "…" is the web's ActionMenu, Shortcuts a borderless button with its
// popover, the note a sheet. Drawn here, where SwiftUI has no equivalent: the card itself
// (and the iPhone deck's note, drawn as it is), its side edges (pointer-only strips that step), and
// the docked Coach with its width grip.
//
// iPhone (the web at 375 px, and the design prototype's question deck; see Navigation changes in
// web-fixes.md): the question is a card in a deck. The bar's title is the position ("3 of 65") with
// the list and its filters under it, its title menu (the web's panel) stepping to the previous or next
// question without a swipe, and the bar holds Back and one menu with Filters and Contents. The card
// fills the room and stays put, its top line the number, the topic and the difficulty, its question
// (centred while alone) and answer scrolling inside it. A tap on the card turns it over on its
// vertical axis between the question and the answer (a cross-fade with Reduce Motion) (a quiet "Tap
// to see the answer" button at its foot while closed; VoiceOver has Show and Hide answer actions),
// and every action sits in one icon bar at its foot: Mastered, Star, Weak, the Coach (the drill)
// and "…". A swipe left or right moves one card through the open set like a dating app's stack
// (the card follows the finger, turning a little, and flies off past a third of the width or on a
// flick, the next card rising from under it; a cross-fade with Reduce Motion; until the first swipe
// the first card nudges left once and a line under it says to swipe); nothing wraps, and a swipe
// past either end springs back with a note. A pull up that starts at the card's
// end and goes past it stars or unstars the question: the inner scroll view's own bounce, read when
// the finger lifts, so no hand-made gesture competes with scrolling, and a drag that only reaches
// the end of a long answer never stars. Shortcuts and the card's side edges are not shown, as the
// web hides them on phones (no hardware keyboard or pointer by default). The drill is a full-screen
// cover.
//
// iPad and Mac follow the web at Laptop L: Back / N of M / Next at the card's foot, Shortcuts in
// the card's header, the edges on pointer hover, and the drill docked at the right edge beside the
// card, its left edge dragging it wider or narrower (340 pt to 60% of the window, arrow keys, Home
// and End, Return or a double click to reset; the width is remembered). Contents is a popover from
// its button, 420 pt wide, where the web slides a drawer in from the right edge; its find field
// takes focus on open, as the drawer's does. Keys on every device with a keyboard: ← → step, Space
// or Return reveals or hides the answer, Escape closes the docked Coach; none while Contents is
// open or a field types. The Mac's back is also ⌘[. VoiceOver steps and stars with the question's
// Back, Next and Star actions.
//
// Previous, Next, Contents and filter changes stay on this screen (the web replaces its address):
// the route keeps the question first opened, and `router.replaceInPlace` records the one shown as
// the window's place, so a relaunch reopens it. Back (the system's button or swipe) returns to the
// list (`departed`): opened from the list it is a plain pop that keeps the list as it was;
// otherwise the list shows the walk's own view, as the web navigates to the list's address. A
// deleted question leaves with `leave(to:back:)`.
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
    @State private var linksOnEntry = 0
    /// A sealed drill's run, frozen when the drill starts (`makeWalk`).
    @State private var runs = RunCache()
    /// The walks made while nothing they read has changed (`makeWalk`).
    @State private var walks = WalkCache()
    /// A sealed drill's Finish summary is showing.
    @State private var finishing = false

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
    /// Asking once, before the first drill, how the student wants to answer.
    @State private var askingMode = false
    /// Which parts of the revealed answer are open; it carries from question to question and is
    /// kept on this device (`AnswerOpen`).
    @State private var answerOpen = AnswerOpen.load()
    @State private var waysFor: String?
    @State private var contentsOpen = false
    @State private var filtersOpen = false
    @State private var dialog: Dialog?
    @State private var confirm: Confirm?
    @State private var titleOpacity: Double = 1
    @State private var pageWidth: CGFloat = 0
    /// iPhone: how far the deck's top card is dragged sideways, and the deck's width (`pages`).
    @State private var drag: CGFloat = 0
    @State private var deckWidth: CGFloat = 390
    /// iPhone: a finger is on the deck (reset by the system even when the drag is cancelled), and a
    /// card is flying off, so a cancelled drag can spring the card back (`pages`).
    @GestureState private var dragging = false
    @State private var flying = false
    /// A swipe moved on: the new question is already in place, so its title doesn't fade in.
    @State private var swiped = false
    /// iPhone: the short note over the deck (a pull-up star, or a swipe past either end), and a
    /// count that restarts its timer.
    @State private var deckNote: DeckNote?
    @State private var notes = 0
    /// iPhone: the student has swiped between questions once, so the deck stops showing how.
    @AppStorage("hasSwipedQuestion") private var hasSwiped = false
    /// iPhone: the first card's one nudge to the left, showing that the deck slides.
    @State private var nudge: CGFloat = 0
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
            if let walk = makeWalk(current) {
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

    /// The walk for a question: a sealed drill's run is frozen once (QuestionBank.tsx:427-450), when
    /// the drill opens (`drill=1` starts it afresh), and kept while the page steps through it.
    private func makeWalk(_ number: String) -> QuestionWalk? {
        walks.walk(number, view: view, role: roles.role, state: progress.state, catalog: content) {
            QuestionWalk(
                number: number, view: view, role: roles.role, state: progress.state, catalog: content,
                run: runs.run(for: view, number: number, fresh: drill) {
                    QuestionWalk.sealedRun(view, number: number, fresh: $0, role: roles.role, state: progress.state, catalog: content)
                }
            )
        }
    }

    // MARK: - The page

    @ViewBuilder private func page(_ walk: QuestionWalk) -> some View {
        let x = walk.open
        // A sealed drill's header: "{set name} · {i of n}" (QuestionDetail.tsx:311-318).
        let heading = walk.sealed.map { "\($0.name) · \(walk.position)" }
        HStack(alignment: .top, spacing: 0) {
            Group {
                if regular {
                    // The bar names the question (the web's aria-current crumb); the Mac adds its topic.
                    main(walk)
                        .navigationTitle(Text(verbatim: heading ?? x.number))
                        #if os(macOS)
                        .navigationSubtitle(Text(verbatim: walk.chapterOf(x)))
                        #endif
                } else {
                    // iPhone: the bar says where the deck is, with the list under it (the prototype).
                    deck(walk)
                        .navigationTitle(Text(verbatim: heading ?? walk.position))
                }
            }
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
        .onKeyPress(.escape) {
            guard regular, drillMode != nil, !contentsOpen else { return .ignored }
            endDrill()
            return .handled
        }
        .onChange(of: x.id) {
            deckNote = nil
            stepped()
        }
        .onChange(of: DrillSlot.Key(question: x.id, open: drillMode != nil), initial: true) { syncDrill(x) }
        // Answering with the answer on screen beside the drill counts as helped.
        .onChange(of: [shownFor == x.id, drillModel != nil], initial: true) { drillModel?.answerShown = shownFor == x.id }
        // Asked once, before the first drill (DrillModeAsk.tsx), as a system alert. Type in chat is
        // the default (Return, Escape), as closing the web's dialog is.
        .alert("How do you want to answer?", isPresented: $askingMode) {
            Button("Speak out loud") { startDrill(.voice) }
            Button("Type in chat", role: .cancel) { startDrill(.chat) }
        }
        .toolbar {
            if !regular {
                ToolbarItem(placement: .principal) { titleMenu(walk, title: heading ?? walk.position) }
                    .sharedBackgroundVisibility(.hidden)
            }
            if let sealed = walk.sealed {
                // A sealed drill has no list to filter or browse: Back to where it was opened, and,
                // on the last question, Finish (iPad has it in the card's foot too). iPhone's Back is
                // `plainBack`'s, below.
                if regular {
                    ToolbarItem(placement: .navigation) { sealedBack(sealed) }
                    .sharedBackgroundVisibility(.hidden)
                }
                if !regular && walk.neighbor(1) == nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Finish") { finishing = true }
                            .buttonStyle(.borderedProminent)
                            .tint(.brand)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            } else {
                ScreenControls {
                    if regular {
                        // A set or My questions has no filters to offer.
                        if walk.controls { filtersButton(walk) }
                        contentsButton(walk)
                    } else {
                        listMenu(walk)
                    }
                }
            }
        }
        // iPad hides the system's Back for a sealed drill; iPhone always (`plainBack`).
        .navigationBarBackButtonHidden(walk.sealed != nil || !regular)
        // iPhone: the plain chevron; a sealed drill's goes back to where it was opened, named for the
        // place, with no swipe (it would skip leaving the drill).
        .plainBack(
            walk.sealed.map { "Back to \($0.back)" } ?? "Back",
            action: walk.sealed.map { sealed in { leaveSealed(sealed, finished: false) } }
        )
        .sheet(isPresented: Binding(get: { finishing && walk.sealed != nil }, set: { finishing = $0 })) {
            if let sealed = walk.sealed {
                FinishSheet(
                    sealed: sealed,
                    summary: Run.summary(sealed.run, progress.state.drills, in: content)
                ) { leaveSealed(sealed, finished: true) }
            }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        // Growing to regular width dismisses the cover to dock the drill, so only a compact dismiss
        // closes it.
        .fullScreenCover(isPresented: Binding(get: { drillModel != nil && !regular }, set: { if !$0, !regular { drillMode = nil } })) {
            if let drillModel { drillPanel(walk, drillModel) }
        }
        // A link, widget or quick action to another screen closes the cover, as leaving for the
        // Chat does, instead of hiding the page it opened (its typed answer stays a draft). One that
        // names this screen is the route's own change (`onChange(of: route)`).
        .onChange(of: router.navigations) {
            guard !regular, drillMode != nil, router.paths[router.page]?.last != route else { return }
            drillMode = nil
        }
        #endif
        // The note is a sheet at every width, as the web's is a modal drawer: an inspector on this
        // pushed page popped it on iPhone and kept it from showing at all in the iPad split view.
        .sheet(item: $dialog) { which in
            switch which {
            case .note: NotePanel(question: x, progress: progress)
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

    /// The question's column: the card centered in the room under the bar.
    @ViewBuilder private func main(_ walk: QuestionWalk) -> some View {
        QuestionColumn(openID: walk.open.id) {
            QuestionCard(
                walk: walk,
                revealed: shownFor == walk.open.id,
                open: answerOpen,
                waysOpen: waysFor == walk.open.id,
                drilling: drillMode != nil,
                titleOpacity: titleOpacity,
                titleFocused: $titleFocused,
                focus: $focus,
                onReveal: { setRevealed(walk.open.id, $0) },
                onPart: { part in
                    answerOpen.toggle(part, hasKeyPoints: !(walk.open.keyPoints ?? []).isEmpty)
                    answerOpen.save()
                },
                onWays: { waysFor = waysFor == walk.open.id ? nil : walk.open.id },
                onCoach: { askCoach(walk.open) },
                onTopic: { leave(to: walk.topicView, back: false) },
                onStep: { go(walk, to: $0) },
                onFinish: walk.sealed != nil && walk.neighbor(1) == nil ? { finishing = true } : nil,
                onDialog: { dialog = $0 },
                onDelete: { askDelete(walk) },
                onPullUp: { flickStar(walk.open) },
                onPullDown: { flickWeak(walk.open) },
                deckNote: deckNote
            )
        }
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
    }

    /// iPhone: the deck, the open card on top of the stack (`pages`). Its actions are on the card,
    /// under Reveal answer, as on the web's phone card (owner, 2026-10-31: "on the card", bigger).
    @ViewBuilder private func deck(_ walk: QuestionWalk) -> some View {
        Group {
            if walk.index != nil { pages(walk) } else { main(walk) }
        }
        .padding(.bottom, 8)
        .background(Color.page)
        .task(id: notes) {
            guard notes > 0 else { return }
            do { try await Task.sleep(for: .seconds(1.4)) } catch { return }
            withAnimation(Motion.feedback) { deckNote = nil }
        }
    }

    /// iPhone: the walk as a stack of cards, swiped like a dating app's (clemente 09:13Z). The open
    /// question is the live card on top; under it, a little smaller, the card a swipe would bring
    /// (the next one, or the previous one while dragging right), drawn closed. The top card follows
    /// a sideways drag, turning a little about its foot; let go past a third of the width, or flung,
    /// it flies off and the card under it rises into place. Short of that it springs back, and past
    /// either end it only stretches and the note says it was the first or last question. With
    /// Reduce Motion the card stays put and the next one cross-fades in. Vertical drags stay the
    /// card's own scrolling (and its pull-up star); taps still turn it over.
    private func pages(_ walk: QuestionWalk) -> some View {
        let dx = drag + nudge
        let toward = dx > 0 ? walk.neighbor(-1) : walk.neighbor(1)
        let lift = min(1, abs(dx) / max(1, deckWidth / 3))
        return ZStack {
            // The next card's edge, peeking 8 pt past the open card's (Figma 13): drawn only, since
            // the real card is built while a card moves.
            if walk.neighbor(1) != nil {
                RoundedRectangle(cornerRadius: Corner.question, style: .continuous)
                    .fill(.surface)
                    .overlay(RoundedRectangle(cornerRadius: Corner.question, style: .continuous).strokeBorder(.cardBorder))
                    .padding(.horizontal, Space.gutter)
                    .padding(.top, 8)
                    .padding(.bottom, 4)
                    .offset(x: max(0, deckWidth - 2 * Space.gutter) + 8)
                    .accessibilityHidden(true)
            }
            // Built only while a card moves (a drag, a fling, the first-run nudge), so at rest
            // nothing under the open card is in the tree for VoiceOver or a search to find.
            if dx != 0 || flying, let toward, let under = makeWalk(toward.number) {
                NeighborPage(walk: under)
                    .scaleEffect(0.94 + 0.06 * lift)
                    .offset(y: 14 * (1 - lift))
                    .id(toward.id)
                    .accessibilityHidden(true)
            }
            main(walk)
                .id(walk.open.id)
                .offset(x: dx)
                .rotationEffect(.degrees(Double(min(14, max(-14, dx / 22)))), anchor: .bottom)
                .transition(.opacity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { deckWidth = $0 }
        // A drag the system cancelled (a sheet, an alert, the app leaving, the scroll view taking
        // the touch) never ends, so its card would stay off-centre: once the finger is gone and no
        // card is flying, it springs back. Checked a turn later, after a drag's own end has run.
        .onChange(of: dragging) { _, live in
            guard !live else { return }
            Task { @MainActor in
                guard !dragging, !flying, drag != 0 else { return }
                withAnimation(Motion.resolved(Motion.navigation, reduceMotion: reduceMotion)) { drag = 0 }
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 20)
                .updating($dragging) { _, live, _ in live = true }
                .onChanged { value in
                    // Sideways only: a vertical drag is the card's scrolling.
                    guard !reduceMotion, abs(value.translation.width) > abs(value.translation.height) || drag != 0 else { return }
                    let t = value.translation.width
                    let open = t > 0 ? walk.neighbor(-1) : walk.neighbor(1)
                    drag = open == nil ? t * 0.3 : t
                }
                .onEnded { value in fling(walk, value) }
        )
        // VoiceOver's three-finger swipe steps too.
        .accessibilityScrollAction { edge in
            switch edge {
            case .leading: if let prev = walk.neighbor(-1) { go(walk, to: prev) }
            case .trailing: if let next = walk.neighbor(1) { go(walk, to: next) }
            default: break
            }
        }
        // Until the first swipe, the first card slides 46 pt left and springs back once, half a
        // second after the deck opens (never with Reduce Motion).
        .task {
            guard !hasSwiped, !reduceMotion, walk.neighbor(1) != nil else { return }
            do { try await Task.sleep(for: .seconds(0.5)) } catch { return }
            withAnimation(Motion.disclosure) { nudge = -46 } completion: {
                withAnimation(Motion.grow) { nudge = 0 }
            }
        }
    }

    /// The end of a deck drag: past a third of the width (or a fast flick, by where the drag was
    /// heading), the card flies off and the one under it takes its place; otherwise it springs back.
    private func fling(_ walk: QuestionWalk, _ value: DragGesture.Value) {
        let t = value.translation.width
        let heading = value.predictedEndTranslation.width
        guard abs(t) > abs(value.translation.height) || drag != 0 else { return }
        let past = abs(t) > deckWidth / 3 || abs(heading) > deckWidth * 0.8
        let target = t > 0 ? walk.neighbor(-1) : walk.neighbor(1)
        guard past, let target else {
            if past || abs(t) > 32, let note = DeckNote.edge(beforeFirst: walk.neighbor(-1) == nil ? t : 0, pastLast: walk.neighbor(1) == nil ? -t : 0) {
                show(note)
            }
            withAnimation(Motion.resolved(Motion.navigation, reduceMotion: reduceMotion)) { drag = 0 }
            return
        }
        swiped = true
        hasSwiped = true
        if reduceMotion {
            withAnimation(Motion.crossfade) { go(walk, to: target) }
            return
        }
        flying = true
        withAnimation(Motion.disclosure) { drag = (t > 0 ? 1 : -1) * deckWidth * 1.5 } completion: {
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                go(walk, to: target)
                drag = 0
            }
            flying = false
        }
    }

    /// iPhone: the bar's title is a menu, with the set under it and a chevron: Previous and Next
    /// question, for stepping without a swipe (Switch Control, motor access). The web's panel, not
    /// the system's title menu, so it draws as the other menus do.
    private func titleMenu(_ walk: QuestionWalk, title: String) -> some View {
        var items: [ActionMenuItem] = []
        // The card no longer carries its topic; its list is one tap away here.
        if walk.sealed == nil {
            items.append(ActionMenuItem(label: walk.chapterOf(walk.open), icon: "lucide.list") { leave(to: walk.topicView, back: false) })
        }
        if let prev = walk.neighbor(-1) {
            items.append(ActionMenuItem(label: "Previous question", icon: "lucide.arrow-left") { go(walk, to: prev) })
        }
        if let next = walk.neighbor(1) {
            items.append(ActionMenuItem(label: "Next question", icon: "lucide.arrow-right") { go(walk, to: next) })
        }
        // A sealed drill's name is in its title instead of a set line.
        let subtitle = walk.sealed == nil ? walk.setName : nil
        let label = VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: title)
                    .font(.inter(.semibold, size: 17, relativeTo: .headline))
                    .foregroundStyle(.ink)
                if !items.isEmpty {
                    Image(icon: "lucide.chevron-down")
                        .imageScale(.small)
                        .foregroundStyle(.iconMuted)
                        .accessibilityHidden(true)
                }
            }
            if let subtitle {
                Text(verbatim: subtitle)
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
                    .foregroundStyle(.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
        return Group {
            if items.isEmpty {
                label.accessibilityElement(children: .combine)
            } else {
                ActionMenu(title: title, items: items) { label }.buttonStyle(.plain).accessibilityValue(subtitle ?? "")
            }
        }
    }

    /// A pull up past the card's end stars or unstars the question, with the star's haptic and the
    /// note.
    private func flickStar(_ x: Question) {
        withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) { progress.toggleStar(x.id) }
        show(.star(progress.state.starred[x.id] == true))
    }

    /// A pull down past the card's top marks or unmarks it Weak (owner, 2026-11-08: "swipe up to
    /// star and swipe down to weak"), with the note.
    private func flickWeak(_ x: Question) {
        withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) { progress.toggleTag(x.id, .weak) }
        show(.weak(progress.state.tags[x.id] == .weak))
    }

    /// The deck's note for a moment, spoken to VoiceOver.
    private func show(_ note: DeckNote) {
        AccessibilityNotification.Announcement(note.text).post()
        notes += 1
        withAnimation(Motion.feedback) { deckNote = note }
    }

    // MARK: - Filters and Contents

    /// The bar's Filters: the web's sliders icon and "Filters" as a system bar button (the icon in
    /// an iOS bar, the icon and title where the toolbar shows titles), with the count of filters on
    /// beside it (toolbar items have no system badge). It opens one popover, a sheet with medium and
    /// large detents in compact width.
    private func filtersButton(_ walk: QuestionWalk) -> some View {
        let on = walk.filters.count
        return Button {
            filtersOpen.toggle()
        } label: {
            // The sliders alone, a Prep Cyan dot while any filter is on.
            Image(icon: "lucide.sliders-horizontal")
                .overlay(alignment: .topTrailing) {
                    if on > 0 {
                        Circle().fill(Color.brand).frame(width: 8, height: 8).offset(x: 4, y: -3)
                    }
                }
        }
        .help("Filters")
        .accessibilityLabel(Text(verbatim: FilterControls.buttonLabel(on: on)))
        .popover(isPresented: $filtersOpen) { filtersPanel(walk) }
    }

    /// Filters' popover, a sheet with medium and large detents in compact width.
    private func filtersPanel(_ walk: QuestionWalk) -> some View {
        NavigationStack {
            ScrollView {
                FiltersPanel(walk: walk, apply: { patch in refilter(walk, patch) })
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .sheetHeader("Filters") { filtersOpen = false }
        }
        // The popover's size on iPad and the Mac (the web panel's up to 640 pt); the sheet
        // ignores it.
        .frame(idealWidth: min(640, max(300, pageWidth - 48)), idealHeight: 480)
        .presentationCompactAdaptation(.sheet)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// The bar's Contents: the web's list icon and "Contents" as a system bar button. It opens one
    /// popover, 420 pt wide where the web slides in its drawer, a sheet with medium and large
    /// detents in compact width (full width on the web's phone too).
    private func contentsButton(_ walk: QuestionWalk) -> some View {
        Button {
            contentsOpen = true
        } label: {
            Label("Contents", icon: "lucide.list-ordered")
                .labelStyle(.iconOnly)
        }
        .help("Contents")
        .popover(isPresented: $contentsOpen) { contentsPanel(walk) }
    }

    /// Contents' popover, 420 pt wide, a sheet with medium and large detents in compact width.
    private func contentsPanel(_ walk: QuestionWalk) -> some View {
        ContentsPanel(
            walk: walk,
            // The popover's own width is compact, so the page says which this is.
            focusFind: regular,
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
        .frame(idealWidth: 420, idealHeight: 640)
        .presentationCompactAdaptation(.sheet)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// iPhone: Filters and Contents as one bar menu, so the bar holds the back button and one item
    /// (the web's two buttons at 375 px); each opens the same sheet.
    private func listMenu(_ walk: QuestionWalk) -> some View {
        ActionMenu(title: "Filters and Contents", items: [
            ActionMenuItem(label: FilterControls.buttonLabel(on: walk.filters.count), icon: "lucide.sliders-horizontal") { filtersOpen = true },
            ActionMenuItem(label: "Contents", icon: "lucide.list-ordered") { contentsOpen = true },
        ]) {
            Label("Filters and Contents", icon: "lucide.sliders-horizontal")
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .popover(isPresented: $filtersOpen) { filtersPanel(walk) }
        .popover(isPresented: $contentsOpen) { contentsPanel(walk) }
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
        linksOnEntry = router.links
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
    /// came from the list (then it is as they left it). A link that replaced the stack chose its own
    /// list (a bare /questions is Drills), so it stands.
    private func departed() {
        guard !left, !fromList, router.links == linksOnEntry, router.questionView == listOnEntry else { return }
        let shown = (router.paths[.questions] ?? []).contains { if case .question = $0 { true } else { false } }
        guard !shown, let walk = makeWalk(current), walk.sealed == nil else { return }
        router.questionView = walk.backView
    }

    /// A sealed drill's Back: "‹ Drills" (the web's `Back to {place}`), where the drill was opened.
    private func sealedBack(_ sealed: QuestionWalk.Sealed) -> some View {
        Button { leaveSealed(sealed, finished: false) } label: {
            Label { Text(verbatim: sealed.back) } icon: { Image(icon: "lucide.chevron-left") }
        }
        .accessibilityLabel(Text(verbatim: "Back to \(sealed.back)"))
    }

    /// Back and Finish return to where the drill was opened (`navigate(view.from)`); Finish also
    /// forgets the run, so the set starts afresh next time.
    private func leaveSealed(_ sealed: QuestionWalk.Sealed, finished: Bool) {
        guard !left else { return }
        left = true
        finishing = false
        if finished { Run.clear(Run.key(sealed.set, from: sealed.from)) }
        if case .question? = router.paths[.questions]?.last { router.paths[.questions]?.removeLast() }
        router.openLink(DeepLinks.Location(sealed.from), in: content)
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
        guard !swiped else {
            swiped = false
            return
        }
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

    /// Ask Coach: the regular AI Coach chat with this question attached (owner, 2026-10-29), as the
    /// drill's Open in Coach does. The student's own questions, which the Coach doesn't know, open
    /// the drill instead.
    private func askCoach(_ x: Question) {
        guard !Progress.isOwn(x) else { return openDrill() }
        drillMode = nil
        bridge.openCoach(
            .question(id: x.number, answerShown: shownFor == x.id),
            returningTo: .init(page: router.page, title: x.number))
    }

    /// Opens the drill; already open, it stays and its message box takes focus (the web's
    /// `focusInput`). The answer hides while the Coach asks for one.
    private func openDrill() {
        guard drillMode == nil else {
            coachFocus += 1
            return
        }
        guard DrillMode.hasChosen() else {
            askingMode = true
            return
        }
        shownFor = nil
        drillMode = DrillMode.loadDrillMode()
    }

    /// The answer to "How do you want to answer?": remembered, and the drill starts that way.
    private func startDrill(_ mode: DrillMode) {
        DrillMode.saveDrillMode(mode)
        shownFor = nil
        drillMode = mode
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
            message: "It goes from this device with your note, marks, sets and drill history on it.",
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
/// 427-518, Apple/docs/questions-spec.md §6.1): a sealed drill's frozen run when the question is in
/// it, a set in its order when the question is in it, My questions, or the topic as All questions
/// lists it. The open question always stays in its own walk, even when it no longer matches the
/// filters. Pure, so the parity test pins it to the web (Apple/scripts/goldens/question-walk.goldens.tsx).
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
    /// A sealed drill: the question is limited to its set (`list`, in the order the run froze),
    /// with Back to where it was opened and a Finish after the last question.
    let sealed: Sealed?
    let chapter: String
    /// Opened from All topics: the walk is every topic's list, in the role's order.
    let all: Bool
    /// The Browsing line's scope: "Set: …", "My questions", the topic, "All topics", or a sealed
    /// drill's name.
    let scope: String

    /// What a sealed drill shows and returns to (QuestionDetail.tsx `Sealed`).
    struct Sealed: Hashable, Sendable {
        /// "Core Accounting", "Starred Questions".
        let name: String
        /// Where Back and Finish return to, as `placeLabel` names it ("Home", "All questions").
        let back: String
        /// The app path they return to (validated, starts with "/").
        let from: String
        let set: DrillSet
        let run: Run
    }

    /// A sealed drill's run for this address (QuestionBank.tsx:427-450): the one the drill is in if
    /// it holds the question and the drill isn't being started afresh (`drill=1`), else a new one
    /// from the set as it is now. nil for an address that isn't a sealed drill.
    static func sealedRun(
        _ view: QuestionView, number: String, fresh: Bool, role: String, state: Progress.State, catalog: Catalog
    ) -> Run? {
        guard let set = view.drillSet, let from = view.from else { return nil }
        let key = Run.key(set, from: from)
        if !fresh, let saved = Run.get(key), saved.numbers.contains(number) { return saved }
        let xs = DrillOrder.drillSetQuestions(role, set, starred: state.starred, mine: state.mine, in: catalog)
        return Run.runFor(key, xs, state.drills, number: number, fresh: fresh)
    }
    /// The filters behind the walk, in the web's order; none for a set or My questions.
    let filters: [Filter]
    /// Whether the Filters panel offers the filter buttons (not for a set or My questions).
    let controls: Bool
    /// Whether anything narrows the walk, so "Show all in …" is offered.
    let showAll: Bool
    private let own: [Question]
    private let query: String

    init?(number: String, view: QuestionView, role: String, state: Progress.State, catalog: Catalog, run: Run? = nil) {
        let own = Progress.ownQuestions(state.mine)
        let lower = number.lowercased()
        guard let open = catalog.question(number: number) ?? own.first(where: { $0.number.lowercased() == lower }) else { return nil }
        let topicOf = { (x: Question) in Self.topicOf(x, state, catalog) }
        var sealedList: [Question]?
        let q = Utils.normalize(Utils.trim(view.q))
        let matches = { (x: Question) in Self.passes(x, view, q, role, state, catalog) }
        let order = { (xs: [Question]) in
            QuestionOrder.orderQuestions(xs, view.sort, role, state.drills, topicOf, in: catalog)
        }

        // A sealed drill is just its frozen set, whatever filters the address carries; a question
        // that has left the set falls through to the topic walk.
        var sealed: Sealed?
        if let set = view.drillSet, let from = view.from, let run {
            let xs = run.numbers.compactMap { n in catalog.question(number: n) ?? own.first { $0.number == n } }
            if xs.contains(where: { $0.id == open.id }) {
                sealed = Sealed(name: QuestionBank.sealedName(set, in: catalog), back: DrillOrder.placeLabel(from), from: from, set: set, run: run)
                sealedList = xs
            }
        }

        // My questions steps through them all; an own question without a topic is only there.
        let mineView = Progress.isOwn(open) && (view.mine || topicOf(open) == nil)
        let urlTopic = Self.urlTopic(view)
        let chapter = urlTopic ?? topicOf(open) ?? "Accounting"

        let set = view.set.flatMap { $0.isEmpty ? nil : state.sets[$0] }
        let inSet = set.map { s in s.items.compactMap { id in catalog.question(id: id) ?? own.first { $0.id == id } } } ?? []
        let fromSet = sealed == nil && inSet.contains { $0.id == open.id }
        // What's never asked for the role is hidden unless shown (outside=1), here as on the list.
        let keep = { (x: Question) in x.id == open.id || (matches(x) && QuestionBank.visible(x, view, role, in: catalog)) }
        let fromMine = sealed == nil && !fromSet && mineView
        let all = sealed == nil && !fromSet && !fromMine && view.topic == "all"
        let list = sealedList ?? (fromSet ? inSet
            : fromMine ? own
            : all ? order(Curriculum.chaptersFor(role, in: catalog).flatMap { Self.topicQuestions($0, role, own, state, catalog) }.filter(keep))
            : order(Self.topicQuestions(chapter, role, own, state, catalog).filter(keep)))

        self.catalog = catalog
        self.role = role
        self.state = state
        self.view = view
        self.open = open
        self.own = own
        self.query = q
        self.list = list
        self.index = list.firstIndex { $0.id == open.id }
        self.fromSet = fromSet
        self.fromMine = fromMine
        self.sealed = sealed
        self.chapter = chapter
        self.all = all
        if let sealed {
            scope = sealed.name
        } else if let set, fromSet {
            scope = "Set: \(set.name)"
        } else if fromMine {
            scope = Self.MINE
        } else {
            scope = all ? QuestionBank.ALL : chapter
        }
        topic = fromMine ? Self.MINE : fromSet ? set?.name ?? chapter : all ? QuestionBank.ALL : chapter
        let plain = sealed == nil && !fromSet && !fromMine
        filters = plain ? Self.filters(view, q, catalog) : []
        controls = plain
        let narrowed = !q.isEmpty || !view.tiers.isEmpty || !view.difficulties.isEmpty || !view.scores.isEmpty
            || !view.tags.isEmpty || view.starred || !(view.concept ?? "").isEmpty
        showAll = narrowed && plain
    }

    /// Contents' topic for this walk: "My questions", the set's name, All topics or the topic.
    let topic: String

    /// "Accounting · Medium": the walk's scope and its filters.
    var setName: String { ([scope] + filters.map(\.label)).joined(separator: " · ") }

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
        Self.topicQuestions(topic, role, own, state, catalog)
            .filter { Self.passes($0, view, query, role, state, catalog) && QuestionBank.visible($0, view, role, in: catalog) }
    }

    /// The list view showing `x` in this walk, with `patch` applied (the web's `go`).
    func place(for x: Question, _ patch: (inout QuestionView) -> Void = { _ in }) -> QuestionView {
        var v = view
        if sealed != nil {
            // The drill stays on its set: nothing about the address changes with the question.
        } else if fromSet {
            v.set = view.set
        } else if fromMine {
            v.mine = true
            v.set = nil
        } else {
            v.topic = all ? "all" : chapter
            v.set = nil
        }
        patch(&v)
        return v
    }

    /// `x` opened from another topic: All questions for that topic, with the same filters.
    func switchView(_ topic: String, _ x: Question) -> QuestionView {
        place(for: x) {
            $0.topic = topic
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
        if fromMine { return QuestionView(mine: true) }
        var v = view
        if !fromSet { v.topic = chapter }
        v.set = fromSet ? view.set : nil
        return v
    }

    /// The breadcrumb's topic: All questions for it with nothing narrowed, or My questions for an
    /// own question without one.
    var topicView: QuestionView {
        Self.topicOf(open, state, catalog).map { QuestionView(topic: $0) } ?? QuestionView(mine: true)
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
    static func topicQuestions(_ topic: String, _ role: String, _ own: [Question], _ state: Progress.State, _ catalog: Catalog) -> [Question] {
        guard Curriculum.chaptersFor(role, in: catalog).contains(topic) else { return [] }
        return Relevance.topicQuestionsFor(role, topic, in: catalog) + own.filter { state.mine[$0.id]?.topic == topic }
    }

    /// Whether a question passes the view's filters and search (`q` already normalized).
    static func passes(_ x: Question, _ view: QuestionView, _ q: String, _ role: String, _ state: Progress.State, _ catalog: Catalog) -> Bool {
        if !view.tiers.isEmpty {
            let tier = Relevance.tierOf(role, x, in: catalog).rawValue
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

    /// The Filters panel's buttons: every facet is multi-select, so options add up (picking the one
    /// on turns it off).
    static func toggle(_ key: String, _ id: String, in v: inout QuestionView) {
        QuestionBank.toggling(key, id, in: &v)
    }
}

// MARK: - The card

/// The question's column, giving the card its one fixed frame (`CardFrame`, the web's
/// `.question-card` height) in every state. iPad and Mac: the card centered in the room under the
/// bar, back at the top for each question. iPhone: the card fills the room and stays put (the
/// prototype's Question card). The question and answer scroll inside the card, never the card.
private struct QuestionColumn<Card: View>: View {
    let openID: String
    @ViewBuilder let card: Card

    @Environment(\.isRegularWidth) private var regular

    var body: some View {
        if regular { column } else { phone }
    }

    /// iPhone: the card fills the room under the bars and stays put (`CardFrame`); only a short
    /// room (a phone on its side) scrolls the page, since the card never gets smaller than 420 pt.
    private var phone: some View {
        GeometryReader { room in
            let available = room.size.height - 12
            let height = CardFrame.height(available: available, regular: false)
            if height <= available {
                framed(height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView { framed(height) }
                    .scrollBounceBehavior(.basedOnSize, axes: .vertical)
            }
        }
    }

    private func framed(_ height: CGFloat) -> some View {
        card
            .frame(height: height)
            .padding(.horizontal, Space.gutter)
            .padding(.top, 8)
            .padding(.bottom, 4)
    }

    /// iPad and Mac: the card centered under the bar at a fixed height (`CardFrame`: the room less
    /// the page's margin, between 520 and 700 pt), the page scrolling only where the room is shorter.
    private var column: some View {
        GeometryReader { outer in
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(spacing: 0) {
                        card
                            .frame(height: CardFrame.height(available: outer.size.height - 24, regular: true))
                            .padding(.vertical, 12)
                    }
                    .id("top")
                    .frame(maxWidth: 900)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, min(64, max(28, outer.size.width * 0.035)))
                }
                .scrollBounceBehavior(.basedOnSize, axes: .vertical)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: openID) { scroller.scrollTo("top", anchor: .top) }
            }
        }
        .background(Color.page)
    }
}

/// A neighbouring question's page while a swipe shows it: the same card, closed, with nothing to
/// press or focus (its own focus state, so the live page's stays the live page's) and hidden from
/// VoiceOver, which steps with the page's Next and Previous actions.
private struct NeighborPage: View {
    let walk: QuestionWalk

    @FocusState private var focus: QuestionDetailView.Field?
    @AccessibilityFocusState private var titleFocused: Bool

    var body: some View {
        QuestionColumn(openID: walk.open.id) {
            QuestionCard(
                walk: walk, revealed: false, open: AnswerOpen(), waysOpen: false, drilling: false,
                titleOpacity: 1, titleFocused: $titleFocused, focus: $focus,
                onReveal: { _ in }, onPart: { _ in }, onWays: {}, onCoach: {}, onTopic: {},
                onStep: { _ in }, onFinish: nil, onDialog: { _ in }, onDelete: {}, onPullUp: {}, onPullDown: {}, deckNote: nil
            )
        }
        .allowsHitTesting(false)
        // One element, then none: system controls can be UIKit-backed and stay reachable under a
        // plain hidden modifier.
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(true)
    }
}

/// iPhone: the deck's short note at the foot of the card's question and answer: "Starred" or "Unstarred" after a pull-up star, or
/// that a swipe went past the first or last question.
enum DeckNote: Equatable {
    case star(Bool), weak(Bool), first, last

    var text: String {
        switch self {
        case .star(let on): on ? "Starred" : "Unstarred"
        case .weak(let on): on ? "Marked weak" : "Unmarked weak"
        case .first: "First question in this list"
        case .last: "Last question in this list"
        }
    }

    /// A swipe released more than 32 pt past an end (the scroll view's bounce) names that end;
    /// the distances are negative short of it.
    static func edge(beforeFirst: CGFloat, pastLast: CGFloat) -> DeckNote? {
        beforeFirst > 32 ? .first : pastLast > 32 ? .last : nil
    }
}

private struct DeckNoteView: View {
    let note: DeckNote

    var body: some View {
        HStack(spacing: 6) {
            if case .star(let on) = note {
                StudyMark.star.image(filled: on)
                    .foregroundStyle(on ? Color.markStar : .iconMuted)
            } else if case .weak(let on) = note {
                StudyMark.weak.image(filled: false)
                    .foregroundStyle(on ? Color.markWeak : .iconMuted)
            }
            Text(verbatim: note.text)
        }
        .font(.inter(.medium, size: 14, relativeTo: .subheadline))
        .foregroundStyle(.inkStrong)
        .padding(.horizontal, 14)
        .frame(minHeight: 36)
        .background(.surface, in: .capsule)
        .overlay(Capsule().strokeBorder(.cardBorder))
        .padding(.bottom, 8)
        // VoiceOver hears the announcement instead.
        .accessibilityHidden(true)
    }
}

/// "…": Add note (Edit note once there is one), Add to set…, then Report a problem; on the
/// student's own question, Edit question and Delete question in its place. The web's own menu
/// (`ActionMenu`), not the system's.
private struct MoreActionsMenu: View {
    let question: Question
    /// The button's square: 44 pt, with a 27 pt glyph.
    let side: CGFloat
    let onDialog: (QuestionDetailView.Dialog) -> Void
    let onDelete: () -> Void

    @Environment(ProgressStore.self) private var progress
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let hasNote = progress.noteOf(question.id)?.isEmpty == false
        let actions = QuestionMoreAction.actions(own: progress.state.mine[question.id] != nil)
        // The card's foot is the window's on iPhone, so the menu rises from it.
        ActionMenu(title: "More actions", items: actions.map { action in
            ActionMenuItem(label: action.label(hasNote: hasNote), icon: action.icon) {
                switch action {
                case .note: onDialog(.note)
                case .set: onDialog(.set)
                case .edit: onDialog(.edit)
                case .delete: onDelete()
                case .report: onDialog(.report)
                }
            }
        }, opensUp: !regular) {
            Image(icon: "lucide.ellipsis")
                // The web's 34 px dots, sized as MetaSymbol maps a web box.
                .font(.system(size: 27, weight: .semibold))
                // Prep Cyan, as Ask Coach beside it (owner, 2026-10-24); in dark the marks' quiet
                // outline (owner, 2026-11-11: dark's bright cyan fought Reveal answer).
                .foregroundStyle(QuestionCard.actionTint(scheme))
                .frame(width: side, height: side)
                .contentShape(Circle())
        }
        .buttonStyle(.borderless)
        .fixedSize()
    }
}

/// The study card's surface: Surface with the web's two-layer shadow, ink at 4% (22% black in the
/// dark), and its Card Border, at a 16 pt radius.
private struct CardSurface: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isRegularWidth) private var regular

    func body(content: Content) -> some View {
        let shadow = colorScheme == .dark ? Color.onInk.opacity(0.22) : Color.inkStrong.opacity(0.04)
        content
            .background {
                RoundedRectangle(cornerRadius: regular ? 16 : Corner.question, style: .continuous)
                    .fill(.surface)
                    .shadow(color: shadow, radius: 1, y: 1)
                    .shadow(color: shadow, radius: 14, y: 10)
            }
            .overlay {
                RoundedRectangle(cornerRadius: regular ? 16 : Corner.question, style: .continuous).strokeBorder(.cardBorder, lineWidth: 1)
            }
    }
}

/// The study card: one fixed frame in every state (`CardFrame`, given by `QuestionColumn`). Its top
/// row (where it sits, the difficulty, the last result, the note) and its foot (the student's
/// actions, then the way through the list) never move; the question, and once revealed the answer,
/// scroll between them and fade at the edges.
private struct QuestionCard: View {
    let walk: QuestionWalk
    let revealed: Bool
    let open: AnswerOpen
    let waysOpen: Bool
    let drilling: Bool
    let titleOpacity: Double
    var titleFocused: AccessibilityFocusState<Bool>.Binding
    var focus: FocusState<QuestionDetailView.Field?>.Binding
    let onReveal: (Bool) -> Void
    let onPart: (AnswerOpen.Part) -> Void
    let onWays: () -> Void
    let onCoach: () -> Void
    let onTopic: () -> Void
    let onStep: (Question) -> Void
    /// The last question of a sealed drill: Finish takes the place of Next.
    let onFinish: (() -> Void)?
    let onDialog: (QuestionDetailView.Dialog) -> Void
    let onDelete: () -> Void
    /// iPhone: pulled up past the card's end, which stars or unstars the question.
    let onPullUp: () -> Void
    /// iPhone: pulled down past the card's top, which marks or unmarks it Weak.
    let onPullDown: () -> Void
    /// iPhone: the deck's short note, shown at the foot of the question and answer, over the
    /// reveal button and the icon row whatever their height.
    let deckNote: DeckNote?

    @Environment(ProgressStore.self) private var progress
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var scheme
    @State private var stageWidth: CGFloat = 300
    @State private var headerWidth: CGFloat = 320
    @State private var showLastResult = false
    /// The title grows with Dynamic Type from its width-based size.
    @ScaledMetric(relativeTo: .title) private var typeScale: CGFloat = 1
    /// `max-w-[66ch]` at the answer's 16 px.
    @ScaledMetric(relativeTo: .body) private var readingWidth: CGFloat = 560
    /// The height between the header and the actions, which the question centres in.
    @State private var middleHeight: CGFloat = 0
    /// iPhone: the drag began with the question and answer already scrolled to their end.
    @State private var pullFromEnd = false
    /// iPhone: the drag began with the question and answer at their top.
    @State private var pullFromTop = false
    /// iPhone: how far a drag that began at an edge is pulled past it, for the pull-to-mark cue.
    @State private var pull: PullCue.Pull?
    /// iPhone: the card's turn about its vertical axis while it flips, in degrees (`flip`).
    @State private var turn: Double = 0
    /// iPhone: VoiceOver's place on the answer side (its first label), as the question gives way.
    @AccessibilityFocusState private var answerFocused: Bool

    private var x: Question { walk.open }
    private var note: String { progress.noteOf(x.id) ?? "" }
    private var record: Progress.DrillRecord? { progress.state.drills[x.id] }
    private var hasKeyPoints: Bool { !(x.keyPoints ?? []).isEmpty }
    /// The Behavioral topic's answers are coaching on how to build your own, not an answer to give.
    private var coaching: Bool { walk.chapterOf(x) == Curriculum.BEHAVIORAL_CHAPTER }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            middle
                .overlay(alignment: .bottom) {
                    if let deckNote { DeckNoteView(note: deckNote).transition(.opacity) }
                }
            if regular {
                actions.padding(.top, 12)
                StepsRow(walk: walk, revealed: revealed, onStep: onStep, onFinish: onFinish)
                    .padding(.top, 16)
            } else {
                revealRow.padding(.top, 4)
                marks(spread: true)
                    .padding(.top, 4)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, regular ? 32 : 20)
        .padding(.top, regular ? 14 : 4)
        .padding(.bottom, regular ? 20 : 16)
        .modifier(CardSurface())
        // iPhone: a tap anywhere on the card turns it over; its buttons and rows keep their own
        // taps, and a swipe or scroll is never a tap.
        .contentShape(.rect)
        .gesture(TapGesture().onEnded { flip(to: !revealed) }, including: regular ? .subviews : .all)
        .rotation3DEffect(.degrees(turn), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: x.q))
        // iPhone: the question leaves when the answer shows (and comes back when it hides), so
        // VoiceOver follows to the answer's first label, or back to the question, once the
        // turn has swapped the sides.
        .onChange(of: revealed) { _, shown in
            guard !regular else { return }
            Task {
                try? await Task.sleep(for: .milliseconds(300))
                if shown { answerFocused = true } else { titleFocused.wrappedValue = true }
            }
        }
    }

    // MARK: Header

    /// One line whatever the question: the topic gives way first. It names where the question sits,
    /// then how hard it is, how the last drill went and the note.
    private var header: some View {
        Group {
            if regular {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        crumb.fixedSize()
                        difficulty
                        lastResult
                        Spacer(minLength: 0)
                        noteChip
                        ShortcutsButton()
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        crumb
                        HStack(spacing: 16) {
                            difficulty
                            lastResult
                            Spacer(minLength: 0)
                            noteChip
                            ShortcutsButton()
                        }
                    }
                }
            } else {
                line
            }
        }
        .font(.inter(.regular, size: 13, relativeTo: .subheadline))
        .foregroundStyle(.muted)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { headerWidth = $0 }
    }


    /// iPhone (Figma 13): the number, the last result's band chip and the note on one line; the topic
    /// and the position are the bar's title and subtitle.
    private var line: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Large text: two rows, so nothing is cut off.
                VStack(alignment: .leading, spacing: 0) {
                    // As far from the card's top edge as from its side, as at the usual sizes.
                    number.padding(.top, Space.tight)
                    HStack(spacing: 6) { lastResult; Spacer(minLength: 0); noteChip }
                }
            } else {
                // Always the chips' 44 pt line, so the number sits as far from the card's top
                // edge as from its side, with or without a last result or a note.
                HStack(spacing: 8) {
                    number
                    lastResult
                    Spacer(minLength: 0)
                    noteChip
                }
                .frame(minHeight: 44)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var dot: some View {
        Text(verbatim: "·").foregroundStyle(.iconFaint).accessibilityHidden(true)
    }

    private var number: some View {
        Text(verbatim: x.number)
            .font(.inter(.semibold, size: 13, relativeTo: .subheadline))
            .foregroundStyle(.inkStrong)
            .fixedSize()
            // With the question hidden behind the answer, its number carries the question's
            // actions for VoiceOver.
            .accessibilityActions {
                if revealed {
                    Button("Hide answer") { onReveal(false) }
                    if let prev = walk.neighbor(-1) { Button("Back") { onStep(prev) } }
                    if let next = walk.neighbor(1) { Button("Next") { onStep(next) } }
                    let starred = progress.state.starred[x.id] == true
                    Button(StudyMark.star.accessibilityLabel(on: starred)) {
                        withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) { progress.toggleStar(x.id) }
                    }
                }
            }
    }

    private var topic: some View {
        Button(action: onTopic) {
            // Wraps rather than cuts (the Whole Words Rule).
            Text(verbatim: walk.chapterOf(x))
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .tint(Color.muted)
    }

    /// Topic / number: the topic opens the topic's list and wraps rather than cuts.
    private var crumb: some View {
        HStack(spacing: 8) {
            Button(action: onTopic) {
                Text(verbatim: walk.chapterOf(x))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .tint(Color.muted)
            Text(verbatim: "/").foregroundStyle(.iconFaint).accessibilityHidden(true)
            Text(verbatim: x.number)
                .font(.inter(.semibold, size: 13, relativeTo: .subheadline))
                .foregroundStyle(.inkStrong)
                .fixedSize()
                .layoutPriority(2)
                .accessibilityAddTraits(.isSelected)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Breadcrumb"))
    }

    private var difficulty: some View {
        let label = QuestionMeta.DIFFICULTIES.first { $0.id == x.difficulty }?.label ?? ""
        // The bars alone, the level's name in the tooltip and for VoiceOver.
        return DifficultyIcon(level: x.difficulty, size: 16)
            .frame(minHeight: 44)
            .fixedSize()
            .help(label)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: label))
    }

    /// How the last drill went: its ring and band (the one place the band is spelled out), and a
    /// bulb when it took a hint. Tapping it shows the one thing to work on, or what to do next (the
    /// web's tooltip), in a popover on every device.
    @ViewBuilder private var lastResult: some View {
        if let result = LastResult.of(record) {
            Button { showLastResult = true } label: {
                HStack(spacing: 6) {
                    ScoreDot(band: result.band)
                    Text(verbatim: result.label).fixedSize()
                    if result.hinted {
                        MetaSymbol("lucide.lightbulb", size: 16).foregroundStyle(.iconMuted).padding(.leading, 2)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .tint(Color.muted)
            .fixedSize()
            .help(result.tip)
            .accessibilityLabel(Text(verbatim: result.hinted ? "\(result.label), with a hint" : result.label))
            .accessibilityHint(Text(verbatim: result.tip))
            .popover(isPresented: $showLastResult) {
                Text(verbatim: result.tip)
                    .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 280, alignment: .leading)
                    .padding(16)
                    .presentationCompactAdaptation(.popover)
            }
        }
    }

    /// Once there is a note: opens it; its first line is the hint.
    @ViewBuilder private var noteChip: some View {
        if !note.isEmpty {
            let preview = NotePreview.text(note)
            Button { onDialog(.note) } label: {
                MetaSymbol("lucide.notebook-pen", size: 16)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .tint(Color.muted)
            .help(preview)
            .accessibilityLabel(Text(verbatim: "Edit note"))
            .accessibilityHint(Text(verbatim: preview))
        }
    }

    // MARK: The question

    private var titleSize: CGFloat { min(32, max(24, 14 + 0.026 * stageWidth)) }

    private var stage: some View {
        let w = stageWidth
        // iPhone: Large Title 32, one size either way so Reveal never re-wraps it.
        let size = regular ? titleSize : 32
        return Text(verbatim: x.q)
            .font(.inter(.semibold, size: size, relativeTo: .title))
            .tracking(-0.025 * size)
            .lineSpacing(size * 0.04)
            .multilineTextAlignment(.center)
            .foregroundStyle(.inkStrong)
            .fixedSize(horizontal: false, vertical: true)
            // iPhone: the 32 pt prompt grows to AX1's 43 pt and no further, so a word as long as
            // "depreciation" still fits the card's line whole instead of breaking mid-word; a long
            // prompt scrolls inside the card, as the answer does.
            .dynamicTypeSize(...(regular ? .accessibility5 : .accessibility1))
            .frame(maxWidth: 620)
            .padding(.horizontal, min(24, max(0, w * 0.03)))
            .frame(maxWidth: .infinity)
            .padding(.vertical, regular ? (revealed ? 20 : 28) : 22)
            .opacity(titleOpacity)
            .textSelection(.enabled)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHeading(.h1)
            .accessibilityFocused(titleFocused)
            // iPhone: the question is where VoiceOver lands, so activating it turns the card (the
            // reveal button below has the same words).
            .accessibilityAddTraits(regular ? [] : .isButton)
            .accessibilityHint(regular ? Text(verbatim: "") : Text(verbatim: revealed ? "Hides the answer" : "Reveals the answer"))
            .accessibilityAction { if !regular { onReveal(!revealed) } }
            // VoiceOver steps from the question, where it lands, as the pointer does from the edges.
            .accessibilityActions {
                if !regular { Button(revealed ? "Hide answer" : "Reveal answer") { onReveal(!revealed) } }
                if let prev = walk.neighbor(-1) { Button("Back") { onStep(prev) } }
                if let next = walk.neighbor(1) { Button("Next") { onStep(next) } }
                let starred = progress.state.starred[x.id] == true
                Button(StudyMark.star.accessibilityLabel(on: starred)) {
                    withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) { progress.toggleStar(x.id) }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { stageWidth = $0 }
    }

    /// The part of the card that scrolls: the question, centred while the answer is hidden, then the
    /// "Other wordings" toggle and, once revealed, the answer. On iPhone the question gives way to
    /// the answer (clemente 09:15Z; the card's top line still names it). It fades at its edges, never
    /// cutting a line off at an invisible one. A pull up that starts at its end and goes 64 pt past
    /// it (the scroll view's own bounce) stars the question on iPhone; a drag that only scrolls to
    /// the end never does.
    private var middle: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if regular || !revealed { stage }
                    // On iPhone the wordings go with the question once the answer takes its place.
                    if let variants = x.variants, !variants.isEmpty, regular || !revealed { otherWordings(variants) }
                    if revealed { answer(proxy).transition(.opacity) }
                }
                .frame(minHeight: middleHeight, alignment: revealed ? .top : .center)
            }
            .scrollBounceBehavior(regular ? .basedOnSize : .always, axes: .vertical)
            .scrollIndicators(.automatic)
            .modifier(EdgeFade())
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { middleHeight = $0 }
            .onScrollPhaseChange { old, new, context in
                guard !regular else { return }
                let past = Self.pastEnd(context.geometry)
                let above = Self.pastTop(context.geometry)
                if new == .interacting, old != .interacting {
                    pullFromEnd = StarPull.atEnd(past)
                    pullFromTop = StarPull.atEnd(above)
                } else if old == .interacting, new != .interacting {
                    if StarPull.stars(fromEnd: pullFromEnd, released: past) {
                        onPullUp()
                    } else if StarPull.stars(fromEnd: pullFromTop, released: above) {
                        onPullDown()
                    }
                    pullFromEnd = false
                    pullFromTop = false
                    // Released: the cue fades whether it marked or not.
                    withAnimation(Motion.resolved(Motion.reveal, reduceMotion: reduceMotion)) { pull = nil }
                }
            }
            // The cue follows the finger while a drag that began at an edge pulls past it.
            .onScrollGeometryChange(for: PullCue.Pull?.self) { g in
                PullCue.Pull.of(top: Self.pastTop(g), end: Self.pastEnd(g))
            } action: { _, now in
                guard !regular, pullFromTop || pullFromEnd else { return }
                pull = now.flatMap { ($0.top ? pullFromTop : pullFromEnd) ? $0 : nil }
            }
            .overlay(alignment: pull?.top == false ? .bottom : .top) {
                if let pull {
                    let starred = progress.state.starred[x.id] == true
                    let weak = progress.state.tags[x.id] == .weak
                    PullCue(pull: pull, marked: pull.top ? weak : starred)
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: pull?.armed == true) { _, armed in armed }
        }
    }

    /// How far the scroll view is pulled down past the top of its content (negative below it).
    nonisolated private static func pastTop(_ g: ScrollGeometry) -> CGFloat {
        -(g.contentOffset.y + g.contentInsets.top)
    }

    /// How far the scroll view is pulled past the end of its content (negative short of it).
    nonisolated private static func pastEnd(_ g: ScrollGeometry) -> CGFloat {
        let end = max(0, g.contentSize.height + g.contentInsets.top + g.contentInsets.bottom - g.containerSize.height)
        return g.contentOffset.y + g.contentInsets.top - end
    }

    /// The other ways the question is asked belong to the question, not the answer: a quiet toggle
    /// under its title that opens them in place, before or after revealing.
    private func otherWordings(_ variants: [String]) -> some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { onWays() }
            } label: {
                HStack(spacing: 4) {
                    Text(verbatim: "Other wordings")
                    MetaSymbol("lucide.chevron-down", size: 14)
                        .rotationEffect(.degrees(waysOpen ? 180 : 0))
                        .transaction { if reduceMotion { $0.animation = nil } }
                }
                .textStyle(regular ? .label : .callout)
                .padding(.horizontal, 8)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .tint(Color.muted)
            .accessibilityValue(Text(verbatim: waysOpen ? "Expanded" : "Collapsed"))
            Wordings(variants: variants, open: waysOpen, style: .page)
                .frame(maxWidth: readingWidth, alignment: .leading)
                .padding(.bottom, waysOpen ? 8 : 0)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: The answer

    /// Revealed, the answer is one reading column: the key points and the tip, then the full answer,
    /// the framework and the past attempts, each open or closed on its own.
    private func answer(_ proxy: ScrollViewProxy) -> some View {
        let tip = x.coachTip.flatMap { $0.isEmpty ? nil : $0 }
        let above = hasKeyPoints || tip != nil
        let attempts = PastAttempt.list(record, question: x.q)
        return VStack(alignment: .leading, spacing: 0) {
            // The key points lead without a heading, as on the web; VoiceOver still names them.
            if let points = x.keyPoints, !points.isEmpty {
                KeyPointList(points: points)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text(verbatim: "Key points to remember"))
                    .accessibilityFocused($answerFocused)
            }
            if let tip {
                // No heading: a 2 pt Prep Cyan rule at its left says it's the coach's line.
                Text(verbatim: tip)
                    .textStyle(.body)
                    .lineSpacing(3)
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.top, hasKeyPoints ? 20 : 0)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: "Coaching tip"))
            }
            VStack(spacing: 0) {
                AnswerDisclosure(
                    label: coaching ? "How to answer" : "Full answer",
                    detail: AnswerSummary.words(x.a),
                    open: open.isOpen(.full, hasKeyPoints: hasKeyPoints), onToggle: { toggle(.full, proxy) }
                ) {
                    AnswerText(text: x.a)
                        .textStyle(.body)
                        .lineSpacing(3)
                        .foregroundStyle(.ink)
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(Text(verbatim: coaching ? "How to answer" : "Ideal answer"))
                }
                .id(AnswerOpen.Part.full)
                if let steps = x.framework, !steps.isEmpty {
                    AnswerDisclosure(
                        label: "How to structure it",
                        detail: steps.count == 1 ? "1 step" : "\(steps.count) steps",
                        open: open.isOpen(.framework, hasKeyPoints: hasKeyPoints), onToggle: { toggle(.framework, proxy) }
                    ) {
                        FrameworkSteps(steps: steps)
                    }
                    .id(AnswerOpen.Part.framework)
                    .overlay(alignment: .top) { Rectangle().fill(.cardBorder).frame(height: 1) }
                }
                if !attempts.isEmpty {
                    AnswerDisclosure(
                        label: "Your past attempts (\(attempts.count))",
                        detail: attempts.first.map { "Last: \($0.label), \($0.date)" },
                        open: open.isOpen(.past, hasKeyPoints: hasKeyPoints), onToggle: { toggle(.past, proxy) }
                    ) {
                        PastAttemptsList(attempts: attempts)
                    }
                    .id(AnswerOpen.Part.past)
                    .overlay(alignment: .top) { Rectangle().fill(.cardBorder).frame(height: 1) }
                }
            }
            .overlay(alignment: .top) { if above { Rectangle().fill(.cardBorder).frame(height: 1) } }
            .overlay(alignment: .bottom) { Rectangle().fill(.cardBorder).frame(height: 1) }
            .padding(.top, above ? 20 : 0)
        }
        .frame(maxWidth: readingWidth, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, regular ? 20 : 8)
        .padding(.bottom, 16)
        // Under the question on iPad and Mac; on iPhone the answer stands alone.
        .overlay(alignment: .top) { if regular { Rectangle().fill(.cardBorder).frame(height: 1) } }
    }

    /// Opening a part scrolls it into view once it has grown: the card is a fixed frame, so a part
    /// opened near the bottom would otherwise open out of sight.
    private func toggle(_ part: AnswerOpen.Part, _ proxy: ScrollViewProxy) {
        let opening = !open.isOpen(part, hasKeyPoints: hasKeyPoints)
        onPart(part)
        guard opening else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 40 : 260))
            withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { proxy.scrollTo(part) }
        }
    }

    // MARK: Actions

    /// iPad and Mac: Reveal (primary) at the left; the marks, the Coach and the menu at the right.
    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                revealButton
                Spacer(minLength: 0)
                marks(spread: false)
            }
            VStack(alignment: .leading, spacing: 6) {
                revealButton
                marks(spread: false).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private var revealButton: some View {
        Button { onReveal(!revealed) } label: {
            Label {
                // Sized to the wider label, so Reveal then Hide never moves the marks.
                ZStack(alignment: .leading) {
                    Text(verbatim: "Reveal answer").hidden()
                    Text(verbatim: revealed ? "Hide answer" : "Reveal answer")
                }
            } icon: {
                // Eye and EyeOff, 18 px at a 2 stroke.
                MetaSymbol(revealed ? "lucide.eye-off" : "lucide.eye", size: 18, weight: .semibold)
                    .contentTransition(.symbolEffect(.replace))
            }
            // One weight either way: the fill shows the change, and the label never widens.
            .font(.inter(.semibold, size: 14.5, relativeTo: .subheadline))
        }
        .studyPill(prominent: !revealed)
        .focused(focus, equals: .reveal)
        .accessibilityValue(Text(verbatim: revealed ? "Expanded" : "Collapsed"))
    }

    /// iPhone: "Reveal answer" (a Prep Cyan pill) / "Hide answer" (a quiet pill) across the card's foot,
    /// a real button for VoiceOver and the keyboard (a tap on the card does the same).
    private var revealRow: some View {
        Button { flip(to: !revealed) } label: {
            // The card's width with the eye, as the web's phone card; the label changes in place.
            Label {
                Text(verbatim: revealed ? "Hide answer" : "Reveal answer")
            } icon: {
                MetaSymbol(revealed ? "lucide.eye-off" : "lucide.eye", size: 18, weight: .semibold)
            }
            .frame(maxWidth: .infinity)
        }
        .pillButton(revealed ? .tertiary : .brand)
        .frame(maxWidth: .infinity, minHeight: 44)
        .focused(focus, equals: .reveal)
        .accessibilityValue(Text(verbatim: revealed ? "Expanded" : "Collapsed"))
        .accessibilityInputLabels([Text(verbatim: "Reveal answer"), Text(verbatim: "Hide answer"), Text(verbatim: "Tap to see the answer")])
    }

    /// iPhone: the card turns over on its vertical axis to the other side: a quarter turn, the side
    /// swaps edge-on, then the quarter turn back, so neither side shows mirrored; each quarter on
    /// the disclosure spring. With Reduce Motion the reveal's own short cross-fade instead.
    private func flip(to show: Bool) {
        guard !reduceMotion else { return onReveal(show) }
        withAnimation(Motion.disclosure) { turn = 90 } completion: {
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { turn = -90 }
            onReveal(show)
            withAnimation(Motion.disclosure) { turn = 0 }
        }
    }

    /// Crown, star, triangle: the student's original platform's order, then the Coach and the menu, at
    /// the web's 34 px on every width. A mark that is off is a quiet Icon Muted outline, as on the
    /// rows and the filter row (2026-11-11; it was the web's silver gradient).
    /// `spread` (iPhone) puts them in two groups under the button, one optical size (28 pt glyphs,
    /// the Coach's bubble drawn to match): the three study marks from its left edge, Ask Coach and
    /// the menu at its right edge (owner, 2026-11-11: bunched at the right at three sizes they read
    /// as shifted; five equal shares made one set of two kinds of thing). Otherwise they sit
    /// together at the right.
    /// Ask Coach's and the menu's colour: Prep Cyan in light, the marks' Icon Muted in dark.
    static func actionTint(_ scheme: ColorScheme) -> Color { scheme == .dark ? .iconMuted : .brand }

    private func marks(spread: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(QuestionMeta.TAGS, id: \.id) { option in
                tagButton(option.id)
                if option.id == .mastered { starButton }
            }
            if spread { Spacer(minLength: 0) }
            MarkButton(label: "Ask Coach about this question", tooltip: "Ask Coach", toggle: nil, action: onCoach) {
                CoachMark(size: spread ? 30 : 34).foregroundStyle(Self.actionTint(scheme))
            }
            .focused(focus, equals: .coach)
            .accessibilityValue(Text(verbatim: drilling ? "Expanded" : ""))
            MoreActionsMenu(question: x, side: 44, onDialog: onDialog, onDelete: onDelete)
        }
        // The web's 34 px card icons at a 1.75 stroke, as its glyphs at 32 pt, regular, scaling as
        // the title does.
        .font(.inter(.regular, size: spread ? 28 : 32, relativeTo: .title))
        // The outer glyphs meet the button's edges: each sits centred in a 44 pt target.
        .padding(.leading, spread ? -8 : 0)
        .padding(.trailing, -10)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func tagButton(_ id: QuestionMeta.Tag) -> some View {
        let on = progress.state.tags[x.id] == id
        let ui = TagUI.of(id)
        return MarkButton(label: ui.icon.accessibilityLabel(on: on), tooltip: ui.icon.tooltip(on: on), toggle: on) {
            withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) { progress.toggleTag(x.id, id) }
        } icon: {
            ui.icon.image(filled: on && ui.filled)
                .foregroundStyle(on ? Color(ui.mark) : .iconMuted)
        }
    }

    private var starButton: some View {
        let starred = progress.state.starred[x.id] == true
        return MarkButton(label: StudyMark.star.accessibilityLabel(on: starred), tooltip: StudyMark.star.tooltip(on: starred), toggle: starred) {
            withAnimation(Motion.resolved(Motion.control, reduceMotion: reduceMotion)) { progress.toggleStar(x.id) }
        } icon: {
            StudyMark.star.image(filled: starred)
                .foregroundStyle(starred ? Color.markStar : .iconMuted)
        }
    }
}

/// A part of the answer that opens in place under its own hairline row: the label and a chevron
/// (QuestionDetail.tsx `Disclosure`). Each opens and closes on its own, so two can be read side by
/// side. A 44 pt row; VoiceOver hears Expanded or Collapsed.
private struct AnswerDisclosure<Content: View>: View {
    let label: String
    /// What's inside, in a few words, under the label ("320 words", "4 steps").
    var detail: String?
    let open: Bool
    let onToggle: () -> Void
    @ViewBuilder let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { onToggle() }
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: label)
                            .textStyle(.title)
                            .foregroundStyle(.inkStrong)
                        if let detail {
                            Text(verbatim: detail)
                                .textStyle(.callout)
                                .monospacedDigit()
                                .foregroundStyle(.muted)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 8)
                    Spacer(minLength: 0)
                    MetaSymbol("lucide.chevron-down", size: 16)
                        .foregroundStyle(.iconMuted)
                        .rotationEffect(.degrees(open ? 180 : 0))
                        .transaction { if reduceMotion { $0.animation = nil } }
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(Text(verbatim: open ? "Expanded" : "Collapsed"))
            if open {
                content
                    .padding(.top, 4)
                    .padding(.bottom, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Slides down from under its header (only fades with Reduce Motion on).
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        // The part slides out from under the header, not over it.
        .clipped()
    }
}

/// The order to say it in (the question's answer framework), numbered in the text's own color.
private struct FrameworkSteps: View {
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(verbatim: "\(i + 1)")
                        .foregroundStyle(.muted)
                        .monospacedDigit()
                        .frame(width: 16, alignment: .trailing)
                        .accessibilityHidden(true)
                    Text(verbatim: step)
                        .foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text(verbatim: "Step \(i + 1), \(step)"))
            }
        }
        .textStyle(.body)
        .textSelection(.enabled)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Answer framework"))
    }
}

/// Every saved attempt, newest first: when, how it went, and what it missed.
private struct PastAttemptsList: View {
    let attempts: [PastAttempt]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(attempts.enumerated()), id: \.element.id) { i, a in
                if i > 0 { Rectangle().fill(.cardBorder).frame(height: 1) }
                HStack(alignment: .top, spacing: 12) {
                    Text(verbatim: a.date)
                        .foregroundStyle(.muted)
                        .monospacedDigit()
                        .frame(width: 56, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            ScoreDot(band: a.band)
                            Text(verbatim: a.label).font(.inter(.medium, size: 14, relativeTo: .subheadline)).foregroundStyle(.inkStrong)
                            if a.helped {
                                Text(verbatim: "· with help").foregroundStyle(.muted)
                            } else if a.hinted {
                                Text(verbatim: "· with a hint").foregroundStyle(.muted)
                            }
                        }
                        if let takeaway = a.takeaway { Text(verbatim: takeaway).foregroundStyle(.cardBody) }
                        if let askedAs = a.askedAs { Text(verbatim: "Asked as: \(askedAs)").foregroundStyle(.muted) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
            }
        }
        .font(.inter(.regular, size: 14, relativeTo: .subheadline))
        .textSelection(.enabled)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Past attempts"))
    }
}

/// Fades the top and bottom edges of a scroll view where more lies beyond them, so scrolled text
/// ends in a fade, never a hard line; nothing fades where the content is at rest at that edge.
private struct EdgeFade: ViewModifier {
    private struct Fades: Equatable {
        var top: CGFloat
        var bottom: CGFloat
    }

    @State private var fades = Fades(top: 0, bottom: 0)
    private static let length: CGFloat = 22

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Fades.self) { g in
                let y = g.contentOffset.y + g.contentInsets.top
                let end = max(0, g.contentSize.height + g.contentInsets.top + g.contentInsets.bottom - g.containerSize.height)
                return Fades(top: min(1, max(0, y / 16)), bottom: min(1, max(0, (end - y) / 16)))
            } action: { _, new in
                fades = new
            }
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(1 - fades.top), .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: Self.length)
                    Rectangle()
                    LinearGradient(colors: [.black, .black.opacity(1 - fades.bottom)], startPoint: .top, endPoint: .bottom)
                        .frame(height: Self.length)
                }
            }
    }
}

/// `.question-card-label`: 13 pt semibold Muted.
private struct CardLabel: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.inter(.semibold, size: 13, relativeTo: .subheadline))
            .foregroundStyle(.muted)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Back / N of M / Next

/// Inside the card at its foot (iPad and Mac): Back at the left, the position in the middle, Next
/// at the right, over a hairline.
private struct StepsRow: View {
    let walk: QuestionWalk
    let revealed: Bool
    let onStep: (Question) -> Void
    let onFinish: (() -> Void)?

    var body: some View {
        let next = walk.neighbor(1)
        let primary = revealed && next != nil
        HStack(spacing: 12) {
            StepButton(kind: .back, target: walk.neighbor(-1), primary: false, onStep: onStep)
                .frame(maxWidth: .infinity, alignment: .leading)
            StepsPosition(position: walk.position)
            Group {
                if let onFinish {
                    // A sealed drill ends here: Finish shows how it went and returns to where it began.
                    Button(action: onFinish) {
                        Text(verbatim: "Finish").font(.inter(.semibold, size: 14, relativeTo: .subheadline))
                    }
                    .studyPill(prominent: true, outlined: true)
                } else {
                    StepButton(kind: .next, target: next, primary: primary, onStep: onStep)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.top, 16)
        .overlay(alignment: .top) { Rectangle().fill(.cardBorder).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Previous and next question"))
    }
}

/// "12 of 45": where the question is in the walk.
private struct StepsPosition: View {
    let position: String

    var body: some View {
        Text(verbatim: position)
            .font(.inter(.regular, size: 13, relativeTo: .subheadline))
            .monospacedDigit()
            .foregroundStyle(.muted)
            .lineLimit(1)
            .fixedSize()
    }
}

/// Back or Next as a round chevron around the bare position (QuestionDetail.tsx:562-597), named
/// for the question it goes to, disabled at the walk's end; Next fills Prep Cyan once the answer
/// shows.
private struct StepButton: View {
    enum Kind { case back, next }
    let kind: Kind
    let target: Question?
    /// Next once the answer is showing: the main action.
    let primary: Bool
    let onStep: (Question) -> Void

    var body: some View {
        Button { if let target { onStep(target) } } label: {
            arrow(kind == .back ? "lucide.chevron-left" : "lucide.chevron-right")
        }
        .outlineButton(
            .circle, fill: primary ? Color.brand : .surface, border: primary ? Color.brand : .cardBorderHover,
            foreground: primary ? Color.page : .inkStrong)
        .disabled(target == nil)
        .help(kind == .back ? "Back" : "Next")
        .accessibilityLabel(Text(verbatim: label))
    }

    private var label: String {
        guard let target else { return kind == .back ? "Back" : "Next" }
        return kind == .back ? "Back to the previous question: \(target.q)" : "Next question: \(target.q)"
    }

    /// ChevronLeft and ChevronRight, 20 px at a 2 stroke.
    private func arrow(_ name: String) -> some View {
        MetaSymbol(name, size: 20, weight: .semibold)
    }
}

extension View {
    /// The card's Reveal and Back / Next on the shared outline: Prep Cyan when it is the step
    /// to take (Reveal answer, Next once the answer shows), otherwise quiet: Hide answer the web's
    /// Row Tint pill, Back and Next (`outlined`) its white pill with a Card Border Hover rule
    /// (QuestionDetail.tsx:229-231). Only the colours change, so a button keeps keyboard focus as
    /// it flips and its label never widens.
    fileprivate func studyPill(prominent: Bool, outlined: Bool = false) -> some View {
        outlineButton(
            .capsule,
            fill: prominent ? Color.brand : outlined ? .surface : .row,
            border: prominent ? Color.brand : outlined ? .cardBorderHover : .row,
            foreground: prominent ? Color.page : .inkStrong
        )
    }
}

// MARK: - Shortcuts

/// "Shortcuts" on the card's header (iPad and Mac): a small popover listing the page's keys.
private struct ShortcutsButton: View {
    @State private var open = false

    var body: some View {
        Button { open.toggle() } label: {
            // The keyboard alone; "Shortcuts" is its tooltip and name.
            MetaSymbol("lucide.keyboard", size: 16)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .tint(Color.muted)
        .help("Shortcuts")
        .accessibilityLabel("Shortcuts")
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
            .font(.inter(.regular, size: 13, relativeTo: .subheadline))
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
            .font(.inter(.medium, size: 13, relativeTo: .caption))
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
    let apply: ((inout QuestionView) -> Void) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // What's on, removable, and the way to take them all off (none: the line goes).
            if !walk.filters.isEmpty || showAll != nil {
                BrowsingLine(
                    scope: walk.scope,
                    filters: walk.filters,
                    onRemove: { chip in apply { QuestionWalk.remove(chip, from: &$0) } },
                    onShowAll: showAll
                )
            }
            if walk.controls {
                VStack(alignment: .leading, spacing: 12) {
                    FilterButtons(
                        facets: facets,
                        starred: walk.view.starred,
                        onToggle: { key, id in apply { QuestionWalk.toggle(key, id, in: &$0) } },
                        onStarred: { apply { $0.starred.toggle() } }
                    )
                }
                .padding(.top, !walk.filters.isEmpty || showAll != nil ? 12 : 0)
                .overlay(alignment: .top) {
                    if !walk.filters.isEmpty || showAll != nil { Rectangle().fill(.cardBorder).frame(height: 1) }
                }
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

    /// Frequency, Difficulty, Score and Your tags, as the list page's facets.
    private var facets: [FilterControls.Facet] {
        let v = walk.view
        return [
            FilterControls.Facet(
                key: "tiers", label: "Frequency",
                options: QuestionMeta.LIST_TIERS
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

/// Which list Back, Next and Contents walk (QuestionDetail.tsx `BrowsingLine`): each filter on as
/// its glyph (removable where `onRemove` is given), how many questions there are where `count` is
/// given, and "Show all in …" as an icon that takes the filters off on this question. Without
/// `onRemove` (in Contents) the line only reports.
private struct BrowsingLine: View {
    let scope: String
    let filters: [QuestionWalk.Filter]
    var count: Int? = nil
    var onRemove: ((QuestionWalk.Chip) -> Void)? = nil
    var onShowAll: (() -> Void)? = nil

    var body: some View {
        Flow(spacing: 6) {
            ForEach(filters, id: \.key) { f in
                FilterChipButton(chip: FilterControls.FilterChip(
                    key: f.key, label: f.label, icon: icon(f.chip),
                    remove: onRemove == nil ? nil : { onRemove?(f.chip) }))
            }
            if let count {
                Text(verbatim: count.formatted())
                    .monospacedDigit()
                    .frame(minHeight: 30)
                    .accessibilityLabel("\(count.formatted()) \(count == 1 ? "question" : "questions")")
            }
            if let onShowAll {
                Button(action: onShowAll) {
                    // Lucide FilterX's meaning: the filters off.
                    MetaSymbol("lucide.filter-x", size: 16)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .tint(Color.ink)
                .help("Show all in \(scope)")
                .accessibilityLabel("Show all in \(scope)")
            }
        }
        .font(.inter(.regular, size: 13, relativeTo: .footnote))
        .foregroundStyle(.muted)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Browsing"))
    }

    private func icon(_ chip: QuestionWalk.Chip) -> AnyView? {
        switch chip {
        // Goal, 14 px at a 2 stroke.
        case .concept: AnyView(MetaSymbol("lucide.goal"))
        case .query: nil
        case .tier(let t): AnyView(TierIcon(tier: t))
        case .difficulty(let d): AnyView(DifficultyIcon(level: d))
        case .score(let b): AnyView(ScoreDot(band: b))
        case .tag(let t): AnyView(TagIcon(tag: t, on: true))
        case .starred: AnyView(StudyMark.star.image(filled: false).foregroundStyle(.star))
        }
    }
}

// MARK: - Contents

/// Every question in the walk, searchable, the current one marked; another topic can be looked at
/// without leaving this question until one is picked. In a navigation stack titled "Contents" with
/// the standard Close: the topic select, the Browsing line, the find field (the bar's search on iOS;
/// a system field on the Mac, whose popover has no bar) and Starred, then the rows as a plain List.
private struct ContentsPanel: View {
    let walk: QuestionWalk
    /// iPad and Mac: the find field takes focus on open, as in the web's drawer.
    let focusFind: Bool
    let onPick: (Question) -> Void
    let onSwitch: (String, Question) -> Void
    let onClose: () -> Void

    @Environment(ProgressStore.self) private var progress
    @State private var query = ""
    /// Narrows only this panel; picking still steps through the full walk after.
    @State private var starredOnly = false
    @State private var shownTopic: String?
    @FocusState private var findFocused: Bool
    @ScaledMetric(relativeTo: .caption) private var numberColumn: CGFloat = 62

    private var topic: String { shownTopic ?? walk.topic }
    private var otherTopic: Bool { topic != walk.topic }

    var body: some View {
        NavigationStack {
            panel
                .sheetHeader("Contents", closeLabel: "Close contents", onClose: onClose)
        }
        .task { if focusFind { findFocused = true } }
    }

    private var panel: some View {
        let shownList = otherTopic ? walk.listFor(topic) : walk.list
        let q = Utils.normalize(Utils.trim(query))
        let items = shownList.indices.compactMap { i -> ContentsItem? in
            let x = shownList[i]
            let shown = (!starredOnly || progress.state.starred[x.id] == true)
                && (q.isEmpty || Utils.includes(Utils.normalize("\(x.number) \(x.q)"), q))
            return shown ? ContentsItem(i: i, x: x) : nil
        }
        // A topic header before each run when the list spans topics and nothing is searched.
        let headed = q.isEmpty && Set(shownList.map(walk.chapterOf)).count > 1
        let count = shownList.count
        let empty = starredOnly && q.isEmpty ? "No starred questions in this list yet." : "No question matches that."
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                findField
                // The topic, how many questions, and Starred on one line; stacked at large text.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.tight) {
                        topicPicker.fixedSize()
                        Spacer(minLength: 0)
                        browsing(count)
                        starredToggle
                    }
                    VStack(alignment: .leading, spacing: Space.tight) {
                        topicPicker
                        HStack(spacing: Space.tight) {
                            browsing(count)
                            Spacer(minLength: 0)
                            starredToggle
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            ScrollViewReader { scroller in
                List {
                    ForEach(runs(items, headed: headed)) { run in
                        SwiftUI.Section {
                            ForEach(run.items) { item in
                                row(item.x, current: !otherTopic && item.i == walk.index) {
                                    if otherTopic { onSwitch(topic, item.x) } else { onPick(item.x) }
                                }
                                .id(item.x.id)
                            }
                        } header: {
                            if let title = run.title {
                                Text(verbatim: title)
                                    .font(.inter(.medium, size: 13, relativeTo: .caption))
                                    .foregroundStyle(.muted)
                                    .textCase(nil)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollDismissesKeyboard(.interactively)
                .overlay {
                    if items.isEmpty {
                        // Text only, as the web's (QuestionDetail.tsx:1058-1065).
                        ContentUnavailableView {
                            EmptyView()
                        } description: {
                            Text(verbatim: empty)
                                .font(.inter(.regular, size: 13, relativeTo: .footnote))
                                .foregroundStyle(.cardBody)
                        }
                    }
                }
                .onAppear { scroller.scrollTo(walk.open.id, anchor: .center) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func browsing(_ count: Int) -> some View {
        BrowsingLine(scope: otherTopic ? topic : walk.scope, filters: walk.filters, count: count)
    }

    /// The find field, a rounded search field at the top of the sheet (Figma 13 Contents); the
    /// system's own search bar is not used, as the sheet's header is a row of its own.
    private var findField: some View {
        HStack(spacing: Space.tight) {
            Image(icon: "lucide.search")
                .foregroundStyle(.searchIcon)
                .accessibilityHidden(true)
            TextField(text: $query, prompt: Text(verbatim: "Find a question or number").foregroundStyle(Color.searchPlaceholder)) {
                Text(verbatim: "Find a question")
            }
            .textStyle(.body)
            .foregroundStyle(.ink)
            .textFieldStyle(.plain)
            .focused($findFocused)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .submitLabel(.search)
        }
        .padding(.horizontal, Space.base)
        .frame(minHeight: 44)
        .background(.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(.controlBorder))
    }

    /// The rows in runs under one header each: a topic's, or one unheaded run.
    private func runs(_ items: [ContentsItem], headed: Bool) -> [ContentsRun] {
        guard headed else { return [ContentsRun(title: nil, items: items)] }
        var runs: [ContentsRun] = []
        for item in items {
            let chapter = walk.chapterOf(item.x)
            if runs.last?.title == chapter {
                runs[runs.count - 1].items.append(item)
            } else {
                runs.append(ContentsRun(title: chapter, items: [item]))
            }
        }
        return runs
    }

    private func row(_ x: Question, current: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(verbatim: x.number)
                    .textStyle(.label)
                    .monospacedDigit()
                    .foregroundStyle(.muted)
                    .fixedSize()
                    .frame(width: numberColumn, alignment: .leading)
                Text(verbatim: x.q)
                    .font(current ? TextStyle.bodyMedium.font : TextStyle.body.font)
                    .foregroundStyle(current ? Color.inkStrong : .ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if progress.state.starred[x.id] == true {
                    StudyMark.star.image(filled: true)
                        .font(.footnote)
                        .foregroundStyle(.markStar)
                        // The web's glyph is decorative, so the mark becomes one named element.
                        .accessibilityElement()
                        .accessibilityLabel(Text(verbatim: "Starred"))
                }
            }
            .contentShape(.rect)
        }
        #if os(macOS)
        // A List on the Mac draws a push button otherwise; the row is the target, borderless keeping
        // the focus ring.
        .buttonStyle(.borderless)
        #endif
        // The web marks the current row with the Tab fill.
        .listRowBackground(current ? Color.brandSoft : nil)
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    /// The web's topic `<select>` (named "Topic"): the walk's own scope first when it isn't a topic
    /// (My questions), then every topic in order, the current one marked.
    private var topicPicker: some View {
        let topics = walk.catalog.chapters.map(\.name)
        let options = (topics.contains(walk.topic) ? [] : [walk.topic]) + topics
        return SelectButton(title: "Topic", selection: Binding(get: { topic }, set: { shownTopic = $0 }),
                            options: options.map { (value: $0, label: $0) })
    }

    /// Starred: narrows the rows to the starred ones, a button Toggle as the bank's.
    private var starredToggle: some View {
        Toggle(isOn: $starredOnly) {
            Label { Text(verbatim: "Starred") } icon: { StarMark(on: starredOnly) }
        }
        .toggleStyle(.button)
        .buttonStyle(.bordered)
        #if os(iOS)
        .controlSize(.large)
        #endif
        .font(.inter(.medium, size: 13, relativeTo: .footnote))
        .tint(starredOnly ? Color.star : Color.ink)
        .fixedSize()
    }
}

/// One row Contents shows: the question's place in the list (`i`) and the question.
private struct ContentsItem: Identifiable {
    let i: Int
    let x: Question
    var id: String { x.id }
}

/// A run of Contents rows under one header (a topic's when the list spans topics).
private struct ContentsRun: Identifiable {
    let title: String?
    var items: [ContentsItem]
    var id: String { items.first?.id ?? "" }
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
        // The web lights the edge on hover, focus and drag; here the system shows it: the resize
        // pointer on the Mac, the pointer's highlight on iPad, and the focus ring for the keyboard.
        RoundedRectangle(cornerRadius: 1)
            .fill(.cardBorderHover)
            .frame(width: 2, height: 28)
            .offset(x: 5)
        .frame(width: 12)
        .frame(maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        #if os(macOS)
        .pointerStyle(.columnResize)
        #else
        .hoverEffect(.highlight)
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

/// iPhone: when a pull on the card stars its question. `past` is how far the scroll view is pulled
/// past the end of its content (negative short of it).
enum StarPull {
    /// How far past the edge a pull must go to mark.
    static let distance: CGFloat = 64

    /// The drag began at the end (within a point), so a further pull is meant.
    static func atEnd(_ past: CGFloat) -> Bool { past >= -1 }

    /// Released 64 pt past the end, from a drag that began there: a drag that only scrolled to
    /// the end never stars. The top works the same way for Weak (pulled down past it).
    static func stars(fromEnd: Bool, released past: CGFloat) -> Bool { fromEnd && past > distance }
}

/// iPhone: what a pull past the card's edge is about to do, in the gap it opens: Weak's triangle at
/// the top, the star at the end, Icon Muted and growing from 60% to full size with the pull; past
/// the mark distance it takes its colour (the star filled) with "Release to …" beside it. Under
/// Reduce Motion it doesn't grow, only shows and changes colour. VoiceOver has the mark buttons.
private struct PullCue: View {
    struct Pull: Equatable {
        /// Pulled down past the top (Weak), else up past the end (Star).
        let top: Bool
        let past: CGFloat
        var armed: Bool { past > StarPull.distance }

        /// The edge pulled past, if either is.
        static func of(top: CGFloat, end: CGFloat) -> Pull? {
            top > 0 ? Pull(top: true, past: top) : end > 0 ? Pull(top: false, past: end) : nil
        }
    }

    let pull: Pull
    /// The question already has the mark, so releasing takes it off.
    let marked: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let grown = min(pull.past / StarPull.distance, 1)
        HStack(spacing: Space.tight) {
            icon
            if pull.armed {
                Text(verbatim: label)
                    .textStyle(.calloutMedium)
                    .foregroundStyle(.muted)
                    .fixedSize()
                    .transition(.opacity)
            }
        }
        .scaleEffect(reduceMotion ? 1 : 0.6 + 0.4 * grown)
        .opacity(reduceMotion ? 1 : grown)
        .motion(Motion.reveal, value: pull.armed)
        // Centred in the gap the pull opens; it never takes a touch.
        .frame(maxWidth: .infinity)
        .frame(height: pull.past)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var icon: some View {
        Group {
            if pull.top {
                Image(icon: StudyMark.weak.symbol)
                    .foregroundStyle(pull.armed ? Color.markWeak : .iconMuted)
            } else {
                StarMark(on: pull.armed, offStyle: AnyShapeStyle(Color.iconMuted))
            }
        }
        .font(.system(size: 28, weight: .regular))
    }

    private var label: String {
        pull.top ? (marked ? "Release to unmark" : "Release to mark Weak") : (marked ? "Release to unstar" : "Release to star")
    }
}

/// The question's … menu, in the web's order: Add note (Edit note once there is one), Add
/// to set…, then Report a problem; on the student's own question, Edit and Delete in its place.
enum QuestionMoreAction: Hashable, Sendable {
    case note, set, edit, delete, report

    static func actions(own: Bool) -> [QuestionMoreAction] {
        own ? [.note, .set, .edit, .delete] : [.note, .set, .report]
    }

    func label(hasNote: Bool) -> String {
        switch self {
        case .note: hasNote ? "Edit note" : "Add note"
        case .set: "Add to set…"
        case .edit: "Edit question"
        case .delete: "Delete question"
        case .report: "Report a problem"
        }
    }

    /// Its icon: the web's own Lucide glyphs.
    var icon: String {
        switch self {
        case .note: "lucide.notebook-pen"
        case .set: "lucide.list-plus"
        case .edit: "lucide.pen-line"
        case .delete: "lucide.trash-2"
        case .report: "lucide.flag"
        }
    }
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

// MARK: - A sealed drill's run

/// Keeps the run a sealed drill froze for this page, so answering a question (which can change
/// a question's score band) never rebuilds the set under the student. The web memoizes it on the
/// address and the open question (QuestionBank.tsx:431-450); `fresh` (`drill=1`) applies to the
/// first one only, as a step is a plain address without it.
/// The page's walks, kept while the list, role, progress and content they were made from stay the
/// same. A walk sorts its topic, and the page asked for one on every redraw, twice per finger
/// movement while swiping (the open card and the one under it).
@MainActor final class WalkCache {
    private var view: QuestionView?
    private var role = ""
    private var state: Progress.State?
    private var catalog: ObjectIdentifier?
    private var made: [String: QuestionWalk] = [:]

    func walk(
        _ number: String, view: QuestionView, role: String, state: Progress.State, catalog: Catalog,
        make: () -> QuestionWalk?
    ) -> QuestionWalk? {
        let content = ObjectIdentifier(catalog)
        if self.view != view || self.role != role || self.catalog != content || self.state != state {
            self.view = view
            self.role = role
            self.catalog = content
            self.state = state
            made = [:]
        }
        if let walk = made[number] { return walk }
        let walk = make()
        made[number] = walk
        return walk
    }
}

@MainActor final class RunCache {
    private var key: String?
    private var made: [String: Run?] = [:]
    private var first = true

    func run(for view: QuestionView, number: String, fresh: Bool, make: (Bool) -> Run?) -> Run? {
        guard let set = view.drillSet, let from = view.from else { return nil }
        let key = Run.key(set, from: from)
        if self.key != key {
            self.key = key
            made = [:]
        }
        if let cached = made[number] { return cached }
        let run = make(fresh && first)
        first = false
        made[number] = .some(run)
        return run
    }
}

// MARK: - A sealed drill's Finish

/// What a sealed drill came to when its last question is done (QuestionDetail.tsx:712-745): how many
/// were drilled, how many came up a band, how many sit at Nailed It. The button returns to where
/// the drill began.
struct FinishSheet: View {
    let sealed: QuestionWalk.Sealed
    let summary: Run.Summary
    let onFinish: () -> Void

    @Environment(\.dismiss) private var dismiss

    /// The dialog's rows, in the web's order.
    var rows: [(label: String, value: String)] {
        [("Drilled", "\(summary.drilled) of \(summary.total)"), ("Came up a band", "\(summary.up)"), ("Nailed It", "\(summary.nailed)")]
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 0) {
                    ForEach(rows, id: \.label) { row in
                        HStack(spacing: 16) {
                            Text(verbatim: row.label).foregroundStyle(.cardBody)
                            Spacer(minLength: 8)
                            Text(verbatim: row.value).fontWeight(.medium).foregroundStyle(.inkStrong).monospacedDigit()
                        }
                        .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                        .frame(minHeight: 44)
                        .accessibilityElement(children: .combine)
                        .overlay(alignment: .bottom) { Rectangle().fill(Color.cardBorder).frame(height: 1).accessibilityHidden(true) }
                    }
                }
                .overlay(alignment: .top) { Rectangle().fill(Color.cardBorder).frame(height: 1).accessibilityHidden(true) }
                .padding(.top, 12)
                Button(action: onFinish) {
                    Text(verbatim: "Back to \(sealed.back)")
                }
                .pillButton(.brand)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 20)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.page)
            .navigationTitle(Text(verbatim: sealed.name))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                SheetClose(label: "Close") { dismiss() }
            }
        }
        .presentationDetents([.height(300), .large])
        .presentationDragIndicator(.visible)
    }
}
