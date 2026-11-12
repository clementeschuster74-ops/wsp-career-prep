import SwiftUI

// Upcoming dates (src/components/home/Upcoming.tsx), in the order that matters: the interview the
// study plan works toward (the bank, the day, the countdown and the plan under it), then the banks
// the Applications tracker has at an interview stage, opening and closing, the starred with no
// date after. Each is a row in one tile, every row led by the same 54 pt date tile: the month over
// the day for a firm date; for a bank with no date yet (at an interview stage, or starred) the same
// tile empty, a dashed hairline round a plus, since the row adds one (owner, 2026-11-11: one row
// shape). The stage is in Prep Cyan; a date within a week says how soon in Ink Strong.
// Every date is added and edited in one small form (what, when, and the firm): an interview sets
// the study plan's, the others go in the tracker. Without an interview there is no row: the
// heading's Add starts with one. With no banks the list sends the student to the tracker to star some.
//
// Native touches: the form is a system Form in a sheet (iPhone) or popover (iPad and Mac), with
// Cancel and Save in its bar and Delete as a destructive row; one success haptic on Save.

struct UpcomingSection: View {
    let progress: Progress.State

    @Environment(GoalsStore.self) private var goalsStore
    @Environment(ApplicationsStore.self) private var tracker
    @Environment(RoleStore.self) private var roles
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?
    @Environment(Router.self) private var router
    @Environment(\.content) private var catalog
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var form: UpcomingRules.Draft?
    @State private var saves = 0

    init(progress: Progress.State) {
        self.progress = progress
    }

