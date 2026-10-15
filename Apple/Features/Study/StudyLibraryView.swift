import SwiftUI

// The Study sessions library (src/App.tsx:299-388, /sessions): the overview (Pick up where you left
// off, For you, Finished) when nothing is searched or filtered, then All sessions with the search,
// the topic tabs and their counts, the Status filter and the sessions by section (S-09 to S-13).
// Pushed on the AI Coach stack from the start screen's "See all", Search and links.
//
// What moved and why: the web's breadcrumb and h1 ("Study / Study sessions") are the system
// navigation bar titled "Study sessions" (`coachBreadcrumb`; Apple's guidelines: the system back
// button and edge swipe at every depth). Moved here from Platform/AppShell.swift, unchanged.
// iPhone presentation, against the web at 375 px: one column in the web's order, 12 pt gutters.
// iPad and Mac: the 1,120 pt page column in the workspace gutter.

/// The Study sessions library (App.tsx:299-388): "Study sessions" as the bar title with the role
/// picker in the toolbar at regular width, the overview (only with no search and no Status filter), then All sessions: the
/// search, the topic tabs with counts, the Status filter and the sessions. The search, topic and
/// filter start from the route and then live on this screen (S-09, S-10, S-11); the window keeps
/// them as its saved place, so a relaunch reopens the library as it was left.
struct StudyLibraryView: View {
    /// The route this screen was pushed with: its search, topic and filter are remembered on it in
    /// place (`Router.replaceInPlace`), as the web keeps them in the address, without a rebuild.
    let route: Route
    let gutter: CGFloat
    let onOpenLesson: (String) -> Void

    @State private var topic: String
    @State private var status: SessionStatus.LessonStatus?
    @State private var query: String
    @FocusState private var searchFocused: Bool

    @Environment(\.content) private var content
    @Environment(Router.self) private var router
    @Environment(\.isRegularWidth) private var regular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(route: Route, topic: String?, status: String?, q: String, gutter: CGFloat, onOpenLesson: @escaping (String) -> Void) {
        self.route = route
        _topic = State(initialValue: ShellRules.libraryTopic(topic))
        _status = State(initialValue: status.flatMap(SessionStatus.LessonStatus.init(rawValue:)))
        _query = State(initialValue: q)
        self.gutter = gutter
        self.onOpenLesson = onOpenLesson
    }

