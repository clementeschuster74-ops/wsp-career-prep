import SwiftUI

extension View {
    /// The web's `<select>` as the system's (owner decision "native controls"), applied to a
    /// Picker. On the Mac it is the menu picker, macOS 26's pop-up button. On iPhone and iPad the
    /// menu picker's button stays under the web's 44 pt touch size whatever its control size
    /// (34.3 pt measured, break-it run 3, P-63), so there the Picker sits inline in a system `Menu`
    /// whose label is the current `value` with the web select's Lucide chevron-down, in the app's
    /// tint, laid out to 44 pt: the same menu with its checkmark, a full-height target. `title`
    /// names it for VoiceOver; the Picker's title stays hidden because each page draws the web's
    /// words beside or above it.
    ///
    ///     Picker("Topic", selection: $topic) { ... }.systemSelect("Topic", value: topic)
    @ViewBuilder func systemSelect(_ title: String, value: String) -> some View {
        #if os(iOS)
        Menu {
            pickerStyle(.inline).labelsHidden()
        } label: {
            // A value that wraps at large text sizes reads flush left, the chevron on its first
            // line: a Menu's label centres its lines otherwise.
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: value)
                    .multilineTextAlignment(.leading)
                Image(icon: "lucide.chevron-down")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(.tint)
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .accessibilityLabel(title)
        .accessibilityValue(value)
        #else
        pickerStyle(.menu).labelsHidden()
        #endif
    }
}
