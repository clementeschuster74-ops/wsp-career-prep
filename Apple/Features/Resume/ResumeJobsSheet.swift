import SwiftUI

// resume-builder/app/app.js's tailoring dialog (index.html:649-697, `openCloneDialog`,
// `renderSavedJobs`, `loadJobCatalog`, `loadJobWatch`, `openCatalogJob`, `showTailorJobForm`,
// `saveJobToPicker`, `tailorResume`) as a sheet with its own stack. The jobs page: the job source
// (All jobs, Investment banking, Private equity, Saved jobs), the company, location and seniority
// filters as the system's menu pickers, "Search jobs" in the bar, Refresh openings, the web's
// status line and the jobs. A firm opening loads its description and opens the job form; a saved
// job tailors at once, as on the web; a saved job's stage is a menu, and Interviewing offers "Set
// interview date", which saves the date and the company to the goals as the web's workspace does.
// The form is pushed: Job title and Company (optional for tailoring), Job description, Save job and
// Tailor and open copy, which shows the web's progress and opens the tailored copy. Check job match
// (from the editor only) opens Review's Skill match.
//
// The web polls the openings watch every 10 seconds while the dialog is open; here it is read when
// the sheet opens and on Refresh, which is when the list can change for the student.

struct ResumeJobsSheet: View {
    /// The resume the copy is made from.
    let resumeID: String
    /// From the editor: Check job match, for the open resume.
    let onCheckMatch: (() -> Void)?
    /// The web's toast for the tailored copy, which is now the open resume.
    let onTailored: (String) -> Void

    @State private var library = ResumeLibrary.shared
    @State private var saved = ResumeSavedJobs.shared
    @State private var scope: ResumeJobCatalog.Scope = .all
    @State private var query = ""
    @State private var company = ""
    @State private var city = ""
    @State private var level = ""
    @State private var catalog: JSONValue?
    @State private var catalogError: String?
    @State private var loading: Task<Void, Never>?
    @State private var watch: JSONValue?
    @State private var opening: Task<Void, Never>?
    @State private var status: String?
    @State private var path: [ResumeJobDraft] = []
    @State private var dating: String?
    @State private var interviewDay = Date.now
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(GoalsStore.self) private var goalsStore
    @Environment(RoleStore.self) private var roleStore
    @Environment(\.content) private var content
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?

    init(resumeID: String, onCheckMatch: (() -> Void)? = nil, onTailored: @escaping (String) -> Void) {
        self.resumeID = resumeID
        self.onCheckMatch = onCheckMatch
        self.onTailored = onTailored
    }

