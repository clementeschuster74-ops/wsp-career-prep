import Foundation
import Testing
@testable import WSPPrep

// Break-it, area 8 (Web parity of behaviour and copy). Logic tests on shared models and copy.

/// The Apple/ folder, found from this file: Apple/Tests/BreakIt/ParityTests.swift.
private func breakItParityAppleFolder() -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // BreakIt
        .deletingLastPathComponent()  // Tests
        .deletingLastPathComponent()  // Apple
}

/// "file:line" of every non-comment source line in `file` (under Apple/) whose string literals
/// contain `word`, ignoring case.
private func breakItParityLiterals(containing word: String, in file: String) -> [String] {
    let url = breakItParityAppleFolder().appending(path: file)
    guard let text = try? String(contentsOf: url, encoding: .utf8) else { return ["\(file): unreadable"] }
    let pattern = "\"[^\"\\n]*\(NSRegularExpression.escapedPattern(for: word))[^\"\\n]*\""
    var hits: [String] = []
    for (index, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
        if line.trimmingCharacters(in: .whitespaces).hasPrefix("//") { continue }
        if line.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil {
            hits.append("\(file):\(index + 1)")
        }
    }
    return hits
}

struct BreakItParityCopyTests {
    /// BREAKS: the native app tells the student a rate-limited report came "from this browser". There
    /// is no browser in the native app, and the same release already rewords every other "this
    /// browser" to "this device" (ProgressMenu: "It replaces the progress saved on this device",
    /// AIComposer.DICTATION_UNAVAILABLE: "The web's 'in this browser' reads 'on this device' here,
    /// since there's no browser").
    /// STEPS: ReportProblem.failureMessage(.rateLimited), the text the Report a problem sheet shows
    /// when the service answers 429.
    /// EXPECTED: no mention of a browser (native rewording rule; web string is
    /// src/components/questions/ReportProblem.tsx:91 "Too many reports from this browser for now.
    /// Try again later.", which is a browser's wording).
    /// SUSPECT: Apple/Features/Questions/ReportProblemSheet.swift:155.
    @Test func theRateLimitedReportMessageDoesNotTalkAboutABrowser() throws {
        let message = try #require(ReportProblem.failureMessage(.rateLimited))
        #expect(!message.localizedCaseInsensitiveContains("browser"), "native copy says: \(message)")
    }

    /// BREAKS: deleting one of the student's own questions asks "It goes from this browser with your
    /// note, marks, sets and drill history on it." In the native app the question lives on the
    /// device, and Reset progress already says "from this device".
    /// STEPS: read the source of the delete confirmation (QuestionDetailView.askDelete), whose
    /// message is an inline literal that no test can reach any other way.
    /// EXPECTED: no string literal in QuestionDetailView.swift mentions a browser (web
    /// src/components/questions/QuestionDetail.tsx:789 is the browser's wording; ProgressMenu.swift:75
    /// is the native precedent: "from this device").
    /// SUSPECT: Apple/Features/Questions/QuestionDetailView.swift:530.
    @Test func theDeleteOwnQuestionConfirmationDoesNotTalkAboutABrowser() {
        let hits = breakItParityLiterals(containing: "browser", in: "Features/Questions/QuestionDetailView.swift")
        #expect(hits.isEmpty, "user-visible \"browser\" at \(hits)")
    }
}

@MainActor struct BreakItParityStudentTests {
    /// GUARD for backlog row "8 Parity, Mac 05:47Z, decided by review": a student who skips the name
    /// step is shown as the web shows them, "John Doe" with the initials "JD", and nothing else is
    /// invented (no other placeholder name, no "Student", no empty label).
    /// STEPS: a learner that declined (the Skip path: `Learner(name: "", declined: true)`), then
    /// the name the profile button, footer and sheet show.
    /// EXPECTED: "John Doe" and "JD" (src/lib/student.ts:6, :11-14, :1-16).
    /// SUSPECT: Apple/Shared/Logic/Student.swift:9-22 (passes today; guards the row).
    @Test func aSkippedNameIsJohnDoeWithTheInitialsJD() {
        let store = LearnerStore(defaults: nil)
        store.setLearner(LearnerStore.Learner(name: "", declined: true))
        let name = Student.studentName(store.learner.name)
        #expect(name == "John Doe")
        #expect(Student.initials(name) == "JD")
        #expect(Student.studentName("Clemente Schuster") == "Clemente Schuster")
    }
}
