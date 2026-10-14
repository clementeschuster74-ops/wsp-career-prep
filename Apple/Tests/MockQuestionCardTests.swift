import Testing
@testable import WSPPrep

/// The question card's keyboard rules (src/components/mock/QuestionCard.tsx:43-86). The web file has
/// no test of its own; these pin its arithmetic: the highlight starts on the first pickable option,
/// ↑/↓ wrap and skip disabled options, and 1–9 pick only options that exist.
struct MockQuestionCardTests {
    private let options = [
        CardOption(id: "a", label: "A", disabled: "No questions yet"),
        CardOption(id: "b", label: "B"),
        CardOption(id: "c", label: "C", disabled: "No questions yet"),
        CardOption(id: "d", label: "D"),
    ]

    @Test func startsOnTheFirstPickableOption() {
        #expect(CardKeys.first(options) == 1)
        #expect(CardKeys.first([CardOption(id: "a", label: "A")]) == 0)
        // None pickable, or none at all: Math.max(0, -1).
        #expect(CardKeys.first([CardOption(id: "a", label: "A", disabled: "x")]) == 0)
        #expect(CardKeys.first([]) == 0)
    }

    @Test func arrowsWrapAndSkipDisabled() {
        #expect(CardKeys.step(from: 1, by: 1, in: options) == 3)
        #expect(CardKeys.step(from: 3, by: 1, in: options) == 1)
        #expect(CardKeys.step(from: 1, by: -1, in: options) == 3)
        #expect(CardKeys.step(from: 3, by: -1, in: options) == 1)
        let all = options.map { CardOption(id: $0.id, label: $0.label) }
        #expect(CardKeys.step(from: 0, by: -1, in: all) == 3)
        #expect(CardKeys.step(from: 3, by: 1, in: all) == 0)
    }

    @Test func noPickableOptionComesBackToTheStart() {
        let none = [CardOption(id: "a", label: "A", disabled: "x"), CardOption(id: "b", label: "B", disabled: "y")]
        #expect(CardKeys.step(from: 0, by: 1, in: none) == 0)
        #expect(CardKeys.step(from: 1, by: -1, in: none) == 1)
        #expect(CardKeys.step(from: 0, by: 1, in: []) == 0)
    }

    @Test func digitsPickExistingOptions() {
        #expect(CardKeys.digit("1", count: 4) == 0)
        #expect(CardKeys.digit("4", count: 4) == 3)
        #expect(CardKeys.digit("5", count: 4) == nil)
        #expect(CardKeys.digit("0", count: 4) == nil)
        #expect(CardKeys.digit("9", count: 12) == 8)
        #expect(CardKeys.digit("12", count: 12) == nil)
        #expect(CardKeys.digit("a", count: 4) == nil)
        #expect(CardKeys.digit("", count: 4) == nil)
    }
}
