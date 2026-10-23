import Foundation

/// What src/components/applications/Applications.tsx decides, as plain values the screen draws and
/// ApplicationsStoreTests pins: the rows (every listed firm, or each application at it, then the
/// student's own firms), what Show picks, the search, the sort, and the dates in a row.
enum ApplicationsLogic {
    // MARK: Show and Sort

    /// What the Show select picks: every listed firm, every application, or the ones at one status.
    enum Show: Hashable, Identifiable, Sendable {
        case all, mine, stage(ApplicationStage)

        /// The select's options, in the web's order: the status "Not applied" is every untracked row, so it isn't one.
        static let options: [Show] = [.all, .mine] + ApplicationStage.allCases.filter { $0 != .notApplied }.map(Show.stage)

        var id: Self { self }

        var label: String {
            switch self {
            case .all: "All firms"
            case .mine: "My applications"
            case .stage(let stage): stage.label
            }
        }
    }

    enum Sort: String, CaseIterable, Identifiable, Sendable {
        case firm, stage, next, updated

        var id: String { rawValue }

        var label: String {
            switch self {
            case .firm: "Firm A–Z"
            case .stage: "Furthest along"
            case .next: "Next date"
            case .updated: "Last updated"
            }
        }
    }

    // MARK: Rows

    /// A row: a listed firm not tracked yet, or one application.
    struct Row: Identifiable, Hashable, Sendable {
        let key: String
        let firm: String
        var app: JobApplication?

        var id: String { key }
        var stage: ApplicationStage { app?.stage ?? .notApplied }
    }

    struct Group: Identifiable, Sendable {
        let id: Firms.GroupID
        let label: String
        var rows: [Row]
    }

    /// Every listed firm (each application at it, or the firm alone), then the student's own firms.
    static func groups(_ apps: [JobApplication]) -> [Group] {
        // Each application's listed firm is looked up once, not once per firm.
        var at: [String: [Row]] = [:]
        var yours: [Row] = []
        for app in apps {
            let row = Row(key: app.id, firm: app.firm, app: app)
            if let listed = Firms.listed(app.firm) { at[listed.name, default: []].append(row) } else { yours.append(row) }
        }
        return Firms.groups.map { group in
            Group(id: group.id, label: group.label, rows: group.firms.flatMap { at[$0] ?? [Row(key: $0, firm: $0)] })
        } + [Group(id: .yours, label: "Your firms", rows: yours)]
    }

    /// The number beside a Show option: for All firms every row, otherwise the applications it picks.
    static func count(_ show: Show, _ groups: [Group], _ apps: [JobApplication]) -> Int {
        switch show {
        case .all: groups.reduce(0) { $0 + $1.rows.count }
        case .mine: apps.count
        case .stage(let stage): apps.filter { $0.stage == stage }.count
        }
    }

    /// The groups with what Show, the search and the sort leave, without the groups left empty.
    static func visible(_ groups: [Group], show: Show, query: String, sort: Sort) -> [Group] {
        let key = Firms.key(query)
        return groups.compactMap { group in
            var group = group
            group.rows = group.rows
                .filter { row in
                    switch show {
                    case .all: true
                    case .mine: row.app != nil
                    case .stage(let stage): row.app?.stage == stage
                    }
                }
                // Nothing searched keeps every row (Foundation's `contains("")` is false).
                .filter { key.isEmpty || Firms.key("\($0.firm) \($0.app?.role ?? "")").contains(key) }
                .stableSorted(by: order(sort))
            return group.rows.isEmpty ? nil : group
        }
    }

    /// A group is folded once the student folds it; until then More banks is folded in All firms
    /// with nothing searched.
    static func startsFolded(_ id: Firms.GroupID, show: Show, query: String) -> Bool {
        id == .more && show == .all && Firms.key(query).isEmpty
    }

    // MARK: Order

    /// How far along a status is, furthest first.
    private static func rank(_ stage: ApplicationStage) -> Int {
        switch stage {
        case .offer: 0
        case .superday: 1
        case .interview: 2
        case .onlineTest: 3
        case .applied: 4
        case .rejected: 5
        case .notApplied: 6
        }
    }

