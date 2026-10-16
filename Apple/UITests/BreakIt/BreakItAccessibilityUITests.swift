import XCTest

// Break-it, area 7 (Accessibility), UI tests. Every test launches with `-UITestFreshStore` and no
// gateway, so only screens reachable without AI are used. Elements are found by label and type;
// no identifiers are needed. Dark is the app's own theme setting (`-theme dark` in the launch's
// argument domain, read by AppearanceStore through StoreFiles.defaults), so no device state leaks
// into later tests and it works on the Mac too.

@MainActor
private func launch(dark: Bool = false, largestType: Bool = false) -> XCUIApplication {
    let app = XCUIApplication()
    // Key-value pairs first: a bare flag before them would swallow the next key as its value.
    if largestType {
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    }
    if dark {
        app.launchArguments += ["-theme", "dark"]
    }
    app.launchArguments += ["-UITestFreshStore"]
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
}

private extension XCUIApplication {
    func button(beginning title: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }
}

/// Walks the fresh-store Welcome to Progress. `check` sees each step's button before it is tapped.
@MainActor
private func enterApp(_ app: XCUIApplication, _ test: XCTestCase, check: (@MainActor (XCUIElement, String) -> Void)? = nil) {
    test.continueAfterFailure = false
    for title in ["Get started", "Skip", "Continue", "Not sure yet", "Go to Progress"] {
        let step = app.button(beginning: title)
        XCTAssertTrue(step.waitForExistence(timeout: 30), "Welcome step \"\(title)\" never appeared.")
        check?(step, title)
        step.hit()
    }
}

@MainActor
private func openQuestions(_ app: XCUIApplication) {
    #if os(iOS)
    // Waits for the tab bar: right after the welcome it may not be there yet, and the ⌘2 fallback
    // does nothing on a phone with no keyboard (run 5 stayed on Home). The iPad sidebar row is a
    // button named Questions too.
    let tab = app.tabBars.buttons["Questions"].waitForExistence(timeout: 10)
        ? app.tabBars.buttons["Questions"] : app.buttons["Questions"].firstMatch
    XCTAssertTrue(tab.waitForExistence(timeout: 5), "no Questions tab or sidebar row")
    tab.hit()
    #else
    app.typeKey("2", modifierFlags: .command)
    #endif
}

#if os(iOS)
/// Scrolls the iPhone Home list slowly until `element` is on screen (its rows are lazy).
@MainActor
private func reveal(_ element: XCUIElement, in app: XCUIApplication, tries: Int = 12) -> Bool {
    for _ in 0..<tries {
        if element.exists && element.isHittable { return true }
        app.swipeUp(velocity: .slow)
    }
    return element.exists && element.isHittable
}
#endif

final class BreakItAccessibilityTargetsUITests: XCTestCase {
    /// GUARDS backlog row "7 Accessibility: every .pillButton on iPhone and iPad has a hit area of
    /// at least 44 pt tall (frame check in a UI test)" (review ef8acad). The quiet pill ("Skip",
    /// "Not sure yet") is the suspect: a custom PrimitiveButtonStyle with a 44 pt label frame
    /// inside a borderless button, so the real frame may come out shorter.
    /// STEPS: walk every Welcome step; before each tap read the button's frame.
    /// EXPECTED: height >= 44 on iPhone (src/index.css:2251-2255, 44px touch targets on phones).
    /// SUSPECT: Apple/Shared/Design/ButtonStyles.swift:57-67 (TouchTargetBorderless).
    @MainActor
    func testEveryWelcomePillIsAtLeast44Tall() throws {
        #if os(iOS)
        let app = launch()
        enterApp(app, self) { button, title in
            // 43.5: frames come back as 43.99999999999997 for a 44 pt control.
            XCTAssertGreaterThanOrEqual(button.frame.height, 43.5, "\"\(title)\" is \(button.frame.height) pt tall")
        }
        #else
        throw XCTSkip("44 pt touch targets are an iPhone and iPad rule; the Mac keeps the system size.")
        #endif
    }

