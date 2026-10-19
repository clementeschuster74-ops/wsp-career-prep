import SwiftUI

// The placement test, inside Progress at /progress/test (src/components/report/PlacementTest.tsx;
// docs/CURRENT_STATE.md): a start page, then one question at a time, then the results and the plan
// built from them. It reuses the drill's scoring and saving: each answer is an ordinary drill, so
// the rest of Progress, Weak spots and the Question Bank all see it (P-90). The test is per role
// (P-84): another role's test shows that role's start page.
//
// Built from the system's pieces: the pills are `.pillButton` (system bordered buttons), Dictate a
// button-style `Toggle` in the shared `outlineButton`, the progress meter is `Bar` (a system
// `ProgressView`), the question and summary cards are `GroupBox`es, the rules `Divider`s, the
// answer is a vertical `TextField`, Every answer is a `DisclosureGroup`, and the runner's answer
// buttons sit in a `safeAreaBar`. The one custom view is `SplitBar` (right, partly right and wrong
// as one stacked bar), which SwiftUI has no control for.
//
// Layout. iPad and Mac follow the web at Laptop L: an 820 pt column centred in the workspace; the
// start page's facts in one card (a tinted chip, the fact, its line); the runner's card with I don't know and Submit
// apart in the bar under it; the results' summary card with its status and action side by side,
// By topic rows as name | split bar | counts, and the "Every answer" disclosure.
//
// What moved, on every width: the web's in-page "‹ Progress" is the system navigation bar's back
// button (with its edge swipe and, on the Mac, ⌘[), and the title "Placement test" sits in the bar,
// inline, on every screen (Apple's guidelines: the system back, a bar title under 15 characters).
// The page keeps the web's h1 with its icon ("Placement test", and "Placement test results" on
// Results, too long for the bar), as the native spec's Placement test section says.
//
// iPhone (compared with the web at 375 px):
// - The start fits one screen (clemente's own canvas edit, 2026-10-16): no page heading or intro
//   (the bar says "Placement test"), five roomy rows in one card with one short line each, Start
//   pinned in the bottom bar with the replace note above it.
// - Everything else is already one column on the web at 375 px and keeps that order: the facts
//   stack (title, then its line under it), I don't know and Submit answer share their row 1 : 1.4
//   (in the bottom bar, above the keyboard), the results' status sits above its button, each By
//   topic row shows the name and counts on one line with the bar under them, and Every answer stays
//   collapsed behind its disclosure. Nothing moved behind a tap that the web shows.
// - At accessibility text sizes, rows that sit side by side (the answer buttons, the status and its
//   button, a topic's name and counts) stack, so nothing clips.
//
// Navigation, as the web's addresses: Retake the test replaces this screen with
// `.placementTest(new: true)` (the web's /progress/test?new, the start page over a finished test),
// so no second screen with its own model waits under it and Back returns to Progress; on a screen
// that is already ?new it shows the start page again in place. Starting records
// `.placementTest()` as the window's place in place (`Router.replaceInPlace`), as the web replaces
// the address without remounting the test. "See your plan" goes back to the Progress root with
// `Router.showsPlan` set (/progress?plan), which opens the plan.
//
// Native touches: the system navigation bar on every width, its back button (and long-press
// history) returning to Progress, the inline title "Placement test". The runner is a focus screen:
// the iPhone tab bar hides, and I don't know and Submit answer pin to a bottom bar above the
// keyboard (⌘Return submits); scrolling dismisses the keyboard. A success haptic when the results
// arrive; the results' counts roll as numbers.
//
// Logic that tests read lives on `PlacementTestModel` and `PlacementCopy` below.

/// The test's start page, runner or results, under the system bar's back button and title.
struct PlacementTestView: View {
    @Environment(\.content) private var catalog
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roles
    @Environment(Router.self) private var router
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The web's `?new` (`Route.placementTest(new:)`): the start page over a test there is (Retake
    /// the test, from the results or the plan).
    private let new: Bool
    /// Cleared once the test starts, so the runner shows at once.
    @State private var fresh: Bool
    @State private var model = PlacementTestModel()
    @State private var draft = PlacementDraft()
    @State private var width: CGFloat = 0

    init(new: Bool = false) {
        self.new = new
        _fresh = State(initialValue: new)
    }

    private enum Screen: Hashable { case start, runner, results }
    private static let top = "placement-top"

