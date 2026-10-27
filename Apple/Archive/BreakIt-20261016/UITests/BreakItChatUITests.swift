import XCTest

// Break-it, area 4 (AI Coach Chat), UI. Launches with `-UITestFreshStore` and no gateway, so the
// Chat is "not connected" for real (no stubs).
//
// Needs identifier (the app has none; every lookup is by label or type):
// - "coach-tab" (the AI Coach tab bar item / sidebar row)
// - "coach-action-quiz" and "coach-action-plan" (the start screen's Suggestions rows)
// - "chat-held-ask" (the quote of the held message on the not-connected state)
// - "chat-reconnect" (Reconnect) and "chat-back" (the navigation bar's Back)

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

    func shows(_ text: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}

final class BreakItChatUITests: XCTestCase {
    /// GUARD for the backlog row "4 Chat: a held Ask survives Back and any re-entry" (the logic
    /// side is in Tests/BreakIt/ChatTests.swift). Not connected, an Ask from the AI Coach start
    /// screen is held and shown, unsent, with the web's caption; Reconnect with still no gateway
    /// keeps it; Back and a second Ask shows the second one (the first moves to the draft).
    /// STEPS: skip Welcome; open AI Coach; tap "Quiz a weak area"; see "Coach is not connected",
    /// a "Not sent" caption and the held text; tap Reconnect;
    /// the held text is still shown; Back (Mac: Cmd-3); tap "Build a prep plan"; the plan text is held.
    /// EXPECTED: web src/components/coach/CoachWorkspace.tsx:130-138 (figcaption + blockquote kept
    /// while unavailable) and :36-48 (held until ready, never lost).
    /// SUSPECT: Apple/Features/Coach/ChatView.swift:163-169, 541-550.
    @MainActor
    func testAHeldAskSurvivesReconnectAndBack() {
        continueAfterFailure = false
        let app = launch()
        for title in ["Get started", "Skip", "Continue", "Not sure yet", "Go to Progress"] {
            let step = app.button(beginning: title)
            XCTAssertTrue(step.waitForExistence(timeout: 30), "Welcome step \"\(title)\" never appeared.")
            step.tap()
        }
        if app.tabBars.buttons["AI Coach"].waitForExistence(timeout: 10) {
            app.tabBars.buttons["AI Coach"].tap()
        } else {
            app.typeKey("3", modifierFlags: .command)
        }
        let quiz = app.button(beginning: "Quiz a weak area")
        XCTAssertTrue(quiz.waitForExistence(timeout: 15), "The AI Coach start screen never showed.")
        quiz.tap()
        XCTAssertTrue(app.shows("Coach is not connected").waitForExistence(timeout: 30))
        // Either web caption: "Not sent yet. It goes to the Coach when it reconnects:" with a
        // workspace origin, "Not sent:" without. Which one a device with no gateway owes is not
        // this test's question.
        XCTAssertTrue(app.shows("Not sent").exists, "The held Ask has no Not sent caption.")
        XCTAssertTrue(app.shows("Quiz a weak area").exists, "The held Ask is not shown.")
        app.button(beginning: "Reconnect").tap()
        XCTAssertTrue(app.shows("Coach is not connected").waitForExistence(timeout: 30))
        XCTAssertTrue(app.shows("Quiz a weak area").exists, "Reconnect lost the held Ask.")
        // iPhone: the system back button (its label is the start screen's title). The Mac has no
        // navigation bar in the query and no Back shortcut in the app, so it leaves by the AI Coach
        // menu command (Cmd-3, AppCommands.destination), which returns to the start screen.
        let back = app.navigationBars.buttons
            .matching(NSPredicate(format: "identifier == 'BackButton' OR label == 'AI Coach' OR label == 'Back'")).firstMatch
        if back.exists { back.tap() } else { app.typeKey("3", modifierFlags: .command) }
        let plan = app.button(beginning: "Build a prep plan")
        XCTAssertTrue(plan.waitForExistence(timeout: 15), "Back did not return to the start screen.")
        plan.tap()
        XCTAssertTrue(app.shows("Coach is not connected").waitForExistence(timeout: 30))
        XCTAssertTrue(app.shows("interview preparation plan").exists, "The newest Ask is not the one held.")
    }

