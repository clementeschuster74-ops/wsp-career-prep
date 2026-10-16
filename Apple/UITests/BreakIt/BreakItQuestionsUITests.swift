import XCTest

private extension XCUIElement {
    /// A tap on iPhone, a click on the Mac (`tap()` and `doubleTap()` are not in the macOS SDK).
    func hit() {
        #if os(macOS)
        click()
        #else
        tap()
        #endif
    }

    func hitTwice() {
        #if os(macOS)
        doubleClick()
        #else
        doubleTap()
        #endif
    }
}

/// Break-it, area 2 (Questions bank), UI. Every test launches with `-UITestFreshStore`.
///
/// Needs identifier (the app has none; every lookup below is by label or type, which is fragile):
///   - questions.viewTabs            the view tabs picker (segmented or menu)
///   - questions.topicMenu           the iPhone Topic menu picker
///   - questions.stateToggle.mastered / .weak / .starred
///   - questions.filtersButton
///   - questions.row.<number>        a list row; questions.row.<number>.wordings its "N wordings" chip
///   - mine.addQuestion              the empty state's and the toolbar's Add question buttons
///   - sets.new                      the New set button; sets.nameField the Name field; sets.save
///   - lbo.estimate.moic / .irr, lbo.newCase
final class BreakItQuestionsUITests: XCTestCase {
    // MARK: Helpers

