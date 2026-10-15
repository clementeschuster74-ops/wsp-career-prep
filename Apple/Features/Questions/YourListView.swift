import SwiftUI

// src/components/questions/YourList.tsx.
//
// YourListView: the Question Bank's default view, the questions that matter most for the role, as
// one list in the order and filters the caller already applied (the bank's sort, by topic then
// number by default). Each row says how often it's asked (its tier for the role at the current
// depth). A study set and My questions show their questions the same way, labeled with their name.
// One continuous list, no pages (Q-29): the caller passes every question, not a page.
//
// EmptyListView: an empty list (no sets, no questions of your own, a set with nothing in it):
// what's missing, one line on how to fill it, and its one action.
//
// iPhone presentation (web at 375 px): nothing moved. The web's phone list is already one column of
// full-width rows between `card-border` rules inside a 12 pt gutter, so the rows, their order and
// the top and bottom rules stay as they are. What adapts is interaction only: the list is a native
// `List` (styled as the web's: page background, no system separators or insets) so QuestionRow's
// swipe actions and context menu work, and the caller's header (tabs, topic picker, filters, the
// count) rides in the list's first row so the whole screen scrolls as one, as the web page does.
// iPad and Mac follow Laptop L: the web's 1120 pt column, centered, with its clamp(28, 3.5vw, 64)
// gutter.
//
// Native touches: the rows' own (QuestionRow: the zoom into the question's page on iPhone, swipe
// actions and a context menu with the answer's preview for the marks, hover). The list adds none.
struct YourListView<Header: View>: View {
    var label: String
    let role: String
    let questions: [Question]
    let quickId: String?
    let onQuickToggle: (String?) -> Void
    /// The list each row's question page steps through (the web's `questionsUrl` view).
    let list: QuestionView
    let header: Header

    init(
        label: String = "Your list",
        role: String,
        questions: [Question],
        quickId: String?,
        onQuickToggle: @escaping (String?) -> Void,
        list: QuestionView,
        @ViewBuilder header: () -> Header
    ) {
        self.label = label
        self.role = role
        self.questions = questions
        self.quickId = quickId
        self.onQuickToggle = onQuickToggle
        self.list = list
        self.header = header()
    }

    @Environment(RoleStore.self) private var roleStore
    @Environment(\.content) private var content
    @Environment(\.isRegularWidth) private var isRegularWidth
    @State private var width: CGFloat = 0

    /// The web's `--workspace-gutter`: 12 px on phones, clamp(28px, 3.5vw, 64px) wider.
    private var gutter: CGFloat { isRegularWidth ? min(max(28, width * 0.035), 64) : 12 }

    var body: some View {
        List {
            // The caller's header, then the list's `mt-5`.
            VStack(spacing: 0) {
                header
                Color.clear.frame(height: 20)
            }
            // A List row with several default-styled buttons fires all of them on one tap (iOS);
            // plain keeps each of the header's controls its own target, as the row below does.
            .buttonStyle(.plain)
            .modifier(ListColumn(gutter: gutter))

            ForEach(questions) { x in
                QuestionRow(
                    question: x,
                    list: list,
                    tier: Relevance.tierOf(role, roleStore.depth, x, in: content),
                    quickOpen: quickId == x.id,
                    onQuickToggle: { on in onQuickToggle(on ? x.id : nil) }
                )
                // `divide-y border-y border-card-border`: a rule under every row, and over the first.
                .overlay(alignment: .bottom) { rule }
                .overlay(alignment: .top) { if x.id == questions.first?.id { rule } }
                .buttonStyle(.plain)
                .modifier(ListColumn(gutter: gutter))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(.page)
        .environment(\.defaultMinListRowHeight, 0)
        // The page's `pb-16`.
        .contentMargins(.bottom, 64, for: .scrollContent)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private var rule: some View {
        Rectangle().fill(.cardBorder).frame(height: 1).accessibilityHidden(true)
    }
}

extension YourListView where Header == EmptyView {
    init(
        label: String = "Your list",
        role: String,
        questions: [Question],
        quickId: String?,
        onQuickToggle: @escaping (String?) -> Void,
        list: QuestionView
    ) {
        self.init(
            label: label,
            role: role,
            questions: questions,
            quickId: quickId,
            onQuickToggle: onQuickToggle,
            list: list,
            header: { EmptyView() }
        )
    }
}

/// One list row laid out in the web's page column: `max-w-[1120px]` centered inside the gutter,
/// on the page color, with no system insets.
private struct ListColumn: ViewModifier {
    let gutter: CGFloat

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: 1120)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, gutter)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.page)
            // The rules are drawn by hand (`divide-y border-y`); no system row or section lines.
            .listRowSeparator(.hidden)
            .listSectionSeparator(.hidden)
    }
}

/// `EmptyList`: a centered title (`h2`, 15 px semibold, ink-strong), an optional line on how to
/// fill the list (13.5 px at 1.5 line height, card-body) and an optional action, `mt-12`, at most
/// 448 pt wide. The web's sizes on every device, not the iOS text styles' 17 and 16.
struct EmptyListView<Action: View>: View {
    let title: String
    let text: String?
    let action: Action

    init(title: String, text: String? = nil, @ViewBuilder action: () -> Action) {
        self.title = title
        self.text = text
        self.action = action()
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.custom(TextStyle.Weight.semibold.postScriptName, size: 15, relativeTo: .headline))
                // `.app-workspace h2`: -0.015em.
                .tracking(-0.225)
                // The page's 1.5 line height: 22.5 pt, on every line when it wraps.
                .lineSpacing(4)
                .padding(.vertical, 2)
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
            if let text {
                Text(text)
                    .font(.custom(TextStyle.Weight.regular.postScriptName, size: 13.5, relativeTo: .subheadline))
                    .foregroundStyle(.cardBody)
                    .lineSpacing(4)
                    .padding(.vertical, 2)
                    .padding(.top, 6)
            }
            if Action.self != EmptyView.self {
                action.padding(.top, 20)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 448)
        .frame(maxWidth: .infinity)
        .padding(.top, 48)
    }
}

extension EmptyListView where Action == EmptyView {
    init(title: String, text: String? = nil) {
        self.init(title: title, text: text, action: { EmptyView() })
    }
}

#Preview("Your list") {
    @Previewable @State var quickId: String? = nil
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    let role = Curriculum.ROLES[0]
    YourListView(
        role: role,
        questions: Relevance.yourListFlat(role, "focused", in: catalog),
        quickId: quickId,
        onQuickToggle: { quickId = $0 },
        list: QuestionView()
    )
    .environment(\.content, catalog)
    .environment(ProgressStore(fileURL: nil))
    .environment(RoleStore(defaults: nil))
    .environment(Router())
}

#Preview("Empty") {
    EmptyListView(title: "No study sets yet", text: "A set is your own list of questions to practice in order. Make one with AI, or open any question and choose Add to set from its ⋯ menu.")
        .padding(.horizontal, 12)
        .background(.page)
}