    /// Intl.Collator('en', { sensitivity: 'base' }): case and accents don't count.
    private static func collate(_ a: String, _ b: String) -> ComparisonResult {
        a.compare(b, options: [.caseInsensitive, .diacriticInsensitive], range: nil, locale: english)
    }

    private static let english = Locale(identifier: "en")

    private static func byFirm(_ a: Row, _ b: Row) -> ComparisonResult {
        let firm = collate(a.firm, b.firm)
        return firm != .orderedSame ? firm : collate(a.app?.role ?? "", b.app?.role ?? "")
    }

    /// The web's comparators as "comes before"; a tie keeps the order the rows were in.
    private static func order(_ sort: Sort) -> (Row, Row) -> Bool {
        switch sort {
        case .firm:
            return { byFirm($0, $1) == .orderedAscending }
        case .stage:
            return { rank($0.stage) != rank($1.stage) ? rank($0.stage) < rank($1.stage) : byFirm($0, $1) == .orderedAscending }
        case .next:
            // Soonest first; no date last ("none" sorts after any digit).
            return { a, b in
                let (x, y) = (a.app?.next ?? "none", b.app?.next ?? "none")
                return x != y ? x < y : byFirm(a, b) == .orderedAscending
            }
        case .updated:
            // Most recent first; a firm not tracked yet last.
            return { a, b in
                let (x, y) = (a.app?.updated ?? -1, b.app?.updated ?? -1)
                return x != y ? x > y : byFirm(a, b) == .orderedAscending
            }
        }
    }

    // MARK: Dates in a row

    /// "Oct 1", with the year when it isn't this year ("Oct 1, 2027"). `date` is `YYYY-MM-DD`.
    static func dayLabel(_ date: String, now: Date = .now) -> String {
        let parts = date.split(separator: "-").compactMap { Int($0) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        guard parts.count == 3, let day = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return date }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = parts[0] == calendar.component(.year, from: now) ? "MMM d" : "MMM d, y"
        return formatter.string(from: day)
    }

    /// "Next Oct 14, in 3 days" / "tomorrow" / "today" / "passed".
    static func nextLabel(_ date: String, now: Date = .now) -> String {
        let days = GoalsStore.daysUntil(date, now.timeIntervalSince1970 * 1000)
        let when = days > 1 ? "in \(days) days" : days == 1 ? "tomorrow" : days == 0 ? "today" : "passed"
        return "Next \(dayLabel(date, now: now)), \(when)"
    }

    /// A row's second line: the role, when it was applied and the next date, joined by " · ".
    static func details(_ app: JobApplication?, now: Date = .now) -> [String] {
        guard let app else { return [] }
        return [
            app.role,
            app.applied.map { "Applied \(dayLabel($0, now: now))" } ?? "",
            app.next.map { nextLabel($0, now: now) } ?? "",
        ].filter { !$0.isEmpty }
    }

    // MARK: The empty list

    /// The title and line when Show and the search leave nothing. All firms with no search is never empty.
    static func empty(show: Show, query: String) -> (title: String, message: String) {
        let searched = Utils.trim(query)
        let title = !searched.isEmpty ? "Nothing matches “\(searched)”"
            : show == .mine ? "No applications yet"
            : "None at \(show.label) yet"
        let message = show == .mine && searched.isEmpty
            ? "Set a firm’s status in All firms as you apply, or add a firm that isn’t listed."
            : "Try another search, or see every firm."
        return (title, message)
    }
}

extension ApplicationsStore {
    /// Sets a row's status where it is. A listed firm taken back to Not applied with nothing else
    /// written goes from the list: the row is as it was.
    func setStage(_ stage: ApplicationStage, of row: ApplicationsLogic.Row) {
        guard stage != row.stage else { return }
        guard let app = row.app else {
            save(ApplicationDraft(firm: row.firm, stage: stage))
            return
        }
        if stage == .notApplied, Firms.listed(app.firm) != nil,
           app.role.isEmpty, app.applied == nil, app.next == nil, app.link.isEmpty, app.notes.isEmpty {
            remove(app.id)
        } else {
            var draft = ApplicationDraft(app)
            draft.stage = stage
            save(draft)
        }
    }
}
