import Foundation
import Testing
@testable import WSPPrep

/// The study session (src/components/session/SessionView.test.tsx) on `SessionModel`, with a fake
/// tutor standing in for server/session.ts as the web test's fake fetch does: it opens on the first
/// concept, then marks it understood after the student's answer and moves to the second. Same
/// session (acc-fs-3), same inputs and expected outputs. React-only checks (roles, focus rings, the
/// DOM never running markup) are listed in the port's report; the rail's own rendering is pinned by
/// SessionRailTests.
@MainActor struct SessionViewTests {
    typealias Reply = SessionAI.SessionReply

    /// Records every request; answers at once, or holds the reply until the test releases it.
    @MainActor final class FakeTutor {
        var calls: [SessionAI.Request] = []
        var answer: (SessionAI.Request) -> Reply?
        var hold = false
        private var held: [CheckedContinuation<Reply?, Never>] = []

        init(_ answer: @escaping (SessionAI.Request) -> Reply?) {
            self.answer = answer
        }

        func call(_ request: SessionAI.Request) async -> Reply? {
            calls.append(request)
            guard hold else { return answer(request) }
            return await withCheckedContinuation { held.append($0) }
        }

        /// Waits until a held call is waiting.
        func waiting() async {
            while held.isEmpty { await Task.yield() }
        }

        func release(_ reply: Reply?) {
            held.removeFirst().resume(returning: reply)
        }
    }

    /// The ids each first save hands to the route (the web's `?c=`).
    @MainActor final class Saves {
        var ids: [String] = []
    }

    /// Whether the fake Coach answers its readiness check.
    @MainActor final class Coach {
        var answers = false
    }

    private let lessonId = "acc-fs-3"

    private func setup() async throws -> (Catalog, [Syllabus.SyllabusItem], ProgressStore) {
        let catalog = try await ContentStore.shared.content()
        let syllabus = Syllabus.syllabusFor(lessonId, in: catalog)
        try #require(syllabus.count >= 3)
        return (catalog, syllabus, ProgressStore(fileURL: nil))
    }

    /// The web test's default tutor.
    private func standard(_ syllabus: [Syllabus.SyllabusItem]) -> FakeTutor {
        FakeTutor { request in
            request.text.isEmpty
                ? Reply(reply: "Welcome. Why is depreciation called non-cash?", current: syllabus[0].id, updates: [])
                : Reply(
                    reply: "Exactly. Next, the tax shield: what does it save?",
                    current: syllabus[1].id,
                    updates: [SessionAI.Update(concept: syllabus[0].id, status: .understood)])
        }
    }

    private func model(
        _ catalog: Catalog,
        _ progress: ProgressStore,
        _ tutor: FakeTutor,
        focus: String? = nil,
        conversation: String? = nil,
        entry: CoachMode.StudyEntry? = nil,
        reach: @escaping @Sendable () async -> Bool = { true }
    ) -> SessionModel {
        SessionModel(
            session: .lesson(lessonId: lessonId),
            focus: focus,
            conversation: conversation,
            entry: entry,
            catalog: catalog,
            progress: progress,
            reach: reach,
            tutor: { request in await tutor.call(request) })
    }

    private func texts(_ m: SessionModel) -> [String] { m.messages.map(\.text) }

