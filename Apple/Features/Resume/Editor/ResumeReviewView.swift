import SwiftUI

// resume-builder/app/app.js's Review tab (`renderScoreHeader`, `renderAnalysis`, `renderConsistency`,
// `renderJobMatch`, index.html:335-410; wsp-ats-score.mjs), as the design prototype's "Review
// rethought" (design/notes/improvements-resume.md; clemente 2026-10-16: "way too compact, the small
// text… really rethink this"). The web's words and the engine's data, in cards at iOS sizes: body
// 17, secondary 15, card titles 22. Nothing is clipped at first load; the page scrolls.
//
// - Score card (owner 2026-10-31: "Review needs some serious work"; 2026-11-11: two levels, not
//   three): each measure once, as two labelled values side by side (stacked when they don't fit):
//   "Resume score" and, with AI on, "AI quality grade", each as its band in the band's tone, never
//   the number, as every result in the app (owner, 2026-10-23; the web shows "82 of 100"), then
//   the web's caption with no band repeated in it. The band comes from the web's own score: the
//   ATS score (the PDF read-back plus the content checks), with AI on or off; the AI quality grade
//   sits beside it and never changes it. The parts, the quality grade and its ratings read as bands
//   too. Then the Checklist view and "Judged as" as
//   menu rows opening the web's menu, and the AI actions: Assess resume with AI (Coach's grade run,
//   kept in its chat), then Fix resume with AI, which takes the flagged findings one at a time
//   through Coach and applies the changes it may (AI on); else the web's AI-off note. Every card
//   below names itself inside, as Home's tiles do.
// - Analysis | Guidance | Consistency | Skill match as one row of underline tabs, in a header (not
//   a row); the web's Resume score / Skill match switch is the last tab. Analysis leads
//   with the content checks, each with its actions (Edit field, Fix with AI), as the owner-approved
//   "Review rethought" order (commit 3bbe0fea, design/notes/improvements-resume.md), then what an
//   ATS reads from the PDF, how the score adds up (each part with its meter), and the AI quality
//   review (grade, ratings, what to fix, spelling). Guidance: the web's six tips, one card each. Consistency: the
//   engine's findings with Apply change and Apply all.
// - Skill match: its band and counts, the target fields in one card, the explanation, missing keywords as capsules, and
//   the requirements with their status in its tone (words first) and where each appears.
// - About these assessments, Import details, then Check again.
//
// Custom view: the status dot of a check group (a circle in the status's tone, hollow for Not
// applicable), since SwiftUI has no status mark; the group's label names the status.
//
// Edit field and Go to field open the item's own editor in a sheet, since the Resume tab is a
// pushed stack that can't be steered to a field. Not built (Apple/FEATURES.md RB-38): Review import
// (it compares with the original file, which the app doesn't keep) and the web's page-presentation
// consistency findings (read from the web's rendered preview, which the app doesn't have).

struct ResumeReviewView: View {
    let review: ResumeReview
    @Binding var kind: Kind
    let coach: ResumeCoach
    let onCheckAgain: () -> Void
    /// Shows the Coach tab, about the item given ("Ask AI"), else the whole resume.
    let onCoach: (String?) -> Void

    @State private var library = ResumeLibrary.shared
    @State private var source: Source = .checks
    @State private var detail: Detail = .analysis
    /// The item whose editor is open in a sheet (Edit field, Go to field).
    @State private var editing: String?
    /// The section type whose Add section sheet is open (a check's Add section).
    @State private var addingSection: String?
    @Environment(\.resumeReport) private var report
    @Environment(\.dynamicTypeSize) private var typeSize

    init(review: ResumeReview, kind: Binding<Kind>, coach: ResumeCoach,
         onCheckAgain: @escaping () -> Void, onCoach: @escaping (String?) -> Void) {
        self.review = review
        _kind = kind
        self.coach = coach
        self.onCheckAgain = onCheckAgain
        self.onCoach = onCoach
    }

    enum Kind: Hashable { case resume, job }
    /// The web's Checklist view: Format & structure, or AI content & layout.
    enum Source: Hashable { case checks, ai }
    enum Detail: Hashable { case analysis, guidance, consistency, match }

    /// `REVIEW_CHECK_STATUSES`, in the web's group order.
    static let statuses: [(id: String, label: String)] = [
        ("needs-work", "Needs work"), ("needs-review", "Needs review"), ("not-checked", "Not checked"),
        ("pass", "Passed"), ("not-applicable", "Not applicable"),
    ]

    /// wsp-ats-score.mjs `CRITERIA`.
    static let criteria: [(id: String, label: String)] = [
        ("relevance", "Relevance"), ("impact", "Impact"), ("clarity", "Clarity"), ("structure", "Structure"), ("polish", "Polish"),
    ]

    // MARK: Type (the design's iOS sizes)

    static let bodyFont = TextStyle.body.font
    static let secondary = TextStyle.callout.font
    static let titleFont = TextStyle.title1.font

    var body: some View {
        let resume = library.current ?? .null
        let aiOn = library.engine?.aiConfigured == true
        let generation = library.generation
        let grade = review.latestGrade(in: coach.chats, resume: resume, bootstrap: library.engine?.bootstrap, generation: generation)
        // Skill match is the last tab; the editor's `kind` (Check job match) selects it.
        let shown = Binding<Detail>(get: { kind == .job ? .match : detail }, set: { picked in
            if picked == .match { kind = .job } else { kind = .resume; detail = picked }
        })
        // `#score-view-job` is hidden for a document.
        let tabs: [(Detail, String)] = [(.analysis, "Analysis"), (.guidance, "Guidance"), (.consistency, "Consistency")]
            + (Self.isDocument(resume) ? [] : [(.match, "Skill match")])
        Form {
            scoreCard(resume, aiOn: aiOn, generation: generation, grade: grade)
            // A header, not a row: in a row the tabs' strip sits inside the row's margins
            // while its words don't, so the underline lands off its word.
            Section {} header: {
                UnderlineTabs(tabs: tabs, selection: shown, label: "Review details", inset: 0, fitted: true)
                    .textCase(nil)
                    .resumeHeaderInset()
            }
            switch shown.wrappedValue {
            case .analysis: analysis(resume, aiOn: aiOn, generation: generation, grade: grade)
            case .guidance: guidance
            case .consistency: consistency(resume)
            case .match: skillMatch(resume, aiOn: aiOn, generation: generation)
            }
            footer(resume)
        }
        .font(Self.bodyFont)
        // Cards 16 pt apart and the first one 12 pt under the tabs, as Home's tiles sit, so the
        // first screen holds the whole score card and the Analysis | Guidance | Consistency switch.
        #if os(iOS)
        .listSectionSpacing(Space.base)
        #endif
        .contentMargins(.top, Space.snug, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background(.page)
        // The assessment came back: the web shows its AI checklist (`#review-source` = "ai").
        .onChange(of: coach.graded) { source = .ai }
        .onChange(of: Self.isDocument(resume)) { _, document in if document { kind = .resume } }
        .sheet(item: Binding(get: { editing.map(EditTarget.init) }, set: { editing = $0?.id })) { target in
            ResumeFieldSheet(nodeID: target.id, review: review)
        }
        .sheet(item: Binding(get: { addingSection.map(EditTarget.init) }, set: { addingSection = $0?.id })) { target in
            ResumeAddSectionSheet(preset: target.id) { _ in addingSection = nil }
        }
    }

    struct EditTarget: Identifiable { let id: String }

    /// `resume.documentRef`: a Docs document, whose full-document checks the engine can't run.
    static func isDocument(_ resume: JSONValue) -> Bool { resume["documentRef"] != nil }

    private func cardTitle(_ text: String) -> some View {
        Text(text)
            .font(Self.titleFont)
            .tracking(TextStyle.title1.tracking)
            .foregroundStyle(.inkStrong)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, Space.hair)
            // The card names itself inside, as Home's tiles do; its first row follows with no rule.
            .listRowSeparator(.hidden, edges: .bottom)
    }

    // MARK: Score card

