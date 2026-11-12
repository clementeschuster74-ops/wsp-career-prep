import SwiftUI
#if os(macOS)
import AppKit
#endif

// The streak moments (native only; the web has the flame and the sheet but no moments). An app-level
// watcher like BadgeWatcher: the first time each day that practice newly shows up while the app is
// open (not at launch, when today was already practiced) it says so once, with exactly one of
//   - a sheet at days 7, 30, 100 and 365: the lit flame, the number, one line, Continue;
//   - on the first day, once ever, when no reminder is on: the offer of one (DailyReminder.swift);
//   - otherwise a small toast at the top: the lit flame and "6 days in a row", gone after three
//     seconds.
// Each comes with a light success haptic. The same watcher keeps the daily reminder's pending
// notifications in step with the practice, the settings and the day.
//
// The toast hangs from the top, centred, like BadgeWatcher's; while it shows, the badge toast
// moves below it (`streakToastInset`). Under Reduce Motion it fades instead of sliding, and the
// flame doesn't animate. Sheets are bottom sheets sized to their content on iPhone, centred on iPad
// and Mac, and scroll at the largest text sizes.

extension View {
    /// Mounts the watcher, its sheets and its toast over the shell, outside `badgeToasts` so that
    /// one can read where the toast is. `active` is false while the welcome covers the app.
    func streakMoments(active: Bool) -> some View {
        modifier(StreakWatcher(active: active))
    }
}

extension EnvironmentValues {
    /// How far down the streak toast reaches (zero while it isn't there): the badge toast starts below.
    @Entry var streakToastInset: CGFloat = 0
}

/// What to say when today's practice newly appears.
enum StreakMoment: Equatable, Identifiable {
    case milestone(Int)
    case firstDay
    case toast(Int)

    var id: String {
        switch self {
        case .milestone(let n): "milestone-\(n)"
        case .firstDay: "first-day"
        case .toast(let n): "toast-\(n)"
        }
    }

    static let milestones = [7, 30, 100, 365]

    /// The line under a milestone's number.
    static func line(_ n: Int) -> String {
        switch n {
        case 7: "A full week of practice."
        case 30: "A month of practice."
        case 100: "100 days of practice."
        default: "A year of practice."
        }
    }

    /// The moment for a practice update, or nil. `seen` is the practice days at the last look, nil
    /// at the first (so nothing is said for a day already practiced at launch); it fires only when
    /// today is new, and only once a day (`celebrated`, the last day it did).
    static func moment(
        days: Set<String>, seen: Set<String>?, today: String, celebrated: String?,
        streak: Int, reminderOn: Bool, offerShown: Bool
    ) -> StreakMoment? {
        guard let seen, !seen.contains(today), days.contains(today), celebrated != today, streak > 0 else { return nil }
        if milestones.contains(streak) { return .milestone(streak) }
        if streak == 1, !reminderOn, !offerShown { return .firstDay }
        return .toast(streak)
    }
}

struct StreakWatcher: ViewModifier {
    let active: Bool

    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roles
    @Environment(\.content) private var catalog
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var seen: Set<String>?
    @State private var sheet: StreakMoment?
    /// A sheet moment waiting for whatever is presented over the app to close.
    @State private var pending: StreakMoment?
    @State private var toast: StreakMoment?
    @State private var toastHeight: CGFloat = 0

    private let settings = ReminderSettings.shared
    private static let celebratedKey = "streak:celebrated-day"

    /// Whether a cover or sheet is up over the window (the check WSPPrepApp's commands use); the
    /// progress moments wait on it too.
    @MainActor static var presenting: Bool {
        #if os(macOS)
        NSApp.keyWindow?.sheetParent != nil || NSApp.keyWindow?.attachedSheet != nil
        #else
        UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?
            .rootViewController?.presentedViewController != nil
        #endif
    }

    private struct Key: Equatable {
        let state: Progress.State
        let active: Bool
    }

    /// What the reminder depends on: practice, the role (Up next), its settings, and the app showing.
    private struct ReminderKey: Equatable {
        let state: Progress.State
        let role: String
        let on: Bool
        let minutes: Int
        let since: Date?
        let showing: Bool
    }

