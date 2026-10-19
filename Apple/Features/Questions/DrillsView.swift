import SwiftUI

// src/components/questions/Drills.tsx: the Drills tab, where Questions opens. A row per category in
// the role's order with how far its two sets have come (Core, the always-asked questions; Depth,
// the often-asked) and one action each, then Redo Shaky once some are. "Study by topic" opens a
// category (one at a time, in the Question Bank's view, so Back from a drill returns to it open):
// its topics, most asked first, each a study session first with its own drill and extra practice
// behind a More menu; topics only rarely asked for the role fold under "Less common for {role}".
// Every drill is a sealed set (`DrillSet`) that returns here: its address is built by `DrillOrder`
// and opened through `Router.openLink`, as a link from Home is.
//
// Exactly one primary button on the page: the next step of the first category, in the role's
// order, with something left to do (`DrillOrder.upNext`); every other button is secondary.
//
// iPhone: each category stacks (its name with Study by topic, then Core, Depth and Redo Shaky as
// full-width lines). iPad, and any window 736 pt or wider (the web's @46rem container): the name,
// Core, Depth and Redo Shaky share one line. Accessibility sizes always stack. The meters are a
// thin bar under the words, which say how it's going; the bar only how full.

// MARK: - Rules

/// What the Drills tab shows, as plain values so a test can pin it to the web page (DrillsTests).
enum DrillsPage {
    /// One of a category's two sets.
    struct SetRow: Hashable, Sendable {
        let tier: DrillOrder.SetTier
        /// "Core Accounting", "Depth M&A": the button's name.
        let name: String
        let total: Int
        let drilled: Int
        let shaky: Int
        /// Where the set picks up; nil for an empty set (no button).
        let link: DrillLink?
        let primary: Bool

        /// "Start" (nothing drilled), "Continue" (some), "Review" (all).
        var verb: String { drilled == 0 ? "Start" : drilled < total ? "Continue" : "Review" }
        /// "Core" or "Depth".
        var word: String { tier.word }
        /// "3 of 20".
        var progress: String { "\(drilled) of \(total)" }
        var fraction: Double { total > 0 ? Double(drilled) / Double(total) : 0 }
        /// The button's accessibility name: "Start Core Accounting".
        var buttonLabel: String { "\(verb) \(name)" }
    }

    struct Category: Identifiable, Hashable, Sendable {
        let topic: String
        let short: String
        let sets: [SetRow]
        /// Prep questions whose latest band is Shaky; Redo Shaky shows when any.
        let redo: Int
        let redoLink: DrillLink?
        let redoPrimary: Bool
        var id: String { topic }
        var redoLabel: String { "Redo Shaky \(short)" }
    }

    /// How far a set has come: its size, how many are drilled, and how many of those sit at Shaky.
    static func tally(_ questions: [Question], _ drills: [String: Progress.DrillRecord]) -> (total: Int, drilled: Int, shaky: Int) {
        let bands = questions.map { Progress.scoreBandOf(drills[$0.id]) }
        return (questions.count, bands.filter { $0 != .none }.count, bands.filter { $0 == .shaky }.count)
    }

    /// A row per category with any prep question, in the role's order. `from` is where a drill
    /// returns to: the Drills tab as it is now (a category open stays open).
    static func categories(
        _ role: String, _ drills: [String: Progress.DrillRecord], from: String, in catalog: Catalog
    ) -> [Category] {
        let topics = Curriculum.chaptersFor(role, in: catalog).filter { topic in
            DrillOrder.SET_TIERS.contains { !DrillOrder.setQuestions(role, topic, $0, in: catalog).isEmpty }
        }
        // One primary button on the page: the next step of the first category with one.
        let lead = topics.first { DrillOrder.upNext(role, $0, drills, from: from, in: catalog) != nil }
        return topics.map { topic in
            let next = topic == lead ? DrillOrder.upNext(role, topic, drills, from: from, in: catalog) : nil
            let sets = DrillOrder.SET_TIERS.map { tier -> SetRow in
                let t = tally(DrillOrder.setQuestions(role, topic, tier, in: catalog), drills)
                let name = DrillOrder.setName(topic, tier, in: catalog)
                return SetRow(
                    tier: tier, name: name, total: t.total, drilled: t.drilled, shaky: t.shaky,
                    link: DrillOrder.setStart(role, topic, tier, drills, from: from, in: catalog),
                    primary: next?.name == name
                )
            }
            return Category(
                topic: topic, short: Curriculum.short(topic, in: catalog), sets: sets,
                redo: DrillOrder.redoQuestions(role, topic, drills, in: catalog).count,
                redoLink: DrillOrder.redoStart(role, topic, drills, from: from, in: catalog),
                redoPrimary: next?.kind == .redo
            )
        }
    }

