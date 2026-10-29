import SwiftUI

// The Study sessions library (src/App.tsx:299-388, /sessions): the overview (Pick up where you left
// off, For you, Finished) when nothing is searched or filtered, then All sessions with the search,
// the topic tabs and their counts, the Status filter and the sessions by section (S-09 to S-13).
// Pushed on the AI Coach stack from the start screen's "See all", Search and links.
//
// What moved and why: the web's breadcrumb and h1 ("Study / Study sessions") are the system
// navigation bar titled "Study sessions" (`coachBreadcrumb`; Apple's guidelines: the system back
// button and edge swipe at every depth). The web's search beside "All sessions" is the system
// search field: pinned under the bar on iPhone and iPad, so it's reachable without scrolling past
// the overview, and in the toolbar on the Mac (native spec, Study sessions).
// iPhone presentation, against the web at 375 px: one column in the web's order, 12 pt gutters.
// iPad and Mac: the 1,120 pt page column in the workspace gutter.
// Native touches: the system search field (its Cancel and Esc clear it); Filters is the Question
// Bank's (`FilterMenu`, as on the web): a popover on iPad and Mac, a sheet with detents on iPhone,
// with Status's options checked.

/// The Study sessions library (App.tsx:299-388): "Study sessions" as the bar title, the overview
/// (only with no search and no Status filter), then All sessions: the topic tabs with counts, the
/// Status filter and the sessions, with the search in the bar. The search, topic and
/// filter start from the route and then live on this screen (S-09, S-10, S-11); the window keeps
/// them as its saved place, so a relaunch reopens the library as it was left.
struct StudyLibraryView: View {
    /// The route this screen was pushed with: its search, topic and filter are remembered on it in
    /// place (`Router.replaceInPlace`), as the web keeps them in the address, without a rebuild.
    let route: Route
    let gutter: CGFloat
    let onOpenLesson: (String) -> Void

    /// The topic, or nil for All (every topic with sessions, each under its name).
    @State private var topic: String?
    @State private var status: SessionStatus.LessonStatus?
    @State private var query: String

    @Environment(\.content) private var content
    @Environment(Router.self) private var router
    @Environment(\.isRegularWidth) private var regular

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
                heading
                    .padding(.top, !searching && status == nil ? 40 : 0)
                ChapterTabs(
                    value: topic,
                    onChange: { topic = $0 },
                    all: .init(
                        label: "All",
                        count: content.chapters.reduce(0) { $0 + ShellRules.sessionCount($1.name, in: content) },
                        onSelect: { topic = nil }),
                    count: { ShellRules.sessionCount($0, in: content) }
                )
                .padding(.top, 20)
                statusFilter
                    .padding(.top, 16)
                SwiftUI.Group {
                    // A search, or All: every topic with any, each under its name.
                    if let topic, !searching {
                        CurriculumSections(
                            curriculum: Curriculum.sections(topic, in: content), status: status, onOpen: onOpenLesson)
                    } else {
                        SessionSearchResults(current: topic, query: query, status: status, onOpen: onOpenLesson)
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
        // The web's ListSearch as the system search field, under the bar on iOS.
        .searchable(text: $query, placement: Self.searchPlacement, prompt: "Search all sessions")
        // The web's breadcrumb and h1 as the bar ("Study sessions").
        .coachBreadcrumb(.study, current: "Study sessions")
        .onChange(of: ShellRules.LibraryPlace(topic: topic, status: status, q: query)) { _, place in
            router.replaceInPlace(route, with: .studyLibrary(topic: place.topic, status: place.status?.rawValue, q: place.q))
        }
    }

    #if os(iOS)
    private static let searchPlacement = SearchFieldPlacement.navigationBarDrawer(displayMode: .always)
    #else
    private static let searchPlacement = SearchFieldPlacement.automatic
    #endif

    /// "All sessions" over the web's hairline.
    private var heading: some View {
        Text("All sessions")
            .font(.inter(.semibold, size: 18, relativeTo: .title3))
            .tracking(-0.015 * 18)
            .foregroundStyle(.inkStrong)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 8)
            .overlay(alignment: .bottom) {
                Rectangle().fill(.cardBorder).frame(height: 1)
            }
    }

    /// The web's Filters (App.tsx:342-367): the Question Bank's Filters (`FilterMenu`) with one
    /// facet, Status (In progress, Not started, Done; choosing the one on turns it off), and what's
    /// on as a chip that removes it.
    private var statusFilter: some View {
        FilterMenu(
            facets: [FilterControls.Facet(
                key: "status",
                label: "Status",
                icon: AnyView(StatusIcon(status: .inProgress, size: 16)),
                options: SessionStatus.SESSION_STATUSES.map { f in
                    FilterControls.FacetOption(id: f.id.rawValue, label: f.label, icon: AnyView(Self.mark(f.id)))
                },
                selected: status.map { [$0.rawValue] } ?? []
            )],
            chips: SessionStatus.SESSION_STATUSES.filter { $0.id == status }.map { f in
                FilterControls.FilterChip(key: f.id.rawValue, label: f.label, remove: { status = nil })
            },
            onToggle: { _, id in status = ShellRules.toggled(status, id) },
            onClear: { status = nil }
        )
    }

    /// Each status's mark in the list, as the web draws it: the curriculum's mark at 14 pt, and for
    /// Not started the system circle in the status colour. The row's label already names it.
    @ViewBuilder private static func mark(_ status: SessionStatus.LessonStatus) -> some View {
        SwiftUI.Group {
            if status == .notStarted {
                Image(systemName: "circle").font(.system(size: 12)).foregroundStyle(.status)
            } else {
                StatusIcon(status: status, size: 14)
            }
        }
        .accessibilityHidden(true)
    }
}
