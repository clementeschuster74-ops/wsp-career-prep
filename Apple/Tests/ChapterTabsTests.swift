import Testing
@testable import WSPPrep

/// ChapterTabs' rules (src/components/home/ChapterTabs.tsx, rovingTabs in src/lib/utils.ts). The web
/// file has no test of its own; these pin the phone options' copy and the arrow-key arithmetic.
struct ChapterTabsTests {
    @Test func optionsShowTheCountInParentheses() {
        // `${chapter}${count ? ` (${count(chapter)})` : ''}` and the same for `all`.
        #expect(ChapterTabRules.optionLabel("Accounting", count: 120) == "Accounting (120)")
        #expect(ChapterTabRules.optionLabel("All topics", count: 0) == "All topics (0)")
        #expect(ChapterTabRules.optionLabel("M&A", count: nil) == "M&A")
    }

    @Test func arrowsWrapHomeAndEndJump() {
        #expect(ChapterTabRules.move(from: 0, .next, count: 3) == 1)
        #expect(ChapterTabRules.move(from: 2, .next, count: 3) == 0)
        #expect(ChapterTabRules.move(from: 0, .previous, count: 3) == 2)
        #expect(ChapterTabRules.move(from: 1, .first, count: 3) == 0)
        #expect(ChapterTabRules.move(from: 1, .last, count: 3) == 2)
        #expect(ChapterTabRules.move(from: 0, .next, count: 1) == 0)
    }

    @Test func focusOutsideTheChipsIsIgnored() {
        // The web returns early when the focused element isn't one of the tabs (i < 0).
        #expect(ChapterTabRules.move(from: -1, .next, count: 3) == nil)
        #expect(ChapterTabRules.move(from: 3, .previous, count: 3) == nil)
        #expect(ChapterTabRules.move(from: 0, .first, count: 0) == nil)
    }
}
