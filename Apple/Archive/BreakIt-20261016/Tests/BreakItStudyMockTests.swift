import Foundation
import Testing
@testable import WSPPrep

// Break-it, area 5 (Study and Mock), logic tests. Real stores and the bundled bank only; the real
// clients are pointed at a closed spare port (127.0.0.1:18997) through the app's real settings key
// (`GatewaySettings.key`). Both tests guard backlog rows (expected to pass today).

private let breakItStudyMockIB = "Investment Banking"

/// Points the app's real gateway setting at a closed spare port for the test and puts it back.
@MainActor
private func breakItStudyMockWithClosedGateway(_ body: () async throws -> Void) async rethrows {
    let before = StoreFiles.defaults.string(forKey: GatewaySettings.key)
    GatewaySettings.save(URL(string: "http://127.0.0.1:18997"))
    defer {
        if let before { StoreFiles.defaults.set(before, forKey: GatewaySettings.key) } else { GatewaySettings.save(nil) }
    }
    try await body()
}

// They set a process-wide setting, so they run one at a time.
@Suite(.serialized) @MainActor
struct BreakItStudyMockGatewayDownTests {
    // MARK: 1. (guards backlog row) A gateway that is set but unreachable is "not connected"

    /// GUARDS backlog "5 Study: Gateway set but unreachable: not connected, nothing sent or saved,
    /// no In progress / Search / Recent entry" (review a097c6d, closed in coach 66a2f04).
    /// STEPS: gateway saved as http://127.0.0.1:18997 (nothing listens); open a lesson with a
    /// tutor (acc-fs-3) through the real status check; try to send.
    /// EXPECTED: connection is `.unavailable`, no scripted or tutor line, send refused, no
    /// conversation and no concept mark saved, so the lesson stays "Not started" (owner decision 28).
    /// SUSPECT: Apple/Features/Study/SessionView.swift:281 (`reach` default), :387 (`start`).
    @Test func anUnreachableGatewayShowsNotConnectedAndSavesNothing() async throws {
        let catalog = try await ContentStore.shared.content()
        let progress = ProgressStore(fileURL: nil)
        try await breakItStudyMockWithClosedGateway {
            let m = SessionModel(session: .lesson(lessonId: "acc-fs-3"), catalog: catalog, progress: progress)
            m.start()
            await m.settle()
            #expect(m.connection == .unavailable)
            #expect(m.messages.isEmpty, "A scripted line shows with no Coach behind it.")
            #expect(!m.send("No cash leaves."))
            await m.settle()
            #expect(progress.state.conversations.isEmpty)
            #expect(progress.state.sessions.isEmpty)
            let found = try #require(Sessions.findLesson("acc-fs-3", in: catalog))
            #expect(SessionStatus.sessionStatus(found.lesson, progress.state, in: catalog) == .notStarted)
        }
    }

    // MARK: 2. (guards backlog row) Results after a gateway drop

    /// GUARDS backlog "5 Mock: results after a gateway drop". With a gateway that is set but does
    /// not answer, an interview still runs on the rules (the setting's own footer: "mocks use
    /// scripted replies"); ending it must give saved Results, not a hang or a lost answer.
    /// STEPS: gateway at the closed port; start a quick technical mock; answer once through the
    /// real interviewer client; End.
    /// EXPECTED: the student's turn and one scored answer are saved, the mock is done with no
    /// summary, and Results can show the average (src/components/mock/InterviewRunner.tsx:160-171
    /// `finish`, :276 `end`, :488 the average line).
    /// SUSPECT: Apple/Features/Mock/InterviewRunnerView.swift:214-277 (`answer`), :312-325 (`finish`), :342 (`end`).
    @Test func anInterviewAnsweredAndEndedWithTheGatewayDownStillHasResults() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let m = Mock.startMock(
            InterviewRunnerTests.setup { $0.mix = .technical; $0.length = .quick }, breakItStudyMockIB, Mock.Lists(), in: catalog)
        store.saveMock(m)
        try await breakItStudyMockWithClosedGateway {
            let model = InterviewRunnerModel(id: m.id, progress: store, catalog: catalog)
            try await #require(model.send("My answer, gateway down")).value
            try await #require(model.end()).value
        }
        let done = try #require(store.mockById(m.id))
        #expect(done.done)
        #expect(done.summary == nil)
        #expect(done.current == nil)
        #expect(done.rounds[0].answers.count == 1)
        #expect(done.rounds[0].turns.contains { $0.from == .student && $0.text == "My answer, gateway down" })
        #expect(InterviewStage.averageLine(done) == "Average across 1 question")
    }
}
