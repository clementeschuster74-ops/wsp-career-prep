import SwiftUI

// resume-builder/app/app.js's Review tab (`renderScoreHeader`, `renderAnalysis`, `renderConsistency`,
// `renderJobMatch`, index.html:335-410; wsp-ats-score.mjs), as the design prototype's "Review
// rethought" (design/notes/improvements-resume.md; clemente 2026-10-16: "way too compact, the small
// text… really rethink this"). The web's words and the engine's data, in cards at iOS sizes: body
// 17, secondary 15, card titles 20. Nothing is clipped at first load; the page scrolls.
//
// - Score card: Resume score | Skill match as a segmented Picker; the score as a plain "82 of 100"
//   (52 pt) with an 8 pt meter in its tone and the web's caption, with no ring (clemente: "I do not
//   like the 100"). The meter is hidden from VoiceOver: the number and the caption say it all, as
//   the web's ring is aria-hidden. Then the Checklist view and "Judged as" as menu Picker rows.
// - AI card: Assess resume with AI with its help line, then Fix resume with AI, which sends the
//   web's fix prompt to Coach and applies the changes it may (AI on); else the web's AI-off note.
// - Analysis | Guidance | Consistency as a segmented Picker. Analysis: what to fix (content checks,
//   each status group with its dot and count), where the points come from (each part with its
//   meter), then what an ATS reads from the PDF. Guidance: the web's six tips, one card each.
//   Consistency: the engine's findings with Apply change and Apply all.
// - Skill match: the target fields in one card, the explanation, missing keywords as capsules, and
//   the requirements with their status in its tone (words first).
// - About these assessments, then Check again.
//
// Custom view: the status dot of a check group (a circle in the status's tone, hollow for Not
// applicable), since SwiftUI has no status mark; the group's label names the status.
//
// Not built yet (Apple/FEATURES.md RB-38): the checks' Edit field and Go to field buttons, Import
// details, and the web's page-presentation consistency findings (read from the web's rendered
// preview, which the app doesn't have).

struct ResumeReviewView: View {
    let review: ResumeReview
    @Binding var kind: Kind
    let coach: ResumeCoach
    let onCheckAgain: () -> Void
    let onFix: () -> Void

    @State private var library = ResumeLibrary.shared
    @State private var source: Source = .checks
    @State private var detail: Detail = .analysis
    @Environment(\.resumeReport) private var report

    init(review: ResumeReview, kind: Binding<Kind>, coach: ResumeCoach,
         onCheckAgain: @escaping () -> Void, onFix: @escaping () -> Void) {
        self.review = review
        _kind = kind
        self.coach = coach
        self.onCheckAgain = onCheckAgain
        self.onFix = onFix
    }

    enum Kind: Hashable { case resume, job }
    /// The web's Checklist view: Format & structure, or AI content & layout.
    enum Source: Hashable { case checks, ai }
    enum Detail: Hashable { case analysis, guidance, consistency }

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

    static let bodyFont = Font.inter(.regular, size: 17, relativeTo: .body)
    static let secondary = Font.inter(.regular, size: 15, relativeTo: .subheadline)
    static let titleFont = Font.inter(.semibold, size: 20, relativeTo: .title3)