    /// GUARD for P-85: after an Ask opens the Chat and Back returns to the Chat-mode start screen,
    /// a tap on the start composer raises the keyboard with the composer and Send lifted above it.
    /// Before e0919ef the field kept a stale focus under the pushed Chat, so the keyboard came up
    /// over the composer (Mac, port 70404a1; a fresh start screen was fine). On the on-screen
    /// keyboard Return is a new line (AIComposer: only a hardware Return sends), so Send sends.
    /// STEPS: skip Welcome; open AI Coach; type an Ask in the composer and tap Send; see
    /// "Coach is not connected"; Back; tap the composer; the keyboard shows and the field and Send
    /// sit above it; type a second Ask and tap Send; the second Ask is held.
    /// EXPECTED: the composer stays above the keyboard on every visit (web: the field is in the
    /// page, never covered).
    /// SUSPECT: Apple/Features/Coach/CoachStartView.swift send() and onDisappear (focus).
    @MainActor
    func testTheStartComposerLiftsAboveTheKeyboardAfterAChat() throws {
        #if os(macOS)
        throw XCTSkip("No on-screen keyboard on the Mac.")
        #else
        continueAfterFailure = false
        let app = launch()
        for title in ["Get started", "Skip", "Continue", "Not sure yet", "Go to Progress"] {
            let step = app.button(beginning: title)
            XCTAssertTrue(step.waitForExistence(timeout: 30), "Welcome step \"\(title)\" never appeared.")
            step.tap()
        }
        let tab = app.tabBars.buttons["AI Coach"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10), "No AI Coach tab.")
        tab.tap()

        let field = composerField(app)
        XCTAssertTrue(field.waitForExistence(timeout: 15), "The AI Coach start screen has no composer.")
        field.tap()
        guard app.keyboards.firstMatch.waitForExistence(timeout: 5) else {
            throw XCTSkip("The simulator shows no software keyboard (I/O > Keyboard > Connect Hardware Keyboard is on).")
        }
        field.typeText("What is EBITDA?")
        let first = sendButton(app, beside: field)
        XCTAssertNotNil(first, "No hittable Send beside the start composer.")
        first?.tap()
        XCTAssertTrue(app.shows("Coach is not connected").waitForExistence(timeout: 30), "Send did not send the first Ask.")

        let back = app.navigationBars.buttons
            .matching(NSPredicate(format: "identifier == 'BackButton' OR label == 'AI Coach' OR label == 'Back'")).firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10), "The Chat has no Back.")
        back.tap()

        let again = composerField(app)
        XCTAssertTrue(again.waitForExistence(timeout: 15), "Back did not return to the start screen.")
        again.tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "The composer's tap raised no keyboard.")
        // Let the keyboard's own animation and the composer's lift settle before measuring: up to
        // 3 s for the field's frame to clear the keyboard. A frame that never does is the finding:
        // the accessibility frame (VoiceOver's and Voice Control's hit target) stays under it.
        for _ in 0..<6 where again.frame.maxY > keyboard.frame.minY + 1 {
            _ = XCTWaiter.wait(for: [XCTestExpectation(description: "settle")], timeout: 0.5)
        }
        let top = keyboard.frame.minY
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Start composer after a Chat, keyboard up"
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertLessThanOrEqual(again.frame.maxY, top + 1, "The start composer is under the keyboard (P-85).")
        again.typeText("Second ask")
        let send = sendButton(app, beside: again)
        XCTAssertNotNil(send, "No hittable Send beside the start composer after a Chat. \(sendFrames(app))")
        guard let send else { return }
        XCTAssertLessThanOrEqual(send.frame.maxY, top + 1,
                                 "Send is under the keyboard (P-85): field \(again.frame), keyboard top \(top). \(sendFrames(app))")
        send.tap()
        XCTAssertTrue(app.shows("Coach is not connected").waitForExistence(timeout: 30), "Send did not send the second Ask.")
        XCTAssertTrue(app.shows("Second ask").exists, "The second Ask is not the one held.")
        #endif
    }
}

/// The composer's Send: the hittable one nearest the field (the bar and voice rows each have one,
/// and a Send elsewhere in the tree must not stand in for it).
@MainActor
private func sendButton(_ app: XCUIApplication, beside field: XCUIElement) -> XCUIElement? {
    app.buttons.matching(NSPredicate(format: "label == 'Send'")).allElementsBoundByIndex
        .filter { $0.isHittable }
        .min { abs($0.frame.midY - field.frame.midY) < abs($1.frame.midY - field.frame.midY) }
}

/// Every Send's frame and hittability, for a failure message.
@MainActor
private func sendFrames(_ app: XCUIApplication) -> String {
    "Sends: " + app.buttons.matching(NSPredicate(format: "label == 'Send'")).allElementsBoundByIndex
        .map { "\($0.frame) hittable \($0.isHittable)" }.joined(separator: "; ")
}

/// The start screen's composer: a vertical-axis TextField, which XCUITest lists as a text view.
@MainActor
private func composerField(_ app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(
        format: "elementType == %d OR elementType == %d",
        XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue
    )).firstMatch
}
