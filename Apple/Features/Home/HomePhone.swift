import SwiftUI

// iPhone Home's parts that follow the web's phone layout (src/components/home/Home.tsx and
// HomeTiles.tsx at 375 wide): the greeting with its sparkles, the 3D cyan button, the coach's note,
// This week, and Your progress as three bars. The level row and the weekly goal tile are in
// HomeGlance.swift, beside the sheets they open.

/// The greeting's accent (Home.tsx `Sparkle`): three short Prep Cyan strokes, mirrored at the left.
private struct Sparkle: Shape {
    func path(in rect: CGRect) -> Path {
        // The web's 24 x 32 box: M8 3l6-1 M4 15l12-1 M8 27l7 3.
        let x = rect.width / 24, y = rect.height / 32
        var p = Path()
        for (a, b) in [((8.0, 3.0), (14.0, 2.0)), ((4.0, 15.0), (16.0, 14.0)), ((8.0, 27.0), (15.0, 30.0))] {
            p.move(to: CGPoint(x: rect.minX + a.0 * x, y: rect.minY + a.1 * y))
            p.addLine(to: CGPoint(x: rect.minX + b.0 * x, y: rect.minY + b.1 * y))
        }
        return p
    }
}

/// "Welcome" between its sparkles, in the display face.
struct HomeGreeting: View {
    let text: String

    @ScaledMetric(relativeTo: .title) private var mark: CGFloat = 22

    var body: some View {
        HStack(alignment: .center, spacing: Space.tight) {
            sparkle.scaleEffect(x: -1)
            Text(text)
                .font(.display(.title, weight: .black))
                .foregroundStyle(.inkStrong)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            sparkle
        }
    }

    private var sparkle: some View {
        Sparkle()
            .stroke(Color.brand, style: StrokeStyle(lineWidth: mark * 0.11, lineCap: .round))
            .frame(width: mark * 0.75, height: mark)
            .offset(y: -mark * 0.2)
            .accessibilityHidden(true)
    }
}

/// The web's `.button-3d`: bright cyan on a darker lip it sinks into when pressed, the same in
/// light and dark (it stands on the hero's navy).
struct Button3DStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration)
    }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration

        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        private let lip: CGFloat = 5
        private let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

        var body: some View {
            let pressed = configuration.isPressed
            configuration.label
                .font(.display(.title3))
                .foregroundStyle(Color(red: 0.016, green: 0.133, blue: 0.169))
                .padding(.horizontal, Space.loose)
                .frame(minHeight: 48)
                .background(Color(red: 0.180, green: 0.890, blue: 0.941), in: shape)
                .contentShape(shape)
                .offset(y: pressed ? lip - 1 : 0)
                .padding(.bottom, lip)
                .background(alignment: .bottom) {
                    shape.fill(Color(red: 0.039, green: 0.576, blue: 0.659)).padding(.top, lip)
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: pressed)
                .sensoryFeedback(.impact(weight: .light), trigger: pressed) { _, now in now }
        }
    }
}

/// Wall Street Prep's gradient (`.bg-wsp`), on Home's level bar and progress bars only.
struct GradientBar: View {
    let value: Double
    var height: CGFloat = 10

    var body: some View {
        Capsule()
            .fill(Color.ink.opacity(0.1))
            .frame(height: height)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule()
                        .fill(LinearGradient(
                            colors: [
                                Color(red: 0.016, green: 0.278, blue: 0.651),
                                Color(red: 0.063, green: 0.596, blue: 0.816),
                                Color(red: 0.400, green: 0.949, blue: 0.690),
                            ],
                            startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * min(max(value, 0), 1))
                }
            }
            .clipShape(Capsule())
            .accessibilityHidden(true)
    }
}

