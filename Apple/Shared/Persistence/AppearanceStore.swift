import Foundation
import Observation
import QuartzCore
import SwiftUI
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// src/lib/theme.ts. Light or dark, or the system's until the student picks one (index.html's
/// first-paint script: no saved theme follows `prefers-color-scheme`). One copy for the whole app,
/// so every window follows a change at once.
///
/// Saved to UserDefaults under the web's key `theme`, as `"light"` or `"dark"`. As on the web, an
/// empty value follows the system and any saved value other than `"dark"` reads as light. Choosing
/// System (nil) removes the key, which the web has no control for. With no defaults (previews) the
/// choice still applies for this run, as the web's does when storage is blocked.
///
/// RootView applies it to its outermost view with `.preferredColorScheme(store.colorScheme)`. The
/// store loads synchronously, so the first frame already has the right theme (no flash), and every
/// token has its dark twin in `Token`.
@MainActor @Observable final class AppearanceStore {
    static let shared = AppearanceStore(defaults: StoreFiles.defaults)

    /// theme.ts `Theme`.
    enum Theme: String, Codable, CaseIterable, Sendable {
        case light, dark
    }

    nonisolated static let KEY = "theme"

    /// The student's choice; nil follows the system.
    private(set) var theme: Theme?

    /// For `.preferredColorScheme`: nil hands the choice back to the system.
    var colorScheme: ColorScheme? {
        switch theme {
        case .light: .light
        case .dark: .dark
        case nil: nil
        }
    }

    /// nil keeps everything in memory (previews).
    private let defaults: UserDefaults?

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        // index.html: `saved ? saved === 'dark' : system`, so an empty value follows the system too.
        theme = defaults?.string(forKey: Self.KEY).flatMap { saved -> Theme? in
            saved.isEmpty ? nil : saved == Theme.dark.rawValue ? Theme.dark : Theme.light
        }
    }

    /// theme.ts `setTheme`: one quick crossfade of every window (instant with Reduce Motion on), then
    /// the new theme, saved.
    func setTheme(_ next: Theme?) {
        guard next != theme else { return }
        Self.crossfadeWindows()
        theme = next
        if let next {
            defaults?.set(next.rawValue, forKey: Self.KEY)
        } else {
            defaults?.removeObject(forKey: Self.KEY)
        }
    }

    /// The web's `::view-transition` over the root: a 180ms (`--motion-reveal`) fade from the old
    /// rendering to the new, with the browser's default `ease`. A fade added to each window's layer
    /// covers whatever changes in this transaction, system chrome included, which an animated
    /// SwiftUI state change would not.
    private static func crossfadeWindows() {
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.18
        fade.timingFunction = CAMediaTimingFunction(name: .default)
        #if os(iOS)
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.layer.add(fade, forKey: KEY)
            }
        }
        #elseif os(macOS)
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        for window in NSApplication.shared.windows {
            window.contentView?.layer?.add(fade, forKey: KEY)
        }
        #endif
    }
}