    var body: some View {
        let searching = !Utils.trim(query).isEmpty
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !searching && status == nil {
                    SessionsOverview(onOpenLesson: onOpenLesson)
                }
                // 40 pt below the overview; at the top when it is hidden (the h1 is the bar's now).
                toolbar
                    .padding(.top, !searching && status == nil ? 40 : 0)
                ChapterTabs(
                    value: topic,
                    onChange: { topic = $0 },
                    count: { ShellRules.sessionCount($0, in: content) }
                )
                .padding(.top, 20)
                FilterMenu(
                    facets: [statusFacet],
                    chips: SessionStatus.SESSION_STATUSES.filter { $0.id == status }.map { f in
                        FilterControls.FilterChip(key: f.id.rawValue, label: f.label) { status = nil }
                    },
                    onToggle: { _, id in status = ShellRules.toggled(status, id) },
                    onClear: { status = nil }
                )
                .padding(.top, 16)
                SwiftUI.Group {
                    if searching {
                        SessionSearchResults(current: topic, query: query, status: status, onOpen: onOpenLesson)
                    } else {
                        CurriculumSections(
                            curriculum: Curriculum.sections(topic, in: content), status: status, onOpen: onOpenLesson)
                    }
                }
                .padding(.top, 12)
            }
            .frame(maxWidth: 1120, alignment: .leading)
            .padding(.horizontal, regular ? gutter : 12)
            .padding(.top, regular ? 24 : 8)
            .padding(.bottom, 64)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.page)
        // The web's breadcrumb and h1 as the bar ("Study sessions").
        .coachBreadcrumb(.study, current: "Study sessions")
        .onChange(of: ShellRules.LibraryPlace(topic: topic, status: status, q: query)) { _, place in
            router.replaceInPlace(route, with: .studyLibrary(topic: place.topic, status: place.status?.rawValue, q: place.q))
        }
    }

    /// "All sessions" with the search beside it (under it at phone width, and when both don't fit).
    private var toolbar: some View {
        SwiftUI.Group {
            if regular {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        heading
                        Spacer(minLength: 12)
                        search.frame(width: 340)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        heading
                        search
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    heading
                    search
                }
            }
        }
        .padding(.bottom, 8)
        .overlay(alignment: .bottom) {
            Rectangle().fill(.cardBorder).frame(height: 1)
        }
    }

    private var heading: some View {
        Text("All sessions")
            .font(.custom(TextStyle.Weight.semibold.postScriptName, size: 18, relativeTo: .title3))
            .tracking(-0.015 * 18)
            .foregroundStyle(.inkStrong)
            .accessibilityAddTraits(.isHeader)
    }

    /// The web's ListSearch: a magnifier, the field and, with text in it, Clear search. Escape
    /// clears it.
    private var search: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.searchIcon)
                .accessibilityHidden(true)
            TextField(
                "Search all sessions", text: $query,
                prompt: Text("Search all sessions").foregroundStyle(Color.searchPlaceholder)
            )
            .textFieldStyle(.plain)
            .font(.custom(TextStyle.Weight.regular.postScriptName, size: regular ? 13 : 16, relativeTo: .body))
            .foregroundStyle(.ink)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .submitLabel(.search)
            .focused($searchFocused)
            .accessibilityLabel("Search all sessions")
            .onKeyPress(.escape) {
                guard !query.isEmpty else { return .ignored }
                query = ""
                return .handled
            }
            .frame(maxWidth: .infinity, minHeight: Self.fieldHeight)
            if !query.isEmpty {
                Button {
                    query = ""
                    searchFocused = true
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.searchIcon)
                        .frame(width: 28, height: 28)
                        .frame(width: Self.clearSize, height: Self.clearSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, 4)
                .accessibilityLabel("Clear search")
                // The web's `enter-pop`; only a fade under Reduce Motion.
                .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : Motion.reveal, value: query.isEmpty)
        .padding(.leading, 10)
        .frame(maxWidth: .infinity, minHeight: Self.fieldHeight)
        .background(.surface, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.controlBorder))
        .overlay {
            // The web's focus ring on the field's box: a 2 pt Focus outline 3 pt out.
            if searchFocused {
                RoundedRectangle(cornerRadius: 13).strokeBorder(.focus, lineWidth: 2).padding(-5)
            }
        }
    }

    /// 38 px on the desktop web, with its 28 px Clear search; the 44 pt touch height (the web's
    /// coarse-pointer rule) on iPhone and iPad.
    #if os(macOS)
    private static let fieldHeight: CGFloat = 38
    private static let clearSize: CGFloat = 28
    #else
    private static let fieldHeight: CGFloat = 44
    private static let clearSize: CGFloat = 44
    #endif

    /// The Status facet (App.tsx:345-361): In progress, Not started (an empty ring), Done.
    private var statusFacet: FilterControls.Facet {
        FilterControls.Facet(
            key: "status",
            label: "Status",
            icon: AnyView(StatusIcon(status: .inProgress, size: 16)),
            options: SessionStatus.SESSION_STATUSES.map { f in
                FilterControls.FacetOption(
                    id: f.id.rawValue,
                    label: f.label,
                    icon: f.id == .notStarted
                        ? AnyView(Circle().strokeBorder(.status, lineWidth: 1.5).frame(width: 12, height: 12))
                        : AnyView(StatusIcon(status: f.id, size: 14))
                )
            },
            selected: status.map { [$0.rawValue] } ?? []
        )
    }
}
