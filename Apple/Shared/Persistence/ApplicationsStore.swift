import Foundation
import Observation

/// src/data/applications.ts. The student's applications (the Applications tracker): each firm and
/// program they're applying to, where it stands, the dates and details they've found, the posting
/// and their notes, and the banks they follow (starred, whose dates show on Home). One copy for the
/// whole app (Observation re-renders whoever reads `applications`), checked item by item on every
/// read, so one damaged entry never costs the others.
///
/// Saved to UserDefaults under the web's key `applications`, as the web's JSON text
/// (`{"v":2,"items":[…]}`). A saved entry is checked as the web checks it: no usable id or firm drops
/// the entry; any other wrong field falls back to empty (an unknown status reads as Not Applied, an
/// unknown program as the first tab, a date that isn't a real calendar day or a link that isn't an
/// http(s) address as none); an id seen twice keeps its first entry; at most 500 are kept. A
/// first-version entry (no program, which this app wrote before 2026-10-29 as the web did before
/// its tracker had programs) goes under the first tab and keeps its "next date" in its notes. Text
/// that isn't JSON is set aside under `applications-unreadable` before anything is written over it.
/// With no defaults (previews) the list still applies for this run, as the web's does when storage
/// is blocked.
///
/// What differs from the web, and why: the web re-reads the saved text before each change so two
/// open tabs keep each other's entries; one native process has one store (every window shares it),
/// so a change starts from the list in memory.
///
/// For Home (src/lib/applicationDates.ts): `applications` (each with `starred`, `opens`, `closes`,
/// `stage.isInterviewing`, `program`), `setDate(_:of:firm:entry:)` and `clearDate(_:entry:)`, and
/// `ApplicationsStore.openStatus` / `dayLabel` for what a date means.
@MainActor @Observable final class ApplicationsStore {
    static let shared = ApplicationsStore(defaults: StoreFiles.defaults)

    nonisolated static let KEY = "applications"
    nonisolated static let UNREADABLE = "applications-unreadable"
    /// applications.ts `FIELD_LIMITS`.
    nonisolated static let FIELD_LIMITS = (
        firm: 80, role: 120, latest: 80, locations: 120, link: 500, notes: 2000, count: 500
    )

    /// applications.ts `currentApplications()` / `useApplications()`, in the order they were added.
    private(set) var applications: [JobApplication]

