import SwiftUI

// The badge watcher and its toast (src/components/home/BadgeWatcher.tsx). It watches progress and
// the role for newly earned achievements (`Badges.newlyEarned`), records them
// (`ProgressStore.awardBadges`) and says so once in a small toast, clear of every composer and Next
// button, that opens the list. Several at once (an existing student's first open, with progress
// already made) get one toast for all.
//
// iPhone layout: the web's top-right toast, under the phone's top bar, is a capsule under the
// navigation bar, centred; on iPad and Mac it hangs from the trailing edge. It dismisses itself
// after six seconds or at the 44 pt Dismiss button; its text is a 44 pt button that opens
// Achievements. The toast is announced to VoiceOver when it appears (the web's polite live region);
// under Reduce Motion it fades instead of sliding. An achievement earned while the app shows is felt:
// a success haptic, and the emblem scales in from 80% (only the fade with Reduce Motion); the ones a
// launch finds already earned only show.

extension View {
    /// Mounts the watcher and its toast over the shell. `active` is false while the welcome covers
    /// the app, so the toast is seen when it comes.
    func badgeToasts(active: Bool) -> some View {
        modifier(BadgeWatcher(active: active))
    }
}

/// The toast's text, and the badge when it is just one (its emblem shows).
struct BadgeToast: Equatable, Identifiable {
    let id = UUID()
    let text: String
    let badge: Badges.Status?
    /// Earned while the app showed, not found already earned by the first check after launch.
    let felt: Bool

    /// The toast for what a check newly found, if anything; `firstCheck` is the first check since
    /// the app opened, whose finds were earned before it.
    static func make(_ won: [Badges.Status], firstCheck: Bool) -> BadgeToast? {
        guard !won.isEmpty else { return nil }
        return BadgeToast(text: HomeRules.toast(won), badge: won.count == 1 ? won[0] : nil, felt: !firstCheck)
    }
}

private struct BadgeWatcher: ViewModifier {
    let active: Bool

    @Environment(ProgressStore.self) private var progress
    @Environment(RoleStore.self) private var roles
    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Where the streak toast (StreakMoments.swift) ends, while it shows: this toast starts below it.
    @Environment(\.streakToastInset) private var streakToastInset
    @State private var toast: BadgeToast?
    /// A check has finished since the app opened.
    @State private var checked = false

    /// What a check reads: progress and the role, while the app shows.
    private struct Key: Equatable {
        let state: Progress.State
        let role: String
        let active: Bool
    }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: isRegularWidth ? .topTrailing : .top) {
                if let toast {
                    ToastView(toast: toast, dismiss: { self.toast = nil }, open: {
                        self.toast = nil
                        router.open(.achievements)
                    })
                    // A new toast is a new view, so its emblem scales in again.
                    .id(toast.id)
                    .padding(.top, max(52, streakToastInset))
                    .padding(.horizontal, isRegularWidth ? 20 : 12)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    .zIndex(3)
                }
            }
            .animation(reduceMotion ? nil : Motion.reveal, value: toast)
            .animation(reduceMotion ? nil : Motion.reveal, value: streakToastInset)
            // The checks read the question data, so they run off the main thread; a newer change
            // cancels the one before it.
            .task(id: Key(state: progress.state, role: roles.role, active: active)) {
                guard active else { return }
                let (state, role, catalog) = (progress.state, roles.role, catalog)
                let statuses = await Task.detached(priority: .utility) {
                    Badges.badgeStatus(state, role, in: catalog)
                }.value
                guard !Task.isCancelled else { return }
                let won = statuses.filter { $0.earned && $0.at == nil }
                let firstCheck = !checked
                checked = true
                guard let made = BadgeToast.make(won, firstCheck: firstCheck) else { return }
                progress.awardBadges(won.map(\.id))
                toast = made
            }
            .sensoryFeedback(.success, trigger: toast?.id) { _, _ in toast?.felt == true }
            // Dismissed by itself after six seconds.
            .task(id: toast?.id) {
                guard let shown = toast else { return }
                AccessibilityNotification.Announcement(shown.text).post()
                try? await Task.sleep(for: .seconds(6))
                guard !Task.isCancelled, toast?.id == shown.id else { return }
                toast = nil
            }
    }
}

private struct ToastView: View {
    let toast: BadgeToast
    let dismiss: () -> Void
    let open: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The emblem's scale: from 80% as a felt toast comes in.
    @State private var landed = false

    var body: some View {
        HStack(spacing: 10) {
            SwiftUI.Group {
                if let badge = toast.badge {
                    BadgeEmblem(id: badge.id, kind: badge.kind, earned: true, size: 24)
                } else {
                    Image(icon: "lucide.award")
                        .font(.system(size: 16, weight: .semibold))
                        .accessibilityHidden(true)
                }
            }
            .scaleEffect(landed || !toast.felt || reduceMotion ? 1 : 0.8)
            .onAppear { withAnimation(Motion.grow) { landed = true } }
            Button(action: open) {
                Text(verbatim: toast.text)
                    .textStyle(.calloutMedium)
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Button(action: dismiss) {
                Image(icon: "lucide.x")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .foregroundStyle(.onInk)
        .padding(.leading, Space.base)
        .padding(.trailing, 4)
        .background(Color.inkStrong, in: .rect(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .fixedSize(horizontal: false, vertical: true)
    }
}
