import SwiftUI

// The web's not-connected page for a module that runs in the workspace
// (src/components/coach/CoachWorkspace.tsx:108-160, the same shape as ResumeBuilder.tsx:145-200):
// the module's mark, "{title} is not connected" as the page heading (24 pt), the copy, any message
// held for the Coach in a scrolling quote, Reconnect, and the link that opens the full local
// workspace. One layout for every such page (senior review a097c6d 2): the Chat, a study session
// and the drill's study step show the Coach's (`CoachNotConnected`).
//
// Also `FailedReplyRow`: the end of a Coach reply that didn't complete, with Retry response.
//
// Native touches: the system's empty-state layout (`EmptyState`, `ContentUnavailableView`);
// Reconnect is the system's prominent capsule (`pillButton`, the web's 44 px on iPhone and iPad);
// the link is the system `Link`, which opens the page in the browser; the heading is read out when
// the state shows, and a reply's end when the turn ends (the web's `role="status"`).

/// A module that isn't connected: its mark, title and copy, a held message, Reconnect, and the
/// workspace link when there is one. Centered, scrolling when it doesn't fit (AX5, a long message).
struct NotConnectedState<Icon: View>: View {
    let title: String
    let message: String
    /// A message held for the Coach until it reconnects (the web's `request.kind === 'ask'`).
    let held: String?
    /// The web's recovery link, opened in the browser; nil without a gateway address.
    let link: (label: String, url: URL)?
    let onReconnect: () -> Void
    let icon: Icon

    @Environment(\.isRegularWidth) private var regular
    /// The held message's height, for its box.
    @State private var heldHeight: CGFloat = 0

    init(
        _ title: String,
        message: String,
        held: String? = nil,
        link: (label: String, url: URL)? = nil,
        onReconnect: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon
    ) {
        self.title = title
        self.message = message
        self.held = held
        self.link = link
        self.onReconnect = onReconnect
        self.icon = icon()
    }

    var body: some View {
        EmptyState(title, message: message, titleStyle: .page) {
            icon
        } detail: {
            if let held {
                quote(held)
            }
        } actions: {
            // The web's `gap-4` between Reconnect and the link.
            VStack(spacing: 16) {
                Button(action: onReconnect) {
                    // The web's RefreshCw.
                    Label {
                        Text("Reconnect")
                    } icon: {
                        Image(icon: "lucide.refresh-cw")
                    }
                    .font(.inter(.medium, size: 14, relativeTo: .body))
                }
                .pillButton(.primary)
                if let link {
                    // `inline-flex min-h-11 items-center text-sm text-ink underline`.
                    Link(destination: link.url) {
                        Text(link.label)
                            .underline()
                            .font(.inter(.regular, size: 14, relativeTo: .body))
                            .foregroundStyle(.ink)
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                    }
                }
            }
        }
        // The web's `px-10`.
        .padding(.horizontal, regular ? 40 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { AccessibilityNotification.Announcement(title).post() }
    }

    /// The web's `max-h-40` blockquote: as tall as the text, scrolling past 160 pt.
    private func quote(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Not sent yet. It goes to the Coach when it reconnects:")
                .foregroundStyle(.muted)
            ScrollView {
                Text(text)
                    .foregroundStyle(.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(12)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heldHeight = $0 }
            }
            .frame(height: min(heldHeight, 160))
            .scrollBounceBehavior(.basedOnSize)
            .background(.surface, in: .rect(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.cardBorder, lineWidth: 1) }
        }
        .font(.inter(.regular, size: 14, relativeTo: .body))
        .multilineTextAlignment(.leading)
        .frame(maxWidth: 448, alignment: .leading)
    }
}

/// The Coach's not-connected state (CoachWorkspace.tsx:108-160): the Coach mark, "Coach is not
/// connected", the copy for this device, the held message, Reconnect, and "Open the full local
/// workspace" on the Coach's page when a gateway address is set.
struct CoachNotConnected: View {
    let held: String?
    let onReconnect: () -> Void

    @Environment(\.isRegularWidth) private var regular

    /// Explicit, because the private environment value above would make the memberwise init
    /// file-private.
    init(held: String?, onReconnect: @escaping () -> Void) {
        self.held = held
        self.onReconnect = onReconnect
    }

    var body: some View {
        let gateway = GatewaySettings.baseURL
        NotConnectedState(
            "Coach is not connected",
            message: Self.copy(gateway: gateway != nil, place: GatewaySettings.place(regularWidth: regular)),
            held: held,
            link: gateway
                .flatMap { GatewaySettings.workspacePage($0, hash: "coach") }
                .map { (label: "Open the full local workspace", url: $0) },
            onReconnect: onReconnect
        ) {
            CoachMark(size: 48).foregroundStyle(.ink)
        }
    }

    /// The Mac with a gateway uses the web's line, since the workspace runs on it. Elsewhere, and
    /// on a Mac with no address yet, the student starts the workspace on their computer and sets
    /// its address in `place` (GatewaySettings.place).
    nonisolated static func copy(gateway: Bool, place: String, mac: Bool = GatewaySettings.isMac) -> String {
        if mac, gateway {
            return "Open “Start WSP Workspace.command” in the interview folder, then reconnect. Your saved work stays on this computer."
        }
        return gateway
            ? "The gateway didn’t answer. Check that the Wall Street Prep workspace is running, then reconnect. Your saved work stays on this device."
            : "Start the Wall Street Prep workspace on your computer and set its address \(place), then reconnect. Your saved work stays on this device."
    }
}

extension GatewaySettings {
    /// The web app's page at `hash` on the gateway (`${origin}/WSP%20Interview%20Prep.html#/${view}`),
    /// for "Open the full local workspace".
    static func workspacePage(_ gateway: URL, hash: String) -> URL? {
        URL(string: "\(gateway.absoluteString)/WSP%20Interview%20Prep.html#/\(hash)")
    }
}

/// How a Coach reply ended when it didn't complete: "Response stopped" when the student stopped
/// it, else the failure's message, then Retry response when trying again can help. The screen
/// reads the end out when the turn ends (`announce`), not when the row scrolls back into view.
struct FailedReplyRow: View {
    /// The failure's message; nil for a reply the student stopped.
    let failure: String?
    let onRetry: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let failure {
                Label(failure, systemImage: "exclamationmark.circle")
                    .textStyle(.label)
                    .foregroundStyle(.ink)
            } else {
                Text("Response stopped")
                    .textStyle(.label)
                    .foregroundStyle(.muted)
            }
            if let onRetry {
                Button(action: onRetry) {
                    Label("Retry response", systemImage: "arrow.clockwise")
                }
                .pillButton(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    /// Reads out how a turn just ended, as the web's live region does.
    static func announce(failure: String?) {
        AccessibilityNotification.Announcement(failure ?? "Response stopped").post()
    }
}

#Preview("Coach not connected") {
    CoachNotConnected(held: "Walk me through a DCF.") {}
        .background(.page)
}

#Preview("Reply ends") {
    VStack(spacing: 24) {
        FailedReplyRow(failure: nil, onRetry: {})
        FailedReplyRow(failure: CoachAPI.Failure.other.message, onRetry: {})
    }
    .padding(24)
    .background(.page)
}
