import SwiftUI

// All interviews (src/components/mock/MockHome.tsx; FEATURES M-01, M-03, M-04, M-05): every
// interview for the role (/mock-interviews), reached from Sessions' "Browse all interviews":
// suggested ones from the student's record first, then the role's catalog, with a search. Picking
// one opens the setup prefilled (`CoachMode.openMockSetup(id)`).
//
// Look, from the React markup and src/index.css (`.interview-suggestion*`, `.interview-catalog-
// search`, `.interview-no-results`, `.app-workspace h1`): the page title 28 pt semibold; the search
// box a Field Border outline, 8 pt corners, a 16 pt magnifier, 340 pt wide, 38 pt tall on the Mac
// (44 pt touch height on iPhone and iPad); each interview a card (Card fill, Card Border, 12 pt
// corners, 16 pt padding) with the title (15 medium), detail (13, Card Body), "time · difficulty"
// (12, Muted) and a muted arrow, Row fill and the hover border under the pointer. The list rises in
// once (`enter-rise`), not at all with Reduce Motion.
//
// iPad and Mac, against the web at Laptop L: the breadcrumb row scrolls with the page with
// "Preparing for" at its end, the title and the search on one line (the search under the title
// when they don't fit, as the web's `flex-wrap`, and at accessibility sizes), then the cards in two
// columns of equal-height rows. The web drops to one column at a 900 px viewport; natively that is
// a column narrower than 598 pt (900 less the 240 pt sidebar and the gutters), and one column at
// accessibility sizes too.
//
// iPhone presentation, against the web at 375 px:
// - The breadcrumb row becomes the system navigation bar (contract section 4, Breadcrumb.swift):
//   back to Study, the Mock chip and "All interviews". The web hides the role picker at 600 px and
//   below, so the bar has none either; the role is changed from More, as on the web's phone menu.
// - The page title stays in the page, then the search at full width (the web's 700 px rule), then
//   the cards in one column: the same order and content as at 375 px. Nothing else moves; the cards
//   are already one column of the web's own cards, and the search stays the web's in-page box
//   rather than `.searchable` (contract section 4: the web's component wins over the FEATURES
//   row's native column), so it sits where the web has it, above the list.
// - Scrolling the list dismisses the keyboard interactively.
//
// Native touches: no match shows the web's line as the title of the system empty-state layout
// (`EmptyState`, PlaceholderPage.swift; senior review finding 10), centered in the list's place on
// every width; VoiceOver reads it as a header, and the change is still announced.

/// The All interviews page (M-01).
struct MockHomeView: View {
    @Environment(\.content) private var catalog
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roleStore
    @Environment(\.isRegularWidth) private var regular
    @State private var width: CGFloat = 0

    /// The web's workspace gutter: 12 pt on phones, clamp(28px, 3.5vw, 64px) wider.
    private var gutter: CGFloat { regular ? min(64, max(28, width * 0.035)) : 12 }

    var body: some View {
        // Read here, so a search keystroke (state of the list below) doesn't rebuild them.
        let role = roleStore.role
        let lists = Mock.Lists(drills: progress.state.drills, starred: progress.state.starred)
        let all = MockSuggestions.suggestionsFor(
            role,
            { Mock.sourceQuestions($0, role, lists, in: catalog).count },
            progress.state.drills,
            in: catalog
        )

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // `pt-3`: the breadcrumb 12 pt below the top. It draws nothing on iPhone, where the
                // navigation bar has it, and the web's 24 pt phone top padding less the bar leaves
                // the title's own 16 pt.
                Breadcrumb(.mock, current: "All interviews") {
                    RolePicker()
                }
                .padding(.top, 12)
                InterviewCatalog(all: all, columnWidth: max(0, width - 2 * gutter))
                    .padding(.top, 16)
            }
            .frame(maxWidth: 1120, alignment: .leading)
            .padding(.bottom, 64)
            .padding(.horizontal, gutter)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(.page)
        .coachBreadcrumb(.mock, current: "All interviews", pinned: false)
    }
}

/// The title, the search and the cards, with the search's own state.
private struct InterviewCatalog: View {
    let all: [MockSuggestions.Suggestion]
    /// The content column's width, for the web's two columns.
    let columnWidth: CGFloat

    @Environment(\.isRegularWidth) private var regular
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var query = ""
    @State private var risen = false
    @FocusState private var searching: Bool
    @ScaledMetric(relativeTo: .body) private var searchIcon: CGFloat = 16

