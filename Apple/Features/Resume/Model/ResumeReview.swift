import Foundation

/// The open resume's checks, as resume-builder/app/app.js keeps them for its Review tab and the
/// Preview's score (`runAnalysis`, `runQualityReview`, `runJobMatch`, `displayedScore`,
/// `notScored`; wsp-ats-score.mjs `resumeScore`). The engine does every check: `/api/analyze`
/// (the PDF read-back and content checks), `/api/quality-review` (the AI ratings, AI on only)
/// and `/api/job-match` (with a job description). Each answer is kept with the library generation
/// it was asked for, so a stale one reads as "Updating after your edit…".
///
/// The AI assessment (`assessCurrentResume`, AI on only) is Coach's run in its "grade" mode,
/// read-only. Its grade counts while the engine's `assessmentContext` for the current check still
/// matches it (`reviewGradeIsCurrent`). The web keeps it in the saved chat it came from; here it
/// lasts while the editor is open, until saved chats come (Apple/FEATURES.md RB-31).
@MainActor @Observable final class ResumeReview {
    private(set) var analysis: JSONValue?
    private(set) var analysisError: String?
    private(set) var analyzed: Int?
    private(set) var quality: JSONValue?
    private(set) var qualityError: String?
    private(set) var reviewed: Int?
    private(set) var match: JSONValue?
    private(set) var matchError: String?
    private(set) var grade: JSONValue?
    private(set) var assessing = false
    private(set) var assessError: String?

    init() {}

    /// Checks `resume` (at `generation`) after a pause, so typing checks once it settles. Run from
    /// `.task(id:)`, so a newer change cancels it. The web waits 250 ms for the read-back; the app
    /// waits a second, since each check renders the page on the shared gateway, and takes its turn
    /// with the other renders (`ResumeRenderGate`): the read-back, then the skill match.
    func refresh(_ resume: JSONValue, generation: Int, aiOn: Bool) async {
        try? await Task.sleep(for: .seconds(1))
        guard !Task.isCancelled else { return }
        let gateway = ResumeGateway.live
        let jobText = resume["target"]?.text("jobText").trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let checked = await ResumeRenderGate.run({
            await gateway.post("/api/analyze", .object(["resume": resume, "sourceText": .string("")]))
        }), !Task.isCancelled else { return }
        var matched: ResumeGateway.Reply?
        if !jobText.isEmpty {
            matched = await ResumeRenderGate.run {
                await gateway.post("/api/job-match", .object(["resume": resume, "jobText": .string(jobText)]))
            }
            guard matched != nil, !Task.isCancelled else { return }
        }
        if case .json(let value) = checked {
            analysis = value
            analysisError = nil
            analyzed = generation
        } else {
            analysisError = Self.message(checked)
            analyzed = nil
        }
        if case .json(let value) = matched {
            match = value
            matchError = nil
        } else {
            match = nil
            matchError = matched.map(Self.message)
        }
        // The quality review is AI; the web waits 2.5 s after an edit before asking for it.
        guard aiOn else { return }
        try? await Task.sleep(for: .milliseconds(1500))
        guard !Task.isCancelled else { return }
        let rated = await gateway.post("/api/quality-review", .object(["resume": resume]))
        guard !Task.isCancelled else { return }
        if case .json(let value) = rated {
            quality = value
            qualityError = nil
            reviewed = generation
        } else {
            qualityError = Self.message(rated)
            reviewed = nil
        }
    }

    private static func message(_ reply: ResumeGateway.Reply) -> String {
        if case .failed(let error) = reply { error.message } else { ResumeGateway.unreadable.message }
    }

    /// The web's prompt for the assessment.
    static let assessPrompt = "Review the current resume’s writing, evidence and finished page. Give a concise assessment and actionable priorities without changing facts."

    /// Runs the AI assessment of `resume`; true when a grade came back.
    func assess(_ resume: JSONValue) async -> Bool {
        guard !assessing else { return false }
        assessing = true
        assessError = nil
        defer { assessing = false }
        let reply = await ResumeCoachView.run(.object([
            "resume": resume, "maxLines": .number(2), "mode": .string("grade"), "permission": .string("read-only"),
            "messages": .array([.object(["role": .string("user"), "content": .string(Self.assessPrompt)])]),
        ])) { _ in }
        guard let reply else { return false }
        guard case .json(let result) = reply else {
            assessError = Self.message(reply)
            return false
        }
        // A reply without a usable grade leaves the last one, as on the web.
        guard let grade = Self.validGrade(result["grade"], context: result["context"], resumeID: resume.nodeID) else { return false }
        self.grade = grade
        return true
    }

