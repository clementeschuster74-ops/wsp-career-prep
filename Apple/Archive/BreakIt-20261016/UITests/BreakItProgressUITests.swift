import XCTest

// Break-it, area 6 (Progress, Home, Welcome, placement), UI tests.
//
// Needs identifier (the app has none; these tests find elements by label and type):
// - Welcome: "welcome-continue", "welcome-role-list", "welcome-date-field"
// - Edit goals: "goals-date" (the mm/dd/yyyy button and the compact picker), "goals-clear-date"
// - Placement runner: "placement-stop", "placement-idk", "placement-submit", "placement-answer"
// - Home: "home-greeting", "home-edit-goals", "home-add-interview"

@MainActor
private func launch(_ extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments += ["-UITestFreshStore"] + extra
    app.launch()
    return app
}

private extension XCUIElement {
    /// A tap on iPhone and iPad, a click on the Mac (`tap()` is not in the macOS SDK).
    func hit() {
        #if os(macOS)
        click()
        #else
        tap()
        #endif
    }

    /// Polls until the element exists with `isEnabled == enabled`, up to `timeout` seconds.
    func becomes(enabled: Bool, timeout: TimeInterval = 5) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        repeat {
            if exists && isEnabled == enabled { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while Date() < end
        return exists && isEnabled == enabled
    }

    /// Polls until the element is gone or off screen, up to `timeout` seconds.
    func goes(timeout: TimeInterval = 5) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        repeat {
            if !exists || !isHittable { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while Date() < end
        return !exists || !isHittable
    }
}

private extension XCUIApplication {
    func button(beginning title: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    func any(label: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    func any(beginning text: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    /// The control showing `text`, whatever its element type: a link in a List row can come back
    /// as the row's own button or cell, its label joined with the row's other text.
    func shown(_ text: String) -> XCUIElement {
        let kinds = [XCUIElement.ElementType.button, .cell, .link, .staticText].map { NSNumber(value: $0.rawValue) }
        return descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ AND elementType IN %@", text, kinds)).firstMatch
    }

    /// What This week shows about the interview and the plan, for a failure message.
    func planWords() -> [String] {
        descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] 'interview' OR label CONTAINS[c] 'plan' OR label CONTAINS[c] 'placement'"))
            .allElementsBoundByIndex.prefix(20).map { $0.label }
    }

    /// Scrolls down until `element` is hittable and clear of the tab bar, up to `tries` times
    /// (`swipeUp()` is iOS's; the Mac scrolls the window with the wheel). iOS 26's floating tab bar
    /// sits over the content, and an element under it still reads as hittable, so a tap there goes
    /// to the bar (break-it on 3d8624c: the "Add your interview" link 42.7 of 44 pt under it).
    /// `aboveTabBar: false` in a sheet, which covers the tab bar (Edit goals: run on 3d8624c +
    /// 159b1a0 swiped the sheet instead of tapping the date).
    func reveal(_ element: XCUIElement, tries: Int = 8, aboveTabBar: Bool = true) -> Bool {
        func clear() -> Bool { !aboveTabBar || clearOfTabBar(element) }
        for _ in 0..<tries {
            if element.exists && element.isHittable && clear() { return true }
            #if os(macOS)
            windows.firstMatch.scroll(byDeltaX: 0, deltaY: -300)
            #else
            swipeUp(velocity: .slow)
            #endif
        }
        return element.exists && clear()
    }

    /// Whether `element`'s centre is above the tab bar, where a tap reaches it (true with no bar).
    func clearOfTabBar(_ element: XCUIElement) -> Bool {
        let bar = tabBars.firstMatch
        guard bar.exists else { return true }
        return element.frame.midY < bar.frame.minY
    }

    /// Scrolls back to the top: Home keeps its scroll position under a sheet, so after Edit goals'
    /// Save it can still be at the bottom where the tap that opened it was (run 5).
    func toTop() {
        for _ in 0..<6 {
            #if os(macOS)
            windows.firstMatch.scroll(byDeltaX: 0, deltaY: 600)
            #else
            swipeDown()
            #endif
        }
    }
}

/// Taps the Welcome buttons in order, up to (not including) `stop`.
@MainActor
private func welcome(_ app: XCUIApplication, through steps: [String], file: StaticString = #filePath, line: UInt = #line) {
    for title in steps {
        let step = app.button(beginning: title)
        XCTAssertTrue(step.waitForExistence(timeout: 30), "Welcome step \"\(title)\" never appeared.", file: file, line: line)
        step.hit()
    }
}

@MainActor
private func enterApp(_ app: XCUIApplication) {
    welcome(app, through: ["Get started", "Skip", "Continue", "Not sure yet", "Go to Progress"])
}

/// Home: opens Edit goals through the link shown while there is no interview date.
@MainActor
private func openEditGoals(_ app: XCUIApplication) {
    let link = app.button(beginning: "Add your interview")
    XCTAssertTrue(app.reveal(link), "Home has no \"Add your interview\" link clear of the tab bar (frame \(link.frame))")
    link.hit()
    XCTAssertTrue(app.navigationBars["Edit goals"].waitForExistence(timeout: 10) || app.buttons["Save"].waitForExistence(timeout: 10),
                  "Edit goals did not open")
}

@MainActor
private func dateField(_ app: XCUIApplication) -> XCUIElement {
    // The empty field ("Set interview date", Home edbe2a7). In the Form row it merges with the
    // row's own label into one row-wide button ("Interview date, …, mm/dd/yyyy", run 6), so match
    // what it shows.
    app.buttons.matching(NSPredicate(
        format: "label CONTAINS 'mm/dd/yyyy' OR label CONTAINS 'Set interview date'"
    )).firstMatch
}

/// Taps the empty date's box, at the trailing end of its row: the row-wide element's centre is the
/// row's label, which a finger on the box never touches (run 6).
@MainActor
private func tapEmptyDate(_ app: XCUIApplication) {
    let field = dateField(app)
    XCTAssertTrue(field.waitForExistence(timeout: 10), "Edit goals has no empty date field")
    let point = field.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.5))
    #if os(macOS)
    point.click()
    #else
    point.tap()
    #endif
}

final class BreakItProgressWelcomeUITests: XCTestCase {
    /// GUARD for backlog row "8 Parity, John Doe" (Mac 05:47Z, decided by review). Skipping the name
    /// shows the web's placeholder "John Doe" (src/lib/student.ts:6) wherever the name shows, and
    /// nothing else invented.
    /// STEPS: fresh store; Get started, Skip, Continue, Not sure yet, Go to Progress.
    /// EXPECTED: the greeting reads "Welcome, John" and the profile control is labelled "John Doe,
    /// <role>: profile and settings" (iPhone bar) or shows "John Doe" (sidebar footer on iPad/Mac).
    /// SUSPECT: Apple/Shared/Logic/Student.swift:11, Features/More/ProfileMenu.swift:63,
    /// Features/Progress/ReportCardView.swift:134.
    @MainActor
    func testSkippedNameShowsTheWebsPlaceholder() {
        let app = launch()
        continueAfterFailure = false
        enterApp(app)
        XCTAssertTrue(app.staticTexts["Welcome, John"].waitForExistence(timeout: 30), "greeting is not \"Welcome, John\"")
        let profile = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'John Doe'")).firstMatch
        XCTAssertTrue(profile.waitForExistence(timeout: 10), "no control or text shows the placeholder name \"John Doe\"")
    }

    /// BREAKS (backlog "1 Welcome", review home c5ee332): the role step must not move after its
    /// first frame. A list or Continue button that resizes as the step settles (the fade-in, the
    /// keyboard, a late layout pass) jumps under the student's finger.
    /// STEPS: fresh store; Get started; Skip; let the step's entry transition finish (1 s), then
    /// sample the frames of Continue and of the first role row for 2 s.
    /// EXPECTED: every sample equals the last (within half a point). Web: the role step is static,
    /// src/components/Welcome.tsx (Role).
    /// NOTE: `stepIn` slides each new step 12 pt in by design (WelcomeView.swift:1052-1058); that is
    /// the approved calm motion, not a jump (review ruling 16:25Z), so sampling starts after it.
    /// On the Mac the roles are a radio group, so only Continue is sampled there.
    /// SUSPECT: Apple/Features/Welcome/WelcomeView.swift:271-283 (body, `stepIn` use), :1054-1059
    /// (`stepIn`), RoleQuestion rows :601-630, `WelcomeScreen` bottom inset / stepHeight state.
    @MainActor
    func testRoleStepFramesNeverMove() {
        assertRoleStepIsStill(launch())
    }

    /// Same at the AX3 text size (backlog "1 Welcome": "repeat at AX3"). iPhone and iPad only: the
    /// content size launch argument is UIKit's.
    @MainActor
    func testRoleStepFramesNeverMoveAtAX3() throws {
        #if os(macOS)
        throw XCTSkip("The content size launch argument is iOS's.")
        #endif
        assertRoleStepIsStill(launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]))
    }

