import Foundation
import Testing

// Break-it, area 7 (Accessibility), logic tests. They read the app's Swift sources through
// #filePath (the same way Tests/QuestionsParityTests.swift reads its goldens), because the
// announcement priority lives inside view bodies and cannot be observed any other way.

private func source(_ path: String) throws -> String {
    let url = URL(filePath: #filePath).deletingLastPathComponent()  // Tests/BreakIt
        .appending(path: "../../\(path)").standardized
    return try String(contentsOf: url, encoding: .utf8)
}

struct BreakItAccessibilityAnnouncementTests {
    /// BREAKS: Search announces its result count ("N results") at the default priority on every
    /// change of the query. While the student types, each new count interrupts VoiceOver's echo of
    /// the letter just typed, so letters are cut off. The Attach a question chooser already posts
    /// its count at low priority for exactly this reason (QuestionPicker.swift:240-246).
    /// STEPS: Search tab, VoiceOver on, type "ebitda" letter by letter.
    /// EXPECTED: the count line is the web's polite live region (src/components/search/
    /// SearchDialog.tsx:202, `aria-live="polite"`): announced after the echo, so it must set
    /// `accessibilitySpeechAnnouncementPriority = .low` before posting, as the chooser does.
    /// SUSPECT: Apple/Features/Search/SearchView.swift:338-340 (`AccessibilityNotification.Announcement(text)`
    /// with a plain String).
    @Test func searchCountIsAnnouncedAtLowPriority() throws {
        let text = try source("Features/Search/SearchView.swift")
        let call = try #require(text.range(of: "AccessibilityNotification.Announcement("), "Search no longer announces its count")
        let nearby = text[text.startIndex..<call.lowerBound].suffix(400)
        #expect(nearby.contains("accessibilitySpeechAnnouncementPriority"), "Search's count announcement interrupts the typing echo (default priority)")
    }

    /// GUARDS backlog row "7 Accessibility: VoiceOver in Attach a question: type "ebitda" letter by
    /// letter; each letter is echoed and the match count is read after" (review coach ea2e332).
    /// The chooser's count line must stay low priority and must be posted from a change of the
    /// status, not on appear. Expected to pass today; it fails if someone drops the priority.
    /// STEPS: read QuestionPicker.swift; find the announcement and the 300 characters before it.
    /// EXPECTED: `.onChange(of: result.status)` and `.low` priority (web: the chooser's polite
    /// status line, as SearchDialog.tsx:202).
    /// SUSPECT: Apple/Features/Study/QuestionPicker.swift:240-246.
    @Test func attachAQuestionCountStaysLowPriority() throws {
        let text = try source("Features/Study/QuestionPicker.swift")
        let call = try #require(text.range(of: "AccessibilityNotification.Announcement(line)"))
        let before = text[text.startIndex..<call.lowerBound].suffix(300)
        #expect(before.contains("accessibilitySpeechAnnouncementPriority = .low"))
        #expect(before.contains(".onChange(of: result.status)"))
    }
}
