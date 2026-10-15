import SwiftUI

// Home's iPhone pieces (clemente's mockup; the spec's "Home and Explore"), each a web feature in the
// web's words: the role card ("Preparing for", the role and the Your level panel's level), the
// search's Recent (SearchDialog.tsx:111-125) as its three newest rows, and the profile button (the
// web's initials, ProfileMenu.tsx). ReportCardView places them on iPhone only; iPad and Mac keep the
// web's page, with the profile in the sidebar.
//
// Native touches: system sheets with the system close button; the role sheet at the medium detent.

/// The iPhone Home's decisions as plain values (HomeTests).
enum HomeRules {
    /// The search's Recent with nothing typed (study sessions, mock interviews and chats, newest
    /// first), its three newest; empty with no history.
    nonisolated static func recent(_ progress: Progress.State, _ chats: [CoachChats.Chat], in catalog: Catalog) -> [SearchResults.Row] {
        Array((SearchResults.groups("", progress, chats, in: catalog).first?.rows ?? []).prefix(3))
    }
}

/// "Preparing for" and the role on Bankers' Green, the level under it; it opens the role choice
/// (Profile and settings' own) in a sheet, which sets the role at once.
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
        Button {
            open = true
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Preparing for")
                        .textStyle(.label)
                    Text(verbatim: roles.role)
                        .textStyle(.title)
                    Text(verbatim: level)
                        .textStyle(.body)
                        .padding(.top, 4)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.body.weight(.semibold))
                    .accessibilityHidden(true)
            }
            // The web's text on Brand (`.interview-primary`: Page on Brand), 6.6:1 light, 12:1 dark.
            .foregroundStyle(.page)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(.brand, in: .rect(cornerRadius: 12))
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preparing for \(roles.role)")
        .accessibilityValue(level)
        .accessibilityAddTraits(.isButton)
        .sheet(isPresented: $open) {
            NavigationStack {
                Form { ProfileRoleChoice() }
                    .formStyle(.grouped)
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

/// The search's Recent, its three newest rows (Search's own rows, opening what they open there),
/// with "See all" opening the Search tab; with no history, the search's own empty copy.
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
                // The search's own empty copy (SR-10).
                let empty = SearchResults.empty("")
                VStack(alignment: .leading, spacing: 4) {
                    Text(empty.title)
                        .textStyle(.body)
                        .foregroundStyle(.ink)
                    Text(empty.detail)
                        .textStyle(.label)
                        .foregroundStyle(.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        SearchRowView(row: row, query: "", current: false, showsMeta: false) {
                            SearchResults.open(row.target, router: router, bridge: bridge) { id in
                                if let onOpenLesson { onOpenLesson(id) } else { router.open(.studySession(lesson: id)) }
                            }
                        }
                    }
                }
                // The rows' own 10 / 8 pt insets line their icons up with the card's other text.
                .padding(.horizontal, -10)
                .padding(.vertical, -8)
            }
        })
        .padding(.top, 32)
    }
}

/// The web's profile button: the initials, at Home's bar trailing edge on iPhone, opening Profile
/// and settings in a sheet (Explore's sections, styled as Explore).
struct HomeProfileButton: View {
    @Environment(RoleStore.self) private var roles
    @Environment(LearnerStore.self) private var learnerStore
    @State private var open = false

    var body: some View {
        let name = Student.studentName(learnerStore.learner.name)
        Button {
            open = true
        } label: {
            Label {
                Text(name)
            } icon: {
                ProfileAvatar(name: name)
            }
            .labelStyle(.iconOnly)
        }
        .accessibilityLabel("\(name), \(roles.role): profile and settings")
        .sheet(isPresented: $open) {
            NavigationStack {
                Form { ProfileSections() }
                    .formStyle(.grouped)
                    .scrollContentBackground(.hidden)
                    .background(.page)
                    .navigationTitle("Profile and settings")
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) { open = false }
                                .accessibilityLabel("Close profile")
                        }
                    }
            }
        }
    }
}