    /// GUARDS backlog rows "6 Progress: iPhone 17e: tap the outer edge (within 44 pt) of Home's
    /// level info button" (review home d0d83f5) and "7 Accessibility: every .pillButton ... at
    /// least 44 pt tall" (review ef8acad). Both are quiet pills on Home.
    /// STEPS: finish Welcome; on Home scroll to "Edit goals", then to "How your level is worked
    /// out"; read their frames.
    /// EXPECTED: Edit goals at least 44 tall; the icon-only info button at least 44 x 44
    /// (src/index.css:2251-2258, 44px min-height and min-width for buttons on phones).
    /// SUSPECT: Apple/Features/Progress/DashboardView.swift:171-172, ReportCardView.swift:627-631,
    /// through Shared/Design/ButtonStyles.swift:57-67.
    @MainActor
    func testHomeQuietPillsAre44Pt() throws {
        #if os(iOS)
        let app = launch()
        enterApp(app, self)
        let edit = app.buttons["Edit goals"]
        XCTAssertTrue(reveal(edit, in: app), "Edit goals is not on Home")
        // 43.5: frames come back as 43.99999999999997 for a 44 pt control (break-it run 3).
        XCTAssertGreaterThanOrEqual(edit.frame.height, 43.5, "Edit goals is \(edit.frame.height) pt tall")
        // Any element type, CONTAINS: in a list section header the label can come back joined with
        // the header's, or as a non-button. Stop as soon as it or its panel's heading is in the tree
        // (the list is lazy: once scrolled past, both leave it; 25c54e3 + 052044c ended at By topic).
        let info = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'How your level is worked out'")).firstMatch
        let heading = app.staticTexts["Your level"]
        for _ in 0..<30 where !info.exists && !heading.exists { app.swipeUp(velocity: .slow) }
        for _ in 0..<4 where info.exists && !info.isHittable { app.swipeUp(velocity: .slow) }
        if !info.exists {
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "Home at Your level (element tree)"
            tree.lifetime = .keepAlways
            add(tree)
            XCTFail(heading.exists
                ? "Your level is on screen but its info button is not exposed to accessibility (tree attached)"
                : "Never reached Your level on Home (tree attached)")
        }
        XCTAssertGreaterThanOrEqual(info.frame.width, 43.5, "info button is \(info.frame.width) pt wide")
        XCTAssertGreaterThanOrEqual(info.frame.height, 43.5, "info button is \(info.frame.height) pt tall")
        #else
        throw XCTSkip("iPhone and iPad rule.")
        #endif
    }
}

final class BreakItAccessibilityLabelsUITests: XCTestCase {
    /// BREAKS (suspected): the iPhone Questions search is a plain TextField with the
    /// `.isSearchField` trait added; it may not surface as a search field to VoiceOver.
    /// STEPS: finish Welcome; Questions tab; look for a search field labelled "Search ...".
    /// EXPECTED: a search field labelled "Search your list" or "Search all questions"
    /// (src/components/shared/ListSearch.tsx:18,23, `type="search"` with its aria-label; plan area 7,
    /// "VoiceOver labels and traits (tabs, search field, toggles)", break-it-plan.md:58).
    /// SUSPECT: Apple/Features/Questions/QuestionBankView.swift:913-926.
    @MainActor
    func testQuestionsSearchIsASearchField() throws {
        #if os(iOS)
        let app = launch()
        enterApp(app, self)
        try XCTSkipUnless(app.tabBars.firstMatch.waitForExistence(timeout: 10), "The in-page search is the iPhone layout")
        openQuestions(app)
        let field = app.searchFields.matching(NSPredicate(format: "label BEGINSWITH %@", "Search ")).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 15), "No element of type search field is labelled \"Search ...\" on Questions")
        #else
        throw XCTSkip("iPhone layout.")
        #endif
    }

    /// GUARD (clemente's card 22:12Z, "Menu"): on iPhone the five view tabs are the system menu
    /// picker, not segments, and every choice reads its full name (backlog "2 Questions: VoiceOver
    /// on the view tabs at 375 pt reads All questions and My questions", review questions 7eaa1cb;
    /// src/components/questions/QuestionBank.tsx:636-641 keeps the full name for screen readers).
    /// STEPS: Questions tab on iPhone at the default size; open the view menu.
    /// EXPECTED: no segmented control; the menu lists "All questions" and "My questions".
    /// SUSPECT: Apple/Features/Questions/QuestionBankView.swift:551-578.
    @MainActor
    func testViewTabsAreAMenuWithFullNamesOnIPhone() throws {
        #if os(iOS)
        let app = launch()
        enterApp(app, self)
        try XCTSkipIf(isRegularWidth(app), "The menu is the iPhone layout")
        openQuestions(app)
        XCTAssertFalse(app.segmentedControls.firstMatch.waitForExistence(timeout: 5), "the view tabs are segments on iPhone; clemente chose the menu")
        let all = ["Your list", "All questions", "My questions", "Sets", "Paper LBO"]
        // The menu button reads the tab showing as its label or value, or "Questions, <tab>". Not
        // `label == 'Questions'`: that is also the tab bar's Questions tab.
        // A menu Picker can come back as a button, a pop-up button or a menu button.
        let kinds = [XCUIElement.ElementType.button, .popUpButton, .menuButton].map { NSNumber(value: $0.rawValue) }
        let menu = app.descendants(matching: .any).matching(NSPredicate(
            format: "elementType IN %@ AND (label IN %@ OR value IN %@ OR label BEGINSWITH 'Questions, ')", kinds, all, all
        )).firstMatch
        if !menu.waitForExistence(timeout: 15) {
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "Questions page element tree"
            tree.lifetime = .keepAlways
            add(tree)
            XCTFail("no view menu on the Questions page (element tree attached)")
        }
        menu.tap()
        XCTAssertTrue(app.buttons["All questions"].waitForExistence(timeout: 5), "the menu does not read \"All questions\"")
        XCTAssertTrue(app.buttons["My questions"].exists, "the menu does not read \"My questions\"")
        #else
        throw XCTSkip("The view menu is the iPhone layout.")
        #endif
    }

    @MainActor
    private func isRegularWidth(_ app: XCUIApplication) -> Bool {
        app.windows.firstMatch.frame.width >= 700
    }
}