    var body: some View {
        NavigationStack(path: $path) {
            list
                .navigationTitle("Find a job to tailor for")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    SheetClose { dismiss() }
                    if scope != .saved {
                        ToolbarItem(placement: .primaryAction) {
                            Button { load(refresh: true) } label: {
                                Label("Refresh openings", icon: "web.rb-job-refresh")
                            }
                            .disabled(loading != nil)
                        }
                        .sharedBackgroundVisibility(.hidden)
                    }
                }
                .safeAreaBar(edge: .bottom) { bar }
                .navigationDestination(for: ResumeJobDraft.self) { draft in
                    ResumeJobForm(draft: draft, resumeID: resumeID, onSaved: showSaved) { message in
                        onTailored(message)
                        dismiss()
                    }
                }
        }
        .font(.inter(.regular, size: 16, relativeTo: .body))
        .task {
            load(refresh: false)
            await readWatch()
        }
        .onDisappear {
            loading?.cancel()
            opening?.cancel()
        }
        .onChange(of: scope) {
            company = ""
            city = ""
            level = ""
            filtered()
        }
        .onChange(of: query) { filtered() }
        .onChange(of: company) { filtered() }
        .onChange(of: city) { filtered() }
        .onChange(of: level) { filtered() }
    }

    // MARK: The jobs

    private var catalogJobs: [JSONValue] { catalog?["jobs"]?.items ?? [] }

    private func inScope(_ item: JSONValue) -> Bool { scope == .all || item.text("firmType") == scope.rawValue }

    /// The feed's openings and the web search's that the feed lacks, or the saved jobs.
    private var jobs: [JSONValue] {
        if scope == .saved { return saved.jobs }
        let urls = Set(catalogJobs.map { $0.text("url") })
        let discovered = (watch?["webJobs"]?.items ?? []).filter { !urls.contains($0.text("url")) }
        return (catalogJobs + discovered).filter(inScope)
    }

    private var sources: [JSONValue] { (catalog?["sources"]?.items ?? []).filter(inScope) }

    private var visible: [JSONValue] {
        ResumeJobCatalog.visible(jobs, scope: scope, sources: sources, query: query, city: city, level: level, company: company)
    }

    private var companies: [String] {
        Set(jobs.map { $0.text("company") } + sources.map { $0.text("company") }).sorted { $0.localizedCompare($1) == .orderedAscending }
    }

    private var levels: [String] {
        let present = Set(jobs.map(ResumeJobCatalog.level))
        return ResumeJobCatalog.levels.filter(present.contains)
    }

    /// Every company's group, worked out once per pass: with the feed's thousand openings, asking
    /// for each company's group one at a time made the sheet take seconds to appear.
    private var groupOf: [String: String] { ResumeJobCatalog.groups(sources: sources, jobs: jobs) }

    private var selectedSource: JSONValue? { sources.first { $0.text("company") == company } }

    /// The Company select's options: All companies, then each group's companies (with "All bulge
    /// brackets" and the like first, where the web has them).
    static func companyOptions(_ companies: [String], groupOf: [String: String]) -> [(value: String, label: String)] {
        var options: [(value: String, label: String)] = [("", "All companies")]
        for group in ResumeJobCatalog.groups {
            let members = companies.filter { groupOf[$0, default: "saved"] == group.key }
            guard !members.isEmpty else { continue }
            if ["bb", "eb", "mm"].contains(group.key) { options.append(("group:\(group.key)", "All \(group.label.lowercased())")) }
            options += members.map { ($0, $0) }
        }
        return options
    }

    private var list: some View {
        let shown = visible
        let companies = self.companies
        let groupOf = self.groupOf
        return List {
            Section {
                // The web's selects, each opening the web's panel (no Liquid Glass, owner 2026-10-31).
                SelectRow(title: "Jobs", selection: $scope, options: ResumeJobCatalog.Scope.allCases.map { ($0, $0.label) })
                SelectRow(title: "Company", selection: $company, options: Self.companyOptions(companies, groupOf: groupOf))
                SelectRow(title: "Location", selection: $city,
                          options: [("", "All cities")] + ResumeJobCatalog.cityFilters.map { ($0.name, $0.name) })
                SelectRow(title: "Seniority", selection: $level, options: [("", "All levels")] + levels.map { ($0, $0) })
            } footer: {
                if let line = statusLine {
                    Text(verbatim: line)
                }
            }
            .listRowBackground(Color.card)

            Section {
                if shown.isEmpty {
                    empty
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(shown, id: \.nodeID) { row($0) }
                        .listRowBackground(Color.card)
                }
            } header: {
                // No count while the openings load: "0 jobs" would read as none.
                if loading == nil || scope == .saved {
                    Text(verbatim: ResumeJobCatalog.count(shown.count, scope: scope, city: city)).textCase(nil)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(.page)
        .searchable(text: $query, prompt: "Search jobs")
        .onChange(of: shown.count) {
            // The web's role="status" count.
            AccessibilityNotification.Announcement(ResumeJobCatalog.count(shown.count, scope: scope, city: city)).post()
        }
    }

    /// The web's `#clone-state` and `#clone-catalog-state`: what went wrong, else the stage counts
    /// or the feed's state.
    private var statusLine: String? {
        if let status { return status }
        if let problem = saved.problem { return problem }
        if scope == .saved {
            let counts = ResumeSavedJobs.stages.compactMap { stage in
                let count = saved.jobs.filter { saved.stage($0.nodeID) == stage }.count
                return count > 0 ? "\(stage) \(count)" : nil
            }
            return counts.isEmpty ? nil : counts.joined(separator: " · ")
        }
        if loading != nil { return "Loading openings…" }
        if let catalogError { return catalogError }
        let groupOf = self.groupOf
        let unavailable = sources.filter { source in
            (company.isEmpty || company == source.text("company") || company == "group:\(groupOf[source.text("company"), default: "saved"])")
                && (Self.truthy(source["error"]) || Self.truthy(source["stale"]))
        }
        guard !unavailable.isEmpty else { return nil }
        if let selectedSource { return "Couldn't refresh \(selectedSource.text("company")). Check its website for current openings." }
        return "Some firms couldn’t refresh. Previously loaded jobs are still available."
    }

    private static func truthy(_ value: JSONValue?) -> Bool {
        switch value {
        case .bool(let flag): flag
        case .string(let text): !text.isEmpty
        case .number(let number): number != 0
        case .array, .object: true
        default: false
        }
    }

    @ViewBuilder private func row(_ job: JSONValue) -> some View {
        let role = job.text("role"), company = job.text("company"), id = job.nodeID
        let isNew = (watch?["newIds"]?.items ?? []).contains(.string(id))
        let cities = ResumeJobCatalog.cities(job).joined(separator: ", ")
        let place = job.text("location").isEmpty ? "" : " · \(cities.isEmpty ? job.text("location") : cities)"
        VStack(alignment: .leading, spacing: 4) {
            Button { choose(job) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(verbatim: role)
                            .font(.inter(.semibold, size: 16, relativeTo: .body))
                            .foregroundStyle(.ink)
                        if isNew {
                            Text("New")
                                .font(.inter(.semibold, size: 12, relativeTo: .caption))
                                .foregroundStyle(.brand)
                                .padding(.horizontal, 8)
                                .background(.brandSoft, in: Capsule())
                        }
                    }
                    Text(verbatim: company + place)
                        .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                        .foregroundStyle(.muted)
                }
                // A button centers a title that wraps; the rows read from the leading edge.
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .disabled(opening != nil)
            .accessibilityLabel("\(scope == .saved ? "Use" : "Import") \(role) at \(company)\(isNew ? ", new" : "")")

            if job["url"]?.textValue.flatMap(URL.init(string:)) != nil || scope == .saved {
                HStack(spacing: 12) {
                    if let url = job["url"]?.textValue.flatMap(URL.init(string:)) {
                        Button { openURL(url) } label: {
                            Label("View job", icon: "web.rb-job-link")
                                .frame(minHeight: 44)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("View \(role) at \(company)")
                    }
                    Spacer(minLength: 0)
                    if scope == .saved {
                        SelectButton(title: "Application stage for \(role) at \(company)", selection: Binding(
                            get: { saved.stage(id) },
                            set: { setStage(id, $0) }
                        ), options: ResumeSavedJobs.stages.map { ($0, $0) })
                    }
                }
            }
            if scope == .saved, saved.stage(id) == "Interviewing" {
                interviewDate(job)
            }
        }
    }

    /// `jobStageMarkup`'s interview date: today or later, saved with the company to the goals.
    @ViewBuilder private func interviewDate(_ job: JSONValue) -> some View {
        let name = "\(job.text("role")) at \(job.text("company"))"
        if dating == job.nodeID {
            DatePicker("Interview date", selection: $interviewDay, in: Calendar.current.startOfDay(for: .now)..., displayedComponents: .date)
                .accessibilityLabel("Interview date for \(name)")
            HStack(spacing: 12) {
                Button("Save date") { saveInterviewDate(job) }
                    .pillButton(.secondary)
                Button("Cancel") { dating = nil }
                    .pillButton(.quiet)
            }
            .buttonStyle(.borderless)
        } else {
            Button("Set interview date") {
                interviewDay = Calendar.current.startOfDay(for: .now)
                dating = job.nodeID
            }
            .buttonStyle(.borderless)
            .frame(minHeight: 44)
            .accessibilityLabel("Set interview date for \(name)")
        }
    }

    @ViewBuilder private var empty: some View {
        let searching = !query.trimmingCharacters(in: .whitespaces).isEmpty
        if let source = selectedSource, !searching, city.isEmpty, level.isEmpty, loading == nil, scope != .saved {
            EmptyState(source.text("company"), message: Self.firmMessage(source, watch: watch), icon: { jobIcon }, actions: {
                if let url = URL(string: source.text("url")), !source.text("url").isEmpty {
                    Button(["M. Klein & Company", "Qatalyst Partners"].contains(source.text("company")) ? "Visit firm website" : "View careers") {
                        openURL(url)
                    }
                    .pillButton(.secondary)
                }
            })
        } else {
            let filtered = !jobs.isEmpty || searching || !company.isEmpty
            EmptyState(
                loading != nil && scope != .saved ? "Loading openings"
                    : filtered ? "No matching jobs" : scope == .saved ? "Choose the job you want" : "No openings available",
                message: filtered ? "Try a different title, company or location."
                    : scope == .saved ? "Save a job description, then use it to tailor a copy of your resume."
                    : "You can also add a job description from any firm.",
                icon: { jobIcon },
                actions: {
                    if filtered {
                        Button("Clear filters") {
                            query = ""
                            company = ""
                            city = ""
                            level = ""
                        }
                        .pillButton(.secondary)
                    } else {
                        Button("Add a job") { path.append(ResumeJobDraft()) }
                            .pillButton(.secondary)
                    }
                }
            )
        }
    }

    private var jobIcon: some View {
        Image(icon: "web.rb-library-jobs")
            .font(.system(size: 32))
            .foregroundStyle(.muted)
    }

    /// A firm with no openings shown: why, in the web's words.
    static func firmMessage(_ source: JSONValue, watch: JSONValue?) -> String {
        let company = source.text("company")
        if source.text("coverage") == "website" {
            let searched = (watch?["searchSources"]?.items ?? []).contains {
                $0.text("company") == company && $0["searchPerformed"]?.flagValue == true && !truthy($0["error"])
            }
            return searched
                ? "No verified postings were found in the latest web search. Check the firm’s website for other opportunities."
                : "Check the firm's website for opportunities. Its vacancies aren't synced here yet."
        }
        return truthy(source["error"]) || truthy(source["stale"])
            ? "The latest openings couldn't be loaded. You can check the firm’s website directly."
            : "No matching openings in the current feed. The firm may list other programmes on its website."
    }

    /// Create new job, and Check job match from the editor.
    private var bar: some View {
        let check = onCheckMatch != nil && resumeID == library.activeID
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { barButtons(check: check) }
            VStack(spacing: 8) { barButtons(check: check) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    @ViewBuilder private func barButtons(check: Bool) -> some View {
        if check {
            Button("Check job match") {
                onCheckMatch?()
                dismiss()
            }
            .pillButton(.quiet)
        }
        Button { path.append(ResumeJobDraft()) } label: {
            Label("Create new job", icon: "web.rb-job-add")
                .frame(maxWidth: .infinity)
        }
        .pillButton(.primary)
    }

    // MARK: Actions

    /// `filterTailorJobs`: a change of filters drops a description still loading.
    private func filtered() {
        opening?.cancel()
        opening = nil
        status = nil
        if dating != nil, !visible.contains(where: { $0.nodeID == dating }) { dating = nil }
    }

    /// `loadJobCatalog`.
    private func load(refresh: Bool) {
        guard loading == nil else { return }
        catalogError = nil
        loading = Task {
            let reply = await ResumeGateway.live.post("/api/jobs", .object(["refresh": .bool(refresh)]), timeout: .seconds(45))
            defer { loading = nil }
            guard !Task.isCancelled else { return }
            if let data = reply.value, data["jobs"]?.items != nil, data["sources"]?.items != nil {
                catalog = data
            } else {
                catalogError = "Couldn't load firm openings. Refresh to try again, or use a saved job."
            }
            if refresh { await readWatch() }
        }
    }

    /// `loadJobWatch`: the web search's openings and which are new.
    private func readWatch() async {
        let reply = await ResumeGateway.live.post("/api/job-watch", .object(["action": .string("status")]), timeout: .seconds(10))
        if let next = reply.value { watch = next }
    }

    private func choose(_ job: JSONValue) {
        guard opening == nil else { return }
        if scope == .saved {
            guard let current = saved.jobs.first(where: { $0.nodeID == job.nodeID }) else {
                status = "This job is no longer available. Choose another job."
                return
            }
            path.append(ResumeJobDraft(job: current, id: current.nodeID, start: true))
        } else if Self.truthy(job["discovery"]) {
            var posting = job
            posting["jobText"] = .string("")
            path.append(ResumeJobDraft(job: posting, id: ""))
        } else {
            opening = Task { await openCatalog(job.nodeID) }
        }
    }

    /// `openCatalogJob`: the firm's description, then the form.
    private func openCatalog(_ id: String) async {
        status = "Loading the job description…"
        let reply = await ResumeGateway.live.post("/api/job", .object(["id": .string(id)]), timeout: .seconds(20))
        guard !Task.isCancelled else { return }
        opening = nil
        switch reply {
        case .json(let result) where result["job"]?.fields != nil:
            status = nil
            path.append(ResumeJobDraft(job: result["job"] ?? .null, id: ""))
        case .failed(let error):
            status = error.code == ResumeGateway.unreachable.code ? "The firm took too long to return the description. Try again." : error.message
        default:
            status = ResumeGateway.unreadable.message
        }
    }

    private func setStage(_ id: String, _ stage: String) {
        do {
            try saved.setStage(id, stage)
            if stage != "Interviewing", dating == id { dating = nil }
            status = nil
        } catch {
            status = error.localizedDescription
        }
    }

    /// `interviewDateAction`'s save, as the workspace saves it (ResumeBuilder.tsx `interviewGoals`).
    private func saveInterviewDate(_ job: JSONValue) {
        guard let current = saved.jobs.first(where: { $0.nodeID == job.nodeID }) else {
            status = "This saved job changed in another window. Choose it again from the job list."
            return
        }
        let day = Welcome.dayText(interviewDay)
        guard GoalsStore.daysUntil(day) >= 0 else {
            status = "Choose today or a later date for the interview."
            return
        }
        let was = goalsStore.goals
        var next = was
        next.interviewDate = day
        next.bank = String(current.text("company").trimmingCharacters(in: .whitespacesAndNewlines).prefix(GoalsStore.MAX_BANK))
        (injectedPlanner ?? .shared).saveGoals(was, next, roleStore.role, in: content)
        dating = nil
        status = nil
    }

    /// `saveJobToPicker`: back to the saved jobs, unfiltered.
    private func showSaved() {
        query = ""
        scope = .saved
        company = ""
        status = nil
        path = []
    }
}

/// The job form's opening values: a firm's posting, a saved job or a new job.
struct ResumeJobDraft: Hashable {
    var role = ""
    var company = ""
    var jobText = ""
    /// The saved job's id, "" for one not saved yet.
    var id = ""
    var url = ""
    var location = ""
    var firmType = ""
    /// A saved job tailors as soon as it opens, as on the web.
    var start = false
    private let token = UUID()

    init() {}

    init(job: JSONValue, id: String, start: Bool = false) {
        role = String(job.text("role").prefix(200))
        company = String(job.text("company").prefix(200))
        jobText = String(job.text("jobText").prefix(30_000))
        self.id = id
        url = job.text("url")
        location = job.text("location")
        firmType = job.text("firmType")
        self.start = start
    }
}

/// The tailoring form (`#clone-fields`, `#clone-progress`).
private struct ResumeJobForm: View {
    let draft: ResumeJobDraft
    let resumeID: String
    let onSaved: () -> Void
    let onTailored: (String) -> Void

    @State private var library = ResumeLibrary.shared
    @State private var saved = ResumeSavedJobs.shared
    @State private var role: String
    @State private var company: String
    @State private var jobText: String
    @State private var jobID: String
    @State private var status: String?
    @State private var working: Task<Void, Never>?
    @State private var tailoring = false
    @State private var started = false
    @Environment(\.openURL) private var openURL
    @Environment(\.isRegularWidth) private var regular

    init(draft: ResumeJobDraft, resumeID: String, onSaved: @escaping () -> Void, onTailored: @escaping (String) -> Void) {
        self.draft = draft
        self.resumeID = resumeID
        self.onSaved = onSaved
        self.onTailored = onTailored
        _role = State(initialValue: draft.role)
        _company = State(initialValue: draft.company)
        _jobText = State(initialValue: draft.jobText)
        _jobID = State(initialValue: draft.id)
    }

    private var aiOn: Bool { library.engine?.aiConfigured == true }
    private var posting: Bool { !draft.url.isEmpty }

    var body: some View {
        Group {
            if tailoring { progress } else { form }
        }
        .scrollContentBackground(.hidden)
        .background(.page)
        .navigationTitle(tailoring ? "Tailoring your resume" : !jobID.isEmpty || posting ? "Tailor for this job" : "Create a job")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        // No Back while tailoring; iPhone's Back is otherwise `plainBack`'s.
        .navigationBarBackButtonHidden(tailoring || !regular)
        .plainBack(shown: !tailoring)
        .interactiveDismissDisabled(tailoring)
        .safeAreaBar(edge: .bottom) {
            Group { if !tailoring { bar } }
        }
        .task {
            guard draft.start, !started else { return }
            started = true
            tailor()
        }
        .onDisappear { working?.cancel() }
    }

    private var form: some View {
        Form {
            if posting, let url = URL(string: draft.url) {
                Section {
                    Button { openURL(url) } label: {
                        Text("View original posting\(Text(verbatim: draft.location.isEmpty ? "" : " · \(draft.location)").foregroundStyle(Color.muted))")
                    }
                    .frame(minHeight: 44)
                }
                .listRowBackground(Color.card)
            }
            Section {
                TextField("e.g. Investment Banking Analyst", text: Binding(get: { role }, set: { role = String($0.prefix(200)) }))
            } header: {
                Text("Job title (optional for tailoring)").textCase(nil)
            }
            .listRowBackground(Color.card)
            Section {
                TextField("Company name", text: Binding(get: { company }, set: { company = String($0.prefix(200)) }))
            } header: {
                Text("Company (optional for tailoring)").textCase(nil)
            }
            .listRowBackground(Color.card)
            Section {
                TextField("Paste the role, responsibilities and requirements…",
                          text: Binding(get: { jobText }, set: { jobText = String($0.prefix(30_000)) }), axis: .vertical)
                    .lineLimit(7...16)
            } header: {
                Text("Job description").textCase(nil)
            } footer: {
                Text(verbatim: aiOn
                     ? "Include the responsibilities and requirements. AI uses your existing experience to tailor a new copy."
                     : "\(ResumeGateway.aiOff) Save this job now; tailoring a copy needs AI.")
            }
            .listRowBackground(Color.card)
            if let status {
                Section {
                    Text(status)
                        .foregroundStyle(.weak)
                }
                .listRowBackground(Color.card)
            }
        }
        .font(.inter(.regular, size: 16, relativeTo: .body))
        .disabled(working != nil)
        .onChange(of: [role, company, jobText]) { status = nil }
    }

    /// `#clone-progress`.
    private var progress: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text("Matching your experience to the job")
                .font(.inter(.semibold, size: 18, relativeTo: .headline))
                .foregroundStyle(.ink)
            Text("AI is prioritizing relevant content and checking the copy. It will open when ready.")
                .font(.inter(.regular, size: 15, relativeTo: .body))
                .foregroundStyle(.muted)
            Button("Cancel") {
                working?.cancel()
                working = nil
                tailoring = false
            }
            .pillButton(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }

    /// Save job and Tailor and open copy; tailoring is left out when AI is off, as on the web.
    private var bar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { barButtons }
            VStack(spacing: 8) { barButtons }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .disabled(working != nil)
    }

    @ViewBuilder private var barButtons: some View {
        Button("Save job", action: saveJob)
            .pillButton(.secondary)
        if aiOn {
            Button(action: tailor) {
                Text("Tailor and open copy").frame(maxWidth: .infinity)
            }
            .pillButton(.primary)
        }
    }

    // MARK: Actions

    private var fields: JSONValue {
        var value: JSONValue = .object([
            "role": .string(role.trimmingCharacters(in: .whitespacesAndNewlines)),
            "company": .string(company.trimmingCharacters(in: .whitespacesAndNewlines)),
            "jobText": .string(jobText.trimmingCharacters(in: .whitespacesAndNewlines)),
        ])
        if posting {
            value["url"] = .string(draft.url)
            value["location"] = .string(draft.location)
            value["firmType"] = .string(draft.firmType)
        }
        return value
    }

    /// `validTailorJob`: the web's field messages, first problem first.
    private func problem(requireDetails: Bool) -> String? {
        if jobText.trimmingCharacters(in: .whitespacesAndNewlines).count < 30 {
            return "Paste the job description, including its responsibilities and requirements."
        }
        if requireDetails, role.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Enter the job title to save this job." }
        if requireDetails, company.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Enter the company name to save this job." }
        return nil
    }

    /// `saveTailorJob`.
    @discardableResult
    private func store() throws -> JSONValue {
        let job = try saved.save(fields, id: jobID)
        jobID = job.nodeID
        return job
    }

    private func saveJob() {
        if let problem = problem(requireDetails: true) {
            status = problem
            return
        }
        do {
            try store()
            onSaved()
        } catch {
            status = error.localizedDescription
        }
    }

    private func tailor() {
        guard working == nil else { return }
        if let problem = problem(requireDetails: false) {
            status = problem
            return
        }
        guard aiOn else {
            status = "\(ResumeGateway.aiOff) Tailoring needs AI, so your resume is unchanged. Your job details are kept here."
            return
        }
        working = Task { await run() }
    }

    /// `tailorResume`.
    private func run() async {
        defer {
            working = nil
            tailoring = false
        }
        let role = role.trimmingCharacters(in: .whitespacesAndNewlines)
        let company = company.trimmingCharacters(in: .whitespacesAndNewlines)
        let jobText = jobText.trimmingCharacters(in: .whitespacesAndNewlines)
        let saveFirst = !role.isEmpty && !company.isEmpty
        library.endTextEdit()
        do {
            guard let source = library.resume(resumeID) else {
                throw ResumeError("not-found", "This resume is no longer in the library.")
            }
            guard library.resumes.count < (library.engine?.limits.maxResumes ?? ResumeLimits().maxResumes) else {
                throw ResumeError("limit", "The library is full. Remove a copy before tailoring another.")
            }
            if saveFirst { try store() }
            status = nil
            tailoring = true
            let reply = await ResumeGateway.live.post("/api/tailor", .object([
                "resume": source, "jobText": .string(jobText), "role": .string(role), "company": .string(company),
            ]), timeout: .seconds(90))
            guard !Task.isCancelled else { return }
            let result: JSONValue
            switch reply {
            case .json(let value): result = value
            case .failed(let error):
                throw error.code == ResumeGateway.unreachable.code
                    ? ResumeError("timeout", "Tailoring took too long. Your resume is unchanged. Try again.") : error
            case .file: throw ResumeGateway.unreadable
            }
            guard let candidate = result["resume"], let target = result["target"],
                  let tailoredRole = target["role"]?.textValue, !tailoredRole.trimmingCharacters(in: .whitespaces).isEmpty,
                  let tailoredCompany = target["company"]?.textValue
            else { throw ResumeError("incomplete", "AI returned an incomplete copy. Your resume is unchanged. Try again.") }
            try library.addTailored(from: source, candidate: candidate, role: tailoredRole, company: tailoredCompany, jobText: jobText)
            var message = ResumeJobCatalog.tailored(result)
            if !saveFirst, !tailoredCompany.trimmingCharacters(in: .whitespaces).isEmpty {
                do {
                    try saved.save(.object(["role": .string(tailoredRole), "company": .string(tailoredCompany), "jobText": .string(jobText)]))
                } catch {
                    message = "Your tailored copy is ready. The job could not be saved on this device."
                }
            }
            onTailored(message)
        } catch {
            guard !Task.isCancelled else { return }
            status = error.localizedDescription
        }
    }
}
