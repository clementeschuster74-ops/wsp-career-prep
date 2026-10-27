import Foundation
import Testing
@testable import WSPPrep

// Break-it, area 3 (Question page and drill), logic tests. They reuse the working fakes of
// DrillPanelTests (FakeSpeech, Gate, Recorder, Harness) and the bundled bank (ACC-5), real stores.

@MainActor
private func breakItDrillUntil(_ condition: () -> Bool) async {
    for _ in 0..<10_000 {
        if condition() { return }
        await Task.yield()
    }
}

@MainActor
private func breakItDrillSay(_ m: DrillPanelModel, _ text: String) async {
    m.setDraft(text)
    await m.send()?.value
}

@MainActor
struct BreakItDrillTests {
    private typealias T = DrillPanelTests

    // MARK: 1. A late follow-up reply must not undo Try again

    /// BREAKS: Try again is pressed while a follow-up question is still being answered. The late
    /// reply then runs `move(to: .done(...))` and puts the stage back to "done" after the restart,
    /// so the restarted question is no longer being answered (the next answer is treated as a
    /// follow-up, never scored, and a second stale coach line appears under "From the top").
    /// STEPS: score an answer (result card); send a follow-up whose reply is held; press Try again
    /// (`retry()`, the result card's button stays active while the reply is pending); let the
    /// reply through.
    /// EXPECTED: the stage stays `.answer` (the student is answering the re-asked question). Spec:
    /// the model's own contract, "one student turn at a time" (Apple/Features/Drill/DrillPanel.swift:46);
    /// Try again starts the question over (:668-685). The web has the same race (DrillPanel.tsx:638-643
    /// re-asks with no busy guard, :239-250 the follow-up then sets the done stage), so this is not
    /// a parity mismatch; the review thread decides whether native fixes it.
    /// SUSPECT: Apple/Features/Drill/DrillPanel.swift:399-423 (`followUp` ends with an
    /// unconditional `move(to: .done(...))`), :681-685 (`retry()` has no `busy` guard).
    @Test func aLateFollowUpReplyDoesNotUndoTryAgain() async throws {
        let (catalog, x) = try await T.acc5()
        var h = T.Harness(catalog: catalog)
        defer { h.clean() }
        h.ai.attempt = { _, _ in T.scored }
        let held = T.Gate<DrillAI.ChatReply?>()
        h.ai.chat = { _, _, _, _ in await held.wait() }
        let m = h.model(x, .chat)
        await breakItDrillSay(m, "Synthetic answer")
        #expect(m.results == 1)
        #expect(!m.stage.isAnswer && !m.stage.isStudy)

        m.setDraft("Why does that work?")
        let late = m.send()
        await breakItDrillUntil { held.calls == 1 }
        #expect(held.calls == 1)

        m.retry()
        #expect(m.stage.isAnswer)
        held.open(nil)
        await late?.value
        #expect(m.stage.isAnswer, "The stale follow-up reply put the drill back on the finished result.")
    }

    // MARK: 2. Try again twice re-asks once

    /// BREAKS: a double tap on "Try again" (or a tap on an older result card's Try again after the
    /// question was already re-asked) adds a second "Sure. From the top: ..." line and re-picks the
    /// wording, since `retry()` does not look at the stage.
    /// STEPS: score an answer; call `retry()` twice in a row.
    /// EXPECTED: one "Sure. From the top" coach line; the second call does nothing because the
    /// question is already being asked again. Spec: break-it plan area 3 "Reveal, score, retry ...
    /// A double tap on Submit counts once" (break-it-plan.md:54). The web re-asks on every tap too
    /// (DrillPanel.tsx:638-643), so this is a judgement call for the review thread, not parity.
    /// SUSPECT: Apple/Features/Drill/DrillPanel.swift:681-685 (`retry`) and :670-678 (`restart`).
    @Test func tryAgainTappedTwiceReAsksOnce() async throws {
        let (catalog, x) = try await T.acc5()
        var h = T.Harness(catalog: catalog)
        defer { h.clean() }
        h.ai.attempt = { _, _ in T.scored }
        let m = h.model(x, .chat)
        await breakItDrillSay(m, "Synthetic answer")
        #expect(m.results == 1)

        m.retry()
        m.retry()
        let reasks = m.messages.filter { $0.from == .coach && $0.text.hasPrefix("Sure. From the top") }
        #expect(reasks.count == 1, "Two taps on Try again asked the question twice.")
    }

    // MARK: 3. Study the concepts twice keeps one conversation

