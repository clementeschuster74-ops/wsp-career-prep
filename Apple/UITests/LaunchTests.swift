import XCTest

/// Launches the app and waits for the bundled bank to load into the shell, then keeps a screenshot
/// of the app's window only. `TEST_RUNNER_WSP_DARK=1` runs the Mac app in dark appearance.
final class LaunchTests: XCTestCase {
    @MainActor
    func testLaunchShowsTheQuestionBank() {
        let app = XCUIApplication()
        #if os(macOS)
        if ProcessInfo.processInfo.environment["WSP_DARK"] == "1" {
            app.launchArguments += ["-AppleInterfaceStyle", "Dark"]
        }
        #endif
        app.launch()

        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 30), "The question bank never loaded.")

        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "Launch"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
