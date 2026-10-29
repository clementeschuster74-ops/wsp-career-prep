import Foundation

/// What src/components/applications/Applications.tsx decides, as plain values the screen draws and
/// ApplicationsLogicTests pins: one program's rows (every listed firm in its tier's ranked order:
/// each application at it, or the firm alone, with the firm's postings on its first row), what each
/// row shows (the student's own values, the newest posting's where they left one empty), and the
/// search and filters.
enum ApplicationsLogic {
    /// A row: a listed firm not tracked in this program yet, or one application; with the firm's
    /// postings on its careers site in this program (on its first row only, so none shows twice).
    /// `live`: the firm's boards are read, so no posting means none is open.
    struct Row: Identifiable, Hashable, Sendable {
        let key: String
        let firm: String
        var app: JobApplication?
        var postings: [FeedPosting] = []
        var live = false

        var id: String { key }
        var stage: ApplicationStage { app?.stage ?? .notApplied }

        /// The firm and program, what the row's controls are named for.
        var name: String {
            guard let role = app?.role, !role.isEmpty else { return firm }
            return "\(firm), \(role)"
        }
    }

    struct Group: Identifiable, Sendable {
        let id: Firms.GroupID
        let label: String
        var rows: [Row]
    }

    /// Every listed firm in its tier's order, each application at it in `program` (by role), or the
    /// firm alone, with the feed's postings; `read` are the firms whose boards were read (none until
    /// the feed is in). Entries at firms not listed stay saved, not shown.
    static func groups(_ apps: [JobApplication], program: ApplicationProgram, postings: [FeedPosting] = [],
                       read: Set<String> = []) -> [Group] {
        var at: [String: [JobApplication]] = [:]
        for app in apps where app.program == program {
            if let listed = Firms.listed(app.firm) { at[listed.name, default: []].append(app) }
        }
        // Each firm's postings in this program, sorted once.
        let byFirm = Dictionary(grouping: postings.filter { $0.program == program }, by: \.firm)
        return Firms.groups.map { group in
            Group(id: group.id, label: group.label, rows: group.firms.flatMap { firm -> [Row] in
                let postings = byFirm[firm].map { JobFeeds.postingsFor($0, firm: firm, program: program) } ?? []
                let live = read.contains(firm)
                let mine = (at[firm] ?? []).stableSorted { collate($0.role, $1.role) == .orderedAscending }
                // Keyed by the firm and place, so the row (and focus on its status) stays put when
                // its first status is set.
                guard !mine.isEmpty else { return [Row(key: "\(firm)-0", firm: firm, postings: postings, live: live)] }
                return mine.enumerated().map { i, app in
                    Row(key: "\(firm)-\(i)", firm: app.firm, app: app, postings: i == 0 ? postings : [], live: live)
                }
            })
        }
    }

    // MARK: What a row shows

    /// Applications.tsx `shownOf`: the student's own program name, link, dates and locations, each
    /// one they left empty taken from the firm's newest posting (its link only with its name, so a
    /// name the student wrote never links to another program; a posting that has come down, no
    /// link). Its closing date is the deadline the board gives, or the day the posting came down.
    struct Shown: Hashable, Sendable {
        var role: String
        var link: String
        var opens: String?
        var closes: String?
        var locations: String
    }

    static func shown(_ row: Row) -> Shown {
        let app = row.app, p = row.postings.first
        let ownRole = app?.role ?? ""
        let postingLink = (ownRole.isEmpty && p != nil && p?.closed == false) ? (ApplicationsStore.cleanLink(p?.url) ?? "") : ""
        return Shown(
            role: ownRole.isEmpty ? (p?.role ?? "") : ownRole,
            link: (app?.link ?? "").isEmpty ? postingLink : app!.link,
            opens: app?.opens ?? p?.opened,
            closes: app?.closes ?? p?.closes,
            locations: (app?.locations ?? "").isEmpty ? (p?.location ?? "") : app!.locations
        )
    }

    // MARK: Search and filters