    /// The web's filter: title and detail, lowercased, containing the trimmed, lowercased query.
    private var shown: [MockSuggestions.Suggestion] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter { "\($0.title) \($0.detail)".lowercased().contains(q) }
    }

    /// Two columns where the web has them (a viewport over 900 px), one at accessibility sizes.
    private var twoColumns: Bool {
        regular && columnWidth >= 598 && !typeSize.isAccessibilitySize
    }

    /// "No interviews match “q”. …", with the query as typed (M-04).
    private func noResults(_ q: String) -> String {
        "No interviews match “\(q)”. Try a topic or interview type."
    }

    var body: some View {
        let shown = shown
        VStack(alignment: .leading, spacing: 0) {
            header
            Group {
                if shown.isEmpty {
                    // The system empty-state layout with the web's line as its title (the web
                    // shows no icon), in the list's place under the search.
                    EmptyState(noResults(query)) { EmptyView() }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                } else if twoColumns {
                    Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 12) {
                        ForEach(Array(stride(from: 0, to: shown.count, by: 2)), id: \.self) { i in
                            GridRow {
                                SuggestionRow(item: shown[i])
                                if i + 1 < shown.count {
                                    SuggestionRow(item: shown[i + 1])
                                }
                            }
                        }
                    }
                } else {
                    VStack(spacing: 12) {
                        ForEach(shown, id: \.id) { SuggestionRow(item: $0) }
                    }
                }
            }
            // `mt-6`, after the search's own 16 pt bottom margin (flex margins don't collapse): 40 in all.
            .padding(.top, 24)
            .opacity(risen || reduceMotion ? 1 : 0)
            .offset(y: risen || reduceMotion ? 0 : 8)
        }
        .onAppear {
            guard !risen else { return }
            withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { risen = true }
        }
        // The web's `role="status"`: the no-results line is read out when it appears or changes.
        .onChange(of: shown.isEmpty ? query : nil) { _, q in
            if let q { AccessibilityNotification.Announcement(noResults(q)).post() }
        }
    }

    // MARK: Title and search

    private var header: some View {
        // `flex flex-wrap items-center justify-between gap-3`: side by side when they fit.
        ViewThatFits(in: .horizontal) {
            if regular && !typeSize.isAccessibilitySize {
                HStack(alignment: .center, spacing: 12) {
                    title
                    Spacer(minLength: 0)
                    search.frame(width: 340)
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                title
                search.frame(maxWidth: regular ? 340 : .infinity)
            }
        }
    }

    private var title: some View {
        Text("All interviews")
            .textStyle(.headline)
            .foregroundStyle(.inkStrong)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    /// The web's 38 px box on the Mac; the 44 pt touch height on iPhone and iPad.
    private var fieldHeight: CGFloat {
        #if os(macOS)
        38
        #else
        44
        #endif
    }

    /// 13 px, 16 px at phone width (the web's 700 px rule keeps iOS from zooming the field).
    private var fieldSize: CGFloat { regular ? 13 : 16 }

    /// `.interview-catalog-search`: the magnifier and the field in a Field Border box, the focus
    /// ring 3 pt out around it (`margin: 8px 0 16px`).
    private var search: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: searchIcon * 0.85, weight: .regular))
                .frame(width: searchIcon, height: searchIcon)
                .foregroundStyle(.iconMuted)
                .accessibilityHidden(true)
            // The web's field sets no placeholder color, so it is Tailwind's preflight one: the
            // field's Ink at 50%. (The magnifier is the box's Icon Muted, not the search-icon
            // token, which only ListSearch and the search palette use.)
            TextField(
                "Find an interview", text: $query,
                prompt: Text("Find an interview").foregroundStyle(Color.ink.opacity(0.5))
            )
            .textFieldStyle(.plain)
            .font(.custom(TextStyle.Weight.regular.postScriptName, size: fieldSize, relativeTo: .body))
            .foregroundStyle(.ink)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .submitLabel(.search)
            .focused($searching)
            .accessibilityLabel("Find an interview")
            .frame(maxWidth: .infinity, minHeight: fieldHeight)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: fieldHeight)
        .contentShape(.rect)
        .onTapGesture { searching = true }
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.fieldBorder, lineWidth: 1))
        .overlay {
            if searching {
                // `.app-workspace label:has(> input[type='search']:focus-visible)` outranks the
                // class's own outline: 2 pt wide, 3 pt out.
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(.focus, lineWidth: 2)
                    .padding(-5)
                    .accessibilityHidden(true)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 16)
    }
}

/// One interview (M-05): title, detail and "time · difficulty", opening its setup prefilled.
private struct SuggestionRow: View {
    let item: MockSuggestions.Suggestion

    @Environment(Router.self) private var router
    @ScaledMetric(relativeTo: .body) private var arrow: CGFloat = 17

    private var meta: String {
        "\(item.time) · \(Mock.DIFFICULTIES[item.setup.difficulty]?.label ?? "")"
    }

    var body: some View {
        Button {
            CoachMode.openMockSetup(item.id, router: router)
        } label: {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: item.title)
                        .font(.custom(TextStyle.Weight.medium.postScriptName, size: 15, relativeTo: .subheadline))
                        .lineSpacing(15 * (1.4 - 1.21))
                        .foregroundStyle(.inkStrong)
                    Text(verbatim: item.detail)
                        .font(.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote))
                        .lineSpacing(13 * (1.55 - 1.21))
                        .foregroundStyle(.cardBody)
                        .padding(.top, 6)
                    Text(verbatim: meta)
                        .font(.custom(TextStyle.Weight.regular.postScriptName, size: 12, relativeTo: .caption))
                        .lineSpacing(12 * (1.5 - 1.21))
                        .foregroundStyle(.muted)
                        .padding(.top, 12)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.right")
                    .font(.system(size: arrow * 0.85, weight: .medium))
                    .frame(width: arrow, height: arrow)
                    .foregroundStyle(.iconMuted)
                    .padding(.top, 3)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .buttonStyle(SuggestionCardStyle())
        .accessibilityLabel(Text(verbatim: "\(item.title). \(item.detail). \(meta)"))
    }
}

/// `.interview-suggestion`: a Card with a Card Border, the hover border and Row fill under the
/// pointer or while pressed.
private struct SuggestionCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SuggestionCard(configuration: configuration)
    }
}

private struct SuggestionCard: View {
    let configuration: ButtonStyleConfiguration
    @State private var hovering = false

    var body: some View {
        let lit = hovering || configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        configuration.label
            .background(lit ? Color.row : Color.card, in: shape)
            .overlay(shape.strokeBorder(lit ? Color.cardBorderHover : Color.cardBorder, lineWidth: 1))
            .contentShape(shape)
            .onHover { hovering = $0 }
            .motion(Motion.feedback, value: lit)
    }
}

#Preview {
    @Previewable @State var router = Router()
    NavigationStack {
        MockHomeView()
    }
    .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
    .environment(router)
    .environment(ProgressStore(fileURL: nil))
    .environment(RoleStore(defaults: nil))
}