    var body: some View {
        let role = roles.role
        let test = PlacementTestModel.test(progress.state.placement, role: role)
        let screen: Screen = test == nil || fresh ? .start : (test?.finishedAt ?? 0) == 0 ? .runner : .results
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear.frame(height: 0).id(Self.top)
                Group {
                    switch screen {
                    case .start:
                        PlacementStart(role: role, last: test) { started() }
                    case .runner:
                        if let test { PlacementRunner(test: test, model: model, draft: draft, onStop: { toProgress() }) }
                    case .results:
                        if let test {
                            PlacementResults(test: test, onRetake: { retake() }, onBack: { toProgress() })
                        }
                    }
                }
                .transition(Motion.transition(reduceMotion: reduceMotion))
            }
            .frame(maxWidth: 820, alignment: .leading)
            .padding(.horizontal, regular ? ShellRules.gutter(width: width) : 12)
            .padding(.top, regular ? 40 : 24)
            .padding(.bottom, 64)
            .frame(maxWidth: .infinity)
            .motion(Motion.reveal, value: screen)
        }
        // A new screen opens at its top, as the web's navigation does.
        .onChange(of: screen) { proxy.scrollTo(Self.top, anchor: .top) }
        // The runner's answer buttons stay above the keyboard and in thumb reach.
        .safeAreaBar(edge: .bottom) { answerBar(screen) }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.page)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        // The test just finished: its results replace the runner.
        .sensoryFeedback(trigger: screen) { old, new in old == .runner && new == .results ? .success : nil }
        // The bar's title on every screen; Results keeps its longer heading in the page.
        .navigationTitle(Text(verbatim: "Placement test"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        // The runner is a focus screen, like the drill: no tab bar on iPhone.
        .toolbarVisibility(screen == .runner ? .hidden : .automatic, for: .tabBar)
        #endif
    }

    /// I don't know and Submit while a question is on screen, in the page's column.
    @ViewBuilder private func answerBar(_ screen: Screen) -> some View {
        if screen == .start, !regular {
            let test = PlacementTestModel.test(progress.state.placement, role: roles.role)
            PlacementStartButton(role: roles.role, last: test) { started() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        } else if screen == .runner, draft.asking, let x = draft.question {
            PlacementAnswerBar(draft: draft) { _ = model.submit(x, $0, progress: progress) }
                .frame(maxWidth: 820)
                .padding(.horizontal, regular ? ShellRules.gutter(width: width) : 12)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
        }
    }

    /// The test began: the web's `navigate(TEST_PATH, { replace: true })`, so the address no longer
    /// asks for the start page (a restored window shows the runner). In place, as the web's same
    /// mounted component carries on: swapping the route would rebuild this screen and its model.
    private func started() {
        fresh = false
        guard new else { return }
        router.replaceInPlace(.placementTest(new: true), with: .placementTest())
    }

    /// Retake the test: the start page in this screen's place. Pushing it would leave this screen,
    /// with its own model, under it, so Back after starting would land on a stale runner.
    private func retake() {
        if new {
            // Already /progress/test?new (started in place): the same route can't replace itself,
            // so show the start page again and forget the in-place move.
            fresh = true
            router.replaceInPlace(.placementTest(new: true), with: .placementTest(new: true))
        } else {
            router.replaceTop(with: .placementTest(new: true))
        }
    }

    /// The web's `navigate(PAGE_PATH['report-card'])`: Progress, with nothing pushed.
    private func toProgress() {
        router.openLink(DeepLinks.Location(Routes.WebPage.reportCard.path), in: catalog)
    }
}

// MARK: - Shared pieces

/// The workspace's h1 with the test's icon (index.css: 28/36, 25 pt Bankers' Green icon).
private struct PlacementTitle: View {
    let text: String

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            // Lucide's ClipboardCheck at stroke 1.75, the web's own glyph filling its box.
            Image(icon: "lucide.clipboard-check")
                .font(.system(size: 25, weight: .regular))
                .foregroundStyle(Color.brand)
                .frame(width: 25, height: 25)
                .accessibilityHidden(true)
            Text(text)
                .textStyle(.headline)
                .foregroundStyle(Color.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 12)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A pill's label as the web writes it: the words, then the arrow (the pill sets size and type).
private struct ArrowLabel: View {
    let title: String
    var arrow = true

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: title)
            if arrow { Image(icon: "lucide.arrow-right").accessibilityHidden(true) }
        }
    }
}

/// Right, partly right and wrong as one thin bar (labelled in words beside it).
private struct SplitBar: View {
    let right: Int
    let partly: Int
    let total: Int

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                Rectangle().fill(Color.progress)
                    .frame(width: total > 0 ? geo.size.width * Double(right) / Double(total) : 0)
                Rectangle().fill(Color.progress.opacity(0.45))
                    .frame(width: total > 0 ? geo.size.width * Double(partly) / Double(total) : 0)
            }
        }
        .background(Color.ink.opacity(0.1))
        .clipShape(.capsule)
        .accessibilityHidden(true)
    }
}

/// The bar's key (P-75): each of its colours with its name and count, so the bar isn't read by
/// colour alone. System labels, each read as one element.
private struct SplitLegend: View {
    let tally: PlacementCopy.Tally

    var body: some View {
        Flow(spacing: 12, rowSpacing: 4) {
            item("Right", tally.right, Color.progress)
            item("Partly right", tally.partly, Color.progress.opacity(0.45))
            item("Wrong", tally.wrong, Color.ink.opacity(0.1))
        }
    }

    private func item(_ name: String, _ count: Int, _ swatch: Color) -> some View {
        Label {
            Text(verbatim: "\(name) \(count)")
                .font(.inter(.regular, size: 12.5, relativeTo: .footnote))
                .foregroundStyle(Color.cardBody)
                .monospacedDigit()
        } icon: {
            Circle().fill(swatch).frame(width: 8, height: 8)
        }
        .labelStyle(.titleAndIcon)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Start

private struct PlacementStart: View {
    let role: String
    /// The role's last test, which starting again replaces; its answers stay as practice.
    let last: Progress.Placement?
    let onStarted: () -> Void

    @Environment(\.content) private var catalog
    @Environment(ProgressStore.self) private var progress
    @Environment(GoalsStore.self) private var goals
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let items = Placement.selectTest(role, progress.state.drills, in: catalog)
        // The plan clause only where the intro, which says it already, is hidden (iPhone).
        let facts = PlacementCopy.facts(items, interviewDate: regular ? nil : goals.goals.interviewDate, in: catalog)
        VStack(alignment: .leading, spacing: 0) {
            // iPhone (clemente's own canvas edit, 2026-10-16): the bar's "Placement test" names the
            // page (VoiceOver reads it there) and the facts say it all, so no heading or intro.
            // iPad and Mac keep the web's heading and intro.
            if regular {
                PlacementTitle(text: "Placement test")
                Text(verbatim: PlacementCopy.intro(count: items.count, role: role, interviewDate: goals.goals.interviewDate))
                    .font(.inter(.regular, size: 15, relativeTo: .body))
                    // 15/21.
                    .lineSpacing(3)
                    .foregroundStyle(Color.ink)
                    .frame(maxWidth: 560, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }

            // The facts in one card, each a row: the web glyph in a tinted chip, the fact, its line.
            VStack(spacing: 0) {
                ForEach(Array(facts.enumerated()), id: \.element.title) { i, fact in
                    if i > 0 { Divider().overlay(Color.cardBorder) }
                    factRow(fact)
                }
            }
            .padding(.horizontal, 16)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.cardBorder))
            .frame(maxWidth: 560)
            // iPhone: inset 16, its edges on the pinned Start's.
            .padding(.horizontal, regular ? 0 : 4)
            .padding(.top, regular ? 20 : 0)

            // iPhone pins Start in the page's bottom bar (PlacementStartButton).
            if regular {
                PlacementStartButton(role: role, last: last, onStarted: onStarted)
                    .padding(.top, 32)
            }
        }
    }