final class BreakItAccessibilityAuditUITests: XCTestCase {
    /// BREAKS (suspected): the system accessibility audit (contrast, clipped text, hit regions,
    /// Dynamic Type, element descriptions) reports issues on Home in light.
    /// STEPS: finish Welcome; audit Home with nothing excused.
    /// EXPECTED: no issues (plan area 7, break-it-plan.md:58, "performAccessibilityAudit() on every
    /// screen, in light and dark").
    /// SUSPECT: Apple/Features/Progress/DashboardView.swift, ReportCardView.swift.
    @MainActor
    func testHomePassesTheAuditInLight() throws {
        let app = launch()
        enterApp(app, self)
        try auditNamingEachIssue(app, self)
    }

    /// BREAKS (suspected): Home fails the audit in the dark theme (contrast of muted tokens on
    /// dark surfaces).
    /// STEPS: launch with the Dark theme; finish Welcome; audit Home.
    /// EXPECTED: no issues (break-it-plan.md:58; backlog "7 Accessibility: every 014598f item above
    /// in light and dark").
    /// SUSPECT: Apple/Features/Progress/DashboardView.swift, ReportCardView.swift, Shared/Design tokens.
    @MainActor
    func testHomePassesTheAuditInDark() throws {
        let app = launch(dark: true)
        enterApp(app, self)
        try auditNamingEachIssue(app, self)
    }