    /// The score card: the Resume score and the AI quality grade with the caption, the checklist
    /// and field it is judged by, then the AI actions. What the score is and what to do about it,
    /// in one card above the details; the same on every tab, so nothing shifts as they change.
    @ViewBuilder private func scoreCard(_ resume: JSONValue, aiOn: Bool, generation: Int, grade: JSONValue?) -> some View {
        let document = Self.isDocument(resume)
        Section {
            VStack(alignment: .leading, spacing: Space.base) {
                figure(resume, aiOn: aiOn, generation: generation, grade: grade)
                if !document { judging(resume, aiOn: aiOn) }
                aiActions(resume, aiOn: aiOn, generation: generation, grade: grade)
            }
            .padding(.vertical, Space.base)
            // The cards' own 16 pt in, so it lines up with the cards under it.
            .listRowInsets(EdgeInsets(top: 0, leading: Space.base, bottom: 0, trailing: Space.base))
        }
        .listRowBackground(Color.card)
    }

    /// Each measure once: "Resume score" and (AI on, once rated) "AI quality grade", each a label
    /// over its band in the band's tone, side by side, stacked at accessibility sizes or where they
    /// don't fit; then the web's caption.
    @ViewBuilder private func figure(_ resume: JSONValue, aiOn: Bool, generation: Int, grade: JSONValue?) -> some View {
        let value = Self.shown(review, resume, kind: .resume)
        let quality = aiOn && review.qualityError == nil && !Self.isDocument(resume) ? review.quality?["quality"]?.integerValue : nil
        let caption = Self.caption(review, resume, kind: .resume, aiOn: aiOn, generation: generation, source: source, grade: grade)
        VStack(alignment: .leading, spacing: Space.snug) {
            let values = SwiftUI.Group {
                measure(review.scoreName, value)
                if let quality { measure("AI quality grade", quality) }
            }
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Space.snug) { values }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: Space.loose) { values }
                    VStack(alignment: .leading, spacing: Space.snug) { values }
                }
            }
            Text(caption)
                .textStyle(.callout)
                .foregroundStyle(.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// One labelled value: the measure's name over its band in the band's tone (the name alone
    /// while there is no band).
    private func measure(_ name: String, _ score: Int?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: name)
                .textStyle(.callout)
                .foregroundStyle(.muted)
            if let score {
                Text(verbatim: ResumeReview.band(score))
                    .textStyle(.title1)
                    .foregroundStyle(Self.color(ResumeReview.tone(score)))
                    .contentTransition(.opacity)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    /// The Checklist view and "Judged as", as the web's two selects: rows under a hairline,
    /// each opening the web's menu downward.
    @ViewBuilder private func judging(_ resume: JSONValue, aiOn: Bool) -> some View {
        let field = resume["target"]?.text("field").isEmpty == false ? resume["target"]?.text("field") ?? "finance" : "finance"
        let sources: [(Source, String)] = [(.checks, "Format & structure"), (.ai, "AI content & layout")]
        VStack(spacing: 0) {
            Self.hairline
            MenuRow(title: "Checklist", value: sources.first { $0.0 == source }?.1 ?? "",
                          items: sources.map { choice, label in
                              ActionMenuItem(label: label, selected: choice == source) { source = choice }
                          })
            if aiOn {
                Self.hairline
                MenuRow(title: "Judged as", value: ResumeRules.resumeFields.first { $0.id == field }?.label ?? "Finance",
                              items: ResumeRules.resumeFields.map { choice in
                                  ActionMenuItem(label: choice.label, selected: choice.id == field) {
                                      do { try library.setTarget("field", choice.id) } catch { report(error.localizedDescription) }
                                  }
                              })
            }
            Self.hairline
        }
    }

    private static var hairline: some View {
        Rectangle().fill(Color.cardBorder).frame(height: 1).accessibilityHidden(true)
    }

    static func color(_ tone: ResumeReview.Tone) -> Color {
        switch tone {
        case .good: .progress
        case .okay: .shaky
        case .poor: .weak
        }
    }

    /// The figure for the picked score: none when not scored, failed, a document (`documentMode`),
    /// or (Skill match) without a job description.
    static func shown(_ review: ResumeReview, _ resume: JSONValue, kind: Kind) -> Int? {
        switch kind {
        case .resume:
            isDocument(resume) || ResumeReview.notScored(resume) != nil || review.analysisError != nil ? nil : review.headline
        case .job:
            jobText(resume).isEmpty ? nil : review.matchScore
        }
    }

    static func jobText(_ resume: JSONValue) -> String {
        resume["target"]?.text("jobText").trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    /// `ATS_CAPTION`.
    static let atsCaption = "Resume score: your content, layout and how an ATS reads your PDF"
    static let bankerCaption = "Resume score: how a first-round banker reads your resume"

    /// The caption's first words: the banker's, with why it is held down, else the ATS's.
    static func scoreCaption(_ review: ResumeReview) -> String {
        guard review.banker != nil else { return atsCaption }
        // The callers end the caption with their own full stop.
        return bankerCaption + (review.ceilingReason.map { ". \($0.trimmingCharacters(in: CharacterSet(charactersIn: ".")))" } ?? "")
    }

    /// `#review-score-caption`.
    static func caption(_ review: ResumeReview, _ resume: JSONValue, kind: Kind, aiOn: Bool, generation: Int,
                        source: Source = .checks, grade: JSONValue? = nil) -> String {
        if isDocument(resume) { return "Document analysis incomplete" }
        if kind == .job {
            if jobText(resume).isEmpty { return "Paste a job description below to see your skill match." }
            if review.matchError != nil { return "Couldn’t check the match." }
            guard let match = review.match else { return "Checking the job description…" }
            return matchCounts(match)
        }
        if let reason = ResumeReview.notScored(resume) { return reason }
        if let error = review.analysisError { return "Couldn’t check your resume. \(error)" }
        if review.analyzed != generation { return review.analysis == nil ? "Checking your resume…" : "Updating after your edit…" }
        if source == .ai {
            guard review.currentGrade(grade, generation: generation) != nil else { return "No current AI assessment" }
            return review.aiScore(grade, generation: generation).map { "AI assessment: \(ResumeReview.band($0))" } ?? "AI review needs your input · no complete AI score"
        }
        if let reason = review.banker?["notScored"]?.textValue, !reason.isEmpty { return reason }
        if review.headline == nil { return "Score unavailable. Check again." }
        let base = scoreCaption(review)
        if !aiOn { return "\(base). AI review is off." }
        if let error = review.qualityError { return "\(base). Couldn’t review quality. \(error)" }
        // The grade is shown beside the score, so the caption doesn't repeat it.
        guard review.reviewed == generation, review.quality?["quality"]?.integerValue != nil else { return "\(base). Reviewing quality…" }
        return base
    }

    /// `jobMatchCounts` ("Required 4/6 · Preferred 2/3"), else the three counts.
    static func matchCounts(_ match: JSONValue) -> String {
        let groups = [("required", "Required"), ("preferred", "Preferred")].compactMap { key, label -> String? in
            guard let group = match["summary"]?[key], let total = group["total"]?.integerValue, total > 0 else { return nil }
            return "\(label) \(group["matched"]?.integerValue ?? 0)/\(total)"
        }
        if !groups.isEmpty { return groups.joined(separator: " · ") }
        let counts = match["counts"]
        return "\(counts?["matched"]?.integerValue ?? 0) matched · \(counts?["partial"]?.integerValue ?? 0) partial · \(counts?["missing"]?.integerValue ?? 0) missing"
    }

    /// `renderScoreShortcut`'s spoken score, for the Review tab and the Preview's score.
    static func spoken(_ review: ResumeReview, _ resume: JSONValue, generation: Int) -> String {
        let reason = ResumeReview.notScored(resume)
        let score = reason != nil || review.analysisError != nil ? nil : review.headline
        let name = review.scoreName
        let match = jobText(resume).isEmpty ? nil : review.matchScore
        let updating = score != nil && review.updating(generation: generation)
        let base = reason.map { "\(name) not scored. \($0)" } ?? (score.map { "\(name): \(ResumeReview.band($0))" } ?? "\(name) unavailable")
        return base.replacingOccurrences(of: ".", with: "", options: .anchored.union(.backwards))
            + (match.map { ", skill match: \(ResumeReview.band($0))" } ?? "") + (updating ? ", updating" : "")
    }

    // MARK: AI card (syncReviewAssessmentControl, syncReviewFixControl)

    /// `bootstrap.ai.renderer.available === false`.
    private var rendererDown: Bool { library.engine?.bootstrap["ai"]?["renderer"]?["available"]?.flagValue == false }

    /// Assess with AI (Coach's grade run, kept in its chat) and Fix with AI, which takes the
    /// flagged findings one at a time through Coach; else the web's AI-off note. A line under them
    /// speaks only when there's news (working, a retry, why one is off); at rest each button says
    /// it all and the line is VoiceOver's hint (2026-10-28).
    @ViewBuilder private func aiActions(_ resume: JSONValue, aiOn: Bool, generation: Int, grade: JSONValue?) -> some View {
        if aiOn {
            let pending = coach.assessing
            let retry = !coach.busy && coach.gradeFailed != nil
            let assessReason: String? = Self.isDocument(resume) ? "Full-document assessment is not available. Review mapped text with Coach."
                : rendererDown ? "Page rendering is unavailable. Restart the local server."
                : coach.busy ? (pending ? Self.assessWorking : "Finish the current Coach request or recording first.") : nil
            let fixReason: String? = Self.isDocument(resume) ? "Use Coach in the document editor for this resume."
                : coach.permission == .readOnly ? "Enable edits in Coach permissions to use AI fixes."
                : rendererDown ? "Page rendering is unavailable. Restart the local server."
                : coach.busy ? "Finish the current Coach request or recording first." : nil
            VStack(alignment: .leading, spacing: Space.tight) {
                Button {
                    coach.assess()
                } label: {
                    // Every label held in place, so the button keeps its height when it changes.
                    ZStack {
                        ForEach(Self.assessLabels, id: \.self) { Text($0).hidden() }
                        Text(pending ? "Assessing…" : retry ? "Retry assessment"
                            : review.currentGrade(grade, generation: generation) != nil ? "Assess again" : "Assess with AI")
                    }
                    .frame(maxWidth: .infinity)
                }
                .pillButton(.primary)
                .disabled(assessReason != nil)
                .accessibilityHint(assessReason ?? "Reviews your writing and finished page without editing the resume.")
                // `#review-with-ai` (`syncReviewFixControl`): disabled with the web's reason.
                Button {
                    onCoach(nil)
                    Task { await coach.fixAll() }
                } label: {
                    Label("Fix with AI", icon: "web.rb-review-wand")
                        .frame(maxWidth: .infinity)
                }
                .pillButton(.secondary)
                .disabled(fixReason != nil)
                .accessibilityHint(fixReason ?? "Undo anytime.")
                if let news = assessReason ?? (retry ? coach.gradeFailed : nil) {
                    Text(news)
                        .textStyle(.callout)
                        .foregroundStyle(retry && assessReason == nil ? Color.weak : Color.muted)
                }
                if let fixReason, fixReason != assessReason {
                    Text(fixReason)
                        .textStyle(.callout)
                        .foregroundStyle(.muted)
                }
            }
            .padding(.top, Space.hair)
        } else {
            Text("\(ResumeGateway.aiOff) The checks below still work; fix flagged items in the editor.")
                .textStyle(.callout)
                .foregroundStyle(.muted)
        }
    }

    /// `#review-assess`'s labels.
    static let assessLabels = ["Assess with AI", "Assessing…", "Retry assessment", "Assess again"]

    static let assessWorking = "Checking every visible section and bullet. You can keep reviewing the page."

    // MARK: Analysis

    @ViewBuilder private func analysis(_ resume: JSONValue, aiOn: Bool, generation: Int, grade: JSONValue?) -> some View {
        let current = review.analysis != nil && review.analyzed == generation
        let fixable = Set(aiOn ? review.currentFindings(generation: generation, aiOn: aiOn).map { $0.text("id") } : [])
        if Self.isDocument(resume) {
            Section {
                VStack(alignment: .leading, spacing: Space.tight) {
                    cardTitle("Full-document checks are unavailable")
                    Text("Coach can review mapped text, but some document content cannot be checked reliably. Review the full document in the editor before exporting.")
                        .foregroundStyle(.cardBody)
                }
            }
            .listRowBackground(Color.card)
        } else if review.analysisError != nil {
            EmptyView()
        } else if source == .ai {
            if current, let grade = review.currentGrade(grade, generation: generation) {
                checksSection(grade["checks"]?.items ?? [], title: nil, resume: resume, aiOn: aiOn)
            } else {
                Section {
                    VStack(alignment: .leading, spacing: Space.tight) {
                        cardTitle("Review the finished page")
                        Text(aiOn ? "Use Assess resume with AI above to check the current writing, evidence and layout. A score appears only after every required check is complete."
                            : "\(ResumeGateway.aiOff) Format & structure checks still work.")
                            .foregroundStyle(.cardBody)
                    }
                }
                .listRowBackground(Color.card)
            }
        } else if let analysis = review.analysis, current {
            if let banker = review.banker, ResumeReview.scorable(resume) {
                bankerSections(banker, resume: resume, aiOn: aiOn)
            }
            checksSection(analysis["checks"]?.items ?? [], title: "Content checks", resume: resume, aiOn: aiOn)
            if ResumeReview.scorable(resume) {
                if let ats = analysis["ats"] {
                    // What to fix comes first: fields not read as written, else the parts that lost the most points.
                    if Self.partsFirst(ats) {
                        scoreParts(ats)
                        atsSection(ats, resume: resume, fixable: fixable)
                    } else {
                        atsSection(ats, resume: resume, fixable: fixable)
                        scoreParts(ats)
                    }
                }
                if aiOn, review.reviewed == generation, let quality = review.quality {
                    qualitySections(quality, resume, fixable: fixable)
                }
            }
        } else {
            Section {
                VStack(alignment: .leading, spacing: Space.tight) {
                    cardTitle("Checking your resume…")
                    Text("The updated checklist will appear here.")
                        .foregroundStyle(.cardBody)
                }
            }
            .listRowBackground(Color.card)
        }
    }

    // MARK: Actions (issueAction, the Fix buttons)

    /// A compact action under a flagged item.
    private func action(_ title: String, disabled: Bool = false, _ run: @escaping () -> Void) -> some View {
        Button(title, action: run)
            .pillButton(.secondary)
            .disabled(disabled)
    }

    /// `issueAction`: Add section or Add details or Add bullet where the check says so, else Edit
    /// field (Edit bullet for a bullet's text) and, for a check, Ask AI on a bullet's text.
    @ViewBuilder private func issueActions(_ issue: JSONValue, rule: String? = nil, askAi: Bool = true, resume: JSONValue, aiOn: Bool) -> some View {
        let nodeID = issue.text("nodeId"), kind = issue.text("action"), type = issue.text("sectionType")
        let node = nodeID.isEmpty ? nil : ResumeTree.node(resume, nodeID)
        if ["add-section", "add-entry"].contains(kind), ["personal", "education", "experience", "skills"].contains(type) {
            action(kind == "add-section" ? "Add section" : "Add details") { addDetails(kind, nodeID: nodeID, type: type) }
        } else if rule == "missing-experience-bullets" {
            action("Add bullet") {
                do { editing = try library.addBullet(to: nodeID) } catch { report(error.localizedDescription) }
            }
        } else if let node {
            let bulletText = node.nodeType == "bullet" && issue.text("field") == "text"
            action(bulletText ? "Edit bullet" : "Edit field") { editing = nodeID }
            if askAi, aiOn, bulletText { action("Ask AI") { onCoach(nodeID) } }
        }
    }

    /// The Fix with AI button of a flagged item, while the panel still flags it.
    @ViewBuilder private func fixAction(_ id: String, fixable: Set<String>) -> some View {
        if fixable.contains(id),
           let finding = review.currentFindings(generation: library.generation, aiOn: true).first(where: { $0.text("id") == id }) {
            action("Fix with AI", disabled: coach.busy) {
                onCoach(nil)
                coach.fix(finding)
            }
        }
    }

    /// `[data-check-add]`: add the contact details, an item, or a section the check asks for.
    private func addDetails(_ kind: String, nodeID: String, type: String) {
        do {
            if type == "personal" {
                editing = try Self.addContactDetails(library)
            } else if kind == "add-entry" {
                editing = try library.addEntry(to: nodeID)
            } else {
                addingSection = type
            }
        } catch {
            report(error.localizedDescription)
        }
    }

    /// The contact section and its details, added and shown when missing ("Added contact details").
    static func addContactDetails(_ library: ResumeLibrary) throws -> String {
        var found = ""
        try library.mutate(versionLabel: "Added contact details") { resume in
            var sections = resume["sections"]?.items ?? []
            var index = sections.firstIndex { $0.nodeType == "personal" }
            if index == nil {
                sections.insert(.object(["id": .string(ResumeLibrary.uid("sec")), "type": .string("personal"), "title": .string("Personal information"),
                                         "hidden": .bool(false), "entries": .array([])]), at: 0)
                index = 0
            }
            var section = sections[index!]
            section["hidden"] = .bool(false)
            var entries = section["entries"]?.items ?? []
            if entries.isEmpty {
                entries = [.object(["id": .string(ResumeLibrary.uid("personal")), "type": .string("personal"), "name": .string(""),
                                    "address": .string(""), "phone": .string(""), "email": .string(""), "hidden": .bool(false)])]
            }
            entries[0]["hidden"] = .bool(false)
            found = entries[0].nodeID
            section["entries"] = .array(entries)
            sections[index!] = section
            resume["sections"] = .array(sections)
        }
        return found
    }

    /// The checks Review lists: a known status and a title.
    static func validChecks(_ checks: [JSONValue]) -> [JSONValue] {
        checks.filter { check in statuses.contains { $0.id == check.text("status") } && check["title"]?.textValue != nil }
    }

    @ViewBuilder private func checksSection(_ checks: [JSONValue], title: String?, resume: JSONValue, aiOn: Bool) -> some View {
        let valid = Self.validChecks(checks)
        Section {
            if let title { cardTitle(title) }
            if valid.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Checklist unavailable").font(.inter(.semibold, size: 17, relativeTo: .body))
                    Text("Check again to load the current checklist.").font(Self.secondary).foregroundStyle(.cardBody)
                }
            }
            ForEach(Self.statuses, id: \.id) { status in
                let rows = Self.sorted(valid.filter { $0.text("status") == status.id })
                if !rows.isEmpty {
                    ResumeCheckGroup(status: status.id, label: status.label, rows: rows, resume: resume,
                                     startsOpen: ["needs-work", "needs-review", "not-checked"].contains(status.id)) { issue, rule in
                        AnyView(Flow(spacing: 8, rowSpacing: 8) { issueActions(issue, rule: rule, resume: resume, aiOn: aiOn) })
                    }
                }
            }
        }
        .listRowBackground(Color.card)
    }

    /// `checklistMarkup`'s order: critical first, then the most points lost.
    static func sorted(_ rows: [JSONValue]) -> [JSONValue] {
        rows.sorted { a, b in
            let critical = (a.text("severity") == "critical", b.text("severity") == "critical")
            if critical.0 != critical.1 { return critical.0 }
            return (a["pointEffect"].flatMap(ResumeReview.number) ?? 0) < (b["pointEffect"].flatMap(ResumeReview.number) ?? 0)
        }
    }

    /// `qualityMarkup`: the AI quality review, beside the ATS score and not part of it.
    @ViewBuilder private func qualitySections(_ quality: JSONValue, _ resume: JSONValue, fixable: Set<String>) -> some View {
        let field = ResumeRules.resumeFields.first { $0.id == quality.text("field") }?.label ?? "Finance"
        let findings = quality["findings"]?.items ?? []
        if let ratings = quality["ratings"], ratings.fields != nil {
            Section {
                cardTitle("AI quality review")
                Text("Rated against good \(field) resumes at your stage. This grade is separate from your Resume score.")
                    .font(Self.secondary)
                    .foregroundStyle(.cardBody)
                part("Quality grade", earned: quality["quality"].flatMap(ResumeReview.number), maximum: 100, summary: "")
                ForEach(Self.criteria.filter { ratings[$0.id] != nil }, id: \.id) { criterion in
                    part(criterion.label, earned: ratings[criterion.id]?["rating"].flatMap(ResumeReview.number), maximum: 5,
                         summary: ratings[criterion.id]?.text("reason") ?? "")
                }
            }
            .listRowBackground(Color.card)
            if !findings.isEmpty {
                Section {
                    cardTitle("What to fix")
                    ForEach(Array(findings.enumerated()), id: \.offset) { index, item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(Self.criteria.first { $0.id == item.text("criterion") }?.label ?? "")
                                .font(.inter(.semibold, size: 17, relativeTo: .body))
                            Text(item.text("problem")).font(Self.secondary).foregroundStyle(.cardBody)
                            Flow(spacing: 8, rowSpacing: 8) {
                                if !item.text("nodeId").isEmpty, !item.text("field").isEmpty {
                                    issueActions(item, askAi: false, resume: resume, aiOn: true)
                                }
                                fixAction("quality-\(index)", fixable: fixable)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .listRowBackground(Color.card)
            }
            Section {
                cardTitle("Spelling")
                let typos = quality["spelling"]?.items ?? []
                if typos.isEmpty {
                    Text("No spelling mistakes found.").foregroundStyle(.cardBody)
                }
                ForEach(Array(typos.enumerated()), id: \.offset) { index, typo in
                    VStack(alignment: .leading, spacing: 6) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(typo.text("word")).font(.inter(.semibold, size: 17, relativeTo: .body))
                            Text("Should be “\(typo.text("correction"))”").font(Self.secondary).foregroundStyle(.cardBody)
                        }
                        .accessibilityElement(children: .combine)
                        Flow(spacing: 8, rowSpacing: 8) {
                            issueActions(typo, askAi: false, resume: resume, aiOn: true)
                            fixAction("spelling-\(index)", fixable: fixable)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .listRowBackground(Color.card)
        }
    }

    /// How the Resume score adds up (`banker`): each part as a band with its meter, and under it what
    /// costs it, worst first, each with the Edit button of the field it names. No points are shown.
    /// The banker's parts, each with the findings Review lists under it.
    static func bankerRows(_ banker: JSONValue) -> [(component: JSONValue, findings: [JSONValue])] {
        let findings = banker["findings"]?.items ?? []
        return (banker["components"]?.items ?? []).map { component in (component, findings.filter { $0.text("component") == component.nodeID }) }
    }

    @ViewBuilder private func bankerSections(_ banker: JSONValue, resume: JSONValue, aiOn: Bool) -> some View {
        Section {
            cardTitle("How your Resume score adds up")
            ForEach(Self.bankerRows(banker), id: \.component.nodeID) { component, mine in
                part(component.text("label"),
                     earned: component["earned"].flatMap(ResumeReview.number),
                     maximum: component["max"].flatMap(ResumeReview.number),
                     summary: mine.isEmpty ? component.text("summary") : "")
                ForEach(mine, id: \.nodeID) { finding in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(finding.text("problem")).font(Self.secondary).foregroundStyle(.cardBody)
                        Flow(spacing: 8, rowSpacing: 8) { issueActions(finding, askAi: false, resume: resume, aiOn: aiOn) }
                    }
                    .padding(.leading, 12)
                    .padding(.bottom, 4)
                }
            }
            if !banker.text("explanation").isEmpty {
                DisclosureGroup("How it’s scored") {
                    Text(banker.text("explanation")).foregroundStyle(.cardBody)
                }
            }
        }
        .listRowBackground(Color.card)
    }

    /// `atsMarkup`'s order: the parts list leads when no field is misread or unchecked.
    static func partsFirst(_ ats: JSONValue) -> Bool {
        !(ats["fields"]?.items ?? []).contains { $0["ok"] != .bool(true) }
    }

    /// `atsMarkup`'s order: the parts that lost the most points first, ties in their given order.
    static func partsByPointsLost(_ parts: [JSONValue]) -> [JSONValue] {
        func lost(_ part: JSONValue) -> Double {
            (part["max"].flatMap(ResumeReview.number) ?? 0) - (part["earned"].flatMap(ResumeReview.number) ?? 0)
        }
        return parts.enumerated().sorted { lost($0.element) != lost($1.element) ? lost($0.element) > lost($1.element) : $0.offset < $1.offset }.map(\.element)
    }

    /// How your score adds up: each part with its points and its own meter.
    @ViewBuilder private func scoreParts(_ ats: JSONValue) -> some View {
        Section {
            // Beside the Resume score, this one is the PDF read-back alone, so it is named for it.
            cardTitle("How your score adds up")
            ForEach(Array(Self.partsByPointsLost(ats["components"]?.items ?? []).enumerated()), id: \.offset) { _, component in
                part(component.text("label"),
                     earned: component["earned"].flatMap(ResumeReview.number),
                     maximum: component["max"].flatMap(ResumeReview.number),
                     summary: component.text("summary"))
            }
            if !ats.text("explanation").isEmpty {
                DisclosureGroup("How it’s scored") {
                    Text(ats.text("explanation")).foregroundStyle(.cardBody)
                }
            }
        }
        .listRowBackground(Color.card)
    }

    @ViewBuilder private func atsSection(_ ats: JSONValue, resume: JSONValue, fixable: Set<String>) -> some View {
        let all = ats["fields"]?.items ?? []
        let fields = Array(all.enumerated())
        let misses = fields.filter { $0.element["ok"] == .bool(false) }
        let unchecked = fields.filter { $0.element["ok"] == nil || $0.element["ok"] == .null }
        let read = fields.filter { $0.element["ok"] == .bool(true) }
        if !all.isEmpty {
            Section {
                cardTitle("What an ATS reads from your PDF")
                Text(Self.atsNote(misses: misses.map(\.element), unchecked: unchecked.map(\.element), read: read.count, total: all.count))
                ForEach(misses + unchecked, id: \.offset) { index, field in atsRow(field, index: index, resume: resume, fixable: fixable) }
                if !read.isEmpty {
                    DisclosureGroup("Read as written (\(read.count))") {
                        ForEach(read, id: \.offset) { index, field in atsRow(field, index: index, resume: resume, fixable: fixable) }
                    }
                }
            }
            .listRowBackground(Color.card)
        }
    }

    /// `atsMarkup`'s note.
    static func atsNote(misses: [JSONValue], unchecked: [JSONValue], read: Int, total: Int) -> String {
        guard !unchecked.isEmpty else {
            // `missingNote`: a field left empty is missing, not misread.
            let missing = misses.filter { $0.text("expected").isEmpty }.count
            let misread = misses.count - missing
            let note = [missing > 0 ? "\(missing) of \(total) fields \(missing == 1 ? "is" : "are") missing." : "",
                        misread > 0 ? "\(misread) of \(total) fields were not read as you wrote them." : ""].filter { !$0.isEmpty }.joined(separator: " ")
            return note.isEmpty ? "All \(total) fields were read as you wrote them." : note
        }
        var parts: [String] = []
        for field in unchecked {
            let part = field.text("group") == "contact" ? "your contact details"
                : "your \(field.text("label").replacingOccurrences(of: " heading", with: "", options: [.anchored, .backwards])) section"
            if !parts.contains(part) { parts.append(part) }
        }
        let checked = misses.count + read
        return "We couldn’t read \(parts.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))) from the file, so \(unchecked.count == 1 ? "it wasn’t" : "these weren’t") checked."
            + (checked > 0 ? " \(read) of \(checked) checked fields were read as you wrote them." : "")
    }

    /// An ATS field's status words (`atsMarkup`'s row).
    static func atsStatus(_ field: JSONValue) -> String {
        field["ok"]?.flagValue == true ? "Read as written"
            : field["ok"] == nil || field["ok"] == .null ? "Not checked"
            : field.text("expected").isEmpty ? "Missing" : "Not read as written"
    }

    private func atsRow(_ field: JSONValue, index: Int, resume: JSONValue, fixable: Set<String>) -> some View {
        let ok = field["ok"]?.flagValue
        return VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 4) {
                Text(field.text("label")).font(.inter(.semibold, size: 17, relativeTo: .body))
                Text(Self.atsStatus(field))
                    .font(Self.secondary)
                    .foregroundStyle(ok == false ? Color.weak : Color.muted)
                labeled("You wrote", field["expected"]?.textValue)
                if ok != nil { labeled("Read back", field["read"]?.textValue) }
                if !field.text("cause").isEmpty {
                    Text(field.text("cause")).font(Self.secondary).foregroundStyle(.cardBody)
                }
            }
            .accessibilityElement(children: .combine)
            if ok != true, !field.text("nodeId").isEmpty, !field.text("field").isEmpty {
                Flow(spacing: 8, rowSpacing: 8) {
                    issueActions(field, askAi: false, resume: resume, aiOn: true)
                    fixAction("ats-\(index)", fixable: fixable)
                }
                .padding(.top, 4)
            }
        }
        .padding(.vertical, 4)
    }

    private func labeled(_ label: String, _ value: String?) -> some View {
        let written: String? = value?.isEmpty == false ? value : nil
        return Text("\(Text(verbatim: "\(label): ").foregroundStyle(.muted))\(Text(verbatim: written ?? "Nothing").foregroundStyle(written == nil ? .muted : .primary))")
            .font(Self.secondary)
    }

    /// A rated or scored part (Figma 75): its name at Title 2 with its band trailing in the band's
    /// colour, a 4 pt meter of its points, and its summary in one Callout line. The band is read
    /// from the points; none shows without a maximum.
    private func part(_ label: String, earned: Double?, maximum: Double?, summary: String) -> some View {
        let score = earned.flatMap { earned in maximum.flatMap { $0 > 0 ? Int((min(max(earned, 0), $0) / $0 * 100).rounded()) : nil } }
        let tone = score.map { Self.color(ResumeReview.tone($0)) } ?? Color.muted
        return VStack(alignment: .leading, spacing: Space.tight) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Space.snug) {
                    Text(verbatim: label).textStyle(.title).foregroundStyle(.inkStrong)
                    Spacer(minLength: Space.tight)
                    if let score { Text(verbatim: ResumeReview.band(score)).textStyle(.calloutMedium).fontWeight(.semibold).foregroundStyle(tone) }
                }
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text(verbatim: label).textStyle(.title).foregroundStyle(.inkStrong)
                    if let score { Text(verbatim: ResumeReview.band(score)).textStyle(.calloutMedium).fontWeight(.semibold).foregroundStyle(tone) }
                }
            }
            if let score {
                ProgressView(value: Double(score), total: 100)
                    .progressViewStyle(MeterStyle(height: 4, fill: tone))
                    .accessibilityHidden(true)
            }
            if !summary.isEmpty {
                Text(verbatim: summary).textStyle(.callout).foregroundStyle(.muted)
            }
        }
        .padding(.vertical, Space.tight)
        .accessibilityElement(children: .combine)
    }

    // MARK: Guidance

    /// The web's guidance, word for word (bold as on the web).
    static let guidance: [(title: String, lines: [String])] = [
        ("Make your contribution clear", [
            "**Action + work + purpose or result.** Say exactly what you did, how you did it, and why it mattered. Separate your contribution from the team’s work.",
        ]),
        ("Choose an accurate action verb", [
            "**Analysis:** Analyzed, modeled, evaluated, researched.",
            "**Deliverables:** Built, developed, prepared, implemented.",
            "**Communication:** Presented, translated.",
            "**Leadership, when supported:** Led, managed, executed, negotiated.",
            "For supporting work, keep “supported” and specify your part.",
        ]),
        ("Make every point add something", [
            "Cut repeated phrases. If two bullets describe the same work, trim the overlap or replace one with a distinct contribution you can support. Keep useful two-line bullets; don’t pad them.",
        ]),
        ("Make the evidence count", [
            "Add verified scope, scale or outcomes where they make the work clearer. Name specific tools and methods you used. If a detail is missing, check your records; never invent a metric or expand your responsibilities.",
        ]),
        ("Check the finished page", [
            "Scan headings, dates and locations for a consistent rhythm. Check awkward line breaks and dense bullets in the preview. Prioritize relevant experience while keeping every claim accurate.",
        ]),
        ("Make it easy to reach you", [
            "Keep contact details together beneath your name. Use a professional email and a current **LinkedIn or portfolio link** that adds relevant evidence of your work. City and region are usually enough for location.",
        ]),
    ]

    @ViewBuilder private var guidance: some View {
        ForEach(Self.guidance, id: \.title) { tip in
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    cardTitle(tip.title)
                    ForEach(tip.lines, id: \.self) { line in
                        Text((try? AttributedString(markdown: line)) ?? AttributedString(line))
                            .foregroundStyle(.ink)
                    }
                }
                .padding(.vertical, 6)
            }
            .listRowBackground(Color.card)
        }
    }

    // MARK: Consistency (renderConsistency)

    /// `consistencyFindingMarkup`'s titles.
    static let consistencyTitles = [
        "location-format": "State-name styles differ",
        "date-range-separator": "Date separators differ",
        "horizontal-whitespace": "Extra spacing",
        "mixed-month-style": "Month styles differ",
        "mixed-bullet-terminal-punctuation": "Bullet punctuation differs",
        "presentation": "Presentation differs",
    ]

    static func isSafe(_ finding: JSONValue) -> Bool { finding["safeToAutoFix"]?.flagValue == true && finding["fix"]?.fields != nil }

    /// `#consistency-summary`.
    static func consistencySummary(_ analysis: JSONValue) -> String {
        let findings = analysis["consistency"]?["findings"]?.items ?? []
        let safe = findings.filter(isSafe).count
        let summary = findings.isEmpty ? "No differences found in the checks below."
            : "\(findings.count) difference\(findings.count == 1 ? "" : "s") to review\(safe > 0 ? " · \(safe) ready to apply" : "")"
        return summary + (analysis["audit"]?.text("sourceComparison") == "unavailable" ? " Original file comparison unavailable in this session." : "")
    }

    @ViewBuilder private func consistency(_ resume: JSONValue) -> some View {
        let findings = review.analysis?["consistency"]?["findings"]?.items ?? []
        let safe = findings.filter(Self.isSafe)
        Section {
            cardTitle("Across your resume")
            if Self.isDocument(resume) {
                Text("Full-document consistency has not been checked.").foregroundStyle(.cardBody)
            } else if let error = review.analysisError {
                Text("Couldn’t check consistency. \(error)").foregroundStyle(.weak)
                Button("Try again", action: onCheckAgain)
            } else if let analysis = review.analysis, analysis["consistency"] != nil {
                Text(Self.consistencySummary(analysis)).foregroundStyle(.cardBody)
                if !safe.isEmpty {
                    Button { apply(safe) } label: {
                        Text("Apply all (\(safe.count))").frame(maxWidth: .infinity)
                    }
                    .pillButton(.secondary)
                }
            } else {
                Text("Checking consistency…").foregroundStyle(.cardBody)
            }
            if !Self.isDocument(resume) {
                DisclosureGroup("What’s checked") {
                    ForEach(Self.consistencyCoverage, id: \.self) { Text($0).font(Self.secondary).foregroundStyle(.cardBody) }
                }
            }
        }
        .listRowBackground(Color.card)
        if review.analysisError == nil, !Self.isDocument(resume) {
            ForEach(Array(findings.enumerated()), id: \.offset) { _, finding in
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(Self.consistencyTitles[finding.text("rule")] ?? finding.text("message"))
                            .font(.inter(.semibold, size: 17, relativeTo: .body))
                        if let node = ResumeTree.node(resume, finding.text("nodeId")) {
                            Text(ResumeNodes.label(node)).font(Self.secondary).foregroundStyle(.muted)
                        }
                        if Self.isSafe(finding) {
                            labeled("Current", finding["fix"]?["expectedValue"]?.textValue)
                            labeled("Suggested", finding["fix"]?["value"]?.textValue)
                        }
                        ForEach(Array((finding["differences"]?.items ?? []).compactMap(\.textValue).enumerated()), id: \.offset) { _, difference in
                            Text(difference).font(Self.secondary)
                        }
                        if !finding.text("message").isEmpty { Text(finding.text("message")).foregroundStyle(.cardBody) }
                    }
                    .padding(.vertical, 4)
                    Flow(spacing: 8, rowSpacing: 8) {
                        if Self.isSafe(finding) {
                            Button("Apply change") { apply([finding]) }
                                .pillButton(.secondary)
                        }
                        if ResumeTree.node(resume, finding.text("nodeId")) != nil {
                            Button(Self.isSafe(finding) ? "Go to field" : "Review field") { editing = finding.text("nodeId") }
                                .pillButton(.quiet)
                        }
                    }
                }
                .listRowBackground(Color.card)
            }
        }
    }

    private func apply(_ findings: [JSONValue]) {
        do { try library.applyConsistency(findings) } catch { report(error.localizedDescription) }
    }

    /// The web's "What’s checked".
    static let consistencyCoverage = [
        "Equivalent headings, roles, dates, locations and bullets are compared for font, size, line height and letter spacing. Sections, entries and bullets are compared for margins, spacing and indentation; bullet alignment is also checked.",
        "Page margins use one shared document setting. A single page has no other page to compare; left and right margins do not have to match.",
        "Text checks cover state-name styles, date separators, month styles, extra spaces and bullet punctuation. Inline emphasis and differences between types of content are allowed.",
        "These checks are not exhaustive. Uncertain differences require your review.",
    ]

    // MARK: Skill match

    @ViewBuilder private func skillMatch(_ resume: JSONValue, aiOn: Bool, generation: Int) -> some View {
        let limits = library.engine?.limits ?? ResumeLimits()
        // The match's own measure, as the header shows the score: its band, then the counts.
        Section {
            let value = Self.shown(review, resume, kind: .job)
            VStack(alignment: .leading, spacing: Space.tight) {
                measure("Skill match", value)
                Text(Self.caption(review, resume, kind: .job, aiOn: aiOn, generation: generation))
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
            }
            .padding(.vertical, Space.tight)
            .accessibilityElement(children: .combine)
        }
        .listRowBackground(Color.card)
        Section {
            Text("Skill match compares a job description with your resume wording. Your resume stays unchanged.")
                .foregroundStyle(.cardBody)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
        Section {
            ResumeTargetField(field: "role", label: "Target role", placeholder: "Investment Banking Summer Analyst", maximum: limits.maxFieldChars)
            ResumeTargetField(field: "company", label: "Target company", placeholder: "Company name", maximum: limits.maxFieldChars)
            ResumeTargetField(field: "jobText", label: "Job description", placeholder: "Paste the full job description", maximum: limits.maxJobTextChars, multiline: true)
        }
        .listRowBackground(Color.card)
        if let error = review.matchError {
            Section {
                Text("Couldn’t check the match. \(error)").foregroundStyle(.weak)
            }
            .listRowBackground(Color.card)
        } else if let match = review.match, !Self.jobText(resume).isEmpty {
            if !match.text("explanation").isEmpty {
                Section {
                    Text(match.text("explanation")).foregroundStyle(.cardBody)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
            }
            keywords("Missing keywords", note: "Job terms this resume never uses. Add one only where it is true.", match["missingKeywords"])
            keywords("In your base resume, not this copy", note: "Tailoring left these out. Add back any that fit this job.", match["baseKeywords"])
            Section {
                cardTitle("Requirements")
                ForEach(Array(Self.ranked(match["requirements"]?.items ?? []).enumerated()), id: \.offset) { _, requirement in
                    let evidence = (requirement["evidence"]?.items ?? []).filter { ResumeTree.node(resume, $0.text("nodeId")) != nil }
                    VStack(alignment: .leading, spacing: 4) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(requirement.text("text"))
                            Text(Self.requirementMeta(requirement))
                                .font(Self.secondary)
                                .foregroundStyle(Self.requirementColor(requirement.text("status")))
                        }
                        .accessibilityElement(children: .combine)
                        // `jobMatchMarkup`'s "Where it appears": each place opens its field.
                        if !evidence.isEmpty {
                            DisclosureGroup("Where it appears (\(evidence.count))") {
                                ForEach(Array(evidence.enumerated()), id: \.offset) { _, item in
                                    Button { editing = item.text("nodeId") } label: {
                                        Text(item.text("text"))
                                            .font(Self.secondary)
                                            .multilineTextAlignment(.leading)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .pillButton(.quiet)
                                }
                            }
                            .font(Self.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .listRowBackground(Color.card)
        }
    }

    /// The requirement's status in its tone: the words come first, the colour adds to them.
    static func requirementColor(_ status: String) -> Color {
        switch status {
        case "missing": .weak
        case "matched": .meter
        default: .muted
        }
    }

    @ViewBuilder private func keywords(_ title: String, note: String, _ value: JSONValue?) -> some View {
        let words = value?.items?.compactMap(\.textValue) ?? []
        if !words.isEmpty {
            Section {
                cardTitle(title)
                VStack(alignment: .leading, spacing: 10) {
                    Text(note).font(Self.secondary).foregroundStyle(.cardBody)
                    Flow(spacing: 8, rowSpacing: 8) {
                        ForEach(words, id: \.self) { word in
                            Text(word)
                                .font(Self.secondary)
                                .foregroundStyle(.ink)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(.row, in: Capsule())
                        }
                    }
                }
                .padding(.vertical, 6)
            }
            .listRowBackground(Color.card)
        }
    }

    /// `jobMatchMarkup`'s order: required gaps first, then missing, partial, matched.
    static func ranked(_ requirements: [JSONValue]) -> [JSONValue] {
        let order = ["missing", "partial", "matched", "unsupported"]
        func rank(_ item: JSONValue) -> Int {
            let importance = item.text("importance") == "required" ? 0 : item.text("importance") == "preferred" ? 10 : 20
            return importance + (order.firstIndex(of: item.text("status")) ?? -1)
        }
        return requirements.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
    }

    /// The requirement's status line ("Missing · Required · Matched as “DCF”").
    static func requirementMeta(_ requirement: JSONValue) -> String {
        let labels = ["missing": "Missing", "partial": "Partial", "matched": "Matched", "unsupported": "Not scored"]
        let importance = ["required": "Required", "preferred": "Preferred"][requirement.text("importance")]
        let notes = [
            importance,
            requirement.text("matchedAs").isEmpty ? nil : "Matched as “\(requirement.text("matchedAs"))”",
            requirement.text("status") == "partial" && requirement.text("evidenceLocation") == "skills" ? "Listed in Skills only" : nil,
        ].compactMap { $0 }
        return ([labels[requirement.text("status")] ?? requirement.text("status")] + notes).joined(separator: " · ")
    }

    // MARK: Footer

    @ViewBuilder private func footer(_ resume: JSONValue) -> some View {
        Section {
            DisclosureGroup("About these assessments") {
                ForEach(Self.about, id: \.self) { paragraph in
                    Text(paragraph).font(Self.secondary).foregroundStyle(.cardBody)
                }
            }
        }
        .listRowBackground(Color.card)
        // `renderReviewFlags`: what the import wasn't sure of. Review import compares with the
        // original file, which the app doesn't keep.
        let flags = resume["reviewFlags"]?.items ?? []
        if !flags.isEmpty {
            Section {
                DisclosureGroup("Import details · \(flags.count) to review") {
                    ForEach(flags, id: \.nodeID) { flag in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(flag.text("message")).font(Self.secondary)
                            Button("Mark reviewed") {
                                do { try library.clearReviewFlag(flag.nodeID) } catch { report(error.localizedDescription) }
                            }
                            .pillButton(.quiet)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .listRowBackground(Color.card)
        }
        Section {
            Button(action: onCheckAgain) {
                Text("Check again").frame(maxWidth: .infinity)
            }
            .pillButton(.secondary)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
    }

    /// The web's "About these assessments".
    static let about = [
        "The resume score needs no AI. Four parts come from exporting your resume to PDF and reading it back with this app’s resume parser: contact details, section headings, roles, schools and dates, and readable text. Each field it reads differently from what you wrote is listed with the likely cause; usually the file’s layout, not you. Keywords count the hard skills an applicant tracking system searches for: your saved job’s, or the core skills for your field. The last part is content checks against Wall Street Prep conventions.",
        "Wall Street Prep conventions include a LinkedIn profile, at most five main bullets per role, dated leadership activities and clear deal attribution. Bullet-end length is advice and costs no points. Never invent details or add filler to satisfy a check.",
        "Skill match compares your resume wording with the job description you paste. Required items count three times as much as others, and a partial match counts half. A skill named only in your Skills section counts as partial.",
        "The AI assessment, under AI content & layout, reviews your writing, evidence and finished page. It is separate from the resume score and never replaces it.",
        "This app’s parser is not an employer’s applicant tracking system; real systems differ. No score predicts hiring success.",
    ]
}

/// One status group of checks, open as the web opens it: its dot, label and count, then each
/// check as its own disclosure, indented under it (`checklistRowMarkup`).
private struct ResumeCheckGroup: View {
    let status: String
    let label: String
    let rows: [JSONValue]
    let resume: JSONValue
    /// The buttons of a flagged item and the rule it came from (`issueAction`).
    let actions: (JSONValue, String?) -> AnyView
    @State private var open: Bool

    init(status: String, label: String, rows: [JSONValue], resume: JSONValue, startsOpen: Bool,
         actions: @escaping (JSONValue, String?) -> AnyView) {
        self.status = status
        self.label = label
        self.rows = rows
        self.resume = resume
        self.actions = actions
        _open = State(initialValue: startsOpen)
    }

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, check in
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(Self.pointCopy(check))
                            .font(.inter(.medium, size: 15, relativeTo: .subheadline))
                            .foregroundStyle(.muted)
                        if !check.text("message").isEmpty { Text(check.text("message")) }
                        if !check.text("suggestion").isEmpty, check.text("suggestion") != check.text("message") {
                            Text(check.text("suggestion")).foregroundStyle(.cardBody)
                        }
                        let units = check["units"]?.items ?? []
                        if units.isEmpty { evidence(check) }
                        actions(check, check.text("ruleId"))
                        if !units.isEmpty {
                            DisclosureGroup("\(Self.unitsTitle(check)) (\(units.count))") {
                                ForEach(Array(units.enumerated()), id: \.offset) { _, unit in self.unit(unit) }
                            }
                        }
                    }
                    .font(ResumeReviewView.secondary)
                    .padding(.vertical, 4)
                } label: {
                    VStack(alignment: .leading, spacing: Space.hair) {
                        Text(check.text("title"))
                            .textStyle(.body)
                            .foregroundStyle(.ink)
                        Text(Self.statusLabel(check.text("status")))
                            .textStyle(.callout)
                            .foregroundStyle(Self.tone(check.text("status")))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, Space.hair)
                }
                .padding(.leading, 18)
            }
        } label: {
            HStack(spacing: 10) {
                // A filled dot, or a ring for Not applicable; the label names the status.
                Circle()
                    .strokeBorder(Self.tone(status), lineWidth: status == "not-applicable" ? 1.5 : 5)
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
                Text(verbatim: label).textStyle(.title).foregroundStyle(.inkStrong)
                Spacer(minLength: 8)
                Text(verbatim: "\(rows.count)").textStyle(.callout).monospacedDigit().foregroundStyle(.muted)
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .combine)
        }
    }

    /// The quotes a check was judged on (`checklistEvidenceMarkup`).
    @ViewBuilder private func evidence(_ item: JSONValue) -> some View {
        ForEach(Array((item["evidence"]?.items ?? []).compactMap { $0["quote"]?.textValue }.enumerated()), id: \.offset) { _, quote in
            Text(quote.isEmpty ? "No value entered" : "“\(quote)”")
                .foregroundStyle(.cardBody)
        }
    }

    /// `checklistUnitMarkup`: one field or bullet a check judged.
    private func unit(_ unit: JSONValue) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            let name = unit.text("nodeId").isEmpty ? "" : " · \(ResumeCoach.name(unit.text("nodeId"), in: resume))"
            Text("\(Text(verbatim: Self.statusLabel(unit.text("status"))).fontWeight(.semibold))\(Text(verbatim: name))")
            if !unit.text("message").isEmpty { Text(unit.text("message")) }
            if !unit.text("suggestion").isEmpty, unit.text("suggestion") != unit.text("message") {
                Text(unit.text("suggestion")).foregroundStyle(.cardBody)
            }
            evidence(unit)
            actions(Self.withField(unit), nil)
        }
        .padding(.vertical, 4)
    }

    /// `{ ...unit, field: unit.field || "text" }`.
    static func withField(_ unit: JSONValue) -> JSONValue {
        var issue = unit
        if unit.text("field").isEmpty { issue["field"] = .string("text") }
        return issue
    }

    static func statusLabel(_ status: String) -> String {
        ResumeReviewView.statuses.first { $0.id == status }?.label ?? "Not checked"
    }

    /// The units disclosure's title.
    static func unitsTitle(_ check: JSONValue) -> String {
        check.text("evaluator") == "ai" ? check.text("category") == "content" ? "Section checks" : "Bullet checks" : "Affected fields"
    }

    static func tone(_ status: String) -> Color {
        switch status {
        case "needs-work": .weak
        case "needs-review": .shaky
        case "pass": .progress
        default: .muted
        }
    }

    /// `checklistRowMarkup`'s points line, in words: whether it lowers the score, not by how many
    /// points (results are bands, never numbers).
    static func pointCopy(_ check: JSONValue) -> String {
        let effect = check["pointEffect"].flatMap(ResumeReview.number) ?? 0
        if check["scored"]?.flagValue == true { return effect < 0 ? "Lowers your Resume score" : "Counts toward your Resume score" }
        return check.text("evaluator") == "heuristic" ? "Advice · doesn’t change your score" : "Unscored"
    }
}

/// A target field (role, company, job description) under its label, typed in place as the bullet
/// rows are.
private struct ResumeTargetField: View {
    let field: String
    let label: String
    let placeholder: String
    let maximum: Int
    let multiline: Bool

    @State private var library = ResumeLibrary.shared
    @State private var text = ""
    @FocusState private var focused: Bool
    @Environment(\.resumeReport) private var report

    init(field: String, label: String, placeholder: String, maximum: Int, multiline: Bool = false) {
        self.field = field
        self.label = label
        self.placeholder = placeholder
        self.maximum = maximum
        self.multiline = multiline
    }

    private var stored: String { library.current?["target"]?.text(field) ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.inter(.medium, size: 15, relativeTo: .subheadline))
                .foregroundStyle(.muted)
                .accessibilityHidden(true)
            // Vertical either way, so a long role or company wraps instead of scrolling sideways.
            TextField(label, text: $text, prompt: Text(placeholder), axis: .vertical)
                .lineLimit(multiline ? 4...12 : 1...3)
                .focused($focused)
        }
        .padding(.vertical, 4)
        .onAppear { text = stored }
        .onChange(of: text) { _, typed in
            guard typed != stored else { return }
            do { try library.setTarget(field, ResumeRules.clamped(typed, maximum: maximum)) } catch { report(error.localizedDescription) }
            if stored != typed { text = stored }
        }
        .onChange(of: stored) { _, value in if value != text { text = value } }
        .onChange(of: focused) { _, focused in if !focused { library.endTextEdit() } }
    }
}

