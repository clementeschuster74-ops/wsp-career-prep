import Foundation
import Observation
import OSLog

/// src/data/jobFeeds.ts and src/data/usLocations.ts: the banks' own job boards, as the gateway's
/// tracker feed collects them (GET /api/tracker, resume-builder/tracker_feeds.py: several boards per
/// bank, postings kept after they close with the day they went, each one's application deadline when
/// the board gives it), sorted into the tracker's programs. An older gateway without it: the Resume
/// Builder's feed (POST /api/jobs), which has neither. Read only: nothing about the student is sent,
/// and nothing here is written into their applications. The last good result is kept (UserDefaults
/// `job-feeds`, the web's JSON) so the tracker shows it at once and when the feed can't be reached.
/// The tracker is for the US: a posting only abroad is left out, and one in several places shows its
/// US ones.
struct FeedPosting: Hashable, Sendable, Codable {
    let id: String
    let firm: String
    let program: ApplicationProgram
    let role: String
    let url: String
    let location: String
    let opened: String?
    /// The application deadline, or the day the posting came down; and whether it has.
    let closes: String?
    let closed: Bool
}



enum JobFeeds {
    struct Feeds: Equatable, Sendable {
        var updatedAt: Double = 0
        var firms: Set<String> = []
        var postings: [FeedPosting] = []
    }

    static let MAX_POSTINGS = 2000

    // MARK: Which program

