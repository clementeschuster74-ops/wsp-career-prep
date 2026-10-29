import SwiftUI

// All interviews (src/components/mock/MockHome.tsx; FEATURES M-01, M-03, M-04, M-05): every
// interview for the role (/mock-interviews), reached from Sessions' "Browse all interviews":
// suggested ones from the student's record first, then the role's catalog, with a search. Picking
// one opens the setup prefilled (`CoachMode.openMockSetup(id)`).
//
// Look, from the React markup and src/index.css (`.interview-suggestion*`, `.interview-no-results`):
// each interview a card (Card fill, Card Border, 12 pt corners, 16 pt padding) with the title (15
// medium), detail (13, Card Body), "time · difficulty" (12, Muted) and a muted arrow; the system's
// press and pointer highlight stand in for the web's hover. The list rises in once (`enter-rise`), not at all with Reduce Motion.
//
// What moved and why, on every width: the web's breadcrumb row (back box, "AI Coach / Study /
// Mock / All interviews") and the page's h1 are the system navigation
// bar (Breadcrumb.swift; Apple's guidelines: the system back button and edge swipe at every
// depth): Back to the start screen (its long-press list has the rest), the Mock chip and "All
// interviews" as the bar's title. "AI Coach" is the AI Coach tab or sidebar item.
// - The role ("Preparing for", at the web's breadcrumb row's end) is set in Profile and settings,
//   not on this page (clemente, 2026-10-15).
// - The web's "Find an interview" box is the system search field: pinned under the bar title on
//   iPhone and iPad, in the toolbar on the Mac (native spec, Mock interviews; web-fixes row).
// - iPad and Mac, against the web at Laptop L: the cards in two columns of equal-height rows. The
//   web drops to one column at a 900 px viewport; natively that is a column narrower than 598 pt
//   (900 less the 240 pt sidebar and the gutters), and one column at accessibility sizes too.
// - iPhone, against the web at 375 px: the cards in one column.
// - Scrolling the list dismisses the keyboard interactively.
//
// Native touches: the system back button with its long-press history; the page's name as the bar
// title (the Mac's window title); the system search field with its own Clear and Cancel. No match shows the web's plain line in
// the list's place on every width (polish P-27), and the change is still announced.

/// The All interviews page (M-01).
struct MockHomeView: View {
    @Environment(\.content) private var catalog
    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roleStore
    @Environment(\.isRegularWidth) private var regular
    @State private var width: CGFloat = 0
    @State private var query = ""

    /// The web's workspace gutter: 12 pt on phones, clamp(28px, 3.5vw, 64px) wider.
    private var gutter: CGFloat { regular ? min(64, max(28, width * 0.035)) : 12 }

    var body: some View {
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
                InterviewCatalog(all: all, results: results(all, role: role), query: query, columnWidth: max(0, width - 2 * gutter))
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
        // The web's catalog search (MockHome.tsx:36-37) as the system search field.
        .searchable(text: $query, placement: Self.searchPlacement, prompt: "Find an interview")
        .coachBreadcrumb(.mock, current: "All interviews")
    }

    /// How each card last went, by card id.
    private func results(_ all: [MockSuggestions.Suggestion], role: String) -> [String: CardResult] {
        Dictionary(uniqueKeysWithValues: all.map {
            ($0.id, Self.result($0, role: role, state: progress.state, in: catalog))
        })
    }

    /// How a card last went: the band of its latest finished interview's average (none until
    /// tried), and, for the three kinds that count toward Ready, where that kind's pass stands
    /// (MockHome.tsx `resultOf`), nothing while it's "Not yet".
    struct CardResult: Hashable {
        let last: Double?
        let passed: Bool
        let pass: String?
    }

    static func result(_ item: MockSuggestions.Suggestion, role: String, state: Progress.State, in catalog: Catalog) -> CardResult {
        let last = Progress.mocksByDate(state)
            .filter { $0.done && $0.setup.from == item.id }
            .compactMap { m in Mock.average(m.rounds.flatMap(\.answers).map(\.score)) }
            .first
        let s = item.setup
        let kind = Behavioral.mockKindOfSetup(
            mix: s.mix.rawValue, topics: s.topics, difficulty: s.difficulty.rawValue,
            length: s.length.rawValue, format: s.format != nil)
        let pass = kind.map { Behavioral.mockProgress(role, state, $0, in: catalog) }
        return CardResult(
            last: last, passed: pass?.passed ?? false,
            pass: pass.flatMap { $0.detail == "Not yet" ? nil : $0.detail })
    }

