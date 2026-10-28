import XCTest

// Break-it, area 1 (Shell and navigation), UI tests.
//
// Needs identifier (the app has none; these tests find elements by label and type):
// - the question row's Open button in the Questions list ("question-row-<number>"; today the
//   label "Open question <number>", QuestionRow.swift:238)
// - the search tab bar item ("tab-search") and the profile button ("profile-button")
// - the Note sheet's text field ("note-field")

@MainActor
private func launch() -> XCUIApplication {
    let app = XCUIApplication()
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

    /// Any element with this label or identifier (a button, a menu item).
    func labelled(_ label: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR identifier == %@", label, label)).firstMatch
    }

    /// Anything showing `text` as its value or label.
    func shows(_ text: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", text, text)).firstMatch
    }

    /// The first question row's Open question button, which opens the question page (a tap on the
    /// row itself only shows its answer; the List's cells carry no label).
    var firstQuestionRow: XCUIElement {
        button(beginning: "Open question ")
    }

    /// A menu entry showing `text`, matched on its words and of any element type (run 5: iOS 26's
    /// menu rows were neither buttons nor menu items), so whatever the system adds doesn't hide it.
    func menuEntry(_ text: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ AND NOT label CONTAINS %@", text, "menu")).firstMatch
    }

    /// The question's … menu is open: its Add to set entry, there on every question, is shown.
    var moreMenuOpen: Bool { menuEntry("Add to set").exists }

    /// The iPhone question deck's quick-action tile showing `text` (Questions d416588: the tiles
    /// take the place of the … menu there), when one is on screen.
    func tile(_ text: String) -> XCUIElement? {
        buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).allElementsBoundByIndex.first { $0.isHittable }
    }

    /// The question page is up: its … menu (iPad, Mac) or the iPhone deck's quick actions.
    var questionPage: XCUIElement {
        descendants(matching: .any).matching(NSPredicate(
            format: "label == 'More actions' OR identifier == 'More actions' OR label BEGINSWITH 'Quick actions for'"
        )).firstMatch
    }
}

/// A fresh store shows the Welcome: Get started, Skip, Continue (role), Not sure yet, Go to Progress.
@MainActor
private func enterApp(_ app: XCUIApplication, _ test: XCTestCase) {
    test.continueAfterFailure = false
    for title in ["Get started", "Skip", "Continue", "Not sure yet", "Go to Progress"] {
        let step = app.button(beginning: title)
        XCTAssertTrue(step.waitForExistence(timeout: 30), "Welcome step \"\(title)\" never appeared.")
        step.hit()
    }
}

@MainActor
private func openQuestions(_ app: XCUIApplication) {
    // Waits: right after the Welcome the tab bar may still be on its way in.
    if app.tabBars.buttons["Questions"].waitForExistence(timeout: 10) {
        app.tabBars.buttons["Questions"].hit()
    } else {
        app.typeKey("2", modifierFlags: .command)
    }
}

final class BreakItShellSearchTabUITests: XCTestCase {
    /// BREAKS: on iPhone the Search tab's field must appear focused when the tab is chosen, Cancel
    /// must end the search but keep the Search tab (a83646a), and choosing Search again after
    /// another tab must bring the field back (backlog "1 Shell", review 05:03Z; break-it plan
    /// area 1 "The Search tab"). The second activation is the suspect: focus comes only from
    /// `searchPresented = true` in the tab selection setter (AppShell.swift).
    /// STEPS: enter the app; tap Search; check field + keyboard; tap Cancel; Search is still
    /// selected; tap Home, then Search again; check field + keyboard.
    /// EXPECTED: field with "Search your history" and the keyboard each time (web: the palette's
    /// field, src/components/search/SearchDialog.tsx:188); Cancel keeps the Search tab (a83646a).
    /// SUSPECT: Apple/Platform/AppShell.swift:686-713 (`CompactShell.selection`) and the
    /// `searchPresented` handling at :643-644 and :675-683.
    @MainActor
    func testSearchTabFieldCancelAndSecondTap() throws {
        let app = launch()
        enterApp(app, self)
        try XCTSkipUnless(app.tabBars.firstMatch.waitForExistence(timeout: 10), "iPhone layout only")
        let search = app.tabBars.buttons["Search"]
        let field = app.searchFields["Search your history"]

        search.hit()
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Search tab: no field")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "Search tab: field not focused")

        let cancel = app.buttons["Cancel"].waitForExistence(timeout: 3) ? app.buttons["Cancel"] : app.buttons["Close"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 2), "Search tab: no Cancel")
        cancel.hit()
        // Since a83646a (Search a plain fifth tab, clemente's design 77b469c) Cancel only ends the
        // search: the Search tab stays, the keyboard goes. Leaving by Home and coming back is the
        // second visit.
        XCTAssertTrue(search.isSelected, "Cancel left the Search tab")
        let home = app.tabBars.buttons["Home"]
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        home.hit()
        XCTAssertTrue(home.isSelected, "Home did not open from Search")

