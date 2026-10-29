import SwiftUI

// By topic (src/components/report/ReportCard.tsx `ByTopic`), the last card on Home: each technical
// topic on the role's list, its level (with how many of its concepts are understood under it), the
// average on its questions as a band, how far it is to the goal, and its one next step. The web's
// table becomes two lines a topic, the same on every screen: the name, level and concepts over the
// band and the to-goal meter, the next step at the end. A topic not practiced yet is just its name
// and that step. The whole row opens the topic's always- and often-asked questions, as the web's
// stretched link does.

/// The card: a heading over the topics' rows.
struct ByTopic: View {
    let topics: [Readiness.TopicGrade]
    let progress: Progress.State

    var body: some View {
        Panel(title: "By topic", rows: true) {
            PanelRows(topics, id: \.topic) { grade in
                TopicRow(grade: grade, progress: progress)
            }
        }
    }
}

/// A topic on the list. Practiced: its level and concepts understood, the band of its average and
/// a meter to the goal; then one thing to do: whichever of practicing more or scoring higher holds
/// the topic back, opening just those questions. What the meter and counts stand for ("2 of 38
/// practiced", "84% to goal") is for VoiceOver.
private struct TopicRow: View {
    let grade: Readiness.TopicGrade
    let progress: Progress.State

    @Environment(Router.self) private var router
    @Environment(\.content) private var content
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var explaining = false

    private var t: Readiness.TopicGrade { grade }

    var body: some View {
        // At accessibility sizes the next step goes under the text, not beside it.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
        let concepts = HomeRules.conceptsText(HomeRules.concepts(t.topic, progress, in: content))
        layout {
            VStack(alignment: .leading, spacing: 4) {
                name
                if HomeRules.started(t) {
                    meta(concepts)
                    standing
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            next(NextStep.topicAction(t))
        }
        .padding(.vertical, 10)
        .frame(minHeight: 52)
        // The name is the row's link, stretched over it; the next step sits above it.
        .contentShape(.rect)
        .onTapGesture(perform: openTopic)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .contain)
    }

    /// The topic's always- and often-asked questions in All questions.
    private func openTopic() {
        var view = NextStep.ALL
        view.tiers = [.always, .usually]
        view.topic = t.topic
        router.openAddress(Routes.questionsUrl(view), in: content)
    }

    private var name: some View {
        Button(action: openTopic) {
            Text(verbatim: t.topic)
                .font(.inter(.semibold, size: 15, relativeTo: .subheadline))
                .foregroundStyle(.inkStrong)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(HomeRules.started(t) ? t.topic : "\(t.topic), not tested, \(HomeRules.countText(t))")
    }

    /// "Almost There · 54 of 90 concepts", the last part a dotted link that says what
    /// "understood" means: a popover on a tap or a keyboard press, a tooltip under a pointer.
    private func meta(_ concepts: String?) -> some View {
        var line = AttributedString(HomeRules.levelText(t).text)
        if let concepts {
            var link = AttributedString(concepts)
            link.link = URL(string: "wsp-concepts:note")
            link.underlineStyle = .init(pattern: .dot)
            line += AttributedString(" · ") + link
        }
        return Text(line)
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
            .monospacedDigit()
            .foregroundStyle(.cardBody)
            .tint(.cardBody)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.openURL, OpenURLAction { _ in
                explaining = true
                return .handled
            })
            .help(HomeRules.CONCEPTS_NOTE)
            .accessibilityLabel("\(HomeRules.levelText(t).text), \(HomeRules.countText(t))\(concepts.map { ", \($0)" } ?? "")")
            .accessibilityHint(concepts == nil ? "" : HomeRules.CONCEPTS_NOTE)
            .popover(isPresented: $explaining, arrowEdge: .bottom) {
                // The web's Tooltip text, at most 240 wide, in the system's popover.
                Text(HomeRules.CONCEPTS_NOTE)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 240, alignment: .leading)
                    .padding(12)
                    .presentationCompactAdaptation(.popover)
            }
    }

    /// The average as its band, and the meter to the goal.
    private var standing: some View {
        HStack(spacing: 12) {
            if let avg = t.strength {
                HStack(spacing: 6) {
                    ScoreDot(band: QuestionMeta.bandOf(avg))
                    Text(verbatim: QuestionMeta.bandLabel(avg))
                        .font(.inter(.regular, size: 13, relativeTo: .footnote))
                        .foregroundStyle(.ink)
                }
                .fixedSize()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Average score \(QuestionMeta.bandLabel(avg))")
            }
            Bar(value: t.goalProgress, height: 6)
                .frame(maxWidth: 120)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(HomeRules.toGoal(t))
        }
    }

    @ViewBuilder
    private func next(_ action: NextStep.Action?) -> some View {
        if let action {
            Button {
                router.openAddress(action.to, in: content)
            } label: {
                HStack(spacing: 2) {
                    Text(verbatim: action.label)
                    Image(icon: "lucide.chevron-right")
                        .font(.system(size: 14, weight: .semibold))
                        .accessibilityHidden(true)
                }
                .font(.inter(.medium, size: 14, relativeTo: .subheadline))
                .foregroundStyle(.brand)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(action.label): \(t.topic)")
        } else {
            HStack(spacing: 4) {
                Image(icon: "lucide.check")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.progress)
                    .accessibilityHidden(true)
                Text("Done")
                    .font(.inter(.medium, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.inkStrong)
            }
            .frame(minHeight: 44)
        }
    }
}
