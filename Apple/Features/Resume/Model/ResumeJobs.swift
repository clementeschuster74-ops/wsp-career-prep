import Foundation
import OSLog

/// Saved jobs and their application stages (resume-builder/app/saved-jobs.mjs `jobFields`,
/// `readSavedJobs`, `saveJob`, `readJobStages`, `setJobStage`), kept in one file in the web's two
/// formats (`wsp-resume-saved-jobs:v1` and `wsp-resume-job-stages:v1`), so the web view's lists can
/// be brought over as they are. A file that can't be read is kept untouched, as the web keeps its
/// stored jobs, and saving waits until it reads again.
@MainActor @Observable final class ResumeSavedJobs {
    static let shared = ResumeSavedJobs(folder: StoreFiles.folder)

    /// `MAX_SAVED_JOBS`.
    static let maxJobs = 100
    /// `JOB_STAGES`.
    static let stages = ["Saved", "Applied", "Interviewing", "Offer", "Closed"]

    private(set) var jobs: [JSONValue] = []
    /// Job id → `{stage, stageAt}`.
    private(set) var stageMap: [String: JSONValue] = [:]
    /// The web's message when the stored jobs can't be opened.
    private(set) var problem: String?

    @ObservationIgnored private let writer: StoreWriter<JSONValue>?
    private nonisolated static let logger = Logger(subsystem: "WSPPrep", category: "resume-saved-jobs")

    init(folder: URL?) {
        let url = folder?.appending(path: "resume-saved-jobs.json")
        writer = url.map { StoreWriter(url: $0, logger: Self.logger, warning: "Saved jobs storage unavailable; changes remain in memory.", encode: { $0.encoded() }) }
        guard let url, let data = try? Data(contentsOf: url) else { return }
        guard let stored = JSONValue.decoded(data), let jobs = Self.read(stored["savedJobs"]) else {
            problem = "Saved jobs could not be opened. Your stored jobs have been kept. Reload the page to try again."
            return
        }
        self.jobs = jobs
        stageMap = Self.readStages(stored["jobStages"]) ?? [:]
    }