    var body: some View {
        let resume = library.current ?? .null
        let aiOn = library.engine?.aiConfigured == true
        let generation = library.generation
        Form {
            scoreCard(resume, aiOn: aiOn, generation: generation)
            switch kind {
            case .resume:
                aiCard(resume, aiOn: aiOn, generation: generation)
                Section {
                    Picker("Review details", selection: $detail) {
                        Text("Analysis").tag(Detail.analysis)
                        Text("Guidance").tag(Detail.guidance)
                        Text("Consistency").tag(Detail.consistency)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                switch detail {
                case .analysis: analysis(resume, aiOn: aiOn, generation: generation)
                case .guidance: guidance
                case .consistency: consistency(resume)
                }
            case .job:
                skillMatch(resume)
            }
            footer
        }
        .font(Self.bodyFont)
        .scrollContentBackground(.hidden)
        .background(.page)
    }

    private func cardTitle(_ text: String) -> some View {
        Text(text)
            .font(Self.titleFont)
            .foregroundStyle(.inkStrong)
            .textCase(nil)
    }

    // MARK: Score card

    @ViewBuilder private func scoreCard(_ resume: JSONValue, aiOn: Bool, generation: Int) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Score", selection: $kind) {
                    Text("Resume score").tag(Kind.resume)
                    Text("Skill match").tag(Kind.job)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                figure(resume, aiOn: aiOn, generation: generation)
            }
            .padding(.vertical, 8)
            if kind == .resume {
                Picker("Checklist", selection: $source) {
                    Text("Format & structure").tag(Source.checks)
                    Text("AI content & layout").tag(Source.ai)
                }
                .pickerStyle(.menu)
                .frame(minHeight: 52)
                if aiOn {
                    Picker("Judged as", selection: Binding(
                        get: { resume["target"]?.text("field").isEmpty == false ? resume["target"]?.text("field") ?? "finance" : "finance" },
                        set: { value in
                            do { try library.setTarget("field", value) } catch { report(error.localizedDescription) }
                        }
                    )) {
                        ForEach(ResumeRules.resumeFields, id: \.id) { Text($0.label).tag($0.id) }
                    }
                    .pickerStyle(.menu)
                    .frame(minHeight: 52)
                }
            }
        }
        .listRowBackground(Color.card)
    }

    @ViewBuilder private func figure(_ resume: JSONValue, aiOn: Bool, generation: Int) -> some View {
        let value = Self.shown(review, resume, kind: kind, aiOn: aiOn)
        VStack(alignment: .leading, spacing: 10) {
            if let value {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: "\(value)")
                        .font(.inter(.semibold, size: 52, relativeTo: .largeTitle))
                        .monospacedDigit()
                        .foregroundStyle(.inkStrong)
                    Text("of 100")
                        .font(.inter(.medium, size: 17, relativeTo: .body))
                        .foregroundStyle(.muted)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(kind == .resume ? "Resume score" : "Skill match") \(value) of 100")
                ProgressView(value: Double(value), total: 100)
                    .progressViewStyle(MeterStyle(height: 8, fill: Self.color(ResumeReview.tone(value))))
                    .accessibilityHidden(true)
            } else if kind == .job, Self.jobText(resume).isEmpty {
                cardTitle("Add a job description")
            }
            Text(Self.caption(review, resume, kind: kind, aiOn: aiOn, generation: generation, source: source))
                .font(Self.secondary)
                .foregroundStyle(.cardBody)
        }
    }

    static func color(_ tone: ResumeReview.Tone) -> Color {
        switch tone {
        case .good: .meter
        case .okay: .shaky
        case .poor: .weak
        }
    }

    /// The figure for the picked score: none when not scored, failed, or (Skill match) without a
    /// job description.
    static func shown(_ review: ResumeReview, _ resume: JSONValue, kind: Kind, aiOn: Bool) -> Int? {
        switch kind {
        case .resume:
            ResumeReview.notScored(resume) != nil || review.analysisError != nil ? nil : review.score(aiOn: aiOn)
        case .job:
            jobText(resume).isEmpty ? nil : review.matchScore
        }
    }

    static func jobText(_ resume: JSONValue) -> String {
        resume["target"]?.text("jobText").trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    /// `#review-score-caption`.
    static func caption(_ review: ResumeReview, _ resume: JSONValue, kind: Kind, aiOn: Bool, generation: Int, source: Source = .checks) -> String {
        if kind == .job {
            if jobText(resume).isEmpty { return "Paste a job description below to see your skill match." }
            if review.matchError != nil { return "Couldn’t check the match." }
            guard let match = review.match else { return "Checking the job description…" }
            return matchCounts(match)
        }
        if let reason = ResumeReview.notScored(resume) { return reason }
        if let error = review.analysisError { return "Couldn’t check your resume. \(error)" }
        let score = review.score(aiOn: aiOn)
        if review.analyzed != generation { return review.analysis == nil ? "Checking your resume…" : "Updating after your edit…" }
        if source == .ai {
            guard review.currentGrade(generation: generation) != nil else { return "No current AI assessment" }
            return review.aiScore(generation: generation).map { "AI assessment \($0) of 100" } ?? "AI review needs your input · no complete AI score"
        }
        if !aiOn { return score == nil ? "Score unavailable. Check again." : "Quick check of format and wording rules. AI review is off." }
        if let error = review.qualityError { return "Couldn’t review quality. \(error)" }
        if review.reviewed != generation { return score == nil ? "Reviewing quality…" : "Updating after your edit…" }
        return score == nil ? "Score unavailable. Check again." : "Quality, spelling and how cleanly an ATS reads your PDF"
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
    static func spoken(_ review: ResumeReview, _ resume: JSONValue, aiOn: Bool, generation: Int) -> String {
        let reason = ResumeReview.notScored(resume)
        let score = reason != nil || review.analysisError != nil ? nil : review.score(aiOn: aiOn)
        let match = jobText(resume).isEmpty ? nil : review.matchScore
        let updating = score != nil && review.updating(generation: generation, aiOn: aiOn)
        let base = reason.map { "Resume score not scored. \($0)" } ?? (score.map { "Resume score \($0) of 100" } ?? "Resume score unavailable")
        return base.replacingOccurrences(of: ".", with: "", options: .anchored.union(.backwards))
            + (match.map { ", skill match \($0) of 100" } ?? "") + (updating ? ", updating" : "")
    }

    // MARK: AI card (syncReviewAssessmentControl)

    @ViewBuilder private func aiCard(_ resume: JSONValue, aiOn: Bool, generation: Int) -> some View {
        Section {
            if aiOn {
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        Task { if await review.assess(resume) { source = .ai } }
                    } label: {
                        // Every label held in place, so the button keeps its height when it changes.
                        ZStack {
                            ForEach(Self.assessLabels, id: \.self) { Text($0).hidden() }
                            Text(review.assessing ? "Assessing…" : review.assessError != nil ? "Retry assessment"
                                : review.currentGrade(generation: generation) != nil ? "Assess again" : "Assess resume with AI")
                        }
                        .font(.inter(.medium, size: 17, relativeTo: .body))
                        .frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .pillButton(.primary)
                    .disabled(review.assessing)
                    // The longer fixed line held in place, so the card keeps its height while it works.
                    ZStack(alignment: .topLeading) {
                        Text(Self.assessWorking).hidden()
                        Text(review.assessing ? Self.assessWorking : review.assessError ?? "Reviews your writing and finished page without editing the resume.")
                            .foregroundStyle(review.assessError != nil && !review.assessing ? Color.weak : Color.cardBody)
                    }
                    .font(Self.secondary)
                    fixButton(resume)
                }
                .padding(.vertical, 6)
            } else {
                Text("\(ResumeGateway.aiOff) The checks below still work; fix flagged items in the editor.")
                    .font(Self.secondary)
                    .foregroundStyle(.cardBody)
            }
        }
        .listRowBackground(Color.card)
    }

    /// `#review-with-ai` (`syncReviewFixControl`): disabled with the web's reason when it can't run.
    @ViewBuilder private func fixButton(_ resume: JSONValue) -> some View {
        let reason: String? = resume["documentRef"] != nil ? "Use Coach in the document editor for this resume."
            : coach.permission == .readOnly ? "Enable edits in Coach permissions to use AI fixes."
            : coach.busy ? "Finish the current Coach request or recording first." : nil
        Button(action: onFix) {
            Label("Fix resume with AI", icon: "web.rb-review-wand")
                .font(.inter(.medium, size: 17, relativeTo: .body))
                .frame(maxWidth: .infinity, minHeight: 50)
        }
        .pillButton(.secondary)
        .disabled(reason != nil)
        .accessibilityHint(reason ?? "Undo anytime.")
        .padding(.top, 4)
        if let reason {
            Text(reason)
                .font(Self.secondary)
                .foregroundStyle(.cardBody)
        }
    }

    /// `#review-assess`'s labels.
    static let assessLabels = ["Assess resume with AI", "Assessing…", "Retry assessment", "Assess again"]

    static let assessWorking = "Checking every visible section and bullet. You can keep reviewing the page."

    // MARK: Analysis

    @ViewBuilder private func analysis(_ resume: JSONValue, aiOn: Bool, generation: Int) -> some View {
        let current = review.analysis != nil && review.analyzed == generation
        if review.analysisError != nil {
            EmptyView()
        } else if source == .ai {
            if current, let grade = review.currentGrade(generation: generation) {
                checksSection(grade["checks"]?.items ?? [], title: nil)
            } else {
                Section {
                    Text(aiOn ? "Use Assess resume with AI above to check the current writing, evidence and layout. A score appears only after every required check is complete."
                        : "\(ResumeGateway.aiOff) Format & structure checks still work.")
                        .foregroundStyle(.cardBody)
                } header: {
                    cardTitle("Review the finished page")
                }
                .listRowBackground(Color.card)
            }
        } else if let analysis = review.analysis, current {
            checksSection(analysis["checks"]?.items ?? [], title: "Content checks")
            if ResumeReview.notScored(resume) == nil {
                if aiOn, review.reviewed == generation, let quality = review.quality { qualitySections(quality, resume) }
                if let ats = analysis["ats"] {
                    scoreParts(ats)
                    atsSection(ats)
                }
            }
        } else {
            Section {
                Text("The updated checklist will appear here.")
                    .foregroundStyle(.cardBody)
            } header: {
                cardTitle("Checking your resume…")
            }
            .listRowBackground(Color.card)
        }
    }

    @ViewBuilder private func checksSection(_ checks: [JSONValue], title: String?) -> some View {
        let valid = checks.filter { check in Self.statuses.contains { $0.id == check.text("status") } && check["title"]?.textValue != nil }
        Section {
            if valid.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Checklist unavailable").font(.inter(.semibold, size: 17, relativeTo: .body))
                    Text("Check again to load the current checklist.").font(Self.secondary).foregroundStyle(.cardBody)
                }
            }
            ForEach(Self.statuses, id: \.id) { status in
                let rows = Self.sorted(valid.filter { $0.text("status") == status.id })
                if !rows.isEmpty {
                    ResumeCheckGroup(status: status.id, label: status.label, rows: rows,
                                     startsOpen: ["needs-work", "needs-review", "not-checked"].contains(status.id))
                }
            }
        } header: {
            if let title { cardTitle(title) }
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

    @ViewBuilder private func qualitySections(_ quality: JSONValue, _ resume: JSONValue) -> some View {
        let field = ResumeRules.resumeFields.first { $0.id == resume["target"]?.text("field") }?.label ?? "Finance"
        if let ratings = quality["ratings"] {
            Section {
                ForEach(Self.criteria.filter { ratings[$0.id] != nil }, id: \.id) { criterion in
                    part(criterion.label, value: "\(ratings[criterion.id]?["rating"]?.integerValue ?? 0) / 5",
                         summary: ratings[criterion.id]?.text("reason") ?? "", earned: nil, maximum: nil)
                }
            } header: {
                cardTitle("Quality")
            } footer: {
                Text("Rated against good \(field) resumes at your stage.").font(Self.secondary)
            }
            .listRowBackground(Color.card)
            Section {
                let typos = quality["spelling"]?.items ?? []
                if typos.isEmpty {
                    Text("No spelling mistakes found.").foregroundStyle(.cardBody)
                }
                ForEach(Array(typos.enumerated()), id: \.offset) { _, typo in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(typo.text("word")).font(.inter(.semibold, size: 17, relativeTo: .body))
                        Text("Should be “\(typo.text("correction"))”").font(Self.secondary).foregroundStyle(.cardBody)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                cardTitle("Spelling")
            }
            .listRowBackground(Color.card)
        }
    }

    /// How your score adds up: each part with its points and its own meter.
    @ViewBuilder private func scoreParts(_ ats: JSONValue) -> some View {
        Section {
            ForEach(Array((ats["components"]?.items ?? []).enumerated()), id: \.offset) { _, component in
                part(component.text("label"),
                     value: "\(Self.points(component["earned"])) / \(Self.points(component["max"]))",
                     summary: component.text("summary"),
                     earned: component["earned"].flatMap(ResumeReview.number),
                     maximum: component["max"].flatMap(ResumeReview.number))
            }
            if !ats.text("explanation").isEmpty {
                DisclosureGroup("How it’s scored") {
                    Text(ats.text("explanation")).foregroundStyle(.cardBody)
                }
            }
        } header: {
            cardTitle("How your score adds up")
        }
        .listRowBackground(Color.card)
    }

    @ViewBuilder private func atsSection(_ ats: JSONValue) -> some View {
        let fields = ats["fields"]?.items ?? []
        let misses = fields.filter { $0["ok"] == .bool(false) }
        let unchecked = fields.filter { $0["ok"] == nil || $0["ok"] == .null }
        let read = fields.filter { $0["ok"] == .bool(true) }
        if !fields.isEmpty {
            Section {
                Text(Self.atsNote(misses: misses.count, unchecked: unchecked, read: read.count, total: fields.count))
                ForEach(Array((misses + unchecked).enumerated()), id: \.offset) { _, field in atsRow(field) }
                if !read.isEmpty {
                    DisclosureGroup("Read as written (\(read.count))") {
                        ForEach(Array(read.enumerated()), id: \.offset) { _, field in atsRow(field) }
                    }
                }
            } header: {
                cardTitle("What an ATS reads from your PDF")
            }
            .listRowBackground(Color.card)
        }
    }

    static func points(_ value: JSONValue?) -> String {
        guard let number = value.flatMap(ResumeReview.number) else { return "0" }
        return number.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "en_US")))
    }

    /// `atsMarkup`'s note.
    static func atsNote(misses: Int, unchecked: [JSONValue], read: Int, total: Int) -> String {
        guard !unchecked.isEmpty else {
            return misses > 0 ? "\(misses) of \(total) fields were not read as you wrote them." : "All \(total) fields were read as you wrote them."
        }
        var parts: [String] = []
        for field in unchecked {
            let part = field.text("group") == "contact" ? "your contact details"
                : "your \(field.text("label").replacingOccurrences(of: " heading", with: "", options: [.anchored, .backwards])) section"
            if !parts.contains(part) { parts.append(part) }
        }
        let checked = misses + read
        return "We couldn’t read \(parts.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))) from the file, so \(unchecked.count == 1 ? "it wasn’t" : "these weren’t") checked."
            + (checked > 0 ? " \(read) of \(checked) checked fields were read as you wrote them." : "")
    }

    private func atsRow(_ field: JSONValue) -> some View {
        let ok = field["ok"]?.flagValue
        return VStack(alignment: .leading, spacing: 4) {
            Text(field.text("label")).font(.inter(.semibold, size: 17, relativeTo: .body))
            Text(ok == true ? "Read as written" : ok == nil ? "Not checked" : "Not read as written")
                .font(Self.secondary)
                .foregroundStyle(ok == false ? Color.weak : Color.muted)
            labeled("You wrote", field["expected"]?.textValue)
            if ok != nil { labeled("Read back", field["read"]?.textValue) }
            if !field.text("cause").isEmpty {
                Text(field.text("cause")).font(Self.secondary).foregroundStyle(.cardBody)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func labeled(_ label: String, _ value: String?) -> some View {
        let written: String? = value?.isEmpty == false ? value : nil
        return Text("\(Text(verbatim: "\(label): ").foregroundStyle(.muted))\(Text(verbatim: written ?? "Nothing").italic(written == nil))")
            .font(Self.secondary)
    }

    /// A rated or scored part: label and value, an optional meter of its points, and its summary.
    private func part(_ label: String, value: String, summary: String, earned: Double?, maximum: Double?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: label).font(.inter(.semibold, size: 17, relativeTo: .body))
                Spacer(minLength: 8)
                Text(verbatim: value).monospacedDigit().foregroundStyle(.cardBody)
            }
            if let earned, let maximum, maximum > 0 {
                ProgressView(value: min(max(earned, 0), maximum), total: maximum)
                    .progressViewStyle(MeterStyle(height: 4))
                    .accessibilityHidden(true)
            }
            if !summary.isEmpty {
                Text(verbatim: summary).font(Self.secondary).foregroundStyle(.cardBody)
            }
        }
        .padding(.vertical, 4)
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
            if let error = review.analysisError {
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
            DisclosureGroup("What’s checked") {
                ForEach(Self.consistencyCoverage, id: \.self) { Text($0).font(Self.secondary).foregroundStyle(.cardBody) }
            }
        } header: {
            cardTitle("Across your resume")
        }
        .listRowBackground(Color.card)
        if review.analysisError == nil {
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
                    if Self.isSafe(finding) {
                        Button("Apply change") { apply([finding]) }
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

    @ViewBuilder private func skillMatch(_ resume: JSONValue) -> some View {
        let limits = library.engine?.limits ?? ResumeLimits()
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
                ForEach(Array(Self.ranked(match["requirements"]?.items ?? []).enumerated()), id: \.offset) { _, requirement in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(requirement.text("text"))
                        Text(Self.requirementMeta(requirement))
                            .font(Self.secondary)
                            .foregroundStyle(Self.requirementColor(requirement.text("status")))
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }
            } header: {
                cardTitle("Requirements")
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
            } header: {
                cardTitle(title)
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

    @ViewBuilder private var footer: some View {
        Section {
            DisclosureGroup("About these assessments") {
                ForEach(Self.about, id: \.self) { paragraph in
                    Text(paragraph).font(Self.secondary).foregroundStyle(.cardBody)
                }
            }
        }
        .listRowBackground(Color.card)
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
        "The resume score needs no AI. Four parts come from exporting your resume to PDF and reading it back with this app’s resume parser: contact details, section headings, roles, schools and dates, and readable text. Each field it reads differently from what you wrote is listed with the likely cause; usually the file’s layout, not you. The fifth part is content checks against WSP conventions.",
        "WSP conventions include a LinkedIn profile, at most five main bullets per role, dated leadership activities and clear deal attribution. Bullet-end length is advice and costs no points. Never invent details or add filler to satisfy a check.",
        "Skill match compares your resume wording with the job description you paste. Required items count three times as much as others, and a partial match counts half. A skill named only in your Skills section counts as partial.",
        "The AI assessment, under AI content & layout, reviews your writing, evidence and finished page. It is separate from the resume score and never replaces it.",
        "This app’s parser is not an employer’s applicant tracking system; real systems differ. No score predicts hiring success.",
    ]
}

/// One status group of checks, open as the web opens it: its dot, label and count, then each
/// check as its own disclosure, indented under it.
private struct ResumeCheckGroup: View {
    let status: String
    let label: String
    let rows: [JSONValue]
    @State private var open: Bool

    init(status: String, label: String, rows: [JSONValue], startsOpen: Bool) {
        self.status = status
        self.label = label
        self.rows = rows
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
                        ForEach(Array((check["evidence"]?.items ?? []).compactMap { $0["quote"]?.textValue }.enumerated()), id: \.offset) { _, quote in
                            Text(quote.isEmpty ? "No value entered" : quote)
                                .italic()
                                .foregroundStyle(.cardBody)
                                .padding(.leading, 12)
                                .overlay(alignment: .leading) { Rectangle().fill(Color.cardBorder).frame(width: 2) }
                        }
                    }
                    .font(ResumeReviewView.secondary)
                    .padding(.vertical, 4)
                } label: {
                    Text(check.text("title"))
                        .font(.inter(.regular, size: 16, relativeTo: .callout))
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
                Text(verbatim: label).font(.inter(.semibold, size: 17, relativeTo: .body))
                Spacer(minLength: 8)
                Text(verbatim: "\(rows.count)").monospacedDigit().foregroundStyle(.cardBody)
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .combine)
        }
    }

    static func tone(_ status: String) -> Color {
        switch status {
        case "needs-work": .weak
        case "needs-review": .shaky
        case "pass": .meter
        default: .muted
        }
    }

    /// `checklistRowMarkup`'s points line.
    static func pointCopy(_ check: JSONValue) -> String {
        let effect = check["pointEffect"].flatMap(ResumeReview.number) ?? 0
        if check["scored"]?.flagValue == true { return "−\(Int(abs(min(0, effect)).rounded())) points in content checks" }
        return check.text("evaluator") == "heuristic" ? "Advice · no points deducted" : "Unscored"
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
            TextField(label, text: $text, prompt: Text(placeholder), axis: multiline ? .vertical : .horizontal)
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
