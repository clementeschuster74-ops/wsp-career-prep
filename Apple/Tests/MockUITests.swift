import Foundation
import Testing
@testable import WSPPrep

/// The mock screens' visible rules from the web's M6 work (InterviewRunner.tsx, MockHome.tsx):
/// the answer clock, the results' verdict and rows, and each card's status line.
@MainActor
struct MockUITests {
    static let ib = BehavioralTests.ib

    // MARK: Answer clock

    @Test func theClockIsGreyThenAmberPastThreeQuartersThenRedPastTheLimit() {
        // 74%, 75% (not past it), 76%, the limit itself, and 101% of 120 seconds.
        #expect(AnswerClock.tone(elapsed: 89, limit: 120) == .muted)
        #expect(AnswerClock.tone(elapsed: 90, limit: 120) == .muted)
        #expect(AnswerClock.tone(elapsed: 91, limit: 120) == .warning)
        #expect(AnswerClock.tone(elapsed: 120, limit: 120) == .warning)
        #expect(AnswerClock.tone(elapsed: 121, limit: 120) == .over)
        // A coffee chat's 90 seconds: amber from 68 (67.5 is the line).
        #expect(AnswerClock.tone(elapsed: 67, limit: 90) == .muted)
        #expect(AnswerClock.tone(elapsed: 68, limit: 90) == .warning)
    }

    @Test func theClockReadsMinutesAndPaddedSecondsAndNeverGoesBelowNothing() {
        #expect(AnswerClock.clock(0) == "0:00")
        #expect(AnswerClock.clock(65) == "1:05")
        #expect(AnswerClock.clock(120) == "2:00")
        #expect(AnswerClock.elapsed(since: 10_000, now: 5_000) == 0)
        #expect(AnswerClock.elapsed(since: 0, now: 41_600) == 42)
    }

    @Test func theClockStartsAtTheLaterOfAskedAndReturned() {
        #expect(AnswerClock.askedAt(current: 1_000, since: 5_000) == 5_000)
        #expect(AnswerClock.askedAt(current: 9_000, since: 5_000) == 9_000)
        #expect(AnswerClock.askedAt(current: nil, since: 5_000) == 5_000)
    }

    @Test func theAimIsInSecondsOrWholeMinutes() {
        #expect(AnswerClock.aim(90) == "Aim for about 90 seconds")
        #expect(AnswerClock.aim(120) == "Aim for about 2 minutes")
        #expect(AnswerClock.aim(60) == "Aim for about 1 minute")
    }

    // MARK: Results

    @Test func theVerdictLineHasTheWebsFourVariantsAndNoneForOtherMocks() async throws {
        let catalog = try await ContentStore.shared.content()
        let filler = try BehavioralTests.filler(in: catalog)
        func verdict(_ scores: [Double], _ mix: String = "technical") -> String? {
            InterviewStage.verdictLine(BehavioralTests.mock(mix, scores, filler: filler), in: catalog)
        }
        #expect(verdict([8, 8, 8, 8]) == "Passed: this counts as a technical mock passed.")
        #expect(verdict([8, 8, 8, 8], "behavioral") == "Passed: this counts as a behavioral & fit mock passed.")
        #expect(verdict([8, 8, 8]) == "Not passed: too short. A pass needs at least 4 answers.")
        #expect(verdict([8, 8, 3, 3]) == "Not passed: 2 of 4 answers at Almost There or better; a pass needs 3.")
        #expect(verdict([8, 8, 8, 8, 3, 3, 3, 3]) == "Not passed: 4 of 8 answers at Almost There or better; a pass needs 6.")
        // Not one of the three kinds that count toward Ready: no line.
        let single = BehavioralTests.mock("technical", [8, 8, 8, 8], topics: ["Valuation"], filler: filler)
        #expect(InterviewStage.verdictLine(single, in: catalog) == nil)
    }

    @Test func anAlwaysAskedShakyAnswerNamesItself() async throws {
        let catalog = try await ContentStore.shared.content()
        let always = try #require(catalog.topicQuestions["Valuation"]?.first { Relevance.askTierOf(Self.ib, $0, in: catalog) == .always })
        let filler = try BehavioralTests.filler(in: catalog)
        let m = BehavioralTests.mock("technical", [2, 8, 8, 8, 8], numbers: [always.number], filler: filler)
        #expect(InterviewStage.verdictLine(m, in: catalog) == "Not passed: 1 always-asked question came back Shaky.")
    }

    @Test func theMissingSummaryAndTheRowNoteUseTheWebsWords() {
        #expect(InterviewStage.missingSummaryLine(answers: 0) == "No questions were answered.")
        #expect(InterviewStage.missingSummaryLine(answers: 3) == "The written assessment isn’t here: the AI couldn’t be reached when the interview ended.")
        func answer(_ takeaway: String, _ delivery: Drill.Delivery?) -> Progress.MockAnswer {
            .init(number: "BEH-1", asked: "", score: 5, takeaway: takeaway, delivery: delivery)
        }
        #expect(InterviewStage.rowNote(answer("Lead with the answer.", .fail)) == "Lead with the answer.")
        #expect(InterviewStage.rowNote(answer("", .fail)) == "Poorly built: lead with the answer and keep it tight.")
        #expect(InterviewStage.rowNote(answer("", nil)) == nil)
    }

    // MARK: Mock home cards

    @Test func aCardShowsNothingUntilTriedThenItsLastBandAndWhereTheKindsPassStands() async throws {
        let catalog = try await ContentStore.shared.content()
        let filler = try BehavioralTests.filler(in: catalog)
        let card = try #require(MockSuggestions.suggestionsFor(Self.ib, { _ in 8 }, [:], in: catalog).first { $0.setup.mix == .technical && $0.setup.topics.count != 1 })
        func result(_ state: Progress.State) -> MockHomeView.CardResult { MockHomeView.result(card, role: Self.ib, state: state, in: catalog) }

        // Untried: no ring, and "Not yet" isn't shown.
        #expect(result(Progress.State()) == .init(last: nil, passed: false, pass: nil))

        var tried = BehavioralTests.mock("technical", [8, 8, 8], filler: filler)
        tried.setup.from = card.id
        var state = Progress.State()
        state.mocks[tried.id] = tried
        let last = try #require(result(state).last)
        #expect(QuestionMeta.bandLabel(last) == "Almost There")
        #expect(result(state).pass == "Too short (3)" && !result(state).passed)

        var passed = BehavioralTests.mock("technical", [8, 8, 8, 8], filler: filler)
        passed.setup.from = card.id
        state.mocks[passed.id] = passed
        #expect(result(state).pass == "Passed" && result(state).passed)
        #expect(result(state).last.map(QuestionMeta.bandLabel) == "Almost There")
    }

    @Test func aFormatCardHasNoPassLineAndCoffeeChatAndResumeStoryComeFirst() async throws {
        let catalog = try await ContentStore.shared.content()
        for role in catalog.roles {
            let cards = MockSuggestions.suggestionsFor(role, { _ in 8 }, [:], in: catalog)
            let formats = cards.filter { $0.setup.format != nil }
            #expect(MockCatalog.catalogFor(role).prefix(2).map(\.title) == ["Coffee chat", "Resume story"], "\(role)")
            #expect(formats.count == 2, "\(role)")
            for f in formats {
                #expect(MockHomeView.result(f, role: role, state: Progress.State(), in: catalog) == .init(last: nil, passed: false, pass: nil))
            }
        }
    }
}
