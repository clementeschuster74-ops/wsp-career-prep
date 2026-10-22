import SwiftUI

// The daily reminder's controls (native only), under the week in the Practice streak sheet: the
// switch, the time once it is on, and the footnote. Turning it on asks for notification permission
// the first time; if that is refused the switch stays off and a line says so, with a button to the
// system's notification settings. See DailyReminder.swift.

struct ReminderControls: View {
    private let settings = ReminderSettings.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 0) {
                Toggle("Daily reminder", isOn: Binding(
                    get: { settings.on },
                    set: { wanted in
                        if wanted { Task { await settings.turnOn() } } else { settings.turnOff() }
                    }
                ))
                .tint(.brand)
                .frame(minHeight: 52)
                if settings.on {
                    Divider().overlay(Color.cardBorder)
                    DatePicker(
                        "Time",
                        selection: Binding(
                            get: { ReminderSettings.date(settings.minutes) },
                            set: { settings.minutes = Calendar.current.component(.hour, from: $0) * 60 + Calendar.current.component(.minute, from: $0) }
                        ),
                        displayedComponents: .hourAndMinute
                    )
                    .frame(minHeight: 52)
                }
            }
            .font(.inter(.regular, size: 16, relativeTo: .body))
            .foregroundStyle(.inkStrong)
            .padding(.horizontal, 16)
            .background(Color.row, in: .rect(cornerRadius: 16))
            Text("One a day, only on days you haven’t practiced yet.")
                .font(.inter(.regular, size: 13, relativeTo: .footnote))
                .foregroundStyle(.cardBody)
                .padding(.horizontal, 16)
                .padding(.top, 8)
            ReminderDenied()
        }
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
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.cardBody)
                    .padding(.top, 8)
                Button("Open Settings") {
                    if let url = Self.settingsURL { openURL(url) }
                }
                .font(.inter(.medium, size: 13, relativeTo: .footnote))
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
