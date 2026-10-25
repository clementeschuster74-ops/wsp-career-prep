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
    let id = UUID()
}

extension View {
    /// Shows `message` at the bottom for five seconds, then clears it.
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
                    Text(message.text)
                        .font(.inter(.medium, size: 14, relativeTo: .footnote))
                        .foregroundStyle(.page)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.inkStrong, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                        .transition(.opacity)
                        .accessibilityAddTraits(.isStaticText)
                        .task(id: message.id) {
                            AccessibilityNotification.Announcement(message.text).post()
                            try? await Task.sleep(for: .seconds(5))
                            if self.message?.id == message.id { self.message = nil }
                        }
                }
            }
            .motion(Motion.reveal, value: message)
    }
}
