import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct WSPPrepApp: App {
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