    /// Launches on a fresh store, walks the Welcome a fresh store shows (Get started, Skip,
    /// Continue, Not sure yet, Go to Progress), then opens the Questions tab (⌘2 on the Mac).
    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-UITestFreshStore"] + extra
        app.launch()
        for title in ["Get started", "Skip", "Continue", "Not sure yet", "Go to Progress"] {
            let step = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
            XCTAssertTrue(step.waitForExistence(timeout: 30), "Welcome step \"\(title)\" never appeared.")
            step.hit()
        }
        if app.tabBars.buttons["Questions"].waitForExistence(timeout: 5) {
            app.tabBars.buttons["Questions"].hit()
        } else {
            app.typeKey("2", modifierFlags: .command)
        }
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 30), "The question bank never loaded.")
        return app
    }

    private func types(_ list: [XCUIElement.ElementType]) -> [NSNumber] {
        list.map { NSNumber(value: $0.rawValue) }
    }

    /// A button-like control (button, radio button, menu item, pop-up) with one of these labels.
    @MainActor
    private func control(_ app: XCUIApplication, _ names: [String]) -> XCUIElement {
        let kinds = types([.button, .radioButton, .menuItem, .menuButton, .popUpButton, .checkBox, .toggle])
        let p = NSPredicate(format: "label IN %@ AND elementType IN %@", names, kinds)
        return app.descendants(matching: .any).matching(p).firstMatch
    }

    /// A text field, text view or search field named `name` (label or placeholder).
    @MainActor
    private func field(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        let kinds = types([.textField, .textView, .searchField, .secureTextField])
        let p = NSPredicate(format: "elementType IN %@ AND (label == %@ OR placeholderValue == %@)", kinds, name, name)
        return app.descendants(matching: .any).matching(p).firstMatch
    }

    /// Picks a view tab by its full name or the phone's short one.
    @MainActor
    private func selectTab(_ app: XCUIApplication, _ names: [String]) {
        let direct = control(app, names)
        if direct.waitForExistence(timeout: 3) { direct.hit(); return }
        // The menu picker (320 pt, accessibility sizes): open it through its current value.
        // iOS 26's menu button shows the tab as its label or value, or reads "Questions, <tab>". Not
        // `label == 'Questions'`: that is also the tab bar's Questions tab.
        let all = ["Your list", "All questions", "My questions", "Sets", "Paper LBO"]
        let kinds = types([.button, .menuButton, .popUpButton])
        let menu = app.descendants(matching: .any).matching(NSPredicate(
            format: "elementType IN %@ AND (label IN %@ OR value IN %@ OR label BEGINSWITH 'Questions, ')", kinds, all, all
        )).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "No view tabs found.")
        menu.hit()
        let item = control(app, names)
        XCTAssertTrue(item.waitForExistence(timeout: 5), "No \(names) in the view tabs menu.")
        item.hit()
    }

    /// The toolbar button of a presented sheet (iOS: its navigation bar; Mac: the sheet).
    @MainActor
    private func sheetButton(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        #if os(iOS)
        return app.navigationBars.buttons[title]
        #else
        return app.sheets.buttons[title]
        #endif
    }

    @MainActor
    private func goBack(_ app: XCUIApplication) {
        #if os(iOS)
        app.navigationBars.buttons.element(boundBy: 0).hit()
        #else
        control(app, ["Back"]).hit()
        #endif
    }

    private func assertSame(
        _ now: CGRect, _ was: CGRect, _ what: String, accuracy: CGFloat = 0.75,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(now.minX, was.minX, accuracy: accuracy, "\(what): x moved", file: file, line: line)
        XCTAssertEqual(now.minY, was.minY, accuracy: accuracy, "\(what): y moved", file: file, line: line)
        XCTAssertEqual(now.width, was.width, accuracy: accuracy, "\(what): width changed", file: file, line: line)
        XCTAssertEqual(now.height, was.height, accuracy: accuracy, "\(what): height changed", file: file, line: line)
    }

    // MARK: Topic menu

    #if os(iOS)
    /// WHAT BREAKS: the Topic menu on iPhone is `.frame(minHeight: 44)` around a system menu
    /// picker. The frame grows the layout, not the control, so the part of the 44 pt that isn't the
    /// label's own height doesn't open the menu, and the accessibility frame is shorter than 44.
    /// STEPS: launch on iPhone (Your list), find the Topic menu. Check its frame is 44 pt tall,
    /// then tap 20 pt above its centre (inside a 44 pt box, outside a 34 pt label).
    /// EXPECTED: height >= 44 and the menu opens ("All topics" appears). The web's select is
    /// `min-h-11` (src/components/home/ChapterTabs.tsx:46, .mobile-topic-picker); backlog "The Topic
    /// menu has a 44 pt hit area" and "systemSelect(): a tap 4 pt above and below the label still
    /// opens the menu".
    /// SUSPECT: Apple/Shared/Design/Controls.swift:9-15 (`systemSelect()`).
    @MainActor
    func testTopicMenuIsFortyFourPointsTallAndOpensFromItsEdge() throws {
        let app = launch()
        let predicate = NSPredicate(format: "label BEGINSWITH 'Topic' AND elementType IN %@", types([.button, .popUpButton, .menuButton]))
        let topic = app.descendants(matching: .any).matching(predicate).firstMatch
        try XCTSkipUnless(topic.waitForExistence(timeout: 5), "No Topic menu: this width shows the chip row.")
        let f = topic.frame
        XCTAssertGreaterThanOrEqual(f.height, 43.5, "The Topic menu is \(f.height) pt tall.")
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX, dy: f.midY - 20)).tap()
        let option = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'All topics'")).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 3), "A tap 20 pt above the Topic menu's centre did not open it.")
    }

    // MARK: Frame stability (clemente 06:24Z recording), iPhone only (swipeUp and the content size
    // launch argument are iOS's)

    /// WHAT BREAKS (reported, fix landed in questions 78fe0ae; this guards the backlog row): tapping
    /// "N wordings" on a list row made the row jump about 120 pt up over the chips and the chip's
    /// label float out of its capsule.
    /// STEPS: iPhone, Your list. Scroll to the first row with an "N wordings" chip. Record the
    /// frames of every cell above it, the row's own first button (number and question) and the
    /// chip. Tap the chip; sample 5 times through the animation; settle; tap again; sample again.
    /// EXPECTED: every cell above, the row's top and its question never move; the chip's label
    /// stays inside the chip; the row only grows or shrinks downward and returns to its first
    /// height (backlog: "2 Questions | iPhone 17e, Your list: tap 'N wordings' ... Sample frames
    /// through the animation"). Reduce Motion is not set by a launch argument, so that half of the
    /// row needs a device setting and is not covered here.
    /// SUSPECT: Apple/Features/Questions/QuestionRow.swift:109-121 (frame/mask pinning),
    /// Apple/Shared/Components/MetaIcons.swift:469-501 (`ToggleChip`), :507 (`Wordings`).
    @MainActor
    func testWordingsToggleKeepsEverythingAboveAndTheChipStill() throws {
        let app = launch()
        let isChip = NSPredicate(format: "label CONTAINS[c] 'wording' AND elementType IN %@", types([.button]))
        let chip = app.buttons.matching(isChip).firstMatch
        var swipes = 0
        while !(chip.exists && chip.isHittable) && swipes < 12 { app.swipeUp(); swipes += 1 }
        try XCTSkipUnless(chip.exists && chip.isHittable, "No visible 'N wordings' chip in the first screens of Your list.")

        let cell = app.cells.containing(isChip).firstMatch
        XCTAssertTrue(cell.exists)
        let cellFrame = cell.frame
        let above = app.cells.allElementsBoundByIndex.filter { $0.frame.maxY <= cellFrame.minY + 1 && $0.frame.height > 0 }
        let aboveFrames = above.map { $0.frame }
        // The row's own button (number and question) reads Expanded or Collapsed, as the chip
        // does; the marks don't.
        let isRowButton = NSPredicate(format: "NOT (label CONTAINS[c] 'wording') AND (value == 'Collapsed' OR value == 'Expanded')")
        let rowButton = cell.buttons.matching(isRowButton).firstMatch
        XCTAssertTrue(rowButton.exists, "No row button (number and question) in the row.")
        let rowButtonFrame = rowButton.frame
        let chipFrame = chip.frame

        func sample(_ phase: String) {
            for (i, e) in above.enumerated() { assertSame(e.frame, aboveFrames[i], "\(phase): cell above #\(i)") }
            XCTAssertEqual(cell.frame.minY, cellFrame.minY, accuracy: 0.75, "\(phase): the toggled row's top moved")
            XCTAssertEqual(rowButton.frame.minY, rowButtonFrame.minY, accuracy: 0.75, "\(phase): the question jumped")
            XCTAssertGreaterThanOrEqual(chip.frame.minY, rowButton.frame.maxY - 1, "\(phase): the chip rode up over the question")
            let label = chip.staticTexts.firstMatch
            if label.exists {
                XCTAssertTrue(chip.frame.insetBy(dx: -1, dy: -1).contains(label.frame), "\(phase): the chip's label left its capsule: \(label.frame) vs \(chip.frame)")
            }
        }

        chip.hit()
        for _ in 0..<5 { sample("opening"); Thread.sleep(forTimeInterval: 0.05) }
        Thread.sleep(forTimeInterval: 0.8)
        sample("opened")
        XCTAssertGreaterThan(cell.frame.height, cellFrame.height, "Opening the wordings did not grow the row.")
        assertSame(chip.frame, chipFrame, "the chip after opening")

        chip.hit()
        for _ in 0..<5 { sample("closing"); Thread.sleep(forTimeInterval: 0.05) }
        Thread.sleep(forTimeInterval: 0.8)
        sample("closed")
        assertSame(cell.frame, cellFrame, "the row after closing")
    }

    /// WHAT BREAKS: Mastered, Weak and Starred wrap one per line at large text, and turning one on
    /// moves its neighbours (the symbol swaps outline for filled, and the label width follows).
    /// STEPS: iPhone, Accessibility XL (AX3). Find the three toggles and the Filters button;
    /// count the distinct rows the toggles sit on; turn each on and off.
    /// EXPECTED: at most two rows (backlog: "Mastered, Weak and Starred wrap as one group (2 + 1 at
    /// most), never one per line; toggling each keeps every frame above and beside it still"); no
    /// frame of the other toggles or of Filters changes on any toggle. The web's states are one
    /// flex-wrap group with a fixed label width (src/components/questions/QuestionBank.tsx:582-585, 757-790).
    /// A tag filter on a fresh store empties the list, which only changes what is below.
    /// SUSPECT: Apple/Features/Questions/QuestionBankView.swift:807-850 (`toolbarItems`,
    /// `stateToggle`), Apple/Features/Questions/FilterControls.swift (`FilterFlow`).
    @MainActor
    func testStateTogglesWrapTwoPlusOneAndStayStillWhenToggledAtAX3() throws {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        func toggle(_ name: String) -> XCUIElement {
            let p = NSPredicate(format: "label BEGINSWITH %@ AND elementType IN %@", name, types([.button, .toggle, .checkBox, .radioButton]))
            return app.descendants(matching: .any).matching(p).firstMatch
        }
        let names = ["Mastered", "Weak", "Starred"]
        let toggles = names.map(toggle)
        // "Filters", or "Filters (N on)".
        let filters = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Filters'")).firstMatch
        // Scrolling would be undone by the list's scroll-to-top on a filter change, so don't scroll.
        try XCTSkipUnless(toggles.allSatisfy { $0.waitForExistence(timeout: 5) && $0.isHittable }, "The toggles are below the fold at this size.")
        XCTAssertTrue(filters.exists)

        // A new line starts where a toggle's top is below the previous line's middle.
        var rows = 0
        var lineMid = -CGFloat.infinity
        for f in toggles.map({ $0.frame }).sorted(by: { $0.minY < $1.minY }) where f.minY > lineMid {
            rows += 1
            lineMid = f.midY
        }
        XCTAssertLessThanOrEqual(rows, 2, "The three states sit on \(rows) lines (y: \(toggles.map { $0.frame.minY })); the group should wrap 2 + 1 at most.")

        let watched = toggles + [filters]
        let was = watched.map { $0.frame }
        for (i, name) in names.enumerated() {
            for state in ["on", "off"] {
                toggles[i].hit()
                Thread.sleep(forTimeInterval: 0.7)
                for (j, e) in watched.enumerated() {
                    assertSame(e.frame, was[j], "turning \(name) \(state): \(j < names.count ? names[j] : "Filters")")
                }
            }
        }
    }

    #endif

    // MARK: My questions

    /// WHAT BREAKS: a double tap on Add question adds the question twice ("2 questions, private to
    /// you"). Logic twin: BreakItQuestionsMineTests.savingTheSameNewFormTwiceAddsOneQuestion.
    /// STEPS: My questions, Add question, type a question and an answer, double-tap the sheet's
    /// Add question.
    /// EXPECTED: "1 question, private to you". The web saves once (`saving.current`,
    /// src/components/questions/MyQuestionDialog.tsx:46-65).
    /// SUSPECT: Apple/Features/Questions/MyQuestionSheet.swift:227-248 and :372-376.
    @MainActor
    func testDoubleTapOnAddQuestionAddsOneQuestion() throws {
        let app = launch()
        selectTab(app, ["My questions", "Mine"])
        let add = control(app, ["Add question"])
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.hit()

        let q = field(app, "Question")
        XCTAssertTrue(q.waitForExistence(timeout: 5))
        q.hit()
        q.typeText("Why would a strategic buyer pay more than a sponsor?")
        let a = field(app, "Answer")
        XCTAssertTrue(a.waitForExistence(timeout: 5))
        a.hit()
        a.typeText("Synergies a financial buyer cannot underwrite.")

        let confirm = sheetButton(app, "Add question")
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.hitTwice()

        XCTAssertTrue(app.staticTexts["1 question, private to you"].waitForExistence(timeout: 8), "My questions did not settle on one question.")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(app.staticTexts["2 questions, private to you"].exists, "The double tap added the question twice.")
    }

    // MARK: Sets

    /// Opens the first question, adds it to a new set named `name` from its More actions menu (the
    /// iPhone deck's Add to set… tile) and
    /// comes back to the list. A fresh store has no set, and New set is not offered until one exists
    /// (src/components/questions/StudySets.tsx:152-166), so this is the only way in.
    @MainActor
    private func makeFirstSet(_ app: XCUIApplication, named name: String) {
        let open = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Open question'")).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        open.hit()
        let page = app.descendants(matching: .any).matching(NSPredicate(
            format: "label == 'More actions' OR identifier == 'More actions' OR label BEGINSWITH 'Quick actions for'"
        )).firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 10), "the question page did not open")
        let addToSet: XCUIElement
        if let tile = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Add to set'"))
            .allElementsBoundByIndex.first(where: { $0.isHittable }) {
            // iPhone: the deck's quick-action tile, no menu (Questions d416588).
            addToSet = tile
        } else {
            // The swipe card keeps its neighbours in the tree, each with its own More actions (run 8):
            // the one on screen is the hittable one.
            let mores = app.buttons.matching(identifier: "More actions")
            XCTAssertTrue(mores.firstMatch.waitForExistence(timeout: 10))
            let more = mores.allElementsBoundByIndex.first { $0.isHittable } ?? mores.firstMatch
            more.hit()
            // "Add to set…" as the menu shows it, matched on its words, so the ellipsis (… or ...) and
            // anything the menu adds around them don't matter.
            // Any element type: run 5's iOS 26 menu rows were none of the button kinds.
            addToSet = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS 'Add to set' AND NOT label CONTAINS 'menu'")).firstMatch
            // The bar can still be settling after the push: a tap that opened nothing gets one more.
            // Only then: a second tap on an open menu lands on its last row, Report a problem (run 5).
            if !addToSet.waitForExistence(timeout: 3) && !app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS 'Report a problem'")).firstMatch.exists { more.hit() }
        }
        if !addToSet.waitForExistence(timeout: 5) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "More actions menu without Add to set"
            shot.lifetime = .keepAlways
            add(shot)
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "More actions menu (element tree)"
            tree.lifetime = .keepAlways
            add(tree)
            let shown = app.buttons.allElementsBoundByIndex.prefix(40).map { $0.label }.filter { !$0.isEmpty }
            XCTFail("\"Add to set…\" is not in the More actions menu; buttons on screen: \(shown)")
        }
        addToSet.hit()
        // The field's label is hidden; it shows its prompt, "Name it" (StudySetsView.swift:779).
        var nameField = field(app, "New set")
        if !nameField.waitForExistence(timeout: 3) { nameField = field(app, "Name it") }
        XCTAssertTrue(nameField.waitForExistence(timeout: 5), "no New set field in Add to set")
        nameField.hit()
        nameField.typeText(name)
        control(app, ["Add"]).hit()
        let done = control(app, ["Done"])
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.hit()
        goBack(app)
    }

    /// New set's name field. Its label is hidden, so iOS may name it only by its prompt
    /// (StudySetsView.swift:703), as Add to set's field is (run 7: no field named "Name").
    @MainActor
    private func newSetNameField(_ app: XCUIApplication) -> XCUIElement {
        var name = field(app, "Name")
        if !name.waitForExistence(timeout: 3) {
            let kinds = types([.textField, .textView])
            name = app.descendants(matching: .any).matching(NSPredicate(
                format: "elementType IN %@ AND placeholderValue BEGINSWITH 'e.g. Before'", kinds
            )).firstMatch
        }
        if !name.waitForExistence(timeout: 5) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "New set without its name field"
            shot.lifetime = .keepAlways
            add(shot)
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "New set (element tree)"
            tree.lifetime = .keepAlways
            add(tree)
            XCTFail("New set opened no name field")
        }
        return name
    }

    /// WHAT BREAKS: a double tap on New set's Save makes two sets with the same name and pushes the
    /// set screen twice. `NameSheet.save` has no guard: each call to `onSave` runs
    /// `saveSet(name:)`, which mints a new id, and the sheet is still up for a frame after the
    /// first `dismiss()`.
    /// STEPS: make a first set, Sets tab, New set, type a name, double-tap Save, go Back once.
    /// EXPECTED: one Back shows the list of sets, with exactly one row for that name (the web's
    /// NameDialog saves and closes on the first submit: src/components/questions/StudySets.tsx:38-42,
    /// 221-225).
    /// SUSPECT: Apple/Features/Questions/StudySetsView.swift:735-739 (`NameSheet.save()` has no
    /// "already saved" state) and :201-206 (the New set closure).
    #if os(iOS)
    @MainActor
    func testDoubleTapOnNewSetSaveMakesOneSet() throws {
        let app = launch()
        makeFirstSet(app, named: "Alpha")
        selectTab(app, ["Sets"])
        let newSet = control(app, ["New set"])
        XCTAssertTrue(newSet.waitForExistence(timeout: 10))
        newSet.hit()
        let name = newSetNameField(app)
        name.hit()
        name.typeText("Beta")
        let save = sheetButton(app, "Save")
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.hitTwice()

        XCTAssertTrue(app.navigationBars["Beta"].waitForExistence(timeout: 8), "The new set did not open.")
        Thread.sleep(forTimeInterval: 1)
        goBack(app)
        XCTAssertTrue(control(app, ["New set"]).waitForExistence(timeout: 5), "One Back from a new set should show the list of sets; the set screen was pushed again.")
        let betas = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Beta'"))
        XCTAssertEqual(betas.count, 1, "The double tap made \(betas.count) sets named Beta.")
    }

    /// WHAT BREAKS (guards backlog row "Sets: ... Back returns ... to Sets"): after New set the new
    /// set opens on its own screen; Back must return to the list of sets (Sets tab, both sets
    /// listed), not to Your list or the question page that made the first set.
    /// STEPS: make a first set, Sets tab, New set "Beta", Save, Back.
    /// EXPECTED: New set and both rows are on screen. The web's "‹ All sets" returns to the list
    /// (src/components/questions/StudySets.tsx:82-87).
    /// SUSPECT: Apple/Features/Questions/StudySetsView.swift:201-206 (`open(made.id)` from inside
    /// the sheet, then `dismiss()`), Apple/Platform/AppShell.swift:417.
    @MainActor
    func testBackFromANewSetReturnsToTheListOfSets() throws {
        let app = launch()
        makeFirstSet(app, named: "Alpha")
        selectTab(app, ["Sets"])
        let newSet = control(app, ["New set"])
        XCTAssertTrue(newSet.waitForExistence(timeout: 10))
        newSet.hit()
        let name = newSetNameField(app)
        name.hit()
        name.typeText("Beta")
        sheetButton(app, "Save").hit()
        XCTAssertTrue(app.navigationBars["Beta"].waitForExistence(timeout: 8))
        goBack(app)

        XCTAssertTrue(control(app, ["New set"]).waitForExistence(timeout: 5), "Back from the new set did not land on the list of sets.")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Alpha'")).firstMatch.exists)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Beta'")).firstMatch.exists)
    }
    #endif

    // MARK: Paper LBO

    /// WHAT BREAKS: the estimate fields count 80 UTF-16 units as the web's `maxLength`. `estimate()`
    /// clamps the text and stores it, but when the clamped text equals the stored text (the 81st
    /// character typed) nothing changes in the model, so the TextField is not redrawn and keeps
    /// showing the extra characters (the same trap MyQuestionModel's setters work around by
    /// "storing what was typed first").
    /// STEPS: Paper LBO tab, type 90 digits into Estimated MOIC.
    /// EXPECTED: the field's value is 80 characters (src/components/questions/PaperLbo.tsx:530,
    /// `maxLength={80}` on the estimate inputs; PaperLbo.parseDraft rejects longer saves).
    /// Low confidence: depends on whether SwiftUI redraws on an equal @State assignment.
    /// SUSPECT: Apple/Features/Questions/PaperLboView.swift:384-391 (`estimate(_:_:)`).
    @MainActor
    func testPaperLboEstimateFieldStopsAtEightyCharacters() throws {
        let app = launch()
        selectTab(app, ["Paper LBO"])
        let moic = field(app, "Estimated MOIC")
        XCTAssertTrue(moic.waitForExistence(timeout: 10))
        moic.hit()
        moic.typeText(String(repeating: "1", count: 90))
        let shown = (moic.value as? String) ?? ""
        XCTAssertLessThanOrEqual(shown.utf16.count, 80, "The field shows \(shown.utf16.count) characters.")
    }

    /// WHAT BREAKS: New case with typed estimates must ask first, and Keep working must leave the
    /// estimates (on the Mac, Return is Keep working). Focus returning to New case is a separate
    /// break and depends on the Mac's Keyboard navigation setting, so it is not checked here.
    /// STEPS: Paper LBO tab, type 2.5 into Estimated MOIC, New case, Keep working (iOS: tap it;
    /// Mac: press Return), read the field.
    /// EXPECTED: the dialog "Replace your estimates with a new case?" appears; afterwards the MOIC
    /// still reads 2.5 and the case is the same (web: "Keep working" / "Replace" group,
    /// src/components/questions/PaperLbo.tsx:240-262 (Keep working at :261); backlog rows "Paper LBO Replace confirm on
    /// the Mac: Return keeps working; estimates survive", "Mac Paper LBO: type a MOIC, choose New
    /// case, press Return in the confirm: the estimates typed stay").
    /// SUSPECT: Apple/Features/Questions/PaperLboView.swift:401-411 and :563-574
    /// (`LboReplaceDialog`, `.keyboardShortcut(.defaultAction)` on the cancel-role button).
    @MainActor
    func testPaperLboNewCaseAsksAndKeepWorkingKeepsTheEstimates() throws {
        let app = launch()
        selectTab(app, ["Paper LBO"])
        let moic = field(app, "Estimated MOIC")
        XCTAssertTrue(moic.waitForExistence(timeout: 10))
        moic.hit()
        moic.typeText("2.5")

        let newCase = control(app, ["New case"])
        XCTAssertTrue(newCase.waitForExistence(timeout: 5))
        newCase.hit()
        let question = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Replace your estimates with a new'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5), "New case with typed estimates did not ask first.")

        #if os(macOS)
        app.typeKey(.return, modifierFlags: [])
        #else
        // iOS 26 shows a confirmation dialog from its button as a popover with no cancel button
        // on iPhone too: there, Keep working is a tap outside it (HIG). Either way must keep them.
        let keep = control(app, ["Keep working"])
        if keep.waitForExistence(timeout: 3) {
            keep.hit()
        } else {
            // A tap well clear of the popover (the half of the screen it is not in), then a wait
            // for it to go: run 5 read it straight after the tap, mid-dismissal.
            let gone = NSPredicate(format: "exists == false")
            let tapLow = question.frame.midY < app.frame.midY
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: tapLow ? 0.92 : 0.12)).tap()
            if XCTWaiter.wait(for: [expectation(for: gone, evaluatedWith: question)], timeout: 4) != .completed {
                let shot = XCTAttachment(screenshot: app.screenshot())
                shot.name = "Replace question after a tap outside"
                shot.lifetime = .keepAlways
                add(shot)
                XCTFail("The replace question has neither Keep working nor a tap outside to close it.")
            }
        }
        #endif

        XCTAssertTrue(moic.waitForExistence(timeout: 5))
        XCTAssertEqual(moic.value as? String, "2.5", "Keep working replaced or cleared the typed estimate.")
    }
}
