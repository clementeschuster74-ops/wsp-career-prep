import SwiftUI
#if os(macOS)
import AppKit
#endif

// src/main.tsx: the app's entry. The web mounts `<Welcome><App /></Welcome>`; here every window is a
// RootView (the stores, its Router and the bundled content), whose AppShell shows the welcome over
// the app (W-01). Nothing on screen is drawn here, so there is no iPhone layout to adapt: the menu
// commands below are the iPad hardware-keyboard menu (hold ⌘) and the Mac menu bar.
//
// What main.tsx does that has no native counterpart:
// - X-22, the reload once per deploy when a page file the new build replaced fails to load: the app
//   ships as one bundled build, so nothing is fetched that a deploy can replace.
// - X-21, the iOS visual-viewport sizing that keeps a full-screen panel's header and composer in
//   view over the keyboard: SwiftUI's keyboard safe area does it, with every composer in
//   `.safeAreaBar(edge: .bottom)` (contract section 7).
//
// Shortcuts (App.tsx): ⌘K toggles history search in the focused window, as the web's ⌘K / Ctrl+K
// does (on iPhone width the shell answers by selecting the Search tab). The web gives New
// conversation no shortcut; ⌘N is New Window on the Mac, so it takes ⇧⌘O, the shortcut chat apps
// use for a new chat.
//
// View menu: the six destinations in the web's sidebar order, ⌘1 to ⌘6, through the focused
// window's `Router.goToPage` as the sidebar does (an iPad with a hardware keyboard lists them when
// ⌘ is held). On iPhone width ⌘1 to ⌘6 select the destination's tab, or Explore for the three
// under it. Search (⌘K) follows them, as in the sidebar; File keeps New conversation. Then the
// system's Show or Hide Sidebar (⌃⌘S, `SidebarCommands`) in place of the web's sidebar toggle,
// and Show or Hide Inspector (⌃⌘I, `InspectorCommands`) for a study session's "In this session"
// panel.
// Native touches: the View menu's destinations and their ⌘-number shortcuts (the standard Mac way
// to reach the sidebar's rows; nothing new is reachable).

@main
struct WSPPrepApp: App {
    #if os(iOS)
    /// Home Screen quick actions (Platform/QuickActions.swift).
    @UIApplicationDelegateAdaptor(QuickActionsAppDelegate.self) private var quickActions
    #endif

    init() {
        TextStyle.registerFonts()
        #if os(macOS)
        // Quitting a Mac app doesn't always take its windows through scenePhase first.
        _ = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { RootView.flushStores() }
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .commands {
            // View › Show or Hide Sidebar, ⌃⌘S: the system sidebar's own command.
            SidebarCommands()
            // View › Show or Hide Inspector, ⌃⌘I: a study session's "In this session".
            InspectorCommands()
            AppCommands()
        }
        #if os(macOS)
        .defaultSize(width: 1280, height: 800)
        #endif

        #if os(macOS)
        // ⌘,: the profile, role, depth and appearance, and the gateway (FEATURES SD-01).
        Settings {
            TabView {
                Tab("Profile and settings", systemImage: "person.crop.circle") {
                    ProfileCard()
                }
                Tab("Gateway", systemImage: "network") {
                    GatewaySettingsView()
                }
            }
            .frame(width: 480, height: 620)
            .tint(.brand)
            .appStores()
        }
        #endif
    }
}

/// The menu commands, acting on the focused window (contract section 4).
struct AppCommands: Commands {
    /// App.tsx's ⌘K / Ctrl+K.
    static let search = KeyboardShortcut("k", modifiers: .command)
    /// New conversation: ⌘N stays New Window.
    static let newConversation = KeyboardShortcut("o", modifiers: [.command, .shift])

    @FocusedValue(Router.self) private var router
    @FocusedValue(\.newConversation) private var startConversation
    /// Whether the focused window shows the app; behind the welcome, as on the web, the View
    /// commands have nowhere to go yet.
    @FocusedValue(\.shellRevealed) private var revealed

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("New conversation") { unlessSheet { startConversation?() } }
                .keyboardShortcut(Self.newConversation)
                .disabled(startConversation == nil)
        }
        CommandGroup(before: .sidebar) {
            ForEach(Page.allCases, id: \.self) { page in
                Button(page.label) { unlessSheet { router?.goToPage(page) } }
                    .keyboardShortcut(Self.destination(page))
                    .disabled(router == nil || revealed != true)
            }
            // After the destinations, as Search follows them in the sidebar.
            Button("Search") { unlessSheet { router?.searching.toggle() } }
                .keyboardShortcut(Self.search)
                .disabled(router == nil || revealed != true)
            Divider()
        }
    }

    /// Runs a window command unless a sheet is up over the window, as AppKit's window commands wait
    /// for a sheet: going elsewhere would tear down the screen under it with the sheet's unsaved
    /// text (break-it round 1, a Note sheet's draft). On the Mac the key window is then a sheet; on
    /// an iPad with a keyboard the key window's root presents it (P-54).
    private func unlessSheet(_ action: () -> Void) {
        #if os(macOS)
        if NSApp.keyWindow?.sheetParent != nil { return }
        #else
        let key = UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        if key?.rootViewController?.presentedViewController != nil { return }
        #endif
        action()
    }

    /// ⌘1 to ⌘6, in the web's sidebar order.
    static func destination(_ page: Page) -> KeyboardShortcut {
        let number = (Page.allCases.firstIndex(of: page) ?? 0) + 1
        return KeyboardShortcut(KeyEquivalent(Character(String(number))), modifiers: .command)
    }
}

extension FocusedValues {
    /// The focused window's New conversation (App.tsx `newConversation`): the AI Coach start on its
    /// last tab, fresh. The shell publishes it with `.focusedSceneValue(\.newConversation, …)`.
    @Entry var newConversation: (@MainActor () -> Void)?
    /// The focused window shows the app, past the welcome (AppShell).
    @Entry var shellRevealed: Bool?
}
