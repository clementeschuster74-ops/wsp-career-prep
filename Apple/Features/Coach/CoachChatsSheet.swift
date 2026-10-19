import SwiftUI

#if os(iOS)
// iPhone AI Coach's Chats (design bb5510e, "Chat-app header"; clemente, 2026-10-16, after ChatGPT's
// iOS app): the bar's leading Chats button opens this system sheet, where ChatGPT keeps its
// sidebar, so past chats are reachable from the Coach itself. Close, the title "Chats", the
// system search field ("Search chats"), New chat, then Pinned and History as the sidebar lists
// them (every row: chats, study sessions and mocks, newest first), each row the sidebar's own
// (`ChatListRow`, with Pin and Unpin on chats). iPad and Mac keep the system sidebar.

/// The bar's leading Chats button and its sheet.
struct CoachChatsButton: View {
    /// Opens a study session fresh: the shell's `openLesson`, as the sidebar's.
    let onOpenLesson: (String) -> Void

    @State private var shown = false

    var body: some View {
        Button { shown = true } label: {
            Label("Chats", icon: "lucide.messages-square")
        }
        .help("Chats")
        .sheet(isPresented: $shown) {
            CoachChatsSheet(onOpenLesson: onOpenLesson)
        }
    }
}

struct CoachChatsSheet: View {
    let onOpenLesson: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.shellNewConversation) private var newConversation
    @Environment(Router.self) private var router
    @Environment(CoachBridge.self) private var bridge
    @Environment(ProgressStore.self) private var progress
    @Environment(ChatStore.self) private var chatStore
    @Environment(\.content) private var content

    @State private var query = ""
    /// A chat just pinned or unpinned stays where it was until the sheet closes, as in the sidebar.
    @State private var kept: String?
    @FocusState private var focus: Sidebar.Focus?

    var body: some View {
        let lists = Self.filtered(currentLists, query)
        NavigationStack {
            List {
                if let newConversation {
                    Button {
                        dismiss()
                        newConversation()
                    } label: {
                        Label("New chat", icon: "lucide.message-square-plus")
                            .font(.inter(.regular, size: 14, relativeTo: .body))
                            .foregroundStyle(.ink)
                    }
                }
                if !lists.pinned.isEmpty {
                    SwiftUI.Section("Pinned") { rows(lists.pinned) }
                }
                if !lists.recents.isEmpty {
                    SwiftUI.Section("History") { rows(lists.recents) }
                }
            }
            .listStyle(.plain)
            .overlay {
                if lists.pinned.isEmpty && lists.recents.isEmpty {
                    if query.isEmpty {
                        // The sidebar's own empty line.
                        Text(Sidebar.Panel.history.empty)
                            .font(.inter(.regular, size: 13, relativeTo: .footnote))
                            .foregroundStyle(.cardBody)
                            .multilineTextAlignment(.center)
                            .padding(24)
                            .allowsHitTesting(false)
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search chats")
            .navigationTitle("Chats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                // The Coach bar leaves its profile here, as ChatGPT's sidebar holds the account.
                ProfileBarItem()
            }
        }
    }

    private var currentLists: (pinned: [Sidebar.Row], recents: [Sidebar.Row]) {
        let study = HistorySearch.studyHistory(progress.state, in: content).map {
            Sidebar.Row(kind: .study, itemId: $0.id, title: $0.title, at: $0.at)
        }
        let mocks = HistorySearch.mockHistory(progress.state).map {
            Sidebar.Row(kind: .mock, itemId: $0.id, title: $0.title, at: $0.at)
        }
        return Sidebar.lists(
            chats: Sidebar.chatRows(chatStore.chats), study: study, mocks: mocks, phone: false, kept: kept
        )
    }

    /// The rows whose title holds the search, ignoring case and diacritics; all of them when it's
    /// blank.
    nonisolated static func filtered(
        _ lists: (pinned: [Sidebar.Row], recents: [Sidebar.Row]), _ query: String
    ) -> (pinned: [Sidebar.Row], recents: [Sidebar.Row]) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return lists }
        let match = { (row: Sidebar.Row) in row.title.localizedStandardContains(q) }
        return (lists.pinned.filter(match), lists.recents.filter(match))
    }

    private func rows(_ rows: [Sidebar.Row]) -> some View {
        ForEach(rows) { row in
            let pin: (() -> Void)? = row.kind == .chat
                ? { kept = row.id; bridge.pinCoachChat(row.itemId, !row.pinned) }
                : nil
            ChatListRow(
                row: row,
                active: Sidebar.isActive(row, page: router.page, top: router.paths[.coach]?.last),
                open: {
                    dismiss()
                    Sidebar.open(row, router: router, bridge: bridge, openLesson: onOpenLesson)
                },
                pin: pin,
                focus: $focus,
                wraps: true
            )
        }
    }
}
#endif
