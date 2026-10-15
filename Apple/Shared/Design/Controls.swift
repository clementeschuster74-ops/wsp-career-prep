import SwiftUI

extension View {
    /// The web's `<select>` as the system's (owner decision "native controls"): a menu picker, which
    /// is iOS 26's menu button with up-down chevrons in the app's tint and macOS 26's pop-up button,
    /// drawing its own hover and keyboard focus. The Picker's title names it for VoiceOver; it stays
    /// hidden because each page draws the web's words beside or above it. On iPhone and iPad the
    /// large control size makes the menu button itself the web's 44 pt touch size (a frame around it
    /// only padded the layout, break-it round 1); the frame keeps the row 44 pt tall. The Mac keeps
    /// the system's size.
    func systemSelect() -> some View {
        pickerStyle(.menu)
            .labelsHidden()
            #if os(iOS)
            .controlSize(.large)
            .frame(minHeight: 44)
            #endif
    }
}
