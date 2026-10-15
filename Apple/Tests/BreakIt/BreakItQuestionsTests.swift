import Foundation
import Testing
@testable import WSPPrep

/// Break-it, area 2 (Questions bank), logic.
@MainActor
struct BreakItQuestionsMineTests {
    /// WHAT BREAKS: pressing Add question twice before the sheet has closed adds the question twice
    /// (MY-1 and MY-2 with the same wording). A double tap on the toolbar button, or a held
    /// Command-Return (auto-repeat), reaches `MyQuestionModel.save` again because nothing remembers
    /// that this form was already saved: `saving` is set and cleared inside the one synchronous
    /// call, and `dismiss()` takes effect a frame later.
    ///
    /// STEPS: new model, fill the question and the answer, save, save again with the same model
    /// (what the second tap does).
    ///
    /// EXPECTED: one question in the store. The web's dialog saves once: `saving.current` stays
    /// true across the await and `onClose()` unmounts the form
    /// (src/components/questions/MyQuestionDialog.tsx:44-65). The model's own doc says "saves once:
    /// a second submit while saving is ignored". Either `.busy` or the same saved question is fine;
    /// a second record is not.
    ///
    /// SUSPECT: Apple/Features/Questions/MyQuestionSheet.swift:227-248 (`save(to:in:)`, `saving`
    /// reset by `defer`) and :372-376 (`.saved` only calls `dismiss()`).
    @Test func savingTheSameNewFormTwiceAddsOneQuestion() async throws {
        let catalog = try await ContentStore.shared.content()
        let store = ProgressStore(fileURL: nil)
        let model = MyQuestionModel()
        model.setQ("Why would a strategic buyer pay more than a sponsor?")
        model.setA("Synergies a financial buyer cannot underwrite.")

        guard case .saved(let first) = model.save(to: store, in: catalog) else {
            Issue.record("The first save did not save.")
            return
        }
        _ = model.save(to: store, in: catalog)

        #expect(store.state.mine.count == 1, "A second Add question tap made \(store.state.mine.count) questions: \(store.state.mine.values.map(\.number).sorted())")
        #expect(store.state.mine[first.id]?.q == first.q)
    }
}
