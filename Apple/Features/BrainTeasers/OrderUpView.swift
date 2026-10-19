import SwiftUI

/// Order Up (src/components/games/OrderUp.tsx): three interview questions a day. Tap each answer
/// framework's steps, shown without the words that give the order away, into the order you'd say
/// them, then Check. A step goes to the next empty place; Undo takes the last one back. A wrong
/// place says what belonged there. At the end every answer shows in order, each with a link to
/// drill that question (`onDrill`, by its number).
///
/// Native: the steps are real buttons of 44 pt or more that grow with the text; the result of a
/// check is a haptic and is announced; Reduce Motion turns the movement into a crossfade. `result`
/// is how an earlier play ended, if it did: the view then opens on the answers. A finished play is
/// reported once through `onResult`.
struct OrderUpView: View {
    let games: Games
    let day: String
    let result: GameResult?
    let onResult: GameResultHandler
    let onDrill: (String) -> Void
    let onBack: () -> Void
    let onDrillQuestions: () -> Void

    @State private var run: OrderUpRun
    /// Counts checks, for their haptic.
    @State private var checks = 0

    init(
        games: Games, catalog: Catalog, role: String, day: String, result: GameResult?,
        onResult: @escaping GameResultHandler, onDrill: @escaping (String) -> Void,
        onBack: @escaping () -> Void, onDrillQuestions: @escaping () -> Void
    ) {
        self.games = games
        self.day = day
        self.result = result
        self.onResult = onResult
        self.onDrill = onDrill
        self.onBack = onBack
        self.onDrillQuestions = onDrillQuestions
        _run = State(initialValue: OrderUpRun(rounds: games.orderUp(role: role, day: games.dayNumber(day), in: catalog)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BackToWeek(onBack: onBack)
            GameHeading(title: "Order Up", date: games.longDate(day)).padding(.top, 8)
            if run.rounds.isEmpty {
                Text("There are no questions to order yet.").textStyle(.label).foregroundStyle(.ink).padding(.top, 16)
            } else if result != nil || run.isDone {
                answers
            } else {
                question
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sensoryFeedback(trigger: checks) { _, _ in run.misplaced == 0 ? SensoryFeedback.success : .warning }
    }

    // MARK: A question

    private var question: some View {
        let r = run.current
        let off = run.misplaced
        return VStack(alignment: .leading, spacing: 0) {
            Text("Question \(run.round + 1) of \(run.rounds.count). Tap the steps in the order you’d say them.")
                .textStyle(.label).foregroundStyle(.cardBody).padding(.top, 16)
            Text("“\(r.question.q)”").textStyle(.title).foregroundStyle(.inkStrong).padding(.top, 12)

            VStack(spacing: 8) {
                ForEach(r.steps.indices, id: \.self) { slot($0) }
            }
            .padding(.top, 16)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Your order")

            if run.isChecked {
                let line = off > 0 ? "\(off) of \(r.steps.count) steps out of place." : "All in order."
                Text(line).textStyle(.label).foregroundStyle(.inkStrong).padding(.top, 16)
                Button(run.isLast ? "See Results" : "Next Question", action: next).pillButton(.primary).padding(.top, 12)
            } else {
                if !run.left.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(run.left, id: \.self) { stepButton($0) }
                    }
                    .padding(.top, 16)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Steps to place")
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { buttons }
                    VStack(alignment: .leading, spacing: 8) { buttons }
                }
                .padding(.top, 16)
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        Button("Undo") { run.undo() }.pillButton(.secondary).disabled(run.placed.isEmpty)
        Button("Check") {
            run.check()
            checks += 1
            AccessibilityNotification.Announcement(run.misplaced > 0 ? "\(run.misplaced) steps out of place." : "All in order.").post()
        }
        .pillButton(.primary).disabled(!run.left.isEmpty)
    }

    private func next() {
        if run.next() { onResult(GameID.orderUp.rawValue, day, run.result.solved, run.result.mistakes) }
    }

    private func stepButton(_ index: Int) -> some View {
        Button {
            run.place(index)
        } label: {
            Text(run.current.shuffled[index])
                .textStyle(.label)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
        }
        .outlineButton(.box, border: .cardBorderHover, foreground: .inkStrong)
    }

    /// A place in the order: empty and dashed, a step placed, and once checked right or wrong.
    private func slot(_ slot: Int) -> some View {
        let step = run.step(at: slot)
        let bad = run.isChecked && run.isWrong(slot)
        let correct = run.current.steps[slot]
        return HStack(alignment: .top, spacing: 12) {
            Text("\(slot + 1)").textStyle(.caption).monospacedDigit().foregroundStyle(.muted)
                .frame(width: 16, height: 44)
            HStack(alignment: .top, spacing: 8) {
                if let step {
                    if run.isChecked {
                        Image(icon: bad ? "lucide.x" : "lucide.check")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(bad ? Color.levelHard : .levelEasy)
                            .frame(height: 20)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(step).textStyle(.label).foregroundStyle(.inkStrong)
                        if bad {
                            Text("Should be: \(correct)").textStyle(.label).foregroundStyle(.cardBody)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(slotFill(step: step, bad: bad), in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(slotBorder(step: step, bad: bad), style: StrokeStyle(lineWidth: 1, dash: step == nil ? [4, 3] : []))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(slotLabel(slot, step: step, bad: bad, correct: correct))
        }
    }

    private func slotBorder(step: String?, bad: Bool) -> Color {
        guard step != nil else { return .cardBorderHover }
        return run.isChecked ? (bad ? .levelHard : .levelEasy) : .inkStrong
    }

    private func slotFill(step: String?, bad: Bool) -> Color {
        guard step != nil, run.isChecked else { return step == nil ? .clear : .surface }
        return (bad ? Color.levelHard : .levelEasy).opacity(0.1)
    }

    private func slotLabel(_ slot: Int, step: String?, bad: Bool, correct: String) -> String {
        guard let step else { return "Place \(slot + 1), empty" }
        guard run.isChecked else { return "Place \(slot + 1): \(step)" }
        return bad
            ? "Place \(slot + 1), wrong place: \(step). Should be: \(correct)"
            : "Place \(slot + 1), right place: \(step)"
    }

    // MARK: The answers

    private var answers: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Today’s answers, in the right order.").textStyle(.label).foregroundStyle(.cardBody).padding(.top, 16)
            VStack(alignment: .leading, spacing: 24) {
                ForEach(run.rounds, id: \.question.id) { r in
                    VStack(alignment: .leading, spacing: 8) {
                        Text("“\(r.question.q)”").textStyle(.title).foregroundStyle(.inkStrong)
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(Array(r.steps.enumerated()), id: \.offset) { i, s in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text("\(i + 1).").textStyle(.label).monospacedDigit().foregroundStyle(.muted)
                                        .frame(width: 20, alignment: .leading)
                                    Text(s).textStyle(.label).foregroundStyle(.ink)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                        Button {
                            onDrill(r.question.number)
                        } label: {
                            Label {
                                Text("Drill this question")
                            } icon: {
                                Image(icon: "lucide.arrow-right").imageScale(.small)
                            }
                        }
                        .pillButton(.quiet)
                        .padding(.leading, -10)
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(r.question.number)
                }
            }
            .padding(.top, 16)
            GameFinished(
                line: result.map { Games.resultLine(.orderUp, $0) } ?? "\(run.perfect) of \(run.rounds.count) in order on the first try",
                onBack: onBack, onDrillQuestions: onDrillQuestions
            )
            .padding(.top, 8)
        }
    }
}
