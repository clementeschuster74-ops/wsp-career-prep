import XCTest

// Break-it, area 8 (Web parity of behaviour and copy), UI tests.
//
// Needs identifier (the app has none; these tests find elements by label and type):
// - the profile button ("profile-button"), the sidebar's Books row ("sidebar-books"),
//   the Books page's empty-state text ("books-empty-blurb")
// - the profile sheet's role rows ("role-<name>") and the "Dark theme" switch ("dark-theme-switch")

@MainActor
private func launch() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments += ["-UITestFreshStore"]
    app.launch()
    return app
}

private extension XCUIElement {
    /// A tap on iPhone and iPad, a click on the Mac (`tap()` is not in the macOS SDK).
    func parityHit() {
        #if os(macOS)
        click()
        #else
        tap()
        #endif
    }

    /// Anything under this element showing `text` as its label, or a static text showing it as its
    /// value. The value is only read on static texts: a Mac switch or radio's value is a number,
    /// and CONTAINS on a number throws.
    func parityShows(_ text: String) -> XCUIElement {
        descendants(matching: .any)
            .matching(NSPredicate(
                format: "label CONTAINS %@ OR (elementType == %@ AND value CONTAINS %@)",
                text, NSNumber(value: XCUIElement.ElementType.staticText.rawValue), text
            )).firstMatch
    }

    /// Anything under this element labelled exactly `label`.
    func parityAny(_ label: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }
}

/// A fresh store shows the Welcome. Skip the name, keep the default role, skip the date.
@MainActor
private func skipThroughWelcome(_ app: XCUIApplication, _ test: XCTestCase) {
    test.continueAfterFailure = false
    for title in ["Get started", "Skip", "Continue", "Not sure yet", "Go to Progress"] {
        let step = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(step.waitForExistence(timeout: 30), "Welcome step \"\(title)\" never appeared.")
        step.parityHit()
    }
}

#if os(iOS)
/// Scrolls a list up until `element` exists, at most `swipes` times (`swipeUp()` is iOS only).
@MainActor
private func reveal(_ element: XCUIElement, in app: XCUIApplication, swipes: Int = 8) {
    var left = swipes
    while !element.exists && left > 0 {
        app.swipeUp()
        left -= 1
    }
}
#endif

private let roles = [
    "Investment Banking", "Private Equity", "Restructuring",
    "Hedge Fund / Equity Research", "Corporate FP&A", "Sales & Trading",
]

final class BreakItParityBooksUITests: XCTestCase {
    /// BREAKS: on iPad and Mac the Books page never says "Your book library is empty." The web's
    /// Books page says both lines (the card: icon, "No books loaded", "Your book library is
    /// empty."). Apple/docs/web-fixes.md (row "Books, every width") drops the second line on the
    /// page because it is "Explore's Books row, one tap before", but Explore is an iPhone tab only:
    /// the iPad and Mac sidebar rows (Books under Explore) carry no blurb, so the sentence is
    /// shown nowhere on those platforms. FEATURES RB-13 lists both strings as built.
    /// STEPS: skip through Welcome; on iPad or Mac choose Books in the sidebar.
    /// EXPECTED: "No books loaded" and "Your book library is empty." both on screen (web:
    /// src/App.tsx:292-298 passes message "No books loaded"; src/components/home/PlaceholderPage.tsx
    /// renders the blurb from src/data/nav.ts:61-66 under it). iPhone is skipped: its Explore row
    /// shows the sentence.
    /// SUSPECT: Apple/Shared/Components/PlaceholderPage.swift:21-30 (shows the message only) and
    /// Apple/Platform/Sidebar.swift (rows have no blurb).
    @MainActor
    func testBooksPageSaysTheLibraryIsEmptyOnRegularWidth() throws {
        let app = launch()
        skipThroughWelcome(app, self)
        try XCTSkipIf(app.tabBars.firstMatch.waitForExistence(timeout: 10), "iPhone: Explore's row shows the blurb")
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        let books = window.parityAny("Books")
        XCTAssertTrue(books.waitForExistence(timeout: 10), "no Books row in the sidebar (needs identifier)")
        books.parityHit()
        XCTAssertTrue(window.parityShows("No books loaded").waitForExistence(timeout: 10), "Books page did not open")
        XCTAssertTrue(
            window.parityShows("Your book library is empty.").exists,
            "the Books page (and the sidebar row) never say \"Your book library is empty.\""
        )
    }
}

