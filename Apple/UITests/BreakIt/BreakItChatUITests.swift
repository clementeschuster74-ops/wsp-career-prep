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
}