/// Edit field and Go to field: the editor of the item holding a field, in a sheet (the section for
/// a section or the contact details, else the item, which lists its bullets).
struct ResumeFieldSheet: View {
    let nodeID: String
    /// The editor's checks, for the page's flagged fields.
    let review: ResumeReview?

    @State private var library = ResumeLibrary.shared
    /// The sheet covers the editor's toast and Rewrite with AI sheet, so it carries its own.
    @State private var toast: ResumeToastMessage?
    @State private var rewriting: String?
    @Environment(\.dismiss) private var dismiss
    /// What the sheet's pages call back with (EnvAction).
    @State private var reportBox = ActionBox<String>()
    @State private var rewriteBox = ActionBox<String>()

    init(nodeID: String, review: ResumeReview? = nil) {
        self.nodeID = nodeID
        self.review = review
    }

    /// The top-level section holding `id`, and the item under it that holds `id` (nil for the section itself).
    static func target(_ resume: JSONValue, _ id: String) -> (section: String, entry: String?)? {
        func holds(_ value: JSONValue, _ id: String) -> Bool {
            if value.nodeID == id, value.fields != nil { return true }
            switch value {
            case .array(let items): return items.contains { holds($0, id) }
            case .object(let fields): return fields.values.contains { holds($0, id) }
            default: return false
            }
        }
        for section in resume["sections"]?.items ?? [] {
            if section.nodeID == id { return (section.nodeID, nil) }
            guard let entry = (section["entries"]?.items ?? []).first(where: { holds($0, id) }) else { continue }
            return (section.nodeID, section.nodeType == "personal" ? nil : entry.nodeID)
        }
        return nil
    }