    #if os(iOS)
    private static let searchPlacement = SearchFieldPlacement.navigationBarDrawer(displayMode: .always)
    #else
    private static let searchPlacement = SearchFieldPlacement.automatic
    #endif
}

/// The cards that match the search.
private struct InterviewCatalog: View {
    let all: [MockSuggestions.Suggestion]
    /// How each card last went, by id.
    let results: [String: MockHomeView.CardResult]
    /// The search field's text, as typed.
    let query: String
    /// The content column's width, for the web's two columns.
    let columnWidth: CGFloat

    @Environment(\.isRegularWidth) private var regular
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var risen = false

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
            Group {
                if shown.isEmpty {
                    // `.interview-no-results`: a plain 14 pt Muted line in the list's place.
                    Text(noResults(query))
                        .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                        .foregroundStyle(.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 24)
                } else if twoColumns {
                    Grid(alignment: .topLeading, horizontalSpacing: 10, verticalSpacing: 10) {
                        ForEach(Array(stride(from: 0, to: shown.count, by: 2)), id: \.self) { i in
                            GridRow {
                                SuggestionRow(item: shown[i], result: results[shown[i].id])
                                if i + 1 < shown.count {
                                    SuggestionRow(item: shown[i + 1], result: results[shown[i + 1].id])
                                }
                            }
                        }
                    }
                } else {
                    VStack(spacing: 10) {
                        ForEach(shown, id: \.id) { SuggestionRow(item: $0, result: results[$0.id]) }
                    }
                }
            }
            .opacity(risen || reduceMotion ? 1 : 0)
            .offset(y: risen || reduceMotion ? 0 : 8)
        }
        .onAppear {
            guard !risen else { return }
            withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { risen = true }
        }
        // The web's polite `role="status"`: the no-results line is read out when it appears or
        // changes, at low priority, so it doesn't cut off VoiceOver's echo of the typing.
        .onChange(of: shown.isEmpty ? query : nil) { _, q in
            guard let q else { return }
            var line = AttributedString(noResults(q))
            line.accessibilitySpeechAnnouncementPriority = .low
            AccessibilityNotification.Announcement(line).post()
        }
    }
}

/// One interview (M-04): its title, then its length with a clock (and how many questions, for a
/// format), how it last went as a band ring once tried, and where its pass stands in words (Passed
/// in Progress green). The whole card opens its setup prefilled, so it needs no arrow.
private struct SuggestionRow: View {
    let item: MockSuggestions.Suggestion
    let result: MockHomeView.CardResult?

    @Environment(Router.self) private var router

    /// "5 min · 1 question" for a format, else the time (MockHome.tsx:93-95).
    private var time: String {
        guard let format = item.setup.format else { return item.time }
        let n = Mock.FORMATS[format]!.script.count
        return "\(item.time) · \(n) \(n == 1 ? "question" : "questions")"
    }

    private var spoken: String {
        [
            item.title,
            time,
            result?.last.map { "last: \(QuestionMeta.bandLabel($0))" },
            result?.pass,
        ]
        .compactMap { $0 }.joined(separator: ", ")
    }

    var body: some View {
        Button {
            CoachMode.openMockSetup(item.id, router: router)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: item.title)
                    .font(.custom(TextStyle.Weight.medium.postScriptName, size: 15, relativeTo: .subheadline))
                    .lineSpacing(15 * (1.4 - 1.21))
                    .foregroundStyle(.inkStrong)
                // `.interview-suggestion-meta`: 13 pt Muted, wrapping, 14 pt apart.
                Flow(spacing: 14, rowSpacing: 4) {
                    HStack(spacing: 6) {
                        MetaSymbol("lucide.clock", size: 14)
                        Text(verbatim: time)
                    }
                    if let last = result?.last {
                        ScoreDot(band: QuestionMeta.bandOf(last))
                    }
                    if let pass = result?.pass {
                        Text(verbatim: pass)
                            .fontWeight(result?.passed == true ? .medium : nil)
                            .foregroundStyle(result?.passed == true ? Color.progress : Color.muted)
                    }
                }
                .font(.custom(TextStyle.Weight.regular.postScriptName, size: 13, relativeTo: .footnote))
                .foregroundStyle(.muted)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // `.interview-suggestion`: Card fill, Card Border, 12 pt corners.
            .background(Color.card, in: .rect(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.cardBorder, lineWidth: 1) }
            .contentShape(.rect(cornerRadius: 12, style: .continuous))
        }
        // The system's press and focus effect, and (iPad) its pointer highlight for the web's hover.
        .buttonStyle(.borderless)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityAddTraits(.isButton)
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
