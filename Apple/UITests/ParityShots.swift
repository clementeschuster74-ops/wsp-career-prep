import XCTest

/// Screenshots of the main screens for the side-by-side with the web app
/// (`web-reference-2026-11-21/`, same file names). A fresh student, as the web capture uses.
/// `TEST_RUNNER_WSP_DARK=1` takes them in dark appearance. Review material only: it asserts nothing
/// about the screens beyond the app getting past its welcome.
final class ParityShots: XCTestCase {
    private static let routes: [(name: String, path: String)] = [
        ("10-home", "/home"),
        ("11-path", "/path"),
        ("20-questions", "/questions"),
        ("21-questions-sets", "/questions?list=sets"),
        ("22-questions-mine", "/questions?list=mine"),
        ("23-question-ACC-1", "/questions/ACC-1"),
        ("24-paper-lbo", "/paper-lbo"),
        ("30-coach", "/coach"),
        ("32-sessions", "/sessions"),
        ("33-session-acc-fs-1", "/sessions/acc-fs-1"),
        ("34-mock-home", "/mock-interviews"),
        ("35-mock-new", "/mock-interviews/new"),
        ("40-resume-builder", "/resume-builder"),
        ("41-networking", "/networking"),
        ("42-books", "/books"),
        ("44-applications", "/applications"),
    ]

    @MainActor
    func testShots() {
        let app = XCUIApplication()
        let dark = ProcessInfo.processInfo.environment["WSP_DARK"] == "1"
        app.launchArguments += ["-UITestFreshStore"]
        #if os(macOS)
        if dark { app.launchArguments += ["-AppleInterfaceStyle", "Dark"] }
        #else
        XCUIDevice.shared.appearance = dark ? .dark : .light
        #endif
        app.launch()
        Self.enter(app) { self.shot(app, $0) }

        for route in Self.routes {
            Self.open(route.path, in: app)
            Thread.sleep(forTimeInterval: 2.5)
            shot(app, route.name)
            #if os(iOS)
            // Home is the first screen compared: keep the rest of its page too.
            if route.name == "10-home" {
                for page in 1...5 {
                    app.swipeUp(velocity: .slow)
                    Thread.sleep(forTimeInterval: 0.8)
                    shot(app, "\(route.name).scroll\(page)")
                }
            }
            #endif
        }
    }

    /// Opens a route by its link in the running app (`XCUIApplication.open` starts the app again,
    /// which puts the log-in back in front).
    @MainActor
    static func open(_ path: String, in app: XCUIApplication) {
        let url = URL(string: "wallstreetprep:/" + path)!
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #else
        XCUIDevice.shared.system.open(url)
        #endif
        _ = app.wait(for: .runningForeground, timeout: 10)
    }

    /// Walks the welcome as a new student who skips their name and date, keeping a shot of each step.
    @MainActor
    static func enter(_ app: XCUIApplication, shot: (String) -> Void = { _ in }) {
        let steps = ["Log in", "Get started", "Skip", "Not sure yet", "Start preparing", "Continue"]
        let lets = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Let'")).firstMatch
        _ = app.buttons.firstMatch.waitForExistence(timeout: 30)
        for step in 0..<12 {
            Thread.sleep(forTimeInterval: 1.5)
            guard let next = steps.map({ app.buttons[$0] }).first(where: { $0.exists && $0.isEnabled }) ?? (lets.exists ? lets : nil)
            else { break }
            shot("0\(step)-welcome")
            next.tap()
        }
    }

    @MainActor
    private func shot(_ app: XCUIApplication, _ name: String) {
        #if os(macOS)
        let image = app.windows.firstMatch.screenshot()
        #else
        let image = XCUIScreen.main.screenshot()
        #endif
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
