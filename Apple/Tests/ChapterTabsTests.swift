import Testing
@testable import WSPPrep

/// ChapterTabs' copy (src/components/home/ChapterTabs.tsx). The web file has no test of its own;
/// this pins the select's options.
struct ChapterTabsTests {
    @Test func optionsShowTheCountInParentheses() {
        // `${chapter}${count ? ` (${count(chapter)})` : ''}` and the same for `all`.
        #expect(ChapterTabRules.optionLabel("Accounting", count: 120) == "Accounting (120)")
        #expect(ChapterTabRules.optionLabel("All topics", count: 0) == "All topics (0)")
        #expect(ChapterTabRules.optionLabel("M&A", count: nil) == "M&A")
    }
}
