import SwiftUI

// The web's confirm dialogs that carry a "don't ask again" checkbox (index.html:748-763: Duplicate
// resume?, Delete this section?) as the design prototype's small sheet (design/Resume.dc.html
// `.rl-small`): title, line, the toggle, then Cancel and the action side by side. A sheet because
// a system alert can't hold a toggle. Half height, scrolling at large text sizes; on the page
// background with the web's flat buttons.

struct ResumeConfirmSheet: View {
    let title: String
    let message: String
    let toggle: String
    let confirm: String
    let destructive: Bool
    /// The action, with whether to skip the question next time.
    let onConfirm: (Bool) -> Void

    @State private var dontAsk = false
    @Environment(\.dismiss) private var dismiss

    init(
        _ title: String, message: String, toggle: String, confirm: String, destructive: Bool = false,
        onConfirm: @escaping (Bool) -> Void
    ) {
        self.title = title
        self.message = message
        self.toggle = toggle
        self.confirm = confirm
        self.destructive = destructive
        self.onConfirm = onConfirm
    }

    var body: some View {
        ScrollView {
            content
                .padding(.horizontal, 20)
                .padding(.top, 28)
                .padding(.bottom, 16)
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(.page)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.inter(.semibold, size: 22, relativeTo: .title2))
                .tracking(-0.44)
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.inter(.regular, size: 15, relativeTo: .body))
                .foregroundStyle(.cardBody)
                .padding(.top, 8)
            Toggle(toggle, isOn: $dontAsk)
                .font(.inter(.regular, size: 16, relativeTo: .body))
                .foregroundStyle(.ink)
                .tint(.brand)
                .frame(minHeight: 52)
                .overlay(alignment: .top) { Rectangle().fill(.cardBorder).frame(height: 1) }
                .overlay(alignment: .bottom) { Rectangle().fill(.cardBorder).frame(height: 1) }
                .padding(.top, 16)
            HStack(spacing: 10) {
                Button { dismiss() } label: { Text("Cancel").frame(maxWidth: .infinity) }
                    .pillButton(.secondary)
                    .keyboardShortcut(.cancelAction)
                if destructive {
                    // The web's `secondary danger`: the outline with the error ink.
                    Button(role: .destructive) { onConfirm(dontAsk) } label: { Text(confirm).frame(maxWidth: .infinity) }
                        .outlineButton(foreground: .weak)
                        .controlSize(.large)
                        .font(.inter(.regular, size: TextStyle.label.size, relativeTo: .footnote))
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button { onConfirm(dontAsk) } label: { Text(confirm).frame(maxWidth: .infinity) }
                        .pillButton(.primary)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.top, 20)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
