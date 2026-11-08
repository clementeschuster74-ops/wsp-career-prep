import Foundation
import Testing
@testable import WSPPrep

/// The Review tab against the web code's outputs (resume-review.json, written by
/// Apple/scripts/goldens/resume-review.goldens.ts): app.js's `notScored` over the twenty example
/// resumes and variants, wsp-ats-score.mjs's `scoreFindings`, `fixPrompt`, `jobMatchCounts`,
/// `jobMatchMarkup` and `atsMarkup`. The ATS score itself is the engine's number, shown as given.
@MainActor
struct ResumeReviewGoldenTests {
    struct Golden: Decodable {
        struct Resume: Decodable {
            let resume: String
            let variant: String
            let value: JSONValue
            let notScored: Scope?
        }
        struct Scope: Decodable { let caption: String }
        struct Ats: Decodable {
            struct Row: Decodable { let label: String; let status: String }
            let ats: JSONValue
            let note: String
            let rows: [Row]
            let parts: [String]
            let partsFirst: Bool?
            let readCount: String?
        }
        struct Findings: Decodable { let ats: JSONValue?; let quality: JSONValue?; let findings: [JSONValue] }
        struct Prompt: Decodable { let finding: JSONValue?; let noQuestions: Bool; let prompt: String }
        struct Requirements: Decodable {
            struct Line: Decodable { let text: String; let meta: String }
            let match: JSONValue
            let counts: String
            let lines: [Line]
        }
        let resumes: [Resume]
        let atsCases: [Ats]
        let findingCases: [Findings]
        let prompts: [Prompt]
        let requirements: [Requirements]
    }

    private static func golden() throws -> Golden { try MetaOrderGoldens.load(Golden.self, "resume-review") }

    @Test func notScoredMatchesTheWebOnRealResumes() throws {
        let cases = try Self.golden().resumes
        #expect(cases.count > 50)
        for c in cases {
            #expect(ResumeReview.notScored(c.value) == c.notScored?.caption, "\(c.resume) / \(c.variant)")
        }
        #expect(cases.contains { $0.notScored == nil } && cases.contains { $0.notScored != nil })
    }

    @Test func atsNoteAndStatusesMatchTheWeb() throws {
        for c in try Self.golden().atsCases {
            let fields = c.ats["fields"]?.items ?? []
            let misses = fields.filter { $0["ok"] == .bool(false) }
            let unchecked = fields.filter { $0["ok"] == nil || $0["ok"] == .null }
            let read = fields.filter { $0["ok"] == .bool(true) }
            guard !fields.isEmpty else { continue }
            #expect(ResumeReviewView.atsNote(misses: misses, unchecked: unchecked, read: read.count, total: fields.count) == c.note)
            let shown = misses + unchecked + read
            #expect(shown.map { "\($0.text("label"))|\(ResumeReviewView.atsStatus($0))" } == c.rows.map { "\($0.label)|\($0.status)" })
            #expect(ResumeReviewView.partsByPointsLost(c.ats["components"]?.items ?? []).map { $0.text("label") } == c.parts)
            if let first = c.partsFirst { #expect(ResumeReviewView.partsFirst(c.ats) == first) }
            #expect((c.readCount.map { Int($0) } ?? nil) == (read.isEmpty ? nil : read.count))
        }
    }

    @Test func findingsMatchTheWeb() throws {
        for c in try Self.golden().findingCases {
            #expect(ResumeReview.findings(ats: c.ats, quality: c.quality) == c.findings)
        }
    }

    @Test func fixPromptsMatchTheWeb() throws {
        let prompts = try Self.golden().prompts
        #expect(prompts.count > 10)
        for c in prompts {
            #expect(ResumeReview.fixPrompt(c.finding, noQuestions: c.noQuestions) == c.prompt)
        }
    }

    @Test func skillMatchCountsAndOrderMatchTheWeb() throws {
        for c in try Self.golden().requirements {
            if !c.counts.isEmpty { #expect(ResumeReviewView.matchCounts(c.match) == c.counts) }
            let ranked = ResumeReviewView.ranked(c.match["requirements"]?.items ?? [])
            #expect(ranked.map { "\($0.text("text"))|\(ResumeReviewView.requirementMeta($0))" } == c.lines.map { "\($0.text)|\($0.meta)" })
        }
    }
}