    /// The regexes, compiled once, case-insensitive like the web's `/i`.
    private static func re(_ pattern: String, _ options: NSRegularExpression.Options = [.caseInsensitive]) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    fileprivate static func test(_ re: NSRegularExpression, _ text: String) -> Bool {
        re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static let INSIGHT = re(#"\binsights? (?:days?|week|program(?:me)?|event|series|session)s?\b|\bearly insights?\b|\bdiscovery (?:days?|program(?:me)?|series)\b|\b(?:sophomore|freshman|first[- ]year)s? (?:program(?:me)?|insight|summit|series|day|leadership)\b|\bspring (?:insight|week|program(?:me)?)\b"#)
    private static let OTHER = re(#"\b(?:associate|vice president|vp|director|md|principal|(?<!rising )senior|experienced|lateral|attorney|legal|counsel|recruit\w*|talent|consultant|wealth|asset management|research|trading|strats?|quant\w*|operations|compliance|technology(?!,? (?:(?:&|and) )?media| investment banking)|software|engineer\w*|it|data|marketing|hr|hospitality|conference|graphic|facilities|accounting|controller|audit|business development|business transformation|continuous improvement|coordinator|public relations|design|client services|shadow)\b"#)
    private static let SUMMER = re(#"\bsummer\b"#)
    private static let FULL_TIME = re(#"\bfull[- ]?time\b|\bnew analyst\b|\bgraduate (?:program(?:me)?|analyst)\b|\bcampus analyst\b|\bfinancial analyst\b.*\bclass of\b"#)
    private static let INTERNSHIP = re(#"\bintern(?:ship)?s?\b"#)
    private static let OFF_CYCLE = re(#"off[- ]?cycle|seasonal|placement|long[- ]term|year[- ]round|\d+\s*[-–]?\s*months?|\bq[1-4]\b|\b(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\b"#)
    private static let CLASS_OF = re(#"\bclass of\s*(20\d\d)\b"#)
    private static let YEAR = re(#"\b20\d\d\b"#, [])

    /// jobFeeds.ts `programOf`: which program a posting's title is for; nil skips it. Insight
    /// programs need no year; other teams and levels are skipped; then summer, full-time, or a plain
    /// internship that isn't off-cycle, with exactly one year, 2027 or 2028. "Class of 2028" is when
    /// the student graduates, so it counts only when the title has no other year.
    static func programOf(_ title: String) -> ApplicationProgram? {
        if test(INSIGHT, title) { return .insight }
        if test(OTHER, title) { return nil }
        let kind = test(SUMMER, title) ? "sa"
            : test(FULL_TIME, title) ? "ft"
            : test(INTERNSHIP, title) && !test(OFF_CYCLE, title) ? "sa"
            : nil
        guard let kind else { return nil }
        let whole = NSRange(title.startIndex..., in: title)
        let withoutClass = CLASS_OF.stringByReplacingMatches(in: title, range: whole, withTemplate: "")
        var years = Set(YEAR.matches(in: withoutClass, range: NSRange(withoutClass.startIndex..., in: withoutClass))
            .map { (withoutClass as NSString).substring(with: $0.range) })
        let classOf = CLASS_OF.matches(in: title, range: whole).compactMap { Int((title as NSString).substring(with: $0.range(at: 1))) }
        if years.isEmpty, classOf.count == 1 { years.insert(String(classOf[0] - (kind == "sa" ? 1 : 0))) }
        guard years.count == 1, let year = years.first, year == "2027" || year == "2028" else { return nil }
        return ApplicationProgram(rawValue: "\(kind)-\(year)")
    }

    // MARK: Which firm

    /// Feed names of a listed firm that `Firms.key` alone doesn't match. Exact names only: a loose
    /// match would put Citizens' postings under Citi. Greenhill is part of Mizuho.
    private static let ALIASES = [Firms.key("Moelis & Co."): "Moelis & Company", Firms.key("Greenhill"): "Mizuho"]

    static func trackerFirm(_ company: String) -> String? {
        Firms.listed(ALIASES[Firms.key(company)] ?? company)?.name
    }

    // MARK: Reading the feed

    private static func daysBefore(_ ms: Double, _ n: Int) -> String {
        let day = Calendar.current.date(byAdding: .day, value: -n, to: Date(timeIntervalSince1970: ms / 1000))!
        return Activity.dayKey(day.timeIntervalSince1970 * 1000)
    }

    private static let POSTED_AGO = re(#"^posted (\d{1,2}) days? ago$"#)

    /// The day a posting opened, when the feed says exactly (Workday's "Posted 3 Days Ago", counted
    /// from when its source last refreshed; ISO dates otherwise). Greenhouse's date is its last
    /// edit, so it isn't used.
    static func openedOn(_ posted: String, url: String, refreshed: Double) -> String? {
        let text = Utils.trim(posted)
        if text.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil { return ApplicationsStore.dateOrNull(text) }
        if text.prefixMatch(of: /\d{4}-\d{2}-\d{2}T/) != nil {
            guard let link = URLComponents(string: url) else { return nil }
            if (link.host ?? "").hasSuffix("greenhouse.io") || (link.queryItems ?? []).contains(where: { $0.name == "gh_jid" }) { return nil }
            guard let at = parseISO(text) else { return nil }
            return Activity.dayKey(at)
        }
        guard refreshed > 0 else { return nil }
        let lower = text.lowercased()
        if lower == "posted today" { return daysBefore(refreshed, 0) }
        if lower == "posted yesterday" { return daysBefore(refreshed, 1) }
        if let m = POSTED_AGO.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let n = Int((text as NSString).substring(with: m.range(at: 1))) {
            return daysBefore(refreshed, n)
        }
        return nil
    }

    /// `Date.parse` of an ISO time: with a zone as given, without one in local time (as JavaScript).
    private static func parseISO(_ text: String) -> Double? {
        for style in zonedISO {
            if let d = try? style.parse(text) { return d.timeIntervalSince1970 * 1000 }
        }
        for local in localISO {
            if let d = local.date(from: text) { return d.timeIntervalSince1970 * 1000 }
        }
        return nil
    }

    /// Made once for every posting: format styles are Sendable values and `DateFormatter` is
    /// thread-safe. The local ones follow the device's zone as it changes.
    private static let zonedISO = [Date.ISO8601FormatStyle(includingFractionalSeconds: true), Date.ISO8601FormatStyle()]
    private static let localISO = ["yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm"].map { format in
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .autoupdatingCurrent
        f.dateFormat = format
        return f
    }

    private static func str(_ x: Progress.Raw?, _ max: Int) -> String {
        Progress.slice(Utils.trim(x?.stringValue ?? ""), max)
    }

    private static func rows(_ x: Progress.Raw?) -> [Progress.Raw] {
        (x?.arrayValue ?? []).filter { if case .object = $0 { true } else { false } }
    }

    /// An https address of at most 500 characters, as written.
    static func httpsUrl(_ x: String?) -> String? {
        guard let x, x.utf16.count <= ApplicationsStore.FIELD_LIMITS.link,
              let url = URL(string: x), url.scheme?.lowercased() == "https", url.host() != nil
        else { return nil }
        return x
    }

    private static func isId(_ x: String?) -> Bool {
        guard let x else { return false }
        return x.wholeMatch(of: /[a-f0-9]{24}/) != nil
    }

    private static let CLOCK_SKEW_MS = 5.0 * 60_000

    /// The feed sends seconds with a fraction (1792827345.908596), so the milliseconds are rounded.
    private static func timestampMs(_ seconds: Progress.Raw?, now: Double) -> Double {
        guard let s = seconds?.numberValue, s > 0 else { return 0 }
        let ms = (s * 1000).rounded()
        return ms <= now + CLOCK_SKEW_MS ? ms : 0
    }

    private static func validOpeningDate(_ value: String?, today: String) -> String? {
        guard let value, value <= today else { return nil }
        return ApplicationsStore.dateOrNull(value)
    }

    /// jobFeeds.ts `readFeeds`.
    static func readFeeds(_ data: Progress.Raw, now: Double = Progress.now()) -> Feeds {
        struct Source { let firm: String; let company: String; let at: Double; let ok: Bool }
        let sources: [Source] = rows(data["sources"]).compactMap { s in
            guard s["firmType"]?.stringValue == "ib", s["coverage"]?.stringValue == "live",
                  let company = s["company"]?.stringValue, let firm = trackerFirm(company)
            else { return nil }
            let error = s["error"]
            let failed: Bool = switch error {
            case .string(let e)?: !e.isEmpty
            case .bool(let b)?: b
            case .number(let n)?: n != 0
            case .array, .object: true
            default: false
            }
            return Source(firm: firm, company: company, at: timestampMs(s["updatedAt"], now: now), ok: !failed)
        }

        // A company is read when EVERY live board succeeded with a valid timestamp: then no posting
        // in a program means none is open there. Its relative dates count only when all those
        // timestamps fall on one calendar day as well.
        struct Coverage { var firm: String; var at: Double; var day: String; var read: Bool; var sameDay: Bool }
        var coverage: [String: Coverage] = [:]
        var order: [String] = []
        for source in sources {
            let day = source.at > 0 ? Activity.dayKey(source.at) : ""
            let valid = source.ok && source.at > 0
            if let previous = coverage[source.company] {
                coverage[source.company] = Coverage(
                    firm: source.firm,
                    at: min(previous.at != 0 ? previous.at : source.at, source.at != 0 ? source.at : previous.at),
                    day: previous.day,
                    read: valid && previous.read,
                    sameDay: previous.sameDay && previous.day == day
                )
            } else {
                order.append(source.company)
                coverage[source.company] = Coverage(firm: source.firm, at: source.at, day: day, read: valid, sameDay: true)
            }
        }

        var feeds = Feeds()
        var refreshedAt: [String: Double] = [:]
        for company in order {
            guard let info = coverage[company], info.read, info.at > 0 else { continue }
            feeds.firms.insert(info.firm)
            if info.sameDay { refreshedAt[company] = info.at }
        }

        let today = Activity.dayKey(now)
        var seen = Set<String>()
        for job in rows(data["jobs"]) {
            let company = job["company"]?.stringValue ?? ""
            let firm = job["firmType"]?.stringValue == "ib" ? trackerFirm(company) : nil
            let role = str(job["role"], 200)
            let program = role.isEmpty ? nil : programOf(role)
            let url = httpsUrl(job["url"]?.stringValue)
            let id = job["id"]?.stringValue
            let location = usLocation(str(job["location"], 300), title: role)
            guard let firm, let program, let url, let id, isId(id), let location, !seen.contains(id) else { continue }
            let candidate = openedOn(str(job["posted"], 80), url: url, refreshed: refreshedAt[company] ?? 0)
            seen.insert(id)
            feeds.postings.append(FeedPosting(
                id: id, firm: firm, program: program, role: role, url: url, location: location,
                opened: validOpeningDate(candidate, today: today),
                closes: ApplicationsStore.dateOrNull(str(job["closes"], 10)),
                closed: job["closed"]?.boolValue == true
            ))
            if feeds.postings.count >= MAX_POSTINGS { break }
        }
        feeds.updatedAt = refreshedAt.values.max() ?? 0
        return feeds
    }

    /// jobFeeds.ts `postingsFor`: one firm and program, open first, newest first, undated last, then
    /// A to Z.
    static func postingsFor(_ postings: [FeedPosting], firm: String, program: ApplicationProgram) -> [FeedPosting] {
        postings.filter { $0.firm == firm && $0.program == program }.stableSorted { a, b in
            if a.closed != b.closed { return !a.closed }
            let (x, y) = (a.opened ?? "", b.opened ?? "")
            if x != y { return x > y }
            return a.role.compare(b.role, options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en")) == .orderedAscending
        }
    }

    // MARK: US places (usLocations.ts)

    private static let STATES = "Alabama|Alaska|Arizona|Arkansas|California|Colorado|Connecticut|Delaware|Florida|Georgia|Hawaii|Idaho|Illinois|Indiana|Iowa|Kansas|Kentucky|Louisiana|Maine|Maryland|Massachusetts|Michigan|Minnesota|Mississippi|Missouri|Montana|Nebraska|Nevada|New Hampshire|New Jersey|New Mexico|New York|North Carolina|North Dakota|Ohio|Oklahoma|Oregon|Pennsylvania|Rhode Island|South Carolina|South Dakota|Tennessee|Texas|Utah|Vermont|Virginia|Washington|West Virginia|Wisconsin|Wyoming|District of Columbia"
    private static let CODES = "AL|AK|AZ|AR|CA|CO|CT|DE|FL|GA|HI|ID|IL|IN|IA|KS|KY|LA|ME|MD|MA|MI|MN|MS|MO|MT|NE|NV|NH|NJ|NM|NY|NC|ND|OH|OK|OR|PA|RI|SC|SD|TN|TX|UT|VT|VA|WA|WV|WI|WY|DC"
    private static let US_CITIES = #"NYC|Manhattan|San Francisco|Los Angeles|Century City|Santa Monica|El Segundo|Newport Beach|Irvine|San Diego|Menlo Park|Palo Alto|San Jose|Chicago|Boston|Houston|Dallas|Fort Worth|Austin|San Antonio|Atlanta|Miami|West Palm Beach|Palm Beach|Tampa|Orlando|Jacksonville|Charlotte|Raleigh|Nashville|Memphis|Denver|Minneapolis|Philadelphia|Pittsburgh|Seattle|Bellevue|Portland|Salt Lake City|Phoenix|Scottsdale|St\.? Louis|Kansas City|Milwaukee|Cleveland|Columbus|Cincinnati|Detroit|Baltimore|Richmond|Louisville|Indianapolis|Omaha|Des Moines|Tulsa|Oklahoma City|New Orleans|Little Rock|Greenwich|Stamford|Westport|Hartford|Jersey City|Princeton|Short Hills|Morristown|Wilmington|Providence|Buffalo|Albany"#
    private static let ABROAD = #"United Kingdom|U\.?K\.?|England|Scotland|Wales|Ireland|France|Germany|Italy|Spain|Portugal|Netherlands|Belgium|Luxembourg|Switzerland|Austria|Sweden|Norway|Denmark|Finland|Poland|Czech(?:ia| Republic)?|Hungary|Romania|Greece|Monaco|Israel|India|China|Hong Kong|Japan|Singapore|Australia|New Zealand|Korea|Taiwan|Malaysia|Indonesia|Philippines|Thailand|Vietnam|United Arab Emirates|UAE|Saudi Arabia|Qatar|Kuwait|Bahrain|Egypt|South Africa|Nigeria|Kenya|Brazil|Mexico|Argentina|Chile|Colombia|Peru|Canada|Bermuda|Cayman Islands|EMEA|APAC|EUR|Europe|Asia|LATAM|Middle East"#
    private static let CITIES_ABROAD = "London|Paris|Frankfurt|Munich|Berlin|Hamburg|Madrid|Barcelona|Milan|Rome|Amsterdam|Zurich|Geneva|Dublin|Edinburgh|Glasgow|Manchester|Stockholm|Oslo|Copenhagen|Helsinki|Brussels|Vienna|Warsaw|Lisbon|Athens|Prague|Mumbai|Bangalore|Bengaluru|Delhi|Gurgaon|Gurugram|Pune|Hyderabad|Chennai|Shanghai|Beijing|Shenzhen|Tokyo|Chiyoda|Osaka|Seoul|Sydney|Melbourne|Dubai|Abu Dhabi|Riyadh|Doha|Toronto|Montreal|Vancouver|Calgary|S[aã]o Paulo|Tel Aviv|Johannesburg"

    private static let ABROAD_RE = re(#"\b(?:\#(ABROAD))\b"#)
    private static let CITIES_ABROAD_RE = re(#"\b(?:\#(CITIES_ABROAD))\b"#)
    private static let US_RE = re(#"\b(?:United States|USA|\#(STATES)|\#(US_CITIES))\b"#)
    /// "US" and state codes only in capitals, after a comma or space ("New York, NY") or before a
    /// dash ("WI-Milwaukee"), so "in" or "us" in a title isn't a place.
    private static let US_CODES = re(#"\bUS\b|(?:,\s*|\s)(?:\#(CODES))\b|^(?:\#(CODES))-"#, [])
    private static let NEW_MEXICO = re(#"\bNew Mexico\b"#)

    private enum Place { case us, abroad, unknown }

    private static func place(_ text: String) -> Place {
        let withoutNM = NEW_MEXICO.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
        if test(ABROAD_RE, withoutNM) { return .abroad }
        if test(US_CODES, text) || test(US_RE, text) { return .us }
        return test(CITIES_ABROAD_RE, text) ? .abroad : .unknown
    }

    /// usLocations.ts `usLocation`: the posting's US places, as the tracker shows them, or nil when
    /// it isn't in the US.
    static func usLocation(_ location: String, title: String) -> String? {
        let places = location.split(whereSeparator: { $0 == ";" || $0 == "|" }).map { Utils.trim(String($0)) }.filter { !$0.isEmpty }
        let kinds = places.map(place)
        let here = zip(places, kinds).filter { $0.1 == .us }.map(\.0)
        if !here.isEmpty { return here.joined(separator: "; ") }
        if kinds.contains(.abroad) { return nil }
        return place(title) == .abroad ? nil : Utils.trim(location)
    }
}

/// jobFeeds.ts `useJobFeeds`: the feed's state, loaded once when the tracker first shows and kept
/// for the app's run. One request at a time; a failure keeps the last good feed shown and is retried
/// after 10 seconds, doubling up to 5 minutes, while the app is in front (coming back retries at
/// once, as does coming back after 30 minutes).
@MainActor @Observable final class JobFeedStore {
    static let shared = JobFeedStore(defaults: StoreFiles.defaults)

    enum Status: Sendable { case loading, ready, unavailable }

    private(set) var status = Status.loading
    private(set) var feeds = JobFeeds.Feeds()
    private(set) var isRefreshing = false
    private(set) var refreshError: String?

    nonisolated static let KEY = "job-feeds"
    private static let STALE_MS = 30.0 * 60_000
    private static let RETRY_BASE: Duration = .seconds(10)
    private static let RETRY_MAX: Duration = .seconds(300)
    private static let WARMING: Duration = .seconds(20)
    /// Warming answers in a row before the feed counts as unavailable.
    private static let WARMING_TRIES = 5
    private static let TIMEOUT: Duration = .seconds(30)
    private static let logger = Logger(subsystem: "com.wallstreetprep.interviewprep", category: "JobFeeds")

    private let defaults: UserDefaults?
    private let client: APIClient
    private var started = false
    private var lastAttempt = 0.0
    private var retryDelay: Duration = .zero
    private var retry: Task<Void, Never>?
    private var active = true
    private var warmingTries = 0

    init(defaults: UserDefaults?, client: APIClient = .shared) {
        self.defaults = defaults
        self.client = client
    }

    /// The firm's postings in a program, as `postingsFor` (Home's deadlines).
    func postings(at firm: String, in program: ApplicationProgram) -> [FeedPosting] {
        JobFeeds.postingsFor(feeds.postings, firm: firm, program: program)
    }

    /// Shows the saved feed and asks for a new one, once per run.
    func start() {
        guard !started else { return }
        started = true
        if let cached = readCache() {
            feeds = cached
            status = .ready
        }
        Task { await load() }
    }

    /// The app came to the front or went behind (scenePhase).
    func setActive(_ isActive: Bool) {
        active = isActive
        guard started else { return }
        if !isActive {
            retry?.cancel()
        } else if refreshError != nil || Progress.now() - lastAttempt > Self.STALE_MS {
            Task { await load() }
        }
    }

    private func schedule(after delay: Duration) {
        retry?.cancel()
        retry = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            // load() cancels a pending retry; this one is no longer pending, so it mustn't cancel itself.
            self.retry = nil
            await self.load()
        }
    }

    func load() async {
        guard !isRefreshing else { return }
        retry?.cancel()
        lastAttempt = Progress.now()
        isRefreshing = true
        defer { isRefreshing = false }
        var reply = await client.send("/api/tracker", method: "GET", body: nil, timeout: Self.TIMEOUT)
        if reply?.status == 404 {
            reply = await client.send("/api/jobs", method: "POST", body: Data(#"{"refresh":false}"#.utf8), timeout: Self.TIMEOUT)
        }
        do {
            guard let reply else { throw FeedError("The job feed could not be reached.") }
            guard (200..<300).contains(reply.status) else { throw FeedError("The job feed answered \(reply.status).") }
            guard let data = Progress.parse(reply.data), let sources = data["sources"]?.arrayValue, data["jobs"]?.arrayValue != nil
            else { throw FeedError("The job feed sent no jobs list.") }
            // Just after a deploy the gateway hasn't read any board yet: keep what's shown and ask
            // again shortly, rather than show nothing.
            if !sources.isEmpty, sources.allSatisfy({ ($0["updatedAt"]?.numberValue ?? 0) == 0 }) {
                warmingTries += 1
                if warmingTries < Self.WARMING_TRIES {
                    if active { schedule(after: Self.WARMING) }
                } else {
                    // Boards never filled in: stop polling; coming back to the app asks again.
                    if status == .loading { status = .unavailable }
                    refreshError = "The job boards are not ready yet."
                }
                return
            }
            warmingTries = 0
            let fresh = JobFeeds.readFeeds(data)
            retryDelay = .zero
            feeds = fresh
            status = .ready
            refreshError = nil
            writeCache(fresh, fetchedAt: Progress.now())
        } catch {
            let message = (error as? FeedError)?.message ?? "\(error)"
            Self.logger.warning("Job postings could not be loaded; showing the last saved ones. \(message, privacy: .public)")
            retryDelay = retryDelay == .zero ? Self.RETRY_BASE : min(retryDelay * 2, Self.RETRY_MAX)
            if active { schedule(after: retryDelay) }
            if status == .loading { status = .unavailable }
            refreshError = message
        }
    }

    private struct FeedError: Error { let message: String; init(_ m: String) { message = m } }

    // MARK: The saved copy: { v: 1, fetchedAt, data: { updatedAt, firms, postings } }

    private struct Cache: Codable {
        var v = 1
        let fetchedAt: Double
        let data: Payload
        struct Payload: Codable {
            let updatedAt: Double
            let firms: [String]
            let postings: [FeedPosting]
        }
    }

    private func writeCache(_ feeds: JobFeeds.Feeds, fetchedAt: Double) {
        let cache = Cache(fetchedAt: fetchedAt, data: .init(updatedAt: feeds.updatedAt, firms: feeds.firms.sorted(), postings: feeds.postings))
        guard let data = try? JSONEncoder().encode(cache) else { return }
        defaults?.set(String(decoding: data, as: UTF8.self), forKey: Self.KEY)
    }

    /// The saved copy, checked again on the way back in; nil when there is none or it is damaged.
    private func readCache() -> JobFeeds.Feeds? {
        guard let text = defaults?.string(forKey: Self.KEY), let saved = Progress.parse(Data(text.utf8)) else { return nil }
        return Self.readCache(saved)
    }

    nonisolated static func readCache(_ saved: Progress.Raw, now: Double = Progress.now()) -> JobFeeds.Feeds? {
        let data = saved["data"]
        guard saved["v"]?.numberValue == 1, let postings = data?["postings"]?.arrayValue, let firms = data?["firms"]?.arrayValue
        else { return nil }
        var feeds = JobFeeds.Feeds()
        feeds.firms = Set(firms.compactMap { $0.stringValue.flatMap(Firms.listed)?.name })
        feeds.postings = postings.prefix(JobFeeds.MAX_POSTINGS).compactMap { p in
            guard let id = p["id"]?.stringValue, id.wholeMatch(of: /[a-f0-9]{24}/) != nil,
                  let firm = p["firm"]?.stringValue.flatMap(Firms.listed)?.name,
                  let program = p["program"]?.stringValue.flatMap(ApplicationProgram.init(rawValue:)),
                  let role = p["role"]?.stringValue.map({ Progress.slice(Utils.trim($0), 200) }), !role.isEmpty,
                  let url = JobFeeds.httpsUrl(p["url"]?.stringValue),
                  let location = JobFeeds.usLocation(Progress.slice(Utils.trim(p["location"]?.stringValue ?? ""), 300), title: role)
            else { return nil }
            return FeedPosting(
                id: id, firm: firm, program: program, role: role, url: url, location: location,
                opened: ApplicationsStore.dateOrNull(p["opened"]?.stringValue),
                closes: ApplicationsStore.dateOrNull(p["closes"]?.stringValue),
                closed: p["closed"]?.boolValue == true
            )
        }
        let updated = data?["updatedAt"]?.numberValue ?? 0
        feeds.updatedAt = updated > 0 && updated <= now + 5 * 60_000 ? updated : 0
        return feeds
    }
}
