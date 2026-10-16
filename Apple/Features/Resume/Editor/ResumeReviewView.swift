import SwiftUI

// resume-builder/app/app.js's Review tab (`renderScoreHeader`, `renderAnalysis`, `renderJobMatch`,
// index.html:335-410; wsp-ats-score.mjs) as the design prototype's Review (design/notes/
// improvements-resume.md "No '100' rings, no focus chip", clemente 2026-10-16: "I do not like the
// 100 of the review"): no score rings. Resume score and Skill match are a segmented Picker; under
// it the score is a plain "82 of 100" with a 6 pt meter in its tone (good from 80, okay from 60),
// and the web's caption. Skill match has no figure until there is a job description.
//
// Below, what the engine checked, in the web's order and words: Quality and Spelling (AI on), what
// an ATS reads from the PDF, how the score adds up, and the content checks grouped by status (the
// open groups as on the web), each check a disclosure with its points, message and evidence.
// Skill match edits the target role, company and job description, then lists the explanation,
// missing keywords and each requirement. "About these assessments" and Check again close it.
//
// Not built yet (Apple/FEATURES.md RB-38): the AI assessment and its checklist, Fix resume with
// AI, the Guidance and Consistency views and the checks' Edit field buttons.

struct ResumeReviewView: View {
    let review: ResumeReview
    @Binding var kind: Kind
    let onCheckAgain: () -> Void

    @State private var library = ResumeLibrary.shared
    @Environment(\.resumeReport) private var report

    init(review: ResumeReview, kind: Binding<Kind>, onCheckAgain: @escaping () -> Void) {
        self.review = review
        _kind = kind
        self.onCheckAgain = onCheckAgain
    }

    enum Kind: Hashable { case resume, job }

    /// `REVIEW_CHECK_STATUSES`, in the web's group order.
    static let statuses: [(id: String, label: String)] = [
        ("needs-work", "Needs work"), ("needs-review", "Needs review"), ("not-checked", "Not checked"),
        ("pass", "Passed"), ("not-applicable", "Not applicable"),
    ]

    /// wsp-ats-score.mjs `CRITERIA`.
    static let criteria: [(id: String, label: String)] = [
        ("relevance", "Relevance"), ("impact", "Impact"), ("clarity", "Clarity"), ("structure", "Structure"), ("polish", "Polish"),
    ]

