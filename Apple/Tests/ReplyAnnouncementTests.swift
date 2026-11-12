import Testing
@testable import WSPPrep

/// What VoiceOver hears when a Coach reply finishes: its first sentence as plain words.
struct ReplyAnnouncementTests {
    @Test func firstSentenceIsPlainWords() {
        #expect(ReplyAnnouncement.firstSentence("Good start. Now walk me through the DCF.") == "Good start.")
        #expect(ReplyAnnouncement.firstSentence("**Close!** You missed working capital.") == "Close!")
        #expect(ReplyAnnouncement.firstSentence("\n## Step 1\n- EBITDA is 3.5x revenue") == "Step 1")
        #expect(ReplyAnnouncement.firstSentence("Is EV 3.5x? Yes") == "Is EV 3.5x?")
        #expect(ReplyAnnouncement.firstSentence("No full stop here") == "No full stop here")
        #expect(ReplyAnnouncement.firstSentence("  ") == "")
    }
}
