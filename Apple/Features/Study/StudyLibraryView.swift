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
// Native touches: the system search field (its Cancel and Esc clear it); Filters is a system menu,
// Status a submenu with its choice checked, as the web's menu opens Status beside it.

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

    @State private var topic: String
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
                    count: { ShellRules.sessionCount($0, in: content) }
                )
                .padding(.top, 20)
                statusFilter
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

    /// The web's Filters (App.tsx:342-367, FilterControls.tsx:276-420): a system menu holding Status
    /// (its options beside it under "Filter by": In progress, Not started, Done; choosing the one on
    /// turns it off) and Clear all, with what's on as a chip that removes it.
    private var statusFilter: some View {
        HStack(spacing: 8) {
            Menu {
                Menu {
                    // One Toggle per status, not a Picker: a toggle fires when the one already on
                    // is chosen again, which turns it off (the web's `onToggle`).
                    SwiftUI.Section("Filter by") {
                        ForEach(SessionStatus.SESSION_STATUSES, id: \.id) { f in
                            Toggle(isOn: Binding(
                                get: { status == f.id },
                                set: { _ in status = ShellRules.toggled(status, f.id.rawValue) }
                            )) {
                                Label(f.label, systemImage: Self.symbol(f.id))
                            }
                        }
                    }
                } label: {
                    Label("Status", systemImage: Self.symbol(.inProgress))
                }
                Divider()
                Button("Clear all", role: .destructive) { status = nil }
                    .disabled(status == nil)
            } label: {
                Label("Filters", systemImage: "line.3.horizontal.decrease")
            }
            .menuStyle(.button)
            .pillButton(.secondary)
            .accessibilityLabel(status == nil ? "Filters" : "Filters (1 on)")
            if let on = SessionStatus.SESSION_STATUSES.first(where: { $0.id == status }) {
                Button {
                    status = nil
                } label: {
                    HStack(spacing: 6) {
                        Text(on.label)
                        Image(systemName: "xmark").imageScale(.small)
                    }
                }
                .pillButton(.secondary)
                .accessibilityLabel("Remove \(on.label)")
                .transition(.opacity)
            }
        }
        .motion(Motion.reveal, value: status)
    }

    /// Each status's mark, as the curriculum's rows draw it (StatusIcon).
    private static func symbol(_ status: SessionStatus.LessonStatus) -> String {
        switch status {
        case .inProgress: "circle.lefthalf.filled"
        case .notStarted: "circle"
        case .complete: "checkmark.circle.fill"
        }
    }
}