    /// `latestReviewGrade`'s checks on one grade: for this resume, five checks or more with known
    /// statuses, a whole score or none, rated criteria, and the source it was given.
    static func validGrade(_ grade: JSONValue?, context: JSONValue?, resumeID: String) -> JSONValue? {
        guard let grade, grade.text("resumeId") == resumeID, let checks = grade["checks"]?.items, checks.count >= 5,
              checks.allSatisfy({ check in ResumeReviewView.statuses.contains { $0.id == check.text("status") } && check["title"]?.textValue != nil }),
              grade["score"] == .null || grade["score"]?.integerValue.map({ (0...100).contains($0) }) == true,
              let criteria = grade["criteria"]?.items, !criteria.isEmpty,
              !grade.text("sourceHash").isEmpty, grade.text("sourceHash") == context?.text("sourceHash")
        else { return nil }
        return grade
    }

    /// `reviewGradeIsCurrent`: the grade, while the current check's context still matches it.
    func currentGrade(generation: Int) -> JSONValue? {
        guard let grade, analyzed == generation, let expected = analysis?["assessmentContext"] else { return nil }
        let keys = ["resumeId", "revision", "sourceHash", "rubricVersion", "asOfDate", "provider", "model", "promptVersion", "rendererVersion"]
        return keys.allSatisfy { expected[$0] != nil && grade[$0] == expected[$0] } ? grade : nil
    }

    /// The AI score, only when both the checks and the assessment covered everything.
    func aiScore(generation: Int) -> Int? {
        guard let grade = currentGrade(generation: generation), analysis?["coverage"]?["objectiveComplete"]?.flagValue == true,
              grade["coverage"]?["complete"]?.flagValue == true
        else { return nil }
        return grade["score"]?.integerValue
    }

    /// `displayedScore`: with AI on, the quality review scaled by the read-back; else the quick check.
    func score(aiOn: Bool) -> Int? {
        aiOn ? Self.resumeScore(quality, analysis?["ats"]) : analysis?["ats"]?["score"].flatMap(Self.number).map { Int($0.rounded()) }
    }

    /// Whether the score is for an older version of the resume.
    func updating(generation: Int, aiOn: Bool) -> Bool {
        analyzed != generation || (aiOn && qualityError == nil && reviewed != generation)
    }

    /// `jobMatchScore`.
    var matchScore: Int? { match?["score"].flatMap(Self.number).map { Int($0.rounded()) } }

    // MARK: Rules

    static func number(_ value: JSONValue) -> Double? {
        if case .number(let number) = value, number.isFinite { number } else { nil }
    }

    /// wsp-ats-score.mjs `resumeScore`: the quality grade kept in full for a perfect read-back of
    /// the four read-back parts (70 points), 70% of it for none.
    static func resumeScore(_ review: JSONValue?, _ ats: JSONValue?) -> Int? {
        guard let quality = review?["quality"].flatMap(number), ats?["score"].flatMap(number) != nil else { return nil }
        let read = (ats?["components"]?.items ?? []).filter { $0.text("id") != "content" }
            .compactMap { $0["earned"].flatMap(number) }.reduce(0, +)
        return Int((quality * (0.7 + 0.3 * min(read, 70) / 70)).rounded())
    }

    /// `notScored`: why there is no score yet, or nil.
    static func notScored(_ resume: JSONValue) -> String? {
        let sections = resume["sections"]?.items ?? []
        let unread = (resume["source"]?["unread"]?.items ?? []).map { $0.text("part") }
        if let part = unread.first(where: { part in
            part == "contact" || sections.contains { $0.nodeID == part && ["education", "experience"].contains($0.nodeType) }
        }) {
            let name = part == "contact" ? "your contact details"
                : "your \(sections.first { $0.nodeID == part }.map { $0.text("title").isEmpty ? "untitled" : $0.text("title") } ?? "untitled") section"
            return "Couldn’t read \(name) from this file, so there’s no score yet. Paste the text instead."
        }
        let scorable = sections.contains { $0.nodeType != "personal" && !$0.isHidden && hasText($0["entries"] ?? .null) }
        return scorable ? nil : "Not scored yet. Add a summary, education, experience or skills to see a score."
    }

    /// `hasText`: words anywhere but ids, types and labels; a fill-in guide isn't words.
    static func hasText(_ value: JSONValue) -> Bool {
        switch value {
        case .string(let text): !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !ResumeNodes.isGuide(text)
        case .array(let items): items.contains(where: hasText)
        case .object(let fields): fields.contains { !["id", "type", "label"].contains($0.key) && hasText($0.value) }
        default: false
        }
    }

    /// The score ring's tone, now the meter's: good from 80, okay from 60.
    enum Tone { case good, okay, poor }

    static func tone(_ score: Int) -> Tone { score >= 80 ? .good : score >= 60 ? .okay : .poor }
}
