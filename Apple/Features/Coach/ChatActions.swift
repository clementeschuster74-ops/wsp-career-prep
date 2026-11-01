import SwiftUI

// A chat's actions, as the web Coach's history menu has them (the bundle's `coach.history.*`:
// Pin chat / Unpin chat, Share, Rename, Delete with its "Delete this chat?" check) and as ChatGPT's
// chat "…" menu lays them out: in the iPhone drawer's rows and the Chat's bar on every width.
// Archive waits: the web restores an archived chat from its own search, which the app's Search
// doesn't list yet, so an archived chat would have no way back.

/// The chat an action is about.
struct ChatTarget: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
}

/// Shared by the Coach start screen on iPhone, iPad and Mac, not just the iPhone drawer.
struct TemporaryChatItem: ToolbarContent {
    let on: Bool
    let toggle: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button(action: toggle) {
                Image(icon: on ? "lucide.message-circle-check" : "lucide.message-circle-dashed")
                    .foregroundStyle(.inkStrong)
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel("Temporary chat")
            .accessibilityValue(on ? "On" : "Off")
            .help(on ? "Turn off temporary chat" : "Temporary chat: not saved to your history")
        }
        .sharedBackgroundVisibility(.hidden)
    }
}

/// A chat's "…" (the iPhone drawer's rows, the Chat's bar): the web's panel on iPhone and iPad (owner
/// 2026-10-31: no Liquid Glass), Share through the system's share sheet; the Mac keeps its menu.
struct ChatActionMenu<Label: View>: View {
    /// What VoiceOver calls the button.
    let title: String
    let chat: ChatTarget
    var pin: (pinned: Bool, toggle: () -> Void)?
    @Binding var renaming: ChatTarget?
    @Binding var deleting: ChatTarget?
    @ViewBuilder let label: () -> Label

    @Environment(ChatStore.self) private var chats

    var body: some View {
        #if os(iOS)
        ActionMenu(title: title, items: items, label: label)
        #else
        Menu {
            ChatActionItems(chat: chat, pin: pin, renaming: $renaming, deleting: $deleting)
        } label: {
            label()
        }
        .menuIndicator(.hidden)
        .accessibilityLabel(title)
        #endif
    }

    #if os(iOS)
    /// `ChatActionItems`' rows, Delete in red under a hairline.
    private var items: [ActionMenuItem] {
        var items: [ActionMenuItem] = []
        if let pin {
            items.append(ActionMenuItem(label: pin.pinned ? "Unpin chat" : "Pin chat", icon: pin.pinned ? "lucide.pin-off" : "lucide.pin",
                                        action: pin.toggle))
        }
        if chats.thread(chat.id) != nil {
            let id = chat.id
            items.append(ActionMenuItem(label: "Share", icon: "web.share") {
                guard let thread = chats.thread(id) else { return }
                ShareSheet.present(ChatActionItems.transcript(thread.messages, inherited: thread.branchOrigin?.inheritedMessageCount))
            })
        }
        items.append(ActionMenuItem(label: "Rename", icon: "lucide.pencil") { renaming = chat })
        items.append(ActionMenuItem(label: "Delete", icon: "lucide.trash", destructive: true, startsGroup: true) { deleting = chat })
        return items
    }
    #endif
}

#if os(iOS)
/// The system's share sheet for some text, from the screen in front: the web's panel can't hold a
/// ShareLink.
@MainActor enum ShareSheet {
    static func present(_ text: String) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard var top = scene?.keyWindow?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = top.view
            popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        top.present(sheet, animated: true)
    }
}
#endif

/// The menu's items. `pin` is nil where the row already shows its own pin button.
struct ChatActionItems: View {
    let chat: ChatTarget
    var pin: (pinned: Bool, toggle: () -> Void)?
    @Binding var renaming: ChatTarget?
    @Binding var deleting: ChatTarget?

    @Environment(ChatStore.self) private var chats

    var body: some View {
        if let pin {
            Button(action: pin.toggle) {
                Label(pin.pinned ? "Unpin chat" : "Pin chat", icon: pin.pinned ? "lucide.pin-off" : "lucide.pin")
            }
        }
        if let thread = chats.thread(chat.id) {
            ShareLink(item: Self.transcript(thread.messages, inherited: thread.branchOrigin?.inheritedMessageCount),
                      subject: Text(chat.title)) {
                Label("Share", icon: "web.share")
            }
        }
        Button { renaming = chat } label: { Label("Rename", icon: "lucide.pencil") }
        Button(role: .destructive) { deleting = chat } label: { Label("Delete", icon: "lucide.trash") }
    }

    /// The conversation as the web shares it: each turn's newest version, "You:" and "Wall Street
    /// Prep Coach:" before the words, files left out, replies as plain text.
    nonisolated static func transcript(_ messages: [CoachChats.Message], inherited: Int? = nil) -> String {
        ChatModel.latestVersions(messages, inherited: inherited).map { message in
            switch message.role {
            case .user: "You: \(CoachAPI.split(message.content).message)"
            case .assistant: "Wall Street Prep Coach: \(MessageRow.plain(message.content))"
            }
        }
        .joined(separator: "\n\n")
    }

    /// The title Rename saves: trimmed, or nil for a blank one, which keeps the saved title.
    nonisolated static func renamed(_ title: String) -> String? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

extension View {
    /// Rename's field and Delete's check for `ChatActionItems`, once per screen that shows them.
    func chatActionDialogs(renaming: Binding<ChatTarget?>, deleting: Binding<ChatTarget?>) -> some View {
        modifier(ChatActionDialogs(renaming: renaming, deleting: deleting))
    }
}

private struct ChatActionDialogs: ViewModifier {
    @Binding var renaming: ChatTarget?
    @Binding var deleting: ChatTarget?
    @State private var title = ""

    @Environment(ChatStore.self) private var chats
    @Environment(ChatModel.self) private var model
    @Environment(Router.self) private var router

    func body(content: Content) -> some View {
        content
            .alert("Rename chat", isPresented: shown($renaming), presenting: renaming) { chat in
                TextField("Chat title", text: $title)
                Button("Save") { save(chat) }
                Button("Cancel", role: .cancel) {}
            }
            .onChange(of: renaming) { _, chat in title = chat?.title ?? "" }
            .alert("Delete this chat?", isPresented: shown($deleting), presenting: deleting) { chat in
                Button("Delete chat", role: .destructive) { delete(chat) }
                Button("Keep chat", role: .cancel) {}
            } message: { _ in
                Text("This permanently removes it from this device.")
            }
    }

    private func shown(_ target: Binding<ChatTarget?>) -> Binding<Bool> {
        Binding { target.wrappedValue != nil } set: { if !$0 { target.wrappedValue = nil } }
    }

    /// A blank title keeps the one saved, as the web's rename does.
    private func save(_ chat: ChatTarget) {
        guard let next = ChatActionItems.renamed(title) else { return }
        chats.update(chat.id) { $0.title = next }
    }

    /// Deleting the open chat leaves an empty one in its place, as ChatGPT does.
    private func delete(_ chat: ChatTarget) {
        if model.threadId == chat.id {
            model.newChat()
            if case .chat = router.paths[.coach]?.last { CoachMode.inPlace { CoachMode.goToStart(router) } }
        }
        chats.delete(chat.id)
        AccessibilityNotification.Announcement("Chat deleted").post()
    }
}