    /// The tab as the address says it is now (`questionsUrl({ ...view, drills: true })`): where a
    /// drill started here returns to.
    static func here(_ view: QuestionView) -> String {
        var drills = view
        drills.drills = true
        return Routes.questionsUrl(drills)
    }

    /// The category opened, if any.
    static func opened(_ view: QuestionView) -> String? {
        view.topic.flatMap { $0 == "all" ? nil : $0 }
    }

    /// Study by topic: the category opens, or closes if it was the open one.
    static func toggled(_ view: QuestionView, _ topic: String) -> QuestionView {
        var next = view
        next.drills = true
        next.topic = DrillsPage.opened(view) == topic ? nil : topic
        return next
    }
    /// One topic's row in an opened category.
    struct TopicRow: Identifiable, Hashable, Sendable {
        let lesson: Lesson
        let rare: Bool
        let understood: Int
        let total: Int
        /// Where "Drill These Questions" goes: its own prep questions, or for a rarely asked topic
        /// its extra practice.
        let drill: DrillLink
        /// "Extra Practice", when a topic with prep questions also has rarely asked ones.
        let extra: DrillLink?
        var id: String { lesson.id }

        /// "Review" once every concept is understood, else "Study".
        var verb: String { total > 0 && understood == total ? "Review" : "Study" }
        var buttonLabel: String { "\(verb) \(lesson.title)" }
    }

    static func topicRows(
        _ role: String, _ topic: String, _ drills: [String: Progress.DrillRecord],
        _ sessions: [String: [String: Progress.SessionMark]], from: String, in catalog: Catalog
    ) -> (main: [TopicRow], rare: [TopicRow]) {
        func row(_ lesson: Lesson, rare: Bool) -> TopicRow? {
            let own = rare
                ? DrillOrder.extraQuestions(role, topic, lesson.id, in: catalog)
                : DrillOrder.drillQuestions(role, topic, lesson.id, in: catalog)
            let extra = rare ? [] : DrillOrder.extraQuestions(role, topic, lesson.id, in: catalog)
            guard let start = DrillOrder.tierStart(own, drills) else { return nil }
            let set: DrillSet = rare ? .extra(topic: topic, lesson: lesson.id) : .lesson(topic: topic, lesson: lesson.id)
            let c = Focus.conceptsUnderstood(lesson.id, drills, sessions, in: catalog)
            return TopicRow(
                lesson: lesson, rare: rare, understood: c.understood, total: c.total,
                drill: DrillLink(set: set, number: start.number, from: from),
                extra: DrillOrder.tierStart(extra, drills).map {
                    DrillLink(set: .extra(topic: topic, lesson: lesson.id), number: $0.number, from: from)
                }
            )
        }
        return (
            DrillOrder.orderedTopics(role, topic, in: catalog).compactMap { row($0.lesson, rare: false) },
            DrillOrder.rareTopics(role, topic, in: catalog).compactMap { row($0.lesson, rare: true) }
        )
    }
}

// MARK: - The tab

struct DrillsView<Header: View>: View {
    let header: Header
    /// Opens a study session; the shell's fresh start when it gives one.
    let onOpenLesson: ((String) -> Void)?

    init(onOpenLesson: ((String) -> Void)? = nil, @ViewBuilder header: () -> Header) {
        self.header = header()
        self.onOpenLesson = onOpenLesson
    }

    @Environment(Router.self) private var router
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roleStore
    @Environment(\.content) private var content
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var width: CGFloat = 0
    /// Categories whose "Less common for …" fold is open.
    @State private var rareOpen: Set<String> = []
    /// Counts the student's own taps on a category's disclosure, for the selection tick.
    @State private var taps = 0

    private var view: QuestionView { router.questionView }
    private var role: String { roleStore.role }
    /// The web's `--workspace-gutter`: 12 pt on phones, clamp(28, 3.5vw, 64) wider.
    private var gutter: CGFloat { isRegularWidth ? min(max(28, width * 0.035), 64) : 12 }
    /// The web's `@46rem` container: one line per category once it fits, stacked below it. The web
    /// switches at 736 px; here the 44 pt pills (92 pt wide) and the 192 and 136 pt columns leave
    /// each set's words about 110 pt only from 840 pt, so "Core" never breaks inside the word.
    private var wide: Bool { width - 2 * gutter >= 840 && !typeSize.isAccessibilitySize }

