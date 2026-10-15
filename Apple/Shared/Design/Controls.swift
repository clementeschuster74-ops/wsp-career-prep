import SwiftUI

extension View {
    /// The web's `<select>` as the system's (owner decision "native controls"): a menu picker, which
    /// is iOS 26's menu button with up-down chevrons in the app's tint and macOS 26's pop-up button,
    /// drawing its own hover and keyboard focus. The Picker's title names it for VoiceOver; it stays
    /// hidden because each page draws the web's words beside or above it. 44 pt tall on iPhone and
    /// iPad, the web's touch size; the Mac keeps the system's.
    func systemSelect() -> some View {
        pickerStyle(.menu)
            .labelsHidden()
            #if os(iOS)
            .frame(minHeight: 44)
            #endif
    }
}