    /// BREAKS: the result card keeps "Study the concepts" active after the drill has already
    /// turned into the study session. Pressing it again starts a second saved conversation
    /// (`startStudyConversation` makes a new id every time) and a second "OK, this question is
    /// covered in our ... study session" opening, so History and the session page list the same
    /// drill twice.
    /// STEPS: score an answer; `becomeStudy()` (Coach connected, tutor answers); `becomeStudy()`
    /// again, as a tap on the same card's button would.
    /// EXPECTED: exactly one saved conversation for the drill, and one opening line. Spec: "The
    /// study conversation this drill turned into, saved as one of the session's conversations"
    /// (Apple/Features/Drill/DrillPanel.swift:121-122); the second one repeats the whole drill
    /// exchange (same `messageStart`). The handoff's "Continue as study session" is already hidden
    /// once in study (DrillPanel.swift:1043, web DrillPanel.tsx:649); the result card's "Study the
    /// concepts" is not, on the web either (DrillPanel.tsx:367-388, :637), so this is a shared bug,
    /// not a parity mismatch.
    /// SUSPECT: Apple/Features/Drill/DrillPanel.swift:510-532 (`becomeStudy` has no stage check),
    /// :476-491 (`startStudyConversation`), :1032 (`onStudy:` on every result card).
    @Test func studyTheConceptsTwiceStartsOneConversation() async throws {
        let (catalog, x) = try await T.acc5()
        var h = T.Harness(catalog: catalog)
        defer { h.clean() }
        h.ai.attempt = { _, _ in T.scored }
        h.ai.reach = { true }
        h.ai.study = { _ in SessionAI.SessionReply(reply: "Synthetic tutor reply", current: "c1", updates: []) }
        let m = h.model(x, .chat)
        await breakItDrillSay(m, "Synthetic answer")

        await m.becomeStudy()?.value
        #expect(m.stage.isStudy)
        #expect(h.progress.state.conversations.count == 1)

        await m.becomeStudy()?.value
        #expect(h.progress.state.conversations.count == 1, "A second tap on Study the concepts saved a second conversation.")
        let openings = m.messages.filter { $0.text.hasPrefix("OK, this question is covered in our") }
        #expect(openings.count == 1)
    }

    // MARK: 4. Double Submit counts once (guard)

    /// GUARDS the backlog row "A double tap on Submit counts once" (break-it plan, area 3). It
    /// should pass today; it fails if `send()` stops clearing the draft before the tap returns or
    /// loses its `busy` check.
    /// STEPS: type an answer with the scoring held; `send()` twice; let the score through.
    /// EXPECTED: one student line, one scoring call, one recorded drill.
    /// SUSPECT: Apple/Features/Drill/DrillPanel.swift:717-728 (`send`).
    @Test func aDoubleTapOnSubmitCountsOnce() async throws {
        let (catalog, x) = try await T.acc5()
        var h = T.Harness(catalog: catalog)
        defer { h.clean() }
        let held = T.Gate<DrillAI.AIAttempt?>()
        h.ai.attempt = { _, _ in await held.wait() }
        let m = h.model(x, .chat)
        m.setDraft("Synthetic answer")
        let first = m.send()
        let second = m.send()
        #expect(second == nil)
        await breakItDrillUntil { held.calls >= 1 }
        held.open(T.scored)
        await first?.value
        #expect(held.calls == 1)
        #expect(m.messages.filter { $0.from == .student }.count == 1)
        #expect(h.progress.state.drills.count == 1)
    }

    // MARK: 5. No reply lands in a dead drill (guard)

    /// GUARDS the backlog row "no reply lands in a dead drill" (area 3, review 220a0cc). It should
    /// pass today. STEPS: send an answer with the score held; the drill ends (`end()`, as leaving
    /// the page does); the score arrives. EXPECTED: no result, no coach line, nothing recorded,
    /// not left "thinking".
    /// SUSPECT: Apple/Features/Drill/DrillPanel.swift:291-316 (`respond`'s `allowed()`).
    @Test func aScoreArrivingAfterTheDrillEndedLandsNowhere() async throws {
        let (catalog, x) = try await T.acc5()
        var h = T.Harness(catalog: catalog)
        defer { h.clean() }
        let held = T.Gate<DrillAI.AIAttempt?>()
        h.ai.attempt = { _, _ in await held.wait() }
        let m = h.model(x, .chat)
        m.setDraft("Synthetic answer")
        let late = m.send()
        await breakItDrillUntil { held.calls == 1 }
        m.end()
        held.open(T.scored)
        await late?.value
        #expect(!m.messages.contains { $0.from == .result })
        #expect(m.messages.filter { $0.from == .coach }.count == 1)
        #expect(h.progress.state.drills.isEmpty)
        #expect(!m.busy)
    }
}

// MARK: - Report a problem

@MainActor
struct BreakItDrillReportTests {
    /// GUARDS the backlog row "A double tap on Submit counts once" for Report a problem. It should
    /// pass today. STEPS: choose a reason; `submit` twice at once while the first request is held.
    /// EXPECTED: one request reaches the service (a second Send tap while "Sending…" is ignored).
    /// SUSPECT: Apple/Features/Questions/ReportProblemSheet.swift:194-216 (`submit`).
    @Test func aDoubleTapOnSendPostsOnce() async throws {
        let calls = DrillPanelTests.Recorder<String>()
        let transport: ReportProblem.Transport = { request in
            await MainActor.run { calls.add(request.url?.path() ?? "") }
            try await Task.sleep(for: .milliseconds(200))
            let response: URLResponse = HTTPURLResponse(url: request.url!, statusCode: 201, httpVersion: nil, headerFields: nil)!
            return (Data(#"{"status":"accepted"}"#.utf8), response)
        }
        let name = "BreakItDrillReport-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let catalog = try await ContentStore.shared.content()
        let model = ReportProblemModel(question: try #require(catalog.question(number: "ACC-3")), transport: transport, defaults: defaults)
        model.reason = .typo
        let base = URL(string: "http://127.0.0.1:18997")
        async let a: Void = model.submit(baseURL: base)
        async let b: Void = model.submit(baseURL: base)
        _ = await (a, b)
        #expect(calls.items.count == 1)
        #expect(model.sent)
    }
}