    /// The filters' "Open status" choices.
    enum OpenFilter: String, CaseIterable, Identifiable, Sendable {
        case open, recent
        var id: String { rawValue }
        var label: String {
            switch self {
            case .open: "Open programs only"
            case .recent: "Recently opened only"
            }
        }
    }

    /// What the tracker shows: the program, the search and the filters (the web keeps them in its
    /// address: /applications?program=sa-2028&status=applied&q=lazard).
    struct Query: Hashable, Sendable {
        var program: ApplicationProgram = .sa2027
        var query = ""
        var status: Set<ApplicationStage> = []
        var open: OpenFilter?
        /// Places as the student picked them, matched without case.
        var places: [String] = []
        var cover: CoverLetter?

        var filtered: Bool { !status.isEmpty || open != nil || !places.isEmpty || cover != nil }

        /// The web's address parameters, as Routes reads them (Applications.tsx `viewUrl`).
        init(program: ApplicationProgram = .sa2027, query: String = "", status: Set<ApplicationStage> = [],
             open: OpenFilter? = nil, places: [String] = [], cover: CoverLetter? = nil) {
            self.program = program
            self.query = query
            self.status = status
            self.open = open
            self.places = places
            self.cover = cover
        }

        init(params: [String: String]) {
            let list = { (key: String) in (params[key] ?? "").split(separator: ",").map(String.init).filter { !$0.isEmpty } }
            self.init(
                program: params["program"].flatMap(ApplicationProgram.init(rawValue:)) ?? .sa2027,
                query: params["q"] ?? "",
                status: Set(list("status").compactMap(ApplicationStage.init(rawValue:))),
                open: params["open"].flatMap(OpenFilter.init(rawValue:)),
                places: list("loc"),
                cover: params["cover"].flatMap(CoverLetter.init(rawValue:))
            )
        }
    }

    /// The places the table shows in this program, once each, A to Z (and the ones picked, so the
    /// filter shows them even when nothing there has them any more).
    static func places(_ groups: [Group], picked: [String]) -> [String] {
        var seen: [String: String] = [:]
        for place in groups.flatMap({ $0.rows }).flatMap({ ApplicationsStore.placesOf(shown($0).locations) }) + picked
        where seen[place.lowercased()] == nil {
            seen[place.lowercased()] = place
        }
        return seen.values.sorted { collate($0, $1) == .orderedAscending }
    }

    /// The groups with the rows the search and filters leave, without the groups left empty.
    static func visible(_ groups: [Group], view: Query, today: String = Activity.dayKey(Progress.now())) -> [Group] {
        let query = Firms.key(view.query)
        let places = Set(view.places.map { $0.lowercased() })
        return groups.compactMap { group in
            var group = group
            group.rows = group.rows.filter { row in
                let s = shown(row)
                if !view.status.isEmpty, !view.status.contains(row.stage) { return false }
                switch view.open {
                case .open?: if ApplicationsStore.openStatus(opens: s.opens, closes: s.closes, today: today) != .open { return false }
                case .recent?: if !ApplicationsStore.recentlyOpened(opens: s.opens, closes: s.closes, today: today) { return false }
                case nil: break
                }
                if !places.isEmpty, !ApplicationsStore.placesOf(s.locations).contains(where: { places.contains($0.lowercased()) }) { return false }
                if let cover = view.cover, row.app?.coverLetter != cover { return false }
                // Nothing searched keeps every row (Foundation's `contains("")` is false).
                return query.isEmpty || Firms.key("\(row.firm) \(s.role) \(s.locations)").contains(query)
            }
            return group.rows.isEmpty ? nil : group
        }
    }

    /// The title when the search and filters leave nothing.
    static func empty(_ view: Query) -> String {
        let searched = Utils.trim(view.query)
        return searched.isEmpty ? "Nothing in \(view.program.label) matches these filters" : "Nothing matches “\(searched)”"
    }

    /// Intl.Collator('en', { sensitivity: 'base' }): case and accents don't count.
    static func collate(_ a: String, _ b: String) -> ComparisonResult {
        a.compare(b, options: [.caseInsensitive, .diacriticInsensitive], range: nil, locale: english)
    }

    private static let english = Locale(identifier: "en")
}