        search.hit()
        XCTAssertTrue(field.waitForExistence(timeout: 5), "second tap: the field did not come back")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "second tap: field not focused")
    }
}

final class BreakItShellProfileUITests: XCTestCase {
    /// BREAKS: the profile initials must be on every tab root (Home, Questions, AI Coach, Explore)
    /// and open Profile and settings; Close returns to the same tab (backlog "1 Shell", review
    /// 4b8f02e). Each root adds `ProfileBarItem()` on its own, so one missing or hidden by a bar
    /// layout (the Coach bar with its mode switch and New conversation) breaks it.
    /// STEPS: for each of the four tabs: tap it, tap the button labelled "...: profile and
    /// settings", see the "Profile and settings" bar, tap "Close profile".
    /// EXPECTED: the sheet opens and closes on the same selected tab (Features/More/ProfileMenu.swift
    /// header :26-27). Web: the sidebar footer button, src/components/sidebar/ProfileMenu.tsx.
    /// SUSPECT: Apple/Features/Progress/ReportCardView.swift:122, Questions/QuestionBankView.swift:528,
    /// Coach/CoachStartView.swift:152, More/ExploreView.swift:34.
    @MainActor
    func testProfileInitialsOnEveryTabRoot() throws {
        let app = launch()
        enterApp(app, self)
        try XCTSkipUnless(app.tabBars.firstMatch.waitForExistence(timeout: 10), "iPhone layout only")
        for tab in ["Home", "Questions", "AI Coach", "Explore"] {
            let item = app.tabBars.buttons[tab]
            XCTAssertTrue(item.waitForExistence(timeout: 5), "no \(tab) tab")
            item.hit()
            let profile = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "profile and settings")).firstMatch
            XCTAssertTrue(profile.waitForExistence(timeout: 5), "\(tab): no profile initials in the bar")
            profile.hit()
            XCTAssertTrue(app.navigationBars["Profile and settings"].waitForExistence(timeout: 5), "\(tab): profile did not open")
            let close = app.buttons["Close profile"]
            XCTAssertTrue(close.waitForExistence(timeout: 5), "\(tab): no Close profile")
            close.hit()
            XCTAssertTrue(app.tabBars.buttons[tab].waitForExistence(timeout: 5))
            XCTAssertTrue(app.tabBars.buttons[tab].isSelected, "\(tab): Close left the tab")
        }
    }
}

#if os(iOS)
final class BreakItShellBackUITests: XCTestCase {
    /// BREAKS: the edge swipe back from a question page (depth 1) must return to the Questions list
    /// with the tab bar back (the question page hides it, AppShell.swift:399-400). Backlog guard:
    /// break-it plan area 1 "Back and edge swipe at every depth"; native-spec chrome rule 3 "Back
    /// works everywhere".
    /// STEPS: enter; Questions; open the first question; drag from the left edge to mid-screen.
    /// EXPECTED: list shown, tab bar visible with Questions selected (AppShell.swift:34 "edge swipe at
    /// every depth"; web Back from a question: src/App.tsx question routes).
    /// SUSPECT: Apple/Platform/AppShell.swift:399-400 (`toolbarVisibility(.hidden, for: .tabBar)`)
    /// and :331-337 (`isFocusScreen`).
    @MainActor
    func testEdgeSwipeBackFromAQuestion() throws {
        let app = launch()
        enterApp(app, self)
        try XCTSkipUnless(app.tabBars.firstMatch.waitForExistence(timeout: 10), "iPhone layout only")
        openQuestions(app)
        let row = app.firstQuestionRow
        XCTAssertTrue(row.waitForExistence(timeout: 30), "no Open question button in the Questions list")
        row.tap()
        XCTAssertTrue(app.questionPage.waitForExistence(timeout: 10), "the question page did not open")

        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.5))
        edge.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        let questions = app.tabBars.buttons["Questions"]
        XCTAssertTrue(questions.waitForExistence(timeout: 5), "edge swipe did not bring the tab bar back")
        XCTAssertTrue(questions.isHittable, "edge swipe did not bring the tab bar back")
        XCTAssertTrue(questions.isSelected)
        XCTAssertTrue(row.waitForExistence(timeout: 5) && row.isHittable, "the list is not showing")
    }
}
#endif

/// ⌘1 to ⌘6, ⌘K and ⇧⌘O fired behind a Note sheet with unsaved text (backlog "1 Shell", review
/// 05:03Z; break-it plan area 1). Each command runs through the focused window's Router while the
/// sheet is up. On the Mac the shell builds only the destination showing (AppShell.swift:168-171),
/// so leaving Questions unmounts the question page and the sheet with the unsaved draft inside
/// (`NoteSheet`'s `@State` draft, QuestionDetailView.swift:1929-1941); ⌘K (Search builds no page
/// on the Mac, AppShell.swift:518-521) and ⇧⌘O navigate the same way.
/// EXPECTED (all three): the text is never lost: either still on screen after the command, or back
/// in the note's field when the student returns to the question.
/// SUSPECT: Apple/App/WSPPrepApp.swift:81-115 (`AppCommands`, enabled while a sheet is up), the
/// Mac's `mountedPages` (AppShell.swift:168-171), Features/Questions/QuestionDetailView.swift:1929.
final class BreakItShellCommandsBehindSheetUITests: XCTestCase {
    private let token = "unsavedmarkerzx"

