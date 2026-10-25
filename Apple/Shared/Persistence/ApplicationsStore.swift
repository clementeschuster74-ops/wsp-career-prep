import Foundation
import Observation

/// src/data/applications.ts. The student's applications (the Applications page): each firm and role
/// they're applying to, where it stands, its dates, the posting and their notes. One copy for the
/// whole app (Observation re-renders whoever reads `applications`), checked item by item on every
/// read, so one damaged entry never costs the others.
///
/// Saved to UserDefaults under the web's key `applications`, as the web's JSON text
/// (`{"v":1,"items":[…]}`). A saved entry is checked as the web checks it: no usable id or firm drops
/// the entry; any other wrong field falls back to empty (an unknown status reads as Not applied, a
/// date that isn't a real calendar day or a link that isn't an http(s) address as none); an id seen
/// twice keeps its first entry; at most 500 are kept. Text that isn't JSON is set aside under
/// `applications-unreadable` before anything is written over it. With no defaults (previews) the
/// list still applies for this run, as the web's does when storage is blocked.
///
/// What differs from the web, and why: it re-reads the saved text before each change so two open
/// tabs keep each other's entries; one native process has one store (every window shares it), so a
/// change starts from the list in memory.
@MainActor @Observable final class ApplicationsStore {
    static let shared = ApplicationsStore(defaults: StoreFiles.defaults)

    nonisolated static let KEY = "applications"
    nonisolated static let UNREADABLE = "applications-unreadable"
    /// applications.ts `FIELD_LIMITS`.
    nonisolated static let FIELD_LIMITS = (firm: 80, role: 120, link: 500, notes: 2000, count: 500)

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
        guard let link = Self.cleanLink(draft.link),
              let saved = Self.make(
                id: draft.id ?? Self.newId(now), firm: draft.firm, role: draft.role, stage: draft.stage,
                applied: draft.applied, next: draft.next, link: link, notes: draft.notes, updated: now
              )
        else { return nil }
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
        let v = 1
        let items: [JobApplication]
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(Saved(items: applications)) else { return }
        defaults?.set(String(decoding: data, as: UTF8.self), forKey: Self.KEY)
    }

    // MARK: Checking what's saved

    /// applications.ts `readApplications`: the saved `{ v: 1, items }`, each item checked.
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

    /// applications.ts `readItem`: one saved entry, or nil when it can't be one (no id or no firm).
    private nonisolated static func item(_ x: Progress.Raw) -> JobApplication? {
        guard case .object = x else { return nil }
        return make(
            id: x["id"]?.stringValue ?? "",
            firm: x["firm"]?.stringValue ?? "",
            role: x["role"]?.stringValue ?? "",
            stage: x["stage"]?.stringValue.flatMap(ApplicationStage.init(rawValue:)) ?? .notApplied,
            applied: x["applied"]?.stringValue,
            next: x["next"]?.stringValue,
            link: x["link"]?.stringValue ?? "",
            notes: x["notes"]?.stringValue ?? "",
            updated: x["updated"]?.numberValue ?? 0
        )
    }

    /// The checks `readItem` makes of any entry, saved or about to be.
    private nonisolated static func make(
        id: String, firm: String, role: String, stage: ApplicationStage, applied: String?, next: String?,
        link: String, notes: String, updated: Double
    ) -> JobApplication? {
        let firm = str(firm, FIELD_LIMITS.firm)
        guard isId(id), !firm.isEmpty else { return nil }
        return JobApplication(
            id: id, firm: firm, role: str(role, FIELD_LIMITS.role), stage: stage,
            applied: dateOrNull(applied), next: dateOrNull(next), link: cleanLink(link) ?? "",
            notes: Progress.slice(notes, FIELD_LIMITS.notes), updated: updated.isFinite ? max(0, updated) : 0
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

/// Where an application stands, in the order a bank's process runs (a Superday is the final round).
/// applications.ts `STAGES`; the raw values are the web's ids.
enum ApplicationStage: String, CaseIterable, Identifiable, Sendable {
    case notApplied = "not-applied"
    case applied
    case onlineTest = "online-test"
    case interview
    case superday
    case offer
    case rejected

    var id: String { rawValue }

    var label: String {
        switch self {
        case .notApplied: "Not applied"
        case .applied: "Applied"
        case .onlineTest: "Online test"
        case .interview: "Interview"
        case .superday: "Superday"
        case .offer: "Offer"
        case .rejected: "Rejected"
        }
    }
}

/// applications.ts `Application`.
struct JobApplication: Identifiable, Hashable, Encodable, Sendable {
    var id: String
    var firm: String
    /// The program or position, e.g. "2028 Summer Analyst" ("" when not given).
    var role: String
    var stage: ApplicationStage
    /// YYYY-MM-DD, or nil: the day they applied, and the next date that matters (the deadline, a
    /// test's due date or an interview).
    var applied: String?
    var next: String?
    /// The posting, an http(s) address ("" when not given).
    var link: String
    var notes: String
    /// When it last changed (ms since 1970).
    var updated: Double

    private enum CodingKeys: String, CodingKey {
        case id, firm, role, stage, applied, next, link, notes, updated
    }

    /// The web's keys, a missing date as `null`, `updated` as a whole number.
    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(firm, forKey: .firm)
        try c.encode(role, forKey: .role)
        try c.encode(stage.rawValue, forKey: .stage)
        try c.encode(applied, forKey: .applied)
        try c.encode(next, forKey: .next)
        try c.encode(link, forKey: .link)
        try c.encode(notes, forKey: .notes)
        if updated == updated.rounded(), updated < 9_007_199_254_740_992 {
            try c.encode(Int64(updated), forKey: .updated)
        } else {
            try c.encode(updated, forKey: .updated)
        }
    }
}

/// applications.ts `ApplicationDraft`: an application to add (no id) or to replace (its id).
struct ApplicationDraft: Hashable, Sendable {
    var id: String?
    var firm: String
    var role: String = ""
    var stage: ApplicationStage = .notApplied
    var applied: String?
    var next: String?
    var link: String = ""
    var notes: String = ""

    init(id: String? = nil, firm: String, role: String = "", stage: ApplicationStage = .notApplied,
         applied: String? = nil, next: String? = nil, link: String = "", notes: String = "") {
        self.id = id
        self.firm = firm
        self.role = role
        self.stage = stage
        self.applied = applied
        self.next = next
        self.link = link
        self.notes = notes
    }

    /// What `saveApplication({ ...app, … })` starts from.
    init(_ app: JobApplication) {
        self.init(
            id: app.id, firm: app.firm, role: app.role, stage: app.stage, applied: app.applied,
            next: app.next, link: app.link, notes: app.notes
        )
    }
}
