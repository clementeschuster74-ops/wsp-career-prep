import XCTest

/// Launches the app and waits for the bundled bank to load into the shell, then keeps a screenshot.
final class LaunchTests: XCTestCase {
    @MainActor
    func testLaunchShowsTheQuestionBank() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 30), "The question bank never loaded.")

        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Launch"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