    /// Opens the first question's note sheet and types `token`.
    @MainActor
    private func typeNote(_ app: XCUIApplication) {
        openQuestions(app)
        let row = app.firstQuestionRow
        XCTAssertTrue(row.waitForExistence(timeout: 30), "no Open question button in the Questions list")
        row.hit()
        XCTAssertTrue(app.questionPage.waitForExistence(timeout: 10), "the question page did not open")
        let leave: XCUIElement
        if let tile = app.tile("Leave a note") {
            // iPhone: the deck's tile, no menu.
            leave = tile
        } else {
            let more = app.labelled("More actions")
            XCTAssertTrue(more.waitForExistence(timeout: 10), "no More actions on the question page")
            more.hit()
            leave = app.menuEntry("Leave a note")
            // The bar can still be settling after the push: a tap that opened nothing gets one more.
            // Only when no menu is up: a second tap on an open menu lands on its last row (run 5).
            if !leave.waitForExistence(timeout: 3) && !app.moreMenuOpen { more.hit() }
        }
        if !leave.waitForExistence(timeout: 5) {
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "More actions menu (element tree)"
            tree.lifetime = .keepAlways
            add(tree)
            XCTFail("no Leave a note in the More actions menu (element tree attached)")
        }
        leave.hit()
        XCTAssertTrue(app.labelled("Cancel").waitForExistence(timeout: 5), "note sheet did not open")
        app.typeText(token)
        XCTAssertTrue(app.shows(token).waitForExistence(timeout: 5), "typed text not in the sheet")
    }

    /// After the command: on screen, or back in the note when the same (first) question is reopened.
    @MainActor
    private func assertTextKept(_ app: XCUIApplication, after command: String) {
        if app.shows(token).waitForExistence(timeout: 2) { return }
        app.typeKey("2", modifierFlags: .command)
        if !app.shows(token).waitForExistence(timeout: 3) {
            // iPhone: the deck's note tile.
            if let tile = app.tile("Edit your note") ?? app.tile("Leave a note") {
                tile.hit()
                XCTAssertTrue(app.shows(token).waitForExistence(timeout: 5), "\(command) behind the note sheet lost the unsaved text")
                return
            }
            var more = app.labelled("More actions")
            // ⌘2 on the destination showing goes to its list: reopen the same first question.
            if !more.waitForExistence(timeout: 5) {
                let row = app.firstQuestionRow
                if row.waitForExistence(timeout: 10) { row.hit() }
                more = app.labelled("More actions")
            }
            if more.waitForExistence(timeout: 5) {
                more.hit()
                let edit = app.menuEntry("Edit your note")
                let leave = app.menuEntry("Leave a note")
                if edit.waitForExistence(timeout: 2) { edit.hit() } else if leave.exists { leave.hit() }
            }
        }
        XCTAssertTrue(app.shows(token).waitForExistence(timeout: 5), "\(command) behind the note sheet lost the unsaved text")
    }

    @MainActor
    func testCommandOneBehindNoteSheetKeepsTheText() throws {
        let app = launch()
        enterApp(app, self)
        typeNote(app)
        app.typeKey("1", modifierFlags: .command)
        assertTextKept(app, after: "⌘1")
    }

    @MainActor
    func testCommandKBehindNoteSheetKeepsTheText() throws {
        let app = launch()
        enterApp(app, self)
        typeNote(app)
        app.typeKey("k", modifierFlags: .command)
        assertTextKept(app, after: "⌘K")
    }

    @MainActor
    func testNewConversationBehindNoteSheetKeepsTheText() throws {
        let app = launch()
        enterApp(app, self)
        typeNote(app)
        app.typeKey("o", modifierFlags: [.command, .shift])
        assertTextKept(app, after: "⇧⌘O")
    }
}

#if os(macOS)
final class BreakItShellMacSearchUITests: XCTestCase {
    /// BREAKS: on the Mac ⌘K must open the window toolbar's search field, focused (RegularShell's
    /// `searchStack`), after 81534ae moved the iPhone field behind `#if os(iOS)`.
    /// STEPS: enter the app; ⌘K; type a word. EXPECTED: a search field exists and holds the word.
    /// Note: a macOS UI test drives the real desktop; run it only when the Mac is free.
    @MainActor
    func testCommandKOpensTheToolbarSearch() {
        let app = launch()
        enterApp(app, self)
        app.typeKey("k", modifierFlags: .command)
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "⌘K showed no search field")
        app.typeText("EBITDA")
        XCTAssertEqual(field.value as? String, "EBITDA", "⌘K's search field did not take the typing (not focused)")
    }
}
#endif