final class BreakItParityProfileUITests: XCTestCase {
    /// GUARD for backlog row "8 Parity, Mac 05:47Z": skip the name step on Welcome. The profile
    /// button, footer and sheet show the web's placeholder "John Doe" (src/lib/student.ts:6) and its
    /// role, exactly as the web, and nothing else is invented (no "Student", no blank name).
    /// STEPS: Welcome: Get started, Skip, Continue, Not sure yet, Go to Progress; then find the
    /// profile button, and on iPhone and iPad open it.
    /// EXPECTED: the button is labelled "John Doe, Investment Banking: profile and settings"
    /// (src/components/sidebar/ProfileMenu.tsx:53 aria-label `${name}, ${role}: profile and
    /// settings`); the sheet or popover shows "John Doe", "Preparing for Investment Banking ·
    /// Focused", "Joined" and "Wall Street Prep University" (ProfileMenu.tsx:88-101, student.ts:8).
    /// SUSPECT: Apple/Features/More/ProfileMenu.swift:63 (label) and :230-245 (ProfileDetails);
    /// passes today, guards the row.
    @MainActor
    func testSkippedNameShowsJohnDoeInTheProfile() {
        let app = launch()
        skipThroughWelcome(app, self)
        let button = app.buttons
            .matching(NSPredicate(format: "label == %@", "John Doe, Investment Banking: profile and settings")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 15), "no \"John Doe, Investment Banking: profile and settings\" button")
        #if os(iOS)
        button.tap()
        XCTAssertTrue(app.parityShows("John Doe").waitForExistence(timeout: 5), "the profile does not name John Doe")
        XCTAssertTrue(app.parityShows("Preparing for Investment Banking · Focused").exists)
        XCTAssertTrue(app.parityShows("Wall Street Prep University").exists)
        XCTAssertTrue(app.parityShows("Joined").exists)
        #endif
    }

    /// GUARD for backlog row "8 Parity, port 014598f": the profile sheet on iPhone shows the role and
    /// Depth as checkmark rows and the Dark theme as a switch, in the web's order with its copy.
    /// STEPS: skip through Welcome; open the profile from Home; scroll to each section.
    /// EXPECTED: the six roles (src/data/curriculum.ts:78-85), "Questions, your plan and Progress
    /// follow this role.", Depth "Focused" and "Comprehensive" with their descriptions
    /// (src/lib/role.ts:7-14), a switch labelled "Dark theme" (ProfileMenu.tsx:154-159), then the
    /// About notices.
    /// SUSPECT: Apple/Features/More/ProfileMenu.swift:166-200 (ProfileSections); passes today.
    #if os(iOS)
    @MainActor
    func testProfileSheetShowsRolesDepthAndDarkThemeSwitch() throws {
        let app = launch()
        skipThroughWelcome(app, self)
        try XCTSkipUnless(app.tabBars.firstMatch.waitForExistence(timeout: 10), "iPhone sheet only")
        let button = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "profile and settings")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        XCTAssertTrue(app.navigationBars["Profile and settings"].waitForExistence(timeout: 5))

        for role in roles {
            let row = app.parityAny(role)
            reveal(row, in: app)
            XCTAssertTrue(row.exists, "no role row \"\(role)\"")
        }
        for text in [
            "Questions, your plan and Progress follow this role.",
            "Always- and usually-asked questions for your role.",
            "Adds the questions that sometimes come up.",
        ] {
            let line = app.parityShows(text)
            reveal(line, in: app)
            XCTAssertTrue(line.exists, "missing \"\(text)\"")
        }
        let dark = app.switches["Dark theme"]
        reveal(dark, in: app)
        XCTAssertTrue(dark.exists, "no \"Dark theme\" switch")
        let about = app.parityShows("AI Coach can make mistakes. Double-check important answers.")
        reveal(about, in: app)
        XCTAssertTrue(about.exists, "About lacks the web's Coach notice")
    }
    #endif
}

#if os(macOS)
final class BreakItParityMacSettingsUITests: XCTestCase {
    /// GUARD for backlog row "8 Parity, port 014598f": Mac Settings (⌘,) › Profile and settings uses
    /// radio groups for the role and Depth and a switch for Dark theme, as the web's card does with
    /// radios and a switch (ProfileMenu.tsx:102-159), and Depth's two-line options stay readable and
    /// selectable (backlog "port 05:14Z").
    /// STEPS: skip through Welcome; press ⌘,; read the Settings window; click "Comprehensive".
    /// EXPECTED: two radio groups (Preparing for: six roles; Depth: Focused and Comprehensive), a
    /// "Dark theme" control, and after the click the Settings window's profile line reads
    /// "Preparing for Investment Banking · Comprehensive" (Details, ProfileMenu.tsx:88-92).
    /// SUSPECT: Apple/Features/More/ProfileMenu.swift:305-345 (ProfileChoice, .radioGroup);
    /// passes today, guards the row.
    @MainActor
    func testSettingsProfileUsesRadioGroupsAndDepthIsSelectable() {
        let app = launch()
        skipThroughWelcome(app, self)
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.radioGroups.firstMatch.waitForExistence(timeout: 10), "Settings shows no radio group")
        XCTAssertGreaterThanOrEqual(app.radioGroups.count, 2, "role and Depth should each be a radio group")
        for role in roles {
            XCTAssertTrue(
                app.radioButtons.matching(NSPredicate(format: "label BEGINSWITH %@", role)).firstMatch.exists,
                "no radio for \(role)"
            )
        }
        let focused = app.radioButtons.matching(NSPredicate(format: "label BEGINSWITH %@", "Focused")).firstMatch
        let comprehensive = app.radioButtons.matching(NSPredicate(format: "label BEGINSWITH %@", "Comprehensive")).firstMatch
        XCTAssertTrue(focused.exists && comprehensive.exists, "Depth radios missing")
        comprehensive.click()
        XCTAssertTrue(
            app.parityShows("Preparing for Investment Banking · Comprehensive").waitForExistence(timeout: 5),
            "choosing Comprehensive did not change the profile line"
        )
        XCTAssertTrue(
            app.switches["Dark theme"].exists || app.checkBoxes["Dark theme"].exists,
            "no Dark theme switch in Settings"
        )
    }
}
#endif
