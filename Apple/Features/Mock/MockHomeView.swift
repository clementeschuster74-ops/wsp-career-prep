import SwiftUI

// All interviews (src/components/mock/MockHome.tsx; FEATURES M-01, M-03, M-04, M-05): every
// interview for the role (/mock-interviews), reached from Sessions' "Browse all interviews":
// suggested ones from the student's record first, then the role's catalog, with a search. Picking
// one opens the setup prefilled (`CoachMode.openMockSetup(id)`).
//
// Look, the 2026-10-29 redesign (Figma 60): the interviews are one grouped list. Its rows sit on a
// Card group (20 pt corners, a hairline) with hairlines inset to the text between them: a clock
// glyph, the title (Title 2), one Callout line (its time, how many questions, how it last went and
// where its pass stands) and a chevron. The system's press and pointer highlight stand in for the
// web's hover. The list rises in once (`enter-rise`), not at all with Reduce Motion.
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
// - iPad and Mac: the same grouped list, in a column at most 820 pt wide (the web's two columns of
//   cards went with the cards).
// - iPhone: the grouped list at the 20 pt gutter.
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

    /// The page gutter: 20 pt on phones, clamp(28px, 3.5vw, 64px) wider.
    private var gutter: CGFloat { regular ? min(64, max(28, width * 0.035)) : Space.gutter }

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
                InterviewCatalog(all: all, results: results(all, role: role), query: query)
                    .padding(.top, Space.base)
            }
            .frame(maxWidth: 820, alignment: .leading)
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

/// The interviews that match the search, as one grouped list.
private struct InterviewCatalog: View {
    let all: [MockSuggestions.Suggestion]
    /// How each interview last went, by id.
    let results: [String: MockHomeView.CardResult]
    /// The search field's text, as typed.
    let query: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var risen = false

    /// The web's filter: title and detail, lowercased, containing the trimmed, lowercased query.
    private var shown: [MockSuggestions.Suggestion] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter { "\($0.title) \($0.detail)".lowercased().contains(q) }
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
                    // `.interview-no-results`: a plain Callout line in the list's place.
                    Text(noResults(query))
                        .textStyle(.callout)
                        .foregroundStyle(.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, Space.loose)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { i, item in
                            if i > 0 {
                                // Inset to the text: the glyph's column and its gap.
                                Rectangle().fill(Color.cardBorder).frame(height: 1)
                                    .padding(.leading, SuggestionRow.inset)
                                    .accessibilityHidden(true)
                            }
                            SuggestionRow(item: item, result: results[item.id])
                        }
                    }
                    .background(Color.card, in: .rect(cornerRadius: Corner.card, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(Color.cardBorder, lineWidth: 1) }
                    .clipShape(.rect(cornerRadius: Corner.card, style: .continuous))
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

/// One interview (M-04): a clock, its title, then one Callout line with its length (and how many
/// questions, for a format), how it last went as a band ring once tried, and where its pass stands
/// in words (Passed in Progress green), and a chevron. The whole row opens its setup prefilled.
private struct SuggestionRow: View {
    let item: MockSuggestions.Suggestion
    let result: MockHomeView.CardResult?

    @Environment(Router.self) private var router

    /// Where the text starts: the row's padding, the 22 pt glyph and its gap (16).
    static let inset: CGFloat = Space.base + 22 + Space.base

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
            HStack(alignment: .firstTextBaseline, spacing: Space.base) {
                Image(icon: "lucide.clock")
                    .font(.system(size: 22))
                    .foregroundStyle(.muted)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: item.title)
                        .textStyle(.title)
                        .foregroundStyle(.inkStrong)
                    Flow(spacing: Space.snug, rowSpacing: 2) {
                        Text(verbatim: time)
                        if let last = result?.last {
                            ScoreDot(band: QuestionMeta.bandOf(last))
                        }
                        if let pass = result?.pass {
                            Text(verbatim: pass)
                                .fontWeight(result?.passed == true ? .medium : nil)
                                .foregroundStyle(result?.passed == true ? Color.progress : Color.muted)
                        }
                    }
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.muted)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, Space.base)
            .padding(.horizontal, Space.base)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .contentShape(.rect)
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
