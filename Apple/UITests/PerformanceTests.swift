import XCTest

/// The performance baseline recorded in `Apple/docs/performance.md`: cold launch, the time to open
/// each main screen, and scrolling the Question Bank's long list. Simulator numbers compare one
/// build with the next; they are not what a device does.
final class PerformanceTests: XCTestCase {
    @MainActor
    func testColdLaunch() {
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTApplicationLaunchMetric()], options: options) {
            XCUIApplication().launch()
        }
    }

    /// Wall-clock time from a tab's tap to its screen's first element answering, per main screen.
    /// XCUITest polls the accessibility tree, so each figure carries its polling cost: read the
    /// change between builds, not the absolute value.
    @MainActor
    func testOpenScreens() {
        let app = Self.entered()
        let screens = ["/path", "/questions", "/coach", "/sessions", "/mock-interviews", "/applications", "/home"]
        var lines: [String] = []
        for round in 0..<3 {
            for path in screens {
                let start = Date()
                ParityShots.open(path, in: app)
                // Idle is the screen drawn and its animations done.
                _ = app.staticTexts.firstMatch.waitForExistence(timeout: 10)
                lines.append("open \(path) round \(round): \(Int(Date().timeIntervalSince(start) * 1000)) ms")
            }
        }
        let attachment = XCTAttachment(string: lines.joined(separator: "\n"))
        attachment.name = "open-screens"
        attachment.lifetime = .keepAlways
        add(attachment)
        print(lines.joined(separator: "\n"))
    }

    @MainActor
    func testScrollQuestionBank() {
        let app = Self.entered()
        ParityShots.open("/questions", in: app)
        let all = app.buttons.matching(NSPredicate(format: "label IN {'All questions', 'All'}")).firstMatch
        if all.waitForExistence(timeout: 10) { all.tap() }
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 30), "The question bank never loaded.")
        let list = app.collectionViews.firstMatch.exists ? app.collectionViews.firstMatch : app.scrollViews.firstMatch
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        var metrics: [XCTMetric] = [XCTClockMetric()]
        #if os(iOS)
        metrics.append(XCTOSSignpostMetric.scrollingAndDecelerationMetric)
        #endif
        measure(metrics: metrics, options: options) {
            #if os(iOS)
            list.swipeUp(velocity: .fast)
            list.swipeUp(velocity: .fast)
            list.swipeDown(velocity: .fast)
            #else
            list.scroll(byDeltaX: 0, deltaY: -4000)
            list.scroll(byDeltaX: 0, deltaY: -4000)
            list.scroll(byDeltaX: 0, deltaY: 4000)
            #endif
        }
    }

    @MainActor
    private static func entered() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-UITestFreshStore"]
        app.launch()
        ParityShots.enter(app)
        return app
    }
}
