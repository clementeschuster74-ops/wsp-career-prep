import Foundation

// resume-builder/app/crm.mjs: what the Networking lists show and how they are searched, filtered
// and sorted (`renderList`, `tasksFor`, `dateState`, `dayLabel`, `taskActive`, the filter lists of
// `render`), without the page. Pure functions over `CrmData`, so the rules are checked without a
// view.

/// The three views (the web's `view`, with its names): contacts, firms and follow-ups (`tasks`).
enum CrmSection: String, CaseIterable, Identifiable, Sendable {
    case contacts, firms, tasks

    var id: Self { self }

    /// The heading and the segment: "Contacts", "Firms", "Follow-ups".
    var title: String {
        switch self {
        case .contacts: "Contacts"
        case .firms: "Firms"
        case .tasks: "Follow-ups"
        }
    }

    /// The add button's label (`#crm-add`).
    var addTitle: String {
        switch self {
        case .contacts: "Add contact"
        case .firms: "Add firm"
        case .tasks: "Add follow-up"
        }
    }

    var searchPrompt: String {
        switch self {
        case .contacts: "Search name, firm or email"
        case .firms: "Search firms or notes"
        case .tasks: "Search follow-ups or contacts"
        }
    }

    /// The filter a view opens with: `setView`.
    var defaultFilter: String { self == .tasks ? "open" : "active" }

    /// The filter menu's choices, as (id, label): `render`.
    var filters: [(id: String, label: String)] {
        switch self {
        case .contacts: [("active", "All contacts")] + CrmRules.statuses.map { ($0, $0) } + [("archived", "Archived")]
        case .firms: [("active", "All firms")] + CrmRules.firmTypes.map { ($0, $0) } + [("archived", "Archived")]
        case .tasks: [("open", "Open follow-ups"), ("due", "Today & overdue"), ("upcoming", "Upcoming"), ("completed", "Completed"), ("archived", "Archived")]
        }
    }

    /// The name of the sort that isn't "recently added".
    var defaultSortTitle: String { self == .tasks ? "Due date: earliest" : "Name: A–Z" }

    /// The record kind a row of this view is.
    var kind: CrmKind { self == .tasks ? .tasks : self == .firms ? .firms : .contacts }
}

enum CrmLogic {
    /// One row of a list.
    struct Item: Identifiable, Equatable, Sendable {
        let id: String
        let title: String
        let subtitle: String
        /// Contacts only.
        let email: String
        /// The status (contacts), firm type (firms) or contact (follow-ups).
        let middle: String
        /// The next step (contacts), the number of contacts (firms) or the due state (follow-ups).
        let trailing: String
        let overdue: Bool
        let archived: Bool
    }

    static let independent = "Independent"
    static let unavailableContact = "Unavailable contact"

    static func firmName(_ id: String, _ data: CrmData) -> String { data.firms.first { $0.id == id }?.name ?? independent }
    static func contactName(_ id: String, _ data: CrmData) -> String { data.contacts.first { $0.id == id }?.name ?? unavailableContact }

    /// `dayLabel`: "Oct 20", with the year when it isn't this year's.
    static func dayLabel(_ day: String, now: Date = .now, locale: Locale = .current) -> String {
        let n = day.split(separator: "-").compactMap { Int($0) }
        guard n.count == 3, let date = Calendar.current.date(from: DateComponents(year: n[0], month: n[1], day: n[2], hour: 12)) else { return day }
        let thisYear = Calendar.current.component(.year, from: now)
        let style = Date.FormatStyle(locale: locale, calendar: .current).month(.abbreviated).day()
        return date.formatted(n[0] == thisYear ? style : style.year())
    }

    /// `dateState`: "Completed", "Overdue", "Today", else the day.
    static func dateState(_ task: CrmFollowUp, today: String = CrmRules.localDay(), now: Date = .now) -> String {
        task.completedAt.isEmpty ? (task.dueDate < today ? "Overdue" : task.dueDate == today ? "Today" : dayLabel(task.dueDate, now: now)) : "Completed"
    }

    /// `taskActive`: a follow-up that is neither archived nor on an archived contact.
    static func isActive(_ task: CrmFollowUp, _ data: CrmData) -> Bool {
        !task.archived && data.contacts.first { $0.id == task.contactId }?.archived != true
    }

    /// `taskDue`: open and due today or earlier.
    static func isDue(_ task: CrmFollowUp, today: String = CrmRules.localDay()) -> Bool {
        task.completedAt.isEmpty && task.dueDate <= today
    }

    /// `tasksFor`: a contact's follow-ups that aren't archived, open ones first, earliest due first.
    static func followUps(of contactId: String, _ data: CrmData) -> [CrmFollowUp] {
        data.tasks.filter { $0.contactId == contactId && !$0.archived }
            .sorted { ($0.completedAt.isEmpty ? 0 : 1, $0.dueDate) < ($1.completedAt.isEmpty ? 0 : 1, $1.dueDate) }
    }

