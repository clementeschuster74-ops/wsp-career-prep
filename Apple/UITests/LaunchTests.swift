import XCTest

/// Launches the app as a fresh install (`-UITestFreshStore`, so it never reads or changes the
/// student's real progress or settings), logs in, walks the welcome, waits for the bundled bank to load into
/// the shell and keeps a screenshot of the app's window only, then opens a question from the list
/// (on iPad no question page ever showed). `TEST_RUNNER_WSP_DARK=1` runs the Mac app in dark appearance.
final class LaunchTests: XCTestCase {
    @MainActor
    func testLaunchShowsTheQuestionBank() {
        let app = XCUIApplication()
        app.launchArguments += ["-UITestFreshStore"]
        #if os(macOS)
        if ProcessInfo.processInfo.environment["WSP_DARK"] == "1" {
            app.launchArguments += ["-AppleInterfaceStyle", "Dark"]
        }
        #endif
        app.launch()

        // A fresh install logs in first: the device's mock log-in, which lets anyone in and sends
        // nothing.
        let logIn = app.buttons.matching(NSPredicate(format: "label IN {'Log in', 'Sign up'}")).firstMatch
        if logIn.waitForExistence(timeout: 10) { logIn.tap() }

        let started = app.buttons["Get started"]
        if started.waitForExistence(timeout: 10) {
            started.tap()
            let skip = app.buttons["Skip"]
            XCTAssertTrue(skip.waitForExistence(timeout: 10))
            skip.tap()
            app.buttons["Continue"].tap()
            let noDate = app.buttons["Not sure yet"]
            XCTAssertTrue(noDate.waitForExistence(timeout: 10))
            noDate.tap()
            app.buttons["Continue"].tap()
            let home = app.buttons["Start preparing"]
            XCTAssertTrue(home.waitForExistence(timeout: 10))
            home.tap()
        }

        // The welcome comes first on every launch (the web's once a session), and Home has no list:
        // the bank's list is Questions > All questions (a tab on iPhone, a sidebar row on iPad), a
        // segment that phones name "All".
        let enter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Let'")).firstMatch
        if enter.waitForExistence(timeout: 30) { enter.tap() }
        // The app's own tab bar (PhoneTabBar.swift) on iPhone; the sidebar's row on iPad.
        let tab = app.otherElements["Tab bar"].buttons["Questions"]
        let questions = tab.waitForExistence(timeout: 5) ? tab : app.cells.containing(.staticText, identifier: "Questions").firstMatch
        // The shell is inert until the welcome has faded out; a tap before that does nothing.
        wait(for: [expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: questions)], timeout: 10)
        questions.tap()
        let all = app.buttons.matching(NSPredicate(format: "label IN {'All questions', 'All'}")).firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 10), "Questions never showed its tabs.")
        all.tap()

        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 30), "The question bank never loaded.")

        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "Launch"
        shot.lifetime = .keepAlways
        add(shot)

        // As a student does: a tap on a question opens its answer (the row's button, the one that
        // reads Collapsed; the list's first cell is its filters); on iPhone the open answer holds
        // Open question, on iPad the row has its own "Open question <number>".
        let row = app.cells.buttons.matching(NSPredicate(format: "value == 'Collapsed'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "The list showed no question.")
        row.tap()
        let open = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Open question'")).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10), "The row offered no Open question.")
        open.tap()
        XCTAssertTrue(app.buttons["Reveal answer"].waitForExistence(timeout: 10), "The question page never showed.")
    }
}
