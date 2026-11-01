import SwiftUI

// resume-builder/index.html's Chat history dialog (index.html:740-745, app.js `renderCoachHistory`,
// `deleteCoachConversation`) as a sheet with a system List: the open resume's chats, newest first,
// each opening its chat (the open one checked) with the web's Delete beside it, which asks first.
// The storage line shows when the chats can't be saved.

struct ResumeCoachHistorySheet: View {
    let coach: ResumeCoach

    @State private var deleting: ResumeCoach.Chat?
    @Environment(\.dismiss) private var dismiss

    init(coach: ResumeCoach) {
        self.coach = coach
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(coach.history) { chat in
                        row(chat)
                    }
                } footer: {
                    if let error = coach.storageError {
                        Text(error).foregroundStyle(Color.weak)
                    }
                }
                .listRowBackground(Color.card)
            }
            .font(.inter(.regular, size: 16, relativeTo: .body))
            .scrollContentBackground(.hidden)
            .background(.page)
            .navigationTitle("Chat history")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() } label: {
                        Label("Close chat history", icon: "lucide.x")
                    }
                    .labelStyle(.iconOnly)
                }
                .sharedBackgroundVisibility(.hidden)
            }
            .alert(
                "Delete chat?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                presenting: deleting
            ) { chat in
                Button("Delete chat", role: .destructive) { coach.deleteChat(chat.id) }
                Button("Cancel", role: .cancel) {}
            } message: { chat in
                let count = chat.messages.count
                let draft = chat.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : " and unsent draft"
                Text("Delete chat “\(chat.displayTitle)” and its \(count) message\(count == 1 ? "" : "s")\(draft)? This cannot be undone.")
            }
        }
    }

    private func row(_ chat: ResumeCoach.Chat) -> some View {
        let title = chat.displayTitle
        let open = chat.id == coach.activeChatID
        return HStack(spacing: 8) {
            Button {
                coach.select(chat.id)
                dismiss()
            } label: {
                HStack(spacing: 8) {
                    Text(verbatim: title)
                        .font(.inter(.regular, size: 16, relativeTo: .body))
                        .foregroundStyle(.ink)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: "checkmark")
                        .foregroundStyle(.ink)
                        .opacity(open ? 1 : 0)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .disabled(coach.busy)
            .accessibilityAddTraits(open ? .isSelected : [])
            Button { deleting = chat } label: {
                Label("Delete chat: \(title)", icon: "web.rb-menu-delete")
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.muted)
            .disabled(coach.busy && open)
        }
    }
}
