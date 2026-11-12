import Foundation

/// The open resume's checks, as resume-builder/app/app.js keeps them for its Review tab and the
/// Preview's score (`runAnalysis`, `runQualityReview`, `runJobMatch`, `displayedScore`,
/// `notScored`; wsp-ats-score.mjs `resumeScore`). The engine does every check: `/api/analyze`
/// (the PDF read-back and content checks), `/api/quality-review` (the AI ratings, AI on only)
/// and `/api/job-match` (with a job description). Each answer is kept with the library generation
/// it was asked for, so a stale one reads as "Updating after your edit…".
///
/// The score shown is the banker's Resume score when the engine sends one (`/api/analyze`'s
/// `banker` block, runtime/resume/banker_score.py: how a first-round screener reads the resume),
/// else the ATS score (the PDF read-back plus the content checks), AI on or off; the AI quality
/// grade sits beside it and never changes it (`displayedScore`). A gateway that hasn't been
/// deployed with the banker block answers without it, and Review then reads as it always has.
///
/// The AI assessment (`assessCurrentResume`, AI on only) is Coach's run in its "grade" mode
/// (`ResumeCoach.assess`), kept in the chat it came from as on the web, so it lasts with the chats
/// (`latestReviewGrade`). Its grade counts while the engine's `assessmentContext` for the current
/// check still matches it (`reviewGradeIsCurrent`).
@MainActor @Observable final class ResumeReview {
    private(set) var analysis: JSONValue?
    private(set) var analysisError: String?
    private(set) var analyzed: Int?
    private(set) var quality: JSONValue?
    private(set) var qualityError: String?
    private(set) var reviewed: Int?
    private(set) var match: JSONValue?
    private(set) var matchError: String?
    /// The resume as the last read-back and the last quality review saw it, so the editor's marks
    /// apply only to that resume and to text unchanged since (`marks`).
    private(set) var analyzedResume: JSONValue?
    private(set) var reviewedResume: JSONValue?

    init() {}