    @MainActor
    private func assertRoleStepIsStill(_ app: XCUIApplication) {
        continueAfterFailure = false
        welcome(app, through: ["Get started", "Skip"])
        let next = app.button(beginning: "Continue")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Banking'")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 1)
        var nextFrames: [CGRect] = [], rowFrames: [CGRect] = []
        let end = Date().addingTimeInterval(2)
        repeat {
            nextFrames.append(next.frame)
            if row.exists { rowFrames.append(row.frame) }
        } while Date() < end
        func still(_ frames: [CGRect]) -> Bool {
            guard let last = frames.last else { return true }
            return frames.allSatisfy { abs($0.minX - last.minX) < 0.5 && abs($0.minY - last.minY) < 0.5
                && abs($0.width - last.width) < 0.5 && abs($0.height - last.height) < 0.5 }
        }
        XCTAssertTrue(still(nextFrames), "Continue moved or resized while the role step settled: \(Set(nextFrames.map(\.debugDescription)))")
        XCTAssertTrue(still(rowFrames), "the role list moved or resized while the step settled: \(Set(rowFrames.map(\.debugDescription)))")
    }

    /// GUARD for backlog rows "Welcome date step: tapping the empty field and pressing Continue
    /// never saves a date the student didn't pick" and "iOS Welcome date: tapping the picked day
    /// again clears it and Continue disables" (review 014598f, 34bd3d3). Nothing is picked until the
    /// student picks: Continue is disabled on arrival; the Mac's "Today" link or the iOS calendar's
    /// day enables it; choosing the same iOS day again disables it. Web: src/components/Welcome.tsx:418-426
    /// (`disabled={!date}`).
    /// STEPS: fresh store; Get started; Skip; Continue (role); on the date step read Continue; pick
    /// today (Mac: "Today"; iPhone: the calendar's "<Month> <day>" cell); pick it again (iOS only).
    /// SUSPECT: Apple/Features/Welcome/WelcomeView.swift:337-343 (`.disabled(date.isEmpty)`) and
    /// :641-668 (`picker`), `Welcome.pick`.
    @MainActor
    func testDateStepContinueWaitsForAPick() throws {
        let app = launch()
        continueAfterFailure = false
        welcome(app, through: ["Get started", "Skip", "Continue"])
        let next = app.button(beginning: "Continue")
        XCTAssertTrue(app.button(beginning: "Not sure yet").waitForExistence(timeout: 30), "date step never appeared")
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertFalse(next.isEnabled, "Continue is enabled before any day is picked")

        let today = app.buttons["Today"]
        if today.waitForExistence(timeout: 3) {
            today.hit()
            XCTAssertTrue(next.becomes(enabled: true), "Today did not enable Continue")
            return
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMMM d"
        // "October 1" must not match "October 15" or the "October 2026" header.
        let pattern = ".*" + NSRegularExpression.escapedPattern(for: f.string(from: Date())) + "(?![0-9]).*"
        let day = app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES %@", pattern)).firstMatch
        try XCTSkipUnless(day.waitForExistence(timeout: 5), "today's cell not found in the calendar by label")
        day.hit()
        XCTAssertTrue(next.becomes(enabled: true), "picking today did not enable Continue")
        day.hit()
        XCTAssertTrue(next.becomes(enabled: false), "tapping the picked day again did not clear it")
    }
}

final class BreakItProgressGoalsUITests: XCTestCase {
    /// BREAKS (backlog "Edit goals", review home d0d83f5): Clear interview date must clear in one
    /// tap, and be a 44 pt target on touch screens. STEPS: Home; Add your interview; tap the empty
    /// date ("mm/dd/yyyy", sets today); tap "Clear interview date". EXPECTED: the date reads
    /// "mm/dd/yyyy" again (value None) and the clear button was at least 44 x 44. Web: the date input's
    /// own clear, src/components/report/Dashboard.tsx:188.
    /// SUSPECT: Apple/Features/Progress/DashboardView.swift:391-396 (`DateField`, `.pillButton(.quiet)`).
    @MainActor
    func testClearInterviewDateClearsInOneTap() {
        let app = launch()
        continueAfterFailure = false
        enterApp(app)
        openEditGoals(app)
        _ = app.reveal(dateField(app), aboveTabBar: false)
        tapEmptyDate(app)
        // Any element type, label or identifier: an icon-only button in a Form row (run 5), its
        // label joined with the row's ("Interview date, Clear interview date", f2461b1 + 18dd8de).
        let clear = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS 'Clear interview date' OR identifier == 'Clear interview date'")).firstMatch
        if !clear.waitForExistence(timeout: 5) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "Edit goals after tapping the empty date"
            shot.lifetime = .keepAlways
            add(shot)
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "Edit goals after tapping the empty date (element tree)"
            tree.lifetime = .keepAlways
            add(tree)
            XCTFail("tapping the empty date did not set one (no Clear; screenshot and tree attached)")
        }
        #if os(iOS)
        // Measured at the large detent: iOS 26 draws a medium-detent sheet inset and scaled about
        // 0.96, so every control in it reads small (the sheet's own Cancel and Save about 41 pt,
        // Clear 42.2, Home 3046b83 + 9e98219). The large detent is the sheet's own scale.
        let bar = app.navigationBars["Edit goals"]
        if bar.exists, bar.frame.minY > 150 {
            bar.swipeUp()
            let deadline = Date().addingTimeInterval(3)
            while bar.frame.minY > 150, Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
        }
        // 43.5: frames come back as 43.99999999999997 for a 44 pt control (break-it run 3).
        XCTAssertGreaterThanOrEqual(clear.frame.height, 43.5, "Clear interview date is \(clear.frame.height) pt tall")
        XCTAssertGreaterThanOrEqual(clear.frame.width, 43.5, "Clear interview date is \(clear.frame.width) pt wide")
        #endif
        clear.hit()
        XCTAssertTrue(dateField(app).waitForExistence(timeout: 5), "one tap on Clear did not empty the date")
    }