    private func factRow(_ fact: PlacementCopy.Fact) -> some View {
        HStack(alignment: .center, spacing: 14) {
            // The web's glyph in Bankers' Green on a 42 pt Brand Soft chip.
            MetaSymbol(fact.icon, size: 22)
                .foregroundStyle(Color.brand)
                .frame(width: 42, height: 42)
                .background(Color.brandSoft, in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: fact.title)
                    .font(.inter(.semibold, size: 17, relativeTo: .headline))
                    .foregroundStyle(Color.inkStrong)
                Text(verbatim: fact.detail)
                    .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                    .foregroundStyle(Color.cardBody)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 14)
        // Five roomy rows fill the screen above Start; at large text each hugs its content and the
        // page scrolls.
        .frame(minHeight: typeSize.isAccessibilitySize ? nil : 100)
        .accessibilityElement(children: .combine)
    }
}

/// Start the test (or Start again, with the note on what starting again replaces): under the facts
/// on iPad and Mac, pinned in the bottom bar on iPhone so it stays in thumb reach.
private struct PlacementStartButton: View {
    let role: String
    let last: Progress.Placement?
    let onStarted: () -> Void

    @Environment(\.content) private var catalog
    @Environment(ProgressStore.self) private var progress
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        startRow(Placement.selectTest(role, progress.state.drills, in: catalog))
    }

    private var sideBySide: Bool { regular && !typeSize.isAccessibilitySize }

    @ViewBuilder private func startRow(_ items: [String]) -> some View {
        let button = Button {
            PlacementTestModel.start(role, items, progress: progress)
            onStarted()
        } label: {
            // The web's `text-[14px]` on this pill (PlacementTest.tsx:176), set on the label because
            // the pill sets its own size inside.
            ArrowLabel(title: last == nil ? "Start the test" : "Start again")
                .font(.inter(.medium, size: 14, relativeTo: .subheadline))
        }
        .pillButton(.primary)
        if let last {
            let note = Text(verbatim: PlacementCopy.replaceNote(last.startedAt))
                .font(.inter(.regular, size: 12.5, relativeTo: .footnote))
                .lineSpacing(4)
                .foregroundStyle(Color.cardBody)
                .fixedSize(horizontal: false, vertical: true)
            if sideBySide {
                HStack(spacing: 20) {
                    button
                    note.frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                // iPhone's pinned bar: the note between the facts and Start.
                VStack(alignment: .leading, spacing: 12) {
                    note
                    button
                }
            }
        } else {
            button
        }
    }
}

// MARK: - Runner

private struct PlacementRunner: View {
    let test: Progress.Placement
    let model: PlacementTestModel
    let draft: PlacementDraft
    let onStop: () -> Void

    @Environment(\.content) private var catalog
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goals
    /// RootView injects `Plan.Builder.shared` with the other stores; a preview without it falls
    /// back to the shared one (the same instance) rather than trapping.
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?

    var body: some View {
        let run = PlacementTestModel.run(Placement.testItems(test, progress.state.drills, in: catalog), pending: model.pending)
        VStack(alignment: .leading, spacing: 0) {
            PlacementTitle(text: "Placement test")
            HStack(alignment: .center, spacing: 12) {
                Text(verbatim: PlacementCopy.runLine(run))
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .monospacedDigit()
                    .foregroundStyle(Color.cardBody)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Stop for now", action: onStop)
                    .pillButton(.quiet)
                    .fixedSize()
            }
            .padding(.top, 16)
            // The web's `h-1` (PlacementTest.tsx:263).
            Bar(value: run.asked > 0 ? Double(run.answered) / Double(run.asked) : 0, height: 4)
                .padding(.top, 8)
            if let next = run.next {
                PlacementAsk(item: next, role: roles.role, draft: draft)
                    .id(next.question.id)
            } else {
                let line = PlacementCopy.scoringLine(pending: model.pending.count)
                Text(verbatim: line)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(Color.cardBody)
                    .padding(.top, 24)
                    // The web's role="status": read when it shows and when the count changes.
                    .onAppear { AccessibilityNotification.Announcement(line).post() }
                    .onChange(of: line) { _, now in AccessibilityNotification.Announcement(now).post() }
            }
            Text(verbatim: "Answers save as you go. Results and your plan come at the end.")
                .font(.inter(.regular, size: 12, relativeTo: .caption))
                .foregroundStyle(Color.cardBody)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: model.submitted)
        // Every question answered and scored: the test is done (the results replace this screen),
        // and the plan is built from it.
        .onChange(of: run.finished, initial: true) { _, finished in
            guard finished, (test.finishedAt ?? 0) == 0 else { return }
            PlacementTestModel.finish(
                test, role: roles.role, goals: goals.goals, progress: progress,
                planner: injectedPlanner ?? .shared, in: catalog
            )
        }
    }
}

private struct PlacementAsk: View {
    let item: Placement.TestItem
    let role: String
    let draft: PlacementDraft

    @Environment(\.content) private var catalog
    @Environment(\.isRegularWidth) private var regular

    @State private var left = Placement.SECONDS_PER_QUESTION
    @FocusState private var focused: Bool

    private var x: Question { item.question }
    private var speech: SpeechRecognizer { draft.speech }

