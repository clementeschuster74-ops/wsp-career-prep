import Foundation
import Testing
@testable import WSPPrep

/// The question card's rules (src/components/questions/QuestionDetail.tsx): which parts of the
/// answer are open, the last-result chip, the past attempts, the note's autosave, and the fixed
/// frame. The web file's own tests are DOM ones; these pin the same words and numbers.
@MainActor struct CardRulesTests {
    // MARK: answerOpen

    private func defaults() -> (UserDefaults, String) {
        let suite = "CardRulesTests-\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }

    @Test func withKeyPointsNothingStartsOpenAndWithoutThemFullAnswerDoes() {
        let open = AnswerOpen()
        for part in AnswerOpen.Part.allCases {
            #expect(!open.isOpen(part, hasKeyPoints: true))
            #expect(open.isOpen(part, hasKeyPoints: false) == (part == .full))
        }
    }

    @Test func aChoiceOverridesTheDefaultAndSurvivesTheNextQuestion() {
        let (store, suite) = defaults()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        var open = AnswerOpen()
        // No key points: Full answer is open by default, so the first toggle closes it.
        open.toggle(.full, hasKeyPoints: false)
        open.toggle(.past, hasKeyPoints: false)
        #expect(!open.isOpen(.full, hasKeyPoints: false))
        #expect(open.isOpen(.past, hasKeyPoints: false))
        open.save(store)
        // The next question (with key points this time) reads the same choices.
        let next = AnswerOpen.load(store)
        #expect(next == open)
        #expect(!next.isOpen(.full, hasKeyPoints: true))
        #expect(next.isOpen(.past, hasKeyPoints: true))
        #expect(!next.isOpen(.framework, hasKeyPoints: true))
    }

    @Test func theSavedValueIsTheWebsJSONAndJunkIsIgnored() throws {
        let (store, suite) = defaults()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        var open = AnswerOpen()
        open.toggle(.framework, hasKeyPoints: true)
        open.save(store)
        #expect(store.string(forKey: "answerOpen") == #"{"framework":true}"#)
        store.set(#"{"full":"yes","past":false,"other":true}"#, forKey: "answerOpen")
        let loaded = AnswerOpen.load(store)
        #expect(!loaded.isOpen(.full, hasKeyPoints: true))
        #expect(loaded.isOpen(.full, hasKeyPoints: false))
        store.set("not json", forKey: "answerOpen")
        #expect(AnswerOpen.load(store) == AnswerOpen())
    }

    // MARK: The last-result chip

    private func attempt(
        at: Double, _ points: [Drill.PointResult], helped: Bool? = nil, wording: String? = nil, takeaway: String? = nil,
        delivery: Drill.Delivery? = nil
    ) -> Progress.Attempt {
        Progress.Attempt(
            at: at, verdict: .almost, points: points, helped: helped, wording: wording, takeaway: takeaway,
            delivery: delivery, from: nil)
    }

    private func record(_ attempts: [Progress.Attempt]) -> Progress.DrillRecord {
        Progress.DrillRecord(verdict: .almost, at: attempts.last?.at ?? 0, asked: nil, attempts: attempts)
    }

    /// 2026-10-18 12:00 UTC.
    private let oct18 = 1_792_324_800_000.0
    private let utc = TimeZone(identifier: "UTC")!

    @Test func theChipSaysTheBandAndItsTipPerBand() throws {
        #expect(LastResult.of(nil) == nil)
        #expect(LastResult.of(record([])) == nil)

        let shaky = try #require(LastResult.of(record([attempt(at: oct18, [.hit, .missed, .missed])]), timeZone: utc))
        #expect(shaky.band == .shaky && shaky.label == "Shaky")
        #expect(shaky.tip == "Drill it again to firm it up.")
        let shakyTaken = try #require(
            LastResult.of(record([attempt(at: oct18, [.missed, .missed], takeaway: "  Name the cash effect.  ")]), timeZone: utc))
        #expect(shakyTaken.tip == "Name the cash effect.")

        let almost = try #require(LastResult.of(record([attempt(at: oct18, [.hit, .hit, .partial])]), timeZone: utc))
        #expect(almost.band == .almost && almost.label == "Almost There")
        #expect(almost.tip == "One more clean run nails it.")
        let almostTaken = try #require(
            LastResult.of(record([attempt(at: oct18, [.hit, .hit, .partial], takeaway: "Add the tax shield.")]), timeZone: utc))
        #expect(almostTaken.tip == "Add the tax shield.")

        let nailed = try #require(LastResult.of(record([attempt(at: oct18, [.hit, .hit, .hit])]), timeZone: utc))
        #expect(nailed.band == .nailed && nailed.label == "Nailed It")
        #expect(nailed.tip == "You nailed this on Oct 18. Drill it again anytime to keep it fresh.")
        // A takeaway never replaces the Nailed It line.
        let nailedTaken = try #require(
            LastResult.of(record([attempt(at: oct18, [.hit, .hit, .hit], takeaway: "Nothing.")]), timeZone: utc))
        #expect(nailedTaken.tip == nailed.tip)
    }

    @Test func aDeliveryFailKeepsAFullMarkAtAlmostThere() throws {
        let chip = try #require(LastResult.of(record([attempt(at: oct18, [.hit, .hit, .hit], delivery: .fail)]), timeZone: utc))
        #expect(chip.band == .almost)
    }

    // MARK: Past attempts

    @Test func pastAttemptsAreTheLastSixScoredOnesNewestFirst() {
        let attempts = (1...9).map { attempt(at: Double($0) * 86_400_000 + 1_000_000_000_000, [.hit, .missed]) }
            + [attempt(at: 9_999_999_999_999, [])]
        let list = PastAttempt.list(record(attempts), question: "Q", timeZone: utc)
        #expect(list.count == 6)
        #expect(list.map(\.at) == attempts.dropLast().suffix(6).reversed().map(\.at))
        #expect(PastAttempt.list(nil, question: "Q").isEmpty)
        #expect(PastAttempt.list(record([attempt(at: 1, [])]), question: "Q").isEmpty)
    }

    @Test func eachRowHasItsDateBandHelpTakeawayAndWording() throws {
        let rows = PastAttempt.list(
            record([
                attempt(at: oct18, [.hit, .hit, .hit], wording: "Another way"),
                attempt(at: oct18 + 86_400_000, [.hit, .hit, .hit], helped: true, wording: "Q", takeaway: "Needed help."),
                attempt(at: oct18 + 2 * 86_400_000, [.hit, .hit, .hit], delivery: .fail),
            ]),
            question: "Q", timeZone: utc)
        // Newest first.
        #expect(rows.map(\.date) == ["Oct 20", "Oct 19", "Oct 18"])
        // Counting delivery: a delivery-capped 9 reads Almost There here as in the chip.
        #expect(rows[0].band == .almost && rows[0].label == "Almost There")
        #expect(rows[1].band == .shaky && rows[1].helped && rows[1].takeaway == "Needed help.")
        // Asked as: only a wording that differs from the question.
        #expect(rows[1].askedAs == nil)
        #expect(rows[2].band == .nailed && rows[2].askedAs == "Another way" && !rows[2].helped)
    }

    // MARK: The note

    @Test func theNotePreviewIsTheFirstLineCutAtNinetyCharacters() {
        #expect(NotePreview.text("  First line\nSecond") == "First line")
        let long = String(repeating: "a", count: 120)
        #expect(NotePreview.text(long) == String(repeating: "a", count: 90) + "…")
        #expect(NotePreview.text(String(repeating: "a", count: 90)) == String(repeating: "a", count: 90))
    }

    @Test func theNoteSavesAfterAPauseAndOnCloseAndNeverPastTheLimit() async throws {
        var saved: [String] = []
        let draft = NoteDraft(note: "", pause: .milliseconds(30)) { saved.append($0) }
        draft.edit("Rem")
        draft.edit("Remember capex")
        #expect(saved.isEmpty && !draft.saved)
        try await Task.sleep(for: .milliseconds(200))
        // One save of what was typed, after the pause, and "Saved" says so.
        #expect(saved == ["Remember capex"])
        #expect(draft.saved)
        // Typing again clears "Saved"; closing keeps what was typed since the last pause.
        draft.edit("Remember capex and tax")
        #expect(!draft.saved)
        draft.flush()
        #expect(saved == ["Remember capex", "Remember capex and tax"])
        try await Task.sleep(for: .milliseconds(100))
        #expect(saved.count == 2)

        // The limit is 2,000; the counter shows from 1,800.
        draft.edit(String(repeating: "x", count: 1799))
        #expect(draft.counter == nil)
        draft.edit(String(repeating: "x", count: 5000))
        #expect(draft.text.utf16.count == 2000)
        #expect(draft.counter == "2000 / 2000")
        draft.flush()
        #expect(saved.last?.utf16.count == 2000)
        draft.edit(String(repeating: "x", count: 1800))
        #expect(draft.counter == "1800 / 2000")

        // Delete note clears and saves at once.
        draft.delete()
        #expect(draft.text.isEmpty && draft.saved && saved.last == "")
    }

    // MARK: The fixed frame

    @Test func theFrameIsThePhonesRoomOrTheWebsClamp() {
        // iPhone: all the room, never under 420.
        #expect(CardFrame.height(available: 700, regular: false) == 700)
        #expect(CardFrame.height(available: 300, regular: false) == 420)
        // iPad and Mac: clamp(520, room, 700).
        #expect(CardFrame.height(available: 400, regular: true) == 520)
        #expect(CardFrame.height(available: 610, regular: true) == 610)
        #expect(CardFrame.height(available: 1200, regular: true) == 700)
    }

    /// The full answer's header counts its words, Markdown marks and bullets left out.
    @Test func answerSummaryCountsWords() {
        #expect(AnswerSummary.words("**Revenue** grows 10% - then margins") == "5 words")
        #expect(AnswerSummary.words("Yes.") == "1 word")
        #expect(AnswerSummary.words("") == "0 words")
    }
}