    /// GUARD for backlog rows 15 ("tapping mm/dd/yyyy sets today", port 014598f) and 27 ("Set date:
    /// the compact picker plus Clear works on Progress", port 05:14Z): a student whose interview is
    /// today taps the empty date once, Saves, and Home counts down to today. STEPS: Home; Add your
    /// interview; tap mm/dd/yyyy; Save. EXPECTED: "Interview today. Good luck." on Home
    /// (GoalsStore.swift:122; web src/lib/goals.ts).
    /// SUSPECT: Apple/Features/Progress/DashboardView.swift:398-405.
    @MainActor
    func testTodayInOneTapSavesAsTodayInterview() {
        let app = launch()
        continueAfterFailure = false
        enterApp(app)
        openEditGoals(app)
        tapEmptyDate(app)
        app.buttons["Save"].hit()
        let line = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Interview today'")).firstMatch
        XCTAssertTrue(app.navigationBars["Edit goals"].waitForNonExistence(timeout: 10), "Edit goals did not close on Save")
        app.toTop()
        XCTAssertTrue(app.reveal(line), "Home does not show \"Interview today. Good luck.\" after Save")
    }
}

final class BreakItProgressPlacementUITests: XCTestCase {
    /// Gets to the placement test's runner: a date of today (so the plan line offers the test), then
    /// the plan line's link and Start the test.
    @MainActor
    private func startTest(_ app: XCUIApplication) {
        openEditGoals(app)
        tapEmptyDate(app)
        app.buttons["Save"].hit()
        let link = app.shown("Plan it: take the placement test")
        XCTAssertTrue(app.navigationBars["Edit goals"].waitForNonExistence(timeout: 10), "Edit goals did not close on Save")
        app.toTop()
        if !app.reveal(link) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "Home after saving today as the interview date"
            shot.lifetime = .keepAlways
            add(shot)
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "Home after saving a date (element tree)"
            tree.lifetime = .keepAlways
            add(tree)
            XCTFail("Home has no \"Plan it: take the placement test\" line after saving a date; Home shows: \(app.planWords())")
        }
        link.hit()
        let start = app.button(beginning: "Start the test")
        XCTAssertTrue(start.waitForExistence(timeout: 10), "no start page")
        start.hit()
        XCTAssertTrue(app.buttons["Stop for now"].waitForExistence(timeout: 10), "the runner never showed")
    }

    /// BREAKS (backlog "Placement test runner on iPhone", review home d0d83f5): the tab bar hides
    /// while a question is up and returns on Stop for now; reopening resumes the same test (the line
    /// reads "Finish the placement test (0 of N)").
    /// STEPS: set today as the interview date; take the test; in the runner check the tab bar is
    /// gone; Stop for now; check the tab bar is back; open the plan line again.
    /// EXPECTED: no tab bar in the runner; tab bar on Progress; the line reads "Finish the placement
    /// test" and opens the runner again, with no start page (src/components/report/PlacementTest.tsx).
    /// SUSPECT: Apple/Features/Progress/PlacementTestView.swift:112-117 (`toolbarVisibility`) and :60-73.
    @MainActor
    func testRunnerHidesTheTabBarAndStopForNowResumes() throws {
        let app = launch()
        continueAfterFailure = false
        enterApp(app)
        try XCTSkipUnless(app.tabBars.firstMatch.waitForExistence(timeout: 10), "iPhone layout only")
        startTest(app)
        XCTAssertTrue(app.tabBars.firstMatch.goes(), "the tab bar is visible while a question is up")
        app.buttons["Stop for now"].hit()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10), "the tab bar did not return after Stop for now")
        let resume = app.shown("Finish the placement test")
        XCTAssertTrue(app.reveal(resume), "after Stop for now the plan line does not offer to finish the test")
        resume.hit()
        XCTAssertTrue(app.buttons["Stop for now"].waitForExistence(timeout: 10), "the line did not reopen the runner")
        XCTAssertFalse(app.button(beginning: "Start the test").exists, "resuming showed the start page")
    }

    /// BREAKS (same backlog row): I don't know and Submit answer stay above the keyboard.
    /// STEPS: take the test; the answer box is focused and the keyboard rises. EXPECTED: both buttons'
    /// bottoms are above the keyboard's top. SUSPECT: PlacementTestView.swift:127-137 (`answerBar`
    /// in `safeAreaBar`).
    @MainActor
    func testAnswerButtonsStayAboveTheKeyboard() throws {
        let app = launch()
        continueAfterFailure = false
        enterApp(app)
        startTest(app)
        let keyboard = app.keyboards.firstMatch
        try XCTSkipUnless(keyboard.waitForExistence(timeout: 5), "no software keyboard (hardware keyboard attached)")
        for title in ["I don’t know", "I don't know", "Submit answer"] {
            let b = app.button(beginning: title)
            guard b.exists else { continue }
            XCTAssertLessThanOrEqual(b.frame.maxY, keyboard.frame.minY + 0.5, "\(title) is covered by the keyboard")
        }
        XCTAssertTrue(app.button(beginning: "Submit answer").exists, "no Submit answer button while a question is up")
    }
}