    /// BREAKS (suspected): Questions fails the audit at the largest Dynamic Type (clipped or
    /// truncated text, overlapping hit regions in the view tabs, tag toggles and rows).
    /// STEPS: launch with AX XXXL text; finish Welcome; open Questions; audit.
    /// EXPECTED: no issues (break-it-plan.md:58, "at the largest Dynamic Type").
    /// SUSPECT: Apple/Features/Questions/QuestionBankView.swift, QuestionRow.swift.
    @MainActor
    func testQuestionsPassesTheAuditAtLargestDynamicType() throws {
        #if os(iOS)
        let app = launch(largestType: true)
        enterApp(app, self)
        openQuestions(app)
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 30), "The question bank never loaded.")
        try auditNamingEachIssue(app, self)
        #else
        throw XCTSkip("The Dynamic Type launch argument is an iOS setting.")
        #endif
    }

    /// BREAKS (suspected): Questions in the dark theme fails text contrast (Bankers' Green and
    /// muted tokens on the dark surfaces).
    /// STEPS: launch with the Dark theme; finish Welcome; Questions; audit.
    /// EXPECTED: no issues (break-it-plan.md:58; backlog "7 Accessibility: every 014598f item above
    /// in light and dark").
    /// SUSPECT: Apple/Shared/Design colour tokens used by QuestionRow / QuestionBankView.
    @MainActor
    func testQuestionsPassesTheAuditInDark() throws {
        let app = launch(dark: true)
        enterApp(app, self)
        openQuestions(app)
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 30), "The question bank never loaded.")
        try auditNamingEachIssue(app, self)
    }

    /// BREAKS (suspected): the Welcome's first screen fails the audit at the largest Dynamic Type
    /// (the footer buttons clip or overlap).
    /// STEPS: launch with AX XXXL text; audit the first Welcome step.
    /// EXPECTED: no issues (break-it-plan.md:58, "at the largest Dynamic Type"; backlog "1 Welcome
    /// ... repeat at AX3", review home c5ee332).
    /// SUSPECT: Apple/Features/Welcome/WelcomeView.swift:233-234.
    @MainActor
    func testWelcomePassesTheAuditAtLargestDynamicType() throws {
        #if os(iOS)
        let app = launch(largestType: true)
        XCTAssertTrue(app.button(beginning: "Get started").waitForExistence(timeout: 30))
        // clemente excused the headline's "partially unsupported" (decision card, 08:06Z 10-16): it
        // is display type that grows to xxxLarge and holds there so "Interview" never breaks
        // mid-word (P-70). Only that issue on that one element; its size issues still fail.
        try auditNamingEachIssue(app, self) { issue in
            issue.auditType == .dynamicType
                && issue.element?.label == "Welcome to Wall Street Prep Interview Prep."
                && "\(issue.compactDescription) \(issue.detailedDescription)".localizedCaseInsensitiveContains("partially")
        }
        #else
        throw XCTSkip("The Dynamic Type launch argument is an iOS setting.")
        #endif
    }
}

/// The system audit, with each issue recorded as its own failure naming the element (label,
/// identifier, frame) and the audit's description, so a run says what to fix. iOS 26's audit also
/// reports elements of tabs that aren't showing, which the accessibility tree doesn't hold (the Mac
/// checked "Start drill" from Home with Questions showing, 23:24Z): an issue whose element doesn't
/// exist on screen, or can't be reached there, is skipped, and logged.
///
/// Any failure attaches the screen and the element tree: an issue with no element (break-it on
/// 3d8624c, Questions in dark: "Hit area is too small", no element) can only be found from those.
@MainActor
private func auditNamingEachIssue(
    _ app: XCUIApplication, _ test: XCTestCase,
    excusing excused: @escaping (XCUIAccessibilityAuditIssue) -> Bool = { _ in false }
) throws {
    // Attached before the first failure is recorded, not after: with continueAfterFailure off the
    // failure ends the test at once (break-it on 01d5fa0 + 18dd8de attached nothing).
    var attached = false
    func attach() {
        guard !attached else { return }
        attached = true
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Audit failure: screen"
        shot.lifetime = .keepAlways
        test.add(shot)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "Audit failure: element tree"
        tree.lifetime = .keepAlways
        test.add(tree)
    }
    try app.performAccessibilityAudit { issue in
        if let ghost = issue.element, !ghost.exists || !ghost.isHittable {
            print("Audit skipped an element not on screen: '\(ghost.label)'. \(issue.compactDescription)")
            return true
        }
        // A navigation bar item keeps its size at every text size by design; the HIG's answer is
        // the large content viewer, which the profile button has (ProfileMenu.swift, P-66). Only
        // its Dynamic Type issue is excused (by its label, or its initials in the top bar), nothing else.
        if issue.auditType == .dynamicType, let bar = issue.element,
           bar.label.hasSuffix("profile and settings") || (bar.label.count <= 2 && bar.frame.maxY < 140) {
            print("Audit excused the bar's profile button (large content viewer): '\(bar.label)'.")
            return true
        }
        // An owner-approved exemption, scoped by the calling test.
        if excused(issue) {
            print("Audit excused by owner decision: '\(issue.element?.label ?? "")'. \(issue.compactDescription)")
            return true
        }
        attach()
        let element = issue.element.map { "'\($0.label)' id '\($0.identifier)' at \($0.frame)" } ?? "no element"
        XCTFail("\(issue.compactDescription): \(element). \(issue.detailedDescription)")
        return true
    }
}
