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

/// The redesign's close control for sheets (Figma "Close button"): a quiet 30 pt circle in Row
/// (Tab in dark) with a 12 pt bold xmark in Muted, inside a 44 pt hit area. It replaces the
/// system's glass X; VoiceOver reads "Close".
struct CloseCircle: View {
    var label = "Close"
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.muted)
                .frame(width: 30, height: 30)
                .background(scheme == .dark ? Color.tab : Color.row, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .keyboardShortcut(.cancelAction)
    }
}

/// A sheet's close in its toolbar: the close circle at the trailing edge, with no glass behind it.
/// Use it in place of `Button(role: .close)`; sheets that save something keep Cancel and Save.
struct SheetClose: ToolbarContent {
    var label = "Close"
    let action: () -> Void

    var body: some ToolbarContent {
        #if os(iOS)
        ToolbarItem(placement: .topBarTrailing) { CloseCircle(label: label, action: action) }
            .sharedBackgroundVisibility(.hidden)
        #else
        ToolbarItem(placement: .cancellationAction) { Button(role: .close, action: action).accessibilityLabel(label) }
        #endif
    }
}