    /// nil keeps everything in memory (previews).
    private let defaults: UserDefaults?

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        applications = Self.load(defaults)
    }

    // MARK: Changing the list

    /// applications.ts `saveApplication`: adds an application (no id) or replaces the one with this
    /// id (added again if it was removed meanwhile). Returns what was saved, or nil when it has no
    /// firm, its link isn't an http(s) address, its id can't be one, or there are already 500.
    @discardableResult
    func save(_ draft: ApplicationDraft, now: Double = Progress.now()) -> JobApplication? {
        guard let link = Self.cleanLink(draft.link) else { return nil }
        var draft = draft
        draft.link = link
        guard let saved = Self.make(draft, id: draft.id ?? Self.newId(now), updated: now) else { return nil }
        if let index = applications.firstIndex(where: { $0.id == saved.id }) {
            applications[index] = saved
        } else if applications.count < Self.FIELD_LIMITS.count {
            applications.append(saved)
        } else {
            return nil
        }
        persist()
        return saved
    }

    /// applications.ts `removeApplication`.
    func remove(_ id: String) {
        applications.removeAll { $0.id == id }
        persist()
    }

    /// The student's entry at a firm in a program (the first, when there are several).
    func entry(at firm: String, in program: ApplicationProgram) -> JobApplication? {
        let key = Firms.key(firm)
        return applications.first { $0.program == program && Firms.key($0.firm) == key }
    }

    /// applications.ts `toggleStar`: follows a firm in a program, or stops; its entry is made when
    /// the student has none yet. `app` is the entry itself, for a row of a firm that has several.
    @discardableResult
    func toggleStar(_ firm: String, in program: ApplicationProgram, app: JobApplication? = nil) -> JobApplication? {
        var draft = (app ?? entry(at: firm, in: program)).map(ApplicationDraft.init) ?? ApplicationDraft(firm: firm, program: program)
        draft.starred.toggle()
        return save(draft)
    }

    /// Applications.tsx `ApplicationRow`'s `setStage`: a row's status, set where it is. Back to Not
    /// Applied with nothing else written, a listed firm's entry goes: the row is as it was.
    func setStage(_ stage: ApplicationStage, firm: String, in program: ApplicationProgram, app: JobApplication?) {
        guard let app else {
            if stage != .notApplied { save(ApplicationDraft(firm: firm, program: program, stage: stage)) }
            return
        }
        guard stage != app.stage else { return }
        if stage == .notApplied, Firms.listed(firm) != nil, !app.hasDetails {
            remove(app.id)
        } else {
            var draft = ApplicationDraft(app)
            draft.stage = stage
            save(draft)
        }
    }

    // MARK: Home's dates (src/lib/applicationDates.ts)

    /// applicationDates.ts `saveApplication`: a date on Home. Editing one (`entry` and the `kind` it
    /// was) moves it onto `kind` and may rename the firm; a new one goes on the firm's entry in the
    /// first program when there is one (matched by name, case aside), so the tracker shows one row
    /// for it, or on a new entry there.
    @discardableResult
    func setDate(_ date: String, of kind: ApplicationDateKind, firm: String,
                 entry: (id: String, kind: ApplicationDateKind)? = nil) -> JobApplication? {
        let name = Utils.trim(firm)
        let found = entry.flatMap { e in applications.first { $0.id == e.id } }
        let first = ApplicationProgram.allCases[0]
        var draft = (found ?? applications.first { $0.program == first && $0.firm.lowercased() == name.lowercased() })
            .map(ApplicationDraft.init) ?? ApplicationDraft(firm: name, program: first)
        if found != nil, let old = entry?.kind {
            draft.firm = name
            draft[old] = nil
        }
        draft[kind] = date
        return save(draft)
    }

    /// applicationDates.ts `removeApplication`: clears that date and leaves the rest of the entry.
    func clearDate(_ kind: ApplicationDateKind, entry id: String) {
        guard let app = applications.first(where: { $0.id == id }) else { return }
        var draft = ApplicationDraft(app)
        draft[kind] = nil
        save(draft)
    }

    /// `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 8)}`.
    private nonisolated static func newId(_ now: Double) -> String {
        let digits = Array("0123456789abcdefghijklmnopqrstuvwxyz")
        let random = String((0..<6).map { _ in digits.randomElement()! })
        return "\(String(Int(now), radix: 36))-\(random)"
    }

    // MARK: Reading and writing the saved text

    /// applications.ts `fromDisk()`: the saved list. Text that isn't JSON is copied to
    /// `applications-unreadable` first, so the next save can't lose it.
    private static func load(_ defaults: UserDefaults?) -> [JobApplication] {
        guard let text = defaults?.string(forKey: KEY), !text.isEmpty else { return [] }
        guard let saved = Progress.parse(Data(text.utf8)) else {
            defaults?.set(text, forKey: UNREADABLE)
            return []
        }
        return read(saved)
    }

    private struct Saved: Encodable {
        let v = 2
        let items: [JobApplication]
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(Saved(items: applications)) else { return }
        defaults?.set(String(decoding: data, as: UTF8.self), forKey: Self.KEY)
    }

    // MARK: Checking what's saved

    /// applications.ts `readApplications`: the saved `{ v: 2, items }` (or v1), each item checked.
    nonisolated static func read(_ saved: Progress.Raw?) -> [JobApplication] {
        guard let list = saved?["items"]?.arrayValue else { return [] }
        var seen = Set<String>()
        var out: [JobApplication] = []
        for x in list {
            guard let item = item(x), seen.insert(item.id).inserted else { continue }
            out.append(item)
            if out.count == FIELD_LIMITS.count { break }
        }
        return out
    }

    /// applications.ts `readItem`: one saved entry, or nil when it can't be one (no id or no firm). A
    /// first-version entry has no program (it goes under the first tab) and may have a "next date",
    /// kept in its notes.
    private nonisolated static func item(_ x: Progress.Raw) -> JobApplication? {
        guard case .object(let o) = x else { return nil }
        let date = { (key: String) in dateOrNull(o[key]?.stringValue) }
        var notes = o["notes"]?.stringValue ?? ""
        if o["program"] == nil, let next = date("next") {
            notes += "\(notes.isEmpty ? "" : "\n")Next date: \(next)"
        }
        let draft = ApplicationDraft(
            firm: o["firm"]?.stringValue ?? "",
            program: o["program"]?.stringValue.flatMap(ApplicationProgram.init(rawValue:)) ?? ApplicationProgram.allCases[0],
            role: o["role"]?.stringValue ?? "",
            stage: o["stage"]?.stringValue.flatMap(ApplicationStage.init(rawValue:)) ?? .notApplied,
            opens: date("opens"), closes: date("closes"), lastYear: date("lastYear"), applied: date("applied"),
            latest: o["latest"]?.stringValue ?? "",
            locations: o["locations"]?.stringValue ?? "",
            coverLetter: o["coverLetter"]?.stringValue.flatMap(CoverLetter.init(rawValue:)),
            link: cleanLink(o["link"]?.stringValue) ?? "",
            notes: notes,
            starred: o["starred"]?.boolValue == true
        )
        return make(draft, id: o["id"]?.stringValue ?? "", updated: o["updated"]?.numberValue ?? 0)
    }

    /// The checks `readItem` makes of any entry, saved or about to be.
    private nonisolated static func make(_ d: ApplicationDraft, id: String, updated: Double) -> JobApplication? {
        let firm = str(d.firm, FIELD_LIMITS.firm)
        guard isId(id), !firm.isEmpty else { return nil }
        return JobApplication(
            id: id, firm: firm, program: d.program, role: str(d.role, FIELD_LIMITS.role), stage: d.stage,
            opens: dateOrNull(d.opens), closes: dateOrNull(d.closes), lastYear: dateOrNull(d.lastYear),
            applied: dateOrNull(d.applied), latest: str(d.latest, FIELD_LIMITS.latest),
            locations: str(d.locations, FIELD_LIMITS.locations), coverLetter: d.coverLetter,
            link: cleanLink(d.link) ?? "", notes: Progress.slice(d.notes, FIELD_LIMITS.notes),
            starred: d.starred, updated: updated.isFinite ? max(0, updated) : 0
        )
    }

    /// `str(x, max)`: trimmed, then cut to `max` UTF-16 units.
    private nonisolated static func str(_ text: String, _ max: Int) -> String {
        Progress.slice(Utils.trim(text), max)
    }

    /// `/^[\w-]{1,64}$/`: ASCII letters, digits, `_` and `-`.
    private nonisolated static func isId(_ id: String) -> Bool {
        let bytes = id.utf8
        return (1...64).contains(bytes.count) && bytes.allSatisfy {
            ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x41 && $0 <= 0x5A) || ($0 >= 0x61 && $0 <= 0x7A) || $0 == 0x5F || $0 == 0x2D
        }
    }

    // MARK: Open or not

    /// applications.ts `openStatus`: open from its opening day through its closing day, upcoming
    /// before it opens, closed after it closes; unknown without an opening day (a closing day alone
    /// doesn't say it has opened). `today` is `YYYY-MM-DD`.
    enum OpenStatus: Sendable { case open, upcoming, closed, unknown }

    nonisolated static func openStatus(opens: String?, closes: String?, today: String = Activity.dayKey(Progress.now())) -> OpenStatus {
        if let closes, closes < today { return .closed }
        if let opens, opens > today { return .upcoming }
        return opens != nil ? .open : .unknown
    }

    /// applications.ts `recentlyOpened`: open, and opened in the last week.
    nonisolated static func recentlyOpened(opens: String?, closes: String?, today: String = Activity.dayKey(Progress.now())) -> Bool {
        guard openStatus(opens: opens, closes: closes, today: today) == .open, let opens else { return false }
        let parts = today.split(separator: "-").compactMap { Int($0) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        guard parts.count == 3,
              let weekAgo = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2] - 7))
        else { return false }
        return opens > Activity.dayKey(weekAgo.timeIntervalSince1970 * 1000)
    }

    /// applications.ts `dayLabel`: "23 Oct 26", one width for every date so the columns line up.
    nonisolated static func dayLabel(_ date: String) -> String {
        let parts = date.split(separator: "-").compactMap { Int($0) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        guard parts.count == 3, let day = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return date }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "dd MMM yy"
        return formatter.string(from: day)
    }

    /// applications.ts `placesOf`: the places in an entry's locations, split where several are listed.
    nonisolated static func placesOf(_ locations: String) -> [String] {
        locations.split(whereSeparator: { ",;/".contains($0) }).map { Utils.trim(String($0)) }.filter { !$0.isEmpty }
    }


    // MARK: Dates

    /// applications.ts `dateOrNull`: a real calendar day as `YYYY-MM-DD`, or nil. Years 0 to 99 are
    /// not days here, as on the web (`Date.UTC` reads them as 1900 to 1999, so the check fails).
    nonisolated static func dateOrNull(_ x: String?) -> String? {
        guard let x else { return nil }
        let units = Array(x.utf16)
        guard units.count == 10 else { return nil }
        for (i, u) in units.enumerated() {
            let ok = i == 4 || i == 7 ? u == 0x2D : (0x30...0x39).contains(u)
            if !ok { return nil }
        }
        let parts = x.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, parts[0] >= 100, (1...12).contains(parts[1]),
              (1...daysIn(month: parts[1], of: parts[0])).contains(parts[2])
        else { return nil }
        return x
    }

    private nonisolated static func daysIn(month: Int, of year: Int) -> Int {
        switch month {
        case 2: year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }

    // MARK: Posting links

    /// applications.ts `cleanLink`: a posting's address as the student typed it, made openable:
    /// "https://" is added when there's no scheme. "" for nothing typed, nil for anything that isn't an
    /// http(s) address (javascript:, mailto:, spaces, no dot in the host…).
    ///
    /// The web builds the result with `new URL(…).href`. This writes the same parts: lowercase scheme
    /// and host (an international name as punycode), no default port, "/" for an empty path, "." and
    /// ".." segments resolved, and the path, query and fragment percent-encoded as the URL standard
    /// does. It leaves out what a posting never needs: a host with a "%" or in brackets is refused.
    nonisolated static func cleanLink(_ x: String?) -> String? {
        let text = Utils.trim(x ?? "")
        if text.isEmpty { return "" }
        if text.utf16.count > FIELD_LIMITS.link || text.unicodeScalars.contains(where: Utils.isJSSpace) { return nil }
        let hasScheme = text.prefixMatch(of: /[A-Za-z][A-Za-z0-9+.\-]*:/) != nil
        return href(hasScheme ? text : "https://" + text)
    }

    /// `new URL(spec).href` for an http(s) address, or nil.
    private nonisolated static func href(_ spec: String) -> String? {
        guard let colon = spec.firstIndex(of: ":") else { return nil }
        let scheme = spec[..<colon].lowercased()
        guard scheme == "http" || scheme == "https" else { return nil }
        // A special scheme ignores any slashes before the host.
        var rest = spec[spec.index(after: colon)...].drop { $0 == "/" || $0 == "\\" }
        var fragment = ""
        if let hash = rest.firstIndex(of: "#") {
            fragment = "#" + encode(rest[rest.index(after: hash)...], Set("\"<>`"))
            rest = rest[..<hash]
        }
        var query = ""
        if let mark = rest.firstIndex(of: "?") {
            query = "?" + encode(rest[rest.index(after: mark)...], Set("\"<>'"))
            rest = rest[..<mark]
        }
        // Before the query, "\" is "/" too.
        let address = rest.replacingOccurrences(of: "\\", with: "/")
        let end = address.firstIndex(of: "/") ?? address.endIndex
        var hostPort = address[..<end]
        let path = address[end...]

        var credentials = ""
        if let at = hostPort.lastIndex(of: "@") {
            credentials = encode(hostPort[..<at], Set("\"<>`{}/;=[]^|")) + "@"
            hostPort = hostPort[hostPort.index(after: at)...]
        }
        var host = hostPort
        var port = ""
        if let portColon = hostPort.lastIndex(of: ":") {
            host = hostPort[..<portColon]
            let digits = hostPort[hostPort.index(after: portColon)...]
            guard digits.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }), digits.count <= 5 else { return nil }
            if let n = Int(digits) {
                guard n <= 65535 else { return nil }
                if n != (scheme == "http" ? 80 : 443) { port = ":\(n)" }
            }
        }
        guard let ascii = asciiHost(String(host)), ascii.contains(".") else { return nil }
        let encodedPath = path.isEmpty ? "/" : encode(Substring(resolvingDots(path)), Set("\"<>`{}"))
        return "\(scheme)://\(credentials)\(ascii)\(port)\(encodedPath)\(query)\(fragment)"
    }

    /// A path ("/a/./b/../c") with its "." and ".." segments resolved ("/a/c"), also when a dot is
    /// written "%2e".
    private nonisolated static func resolvingDots(_ path: Substring) -> String {
        var out: [Substring] = []
        let parts = path.dropFirst().split(separator: "/", omittingEmptySubsequences: false)
        for (index, part) in parts.enumerated() {
            let isLast = index == parts.count - 1
            switch part.lowercased() {
            case "..", ".%2e", "%2e.", "%2e%2e":
                if !out.isEmpty { out.removeLast() }
                if isLast { out.append("") }
            case ".", "%2e":
                if isLast { out.append("") }
            default:
                out.append(part)
            }
        }
        return "/" + out.joined(separator: "/")
    }

    /// The host as the URL standard keeps it: lowercase ASCII (an international name as punycode),
    /// or nil when it's empty, can't be converted, or holds a character a host can't.
    private nonisolated static func asciiHost(_ host: String) -> String? {
        let forbidden = Set(" #%/:<>?@[\\]^|\u{7F}")
        guard !host.isEmpty,
              !host.unicodeScalars.contains(where: { $0.value < 0x20 || forbidden.contains(Character($0)) })
        else { return nil }
        let lower = host.lowercased()
        if lower.unicodeScalars.allSatisfy(\.isASCII) { return lower }
        guard let converted = URLComponents(string: "https://\(lower)/")?.encodedHost,
              converted.unicodeScalars.allSatisfy(\.isASCII)
        else { return nil }
        return converted.lowercased()
    }

    /// Percent-encodes what the URL standard does in a part: controls, space, anything outside ASCII
    /// and the `extra` characters, as uppercase UTF-8 bytes. Escapes already there stay.
    private nonisolated static func encode(_ text: Substring, _ extra: Set<Character>) -> String {
        let hex = Array("0123456789ABCDEF")
        var out = ""
        for byte in text.utf8 {
            if byte <= 0x20 || byte >= 0x7F || extra.contains(Character(Unicode.Scalar(byte))) {
                out.append("%")
                out.append(hex[Int(byte >> 4)])
                out.append(hex[Int(byte & 15)])
            } else {
                out.unicodeScalars.append(Unicode.Scalar(byte))
            }
        }
        return out
    }
}

