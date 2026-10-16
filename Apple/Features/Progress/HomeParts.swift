import SwiftUI

// Home's iPhone pieces (clemente's mockup; the spec's "Home and Explore"), each a web feature in the
// web's words: the role card ("Preparing for", the role and the Your level panel's level) and the
// search's Recent (SearchDialog.tsx:111-125) as its three newest rows. ReportCardView places them
// on iPhone only, as sections of the Home list, with the profile's initials in its bar
// (`ProfileBarItem`); iPad and Mac keep the web's page, with the profile in the sidebar.
//
// Native touches: list sections and rows (the role card is one Settings-style row); system sheets with the
// system close button; the role sheet at the medium detent.

/// The iPhone Home's decisions as plain values (HomeTests).
enum HomeRules {
    /// The search's Recent with nothing typed (study sessions, mock interviews and chats, newest
    /// first), its three newest; empty with no history.
    nonisolated static func recent(_ progress: Progress.State, _ chats: [CoachChats.Chat], in catalog: Catalog) -> [SearchResults.Row] {
        Array((SearchResults.groups("", progress, chats, in: catalog).first?.rows ?? []).prefix(3))
    }
}

/// "Preparing for", then the role and its level on the right: one compact row of the Home list
/// (clemente, 2026-10-16, a compact top). It opens the role choice (Profile and settings' own) in a sheet,
/// which sets the role at once.
struct RoleCard: View {
    /// The Your level panel's level for the role (`Readiness.Measure.level`).
    let level: String

    @Environment(RoleStore.self) private var roles
    @State private var open = false

    // Explicit: the private state would make the memberwise init file-private.
    init(level: String) {
        self.level = level
    }

    var body: some View {
        SwiftUI.Section {
            // The list's own row button: the whole row is the target and highlights on a tap.
            Button {
                open = true
            } label: {
                // One compact row (clemente, 2026-10-16: the tall green card held the next step
                // below the fold): "Preparing for" and the role with its level, as a Settings row.
                HStack(spacing: 8) {
                    // Label over value at every length: LabeledContent puts a long role
                    // ("Investment Banking · Intern") under its label and a short one beside it, so
                    // the row changed shape with the role (Mac check on 9a59485).
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Preparing for")
                            .textStyle(.label)
                            .foregroundStyle(.muted)
                        Text(verbatim: "\(roles.role) · \(level)")
                            .textStyle(.body)
                            .foregroundStyle(.inkStrong)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // The row opens a sheet; the chevron says there is more, as a pushed row's does.
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.iconMuted)
                }
                .frame(minHeight: 44)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Preparing for \(roles.role)")
            .accessibilityValue(level)
            .accessibilityAddTraits(.isButton)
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
        .listRowBackground(Color.surface)
    }
}

/// The search's Recent, its three newest rows (Search's own rows, opening what they open there),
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
