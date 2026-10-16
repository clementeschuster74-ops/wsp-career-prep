import SwiftUI

// Home's iPhone pieces (clemente's mockup; the spec's "Home and Explore"), each a web feature in the
// web's words: the role line (the role and the Your level panel's level, under the greeting) and the
// search's Recent (SearchDialog.tsx:111-125) as its two newest rows. ReportCardView places them
// on iPhone only, as sections of the Home list, with the profile's initials in its bar
// (`ProfileBarItem`); iPad and Mac keep the web's page, with the profile in the sidebar.
//
// Native touches: list sections and rows; system sheets with the
// system close button; the role sheet at the medium detent.

/// The iPhone Home's decisions as plain values (HomeTests).
enum HomeRules {
    /// The search's Recent with nothing typed (study sessions, mock interviews and chats, newest
    /// first), its two newest, so This week stays whole on the first screen (design thread,
    /// 2026-10-16; See all opens the rest); empty with no history.
    nonisolated static func recent(_ progress: Progress.State, _ chats: [CoachChats.Chat], in catalog: Catalog) -> [SearchResults.Row] {
        Array((SearchResults.groups("", progress, chats, in: catalog).first?.rows ?? []).prefix(2))
    }
}

/// The role and its level under the greeting, with the web's chevron-down: one line of the Home
/// list's first row (the design thread's Home, 2026-10-16, replacing the "Preparing for" card). It
/// opens the role choice (Profile and settings' own) in a sheet, which sets the role at once.
struct RoleLine: View {
    /// The Your level panel's level for the role (`Readiness.Measure.level`).
    let level: String

    @Environment(RoleStore.self) private var roles
    @State private var open = false
    @ScaledMetric(relativeTo: .footnote) private var chevron: CGFloat = 14

    // Explicit: the private state would make the memberwise init file-private.
    init(level: String) {
        self.level = level
    }

    var body: some View {
        Button {
            open = true
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                // Wraps at large text as one leading block, never truncates: a button centres its
                // label's lines unless told otherwise (Mac AX5 shot on 25c54e3).
                Text(verbatim: "\(roles.role) · \(level)")
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                Image(icon: "lucide.chevron-down")
                    .font(.system(size: chevron, weight: .medium))
                    .foregroundStyle(.iconMuted)
            }
            .font(.inter(.medium, size: 13, relativeTo: .footnote))
            .foregroundStyle(.muted)
            // A real 44 pt target: a list hit-tests a row only inside its own bounds.
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Preparing for \(roles.role)")
        .accessibilityValue(level)
        .sheet(isPresented: $open) {
            NavigationStack {
                // The sheet's title is the section's heading, so the section has none.
                Form { ProfileRoleChoice(titled: false) }
                    .formStyle(.grouped)
                    .sensoryFeedback(.selection, trigger: roles.role)
                    .navigationTitle("Preparing for")
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) { open = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
    }
}

/// The search's Recent, its two newest rows (Search's own rows, opening what they open there),
/// with "See all" opening the Search tab; with no history, the search's own empty line. A section
/// of the Home list, each row a list row.
struct RecentActivity: View {
    /// The shell's `openLesson`, as the Search tab's; without one, the session's route opens.
    let onOpenLesson: ((String) -> Void)?

    @Environment(ProgressStore.self) private var progress
    @Environment(ChatStore.self) private var chatStore
    @Environment(Router.self) private var router
    @Environment(CoachBridge.self) private var bridge
    @Environment(\.content) private var content

    // Explicit: the private environment values would make the memberwise init file-private.
    init(onOpenLesson: ((String) -> Void)?) {
        self.onOpenLesson = onOpenLesson
    }

    var body: some View {
        let rows = HomeRules.recent(progress.state, chatStore.chats, in: content)
        Panel(title: "Recent", action: {
            if !rows.isEmpty {
                Button {
                    // ⌘K's way in: the shell selects the Search tab, empty, with its field focused.
                    router.searching = true
                } label: {
                    Text("See all")
                        .textStyle(.label)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .tint(.brand)
            }
        }, content: {
            if rows.isEmpty {
                // The search's own empty line (SR-10); its "Nothing to search yet" belongs to a
                // search field, not to Recent.
                Text(SearchResults.empty("").detail)
                    .textStyle(.body)
                    .foregroundStyle(.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                PanelRows(rows, id: \.id) { row in
                    SearchRowView(row: row, query: "", current: false, showsMeta: false) {
                        SearchResults.open(row.target, router: router, bridge: bridge) { id in
                            if let onOpenLesson { onOpenLesson(id) } else { router.open(.studySession(lesson: id)) }
                        }
                    }
                    // The row's own 10 pt inset, with these 10, lines its icon up with the list's text.
                    .listRowInsets(EdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10))
                }
            }
        })
    }
}
