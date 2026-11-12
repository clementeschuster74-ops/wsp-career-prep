import SwiftUI

// By topic (src/components/report/ReportCard.tsx `ByTopic`), the section before Achievements: each
// technical topic on the role's list, its level (with how many of its concepts are understood), the
// average on its questions as a band in the band's color with how far it is to the goal, and its one
// next step. The web's table becomes a grid of tiles (owner, 2026-11-11: nine identical rows said
// nothing): the topic's icon, its name (Title 2) and where it stands. Not practiced yet, how many of
// its questions there are to practice; practiced, the band over its meter, the level line, and the
// next step at the foot as Practice in Prep Cyan. The whole tile opens the topic's always- and
// often-asked questions, as the web's stretched link does.

/// The topics' tiles under their heading.
struct ByTopic: View {
    let topics: [Readiness.TopicGrade]
    let progress: Progress.State
    let spacing: CGFloat

    var body: some View {
        HomeGridSection(title: "By topic", spacing: spacing) {
            ForEach(topics, id: \.topic) { grade in
                TopicTile(grade: grade, progress: progress)
            }
        }
    }
}

/// A topic on the list. Practiced: the band of its average and a meter to the goal, its level and
/// concepts understood; then one thing to do: whichever of practicing more or scoring higher holds
/// the topic back, opening just those questions. What the meter and counts stand for ("84% to
/// goal", and what "understood" means) is for VoiceOver.
private struct TopicTile: View {
    let grade: Readiness.TopicGrade
    let progress: Progress.State

    @Environment(Router.self) private var router
    @Environment(\.content) private var content

    private var t: Readiness.TopicGrade { grade }

    var body: some View {
        HomeGridTile(icon: TopicIcon.name(t.topic)) {
            name
            if HomeRules.started(t) {
                standing
                meta(HomeRules.conceptsText(HomeRules.concepts(t.topic, progress, in: content)))
                // The next step at the tile's foot, level across a row of tiles.
                Spacer(minLength: Space.tight)
                next(NextStep.topicAction(t))
            } else {
                // The name's label already says it, so VoiceOver hears it once.
                Text(verbatim: HomeRules.countText(t))
                    .textStyle(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
        }
        // The name is the tile's link, stretched over it; the next step sits above it.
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
                .textStyle(.title)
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

    /// The average as its band, in the band's color, over the meter to the goal, which takes the
    /// tile's width.
    private var standing: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let avg = t.strength {
                Text(verbatim: QuestionMeta.bandLabel(avg))
                    .textStyle(.calloutMedium)
                    .foregroundStyle(Self.tone(QuestionMeta.bandOf(avg)))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Average score \(QuestionMeta.bandLabel(avg))")
            }
            Bar(value: t.goalProgress, height: 6)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(HomeRules.toGoal(t))
        }
        .padding(.vertical, 2)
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

    /// The pill's 44 pt to touch reach into the tile's padding, so its words sit on the tile's
    /// text edge and 16 pt over its foot.
    @ViewBuilder
    private func next(_ action: NextStep.Action?) -> some View {
        if let action {
            Button(action.label) {
                router.openAddress(action.to, in: content)
            }
            .pillButton(.tertiary)
            .padding(.leading, -Space.tight)
            .padding(.vertical, -10)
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
        }
    }
}
