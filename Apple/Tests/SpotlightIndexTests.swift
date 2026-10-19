import Foundation
import Testing
@testable import WSPPrep

/// A Spotlight result opens its question through the app's own link, and the index is rebuilt
/// only when the bank or the item format changes.
struct SpotlightIndexTests {
    @Test func aResultOpensItsQuestionsLink() throws {
        let link = SpotlightIndex.link(for: "ACC-12")
        let url = try #require(URL(string: "wallstreetprep://questions/ACC-12"))
        #expect(link == DeepLinks.location(from: url))
    }

    @Test func theStampFollowsTheBank() {
        #expect(SpotlightIndex.stamp(questions: 2104) == SpotlightIndex.stamp(questions: 2104))
        #expect(SpotlightIndex.stamp(questions: 2104) != SpotlightIndex.stamp(questions: 2105))
    }
}