    var body: some View {
        let goals = goalsStore.goals
        let days = goals.interviewDate.map { GoalsStore.daysUntil($0) }
        // The banks: those the tracker has at an interview stage (unless it's the interview above),
        // opening, closing and starred.
        let all = UpcomingRules.banks(tracker.applications)
        let listed = all.filter { !($0.interviewing != nil && !goals.bank.isEmpty && UpcomingRules.firmKey($0.firm) == UpcomingRules.firmKey(goals.bank)) }
        HomeTile("Upcoming dates", rows: true) {
            SectionLink(title: "Add") {
                // With no interview yet, Add starts with one (owner, 2026-11-08: one Add, less text).
                form = UpcomingRules.Draft(kind: goals.interviewDate == nil ? .interview : .closes, firm: "", date: "")
            }
            .accessibilityLabel("Add a date")
        } content: {
            // The hairlines start at the names, which sit under their tiles at accessibility sizes.
            HomeRowGroup(inset: typeSize.isAccessibilitySize ? Space.base : Space.base + DateRow.tileSize + 14) {
                interview(goals: goals, days: days)
                ForEach(listed) { b in
                    // The program only tells two entries of one bank apart.
                    let twice = all.filter { UpcomingRules.firmKey($0.firm) == UpcomingRules.firmKey(b.firm) }.count > 1
                    DateRow(
                        date: b.interviewing == nil ? b.next?.date : nil, title: b.firm + (twice ? " · \(b.program.label)" : ""),
                        detail: UpcomingRules.line(b), accent: b.interviewing != nil,
                        soon: b.interviewing == nil && b.next.map { GoalsStore.daysUntil($0.date) <= 7 } == true
                    ) {
                        form = UpcomingRules.draft(for: b)
                    }
                    // A row a saved date adds arrives as the app's list rows do.
                    .transition(Motion.transition(reduceMotion: reduceMotion))
                }
                // With no banks, the way to star some.
                if listed.isEmpty {
                    Button {
                        router.page = .applications
                    } label: {
                        HStack(spacing: 14) {
                            Image(icon: "web.star")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(.iconMuted)
                                .frame(width: 22)
                                .accessibilityHidden(true)
                            Text("Star banks to follow")
                                .textStyle(.title)
                                .foregroundStyle(.brand)
                        }
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                        .padding(.horizontal, Space.base)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Application dates")
        }
        .sheet(item: $form) { draft in
            UpcomingForm(draft: draft, onSave: save, onDelete: delete)
                .presentationDetents([.medium, .large])
        }
        .sensoryFeedback(.success, trigger: saves)
    }

    /// The interview the plan works toward: the bank (or "Your interview"), how long until it, and
    /// the plan's row under a hairline; or the words to update the date once it has passed.
    @ViewBuilder private func interview(goals: GoalsStore.Goals, days: Int?) -> some View {
        if let date = goals.interviewDate, let days, days >= 0 {
            let name = goals.bank.isEmpty ? "Your interview" : goals.bank
            let when = UpcomingRules.day(date, weekday: true)
            VStack(spacing: 0) {
                // The tile shows the day; the line only how soon.
                DateRow(date: date, title: name, detail: days < 2 ? UpcomingRules.countdown(days) : "In \(days) days", soon: days <= 7) {
                    form = UpcomingRules.Draft(source: .interview, kind: .interview, firm: goals.bank, date: date)
                }
                .accessibilityLabel("\(name), \(when), \(UpcomingRules.countdown(days))")
                .accessibilityHint("Edit")
                Rectangle().fill(Color.cardBorder).frame(height: 1).padding(.leading, Space.base)
                PlanLine(showsPlan: Bindable(router).showsPlan)
                    .padding(.horizontal, Space.base)
            }
            .transition(Motion.transition(reduceMotion: reduceMotion))
        } else if let date = goals.interviewDate, days != nil {
            // The interview has passed.
            DateRow(
                date: date, title: "Your interview on \(UpcomingRules.day(date)) has passed",
                detail: "Update the date", accent: true
            ) {
                form = UpcomingRules.Draft(source: .interview, kind: .interview, firm: goals.bank, date: date)
            }
        }
    }

    private var planner: Plan.Builder { injectedPlanner ?? .shared }

    /// The study plan's interview: the bank (optional) and the day; nil clears it.
    private func setInterview(_ bank: String, _ date: String?) {
        let goals = goalsStore.goals
        var updated = goals
        updated.bank = Progress.slice(Utils.trim(bank), GoalsStore.MAX_BANK)
        updated.interviewDate = date
        planner.saveGoals(goals, updated, roles.role, in: catalog)
    }

    /// Upcoming.tsx's `onSave`: moving a date between the interview and the tracker clears where it
    /// was; an interview sets the study plan's, the others go in the tracker.
    private func save(_ was: UpcomingRules.Draft, _ next: UpcomingRules.Draft) {
        // The row it adds or moves eases into the list.
        withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { apply(was, next) }
        saves += 1
    }

    private func apply(_ was: UpcomingRules.Draft, _ next: UpcomingRules.Draft) {
        if was.source == .interview && next.kind != .interview { setInterview("", nil) }
        if case .entry(let id, let kind) = was.source, next.kind == .interview { tracker.clearDate(kind, entry: id) }
        if let kind = next.kind.tracker {
            var entry: (id: String, kind: ApplicationDateKind)?
            if case .entry(let id, let old) = was.source { entry = (id, old) }
            tracker.setDate(next.date, of: kind, firm: next.firm, entry: entry)
        } else {
            setInterview(next.firm, next.date)
        }
    }

    private func delete(_ was: UpcomingRules.Draft) {
        switch was.source {
        case .interview: setInterview("", nil)
        case .entry(let id, let kind): tracker.clearDate(kind, entry: id)
        case .none: break
        }
    }
}

/// A dated row (Figma "Row v2" with a date tile): the tile, the name in Title 2, one Callout line
/// under it, in Prep Cyan when it says where the interview stands and in Ink Strong when the date is
/// within a week. The row is the button.
private struct DateRow: View {
    /// The tile's side at the usual sizes; it grows with its words at larger ones.
    static let tileSize: CGFloat = 54

    /// The firm date, or nil: no date yet, so the row adds one.
    let date: String?
    let title: String
    let detail: String?
    var accent = false
    /// Within seven days.
    var soon = false
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var plusSize: CGFloat = 20

    var body: some View {
        // At accessibility sizes the tile (which grows with its words) goes over the text.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.tight))
            : AnyLayout(HStackLayout(spacing: 14))
        // A firm at an interview stage has no date to add: its line says the stage.
        let label = [title, detail, date == nil && !accent ? "no date yet, add one" : nil].compactMap { $0 }.joined(separator: ", ")
        Button(action: action) {
            layout {
                tile
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .textStyle(.title)
                        .foregroundStyle(.inkStrong)
                    if let detail {
                        Text(verbatim: detail)
                            .textStyle(accent || soon ? .calloutMedium : .callout)
                            .monospacedDigit()
                            .foregroundStyle(accent ? Color.brand : soon ? .inkStrong : .muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Space.base)
            .padding(.vertical, Space.snug)
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
    }

    /// "NOV" over "15".
    private func face(month: String, day: String) -> some View {
        VStack(spacing: 0) {
            Text(verbatim: month)
                .textStyle(.label)
                .textCase(.uppercase)
                .foregroundStyle(.muted)
            Text(verbatim: day)
                .textStyle(.title)
                .monospacedDigit()
                .foregroundStyle(.inkStrong)
        }
    }

    /// The month over the day on the row fill; with no date, the same tile empty: a dashed hairline
    /// round a plus.
    private var tile: some View {
        let shape = RoundedRectangle(cornerRadius: Space.snug, style: .continuous)
        return Group {
            if let date, let tile = UpcomingRules.tile(date) {
                face(month: tile.month, day: tile.day)
            } else {
                // A date's words, unseen, keep it the size of the others at every text size.
                face(month: "Nov", day: "30")
                    .hidden()
                    .overlay {
                        // No date: a plus to add one; at an interview stage, the calendar clock.
                        Image(icon: accent ? "lucide.calendar-clock" : "lucide.plus")
                            .font(.system(size: plusSize))
                            .foregroundStyle(accent ? Color.brand : Color.muted)
                    }
                    .accessibilityHidden(true)
            }
        }
        .padding(Space.hair)
        .frame(minWidth: Self.tileSize, minHeight: Self.tileSize)
        .background {
            if date == nil, !accent {
                shape.strokeBorder(Color.controlBorder, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            } else {
                shape.fill(Color.row)
            }
        }
    }
}

/// Upcoming's words and its form's draft.
enum UpcomingRules {
    /// What the date form holds: where it came from (the interview, a tracker date, or nothing
    /// yet), what (Interview, Opens, Closes), when, and the firm.
    struct Draft: Hashable, Identifiable {
        enum Source: Hashable { case none, interview, entry(id: String, kind: ApplicationDateKind) }
        enum Kind: String, CaseIterable, Hashable {
            case interview, opens, closes
            var label: String { self == .interview ? "Interview" : self == .opens ? "Opens" : "Closes" }
            var tracker: ApplicationDateKind? { self == .opens ? .opens : self == .closes ? .closes : nil }
        }
        var source: Source = .none
        var kind: Kind
        var firm: String
        var date: String
        /// Saved already (it has a date): the form offers Delete.
        var saved: Bool { source != .none && !date.isEmpty }
        var id: String { "\(source) \(kind) \(firm) \(date)" }
    }

    /// One bank on Home (applicationDates.ts `Bank`): the interview stage the tracker has it at, if
    /// any; its next date still ahead; else whether it's open now.
    struct Bank: Hashable, Identifiable {
        let id: String
        let firm: String
        let program: ApplicationProgram
        let interviewing: ApplicationStage?
        let next: (kind: ApplicationDateKind, date: String)?
        let open: Bool

        static func == (a: Bank, b: Bank) -> Bool {
            a.id == b.id && a.firm == b.firm && a.interviewing == b.interviewing && a.next?.date == b.next?.date
                && a.next?.kind == b.next?.kind && a.open == b.open
        }
        func hash(into h: inout Hasher) { h.combine(id) }
    }

    /// `firmKey`: a firm's name for matching, without case, accents, "&" or punctuation.
    static func firmKey(_ name: String) -> String {
        name.decomposedStringWithCompatibilityMapping.lowercased()
            .replacingOccurrences(of: "&", with: "and")
            .filter { ("a"..."z").contains($0) || ("0"..."9").contains($0) }
    }

    /// applicationDates.ts `banksOf` (the tracker's own dates): the banks at an interview stage,
    /// the starred ones and the others with a date ahead: interviews, openings, closings, each
    /// soonest first; then those with no date (starred) by name.
    static func banks(_ entries: [JobApplication], now: Double = Progress.now()) -> [Bank] {
        let today = Activity.dayKey(now)
        func rank(_ b: Bank) -> Int { b.interviewing != nil ? 0 : b.next?.kind == .opens ? 1 : b.next != nil ? 2 : 3 }
        return entries.compactMap { e -> Bank? in
            let interviewing = e.stage.isInterviewing ? e.stage : nil
            let dates: [(kind: ApplicationDateKind, date: String)] = [(.opens, e.opens), (.closes, e.closes)]
                .compactMap { k, d in d.map { (k, $0) } }
            let next = dates.first { GoalsStore.daysUntil($0.date, now) >= 0 }
            guard interviewing != nil || next != nil || e.starred else { return nil }
            let open = next == nil && ApplicationsStore.openStatus(opens: e.opens, closes: e.closes, today: today) == .open
            return Bank(id: e.id, firm: e.firm, program: e.program, interviewing: interviewing, next: next, open: open)
        }
        .stableSorted { a, b in
            if rank(a) != rank(b) { return rank(a) < rank(b) }
            let x = a.next?.date ?? "9999", y = b.next?.date ?? "9999"
            if x != y { return x < y }
            return a.firm.localizedCaseInsensitiveCompare(b.firm) == .orderedAscending
        }
    }

    /// A bank row's second line: its interview stage, or when and how long until, or "Open".
    static func line(_ b: Bank, now: Double = Progress.now()) -> String? {
        if let stage = b.interviewing { return stage.label }
        if let next = b.next {
            // The tile beside it shows the day, so the line says only how soon.
            let n = GoalsStore.daysUntil(next.date, now)
            return "\(next.kind == .opens ? "Opens" : "Closes") \(n == 0 ? "today" : n == 1 ? "tomorrow" : "in \(n) days")"
        }
        return b.open ? "Open" : nil
    }

    /// What a bank row opens: an interview stage asks for the interview's day; a date opens to edit;
    /// with none ahead, the form adds one.
    static func draft(for b: Bank) -> Draft {
        if b.interviewing != nil { return Draft(kind: .interview, firm: b.firm, date: "") }
        if let next = b.next {
            return Draft(source: .entry(id: b.id, kind: next.kind), kind: next.kind == .opens ? .opens : .closes, firm: b.firm, date: next.date)
        }
        return Draft(source: .entry(id: b.id, kind: .closes), kind: .closes, firm: b.firm, date: "")
    }

    /// A day's date tile: "Nov" over "15".
    static func tile(_ date: String) -> (month: String, day: String)? {
        guard let d = Welcome.day(date) else { return nil }
        return (DateText.string(d, "MMM"), DateText.string(d, "d"))
    }

    /// "Today", "Tomorrow" or "12 days".
    static func countdown(_ n: Int) -> String { n == 0 ? "Today" : n == 1 ? "Tomorrow" : "\(n) days" }

    /// "Nov 1", or "Sat, Nov 1" with the weekday.
    static func day(_ date: String, weekday: Bool = false) -> String {
        guard let d = Welcome.day(date) else { return date }
        return DateText.string(d, weekday ? "EEE, MMM d" : "MMM d")
    }
}

/// One date to add or edit: the firm (optional for an interview), then what and when; Delete once
/// it's saved.
private struct UpcomingForm: View {
    let draft: UpcomingRules.Draft
    let onSave: (UpcomingRules.Draft, UpcomingRules.Draft) -> Void
    let onDelete: (UpcomingRules.Draft) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var firm = ""
    @State private var kind = UpcomingRules.Draft.Kind.interview
    @State private var date = ""
    @State private var loaded = false
    @FocusState private var focused: Bool

    private var form: some View {
        Form {
            SwiftUI.Section {
                TextField("Firm", text: $firm, prompt: Text(kind == .interview ? "Optional" : "e.g. Evercore"))
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textContentType(.organizationName)
                    #endif
                    .focused($focused)
                    .onChange(of: firm) { _, now in
                        if now.utf16.count > 80 { firm = Progress.slice(now, 80) }
                    }
                SelectRow(title: "What", selection: $kind, options: UpcomingRules.Draft.Kind.allCases.map { ($0, $0.label) })
                LabeledContent("When") {
                    InterviewDateField(date: $date)
                }
            }
            if draft.saved {
                SwiftUI.Section {
                    Button("Delete", role: .destructive) {
                        onDelete(draft)
                        dismiss()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .font(TextStyle.body.font)
    }

    var body: some View {
        NavigationStack {
            // Sheet header v2 for a sheet that saves: Cancel and Save in the bar, the title in Title 1
            // under them, no close circle.
            VStack(spacing: 0) {
                SheetHeader(draft.saved ? "Edit \(draft.firm.isEmpty ? "your interview" : draft.firm)" : "Add a date", top: 0)
                form
            }
            .background(.page)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(draft, UpcomingRules.Draft(kind: kind, firm: firm, date: date))
                        dismiss()
                    }
                    // A firm (not just spaces) unless it's an interview, and a day from today on.
                    .disabled(date.isEmpty || GoalsStore.daysUntil(date) < 0 || (kind != .interview && Utils.trim(firm).isEmpty))
                }
                .sharedBackgroundVisibility(.hidden)
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                firm = draft.firm
                kind = draft.kind
                date = draft.date
                focused = true
            }
        }
    }
}
