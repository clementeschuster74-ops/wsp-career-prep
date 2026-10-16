import SwiftUI
#if os(iOS)
import UIKit
#endif

// Home Screen quick actions, a native-only system feature (approved by clemente, 2026-10-16): touch
// and hold the app icon for AI Coach, Questions, Study sessions and New mock interview. The items
// are static, in WSPPrep-Info.plist (`UIApplicationShortcutItems`), each with the web's own glyph
// and, as its type, the in-app address it opens (Routes.swift), so an action lands exactly where
// the same link would: RootView hands it to the window's Router as a pending link, which waits
// behind the welcome like any link. iPhone and iPad only; the Mac has no Home Screen.
//
// SwiftUI has no quick-action API, so the system's two entry points are UIKit's: a launch from an
// action arrives in the scene's connection options, one while the app runs in the scene delegate.
// The Shortcuts actions (AppShortcuts.swift) hand their address over the same way, on every
// platform.

/// The quick action or Shortcut that opened or reached the app, waiting for a window to show it.
@MainActor @Observable
final class QuickActions {
    static let shared = QuickActions()

    /// Set by the app's delegates or a Shortcut, taken (and cleared) by the first window to show
    /// it.
    var pending: DeepLinks.Location?

    /// The address an action opens: its type, when it is one of the app's addresses.
    nonisolated static func location(for type: String) -> DeepLinks.Location? {
        type.hasPrefix("/") ? DeepLinks.Location(type) : nil
    }

    /// Takes the waiting action, so only one window opens it.
    func take() -> DeepLinks.Location? {
        defer { pending = nil }
        return pending
    }
}

#if os(iOS)
/// The app delegate's one job: give every scene the delegate that hears quick actions, and keep
/// the one that launched the app.
final class QuickActionsAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        if let item = options.shortcutItem {
            QuickActions.shared.pending = QuickActions.location(for: item.type)
        }
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = QuickActionsSceneDelegate.self
        return configuration
    }
}

/// An action chosen while the app is already running.
final class QuickActionsSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        let location = QuickActions.location(for: shortcutItem.type)
        QuickActions.shared.pending = location
        completionHandler(location != nil)
    }
}
#endif
