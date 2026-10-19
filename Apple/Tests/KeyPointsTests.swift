import Testing
@testable import WSPPrep

/// KeyPointList's "Watch out:" rule (src/components/questions/KeyPoints.tsx): `/^Watch out:\s*/i`
/// marks the trap and is stripped from its text. The web file has no test of its own; these pin it.
struct KeyPointsTests {
    @Test func plainPointsAreUnchanged() {
        expect("EBITDA excludes D&A.", false, "EBITDA excludes D&A.")
        expect("  Watch out: not at the start", false, "  Watch out: not at the start")
        expect("Watch out without a colon", false, "Watch out without a colon")
        expect("", false, "")
    }

    @Test func watchOutPrefixIsCaseInsensitiveAndStrippedWithItsSpaces() {
        expect("Watch out: don't double count.", true, "don't double count.")
        expect("WATCH OUT:   spaces go too", true, "spaces go too")
        expect("watch out:no space", true, "no space")
        expect("Watch out:\u{00A0}\tmixed", true, "mixed")
        expect("Watch out:", true, "")
        expect("Watch out:\u{2028}\r\nline breaks go too", true, "line breaks go too")
        expect("Watch out:\u{0085}kept", true, "\u{0085}kept")
    }

    private func expect(_ point: String, _ warn: Bool, _ text: String, sourceLocation: SourceLocation = #_sourceLocation) {
        let parsed = KeyPointList.parse(point)
        #expect(parsed.warn == warn, sourceLocation: sourceLocation)
        #expect(parsed.text == text, sourceLocation: sourceLocation)
    }
}