    var body: some View {
        let here = DrillsPage.here(view)
        let categories = DrillsPage.categories(role, progress.state.drills, from: here, in: content)
        let opened = DrillsPage.opened(view)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(categories) { category in
                        categoryRow(category, open: opened == category.topic, here: here)
                    }
                }
                .padding(.top, 20)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Categories")
            }
            .frame(maxWidth: 1120, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, gutter)
            .padding(.bottom, 64)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(.page)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .sensoryFeedback(.selection, trigger: taps)
    }

    // MARK: A category

    private func categoryRow(_ c: DrillsPage.Category, open: Bool, here: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if wide {
                    HStack(alignment: .center, spacing: 24) {
                        title(c, open: open).frame(width: 192, alignment: .leading)
                        ForEach(c.sets, id: \.tier) { setLine($0, c) }
                        redo(c).frame(width: 136, alignment: .trailing)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        title(c, open: open)
                        ForEach(c.sets, id: \.tier) { setLine($0, c) }
                        if c.redoLink != nil { redo(c) }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 16)
            if open {
                Topics(
                    category: c, here: here, role: role,
                    rareOpen: Binding(
                        get: { rareOpen.contains(c.topic) },
                        set: { if $0 { rareOpen.insert(c.topic) } else { rareOpen.remove(c.topic) } }
                    ),
                    onStudy: study, onDrill: drill
                )
                .transition(.opacity)
            }
        }
        .background(open ? Color.surface : .clear, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(open ? Color.cardBorder : .clear))
        .accessibilityElement(children: .contain)
        .motion(Motion.disclosure, value: open)
    }

    /// The category's name and its Study by topic disclosure (`aria-expanded`).
    private func title(_ c: DrillsPage.Category, open: Bool) -> some View {
        let stacked = !wide
        let name = Text(verbatim: c.short)
            .font(.inter(.semibold, size: 15, relativeTo: .headline))
            .tracking(-0.225)
            .foregroundStyle(.inkStrong)
            .accessibilityAddTraits(.isHeader)
        let toggle = Button {
            taps += 1
            router.questionView = DrillsPage.toggled(view, c.topic)
        } label: {
            HStack(spacing: 4) {
                Image(icon: "lucide.chevron-right")
                    .imageScale(.small)
                    .rotationEffect(.degrees(open ? 90 : 0))
                    .motion(Motion.control, value: open)
                    .accessibilityHidden(true)
                Text("Study by topic")
            }
            .font(.inter(.regular, size: 12.5, relativeTo: .footnote))
            .foregroundStyle(.cardBody)
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityValue(open ? "Expanded" : "Collapsed")
        return Group {
            if stacked {
                HStack(alignment: .center, spacing: 12) {
                    name.frame(maxWidth: .infinity, alignment: .leading)
                    toggle
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    name
                    toggle
                }
            }
        }
    }

    /// Core or Depth: "Core 3 of 20 · 2 Shaky" over a thin meter, and its button.
    private func setLine(_ s: DrillsPage.SetRow, _ c: DrillsPage.Category) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 6) {
                setText(s)
                Meter(value: s.fraction)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(s.word)
            .accessibilityValue(setValue(s))
            if let link = s.link {
                Button(s.verb) { open(link) }
                    .pillButton(s.primary ? .primary : .secondary)
                    .frame(minWidth: 92)
                    .accessibilityLabel(s.buttonLabel)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func setText(_ s: DrillsPage.SetRow) -> some View {
        HStack(spacing: 0) {
            Text(verbatim: s.word + " ").fontWeight(.medium).foregroundStyle(.inkStrong)
            if s.total > 0 {
                Text(verbatim: s.progress).monospacedDigit().foregroundStyle(.ink)
                if s.shaky > 0 {
                    Text(verbatim: " · ").foregroundStyle(.ink)
                    ScoreDot(band: .shaky)
                    Text(verbatim: " \(s.shaky) Shaky").foregroundStyle(.ink)
                }
            } else {
                Text(verbatim: "None for \(role)").foregroundStyle(.muted)
            }
        }
        .font(.inter(.regular, size: 12.5, relativeTo: .footnote))
    }

    private func setValue(_ s: DrillsPage.SetRow) -> String {
        guard s.total > 0 else { return "None for \(role)" }
        return s.progress + (s.shaky > 0 ? ", \(s.shaky) Shaky" : "")
    }

    /// Once some are Shaky; the cell stays on the wide line so the rows line up.
    @ViewBuilder private func redo(_ c: DrillsPage.Category) -> some View {
        if let link = c.redoLink, c.redo > 0 {
            Button("Redo Shaky") { open(link) }
                .pillButton(c.redoPrimary ? .primary : .secondary)
                .accessibilityLabel(c.redoLabel)
                .frame(maxWidth: wide ? nil : .infinity, alignment: .trailing)
        } else {
            Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
        }
    }

    // MARK: Actions

    /// Opens a sealed drill: its address, as a link from Home opens it.
    private func open(_ link: DrillLink) {
        router.openLink(DeepLinks.Location(link.url), in: content)
    }

    private func drill(_ link: DrillLink) { open(link) }

    private func study(_ lessonId: String) {
        if let onOpenLesson { onOpenLesson(lessonId) } else { router.open(.studySession(lesson: lessonId)) }
    }
}

extension DrillsView where Header == EmptyView {
    init(onOpenLesson: ((String) -> Void)? = nil) {
        self.init(onOpenLesson: onOpenLesson, header: { EmptyView() })
    }
}

// MARK: - An opened category's topics

private struct Topics: View {
    let category: DrillsPage.Category
    let here: String
    let role: String
    @Binding var rareOpen: Bool
    let onStudy: (String) -> Void
    let onDrill: (DrillLink) -> Void

    @Environment(ProgressStore.self) private var progress
    @Environment(\.content) private var content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let rows = DrillsPage.topicRows(
            role, category.topic, progress.state.drills, progress.state.sessions, from: here, in: content)
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Color.cardBorder).frame(height: 1).accessibilityHidden(true)
            ForEach(rows.main) { row($0) }
            if !rows.rare.isEmpty {
                Button { rareOpen.toggle() } label: {
                    HStack(spacing: 6) {
                        Image(icon: "lucide.chevron-right")
                            .rotationEffect(.degrees(rareOpen ? 90 : 0))
                            .accessibilityHidden(true)
                        Text(verbatim: "Less common for \(role) ")
                            .font(.inter(.medium, size: 13, relativeTo: .footnote))
                            .foregroundStyle(.inkStrong)
                            + Text(verbatim: "(\(rows.rare.count))")
                            .font(.inter(.regular, size: 13, relativeTo: .footnote))
                            .foregroundStyle(.muted)
                    }
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityValue(rareOpen ? "Expanded" : "Collapsed")
                if rareOpen {
                    Rectangle().fill(Color.cardBorder).frame(height: 1).accessibilityHidden(true)
                    ForEach(rows.rare) { row($0) }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Study by topic: \(category.topic)")
    }

    /// One topic: its study session is the action; its own drill, and extra practice (questions
    /// rarely asked for the role), are behind the menu. A rarely asked topic drills those instead.
    private func row(_ t: DrillsPage.TopicRow) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))) {
                Text(verbatim: t.lesson.title)
                    .font(.inter(.medium, size: 14, relativeTo: .subheadline))
                    .foregroundStyle(.inkStrong)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                Button(t.verb) { onStudy(t.lesson.id) }
                    .pillButton(.secondary)
                    .accessibilityLabel(t.buttonLabel)
                Menu {
                    Button { onDrill(t.drill) } label: { Label("Drill These Questions", icon: "lucide.target") }
                    if let extra = t.extra {
                        Button { onDrill(extra) } label: { Label("Extra Practice", icon: "dumbbell") }
                    }
                } label: {
                    Image(icon: "lucide.ellipsis")
                        .foregroundStyle(.iconMuted)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .accessibilityLabel("More for \(t.lesson.title)")
            }
            if t.total > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Concepts Understood")
                        Spacer(minLength: 8)
                        Text(verbatim: "\(t.understood) of \(t.total)").monospacedDigit()
                    }
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
                    .foregroundStyle(.cardBody)
                    Meter(value: Double(t.understood) / Double(t.total))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Concepts Understood")
                .accessibilityValue("\(t.understood) of \(t.total)")
            }
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.cardBorder).frame(height: 1).accessibilityHidden(true) }
    }
}

/// A thin meter: the words beside it say how it's going, the fill just how full.
private struct Meter: View {
    let value: Double

    var body: some View {
        Capsule()
            .fill(Color.ink.opacity(0.1))
            .frame(height: 4)
            .overlay(alignment: .leading) {
                GeometryReader { box in
                    Capsule().fill(Color.meter).frame(width: box.size.width * min(max(value, 0), 1))
                }
            }
            .clipShape(Capsule())
            .accessibilityHidden(true)
    }
}