    /// A review that already holds the answer to a check, for the generation it was asked at
    /// (what `refresh` leaves; previews and tests start here).
    init(analysis: JSONValue, analyzed generation: Int, resume: JSONValue? = nil) {
        self.analysis = analysis
        analyzed = generation
        analyzedResume = resume
    }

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
            analyzedResume = resume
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
        // One review per resume state (`scheduleQualityReview`): a result already kept is not asked again.
        guard aiOn, reviewed != generation else { return }
        try? await Task.sleep(for: .milliseconds(1500))
        guard !Task.isCancelled else { return }
        let rated = await gateway.post("/api/quality-review", .object(["resume": resume]))
        guard !Task.isCancelled else { return }
        if case .json(let value) = rated {
            quality = value
            qualityError = nil
            reviewed = generation
            reviewedResume = resume
        } else {
            qualityError = Self.message(rated)
            reviewed = nil
        }
    }

    private static func message(_ reply: ResumeGateway.Reply) -> String {
        if case .failed(let error) = reply { error.message } else { ResumeGateway.unreadable.message }
    }

    /// `latestReviewGrade`'s checks on one grade: for this resume and this engine's rubric, five
    /// checks or more with known statuses, a whole score or none, rated criteria, and the source it
    /// was given.
    static func validGrade(_ grade: JSONValue?, context: JSONValue?, resumeID: String, bootstrap: JSONValue? = nil) -> JSONValue? {
        guard let grade, grade.text("resumeId") == resumeID, let checks = grade["checks"]?.items, checks.count >= 5,
              grade["rubricVersion"] == bootstrap?["gradeRubricVersion"], grade["checklistVersion"] == bootstrap?["checklistVersion"],
              checks.allSatisfy({ check in ResumeReviewView.statuses.contains { $0.id == check.text("status") } && check["title"]?.textValue != nil }),
              grade["score"] == .null || grade["score"]?.integerValue.map({ (0...100).contains($0) }) == true,
              let criteria = grade["criteria"]?.items, !criteria.isEmpty,
              criteria.allSatisfy({ item in
                  !item.text("id").isEmpty && item["reason"]?.textValue != nil
                      && (item["weight"].flatMap(number).map { $0 > 0 } ?? false)
                      && (item["rating"] == .null || item["rating"]?.integerValue.map({ (0...4).contains($0) }) == true)
              }),
              !grade.text("sourceHash").isEmpty, grade.text("sourceHash") == context?.text("sourceHash")
        else { return nil }
        return grade
    }

    /// `latestReviewGrade`: the newest valid grade in the resume's chats, a current one first.
    func latestGrade(in chats: [ResumeCoach.Chat], resume: JSONValue, bootstrap: JSONValue?, generation: Int) -> JSONValue? {
        let valid = chats.sorted { $0.updatedAt > $1.updatedAt }.flatMap { $0.messages.reversed() }
            .compactMap { Self.validGrade($0.extra["grade"], context: $0.context, resumeID: resume.nodeID, bootstrap: bootstrap) }
        return valid.first { currentGrade($0, generation: generation) != nil } ?? valid.first
    }

    /// `reviewGradeIsCurrent`: the grade, while the current check's context still matches it.
    func currentGrade(_ grade: JSONValue?, generation: Int) -> JSONValue? {
        guard let grade, analyzed == generation, let expected = analysis?["assessmentContext"] else { return nil }
        let keys = ["resumeId", "revision", "sourceHash", "rubricVersion", "asOfDate", "provider", "model", "promptVersion", "rendererVersion"]
        return keys.allSatisfy { expected[$0] != nil && grade[$0] == expected[$0] } ? grade : nil
    }

    /// The AI score, only when both the checks and the assessment covered everything.
    func aiScore(_ grade: JSONValue?, generation: Int) -> Int? {
        guard let grade = currentGrade(grade, generation: generation), analysis?["coverage"]?["objectiveComplete"]?.flagValue == true,
              grade["coverage"]?["complete"]?.flagValue == true
        else { return nil }
        return grade["score"]?.integerValue
    }

    /// `displayedScore`: the ATS score, with AI on or off.
    var score: Int? { analysis?["ats"]?["score"].flatMap(Self.number).map { Int($0.rounded()) } }

    /// The banker's block of the last check, or nil from an engine that doesn't send it.
    var banker: JSONValue? { analysis?["banker"]?.fields != nil ? analysis?["banker"] : nil }

    /// The score the headline and the Preview's pill show: the banker's when the engine sends one,
    /// else the ATS score. The banker's is nil while it isn't scored (`notScored`).
    var headline: Int? {
        guard let banker else { return score }
        return banker["score"].flatMap(Self.number).map { Int($0.rounded()) }
    }

    /// What the headline score is called.
    var scoreName: String { "Resume score" }

    /// Why the banker's score is held down, in one plain line, or nil when nothing holds it
    /// (`ceiling`: a critical error is never Nailed It).
    var ceilingReason: String? {
        guard let banker, let ceiling = banker["ceiling"].flatMap(Self.number) else { return nil }
        let findings = banker["findings"]?.items ?? []
        let held = Self.band(Int(ceiling.rounded()))
        guard let critical = findings.first(where: { $0.text("severity") == "critical" }) else { return nil }
        let line = critical.text("problem").components(separatedBy: ". ").first?.trimmingCharacters(in: CharacterSet(charactersIn: ".")) ?? ""
        return "Held at \(held) until this is fixed" + (line.isEmpty ? "." : ": \(line).")
    }

    /// Whether the score is for an older version of the resume (`scoreUpdating`).
    func updating(generation: Int) -> Bool { analyzed != generation }

    /// `jobMatchScore`.
    var matchScore: Int? { match?["score"].flatMap(Self.number).map { Int($0.rounded()) } }

    // MARK: Rules

    static func number(_ value: JSONValue) -> Double? {
        if case .number(let number) = value, number.isFinite { number } else { nil }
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
        return scorable(resume) ? nil : "Not scored yet. Add a summary, education, experience or skills to see a score."
    }

    /// `scorable`: contact details alone are not a resume; there is no number until another section has words.
    static func scorable(_ resume: JSONValue) -> Bool {
        (resume["sections"]?.items ?? []).contains { $0.nodeType != "personal" && !$0.isHidden && hasText($0["entries"] ?? .null) }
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

    // MARK: Findings (wsp-ats-score.mjs `scoreFindings`, `fixPrompt`; app.js `currentFindings`)

    /// What the score panel flags right now, for Coach: ATS misses, quality findings and spelling,
    /// each only while current.
    func currentFindings(generation: Int, aiOn: Bool) -> [JSONValue] {
        Self.findings(ats: analyzed == generation ? analysis?["ats"] : nil,
                      quality: aiOn && reviewed == generation ? quality : nil)
    }

    /// `scoreFindings`: every ATS field not read as written (contact details are checked locally and
    /// never an AI target, and a role with no written date has no fact for the Coach to use), then the quality review's findings and spelling mistakes. Plain strings
    /// only, the shape `/api/coach-run` accepts as `findings`; `id` is for the Fix buttons and stays
    /// out of the request (`withoutID`).
    static func findings(ats: JSONValue?, quality: JSONValue?) -> [JSONValue] {
        var found: [JSONValue] = []
        func add(_ id: String, _ pairs: [(String, String?)]) {
            var fields: [String: JSONValue] = ["id": .string(id)]
            for (key, value) in pairs {
                if let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { fields[key] = .string(value) }
            }
            found.append(.object(fields))
        }
        for (index, field) in (ats?["fields"]?.items ?? []).enumerated() where field["ok"] == .bool(false) && field.text("group") != "contact"
            && (!field.text("expected").isEmpty || field.text("group") != "entry") {
            add("ats-\(index)", [("source", "ats"), ("label", field["label"]?.textValue), ("wrote", field["expected"]?.textValue),
                                  ("read", field["read"]?.textValue), ("problem", field["cause"]?.textValue),
                                  ("nodeId", field["nodeId"]?.textValue), ("field", field["field"]?.textValue)])
        }
        for (index, item) in (quality?["findings"]?.items ?? []).enumerated() {
            add("quality-\(index)", [("source", "quality"), ("label", ResumeReviewView.criteria.first { $0.id == item.text("criterion") }?.label),
                                      ("problem", item["problem"]?.textValue), ("nodeId", item["nodeId"]?.textValue),
                                      ("field", item["field"]?.textValue)])
        }
        for (index, typo) in (quality?["spelling"]?.items ?? []).enumerated() {
            add("spelling-\(index)", [("source", "quality"), ("label", "Spelling"),
                                       ("problem", "“\(typo.text("word"))” should be “\(typo.text("correction"))”"),
                                       ("nodeId", typo["nodeId"]?.textValue), ("field", typo["field"]?.textValue)])
        }
        return Array(found.filter { !$0.text("problem").isEmpty }.prefix(24))
    }

    // MARK: Problems (the editor's marks)

    /// What the editor marks as something to fix, in the order its "To fix" lists them: the ATS
    /// fields not read as written, the banker's findings under the parts they cost, the AI quality
    /// findings and spelling (`quality`, nil with AI off), then the content checks that need work;
    /// each in resume order. A content check is one problem per section it flags, holding every
    /// field it flags there (owner, 2026-11-11: one per bullet made 70 problems of a one-page
    /// resume); one that only asks for a review is not a problem (`reviewOnly`). The ATS, quality
    /// and banker lists count only for a scorable resume, as Review shows them only then. The same
    /// words on the same field count once. `findings()` stays Coach's list; a problem carries its
    /// finding's id where Review offers Fix with AI for it.
    static func problems(analysis: JSONValue?, quality: JSONValue?, resume: JSONValue) -> [ResumeProblem] {
        let scorable = scorable(resume)
        let ats = scorable ? analysis?["ats"] : nil
        let quality = scorable ? quality : nil
        let fixable = Set(findings(ats: ats, quality: quality).map { $0.text("id") })
        let position = Dictionary(ResumeTree.all(resume).enumerated().map { ($0.element.node.nodeID, $0.offset) }) { first, _ in first }
        let owner = sectionOwners(resume)
        var found: [ResumeProblem] = []
        var seen: Set<String> = []
        var occurrences: [String: Int] = [:]
        typealias Unit = ResumeProblem.Unit
        func unit(_ node: String?, _ field: String?, _ problem: String) -> Unit {
            Unit(nodeID: node ?? "", field: field ?? "", problem: problem.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        /// In resume order (a node no longer in it last), else as given.
        func inOrder<T>(_ items: [T], _ node: (T) -> String) -> [T] {
            items.enumerated().sorted { a, b in
                let (pa, pb) = (position[node(a.element)] ?? .max, position[node(b.element)] ?? .max)
                return pa != pb ? pa < pb : a.offset < b.offset
            }.map(\.element)
        }
        /// The units with a node and words not already listed.
        func fresh(_ units: [Unit]) -> [Unit] {
            units.filter { !$0.nodeID.isEmpty && !$0.problem.isEmpty && seen.insert("\($0.nodeID)|\($0.field)|\($0.problem)").inserted }
        }
        func add(_ source: String, _ label: String, _ units: [Unit], id: String? = nil, fix: String? = nil) {
            guard let first = units.first else { return }
            let base = id ?? [source, first.nodeID, first.field, label, first.problem].joined(separator: "|")
            let occurrence = occurrences[base, default: 0]
            occurrences[base] = occurrence + 1
            found.append(ResumeProblem(source: source, label: label, units: units,
                                       findingID: fix.flatMap { fixable.contains($0) ? $0 : nil }, key: "\(base)#\(occurrence)"))
        }
        /// One source's single-field problems: label, unit and Fix id each.
        func addEach(_ source: String, _ items: [(label: String, unit: Unit, fix: String?)]) {
            for item in inOrder(items, { $0.unit.nodeID }) { add(source, item.label, fresh([item.unit]), fix: item.fix) }
        }
        addEach("ats", (ats?["fields"]?.items ?? []).enumerated().filter { $0.element["ok"] == .bool(false) }.map { index, field in
            (field.text("label"), unit(field["nodeId"]?.textValue, field["field"]?.textValue,
                                       field.text("cause").isEmpty ? ResumeReviewView.atsStatus(field) : field.text("cause")), "ats-\(index)")
        })
        if scorable, let banker = analysis?["banker"], banker.fields != nil {
            addEach("banker", ResumeReviewView.bankerRows(banker).flatMap { component, findings in
                findings.map { (component.text("label"), unit($0["nodeId"]?.textValue, $0["field"]?.textValue, $0.text("problem")), nil) }
            })
        }
        addEach("quality", (quality?["findings"]?.items ?? []).enumerated().map { index, item in
            (ResumeReviewView.criteria.first { $0.id == item.text("criterion") }?.label ?? "",
             unit(item["nodeId"]?.textValue, item["field"]?.textValue, item.text("problem")), "quality-\(index)")
        } + (quality?["spelling"]?.items ?? []).enumerated().map { index, typo in
            ("Spelling", unit(typo["nodeId"]?.textValue, typo["field"]?.textValue,
                              "“\(typo.text("word"))” should be “\(typo.text("correction"))”"), "spelling-\(index)")
        })
        // A content check's fields, grouped by the section that holds them; the groups in the
        // resume order of their first field.
        var groups: [(label: String, section: String, units: [Unit])] = []
        for check in ResumeReviewView.validChecks(analysis?["checks"]?.items ?? []) where check.text("status") == "needs-work" {
            let units = check["units"]?.items ?? []
            let all = units.isEmpty
                ? [unit(check["nodeId"]?.textValue, check["field"]?.textValue, check.text("message"))]
                : units.map { unit($0["nodeId"]?.textValue, $0["field"]?.textValue, $0.text("message").isEmpty ? check.text("message") : $0.text("message")) }
            var bySection: [(section: String, units: [Unit])] = []
            for item in fresh(inOrder(all, \.nodeID)) {
                let section = owner[item.nodeID] ?? ""
                if let index = bySection.firstIndex(where: { $0.section == section }) { bySection[index].units.append(item) } else { bySection.append((section, [item])) }
            }
            groups += bySection.map { (check.text("title"), $0.section, $0.units) }
        }
        for group in inOrder(groups, { $0.units[0].nodeID }) {
            add("check", group.label, group.units, id: ["check", group.section, group.label].joined(separator: "|"))
        }
        return found
    }

    /// The nodes a content check that only asks for a review flags (needs-review): never a
    /// problem, but a section holding one doesn't earn the check (`ResumeMarks.clear`).
    static func reviewOnly(_ analysis: JSONValue?) -> Set<String> {
        Set(ResumeReviewView.validChecks(analysis?["checks"]?.items ?? []).filter { $0.text("status") == "needs-review" }.flatMap { check in
            let units = check["units"]?.items ?? []
            return units.isEmpty ? [check.text("nodeId")] : units.map { $0.text("nodeId") }
        }.filter { !$0.isEmpty })
    }

    /// How many problems each section holds, keyed by section id: a problem counts for the section
    /// whose subtree holds its node; a node no longer in the resume, or above the sections (the
    /// page), counts nowhere.
    static func counts(_ problems: [ResumeProblem], in resume: JSONValue) -> [String: Int] {
        let owner = sectionOwners(resume)
        return problems.reduce(into: [:]) { counts, problem in
            if let section = owner[problem.nodeID] { counts[section, default: 0] += 1 }
        }
    }

    /// Each node's section id.
    static func sectionOwners(_ resume: JSONValue) -> [String: String] {
        var owner: [String: String] = [:]
        for section in resume["sections"]?.items ?? [] {
            func walk(_ node: JSONValue) {
                owner[node.nodeID] = section.nodeID
                for key in ResumeTree.childKeys { (node[key]?.items ?? []).forEach(walk) }
            }
            walk(section)
        }
        return owner
    }

    /// The marks for `resume` from the last checks: their problems, kept while a newer check
    /// runs, but only checks of this resume (a tailored copy opened in place or a restored backup
    /// is a different one) and a quality review only while AI is on and its last try didn't fail.
    static func marks(resume: JSONValue, aiOn: Bool, analysis: JSONValue?, analyzedResume: JSONValue?, analysisFailed: Bool,
                      quality: JSONValue?, reviewedResume: JSONValue?, qualityFailed: Bool) -> ResumeMarks {
        let analysis = analyzedResume?.nodeID == resume.nodeID ? analysis : nil
        let quality = aiOn && !qualityFailed && reviewedResume?.nodeID == resume.nodeID ? quality : nil
        let covered = analysis != nil && !analysisFailed && (!aiOn || quality != nil || qualityFailed)
        let seen = [analysis.flatMap { _ in analyzedResume }, quality.flatMap { _ in reviewedResume }].compactMap { $0 }
        return ResumeMarks(problems: problems(analysis: analysis, quality: quality, resume: resume), covered: covered, seen: seen,
                           review: reviewOnly(analysis))
    }

    /// `marks` with this review's last checks.
    func marks(for resume: JSONValue, aiOn: Bool) -> ResumeMarks {
        Self.marks(resume: resume, aiOn: aiOn, analysis: analysis, analyzedResume: analyzed == nil ? nil : analyzedResume,
                   analysisFailed: analysisError != nil, quality: quality, reviewedResume: reviewedResume, qualityFailed: qualityError != nil)
    }

    /// A finding as the request carries it, without the panel's `id`.
    static func withoutID(_ finding: JSONValue) -> JSONValue {
        var fields = finding.fields ?? [:]
        fields["id"] = nil
        return .object(fields)
    }

    /// `fixPrompt`: the chat message for a Fix, one finding at a time, or the generic request when
    /// nothing is flagged. With `noQuestions` (Fix resume with AI) Coach makes the part of the fix
    /// the student's facts support instead of asking.
    static func fixPrompt(_ finding: JSONValue?, noQuestions: Bool = false) -> String {
        guard let finding else {
            return "Fix this resume now. Improve the writing, formatting and page fit using only my existing facts. Keep all content and transaction ownership intact. Apply supported improvements and flag anything that needs my input."
        }
        let label = finding.text("label")
        let ats = finding.text("source") == "ats" ? String("\n- \(label): \(finding.text("problem"))".prefix(240)) : ""
        return "Fix the \(label.isEmpty ? "" : "“\(label)” ")problem flagged in my resume checks, using only my existing facts (remove the item if the check says to), and keep everything else as it is."
            + (noQuestions ? " Don’t ask me anything: make every improvement those facts support now, even if it only partly fixes the problem, and add no new numbers or claims." : "")
            + ats
    }

    /// The score ring's tone, now the meter's: good from 80, okay from 60.
    enum Tone {
        case good, okay, poor

        /// What the student reads, as every result in the app: a band, never the number (owner,
        /// 2026-10-23, on "82 of 100").
        var band: String {
            switch self {
            case .good: "Nailed It"
            case .okay: "Almost There"
            case .poor: "Shaky"
            }
        }
    }

    static func tone(_ score: Int) -> Tone { score >= 80 ? .good : score >= 60 ? .okay : .poor }

    /// A 0–100 score's band.
    static func band(_ score: Int) -> String { tone(score).band }

    /// A part's band from its points (earned of maximum, or a rating out of 5); nil without a
    /// maximum.
    static func band(_ earned: Double, of maximum: Double) -> String? {
        maximum > 0 ? band(Int((min(max(earned, 0), maximum) / maximum * 100).rounded())) : nil
    }
}

/// One problem the editor marks on the resume (`ResumeReview.problems`).
struct ResumeProblem: Equatable, Sendable {
    /// One field it flags, with what is wrong there.
    struct Unit: Equatable, Sendable {
        let nodeID: String
        let field: String
        let problem: String
    }

    /// "ats", "quality", "check" or "banker".
    let source: String
    /// What Review heads it with: the field, the quality criterion, the check or the score's part.
    let label: String
    /// Where it is, never empty: one field, or for a content check every field it flags in one
    /// section, in resume order.
    let units: [Unit]
    /// The finding Review's Fix with AI sends for it (`ResumeReview.findings`' id), or nil where
    /// Review offers no Fix.
    let findingID: String?
    /// Its identity across checks, unique in the list.
    let key: String

    /// Its first field, which places it in a section and which Edit opens.
    var nodeID: String { units.first?.nodeID ?? "" }
    var field: String { units.first?.field ?? "" }
    /// What its row says: its first field's problem.
    var problem: String { units.first?.problem ?? "" }
}

extension ResumeProblem {
    /// A problem on one field.
    init(source: String, nodeID: String, field: String, label: String, problem: String, findingID: String?, key: String) {
        self.init(source: source, label: label, units: [Unit(nodeID: nodeID, field: field, problem: problem)], findingID: findingID, key: key)
    }
}

/// What the editor marks from the last checks of the open resume: the problems by section and
/// field, and a section's check only where the checks covered it and its text is as they saw it.
struct ResumeMarks: Equatable {
    let problems: [ResumeProblem]
    /// The checks have had their say: the read-back answered and, with AI on, the quality review
    /// answered or failed (until then a clean section may only be unrated).
    let covered: Bool
    /// The resume as each counted check saw it.
    let seen: [JSONValue]
    /// The nodes a check flags only for a review (`ResumeReview.reviewOnly`).
    var review: Set<String> = []

    static let none = ResumeMarks(problems: [], covered: false, seen: [])

    /// Whether the section reads now as every counted check saw it (a new section, an edit or an
    /// Undo since then is unseen).
    func unchanged(_ section: JSONValue) -> Bool {
        !seen.isEmpty && seen.allSatisfy { ResumeTree.node($0, section.nodeID) == section }
    }

    /// Whether the section earns the check: covered, nothing flagged in it, not even for a review,
    /// words in it, and unchanged since the checks.
    @MainActor func clear(_ section: JSONValue, count: Int) -> Bool {
        covered && count == 0 && ResumeReview.hasText(section["entries"] ?? .null) && unchanged(section)
            && review.isDisjoint(with: ResumeTree.all(.object(["sections": .array([section])])).map(\.node.nodeID))
    }
}
