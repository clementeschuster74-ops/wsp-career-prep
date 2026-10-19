import SwiftUI

// By topic (src/components/report/ReportCard.tsx `ByTopic`), the last card on Home: each technical
// topic on the role's list, its level, average and distance to the goal, and its one next step. The
// web's table where its card is wide enough (702 pt), its stacked phone rows otherwise; the column
// header is hidden on the stacked row, as on the web. In the iPhone Home list each row is its own
// list row. The whole row opens the topic on Your list, as the web's stretched link does.

/// The card: a heading over the topics' table or rows.
struct ByTopic: View {
    let topics: [Readiness.TopicGrade]
    let progress: Progress.State
    /// The card's own width, for the table's columns and the stacked row's action column.
    let width: CGFloat

    @Environment(\.panelsInList) private var inList

    var body: some View {
        Panel(title: "By topic") {
            TopicTable(
                grades: topics,
                progress: progress,
                table: !inList && width >= 702,
                rowWidth: max(0, width - 42),
                actionColumn: Self.actionColumn(card: width)
            )
        }
    }

    /// The stacked By topic row's steady action column: 10rem, 8.5rem when the card is 381 pt or
    /// narrower, none at 335 or narrower (index.css's container rules).
    static func actionColumn(card: CGFloat) -> CGFloat? {
        card <= 335 ? nil : card <= 381 ? 136 : 160
    }
}

// MARK: - By topic

/// Each topic on the list and its next step toward the goal (P-58 to P-62): the web's table where
/// its card is wide enough, its stacked phone rows otherwise. The note, the header and the rows are
/// separate views, so in the iPhone Home list each is its own row.
struct TopicTable: View {
    let grades: [Readiness.TopicGrade]
    let progress: Progress.State
    let table: Bool
    /// The rows' width, for the table's fractional columns.
    let rowWidth: CGFloat
    let actionColumn: CGFloat?

    /// The table's columns: minmax(9rem, 1fr) 132px 92px minmax(104px, 0.5fr) 10rem, gap 16.
    private var columns: TopicColumns {
        let free = max(0, rowWidth - 132 - 92 - 160 - 4 * 16)
        return TopicColumns(name: max(144, free * 2 / 3), goal: max(104, free / 3))
    }

    @Environment(\.panelsInList) private var inList

    var body: some View {
        if table {
            HStack(spacing: 16) {
                Text("Topic").frame(width: columns.name, alignment: .leading)
                Text("Level").frame(width: 132, alignment: .leading)
                Text("Avg").frame(width: 92, alignment: .leading)
                Text("To goal").frame(width: columns.goal, alignment: .leading)
                Text("Next step").frame(width: 160, alignment: .trailing)
            }
            .font(.inter(.regular, size: 11.5, relativeTo: .caption))
            .foregroundStyle(.muted)
            .padding(.bottom, 8)
            .accessibilityHidden(true)
        }
        PanelRows(grades, id: \.topic) { grade in
            TopicRow(grade: grade, progress: progress, columns: table ? columns : nil, actionColumn: actionColumn)
        }
        // The last row's padding sits on the card's own in a card.
        .padding(.bottom, inList ? 0 : -8)
    }
}

private struct TopicColumns {
    let name: CGFloat
    let goal: CGFloat
}

/// A topic on the list, opening it on Your list. The level, with how many of its always- and
/// often-asked questions are practiced and how many of its concepts are understood, the average
/// on them, then one thing to do: whichever of practicing more or scoring higher holds the topic
/// back, opening Your list on just those questions.
private struct TopicRow: View {
    let grade: Readiness.TopicGrade
    let progress: Progress.State
    /// The table's column widths; nil stacks the row (phones).
    let columns: TopicColumns?
    /// The stacked row's second column, `minmax(max-content, 10rem)`: every bar the same length.
    /// nil on the narrowest cards (≤335), where the bar and the pill take lines of their own.
    let actionColumn: CGFloat?

    @Environment(Router.self) private var router
    @Environment(\.content) private var content
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The pill's arrow grows with its text.
    @ScaledMetric(relativeTo: .footnote) private var arrowSize: CGFloat = 12
    @Environment(\.panelsInList) private var inList

    private var t: Readiness.TopicGrade { grade }

