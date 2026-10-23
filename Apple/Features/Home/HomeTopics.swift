import SwiftUI

// By topic (src/components/report/ReportCard.tsx `ByTopic`), the last card on Home: each technical
// topic on the role's list, its level, how many of its questions are practiced and how many of its
// concepts are understood, and its one next step. The web's table and its Avg and To goal columns
// give way to two lines a topic, the same on every screen: the name over one meta line, the next
// step at the end. The whole row opens the topic on Your list, as the web's stretched link does.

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

/// A topic on the list, opening it on Your list. The level, with how many of its always- and
/// often-asked questions are practiced and how many of its concepts are understood, then one thing
/// to do: whichever of practicing more or scoring higher holds the topic back, opening Your list
/// on just those questions.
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
            VStack(alignment: .leading, spacing: 2) {
                name
                meta(concepts)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // The level at a glance over the one next step, so the name keeps the width.
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                LevelMeter(index: t.practiced > 0 ? Readiness.LEVELS.firstIndex(of: t.level) : nil)
                    .padding(.top, 4)
                next(NextStep.topicAction(t))
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 52)
        // The name is the row's link, stretched over it; the next step sits above it.
        .contentShape(.rect)
        .onTapGesture(perform: openTopic)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .contain)
    }

    private func openTopic() {
        var view = QuestionView()
        view.yours = true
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
    }

    /// "Almost There · 21 of 38 practiced · 54 of 90 concepts understood", the last part a dotted
    /// link that says what "understood" means (P-60): a popover on a tap or a keyboard press, a
    /// tooltip under a pointer.
    private func meta(_ concepts: String?) -> some View {
        var line = AttributedString("\(HomeRules.levelText(t).text) · \(HomeRules.countText(t))")
        if let concepts {
            var link = AttributedString(concepts)
            link.link = URL(string: "wsp-concepts:note")
            link.underlineStyle = .init(pattern: .dot)
            line += AttributedString(" · ") + link
        }
        return Text(line)
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
            .monospacedDigit()
            .foregroundStyle(.muted)
            .tint(.muted)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.openURL, OpenURLAction { _ in
                explaining = true
                return .handled
            })
            .help(HomeRules.CONCEPTS_NOTE)
            .accessibilityHint(concepts == nil ? "" : HomeRules.CONCEPTS_NOTE)
            .popover(isPresented: $explaining, arrowEdge: .bottom) {
                // The web's Tooltip text, at most 240 wide, in the system's popover.
                Text(HomeRules.CONCEPTS_NOTE)
                    .textStyle(.caption)
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 240, alignment: .leading)
                    .padding(12)
                    .presentationCompactAdaptation(.popover)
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
                .font(.inter(.medium, size: 15, relativeTo: .subheadline))
                .foregroundStyle(.brand)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(action.label): \(t.topic)")
        } else {
            HStack(spacing: 4) {
                Image(icon: "lucide.check")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.levelEasy)
                    .accessibilityHidden(true)
                Text("Done")
                    .font(.inter(.medium, size: 12, relativeTo: .caption))
                    .foregroundStyle(.inkStrong)
            }
            .frame(minHeight: 44)
        }
    }
}

/// A topic's level at a glance: the four levels as short rungs, Progress Green up to the one it has
/// reached, all grey when it isn't tested. Decorative; the meta line says the level in words.
struct LevelMeter: View {
    /// The level's place in `Readiness.LEVELS`, nil when not tested.
    let index: Int?

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Readiness.LEVELS.indices, id: \.self) { i in
                Capsule()
                    .fill(index.map { i <= $0 } == true ? Color.progress : Color.tab)
                    .frame(width: 14, height: 6)
            }
        }
        .accessibilityHidden(true)
    }
}