    var body: some View {
        let resume = library.current ?? .null
        let aiOn = library.engine?.aiConfigured == true
        Form {
            Section {
                Picker("Score", selection: $kind) {
                    Text("Resume score").tag(Kind.resume)
                    Text("Skill match").tag(Kind.job)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                figure(resume, aiOn: aiOn)
                if aiOn, kind == .resume {
                    Picker("Judged as", selection: Binding(
                        get: { resume["target"]?.text("field").isEmpty == false ? resume["target"]?.text("field") ?? "finance" : "finance" },
                        set: { value in
                            do { try library.setTarget("field", value) } catch { report(error.localizedDescription) }
                        }
                    )) {
                        ForEach(ResumeRules.resumeFields, id: \.id) { Text($0.label).tag($0.id) }
                    }
                    .pickerStyle(.menu)
                }
            }
            .listRowBackground(Color.card)
            switch kind {
            case .resume: resumeChecks(resume, aiOn: aiOn)
            case .job: skillMatch(resume)
            }
            Section {
                DisclosureGroup("About these assessments") {
                    ForEach(Self.about, id: \.self) { paragraph in
                        Text(paragraph)
                            .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                            .foregroundStyle(.cardBody)
                    }
                }
                Button("Check again", action: onCheckAgain)
            }
            .listRowBackground(Color.card)
        }
        .font(.inter(.regular, size: 16, relativeTo: .body))
        .scrollContentBackground(.hidden)
        .background(.page)
    }

    // MARK: Figure

    @ViewBuilder private func figure(_ resume: JSONValue, aiOn: Bool) -> some View {
        let value = Self.shown(review, resume, kind: kind, aiOn: aiOn)
        VStack(alignment: .leading, spacing: 8) {
            if let value {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: "\(value)")
                        .font(.inter(.semibold, size: 34, relativeTo: .largeTitle))
                        .monospacedDigit()
                        .foregroundStyle(.inkStrong)
                    Text("of 100")
                        .font(.inter(.medium, size: 16, relativeTo: .body))
                        .foregroundStyle(.muted)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(kind == .resume ? "Resume score" : "Skill match") \(value) of 100")
                ProgressView(value: Double(value), total: 100)
                    .tint(Self.color(ResumeReview.tone(value)))
                    .accessibilityHidden(true)
            }
            Text(Self.caption(review, resume, kind: kind, aiOn: aiOn, generation: library.generation))
                .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                .foregroundStyle(.cardBody)
        }
        .padding(.vertical, 4)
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

    /// `#review-score-caption` (the Format & structure view).
    static func caption(_ review: ResumeReview, _ resume: JSONValue, kind: Kind, aiOn: Bool, generation: Int) -> String {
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

    // MARK: Resume score

    @ViewBuilder private func resumeChecks(_ resume: JSONValue, aiOn: Bool) -> some View {
        let current = review.analysis != nil && review.analyzed == library.generation
        if let analysis = review.analysis, current {
            if ResumeReview.notScored(resume) == nil {
                if aiOn, review.reviewed == library.generation, let quality = review.quality { qualitySections(quality, resume) }
                if let ats = analysis["ats"] { atsSections(ats) }
            }
            checksSection(analysis["checks"]?.items ?? [])
        } else if review.analysisError == nil {
            Section {
                Text("The updated checklist will appear here.")
                    .foregroundStyle(.muted)
            } header: {
                Text("Checking your resume…")
            }
            .listRowBackground(Color.card)
        }
    }

    @ViewBuilder private func qualitySections(_ quality: JSONValue, _ resume: JSONValue) -> some View {
        let field = ResumeRules.resumeFields.first { $0.id == resume["target"]?.text("field") }?.label ?? "Finance"
        if let ratings = quality["ratings"] {
            Section {
                ForEach(Self.criteria.filter { ratings[$0.id] != nil }, id: \.id) { criterion in
                    part(criterion.label, value: "\(ratings[criterion.id]?["rating"]?.integerValue ?? 0) / 5",
                         summary: ratings[criterion.id]?.text("reason") ?? "")
                }
            } header: {
                Text("Quality")
            } footer: {
                Text("Rated against good \(field) resumes at your stage.")
            }
            .listRowBackground(Color.card)
            Section("Spelling") {
                let typos = quality["spelling"]?.items ?? []
                if typos.isEmpty {
                    Text("No spelling mistakes found.").foregroundStyle(.muted)
                }
                ForEach(Array(typos.enumerated()), id: \.offset) { _, typo in
                    LabeledContent(typo.text("word"), value: "Should be “\(typo.text("correction"))”")
                }
            }
            .listRowBackground(Color.card)
        }
    }

    @ViewBuilder private func atsSections(_ ats: JSONValue) -> some View {
        let fields = ats["fields"]?.items ?? []
        let misses = fields.filter { $0["ok"] == .bool(false) }
        let unchecked = fields.filter { $0["ok"] == nil || $0["ok"] == .null }
        let read = fields.filter { $0["ok"] == .bool(true) }
        if !fields.isEmpty {
            Section {
                Text(Self.atsNote(misses: misses.count, unchecked: unchecked, read: read.count, total: fields.count))
                    .foregroundStyle(.cardBody)
                ForEach(Array((misses + unchecked).enumerated()), id: \.offset) { _, field in atsRow(field) }
                if !read.isEmpty {
                    DisclosureGroup("Read as written (\(read.count))") {
                        ForEach(Array(read.enumerated()), id: \.offset) { _, field in atsRow(field) }
                    }
                }
            } header: {
                Text("What an ATS reads from your PDF")
            }
            .listRowBackground(Color.card)
        }
        Section {
            ForEach(Array((ats["components"]?.items ?? []).enumerated()), id: \.offset) { _, component in
                part(component.text("label"),
                     value: "\(Self.points(component["earned"])) / \(Self.points(component["max"]))",
                     summary: component.text("summary"))
            }
            if !ats.text("explanation").isEmpty {
                DisclosureGroup("How it’s scored") {
                    Text(ats.text("explanation")).foregroundStyle(.cardBody)
                }
            }
        } header: {
            Text("How your score adds up")
        }
        .listRowBackground(Color.card)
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
            HStack(alignment: .firstTextBaseline) {
                Text(field.text("label")).font(.inter(.semibold, size: 15, relativeTo: .subheadline))
                Spacer(minLength: 8)
                Text(ok == true ? "Read as written" : ok == nil ? "Not checked" : "Not read as written")
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(ok == false ? Color.weak : Color.muted)
            }
            labeled("You wrote", field["expected"]?.textValue)
            if ok != nil { labeled("Read back", field["read"]?.textValue) }
            if !field.text("cause").isEmpty {
                Text(field.text("cause"))
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.cardBody)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func labeled(_ label: String, _ value: String?) -> some View {
        let written: String? = value?.isEmpty == false ? value : nil
        return Text("\(Text(verbatim: "\(label): ").foregroundStyle(.muted))\(Text(verbatim: written ?? "Nothing").italic(written == nil))")
            .font(.inter(.regular, size: 14, relativeTo: .subheadline))
    }

    private func part(_ label: String, value: String, summary: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: label)
                Spacer(minLength: 8)
                Text(verbatim: value).monospacedDigit().foregroundStyle(.cardBody)
            }
            if !summary.isEmpty {
                Text(verbatim: summary)
                    .font(.inter(.regular, size: 13, relativeTo: .footnote))
                    .foregroundStyle(.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func checksSection(_ checks: [JSONValue]) -> some View {
        let valid = checks.filter { check in Self.statuses.contains { $0.id == check.text("status") } && check["title"]?.textValue != nil }
        Section("Content checks") {
            if valid.isEmpty {
                Text("Checklist unavailable. Check again to load the current checklist.").foregroundStyle(.muted)
            }
            ForEach(Self.statuses, id: \.id) { status in
                let rows = Self.sorted(valid.filter { $0.text("status") == status.id })
                if !rows.isEmpty {
                    ResumeCheckGroup(label: status.label, rows: rows, startsOpen: ["needs-work", "needs-review", "not-checked"].contains(status.id))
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

    // MARK: Skill match

    @ViewBuilder private func skillMatch(_ resume: JSONValue) -> some View {
        let limits = library.engine?.limits ?? ResumeLimits()
        Section {
            ResumeTargetField(field: "role", label: "Target role", placeholder: "Investment Banking Summer Analyst", maximum: limits.maxFieldChars)
            ResumeTargetField(field: "company", label: "Target company", placeholder: "Company name", maximum: limits.maxFieldChars)
            ResumeTargetField(field: "jobText", label: "Job description", placeholder: "Paste the full job description", maximum: limits.maxJobTextChars, multiline: true)
        } footer: {
            Text("Skill match compares a job description with your resume wording. Your resume stays unchanged.")
        }
        .listRowBackground(Color.card)
        if let error = review.matchError {
            Section {
                Text("Couldn’t check the match. \(error)").foregroundStyle(.weak)
            }
            .listRowBackground(Color.card)
        } else if let match = review.match, !Self.jobText(resume).isEmpty {
            Section {
                Text(match.text("explanation")).foregroundStyle(.cardBody)
            }
            .listRowBackground(Color.card)
            keywords("Missing keywords", note: "Job terms this resume never uses. Add one only where it is true.", match["missingKeywords"])
            keywords("In your base resume, not this copy", note: "Tailoring left these out. Add back any that fit this job.", match["baseKeywords"])
            Section("Requirements") {
                ForEach(Array(Self.ranked(match["requirements"]?.items ?? []).enumerated()), id: \.offset) { _, requirement in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(requirement.text("text"))
                        Text(Self.requirementMeta(requirement))
                            .font(.inter(.regular, size: 13, relativeTo: .footnote))
                            .foregroundStyle(.muted)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .listRowBackground(Color.card)
        }
    }

    @ViewBuilder private func keywords(_ title: String, note: String, _ value: JSONValue?) -> some View {
        let words = value?.items?.compactMap(\.textValue) ?? []
        if !words.isEmpty {
            Section {
                Text(words.joined(separator: " · "))
            } header: {
                Text(title)
            } footer: {
                Text(note)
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

    /// The web's "About these assessments".
    static let about = [
        "The resume score needs no AI. Four parts come from exporting your resume to PDF and reading it back with this app’s resume parser: contact details, section headings, roles, schools and dates, and readable text. Each field it reads differently from what you wrote is listed with the likely cause; usually the file’s layout, not you. The fifth part is content checks against WSP conventions.",
        "WSP conventions include a LinkedIn profile, at most five main bullets per role, dated leadership activities and clear deal attribution. Bullet-end length is advice and costs no points. Never invent details or add filler to satisfy a check.",
        "Skill match compares your resume wording with the job description you paste. Required items count three times as much as others, and a partial match counts half. A skill named only in your Skills section counts as partial.",
        "This app’s parser is not an employer’s applicant tracking system; real systems differ. No score predicts hiring success.",
    ]
}

/// One status group of content checks, open as the web opens it, each check its own disclosure.
private struct ResumeCheckGroup: View {
    let label: String
    let rows: [JSONValue]
    @State private var open: Bool

    init(label: String, rows: [JSONValue], startsOpen: Bool) {
        self.label = label
        self.rows = rows
        _open = State(initialValue: startsOpen)
    }

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, check in
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(Self.pointCopy(check))
                            .font(.inter(.medium, size: 13, relativeTo: .footnote))
                            .foregroundStyle(.muted)
                        if !check.text("message").isEmpty { Text(check.text("message")) }
                        if !check.text("suggestion").isEmpty, check.text("suggestion") != check.text("message") {
                            Text(check.text("suggestion")).foregroundStyle(.cardBody)
                        }
                        ForEach(Array((check["evidence"]?.items ?? []).compactMap { $0["quote"]?.textValue }.enumerated()), id: \.offset) { _, quote in
                            Text(quote.isEmpty ? "No value entered" : quote)
                                .italic()
                                .foregroundStyle(.cardBody)
                                .padding(.leading, 10)
                                .overlay(alignment: .leading) { Rectangle().fill(Color.cardBorder).frame(width: 2) }
                        }
                    }
                    .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                } label: {
                    Text(check.text("title"))
                }
            }
        } label: {
            Text(verbatim: "\(label) \(rows.count)")
                .font(.inter(.semibold, size: 15, relativeTo: .subheadline))
        }
    }

    /// `checklistRowMarkup`'s points line.
    static func pointCopy(_ check: JSONValue) -> String {
        let effect = check["pointEffect"].flatMap(ResumeReview.number) ?? 0
        if check["scored"]?.flagValue == true { return "−\(Int(abs(min(0, effect)).rounded())) points in content checks" }
        return check.text("evaluator") == "heuristic" ? "Advice · no points deducted" : "Unscored"
    }
}

/// A target field (role, company, job description), typed in place as the bullet rows are.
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
        TextField(label, text: $text, prompt: Text(placeholder), axis: multiline ? .vertical : .horizontal)
            .lineLimit(multiline ? 4...12 : 1...3)
            .focused($focused)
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
