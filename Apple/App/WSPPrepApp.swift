import SwiftUI

@main
struct WSPPrepApp: App {
    init() {
        TextStyle.registerFonts()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        #if os(macOS)
        .defaultSize(width: 1280, height: 800)
        #endif
    }
}