// MARK: - The model

/// applications.ts `PROGRAMS`: the recruiting programs, one tab each in the tracker.
enum ApplicationProgram: String, CaseIterable, Identifiable, Codable, Sendable {
    case sa2027 = "sa-2027"
    case ft2027 = "ft-2027"
    case sa2028 = "sa-2028"
    case ft2028 = "ft-2028"
    case insight

    var id: String { rawValue }

    var label: String {
        switch self {
        case .sa2027: "Summer Analyst 2027"
        case .ft2027: "Full-Time Programs 2027"
        case .sa2028: "Summer Analyst 2028"
        case .ft2028: "Full-Time Programs 2028"
        case .insight: "Insight Programs"
        }
    }
}

/// Where an application stands, in the order a bank's process runs, then the two ways it ends early
/// and Not Applied (every firm's default) last. applications.ts `STAGES`; the raw values are the
/// web's ids, which keep their meaning across renames (a Superday is the Assessment Centre).
enum ApplicationStage: String, CaseIterable, Identifiable, Sendable {
    case interested
    case applied
    case onlineTest = "online-test"
    case caseStudy = "case-study"
    case hirevue
    case phone
    case video
    case interview
    case superday
    case offer
    case rejected
    case notInterested = "not-interested"
    case notApplied = "not-applied"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .interested: "Interested"
        case .applied: "Application Submitted"
        case .onlineTest: "Online Assessment"
        case .caseStudy: "Case Study"
        case .hirevue: "HireVue"
        case .phone: "Telephone Interview"
        case .video: "Video Interview"
        case .interview: "Face-to-face Interview"
        case .superday: "Assessment Centre"
        case .offer: "Offer Received"
        case .rejected: "Rejected"
        case .notInterested: "Not Interested"
        case .notApplied: "Not Applied"
        }
    }

    /// applicationDates.ts `INTERVIEWING`: the statuses that mean the student is interviewing there.
    var isInterviewing: Bool { [.phone, .video, .interview, .superday].contains(self) }
}

