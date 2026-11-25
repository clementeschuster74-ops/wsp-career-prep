import SwiftUI

// By topic (src/components/report/ReportCard.tsx `ByTopic`), the tile before Achievements: each
// technical topic on the role's list, its level (with how many of its concepts are understood), the
// average on its questions as a band in the band's color with how far it is to the goal, and its one
// next step. The web's table becomes one tile of rows, the same on every screen: the name (Title 2),
// the level line (Callout), the band over its meter, and the next step at the end as Practice in
// Prep Cyan. A topic not practiced yet is just its name and that step. The whole row opens the
// topic's always- and often-asked questions, as the web's stretched link does.

/// The tile of the topics' rows.
struct ByTopic: View {
    let topics: [Readiness.TopicGrade]
    let progress: Progress.State

    var body: some View {
        HomeTile("By topic", rows: true) {
            HomeRowGroup(trailing: Space.base) {
                ForEach(topics, id: \.topic) { grade in
                    TopicRow(grade: grade, progress: progress)
                }
            }
        }
    }
}

/// A topic on the list. Practiced: its level and concepts understood, the band of its average and
/// a meter to the goal; then one thing to do: whichever of practicing more or scoring higher holds
/// the topic back, opening just those questions. What the meter and counts stand for ("2 of 38
/// practiced", "84% to goal", and what "understood" means) is for VoiceOver.
private struct TopicRow: View {
    let grade: Readiness.TopicGrade
    let progress: Progress.State

    @Environment(Router.self) private var router
    @Environment(\.content) private var content
    @Environment(\.dynamicTypeSize) private var typeSize

    private var t: Readiness.TopicGrade { grade }

    var body: some View {
        // At accessibility sizes the next step goes under the text, not beside it.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.hair))
            : AnyLayout(HStackLayout(spacing: Space.snug))
        let concepts = HomeRules.conceptsText(HomeRules.concepts(t.topic, progress, in: content))
        layout {
            VStack(alignment: .leading, spacing: Space.hair) {
                name
                if HomeRules.started(t) {
                    meta(concepts)
                    standing
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Not started: the row opens the topic, said as the web's "Practice →".
            if HomeRules.started(t) {
                next(NextStep.topicAction(t))
            } else {
                HStack(spacing: Space.hair) {
                    Text("Practice").textStyle(.calloutMedium)
                    Image(icon: "lucide.arrow-right").font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(.brand)
                .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Space.base)
        // The web's rows: 73 px tall for a one-line name.
        .padding(.vertical, 20)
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
            // The web's 15 px medium name (ReportCard.tsx `report-topic`).
            Text(verbatim: t.topic)
                .font(.inter(.medium, size: 15, relativeTo: .subheadline))
                .foregroundStyle(.inkStrong)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(HomeRules.started(t) ? t.topic : "\(t.topic), not tested, \(HomeRules.countText(t))")
    }

    /// "Analyst · 54 of 90 concepts understood", in the muted Callout.
    private func meta(_ concepts: String?) -> some View {
        Text(verbatim: [HomeRules.levelText(t).text, concepts].compactMap { $0 }.joined(separator: " · "))
            .textStyle(.callout)
            .monospacedDigit()
            .foregroundStyle(.muted)
            .fixedSize(horizontal: false, vertical: true)
            .help(HomeRules.CONCEPTS_NOTE)
            .accessibilityLabel("\(HomeRules.levelText(t).text), \(HomeRules.countText(t))\(concepts.map { ", \($0)" } ?? "")")
            .accessibilityHint(concepts == nil ? "" : HomeRules.CONCEPTS_NOTE)
    }

    /// The average as its band, in the band's color, and the meter to the goal.
    private var standing: some View {
        HStack(spacing: 10) {
            if let avg = t.strength {
                Text(verbatim: QuestionMeta.bandLabel(avg))
                    .textStyle(.calloutMedium)
                    .foregroundStyle(Self.tone(QuestionMeta.bandOf(avg)))
                    .fixedSize()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Average score \(QuestionMeta.bandLabel(avg))")
            }
            Bar(value: t.goalProgress, height: 6)
                .frame(maxWidth: 110)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(HomeRules.toGoal(t))
        }
        .padding(.top, 2)
    }

    /// A band's color as words: red Shaky, amber Almost There, green Nailed It.
    private static func tone(_ band: QuestionMeta.ScoreBand) -> Color {
        switch band {
        case .shaky: Color.weak
        case .almost: Color.shaky
        case .nailed: Color.progress
        case .none: Color.muted
        }
    }

    @ViewBuilder
    private func next(_ action: NextStep.Action?) -> some View {
        if let action {
            SectionLink(title: action.label) {
                router.openAddress(action.to, in: content)
            }
            .accessibilityLabel("\(action.label): \(t.topic)")
        } else {
            HStack(spacing: Space.hair) {
                Image(icon: "lucide.check")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.progress)
                    .accessibilityHidden(true)
                Text("Done")
                    .textStyle(.calloutMedium)
                    .foregroundStyle(.inkStrong)
            }
            .frame(minHeight: 44)
        }
    }
}