/// From your coach (HomeTiles.tsx `CoachNote`): a note from the student's human coach. There is no
/// source of coach notes yet, so it says none has come.
struct CoachNoteTile: View {
    var body: some View {
        HomeTile("From your coach") {
            VStack(alignment: .leading, spacing: Space.hair) {
                Text("No note from your coach yet")
                    .textStyle(.calloutMedium)
                    .fontWeight(.semibold)
                    .foregroundStyle(.inkStrong)
                Text("When your coach writes to you, you’ll see it here.")
                    .textStyle(.callout)
                    .foregroundStyle(.cardBody)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// This week (HomeTiles.tsx `ThisWeek`): the study plan's current week, one line per thing to do
/// (each study session, the week's questions as one set to practice, each mock interview), done
/// ones ticked and struck through; five at most, and the count of done opens the whole plan.
/// Before there's a plan, the plan's own row says what to do.
struct ThisWeekTile: View {
    let progress: Progress.State

    @Environment(RoleStore.self) private var roles
    @Environment(GoalsStore.self) private var goals
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?
    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog

    private struct Row: Identifiable {
        let id: String
        let title: String
        let detail: String?
        let done: Bool
        var icon: (name: String, tint: Color)?
        let open: @MainActor (Router, Catalog) -> Void
    }

    /// Each study session's topic as a small colourful icon (HomeTiles.tsx `TOPIC`).
    private static let topicIcons: [String: (name: String, tint: Color)] = [
        "Accounting": ("receipt", .accentViolet),
        "EV / Equity Value / Capital Structure": ("scales", .accentTeal),
        "Valuation": ("chart-bar", .accentAmber),
        "M&A": ("handshake", .accentPink),
        "LBO / Sponsors": ("bank", .accentBlue),
        "Financial Modeling / Excel Logic": ("table", .accentPurple),
        "Corporate Finance / Markets": ("chart-line-up", .accentCyan),
        "Brainteasers": ("puzzle-piece", .accentFuchsia),
        "Industry / Deal Judgment": ("factory", .accentOrange),
        "Behavioral / Practical Judgment": ("identification-card", .accentIndigo),
    ]

    /// What leads a row: a green tick once done, otherwise its kind's icon in Phosphor's duotone
    /// (the outline in the tint over the same at 20%). Decorative: the row's words say the kind.
    @ViewBuilder private func lead(_ row: Row) -> some View {
        if row.done {
            Image(icon: "lucide.check")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.surface)
                .frame(width: 22, height: 22)
                .background(.progress, in: .circle)
                .accessibilityHidden(true)
        } else if let icon = row.icon {
            DuotoneIcon(icon.name, fill: icon.tint.opacity(0.2), outline: icon.tint, size: 30, scales: false)
        }
    }

    var body: some View {
        let role = roles.role
        let date = goals.goals.interviewDate
        let building = (injectedPlanner ?? .shared).building
        let plan = StudyPlanRules.appliedPlan(progress, role: role, interviewDate: date)
            .flatMap { Plan.planStale($0, role, in: catalog) ? nil : $0 }
        let rows = plan.map { self.rows($0) } ?? []
        let done = rows.count(where: \.done)
        let listed = plan != nil && !building && !rows.isEmpty
        HomeTile("This week", rows: listed) {
            if listed {
                Button("\(done) of \(rows.count) done") { router.showsPlan = true }
                    .pillButton(.tertiary)
                    .monospacedDigit()
                    .accessibilityLabel("\(done) of \(rows.count) done. View your plan")
            }
        } content: {
            if listed {
                HomeRowGroup {
                    ForEach(rows) { row in
                        HomeRow(title: row.title, action: { row.open(router, catalog) }) {
                            if row.done { Text("Done") } else if let detail = row.detail { Text(detail) }
                        }
                        .leading(lead(row))
                        .strikethrough(row.done)
                        .opacity(row.done ? 0.6 : 1)
                    }
                }
                // The plan's sheet, which the count opens.
                PlanLine(showsPlan: Bindable(router).showsPlan).frame(height: 0).hidden()
            } else {
                PlanLine(showsPlan: Bindable(router).showsPlan)
                if date == nil {
                    Text("Add your interview under Coming up to plan your weeks.")
                        .textStyle(.callout)
                        .foregroundStyle(.cardBody)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// Sessions, then the questions, then mocks, as the plan orders a week.
    private func rows(_ plan: Progress.StudyPlan) -> [Row] {
        let items = Plan.weekItems(plan, Plan.planWeek(plan), progress, in: catalog)
        let questions = items.filter { $0.kind == .question }
        let left = questions.filter { !$0.done }
        let topics = Set(questions.compactMap { catalog.question(number: $0.id).flatMap { catalog.topic(of: $0) } })
        let topic = topics.count == 1 ? topics.first.map { Curriculum.short($0, in: catalog) + " " } ?? "" : ""
        let practice = "Practice \(questions.count) \(topic)\(questions.count == 1 ? "question" : "questions")"
        let address = { (x: Plan.PlanItem) in
            Row(id: x.id, title: "", detail: nil, done: x.done) { router, catalog in
                router.openAddress(Plan.itemPath(x), in: catalog)
            }
        }
        var rows: [Row] = items.filter { $0.kind == .session }.map { x in
            let title = Sessions.findLesson(x.id, in: catalog)?.lesson.title ?? Plan.itemTitle(x, in: catalog)
            let found = Sessions.findLesson(x.id, in: catalog)
            return Row(id: x.id, title: title, detail: "Study session", done: x.done, icon: found.flatMap { Self.topicIcons[$0.chapter] }, open: address(x).open)
        }
        if !questions.isEmpty {
            let numbers = (left.isEmpty ? questions : left).map(\.id)
            rows.append(Row(id: "questions", title: practice, detail: nil, done: left.isEmpty, icon: ("play-circle", .accentCyan)) { router, catalog in
                CoachMode.openMockList(practice, numbers, in: catalog, router: router)
            })
        }
        rows += items.filter { $0.kind == .mock }.map { x in
            Row(id: x.id, title: Plan.itemTitle(x, in: catalog), detail: "Mock interview", done: x.done, icon: ("lightning", .accentAmber), open: address(x).open)
        }
        return Array(rows.prefix(5))
    }
}

/// Your progress (HomeTiles.tsx `YourProgress`): how far along each part of being ready is, as
/// Path counts it. All topics scrolls to By topic.
struct ProgressBarsTile: View {
    let report: Readiness.Report
    let allTopics: () -> Void

    @ScaledMetric(relativeTo: .callout) private var nameWidth: CGFloat = 86
    @ScaledMetric(relativeTo: .footnote) private var figureWidth: CGFloat = 40

    var body: some View {
        let mocks = Array(report.mocks.values)
        let parts: [(name: String, value: Double)] = [
            ("Technical", report.technical.progress),
            ("Behavioral", report.behavioral.total > 0 ? Double(report.behavioral.done) / Double(report.behavioral.total) : 0),
            ("Mocks", mocks.isEmpty ? 0 : Double(mocks.count(where: \.passed)) / Double(mocks.count)),
        ]
        HomeTile("Your progress") {
            SectionLink(title: "All topics", action: allTopics)
        } content: {
            VStack(spacing: Space.snug) {
                ForEach(parts, id: \.name) { part in
                    let pct = Int((min(1, max(0, part.value)) * 100).rounded())
                    HStack(spacing: Space.snug) {
                        Text(part.name)
                            .textStyle(.calloutMedium)
                            .fontWeight(.semibold)
                            .foregroundStyle(.inkStrong)
                            .frame(width: nameWidth, alignment: .leading)
                        GradientBar(value: part.value)
                        Text("\(pct)%")
                            .textStyle(.label)
                            .fontWeight(.semibold)
                            .monospacedDigit()
                            .foregroundStyle(.inkStrong)
                            .frame(width: figureWidth, alignment: .trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(part.name), \(pct)% done")
                }
            }
        }
    }
}