    /// `jobFields`: the job's checked title, company and description, and its posting when it has one.
    static func fields(_ value: JSONValue) throws -> JSONValue {
        var job: [String: JSONValue] = [:]
        for (field, limit, label) in [("role", 200, "job title"), ("company", 200, "company"), ("jobText", 30_000, "job description")] {
            guard let text = value[field]?.textValue, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, text.utf16.count <= limit else {
                throw ResumeError("invalid-job", "Enter a \(label) of up to \(limit.formatted(.number.locale(Locale(identifier: "en_US")))) characters.")
            }
            job[field] = .string(text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        if (job["jobText"]?.textValue ?? "").utf16.count < 30 {
            throw ResumeError("invalid-job", "Include the responsibilities and requirements in the job description.")
        }
        if let link = value["url"]?.textValue, !link.isEmpty {
            guard let url = URL(string: link), url.scheme == "https", let host = url.host(), url.user == nil, url.password == nil, url.port == nil,
                  link.count <= 4000, host.range(of: #"^[a-z0-9-]+\.wd[0-9]+\.myworkdayjobs\.com$"#, options: .regularExpression) != nil || postingHosts.contains(host)
            else { throw ResumeError("invalid-job", "The original job posting link is invalid.") }
            guard let location = value["location"]?.textValue, location.count <= 300, ["ib", "pe"].contains(value.text("firmType")) else {
                throw ResumeError("invalid-job", "The job posting details are invalid.")
            }
            job["url"] = .string(url.absoluteString)
            job["location"] = .string(location)
            job["firmType"] = .string(value.text("firmType"))
        }
        return .object(job)
    }

    /// saved-jobs.mjs's allowed posting hosts.
    static let postingHosts: Set<String> = [
        "job-boards.greenhouse.io", "jobs.lever.co", "jobs.ashbyhq.com", "morganstanley.tal.net", "higher.gs.com", "jobs.ubs.com",
        "www.ubs.com", "jobs.citi.com", "careers.bankofamerica.com", "www.morganstanley.com", "www.jpmorganchase.com",
        "careers.jpmorgan.com", "jpmc.fa.oraclecloud.com", "search.jobs.barclays", "jobs.barclays", "careers.db.com", "evercore.tal.net",
        "www.evercore.com", "mkleinandcompany.com", "www.mkleinandcompany.com", "www.greenhill.com", "www.mizuhogroup.com",
        "www.centerviewpartners.com", "centerviewpartners.com", "www.pjtpartners.com", "ftpartners.com", "boards.greenhouse.io",
        "www.lazard.com", "icbpjb.fa.ocs.oraclecloud.com", "qatalyst.com", "www.qatalyst.com", "www.ardeapartners.com",
        "www.rothschildandco.com", "www.moelis.com", "pwpartners.com", "liontree.com", "raine.com", "www.goldmansachs.com",
    ]

    /// `readSavedJobs`: the stored list, or nil when it isn't the web's version 1.
    static func read(_ value: JSONValue?) -> [JSONValue]? {
        guard let value else { return [] }
        guard value["version"]?.integerValue == 1, let items = value["jobs"]?.items, items.count <= maxJobs else { return nil }
        var ids = Set<String>()
        var jobs: [JSONValue] = []
        for item in items {
            let id = item.text("id"), updated = item.text("updatedAt")
            guard !id.isEmpty, id.count <= 100, !ids.contains(id), !updated.isEmpty, updated.count <= 40, Self.date(updated) != nil,
                  var job = try? fields(item)
            else { return nil }
            ids.insert(id)
            job["id"] = .string(id)
            job["updatedAt"] = .string(updated)
            jobs.append(job)
        }
        return jobs
    }

    /// `readJobStages`.
    static func readStages(_ value: JSONValue?) -> [String: JSONValue]? {
        guard let value else { return [:] }
        guard value["version"]?.integerValue == 1, let stages = value["stages"]?.fields, stages.count <= maxJobs else { return nil }
        for (id, entry) in stages {
            guard !id.isEmpty, id.count <= 100, entry.fields?.count == 2, Self.stages.contains(entry.text("stage")),
                  Self.date(entry.text("stageAt")) != nil
            else { return nil }
        }
        return stages
    }

    /// `Date.parse` for the ISO dates the web writes.
    static func date(_ text: String) -> Date? {
        (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text))
    }

    /// `jobStage`: a job without an entry is Saved.
    func stage(_ id: String) -> String { stageMap[id]?.text("stage") ?? "Saved" }

    /// `saveJob`: adds the job, or updates the same job (`id`, or the same title, company and text).
    @discardableResult
    func save(_ value: JSONValue, id: String = "") throws -> JSONValue {
        if let problem { throw ResumeError("unreadable", problem) }
        var job = try Self.fields(value)
        let existing = id.isEmpty
            ? jobs.first { $0["role"] == job["role"] && $0["company"] == job["company"] && $0["jobText"] == job["jobText"] }
            : jobs.first { $0.nodeID == id }
        if !id.isEmpty, existing == nil {
            throw ResumeError("changed", "This saved job changed in another window. Choose it again from the job list.")
        }
        if existing == nil, jobs.count >= Self.maxJobs {
            throw ResumeError("limit", "You have \(Self.maxJobs) saved jobs. Use an existing job to tailor this resume.")
        }
        job["id"] = .string(existing?.nodeID ?? UUID().uuidString.lowercased())
        job["updatedAt"] = .string(ResumeLibrary.now())
        jobs = [job] + jobs.filter { $0.nodeID != job.nodeID }
        persist()
        return job
    }

    /// `setJobStage`: stages of jobs no longer saved are dropped.
    func setStage(_ id: String, _ stage: String) throws {
        if let problem { throw ResumeError("unreadable", problem) }
        guard Self.stages.contains(stage) else { throw ResumeError("invalid-stage", "Choose Saved, Applied, Interviewing, Offer or Closed.") }
        let ids = Set(jobs.map(\.nodeID))
        guard ids.contains(id) else { throw ResumeError("changed", "This saved job changed in another window. Choose it again from the job list.") }
        var next = stageMap.filter { ids.contains($0.key) }
        next[id] = .object(["stage": .string(stage), "stageAt": .string(ResumeLibrary.now())])
        stageMap = next
        persist()
    }

    /// The web view's saved jobs and stages (RB-33, `ResumeWebImport`), when the app has none of
    /// its own and they read as the web's version 1. True when they were taken.
    func adopt(saved: JSONValue?, stages: JSONValue?) -> Bool {
        guard problem == nil, jobs.isEmpty, let saved, let list = Self.read(saved), !list.isEmpty else { return false }
        let ids = Set(list.map(\.nodeID))
        jobs = list
        stageMap = (Self.readStages(stages) ?? [:]).filter { ids.contains($0.key) }
        persist()
        return true
    }

    /// The two lists in the web's formats, as one file.
    var stored: JSONValue {
        .object([
            "savedJobs": .object(["version": .number(1), "jobs": .array(jobs)]),
            "jobStages": .object(["version": .number(1), "stages": .object(stageMap)]),
        ])
    }

    private func persist() { writer?.save(stored) }

    /// Writes any save still on its way (the shell's scene-phase flush).
    func flush() { writer?.flush() }
}

/// The job catalog's rules (app.js `jobCityFilters`, `jobCities`, `jobTitleLevel`, `renderSavedJobs`).
enum ResumeJobCatalog {
    /// The web's job sources.
    enum Scope: String, CaseIterable, Identifiable {
        case all, ib, pe, saved
        var id: Self { self }
        var label: String {
            switch self {
            case .all: "All jobs"
            case .ib: "Investment banking"
            case .pe: "Private equity"
            case .saved: "Saved jobs"
            }
        }
    }

    /// `jobCityFilters`.
    static let cityFilters: [(name: String, pattern: String)] = [
        ("New York", #"\b(?:new york|nyc|manhattan)\b"#), ("Chicago", #"\bchicago\b"#), ("Boston", #"\bboston\b"#),
        ("San Francisco", #"\b(?:san francisco|sf)\b"#), ("Los Angeles", #"\blos angeles\b"#), ("Houston", #"\bhouston\b"#),
        ("London", #"\blondon\b"#), ("Paris", #"\bparis\b"#), ("Frankfurt", #"\bfrankfurt\b"#), ("Toronto", #"\btoronto\b"#),
        ("Hong Kong", #"\bhong kong\b"#), ("Singapore", #"\bsingapore\b"#),
    ]

    static let levels = ["Intern / student", "Analyst", "Associate", "Vice president", "Director", "Managing director", "Other roles"]

    /// The company groups, in the web's order.
    static let groups: [(key: String, label: String)] = [
        ("bb", "Bulge brackets"), ("eb", "Elite boutiques"), ("mm", "Middle-market banks"), ("ib", "Other investment banks"),
        ("pe", "Private equity"), ("saved", "Saved companies"),
    ]

    /// Compiled once: the feed holds over a thousand openings, and the list asks each of them its
    /// city and level on every change, which compiling the patterns each time made take seconds.
    private static func compiled(_ pattern: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: .caseInsensitive)
    }

    private static func matches(_ text: String, _ regex: NSRegularExpression?) -> Bool {
        regex?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static let cityRules = cityFilters.map { (name: $0.name, regex: compiled($0.pattern)) }

    private static let levelRules: [(name: String, regex: NSRegularExpression?)] = [
        ("Intern / student", #"\b(?:intern(?:ship)?|summer|graduate|apprentice)\b"#), ("Managing director", #"\bmanaging director\b"#),
        ("Vice president", #"\b(?:vice president|vp)\b"#), ("Director", #"\bdirector\b"#), ("Associate", #"\bassociate\b"#),
        ("Analyst", #"\banalyst\b"#),
    ].map { (name: $0.0, regex: compiled($0.1)) }

    static func cities(_ job: JSONValue) -> [String] {
        let location = job.text("location")
        return cityRules.filter { matches(location, $0.regex) }.map(\.name)
    }

    static func level(_ job: JSONValue) -> String {
        let role = job.text("role")
        return levelRules.first { matches(role, $0.regex) }?.name ?? "Other roles"
    }

    /// The company's group, from the sources, then the jobs.
    static func group(_ company: String, sources: [JSONValue], jobs: [JSONValue]) -> String {
        if let group = sources.first(where: { $0.text("company") == company })?.text("group"), !group.isEmpty { return group }
        let job = jobs.first { $0.text("company") == company }
        if let group = job?.text("group"), !group.isEmpty { return group }
        if let type = job?.text("firmType"), !type.isEmpty { return type }
        return "saved"
    }

    /// Every company's group in one pass (what `group` answers one company at a time, in the same
    /// order of precedence: the sources, then the first job of the company).
    static func groups(sources: [JSONValue], jobs: [JSONValue]) -> [String: String] {
        var result: [String: String] = [:]
        for source in sources.reversed() where !source.text("group").isEmpty { result[source.text("company")] = source.text("group") }
        var seen: Set<String> = []
        for job in jobs {
            let company = job.text("company")
            guard seen.insert(company).inserted, result[company] == nil else { continue }
            let group = job.text("group"), type = job.text("firmType")
            result[company] = !group.isEmpty ? group : !type.isEmpty ? type : "saved"
        }
        return result
    }

    /// The filtered list: the web's search (every word in title, company or location), location,
    /// level and company (or company group), with openings ranked as the web ranks them.
    static func visible(_ jobs: [JSONValue], scope: Scope, sources: [JSONValue], query: String, city: String,
                        level: String, company: String) -> [JSONValue] {
        let terms = query.lowercased().split(whereSeparator: \.isWhitespace)
        let groupOf = groups(sources: sources, jobs: jobs)
        func group(_ job: JSONValue) -> String { groupOf[job.text("company")] ?? "saved" }
        let shown = jobs.filter { job in
            (city.isEmpty || cities(job).contains(city)) && (level.isEmpty || self.level(job) == level)
                && (company.isEmpty || (company.hasPrefix("group:") ? group(job) == String(company.dropFirst(6)) : job.text("company") == company))
                && terms.allSatisfy { "\(job.text("role")) \(job.text("company")) \(job.text("location"))".lowercased().contains($0) }
        }
        guard scope != .saved else { return shown }
        // Each opening's rank is worked out once; a comparator doing it would repeat it for every pair.
        let ranked = shown.map { job -> (job: JSONValue, priority: Int) in
            let level = self.level(job)
            return (job, (["bb", "eb", "mm"].contains(group(job)) ? 8 : 0)
                + (level == "Intern / student" ? 4 : 0) + (level == "Analyst" ? 2 : 0) + (cities(job).isEmpty ? 0 : 1))
        }
        return ranked.sorted { a, b in
            if a.priority != b.priority { return a.priority > b.priority }
            if a.job.text("company") != b.job.text("company") { return a.job.text("company").localizedCompare(b.job.text("company")) == .orderedAscending }
            return a.job.text("role").localizedCompare(b.job.text("role")) == .orderedAscending
        }.map(\.job)
    }

    /// `#clone-job-count`.
    static func count(_ count: Int, scope: Scope, city: String) -> String {
        "\(count) \(count == 1 ? "job" : "jobs")\(scope == .saved ? " saved" : city.isEmpty ? " · All cities" : " · \(city)")"
    }

    /// The tailoring toast: what changed, then the engine's notes.
    static func tailored(_ result: JSONValue) -> String {
        let bullets = result["changes"]?["rewrittenBullets"]?.integerValue ?? 0
        let lists = result["changes"]?["reorderedGroups"]?.integerValue ?? 0
        let done = [bullets > 0 ? "\(bullets) bullet\(bullets > 1 ? "s" : "") reworded" : nil,
                    lists > 0 ? "\(lists) list\(lists > 1 ? "s" : "") reordered" : nil].compactMap { $0 }.joined(separator: ", ")
        let notes = (result["warnings"]?.items ?? []).compactMap(\.textValue).filter { !$0.hasPrefix("AI found no safe") }
        return ([done.isEmpty ? "Copy created. AI found no supported content changes for this job." : "Your tailored copy is ready: \(done)."] + notes)
            .joined(separator: " ")
    }
}

extension ResumeLibrary {
    /// `cloneCurrent` with the engine's tailored sections: a tailored copy of `sourceID` for the
    /// job, opened, and saved as "AI-tailored copy created". Refused when the source changed while
    /// the engine worked.
    @discardableResult
    func addTailored(from source: JSONValue, candidate: JSONValue, role: String, company: String, jobText: String) throws -> JSONValue {
        guard let base = resume(source.nodeID) else { throw ResumeError("not-found", "This resume is no longer in the library.") }
        guard base["documentRef"] == nil else {
            throw ResumeError("document-editor-required", "Duplicate this complete document through the Docs editor to preserve its contents.")
        }
        guard base == source, candidate.nodeID == base.nodeID, candidate["revision"] == base["revision"], let sections = candidate["sections"] else {
            throw ResumeError("changed", "The resume changed while tailoring. Nothing was applied. Try again with the latest version.")
        }
        var copy = base
        copy["sections"] = sections
        copy["id"] = .string(Self.uid("resume"))
        copy["kind"] = .string(role.isEmpty && company.isEmpty ? "copy" : "tailored")
        copy["baseResumeId"] = .string(base.nodeID)
        let title = base.text("title")
        let name = title.replacingOccurrences(of: #" — .*$"#, with: "", options: .regularExpression)
        copy["title"] = .string(company.isEmpty && role.isEmpty ? "\(title) — Copy" : "\(name) — \(company.isEmpty ? role : company)")
        var target = copy["target"] ?? .object([:])
        target["role"] = .string(role)
        target["company"] = .string(company)
        target["jobText"] = .string(jobText)
        copy["target"] = target
        copy["source"] = .object(["kind": .string("clone"), "label": .string("Cloned from \(title)"), "needsReview": .bool(false)])
        copy["createdAt"] = .string(Self.now())
        copy["revision"] = .number(0)
        let added = try add(copy)
        try saveVersion("AI-tailored copy created")
        return added
    }
}