/// applications.ts `COVER_LETTER`; none is the web's ''.
enum CoverLetter: String, CaseIterable, Identifiable, Sendable {
    case required
    case notRequired = "not-required"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .required: "Required"
        case .notRequired: "Not required"
        }
    }
}

/// An entry's two dates Home shows (applicationDates.ts `kind`).
enum ApplicationDateKind: String, Sendable {
    case opens, closes
}

/// applications.ts `Application`.
struct JobApplication: Identifiable, Hashable, Encodable, Sendable {
    var id: String
    var firm: String
    var program: ApplicationProgram
    /// The program's name at the firm, e.g. "Investment Banking Summer Analyst" ("" when not given).
    var role: String
    var stage: ApplicationStage
    /// YYYY-MM-DD, or nil: when applications open and close, when they opened last year, and the
    /// day the student applied.
    var opens: String?
    var closes: String?
    var lastYear: String?
    var applied: String?
    /// How far the firm's process has got, in the student's words ("First-round interviews").
    var latest: String
    /// Where the program is, as typed: "New York, London".
    var locations: String
    var coverLetter: CoverLetter?
    /// The posting, an http(s) address ("" when not given).
    var link: String
    var notes: String
    /// A bank the student follows: its dates show on Home. Saved only when on.
    var starred: Bool
    /// When it last changed (ms since 1970).
    var updated: Double

