import Foundation
import Testing
@testable import WSPPrep

/// The destinations match src/data/nav.ts `PAGES`: same ids, order, labels and blurbs, but for
/// Progress, named "Home" (owner question H1).
struct NavTests {
    @Test func pagesMatchTheWeb() throws {
        let ts = try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../src/data/nav.ts"), encoding: .utf8)
        let web = ts.matches(of: /id: '([a-z-]+)',\s*label: '([^']+)',\s*icon: \w+,\s*blurb:\s*(?:'([^']*)'|"([^"]*)")/).map {
            (id: String($0.1), label: String($0.2), blurb: String($0.3 ?? $0.4 ?? ""))
        }
        #expect(web.count == 7)
        #expect(Page.allCases.map(\.rawValue) == web.map { $0.id })
        // The app says "Coach" where the web says "AI Coach" (owner, 2026-10-23).
        #expect(Page.allCases.map(\.label) == web.map { $0.label == "AI Coach" ? "Coach" : $0.label })
        #expect(Page.allCases.map(\.blurb) == web.map { $0.blurb })
    }

    @Test func tabsAndMoreRows() {
        #expect(Page.allCases.filter(\.isTab) == [.progress, .questions, .coach])
        #expect(Page.allCases.filter { !$0.isTab } == [.resume, .networking, .applications, .books])
        #expect(Set(Page.phoneTabs) == Set(Page.allCases.filter(\.isTab)))
    }

    /// The web's isAIPage and Paper LBO grouping: these screens keep their destination current.
    @Test func routesKeepTheirDestinationCurrent() {
        let coach: [Route] = [.chat, .studyLibrary(topic: nil, status: nil, q: ""), .studySession(lesson: "x"), .mockHome, .mockSetup(), .mock(id: "x")]
        #expect(Route.placementTest().page == .progress)
        #expect(Route.placementTest(new: true).page == .progress)
        #expect(coach.allSatisfy { $0.page == .coach })
        #expect(Route.question(number: "ACC-1", list: QuestionView()).page == .questions)
    }
}
