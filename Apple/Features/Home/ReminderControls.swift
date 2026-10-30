import SwiftUI

// The daily reminder's controls (native only), under the week in the Practice streak sheet: the
// switch and the time once it is on. Turning it on asks for notification permission
// the first time; if that is refused the switch stays off and a line says so, with a button to the
// system's notification settings. See DailyReminder.swift.

struct ReminderControls: View {
    private let settings = ReminderSettings.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Two rows of the streak sheet's grouped card (Row v2: Title 2, 60 pt, 16 pt in); the card
        // and its hairlines are the sheet's. The old one-line footnote is gone (Figma 02).
        VStack(alignment: .leading, spacing: 0) {
            Toggle(isOn: Binding(
                get: { settings.on },
                set: { wanted in
                    if wanted { Task { await settings.turnOn() } } else { settings.turnOff() }
                }
            )) {
                Text("Daily reminder").textStyle(.title)
            }
            .tint(.brand)
            .padding(.horizontal, Space.base)
            .frame(minHeight: 60)
            if settings.on {
                Rectangle().fill(Color.cardBorder).frame(height: 1).padding(.leading, Space.base)
                DatePicker(
                    selection: Binding(
                        get: { ReminderSettings.date(settings.minutes) },
                        set: { settings.minutes = Calendar.current.component(.hour, from: $0) * 60 + Calendar.current.component(.minute, from: $0) }
                    ),
                    displayedComponents: .hourAndMinute
                ) {
                    Text("Time").textStyle(.title)
                }
                .padding(.horizontal, Space.base)
                .frame(minHeight: 60)
            }
            ReminderDenied()
        }
        .foregroundStyle(.inkStrong)
        .animation(reduceMotion ? nil : Motion.disclosure, value: settings.on)
    }
}

/// "Notifications are off for Wall Street Prep." with the way to the system settings; there only
/// after turning the reminder on found them off.
struct ReminderDenied: View {
    private let settings = ReminderSettings.shared
    @Environment(\.openURL) private var openURL

    var body: some View {
        if settings.denied {
            VStack(alignment: .leading, spacing: 0) {
                Text("Notifications are off for Wall Street Prep.")
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                    .padding(.top, 8)
                Button("Open settings") {
                    if let url = Self.settingsURL { openURL(url) }
                }
                .textStyle(.calloutMedium)
                .foregroundStyle(Color.brand)
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(.rect)
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .accessibilityElement(children: .contain)
        }
    }

    /// The system's notification settings for the app (iPhone and iPad), or the Mac's pane.
    private static var settingsURL: URL? {
        #if os(iOS)
        URL(string: UIApplication.openNotificationSettingsURLString)
        #else
        URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
        #endif
    }
}
