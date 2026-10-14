import Testing
@testable import WSPPrep

/// AnswerText's paragraph split (src/components/questions/AnswerText.tsx): `split(/\n+/)`, blank
/// lines dropped. The web file has no test of its own; these pin the rule the answers rely on.
struct AnswerTextTests {
    @Test func oneParagraphPerLine() {
        #expect(AnswerText.paragraphs("First.\nSecond.") == ["First.", "Second."])
        #expect(AnswerText.paragraphs("Only one.") == ["Only one."])
    }

    @Test func runsOfNewlinesAndBlankLinesMakeNoEmptyParagraphs() {
        #expect(AnswerText.paragraphs("A\n\n\nB") == ["A", "B"])
        #expect(AnswerText.paragraphs("\nA\n   \n\tB\n") == ["A", "B"])
        #expect(AnswerText.paragraphs("") == [])
        #expect(AnswerText.paragraphs(" \n \n") == [])
    }

    @Test func windowsLineEndsSplitAsInJavaScript() {
        // "\r\n" is one Character in Swift; the web splits on its "\n" and the "\r" renders as space.
        #expect(AnswerText.paragraphs("A\r\nB") == ["A", "B"])
    }
}