    var body: some View {
        let action = NextStep.topicAction(t)
        let concepts = HomeRules.concepts(t.topic, progress, in: content)
        let avg = HomeRules.average(t)
        let started = HomeRules.started(t)

        SwiftUI.Group {
            if let columns {
                HStack(alignment: .center, spacing: 16) {
                    name.frame(width: columns.name, alignment: .leading)
                    levelCell(concepts).frame(width: 132, alignment: .leading)
                    average(avg, label: false).frame(width: 92, alignment: .leading)
                    SwiftUI.Group {
                        if started { goal } else { dash }
                    }
                    .frame(width: columns.goal, alignment: .leading)
                    next(action).frame(width: 160, alignment: .trailing)
                }
                .padding(.vertical, 12)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    name
                    if actionColumn == nil {
                        // Empty cells drop out; the bar and the pill each take the full width.
                        if avg == nil {
                            levelCell(concepts)
                        } else {
                            pairRow(levelCell(concepts), average(avg, label: true))
                        }
                        if started { goal }
                        next(action).frame(maxWidth: .infinity, alignment: .trailing)
                    } else if avg == nil && !started {
                        pairRow(levelCell(concepts), next(action))
                    } else {
                        pairRow(levelCell(concepts), average(avg, label: true).opacity(avg == nil ? 0 : 1).accessibilityHidden(avg == nil))
                        pairRow(SwiftUI.Group { if started { goal } }, next(action))
                    }
                }
                // In the list, the system's row insets.
                .padding(.vertical, inList ? 0 : 14)
            }
        }
        // The name is the row's link, stretched over it; the actions sit above it.
        .contentShape(.rect)
        .onTapGesture(perform: openTopic)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .contain)
    }

    /// Two cells side by side, the second at the end, the first wrapping in what's left (the web's
    /// grid); one over the other at accessibility text sizes.
    @ViewBuilder
    private func pairRow(_ a: some View, _ b: some View) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                a
                b
            }
        } else {
            HStack(alignment: .center, spacing: 12) {
                a.frame(maxWidth: .infinity, alignment: .leading)
                b.frame(minWidth: actionColumn ?? 0, alignment: .trailing)
            }
        }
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
                .font(.inter(.medium, size: 14, relativeTo: .subheadline))
                .foregroundStyle(.inkStrong)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
    }

    /// The milestone reached, with how many of the topic's questions are practiced under it.
    private func levelCell(_ concepts: Focus.Understood) -> some View {
        let level = HomeRules.levelText(t)
        return VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: level.text)
                .font(.inter(level.muted ? .regular : .medium, size: 13, relativeTo: .footnote))
                .foregroundStyle(level.muted ? Color.muted : Color.inkStrong)
            Text(verbatim: HomeRules.countText(t))
                .font(.inter(.regular, size: 11.5, relativeTo: .caption))
                .monospacedDigit()
                .foregroundStyle(.muted)
            if let text = HomeRules.conceptsText(concepts) {
                ConceptsNote(text: text)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The average; the stacked row labels it "Avg" once the header is gone.
    private func average(_ avg: String?, label: Bool) -> some View {
        HStack(spacing: 0) {
            if label { Text("Avg ").foregroundStyle(.muted) }
            if let avg {
                Text(verbatim: avg).foregroundStyle(.ink)
            } else {
                Text(verbatim: "—").foregroundStyle(.muted)
            }
        }
        .font(.inter(.regular, size: 13, relativeTo: .footnote))
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(avg.map { "Average score \($0)" } ?? "Average score none yet")
    }

    private var goal: some View {
        VStack(alignment: .leading, spacing: 4) {
            Bar(value: t.goalProgress)
            Text(verbatim: HomeRules.toGoal(t))
                .font(.inter(.regular, size: 11.5, relativeTo: .caption))
                .monospacedDigit()
                .foregroundStyle(.muted)
        }
        .accessibilityElement(children: .combine)
    }

    private var dash: some View {
        Text(verbatim: "—")
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
            .foregroundStyle(.muted)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func next(_ action: NextStep.Action?) -> some View {
        if let action {
            Button {
                router.openAddress(action.to, in: content)
            } label: {
                HStack(spacing: 6) {
                    Text(verbatim: action.label)
                    Image(icon: "lucide.arrow-right")
                        .font(.system(size: arrowSize, weight: .medium))
                        .accessibilityHidden(true)
                }
            }
            .pillButton(.secondary)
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

/// "N of M concepts understood" with its explainer (P-60): a pointer tooltip on iPad and Mac, and a
/// popover on a tap or a keyboard press everywhere.
private struct ConceptsNote: View {
    let text: String
    @State private var shown = false

    var body: some View {
        Button {
            shown.toggle()
        } label: {
            Text(verbatim: text)
                .font(.inter(.regular, size: 11.5, relativeTo: .caption))
                .monospacedDigit()
                .foregroundStyle(.muted)
                .underline(pattern: .dot)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                #if os(iOS)
                // Web fix: the web's line is an 11.5 px span under 44 tall. A real 44 pt frame,
                // inside its own row (a hit shape padded past the row never gets the touch); the
                // text keeps its size.
                .frame(minHeight: 44, alignment: .leading)
                #endif
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .help(HomeRules.CONCEPTS_NOTE)
        .accessibilityHint(HomeRules.CONCEPTS_NOTE)
        .popover(isPresented: $shown, arrowEdge: .bottom) {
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
}