    /// Anything written beyond the firm, program and status (Applications.tsx `setStage`'s `rest`).
    var hasDetails: Bool {
        !role.isEmpty || opens != nil || closes != nil || lastYear != nil || applied != nil || !latest.isEmpty
            || !locations.isEmpty || coverLetter != nil || !link.isEmpty || !notes.isEmpty || starred
    }

    private enum CodingKeys: String, CodingKey {
        case id, firm, program, role, stage, opens, closes, lastYear, applied, latest, locations, coverLetter
        case link, notes, starred, updated
    }

    /// The web's keys, a missing date as `null`, no cover letter as "", `starred` only when on,
    /// `updated` as a whole number.
    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(firm, forKey: .firm)
        try c.encode(program.rawValue, forKey: .program)
        try c.encode(role, forKey: .role)
        try c.encode(stage.rawValue, forKey: .stage)
        try c.encode(opens, forKey: .opens)
        try c.encode(closes, forKey: .closes)
        try c.encode(lastYear, forKey: .lastYear)
        try c.encode(applied, forKey: .applied)
        try c.encode(latest, forKey: .latest)
        try c.encode(locations, forKey: .locations)
        try c.encode(coverLetter?.rawValue ?? "", forKey: .coverLetter)
        try c.encode(link, forKey: .link)
        try c.encode(notes, forKey: .notes)
        if starred { try c.encode(true, forKey: .starred) }
        if updated == updated.rounded(), updated < 9_007_199_254_740_992 {
            try c.encode(Int64(updated), forKey: .updated)
        } else {
            try c.encode(updated, forKey: .updated)
        }
    }
}