    /// A contact's history, newest first (`activities` in `renderDetail`).
    static func history(of contactId: String, _ data: CrmData) -> [CrmActivity] {
        data.activities.filter { $0.contactId == contactId && !$0.archived }
            .sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
    }

    /// The number on the Follow-ups segment: open follow-ups due today or earlier (`#crm-due-count`).
    static func dueCount(_ data: CrmData, today: String = CrmRules.localDay()) -> Int {
        data.tasks.filter { isActive($0, data) && isDue($0, today: today) }.count
    }

    /// `renderList`'s filtering, search and sort for a view.
    static func items(_ section: CrmSection, _ data: CrmData, query: String, filter: String, newestFirst: Bool,
                      today: String = CrmRules.localDay(), now: Date = .now) -> [Item] {
        let q = query.trimmed.lowercased()
        // `"".contains("")` is false in Swift, unlike JavaScript.
        func matches(_ text: String) -> Bool { q.isEmpty || text.lowercased().contains(q) }
        func order<T>(_ rows: [T], created: (T) -> String, tie: (T, T) -> Bool) -> [T] {
            rows.sorted { a, b in
                if newestFirst, created(a) != created(b) { return created(a) > created(b) }
                return tie(a, b)
            }
        }
        switch section {
        case .contacts:
            let rows = data.contacts.filter { row in
                row.archived == (filter == "archived")
                    && (["active", "archived"].contains(filter) || row.status == filter)
                    && matches("\(row.name) \(row.role) \(row.email) \(row.notes) \(firmName(row.firmId, data))")
            }
            return order(rows, created: \.createdAt) { before($0.name, $1.name) }.map { row in
                let next = followUps(of: row.id, data).first { $0.completedAt.isEmpty }
                return Item(id: row.id, title: row.name,
                            subtitle: [row.role, row.firmId.isEmpty ? "" : firmName(row.firmId, data)].filter { !$0.isEmpty }.joined(separator: " · "),
                            email: row.email, middle: row.status,
                            trailing: next.map { dateState($0, today: today, now: now) } ?? "No follow-up",
                            overdue: next.map { dateState($0, today: today, now: now) } == "Overdue", archived: row.archived)
            }
        case .firms:
            let rows = data.firms.filter { row in
                row.archived == (filter == "archived")
                    && (["active", "archived"].contains(filter) || row.type == filter)
                    && matches("\(row.name) \(row.type) \(row.notes)")
            }
            return order(rows, created: \.createdAt) { before($0.name, $1.name) }.map { row in
                let people = data.contacts.filter { $0.firmId == row.id && !$0.archived }.count
                return Item(id: row.id, title: row.name,
                            subtitle: URL(string: row.website)?.host() ?? "No website added",
                            email: "", middle: row.type, trailing: "\(people) \(people == 1 ? "contact" : "contacts")", overdue: false, archived: row.archived)
            }
        case .tasks:
            let rows = data.tasks.filter { row in
                if filter == "archived" ? !row.archived : !isActive(row, data) { return false }
                if ["open", "due", "upcoming"].contains(filter), !row.completedAt.isEmpty { return false }
                if filter == "completed", row.completedAt.isEmpty { return false }
                if filter == "due", row.dueDate > today { return false }
                if filter == "upcoming", row.dueDate <= today { return false }
                let firm = firmName(data.contacts.first { $0.id == row.contactId }?.firmId ?? "", data)
                return matches("\(row.title) \(contactName(row.contactId, data)) \(firm)")
            }
            return order(rows, created: \.createdAt) { a, b in
                a.dueDate != b.dueDate ? a.dueDate < b.dueDate : before(a.title, b.title)
            }.map { row in
                let state = dateState(row, today: today, now: now)
                return Item(id: row.id, title: row.title,
                            subtitle: firmName(data.contacts.first { $0.id == row.contactId }?.firmId ?? "", data),
                            email: "", middle: contactName(row.contactId, data), trailing: state, overdue: state == "Overdue", archived: row.archived)
            }
        }
    }

    /// `localeCompare`: the locale's order, in which punctuation counts and sorts before letters
    /// and digits (Foundation's comparison skips it), so "=Eve" comes before "Ada".
    static func before(_ a: String, _ b: String) -> Bool {
        let wordA = a.first.map { $0.isLetter || $0.isNumber } ?? true, wordB = b.first.map { $0.isLetter || $0.isNumber } ?? true
        if wordA != wordB { return !wordA }
        return a.compare(b, options: [], range: nil, locale: .current) == .orderedAscending
    }

    /// The count line (`#crm-result-count`): "3 contacts", "1 follow-up".
    static func countLine(_ count: Int, _ section: CrmSection) -> String {
        let noun = section == .tasks ? "follow-up" : section == .firms ? "firm" : "contact"
        return "\(count) \(noun)\(count == 1 ? "" : "s")"
    }
}