    var body: some View {
        GroupBox {
            card
        }
        .backgroundStyle(.surface)
        .clipShape(.rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.cardBorder))
        .padding(.top, 24)
        // The countdown is a pace, never a cut-off: it stops at 0:00 and the question stays.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                left = max(0, left - 1)
            }
        }
        // Each question starts in the answer box.
        .onAppear {
            draft.show(x)
            focused = true
        }
        .onDisappear { draft.leave(x) }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(verbatim: PlacementCopy.askMeta(
                    item.topic, always: Relevance.tierOf(role, x, in: catalog) == .always, in: catalog))
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
                    .foregroundStyle(Color.cardBody)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: PlacementCopy.timer(left))
                    .font(.inter(left > 0 ? .regular : .medium, size: 13, relativeTo: .footnote))
                    .monospacedDigit()
                    .foregroundStyle(left > 0 ? Color.cardBody : Color.inkStrong)
                    .accessibilityLabel(Text(verbatim: PlacementCopy.timerLabel(left)))
            }
            Text(verbatim: x.q)
                .font(.inter(.semibold, size: regular ? 20 : 18, relativeTo: .title3))
                .tracking((regular ? 20 : 18) * -0.015)
                .lineSpacing(regular ? 4 : 3)
                .foregroundStyle(Color.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: "Your answer")
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
                    .foregroundStyle(Color.cardBody)
                    .accessibilityHidden(true)
                answerBox
            }
            .padding(.top, 20)

            if speech.transcribing {
                Text(verbatim: "Transcribing…")
                    .font(.inter(.regular, size: 12.5, relativeTo: .footnote))
                    .foregroundStyle(Color.cardBody)
                    .padding(.top, 8)
            }
            if let error = speech.error {
                Text(verbatim: error)
                    .font(.inter(.regular, size: 12.5, relativeTo: .footnote))
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                    .onAppear { AccessibilityNotification.Announcement(error).post() }
            }
        }
    }

    private var answerBox: some View {
        TextField(
            "",
            text: Binding(
                get: { speech.listening ? speech.transcript : draft.text },
                // Read-only while listening, as the web's textarea is.
                set: { if !speech.listening { draft.text = $0 } }
            ),
            prompt: Text(verbatim: "Say it the way you would in the interview.").foregroundStyle(Color.placeholder),
            axis: .vertical
        )
        .lineLimit(5...)
        .textFieldStyle(.plain)
        .font(.inter(.regular, size: regular ? 14 : 16, relativeTo: .body))
        .lineSpacing(4)
        .foregroundStyle(Color.ink)
        .focused($focused)
        .accessibilityLabel(Text(verbatim: "Your answer"))
        .accessibilityHint(Text(verbatim: x.q))
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, SpeechRecognizer.speechSupported ? 56 : 12)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.surface))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.fieldBorder, lineWidth: 1))
        .overlay(alignment: .bottomLeading) {
            if SpeechRecognizer.speechSupported { dictate.padding(10) }
        }
    }

    /// The Dictate pill inside the answer box ("Listening · Stop" while it listens), a system
    /// button-style toggle in the web's outline: Ink on Surface at rest, Brand on Brand Soft while
    /// it listens, inside the same Card Border Hover hairline (PlacementTest.tsx:363-370). Only the
    /// colours change, so the toggle keeps its focus.
    private var dictate: some View {
        Toggle(isOn: Binding(
            get: { speech.listening },
            set: { on in
                if on {
                    speech.start(from: draft.text)
                } else {
                    // The final words arrive after the server transcribes them.
                    Task { draft.text = await speech.finish() }
                }
            }
        )) {
            Group {
                if speech.listening {
                    Label {
                        Text(verbatim: "Listening · Stop")
                    } icon: {
                        // The web's 8 px Brand dot (PlacementTest.tsx:370), not a glyph.
                        Circle().fill(.brand).frame(width: 8, height: 8)
                    }
                } else {
                    Label { Text(verbatim: "Dictate") } icon: { Image(icon: "lucide.mic") }
                }
            }
            // On the label: the outline colours it Ink otherwise.
            .foregroundStyle(speech.listening ? Color.brand : Color.ink)
        }
        .toggleStyle(.button)
        .outlineButton(fill: speech.listening ? Color.brandSoft : nil)
        // The web's 12.5 px medium, in both states.
        .font(.inter(.medium, size: TextStyle.label.size, relativeTo: .footnote))
        .motion(Motion.control, value: speech.listening)
    }
}

/// The question on screen and its answer so far. The card's field and Dictate write it; the
/// bottom bar's buttons, outside the scroll view, read it.
@MainActor @Observable private final class PlacementDraft {
    private(set) var question: Question?
    /// The question's card is on screen (not answered, not scoring the last answers).
    private(set) var asking = false
    var text = ""
    let speech = SpeechRecognizer()

    var answer: String { Utils.trim(speech.listening ? speech.transcript : text) }

    /// A new question starts empty; coming back to the same one (another tab, and back) keeps it.
    func show(_ x: Question) {
        asking = true
        guard question?.id != x.id else { return }
        question = x
        text = ""
    }

    /// The card left the screen. The next question's card may already have appeared.
    func leave(_ x: Question) {
        speech.stop()
        if question?.id == x.id { asking = false }
    }
}

/// I don't know and Submit answer → in the runner's bottom bar: one row 1 : 1.4 on iPhone (the
/// web's phone grid), apart on iPad and Mac, stacked at accessibility sizes. ⌘Return submits.
private struct PlacementAnswerBar: View {
    let draft: PlacementDraft
    let onAnswer: (String?) -> Void

    @Environment(\.isRegularWidth) private var regular
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var rowWidth: CGFloat = 0