    var body: some View {
        // Bindings only, as in ResumeEditorView (no cycle through the box).
        let (toastNow, rewritingNow) = ($toast, $rewriting)
        reportBox.run = { toastNow.wrappedValue = ResumeToastMessage(text: $0) }
        rewriteBox.run = { rewritingNow.wrappedValue = $0 }
        return NavigationStack {
            SwiftUI.Group {
                if let resume = library.current, let target = Self.target(resume, nodeID) {
                    if let entry = target.entry {
                        ResumeEntryView(entryID: entry, review: review)
                    } else {
                        ResumeSectionView(sectionID: target.section, review: review)
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        library.endTextEdit()
                        dismiss()
                    }
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .environment(\.resumeReport, EnvAction(reportBox))
        .environment(\.resumeRewrite, EnvAction(rewriteBox))
        .sheet(item: Binding(get: { rewriting.map(RewriteTarget.init) }, set: { rewriting = $0?.id })) { target in
            ResumeRewriteSheet(nodeID: target.id) { message in
                toast = ResumeToastMessage(text: message, action: .init(label: "Undo") {
                    do { try library.undo(); toast = ResumeToastMessage(text: "Change undone.") } catch { toast = ResumeToastMessage(text: error.localizedDescription) }
                })
            }
            .presentationDetents([.large])
        }
        .resumeToast($toast)
        .presentationDetents([.large])
    }
}

/// The score's ring (the web's `score-ring`): a Tab Tint track and the score's share of it in the
/// band's tone, drawn in from the top, filling to a new score. Empty while there's no score.
struct ResumeScoreRing: View {
    let score: Int?
    let tone: Color
    /// The score's own glyph at the centre: the checklist, or the job.
    let icon: String
    var lineWidth: CGFloat = 7
    var iconSize: CGFloat = 24

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let width = lineWidth
        ZStack {
            Circle().stroke(Color.tab, lineWidth: width)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(score ?? 0, 0), 100)) / 100)
                .stroke(tone, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(icon: icon)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(score == nil ? Color.iconMuted : tone)
        }
        .padding(width / 2)
        // Fills to a new score; with Reduce Motion it is simply there.
        .animation(reduceMotion ? nil : Motion.grow, value: score)
        .accessibilityHidden(true)
    }
}
