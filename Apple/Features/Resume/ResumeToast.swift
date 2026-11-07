import SwiftUI

// resume-builder/app/app.js `toast` and the library's status line (`setStatus`): a short message
// after an action ("Default resume updated.", "Resume deleted.", "Bullet copied."), shown for the
// web's 5 s. Custom view: SwiftUI has no toast. It is a flat pill above the bottom edge (the tab
// bar or the home indicator), announced to VoiceOver as it shows, the web's role="status"; it is
// the prototype's Ink Strong pill (design/Resume.dc.html `.rl-toast`), errors included, since the
// message says what went wrong. It fades in place with the app's reveal motion (none with Reduce
// Motion).

/// A message for `resumeToast(_:)`; a new one with the same text shows again.
struct ResumeToastMessage: Equatable {
    let text: String
    /// A button after the words ("Bullet replaced · Undo"), shown for eight seconds, as the web's
    /// Rewrite with AI toast.
    var action: Action?
    let id = UUID()

    struct Action {
        let label: String
        let run: @MainActor () -> Void
    }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}

extension View {
    /// Shows `message` at the bottom for five seconds (eight with an action), then clears it.
    func resumeToast(_ message: Binding<ResumeToastMessage?>) -> some View {
        modifier(ResumeToast(message: message))
    }
}

private struct ResumeToast: ViewModifier {
    @Binding var message: ResumeToastMessage?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let message {
                    HStack(spacing: 12) {
                        Text(message.text)
                            .multilineTextAlignment(.center)
                        if let action = message.action {
                            Button(action.label) {
                                self.message = nil
                                action.run()
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.page)
                            .fontWeight(.semibold)
                            .frame(minHeight: 44)
                        }
                    }
                    .font(.inter(.medium, size: 14, relativeTo: .footnote))
                    .foregroundStyle(.page)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.inkStrong, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                    .transition(.opacity)
                    .accessibilityElement(children: .contain)
                    .task(id: message.id) {
                        AccessibilityNotification.Announcement(message.text).post()
                        try? await Task.sleep(for: .seconds(message.action == nil ? 5 : 8))
                        if self.message?.id == message.id { self.message = nil }
                    }
                }
            }
            .motion(Motion.reveal, value: message)
    }
}