    var body: some View {
        let dontKnow = Button { done(nil) } label: {
            Text(verbatim: "I don’t know")
                .frame(maxWidth: regular ? nil : .infinity)
        }
        .pillButton(.secondary)
        let submit = Button {
            if draft.speech.listening {
                Task {
                    let answer = Utils.trim(await draft.speech.finish())
                    draft.text = answer
                    if !answer.isEmpty { done(answer) }
                }
                return
            }
            let answer = draft.answer
            if !answer.isEmpty { done(answer) }
        } label: {
            ArrowLabel(title: "Submit answer")
                .frame(maxWidth: regular ? nil : .infinity)
        }
        .pillButton(.primary)
        .disabled(draft.answer.isEmpty)
        .keyboardShortcut(.return, modifiers: .command)
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                dontKnow
                submit
            }
        } else if regular {
            HStack(spacing: 8) {
                dontKnow
                Spacer(minLength: 0)
                submit
            }
        } else {
            // The web's phone grid: minmax(0, 1fr) and minmax(0, 1.4fr).
            let room = max(0, rowWidth - 8)
            HStack(spacing: 8) {
                dontKnow.frame(width: room / 2.4)
                submit.frame(width: room * 1.4 / 2.4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
        }
    }

    private func done(_ value: String?) {
        draft.speech.abort()
        onAnswer(value)
    }
}

// MARK: - Results

private struct PlacementResults: View {
    let test: Progress.Placement
    let onRetake: () -> Void
    let onBack: () -> Void

    @Environment(\.content) private var catalog
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goals
    @Environment(Router.self) private var router
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?

    private var planner: Plan.Builder { injectedPlanner ?? .shared }
    private var sideBySide: Bool { regular && !typeSize.isAccessibilitySize }

    var body: some View {
        let role = roles.role
        let items = Placement.testItems(test, progress.state.drills, in: catalog)
        let topics = Placement.testTopics(items)
        let tally = PlacementCopy.Tally(topics)
        let building = planner.building
        let plan = Plan.planApplies(progress.state.plan, role, goals.goals.interviewDate) ? progress.state.plan : nil
        VStack(alignment: .leading, spacing: 0) {
            PlacementTitle(text: "Placement test results")
            Text(verbatim: PlacementCopy.resultsMeta(test, role: role, topics: topics, in: catalog))
                .font(.inter(.regular, size: 12.5, relativeTo: .footnote))
                .foregroundStyle(Color.cardBody)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)

            summaryCard(tally, building: building, plan: plan)
                .padding(.top, 24)

            Text(verbatim: "By topic")
                .font(.inter(.semibold, size: 15, relativeTo: .headline))
                .tracking(15 * -0.015)
                .foregroundStyle(Color.inkStrong)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 32)
            VStack(spacing: 0) {
                Divider().overlay(Color.cardBorder)
                ForEach(topics, id: \.topic) { t in
                    topicRow(t)
                    Divider().overlay(Color.cardBorder)
                }
            }
            .padding(.top, 12)