    func body(content: Content) -> some View {
        content
            // The progress moments follow a streak sheet due from the same answer.
            .preference(key: StreakSheetDue.self, value: pending != nil || sheet != nil)
            .environment(\.streakToastInset, toast == nil ? 0 : toastHeight + 12)
            .overlay(alignment: .top) {
                if case .toast(let n) = toast {
                    StreakToast(days: n)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { toastHeight = $0 }
                        .padding(.top, 4)
                        .padding(.horizontal, 12)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                        .zIndex(4)
                }
            }
            .animation(reduceMotion ? nil : Motion.reveal, value: toast)
            .sheet(item: $sheet) { moment in
                StreakSheet(moment: moment) { sheet = nil }
            }
            .sensoryFeedback(.success, trigger: toast?.id)
            .sensoryFeedback(.success, trigger: sheet?.id)
            .task(id: Key(state: progress.state, active: active)) {
                guard active else { return }
                let days = Activity.practiceDays(progress.state)
                defer { seen = days }
                let defaults = StoreFiles.defaults
                let today = Activity.dayKey(Progress.now())
                guard let moment = StreakMoment.moment(
                    days: days, seen: seen, today: today, celebrated: defaults.string(forKey: Self.celebratedKey),
                    streak: Activity.streaks(days).current, reminderOn: settings.on, offerShown: settings.offerShown
                ) else { return }
                defaults.set(today, forKey: Self.celebratedKey)
                switch moment {
                case .toast: toast = moment
                case .firstDay:
                    settings.offerShown = true
                    pending = moment
                case .milestone: pending = moment
                }
            }
            // A sheet from the shell while a cover or sheet is up would close it (the first answer
            // in the iPhone drill closed the drill), so the moment waits until nothing is presented.
            .task(id: pending) {
                guard let moment = pending else { return }
                while Self.presenting {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard !Task.isCancelled else { return }
                }
                pending = nil
                sheet = moment
            }
            // The toast announces itself and goes after three seconds.
            .task(id: toast?.id) {
                guard case .toast(let n)? = toast else { return }
                AccessibilityNotification.Announcement("\(n) \(HomeRules.streakUnit(n)) in a row").post()
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                toast = nil
            }
            .task(id: ReminderKey(
                state: progress.state, role: roles.role, on: settings.on, minutes: settings.minutes,
                since: settings.since, showing: scenePhase == .active
            )) {
                guard scenePhase == .active else { return }
                let next = settings.on ? HomeData.nextTitle(progress.state, role: roles.role, in: catalog) : nil
                await DailyReminder.reschedule(settings, practiced: Activity.practiceDays(progress.state), next: next)
            }
    }
}

private struct StreakToast: View {
    let days: Int

    var body: some View {
        HStack(spacing: 8) {
            DuotoneIcon("flame", fill: .tierAlways, outline: .inkStrong, size: 28)
            Text("\(days) \(HomeRules.streakUnit(days)) in a row")
                .textStyle(.title)
                .monospacedDigit()
                .foregroundStyle(.inkStrong)
                .multilineTextAlignment(.center)
        }
        .padding(.leading, 12)
        .padding(.trailing, 18)
        .frame(minHeight: 48)
        // Solid, as the web's menu panel (the Little-Glass Rule).
        .background(Color.surface, in: .capsule)
        .overlay(Capsule().strokeBorder(.cardBorder))
        .shadow(color: .black.opacity(0.12), radius: 15, y: 10)
        .fixedSize(horizontal: false, vertical: true)
        // The announcement says it; a touch passes through to what is underneath.
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// The milestone's sheet, or the first day's offer (Figma 02 "streak started"): the lit flame,
/// the words in Title 1 over a Body line, one Primary pill, and for the offer a tertiary "Not now".
private struct StreakSheet: View {
    let moment: StreakMoment
    let dismiss: () -> Void

    private let settings = ReminderSettings.shared

    var body: some View {
        MomentSheet {
            switch moment {
            case .milestone(let n): milestone(n)
            default: offer
            }
        }
    }

    private func flame(_ size: CGFloat) -> some View {
        // The flame keeps its size at the largest text sizes; the text around it scrolls instead.
        DuotoneIcon("flame", fill: .tierAlways, outline: .inkStrong, size: size)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func milestone(_ n: Int) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                flame(88)
                Text(String(n))
                    .textStyle(.display)
                    .monospacedDigit()
                    .foregroundStyle(.inkStrong)
                    .padding(.top, Space.snug)
                Text("days in a row")
                    .textStyle(.body)
                    .foregroundStyle(.muted)
                    .padding(.top, Space.hair)
                Text(StreakMoment.line(n))
                    .textStyle(.title1)
                    .foregroundStyle(.inkStrong)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Space.base)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(n) days in a row. \(StreakMoment.line(n))")
            Button(action: dismiss) { Text("Continue").frame(maxWidth: .infinity) }
                .pillButton(.primary, size: .large)
                .padding(.top, Space.loose)
        }
    }

    private var offer: some View {
        VStack(spacing: 0) {
            flame(48)
            Text("Your streak has started")
                .textStyle(.title1)
                .foregroundStyle(.inkStrong)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.base)
            Text("Practice once a day to keep it going. Want a reminder on days you haven’t practiced yet?")
                .textStyle(.body)
                .foregroundStyle(.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.tight)
            ReminderDenied()
                .padding(.top, Space.hair)
            Button {
                Task {
                    await settings.turnOn()
                    if settings.on { dismiss() }
                }
            } label: {
                Text("Remind me at \(settings.timeLabel)").frame(maxWidth: .infinity)
            }
            .pillButton(.primary, size: .large)
            .padding(.top, Space.loose)
            Button("Not now", action: dismiss)
                .pillButton(.tertiary)
                .padding(.top, Space.tight)
        }
    }
}

/// The moments' sheet (the streak's, the weekly goal's and a new level's): the content centred on
/// Page, as tall as it is on iPhone, scrolling from the large detent at the largest text sizes.
struct MomentSheet<Content: View>: View {
    let content: Content

    @State private var fitted: CGFloat = 380

    // Explicit: the private state would make the memberwise init file-private.
    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) { content }
                .padding(.horizontal, Space.gutter)
                .padding(.top, 36)
                .padding(.bottom, Space.loose)
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fitted = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        #if os(macOS)
        .frame(width: 380)
        #endif
        .presentationDetents([.height(fitted), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(.page)
    }
}
