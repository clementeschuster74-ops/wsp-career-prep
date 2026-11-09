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
        app.launch()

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
        let all = app.buttons.matching(NSPredicate(format: "label IN {'All questions', 'All'}")).firstMatch
        // A tap while the welcome is still leaving can be lost, so it's tried up to three times.
        for _ in 0..<3 where !all.exists { questions.tap(); _ = all.waitForExistence(timeout: 5) }
        XCTAssertTrue(all.exists, "Questions never showed its tabs.")
        all.tap()

        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 30), "The question bank never loaded.")

        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "Launch"
        shot.lifetime = .keepAlways
        add(shot)

        // A wide row shows Open question; a phone row offers it once its answer is open (QuestionRow.swift).
        let open = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Open question'")).firstMatch
        let row = app.buttons.matching(NSPredicate(format: "label MATCHES '(?s)[A-Z]+-[0-9]+, .*'")).firstMatch  // "ACC-1, Always asked, …"
        if !open.waitForExistence(timeout: 2) { row.tap() }
        XCTAssertTrue(open.waitForExistence(timeout: 10), "The row never offered Open question.")
        open.tap()
        XCTAssertTrue(app.buttons["Reveal answer"].waitForExistence(timeout: 10), "The question page never showed.")
    }
}