    @Test func aStudySessionWorksThroughItsConceptsSavingEachCheck() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let m = model(catalog, progress, standard(syllabus))
        m.start()
        await m.settle()
        // The tutor opens instead of the scripted opener
        #expect(texts(m) == ["Welcome. Why is depreciation called non-cash?"])
        #expect(m.send("No cash leaves."))
        await m.settle()
        #expect(texts(m).last == "Exactly. Next, the tax shield: what does it save?")
        // Saved, so the Study Sessions card and Focus Areas can see it
        #expect(progress.state.sessions[lessonId]?[syllabus[0].id]?.status == .understood)
    }

    @Test func inThisSessionShowsEachConceptTheGoalTheConversationsAndNewConversation() async throws {
        let (catalog, syllabus, progress) = try await setup()
        progress.recordSessionConcept(lessonId, syllabus[2].id, .shaky)
        let m = model(catalog, progress, standard(syllabus))
        m.start()
        await m.settle()
        #expect(SessionRail.summary(m.checklist, m.status) == "0 of \(syllabus.count) understood · 1 shaky")
        #expect(SessionRail.mark(for: syllabus[2], nowID: SessionRail.nowID(m.checklist, m.status, current: m.current), status: m.status) == .shaky)
        // Nothing said yet: no conversation to list, nor a new one to start
        #expect(!m.spoke)
        #expect(WSPPrep.Progress.conversationsFor(progress.state, lessonId).isEmpty)

        m.send("No cash leaves.")
        await m.settle()
        #expect(SessionRail.summary(m.checklist, m.status) == "1 of \(syllabus.count) understood · 1 shaky")
        let now = SessionRail.nowID(m.checklist, m.status, current: m.current)
        #expect(SessionRail.mark(for: syllabus[0], nowID: now, status: m.status) == .understood)
        #expect(now == syllabus[1].id)
        let conversations = WSPPrep.Progress.conversationsFor(progress.state, lessonId)
        let started = try #require(SessionRail.startedLine(conversations))
        #expect(started.wholeMatch(of: /Started \w+ \d+ · 1 conversation/) != nil)
        // Narrower screens reach the same content from the bar's pill
        #expect(SessionRail.conceptLabel(m.checklist, m.status, current: m.current) == "Concept 2 of \(syllabus.count)")
        #expect(m.spoke)
    }

    @Test func aNewSessionStartsOnItsFirstConceptWithOnlyTheTypingMarkUntilTheTutorOpens() async throws {
        let (catalog, syllabus, progress) = try await setup()
        // The tutor's opening suggests a later concept (a weak spot); the student hasn't chosen yet
        let tutor = FakeTutor { _ in nil }
        tutor.hold = true
        let m = model(catalog, progress, tutor)
        #expect(m.current == syllabus[0].id)
        // No scripted opener above the typing mark
        #expect(m.typing)
        #expect(m.messages.isEmpty)
        m.start()
        await tutor.waiting()
        tutor.release(Reply(reply: "Shall we start with the tax shield?", current: syllabus[2].id, updates: []))
        await m.settle()
        #expect(texts(m) == ["Shall we start with the tax shield?"])
        #expect(!m.typing)
        #expect(m.current == syllabus[0].id)
    }

    @Test func openedFromFocusAreasTheTutorIsToldWhichConceptToStartWith() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let tutor = standard(syllabus)
        let m = model(catalog, progress, tutor, focus: "depreciation-tax-shield")
        m.start()
        await m.settle()
        #expect(texts(m) == ["Welcome. Why is depreciation called non-cash?"])
        #expect(tutor.calls.first?.focus?.id == "depreciation-tax-shield")
    }

    @Test func multilineMessagesKeepTheirExactTextWhenSavedAndReopened() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let url = "https://example.com/\(String(repeating: "financial-reference-", count: 30))"
        let tutorText = "First line.\n\nSecond line: \(url)\n<script>alert(\"tutor\")</script>"
        let studentText = "My answer.\n\nTwo  spaces stay.\n\(url)\n<script>alert(\"student\")</script>"
        let tutor = FakeTutor { request in
            Reply(reply: request.text.isEmpty ? tutorText : "Saved your answer.", current: syllabus[0].id, updates: [])
        }
        let saves = Saves()
        let first = model(catalog, progress, tutor)
        first.onFirstSave = { saves.ids.append($0) }
        first.start()
        await first.settle()
        #expect(texts(first) == [tutorText])
        first.send(studentText)
        await first.settle()
        #expect(tutor.calls[1].text == studentText)
        let id = try #require(saves.ids.first)
        #expect(saves.ids == [id])
        let saved = try #require(progress.conversationById(id))
        #expect(saved.messages == [
            WSPPrep.Progress.Message(from: .coach, text: tutorText),
            WSPPrep.Progress.Message(from: .student, text: studentText),
            WSPPrep.Progress.Message(from: .coach, text: "Saved your answer."),
        ])
        first.leave()

        let reopened = model(catalog, progress, tutor, conversation: id)
        reopened.start()
        await reopened.settle()
        #expect(texts(reopened) == [tutorText, studentText, "Saved your answer."])
        #expect(tutor.calls.count == 2)
    }

    @Test func eachTimeYouStudyIsASavedConversationThatResumesAndANewOneStartsFresh() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let tutor = standard(syllabus)
        let saves = Saves()
        let first = model(catalog, progress, tutor)
        first.onFirstSave = { saves.ids.append($0) }
        first.start()
        await first.settle()
        first.send("No cash leaves.")
        await first.settle()
        // The conversation's id goes in the route, so a reload reopens it
        let id = try #require(saves.ids.first)
        first.leave()

        // Coming back resumes it, without a new opening, and without counting as activity
        let calledBefore = tutor.calls.count
        let savedAt = try #require(progress.conversationById(id)).updatedAt
        try await Task.sleep(for: .milliseconds(5))
        let second = model(catalog, progress, tutor)
        second.start()
        await second.settle()
        #expect(texts(second).contains("No cash leaves."))
        #expect(texts(second).contains { $0.contains("Next, the tax shield") })
        #expect(tutor.calls.count == calledBefore)
        #expect(progress.conversationById(id)?.updatedAt == savedAt)
        #expect(second.resumedId == id)
        // New conversation is offered
        #expect(second.spoke)
        second.leave()

        // A new one starts fresh with the tutor's opening
        let fresh = model(catalog, progress, tutor, conversation: "new")
        fresh.start()
        await fresh.settle()
        #expect(texts(fresh) == ["Welcome. Why is depreciation called non-cash?"])
    }

    private func bank(_ catalog: Catalog) -> [Question] {
        catalog.chapters.flatMap { catalog.topicQuestions[$0.name] ?? [] }
    }

    @Test func anAttachedQuestionGoesWithTheNextTurnOnlyWithWhetherItsAnswerWasShown() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let ours = try #require(bank(catalog).first { $0.lesson == lessonId })
        let other = try #require(bank(catalog).first { $0.lesson != lessonId })
        let tutor = standard(syllabus)
        let m = model(catalog, progress, tutor)
        m.start()
        await m.settle()
        #expect(m.takesAttachments)
        // Picked from the bank, then removed: it's gone
        m.picking = true
        m.pick(other)
        #expect(!m.picking)
        #expect(m.attached?.question.number == other.number)
        m.attached = nil
        // Closed without a pick: nothing attached
        m.picking = true
        m.pick(nil)
        #expect(m.attached == nil)

        // Attach this session's question, show its answer, then send
        m.pick(ours)
        #expect(m.attached?.open == false)
        m.toggleAttached()
        #expect(m.attached?.open == true)
        m.send("Walk me through it.")
        await m.settle()
        let sent = try #require(tutor.calls.last)
        #expect(sent.text == "Walk me through it.")
        #expect(sent.attached == SessionAI.Attached(number: ours.number, q: ours.q, a: ours.a, answerShown: true))
        // It goes with that turn only, and the transcript keeps which question it was
        #expect(m.attached == nil)
        #expect(texts(m).contains("\(ours.number) · \(ours.q)\n\nWalk me through it."))
    }

    @Test func theTutorIsToldWhenAnAttachedQuestionsAnswerWasNeverShown() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let first = try #require(bank(catalog).first { $0.lesson == lessonId })
        let tutor = standard(syllabus)
        let m = model(catalog, progress, tutor)
        m.start()
        await m.settle()
        m.pick(first)
        m.send("Help?")
        await m.settle()
        #expect(tutor.calls.last?.attached?.answerShown == false)
        // Without anything attached, nothing goes
        let before = tutor.calls.count
        m.send("More?")
        await m.settle()
        #expect(tutor.calls.count == before + 1)
        #expect(tutor.calls.last?.attached == nil)
    }

    @Test func filesGoWithTheNextTurnOnlyAndTheTranscriptKeepsJustTheirNames() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let tutor = standard(syllabus)
        let saves = Saves()
        let m = model(catalog, progress, tutor)
        m.onFirstSave = { saves.ids.append($0) }
        m.start()
        await m.settle()
        m.files = [
            CoachBridge.CoachFile(name: "notes.md", type: "text/markdown", size: 16, content: "D&A is non-cash."),
            CoachBridge.CoachFile(name: "model.csv", type: "text/csv", size: 12, content: "year,da\n1,10"),
        ]
        m.send("Check my notes.")
        await m.settle()
        let sent = try #require(tutor.calls.last)
        #expect(sent.text == "Check my notes.")
        #expect(sent.files == [
            SessionAI.File(name: "notes.md", content: "D&A is non-cash."),
            SessionAI.File(name: "model.csv", content: "year,da\n1,10"),
        ])
        #expect(m.files.isEmpty)
        #expect(texts(m).contains("Attached: notes.md, model.csv\n\nCheck my notes."))
        // Saved with the names only; the next turn carries no files
        let id = try #require(saves.ids.first)
        let saved = try #require(progress.conversationById(id))
        let data = try JSONEncoder().encode(saved)
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(!json.contains("D&A is non-cash."))
        let before = tutor.calls.count
        m.send("More?")
        await m.settle()
        #expect(tutor.calls.count == before + 1)
        #expect(tutor.calls.last?.files == nil)
    }

    @Test func tooLargeFilesAreRefusedWithTheCoachsMessageAndNothingIsSent() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let tutor = standard(syllabus)
        let m = model(catalog, progress, tutor)
        m.start()
        await m.settle()
        let big = String(repeating: "x", count: 4000)
        m.files = [
            CoachBridge.CoachFile(name: "a.txt", type: "text/plain", size: 4000, content: big),
            CoachBridge.CoachFile(name: "b.txt", type: "text/plain", size: 4000, content: big),
        ]
        let before = tutor.calls.count
        #expect(!m.send("Check these."))
        #expect(m.notice == CoachBridge.TOO_LARGE)
        #expect(m.files.count == 2)
        #expect(tutor.calls.count == before)
    }

    @Test func aLateTutorResponseAfterLeavingCannotMarkConceptsOrSaveAReply() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let tutor = FakeTutor { _ in nil }
        tutor.hold = true
        let m = model(catalog, progress, tutor)
        m.start()
        await tutor.waiting()
        m.leave()
        tutor.release(Reply(
            reply: "Late.", current: syllabus[0].id,
            updates: [SessionAI.Update(concept: syllabus[0].id, status: .understood)]))
        await m.settle()
        #expect(progress.state.sessions[lessonId] == nil)
        #expect(!texts(m).contains("Late."))
    }

    @Test func repeatedSubmitSendsOneTutorTurnAndAlwaysReleasesTheBusyState() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let tutor = standard(syllabus)
        let m = model(catalog, progress, tutor)
        m.start()
        await m.settle()
        #expect(m.send("Synthetic answer"))
        #expect(!m.send("Synthetic answer"))
        await m.settle()
        #expect(texts(m).last == "Exactly. Next, the tax shield: what does it save?")
        #expect(tutor.calls.filter { $0.text == "Synthetic answer" }.count == 1)
        #expect(!m.typing)
    }

    @Test func resetWhileATutorTurnIsPendingWinsOverItsLateConceptUpdates() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let tutor = standard(syllabus)
        let m = model(catalog, progress, tutor)
        m.start()
        await m.settle()
        tutor.hold = true
        m.send("Before reset")
        await tutor.waiting()
        progress.resetProgress()
        tutor.release(Reply(
            reply: "Late reset reply.", current: syllabus[1].id,
            updates: [SessionAI.Update(concept: syllabus[0].id, status: .understood)]))
        await m.settle()
        #expect(progress.state.sessions[lessonId] == nil)
        #expect(progress.state.conversations.isEmpty)
        #expect(!texts(m).contains("Late reset reply."))
    }

    @Test func aFreshTurnAfterResetStartsANewSavedConversationWithoutOldMessagesOrConcepts() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let tutor = standard(syllabus)
        let saves = Saves()
        let m = model(catalog, progress, tutor)
        m.onFirstSave = { saves.ids.append($0) }
        m.start()
        await m.settle()
        m.send("First answer")
        await m.settle()
        let oldId = try #require(saves.ids.last)
        progress.resetProgress()
        tutor.answer = { _ in
            Reply(
                reply: "Fresh reply.", current: syllabus[2].id,
                updates: [SessionAI.Update(concept: syllabus[2].id, status: .shaky)])
        }
        m.send("A later turn")
        await m.settle()
        #expect(texts(m).last == "Fresh reply.")
        let freshId = try #require(saves.ids.last)
        #expect(freshId != oldId)
        #expect(progress.conversationById(oldId) == nil)
        let saved = try #require(progress.conversationById(freshId))
        #expect(saved.messages == [
            WSPPrep.Progress.Message(from: .student, text: "A later turn"),
            WSPPrep.Progress.Message(from: .coach, text: "Fresh reply."),
        ])
        #expect(saved.covered == [syllabus[2].id])
        #expect(progress.state.sessions[lessonId]?[syllabus[0].id] == nil)
        #expect(progress.state.sessions[lessonId]?[syllabus[2].id]?.status == .shaky)
        let request = try #require(tutor.calls.last)
        #expect(request.history.isEmpty)
        #expect(request.status.isEmpty)
        #expect(request.current == nil)
        #expect(request.record.isEmpty)
        #expect(request.fromDrill == nil)
        #expect(texts(m).contains("First answer"))
    }

    /// The drill a session came from goes out as its score with the delivery cap, as the web's
    /// `outOf10(points, helped, delivery)`: every point hit but a failed delivery is 9, not 10.
    @Test func theDrillASessionCameFromCarriesItsScoreWithTheDeliveryCap() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let question = try #require(catalog.all.first)
        progress.recordDrill(question.id, .init(verdict: .almost, points: [.hit, .hit], takeaway: "Lead with the answer.", delivery: .fail))
        let tutor = standard(syllabus)
        let m = SessionModel(
            session: .lesson(lessonId: lessonId), from: question.number, catalog: catalog, progress: progress,
            reach: { true }, tutor: { request in await tutor.call(request) })
        m.start()
        await m.settle()
        let drill = try #require(tutor.calls.first?.fromDrill)
        #expect(drill.number == question.number)
        #expect(drill.score == 9)
        #expect(drill.takeaway == "Lead with the answer.")
    }

    /// No gateway, or a gateway that doesn't answer: the Coach's readiness check fails either way.
    @Test func whenTheCoachDoesNotAnswerNothingIsSentOrSavedAndNoStatusOrHistoryAppears() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let tutor = standard(syllabus)
        let saves = Saves()
        let before = progress.state
        // Opened from the start screen with a first message, as well as typed into
        let entry = CoachMode.StudyEntry(message: "Where do I start?", files: [], attached: nil, voice: false)
        let m = model(catalog, progress, tutor, entry: entry, reach: { false })
        m.onFirstSave = { saves.ids.append($0) }
        m.start()
        await m.settle()
        // No scripted opener: the screen shows "not connected", holding the start screen's message
        #expect(m.connection == .unavailable)
        #expect(m.messages.isEmpty)
        #expect(m.held == "Where do I start?")
        #expect(!m.send("Is EBITDA a proxy for cash flow?"))
        await m.settle()
        #expect(m.messages.isEmpty)
        #expect(tutor.calls.isEmpty)
        #expect(saves.ids.isEmpty)
        // Nothing written, so no "In progress" status and no Search or Recent entry
        #expect(progress.state == before)
        let lesson = try #require(Sessions.findLesson(lessonId, in: catalog)?.lesson)
        #expect(SessionStatus.sessionStatus(lesson, progress.state, in: catalog) == .notStarted)
        #expect(HistorySearch.studyHistory(progress.state, in: catalog).isEmpty)
        // A tab switch away and back keeps the held message (the start screen has cleared its own)
        m.leave()
        #expect(!m.left)
        #expect(m.held == "Where do I start?")
    }

    @Test func aCoachServerWithoutItsAIIsNotConnectedAndNothingIsSaved() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let tutor = standard(syllabus)
        let before = progress.state
        let noKey = CoachAPI.Status(status: "unavailable", catalogVersion: nil)
        let m = model(catalog, progress, tutor, reach: { SessionModel.answers(noKey) })
        m.start()
        await m.settle()
        #expect(m.connection == .unavailable)
        #expect(!m.send("Is EBITDA a proxy for cash flow?"))
        await m.settle()
        #expect(tutor.calls.isEmpty)
        #expect(progress.state == before)
        #expect(SessionModel.answers(CoachAPI.Status(status: "ready", catalogVersion: nil)))
        #expect(!SessionModel.answers(nil))
    }

    @Test func reconnectChecksAgainAndOnceTheCoachAnswersSendsTheHeldMessageOnce() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let tutor = standard(syllabus)
        let coach = Coach()
        let entry = CoachMode.StudyEntry(message: "Where do I start?", files: [], attached: nil, voice: false)
        let m = model(catalog, progress, tutor, entry: entry, reach: { await coach.answers })
        #expect(m.connection == .checking)
        m.start()
        await m.settle()
        #expect(m.connection == .unavailable)
        coach.answers = true
        m.start()
        // Reconnect shows loading until the check answers
        #expect(m.connection == .checking)
        await m.settle()
        #expect(m.connected)
        #expect(tutor.calls.map(\.text) == ["Where do I start?"])
        #expect(texts(m).first == "Where do I start?")
        // Opened: checking again sends nothing more
        m.start()
        await m.settle()
        #expect(tutor.calls.count == 1)
    }

    @Test func aFailedTutorReplyShowsRetryWhichSendsTheSameTurnAgain() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let tutor = standard(syllabus)
        let m = model(catalog, progress, tutor)
        m.start()
        await m.settle()
        tutor.answer = { _ in nil }
        #expect(m.send("No cash leaves."))
        await m.settle()
        // No canned reply: the failure, with the student's line kept and saved
        #expect(m.failed)
        #expect(texts(m).last == "No cash leaves.")
        #expect(WSPPrep.Progress.conversationsFor(progress.state, lessonId).first?.messages.last?.text == "No cash leaves.")
        tutor.answer = standard(syllabus).answer
        m.retry()
        await m.settle()
        #expect(!m.failed)
        #expect(tutor.calls.suffix(2).map(\.text) == ["No cash leaves.", "No cash leaves."])
        #expect(Array(texts(m).suffix(2)) == ["No cash leaves.", "Exactly. Next, the tax shield: what does it save?"])
        #expect(progress.state.sessions[lessonId]?[syllabus[0].id]?.status == .understood)
    }

    // MARK: Live voice

    @Test func aSpokenTurnIsTheTypedTurnAndVoiceSaysTheTutorsReply() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let m = model(catalog, progress, standard(syllabus))
        m.start()
        await m.settle()
        let reply = try await m.voiceTurn("No cash leaves.")
        #expect(reply == "Exactly. Next, the tax shield: what does it save?")
        // Saved as the student's line and the tutor's, like a typed turn.
        #expect(Array(texts(m).suffix(2)) == ["No cash leaves.", reply])
        #expect(progress.state.sessions[lessonId]?[syllabus[0].id]?.status == .understood)
    }

    @Test func aSpokenTurnThatCantGoThrowsSoVoiceSaysItCouldntReachTheCoach() async throws {
        let (catalog, syllabus, progress) = try await setup()
        let m = model(catalog, progress, standard(syllabus), reach: { false })
        m.start()
        await m.settle()
        await #expect(throws: CancellationError.self) { try await m.voiceTurn("No cash leaves.") }
        let offline = model(catalog, progress, FakeTutor { _ in nil })
        offline.start()
        await offline.settle()
        await #expect(throws: CancellationError.self) { try await offline.voiceTurn("Hello") }
    }
}