            everyAnswer(items)
                .padding(.top, 24)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { bottomButtons }
                VStack(alignment: .leading, spacing: 8) { bottomButtons }
            }
            .padding(.top, 32)
        }
    }

    private func summaryCard(_ tally: PlacementCopy.Tally, building: Bool, plan: Progress.StudyPlan?) -> some View {
        let date = goals.goals.interviewDate
        let statusLine = PlacementCopy.statusLine(building: building, plan: plan, interviewDate: date)
        let status = Text(verbatim: statusLine)
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
            .foregroundStyle(Color.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            // The web's role="status": "Building your plan…" then "Your plan … is ready" is read out.
            .onChange(of: statusLine) { _, now in AccessibilityNotification.Announcement(now).post() }
        let action = PlacementCopy.action(building: building, plan: plan, interviewDate: date)
        return GroupBox {
            VStack(alignment: .leading, spacing: 0) {
                summaryLine(tally)
                SplitBar(right: tally.right, partly: tally.partly, total: tally.answered)
                    .frame(height: 8)
                    .padding(.top, 8)
                SplitLegend(tally: tally)
                    .padding(.top, 8)
                Divider().overlay(Color.cardBorder).padding(.top, 16)
                Group {
                    if sideBySide {
                        HStack(spacing: 12) {
                            status
                            if let action { actionButton(action) }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            status
                            if let action { actionButton(action) }
                        }
                    }
                }
                .padding(.top, 12)
            }
        }
        .backgroundStyle(.surface)
        .clipShape(.rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.cardBorder))
        .motion(Motion.morph, value: building)
    }

    /// "7 right · 7 partly right · 10 wrong", the right count large.
    private func summaryLine(_ tally: PlacementCopy.Tally) -> some View {
        let strong = Text(verbatim: "\(tally.partly)").font(.inter(.semibold, size: 13, relativeTo: .footnote)).foregroundStyle(Color.inkStrong)
        let wrong = Text(verbatim: "\(tally.wrong)").font(.inter(.semibold, size: 13, relativeTo: .footnote)).foregroundStyle(Color.inkStrong)
        let right = Text(verbatim: "\(tally.right)").font(.inter(.semibold, size: 20, relativeTo: .title3)).foregroundStyle(Color.inkStrong)
        return Text("\(right) right · \(strong) partly right · \(wrong) wrong")
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
            .foregroundStyle(Color.cardBody)
            .monospacedDigit()
            .contentTransition(.numericText())
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(Text(verbatim: PlacementCopy.summary(tally)))
    }

    private func actionButton(_ action: PlacementCopy.Action) -> some View {
        Button {
            switch action {
            case .seePlan:
                // The web's link to /progress?plan: Progress, with its plan dialog open.
                // openLink sets `showsPlan` from the link's ?plan.
                router.openLink(DeepLinks.Location(Routes.PLAN_PATH), in: catalog)
            case .buildPlan:
                planner.replan(roles.role, goals.goals, in: catalog)
            }
        } label: {
            ArrowLabel(title: action.label, arrow: action == .seePlan)
        }
        .pillButton(.primary)
        .fixedSize()
    }

    private func topicRow(_ t: Placement.TestTopic) -> some View {
        let name = VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: t.topic)
                .font(.inter(.medium, size: 13.5, relativeTo: .footnote))
                .foregroundStyle(Color.inkStrong)
            if t.stopped {
                Text(verbatim: "Stopped early: study it before more questions")
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
                    .foregroundStyle(Color.cardBody)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        let counts = Text(verbatim: PlacementCopy.topicCounts(t))
            .font(.inter(.regular, size: 12.5, relativeTo: .footnote))
            .monospacedDigit()
            .foregroundStyle(Color.cardBody)
            .multilineTextAlignment(.trailing)
        let split = SplitBar(right: t.right, partly: t.partly, total: t.right + t.partly + t.wrong)
            .frame(height: 6)
        return Group {
            if sideBySide {
                HStack(spacing: 16) {
                    name.frame(maxWidth: .infinity, alignment: .leading)
                    split.frame(minWidth: 120, maxWidth: 200)
                    counts.frame(width: 170, alignment: .trailing)
                }
            } else if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    name
                    counts.multilineTextAlignment(.leading)
                    split
                }
            } else {
                VStack(spacing: 8) {
                    HStack(alignment: .center, spacing: 8) {
                        name.frame(maxWidth: .infinity, alignment: .leading)
                        counts.fixedSize()
                    }
                    split
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    /// The web's `<details>`: "Every answer", collapsed, rows that open the question.
    private func everyAnswer(_ items: [Placement.TestItem]) -> some View {
        DisclosureGroup {
            VStack(spacing: 0) {
                Divider().overlay(Color.cardBorder)
                ForEach(items.filter { $0.result != nil }, id: \.question.id) { item in
                    AnswerRow(item: item) {
                        router.openLink(
                            DeepLinks.Location("\(Routes.WebPage.questionBank.path)/\(item.question.number)"),
                            in: catalog)
                    }
                    Divider().overlay(Color.cardBorder)
                }
            }
            .padding(.top, 8)
        } label: {
            Text(verbatim: "Every answer")
                .font(.inter(.semibold, size: 15, relativeTo: .headline))
                .tracking(15 * -0.015)
                .foregroundStyle(Color.inkStrong)
                .frame(maxWidth: .infinity, minHeight: Self.summaryHeight, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
        }
        .tint(Color.inkStrong)
    }

    /// The summary's `min-h-9`; 44 on iPhone and iPad, where the web's 36 px is under a touch target.
    private static var summaryHeight: CGFloat {
        #if os(macOS)
        36
        #else
        44
        #endif
    }

    @ViewBuilder private var bottomButtons: some View {
        Button("Retake the test", action: onRetake).pillButton(.secondary)
        Button("Back to Progress", action: onBack).pillButton(.secondary)
    }
}

/// One row of Every answer: number, question, result. Opens the question.
private struct AnswerRow: View {
    let item: Placement.TestItem
    let open: () -> Void

    var body: some View {
        let result = item.result ?? .wrong
        Button(action: open) {
            HStack(spacing: 12) {
                Text(verbatim: item.question.number)
                    .font(.inter(.regular, size: 11.5, relativeTo: .caption))
                    .tracking(11.5 * 0.02)
                    .foregroundStyle(Color.muted)
                    .frame(width: 56, alignment: .leading)
                Text(verbatim: item.question.q)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(Color.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 4) {
                    Image(icon: PlacementCopy.resultIcon(result))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(result == .right ? Color.progress : Color.iconMuted)
                        .accessibilityHidden(true)
                    Text(verbatim: PlacementCopy.resultLabel(result))
                        .font(.inter(.regular, size: 12, relativeTo: .caption))
                        .foregroundStyle(Color.ink)
                }
                .fixedSize()
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityElement(children: .combine)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
    }
}

// MARK: - Logic

/// The runner's state and the test's writes (PlacementTest.tsx `Start`, `Runner`). Answers are
/// scored in the background, so the next question comes up at once; a scoring that finishes after
/// a reset (or after its question was deleted) is dropped (P-78). Scoring is not cancelled when the
/// screen goes away: "Stop for now" keeps answers already given, as on the web.
@MainActor @Observable final class PlacementTestModel {
    /// The drill's AI call; replaceable in tests. nil when AI isn't available.
    typealias Scorer = @MainActor (Question, String) async -> DrillAI.AIAttempt?

    /// Questions answered whose score isn't saved yet.
    private(set) var pending: [String] = []
    /// Answers given on this screen, for the submit haptic.
    private(set) var submitted = 0
    private let scorer: Scorer?

    nonisolated init(scorer: Scorer? = nil) {
        self.scorer = scorer
    }

    /// The role's test, if it has one (P-84).
    nonisolated static func test(_ placement: Progress.Placement?, role: String) -> Progress.Placement? {
        placement?.role == role ? placement : nil
    }

    /// Where the runner is: the next question to ask, how many are asked (dropped ones aren't) and
    /// answered (scored or scoring), and whether everything answered is scored.
    struct Run: Equatable {
        var next: Placement.TestItem?
        var asked: Int
        var answered: Int
        var finished: Bool
    }

    nonisolated static func run(_ items: [Placement.TestItem], pending: [String]) -> Run {
        let next = items.first { $0.result == nil && !$0.dropped && !pending.contains($0.question.id) }
        return Run(
            next: next,
            asked: items.filter { !$0.dropped }.count,
            answered: items.filter { $0.result != nil || pending.contains($0.question.id) }.count,
            finished: next == nil && pending.isEmpty
        )
    }

    /// Starts the role's test; starting again replaces its last test, whose answers stay as practice.
    /// A restart within the same millisecond still gets a later `startedAt`, so a late answer from
    /// the old test never passes `submit`'s guard (P-73).
    static func start(_ role: String, _ items: [String], progress: ProgressStore) {
        progress.savePlacement { last in
            let startedAt = max(Progress.now(), (last?.startedAt ?? 0) + 1)
            return Progress.Placement(role: role, items: items, startedAt: startedAt, finishedAt: nil, byRules: 0)
        }
    }

    /// Marks the test done and rebuilds the plan from it when the interview date is ahead (P-77).
    static func finish(
        _ test: Progress.Placement, role: String, goals: GoalsStore.Goals, progress: ProgressStore,
        planner: Plan.Builder, in catalog: Catalog
    ) {
        var done = test
        done.finishedAt = Progress.now()
        let saved = done
        progress.savePlacement { _ in saved }
        planner.replan(role, goals, in: catalog)
    }

    /// A drill score for "I don't know": every key point missed (P-72).
    nonisolated static func blank(_ x: Question) -> Drill.DrillScore {
        Drill.DrillScore(
            points: (x.keyPoints ?? []).filter { !Drill.isWatchOut($0) }.map { Drill.DrillScore.Point(point: $0, result: .missed) },
            verdict: .needsWork,
            by: .rules
        )
    }

    /// Saves an answer as an ordinary drill. `answer` nil is "I don't know". Returns the scoring
    /// task for a typed answer (tests wait on it).
    @discardableResult
    func submit(_ x: Question, _ answer: String?, progress: ProgressStore) -> Task<Void, Never>? {
        let guarded = progress.progressWriteGuard(x.id)
        // A reply that lands after the test restarted belongs to the old test: it is dropped, not
        // counted in the new one (the web has the same race; web-fixes.md).
        let test = progress.state.placement?.startedAt
        let valid: @MainActor () -> Bool = { guarded() && progress.state.placement?.startedAt == test }
        pending.append(x.id)
        submitted += 1
        guard let answer else {
            save(x, Self.blank(x), byRules: false, valid: valid, progress: progress)
            return nil
        }
        let scorer = self.scorer
        return Task { @MainActor in
            let ai: DrillAI.AIAttempt?
            if let scorer {
                ai = await scorer(x, answer)
            } else {
                ai = await DrillAI.aiAttempt(
                    x, DrillAI.AttemptTurn(attempt: .first, final: false, helped: false, history: [], answer: answer),
                    progress: progress, learner: await Learner.current(progress: progress))
            }
            if let ai, ai.quality == .nonAnswer {
                self.save(x, Self.blank(x), byRules: false, valid: valid, progress: progress)
                return
            }
            let fromAI = ai.flatMap {
                Drill.scoreFromAI(
                    x, results: $0.results, notes: $0.notes, fellIntoTrap: $0.fell_into_trap,
                    takeaway: $0.takeaway, missed: $0.missed, delivery: $0.delivery, deliveryNote: $0.delivery_note)
            }
            self.save(x, fromAI ?? Drill.scoreAnswer(x, answer), byRules: fromAI == nil, valid: valid, progress: progress)
        }
    }

    private func save(
        _ x: Question, _ score: Drill.DrillScore, byRules: Bool, valid: @MainActor () -> Bool, progress: ProgressStore
    ) {
        defer { pending.removeAll { $0 == x.id } }
        guard valid() else { return }
        progress.recordDrill(
            x.id,
            Progress.DrillResult(verdict: score.verdict, points: score.points.map(\.result), takeaway: score.takeaway, delivery: score.delivery?.result),
            wording: x.q
        )
        if byRules, progress.state.placement != nil {
            progress.savePlacement { current in
                var t = current!
                t.byRules += 1
                return t
            }
        }
    }
}

/// The test's visible copy, the web's exact strings, as plain values the parity test reads.
enum PlacementCopy {
    struct Fact: Hashable, Sendable {
        let icon: String
        let title: String
        let detail: String
    }

    /// The topics a test covers, in the order first asked, with how many questions each.
    struct TopicCount: Hashable, Sendable {
        let label: String
        let count: Int
    }

    static func topicCounts(_ ids: [String], in catalog: Catalog) -> [TopicCount] {
        var order: [String] = []
        var counts: [String: Int] = [:]
        for id in ids {
            guard let x = catalog.question(id: id), let topic = catalog.topic(of: x) else { continue }
            if counts[topic] == nil { order.append(topic) }
            counts[topic, default: 0] += 1
        }
        return order.map { TopicCount(label: Curriculum.short($0, in: catalog), count: counts[$0]!) }
    }

    /// "Accounting 12 · EV & Cap Structure 7 · …"; a topic and its count never split across lines.
    static func topicsLine(_ counts: [TopicCount], keepTogether: Bool = true) -> String {
        counts.map { c in
            let chunk = "\(c.label) \(c.count)"
            return keepTogether ? chunk.replacingOccurrences(of: " ", with: "\u{00A0}") : chunk
        }
        .joined(separator: " · ")
    }

    static func facts(_ items: [String], interviewDate: String?, now: Double = Progress.now(), in catalog: Catalog) -> [Fact] {
        // The plan the test builds, to the interview when there is a date to come (the intro's rule).
        let days = interviewDate.map { GoalsStore.daysUntil($0, now) } ?? -1
        let plan = if let interviewDate, days >= 0 { " It builds your plan to \(Plan.formatDay(interviewDate))." } else { "" }
        return [
            // clemente (2026-10-16, his own canvas edit): one short line each, the time plainly
            // ("N min" with the clock, from the test's own length), so the start fits one screen
            // (web-fixes "Placement test, start").
            Fact(icon: "lucide.library-big", title: "\(items.count) \(items.count == 1 ? "question" : "questions") from your list",
                 detail: topicsLine(topicCounts(items, in: catalog))),
            Fact(icon: "lucide.clock", title: "\(items.count * Placement.SECONDS_PER_QUESTION / 60) min",
                 detail: "\(Placement.SECONDS_PER_QUESTION) seconds a question, never cut off."),
            Fact(icon: "lucide.mic", title: "Out loud or typed",
                 detail: "Dictate or type two to four sentences."),
            Fact(icon: "lucide.list-checks", title: "Scored at the end",
                 detail: "Right, partly right or wrong.\(plan)"),
            Fact(icon: "lucide.save", title: "Stop whenever you like",
                 detail: "Saved as you go, and counts as practice."),
        ]
    }

    static func intro(count: Int, role: String, interviewDate: String?, now: Double = Progress.now()) -> String {
        let days = interviewDate.map { GoalsStore.daysUntil($0, now) } ?? -1
        let then = if let interviewDate, days >= 0 {
            "Then your plan for the \(days == 1 ? "day" : "\(days) days") to \(Plan.formatDay(interviewDate)) is built from what you got right."
        } else {
            "Then, with your interview date set on Home, your plan is built from what you got right."
        }
        return "\(count) questions from your \(role) list, each answered once, the way you would in the interview. \(then)"
    }

    static func replaceNote(_ startedAt: Double) -> String {
        "This replaces your test from \(Plan.formatDay(startedAt)). Its answers stay in your practice."
    }

    static func runLine(_ run: PlacementTestModel.Run) -> String {
        run.next != nil ? "Question \(run.answered + 1) of \(run.asked)" : "Scoring your last answers"
    }

    static func scoringLine(pending: Int) -> String {
        "Scoring your last \(pending == 1 ? "answer" : "\(pending) answers")…"
    }

    /// "Accounting · Always asked": the topic's short label and whether the role always asks it.
    static func askMeta(_ topic: String, always: Bool, in catalog: Catalog) -> String {
        let tier = QuestionMeta.TIER_LABEL[always ? .always : .usually]?.label ?? ""
        return "\(Curriculum.short(topic, in: catalog)) · \(tier)"
    }

    static func timer(_ left: Int) -> String {
        let seconds = left % 60
        return "\(left / 60):\(seconds < 10 ? "0" : "")\(seconds)"
    }

    static func timerLabel(_ left: Int) -> String {
        "Time left on this question: \(timer(left))"
    }

    /// Right, partly right and wrong across the test.
    struct Tally: Hashable, Sendable {
        var right = 0
        var partly = 0
        var wrong = 0
        var answered: Int { right + partly + wrong }

        init(_ topics: [Placement.TestTopic]) {
            for t in topics {
                right += t.right
                partly += t.partly
                wrong += t.wrong
            }
        }
    }

    static func summary(_ tally: Tally) -> String {
        "\(tally.right) right · \(tally.partly) partly right · \(tally.wrong) wrong"
    }

    /// "Thu, Oct 15 · Investment Banking · 24 answered (Accounting stopped early) · scored by AI".
    static func resultsMeta(
        _ test: Progress.Placement, role: String, topics: [Placement.TestTopic], in catalog: Catalog
    ) -> String {
        let stopped = topics.filter(\.stopped).map { Curriculum.short($0.topic, in: catalog) }
        let scored = test.byRules > 0 ? "\(test.byRules) scored by key terms, AI wasn’t available" : "scored by AI"
        return "\(Plan.formatDay(test.startedAt)) · \(role) · \(Tally(topics).answered) answered"
            + (stopped.isEmpty ? "" : " (\(stopped.joined(separator: ", ")) stopped early)")
            + " · \(scored)"
    }

    static func statusLine(
        building: Bool, plan: Progress.StudyPlan?, interviewDate: String?, now: Double = Progress.now()
    ) -> String {
        // The web formats the date even when there is none ("Invalid Date"), as formatDay("") does.
        if building { return "Building your plan to \(Plan.formatDay(interviewDate ?? ""))…" }
        if let plan {
            let weeks = plan.weeks.count
            return "Your plan to \(Plan.formatDay(plan.interviewDate)) is ready: \(weeks) \(weeks == 1 ? "week" : "weeks") at \(number(plan.weeklyGoal)) a week."
        }
        if let interviewDate, GoalsStore.daysUntil(interviewDate, now) >= 0 { return "Your plan isn’t built yet." }
        return "Add your interview date on Home to get a plan from these results."
    }

    enum Action: Hashable, Sendable {
        case seePlan, buildPlan

        var label: String {
            switch self {
            case .seePlan: "See your plan"
            case .buildPlan: "Build my plan"
            }
        }
    }

    static func action(
        building: Bool, plan: Progress.StudyPlan?, interviewDate: String?, now: Double = Progress.now()
    ) -> Action? {
        if building { return nil }
        if plan != nil { return .seePlan }
        if let interviewDate, GoalsStore.daysUntil(interviewDate, now) >= 0 { return .buildPlan }
        return nil
    }

    static func topicCounts(_ t: Placement.TestTopic) -> String {
        "\(t.right) right · \(t.partly) partly · \(t.wrong) wrong"
    }

    static func resultLabel(_ r: PlanSchema.TestResult) -> String {
        switch r {
        case .right: "Right"
        case .partly: "Partly right"
        case .wrong: "Wrong"
        }
    }

    static func resultIcon(_ r: PlanSchema.TestResult) -> String {
        switch r {
        case .right: "lucide.check"
        case .partly: "lucide.minus"
        case .wrong: "lucide.x"
        }
    }

    /// A number as JavaScript writes it in a template ("20", "2.5").
    static func number(_ x: Double) -> String {
        x.isFinite && x == x.rounded() && abs(x) < 1e15 ? String(Int(x)) : "\(x)"
    }
}

#Preview {
    let progress = ProgressStore(fileURL: nil)
    let goals = GoalsStore(defaults: nil)
    NavigationStack {
        PlacementTestView()
    }
    .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
    .environment(progress)
    .environment(RoleStore(defaults: nil))
    .environment(goals)
    .environment(Router())
    .environment(Plan.Builder(progress: progress, goals: goals, client: .shared))
}