/// applications.ts `ApplicationDraft`: an application to add (no id) or to replace (its id). A new
/// one is `blankApplication(firm, program)` with whatever is given.
struct ApplicationDraft: Hashable, Sendable {
    var id: String?
    var firm: String
    var program: ApplicationProgram = .sa2027
    var role = ""
    var stage: ApplicationStage = .notApplied
    var opens: String?
    var closes: String?
    var lastYear: String?
    var applied: String?
    var latest = ""
    var locations = ""
    var coverLetter: CoverLetter?
    var link = ""
    var notes = ""
    var starred = false

    /// What `saveApplication({ ...app, … })` starts from.
    init(_ app: JobApplication) {
        self.init(
            id: app.id, firm: app.firm, program: app.program, role: app.role, stage: app.stage,
            opens: app.opens, closes: app.closes, lastYear: app.lastYear, applied: app.applied,
            latest: app.latest, locations: app.locations, coverLetter: app.coverLetter, link: app.link,
            notes: app.notes, starred: app.starred
        )
    }

    init(id: String? = nil, firm: String, program: ApplicationProgram = .sa2027, role: String = "",
         stage: ApplicationStage = .notApplied, opens: String? = nil, closes: String? = nil,
         lastYear: String? = nil, applied: String? = nil, latest: String = "", locations: String = "",
         coverLetter: CoverLetter? = nil, link: String = "", notes: String = "", starred: Bool = false) {
        self.id = id
        self.firm = firm
        self.program = program
        self.role = role
        self.stage = stage
        self.opens = opens
        self.closes = closes
        self.lastYear = lastYear
        self.applied = applied
        self.latest = latest
        self.locations = locations
        self.coverLetter = coverLetter
        self.link = link
        self.notes = notes
        self.starred = starred
    }

    /// The opening or closing day.
    subscript(kind: ApplicationDateKind) -> String? {
        get { kind == .opens ? opens : closes }
        set { if kind == .opens { opens = newValue } else { closes = newValue } }
    }
}
