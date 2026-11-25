import XCTest

/// Launches the app, waits for the bundled bank to load into the shell and keeps a screenshot of the
/// app's window only, then opens a question from the list (on iPad no question page ever showed).
/// `TEST_RUNNER_WSP_DARK=1` runs the Mac app in dark appearance.
final class LaunchTests: XCTestCase {
    @MainActor
    func testLaunchShowsTheQuestionBank() {
        let app = XCUIApplication()
        #if os(macOS)
        if ProcessInfo.processInfo.environment["WSP_DARK"] == "1" {
            app.launchArguments += ["-AppleInterfaceStyle", "Dark"]
        }
        #endif
        // A new student: the log-in, the three setup questions, then Home.
        app.launchArguments += ["-UITestFreshStore"]
        app.launch()
        ParityShots.enter(app)

        // The bank's list is Questions > All questions, a segment that phones name "All". Opened by
        // its link: the Coach's start screen has no tab bar.
        ParityShots.open("/questions", in: app)
        let all = app.buttons.matching(NSPredicate(format: "label IN {'All questions', 'All'}")).firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 10), "Questions never showed its tabs.")
        all.tap()

        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 30), "The question bank never loaded.")

        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "Launch"
        shot.lifetime = .keepAlways
        add(shot)

        let open = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Open question'")).firstMatch
        // iPad and Mac rows end in an Open question button; an iPhone row shows it under its answer.
        if !open.waitForExistence(timeout: 5) {
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Walk me through the three financial'")).firstMatch.tap()
        }
        XCTAssertTrue(open.waitForExistence(timeout: 10), "No way to open the question showed.")
        // By its place on screen: the tab bar's container makes XCTest call the link not hittable.
        open.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let opened = app.buttons["Reveal answer"].waitForExistence(timeout: 10)
        let end = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        end.name = "Question"
        end.lifetime = .keepAlways
        add(end)
        XCTAssertTrue(opened, "The question page never showed.")
    }
}
