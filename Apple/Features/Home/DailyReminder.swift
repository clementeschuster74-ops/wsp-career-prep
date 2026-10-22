import Foundation
import Observation
import UserNotifications

// The daily reminder (native only; the web has no reminders). Local notifications, no server: one a
// day, at the student's time, only on days they haven't practiced yet. It pauses after three days
// without practice and comes back when they practice. The fire dates and the words are pure
// functions of the practice days (`Activity.practiceDays`), the time and "now"; `reschedule`
// replaces the pending ones whenever practice, the settings or the day change (StreakMoments.swift
// calls it). Nothing asks for permission until the student turns the reminder on.

enum DailyReminder {
    /// Seven in the evening, in minutes after midnight.
    static let defaultMinutes = 19 * 60

    /// How many days after the last practice a reminder still comes. With practice today, that is
    /// also the most it plans ahead, so there are never more than three.
    private static let patience = 3

    private static let prefix = "daily-reminder."

    /// The local day as `Activity.dayKey`, for any calendar.
    static func dayKey(_ date: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// When to remind: at most one a day, on a day not yet practiced, today only while its time is
    /// still ahead, never more than three days after the last practice (or, with none, after the day
    /// before the reminder was turned on), which makes at most three.
    static func fireDates(
        practiced: Set<String>, minutes: Int, since: Date, now: Date, calendar: Calendar
    ) -> [Date] {
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int, from start: Date = today) -> Date { calendar.date(byAdding: .day, value: offset, to: start)! }
        let practicedAgo = (0...patience).first { practiced.contains(dayKey(day(-$0), calendar)) }
        let sinceAgo = calendar.dateComponents([.day], from: calendar.startOfDay(for: since), to: today).day ?? 0
        // Days since the clock started: the last practice, or the day before turning the reminder on.
        let ago = min(practicedAgo ?? .max, max(sinceAgo, 0) + 1)
        guard ago <= patience else { return [] }
        return (0...(patience - ago)).compactMap { k in
            if k == 0 && ago == 0 { return nil }  // practiced today
            return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day(k))
        }
        .filter { $0 > now }
    }

    /// What the notification on `fire`'s day says. The app's name shows by itself above it.
    static func copy(
        on fire: Date, practiced: Set<String>, next: String?, calendar: Calendar
    ) -> (title: String, body: String) {
        // The run that ends the day before: alive if that day was practiced.
        var run = 0
        var cursor = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: fire))!
        while practiced.contains(dayKey(cursor, calendar)) {
            run += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor)!
        }
        let upNext = next.map { "Up next: \($0)\(".?!".contains($0.last ?? " ") ? "" : ".")" }
        guard run > 0 else {
            return ("Answer a question to start a streak", upNext ?? "")
        }
        let streak = "\(run) \(HomeRules.streakUnit(run)) in a row."
        return ("Practice today to keep your streak", [streak, upNext].compactMap { $0 }.joined(separator: " "))
    }

    /// The pending requests the settings and the practice call for.
    static func requests(
        practiced: Set<String>, minutes: Int, since: Date, next: String?, now: Date, calendar: Calendar
    ) -> [UNNotificationRequest] {
        fireDates(practiced: practiced, minutes: minutes, since: since, now: now, calendar: calendar).map { fire in
            let words = copy(on: fire, practiced: practiced, next: next, calendar: calendar)
            let content = UNMutableNotificationContent()
            content.title = words.title
            content.body = words.body
            content.sound = .default
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            return UNNotificationRequest(
                identifier: prefix + dayKey(fire, calendar), content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            )
        }
    }

    /// Reschedules run one after another, so an older one can't add back what a newer one removed.
    @MainActor private static var last: Task<Void, Never>?

    /// Replaces the pending reminders with the ones due now; none when the reminder is off. Turns
    /// the reminder off when the student has since taken the permission away in Settings.
    @MainActor static func reschedule(
        _ settings: ReminderSettings, practiced: Set<String>, next: String?, now: Date = .now
    ) async {
        let previous = last
        let task = Task { @MainActor in
            await previous?.value
            let center = UNUserNotificationCenter.current()
            let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: pending)
            guard settings.on, let since = settings.since else { return }
            switch await center.notificationSettings().authorizationStatus {
            case .authorized, .provisional: break
            default:
                settings.turnOff()
                return
            }
            var calendar = Calendar.current
            calendar.timeZone = .current
            for request in requests(
                practiced: practiced, minutes: settings.minutes, since: since, next: next, now: now, calendar: calendar
            ) {
                try? await center.add(request)
            }
        }
        last = task
        await task.value
    }
}

/// The reminder's settings, on this device: on or off (off to begin with), the time, the day it was
/// turned on, and whether the first day's offer was shown.
@MainActor @Observable final class ReminderSettings {
    static let shared = ReminderSettings(StoreFiles.defaults)

    @ObservationIgnored private let defaults: UserDefaults

    private(set) var on: Bool
    /// Minutes after midnight.
    var minutes: Int { didSet { defaults.set(minutes, forKey: Key.minutes) } }
    /// The day the reminder was turned on; with no practice yet, the three days count from it.
    private(set) var since: Date?
    var offerShown: Bool { didSet { defaults.set(offerShown, forKey: Key.offerShown) } }
    /// Set when turning it on found notifications off for the app.
    private(set) var denied = false

    private enum Key {
        static let on = "daily-reminder:on"
        static let minutes = "daily-reminder:minutes"
        static let since = "daily-reminder:since"
        static let offerShown = "daily-reminder:offer-shown"
    }

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
        on = defaults.bool(forKey: Key.on)
        minutes = defaults.object(forKey: Key.minutes) as? Int ?? DailyReminder.defaultMinutes
        since = defaults.object(forKey: Key.since) as? Date
        offerShown = defaults.bool(forKey: Key.offerShown)
    }

    /// Turns the reminder on once notifications are allowed, asking the first time; if they're off,
    /// it stays off and `denied` says so.
    func turnOn() async {
        let center = UNUserNotificationCenter.current()
        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
            status = await center.notificationSettings().authorizationStatus
        }
        switch status {
        case .authorized, .provisional:
            set(on: true)
            denied = false
        default:
            denied = true
        }
    }

    func turnOff() {
        set(on: false)
        denied = false
    }

    private func set(on value: Bool) {
        on = value
        defaults.set(value, forKey: Key.on)
        if value {
            since = .now
            defaults.set(since, forKey: Key.since)
        }
    }

    /// "7:00 PM", the time in the student's own format.
    var timeLabel: String {
        Self.date(minutes).formatted(date: .omitted, time: .shortened)
    }

    /// Today at `minutes`, for the time picker.
    static func date(_ minutes: Int) -> Date {
        Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
    }
}
