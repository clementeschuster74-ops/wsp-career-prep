import XCTest

// Break-it, area 3 (Question page and drill), UI tests.
//
// Needs identifier (the app has none; these tests find elements by label and type):
// - the question row's Open button in the Questions list ("question-row-<number>"; today the
//   label "Open question <number>", QuestionRow.swift:238)
// - the question page's "More actions" menu ("question-more")
// - the Note sheet's field ("note-field") and its Cancel button ("note-cancel")
// - the Report sheet's reason rows ("report-reason-<reason>") and Send ("report-send")

@MainActor
private func launch() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments += ["-UITestFreshStore"]
    app.launch()
    return app
}

private extension XCUIApplication {
    func button(beginning title: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    func any(_ label: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR identifier == %@", label, label)).firstMatch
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

    /// The note field is a vertical TextField: a text view on iOS, a text field on the Mac.
    /// The text field on screen: the first hittable one, since cards off screen (the deck's
    /// neighbours) keep their own fields in the tree (break-it 791ddaf: a hidden TextView matched).
    var textEntry: XCUIElement {
        for query in [textViews, textFields] {
            if let shown = query.allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable }) { return shown }
        }
        return textViews.firstMatch.exists ? textViews.firstMatch : textFields.firstMatch
    }
}

/// A fresh store shows the Welcome: Get started, Skip, Continue (role), Not sure yet, Go to Progress.
@MainActor
private func enterApp(_ app: XCUIApplication, _ test: XCTestCase) {
    test.continueAfterFailure = false
    for title in ["Get started", "Skip", "Continue", "Not sure yet", "Go to Progress"] {
        let step = app.button(beginning: title)
        XCTAssertTrue(step.waitForExistence(timeout: 30), "Welcome step \"\(title)\" never appeared.")
        step.tap()
    }
}

/// Questions tab (⌘2 on the Mac, View menu order), the first row's Open question button (a tap
/// on the row itself only shows its answer, and the List's first cell is the page header), then
/// the question page's "More actions" menu is open on `item` (on iPhone, the deck's tile is tapped).
@MainActor
private func openMoreItem(_ item: String, _ app: XCUIApplication, _ test: XCTestCase) {
    #if os(iOS)
    // iOS 26's tab bar may not answer to `tabBars`; its Questions tab is a button either way.
    let tab = app.tabBars.buttons["Questions"].exists ? app.tabBars.buttons["Questions"] : app.buttons["Questions"].firstMatch
    XCTAssertTrue(tab.waitForExistence(timeout: 10), "No Questions tab.")
    tab.tap()
    #else
    app.typeKey("2", modifierFlags: .command)
    #endif
    let open = app.button(beginning: "Open question ")
    XCTAssertTrue(open.waitForExistence(timeout: 30), "The question list never loaded.")
    open.tap()
    XCTAssertTrue(app.questionPage.waitForExistence(timeout: 15), "The question page never opened.")
    // iPhone: the deck's tile, no menu.
    if let tile = app.tile(item) {
        tile.tap()
        return
    }
    let more = app.any("More actions")
    XCTAssertTrue(more.waitForExistence(timeout: 15), "The question page never showed its More actions menu.")
    more.tap()
    let entry = app.menuEntry(item)
    // The bar can still be settling after the push: a tap that opened nothing gets one more.
    // Only when no menu is up: a second tap on an open menu lands on its last row (run 5 opened
    // Report a problem on every screen that way).
    if !entry.waitForExistence(timeout: 3) && !app.moreMenuOpen { more.tap() }
    if !entry.waitForExistence(timeout: 10) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "More actions menu without \(item)"
        shot.lifetime = .keepAlways
        test.add(shot)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "More actions menu (element tree)"
        tree.lifetime = .keepAlways
        test.add(tree)
        let shown = app.buttons.allElementsBoundByIndex.prefix(40).map { $0.label }.filter { !$0.isEmpty }
        XCTFail("\"\(item)\" is not in the More actions menu; buttons on screen: \(shown)")
    }
    entry.tap()
}

final class BreakItDrillNoteSheetUITests: XCTestCase {
    /// BREAKS: with text typed in the Note sheet, Cancel closes the sheet and throws the text away
    /// with no question. The sheet blocks the swipe (`interactiveDismissDisabled(draft != note)`)
    /// to protect the draft, but its own Cancel button drops it silently, so the protection only
    /// catches the stray gesture and not the deliberate tap that is just as easy to hit.
    /// STEPS: enter the app; Questions; open the first question; More actions; Leave a note; type a
    /// line; tap Cancel.
    /// EXPECTED: not a silent loss: either the sheet stays up or a confirmation (a "Discard"
    /// button) appears. The web's note dialog has no guard (QuestionDetail.tsx:798-845), so this
    /// follows the native sheet's own contract: the swipe is blocked for a dirty draft, Cancel must
    /// not undo that. (Backlog area 3: "Note sheet dirty-dismiss".)
    /// SUSPECT: Apple/Features/Questions/QuestionDetailView.swift:1985 (Cancel calls
    /// `dismiss()` whatever the draft) and :1996 (`interactiveDismissDisabled`).
    @MainActor
    func testCancelWithTypedNoteDoesNotDiscardSilently() {
        let app = launch()
        enterApp(app, self)
        openMoreItem("Leave a note", app, self)
        // The sheet's Save (its confirmation action) marks it on screen; the page has no Save.
        let save = app.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 10), "The Note sheet never appeared.")
        let field = app.textEntry
        XCTAssertTrue(field.waitForExistence(timeout: 10), "The note field never appeared.")
        field.tap()
        field.typeText("Synthetic note to keep")

        app.buttons["Cancel"].tap()
        Thread.sleep(forTimeInterval: 1.5)

        let stillThere = save.exists
        let asked = app.button(beginning: "Discard").exists
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Note sheet after Cancel with typed text"
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertTrue(stillThere || asked, "Cancel closed the Note sheet and dropped the typed note without asking.")
    }
}

final class BreakItDrillReportUITests: XCTestCase {
    /// GUARDS the backlog row "Report a problem: ... Send stays disabled until one is picked"
    /// (area 3, port 014598f). Should pass today.
    /// STEPS: enter the app; Questions; open the first question; More actions; Report a problem.
    /// EXPECTED: Send is disabled with no reason picked; picking "Incorrect answer" enables it.
    /// Source: the backlog row above (the port's native decision); the web ignores a Send with no
    /// reason instead (src/components/questions/ReportProblem.tsx:129).
    /// SUSPECT: Apple/Features/Questions/ReportProblemSheet.swift:367 (`.disabled(model.reason == nil ...)`).
    @MainActor
    func testSendWaitsForAReason() {
        let app = launch()
        enterApp(app, self)
        openMoreItem("Report a problem", app, self)
        let send = app.buttons["Send"]
        XCTAssertTrue(send.waitForExistence(timeout: 10), "The Report sheet never showed Send.")
        XCTAssertFalse(send.isEnabled, "Send was enabled with no reason chosen.")

        let reason = app.any("Incorrect answer")
        XCTAssertTrue(reason.waitForExistence(timeout: 5), "The reasons never appeared.")
        reason.tap()
        XCTAssertTrue(send.isEnabled, "Send stayed disabled after a reason was chosen.")
    }
}
