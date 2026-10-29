import SwiftUI

// Upcoming dates (src/components/home/Upcoming.tsx), in the order that matters: the interview the
// study plan works toward (the bank, the day, the countdown and the plan under it), then the banks
// the Applications tracker has at an interview stage, opening and closing, the starred with no
// date after. Every date is added and edited in one small form (what, when, and the firm): an
// interview sets the study plan's, the others go in the tracker. Without an interview its row is
// the cyan words to add one, and with no banks the list sends the student to the tracker to star
// some.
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
    @State private var form: UpcomingRules.Draft?
    @State private var saves = 0

    init(progress: Progress.State) {
        self.progress = progress
    }

    var body: some View {
        let goals = goalsStore.goals
        let days = goals.interviewDate.map { GoalsStore.daysUntil($0) }
        VStack(alignment: .leading, spacing: 8) {
            HomeSectionHeader("Upcoming dates") {
                Button {
                    form = UpcomingRules.Draft(kind: .closes, firm: "", date: "")
                } label: {
                    Image(icon: "lucide.plus")
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(.iconMuted)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.trailing, -12)
                .accessibilityLabel("Add a date")
            }
            VStack(alignment: .leading, spacing: 0) {
                if let date = goals.interviewDate, let days, days >= 0 {
                    interviewCard(date: date, bank: goals.bank, days: days)
                } else {
                    // No interview yet, or it has passed: one row.
                    Button {
                        form = days == nil
                            ? UpcomingRules.Draft(kind: .interview, firm: "", date: "")
                            : UpcomingRules.Draft(source: .interview, kind: .interview, firm: goals.bank, date: goals.interviewDate ?? "")
                    } label: {
                        HStack(spacing: 12) {
                            landmark
                            if let date = goals.interviewDate, days != nil {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Your interview on \(UpcomingRules.day(date)) has passed")
                                        .font(.inter(.medium, size: 15, relativeTo: .subheadline))
                                        .foregroundStyle(.inkStrong)
                                    Text("Update the date")
                                        .font(.inter(.medium, size: 14, relativeTo: .subheadline))
                                        .foregroundStyle(.brand)
                                }
                            } else {
                                Text("Add your interview")
                                    .font(.inter(.medium, size: 15, relativeTo: .subheadline))
                                    .foregroundStyle(.brand)
                            }
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                        .padding(.horizontal, 16)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                banks(goals: goals)
            }
            .homeCardSurface()
        }
        .sheet(item: $form) { draft in
            UpcomingForm(draft: draft, onSave: save, onDelete: delete)
                .presentationDetents([.medium, .large])
        }
        .sensoryFeedback(.success, trigger: saves)
    }

    private var landmark: some View {
        Image(icon: "lucide.landmark")
            .font(.system(size: 22, weight: .regular))
            .foregroundStyle(.iconMuted)
            .accessibilityHidden(true)
    }

    /// The interview the plan works toward: the bank (or "Your interview"), the day, how long until
    /// it, and the plan's row under a hairline. The top opens it in the form.
    private func interviewCard(date: String, bank: String, days: Int) -> some View {
        VStack(spacing: 0) {
            Button {
                form = UpcomingRules.Draft(source: .interview, kind: .interview, firm: bank, date: date)
            } label: {
                HStack(spacing: 12) {
                    landmark
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: bank.isEmpty ? "Your interview" : bank)
                            .font(.inter(.semibold, size: 17, relativeTo: .headline))
                            .tracking(-0.2)
                            .foregroundStyle(.inkStrong)
                        Text(UpcomingRules.day(date, weekday: true))
                            .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                            .foregroundStyle(.cardBody)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Group {
                        if days > 1 {
                            Text("\(Text(String(days)).font(.inter(.bold, size: 26, relativeTo: .title2)).foregroundStyle(.inkStrong)) days")
                                .font(.inter(.regular, size: 14, relativeTo: .subheadline))
                                .foregroundStyle(.cardBody)
                        } else {
                            Text(UpcomingRules.countdown(days))
                                .font(.inter(.semibold, size: 15, relativeTo: .subheadline))
                                .foregroundStyle(.inkStrong)
                        }
                    }
                    .monospacedDigit()
                    .fixedSize()
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(bank.isEmpty ? "Your interview" : bank), \(UpcomingRules.day(date, weekday: true)), \(UpcomingRules.countdown(days))")
            .accessibilityHint("Edit")
            .accessibilityAddTraits(.isButton)
            Divider().overlay(Color.cardBorder)
            PlanLine(showsPlan: Bindable(router).showsPlan)
                .padding(.horizontal, 16)
        }
    }

    /// The banks: those the tracker has at an interview stage (unless it's the interview above),
    /// opening, closing and starred; with none, the way to star some.
    private func banks(goals: GoalsStore.Goals) -> some View {
        let all = UpcomingRules.banks(tracker.applications)
        let listed = all.filter { !($0.interviewing != nil && !goals.bank.isEmpty && UpcomingRules.firmKey($0.firm) == UpcomingRules.firmKey(goals.bank)) }
        return VStack(spacing: 0) {
            ForEach(listed) { b in
                Divider().overlay(Color.cardBorder)
                // The program only tells two entries of one bank apart.
                let twice = all.filter { UpcomingRules.firmKey($0.firm) == UpcomingRules.firmKey(b.firm) }.count > 1
                Button {
                    form = UpcomingRules.draft(for: b)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: b.firm + (twice ? " · \(b.program.label)" : ""))
                            .font(.inter(.medium, size: 15, relativeTo: .subheadline))
                            .foregroundStyle(.inkStrong)
                        if let line = UpcomingRules.line(b) {
                            Text(verbatim: line)
                                .font(.inter(b.interviewing != nil ? .medium : .regular, size: 14, relativeTo: .subheadline))
                                .monospacedDigit()
                                .foregroundStyle(b.interviewing != nil ? Color.brand : Color.cardBody)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                #if os(iOS)
                .hoverEffect(.highlight)
                #endif
            }
            if listed.isEmpty {
                Divider().overlay(Color.cardBorder)
                Button {
                    router.page = .applications
                } label: {
                    HStack(spacing: 12) {
                        Image(icon: "web.star")
                            .font(.system(size: 18, weight: .regular))
                            .foregroundStyle(.iconMuted)
                            .accessibilityHidden(true)
                        Text("Star banks to follow")
                            .font(.inter(.medium, size: 15, relativeTo: .subheadline))
                            .foregroundStyle(.brand)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .padding(.horizontal, 16)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Application dates")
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
        if was.source == .interview && next.kind != .interview { setInterview("", nil) }
        if case .entry(let id, let kind) = was.source, next.kind == .interview { tracker.clearDate(kind, entry: id) }
        if let kind = next.kind.tracker {
            var entry: (id: String, kind: ApplicationDateKind)?
            if case .entry(let id, let old) = was.source { entry = (id, old) }
            tracker.setDate(next.date, of: kind, firm: next.firm, entry: entry)
        } else {
            setInterview(next.firm, next.date)
        }
        saves += 1
    }

    private func delete(_ was: UpcomingRules.Draft) {
        switch was.source {
        case .interview: setInterview("", nil)
        case .entry(let id, let kind): tracker.clearDate(kind, entry: id)
        case .none: break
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
            return "\(next.kind == .opens ? "Opens" : "Closes") \(day(next.date)) · \(countdown(GoalsStore.daysUntil(next.date, now)))"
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

    /// "Today", "Tomorrow" or "12 days".
    static func countdown(_ n: Int) -> String { n == 0 ? "Today" : n == 1 ? "Tomorrow" : "\(n) days" }

    /// "Nov 1", or "Sat, Nov 1" with the weekday.
    static func day(_ date: String, weekday: Bool = false) -> String {
        guard let d = Welcome.day(date) else { return date }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = weekday ? "EEE, MMM d" : "MMM d"
        return f.string(from: d)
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

    var body: some View {
        NavigationStack {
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
                    Picker("What", selection: $kind) {
                        ForEach(UpcomingRules.Draft.Kind.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.menu)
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
            .navigationTitle(draft.saved ? "Edit \(draft.firm.isEmpty ? "your interview" : draft.firm)" : "Add a date")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(draft, UpcomingRules.Draft(kind: kind, firm: firm, date: date))
                        dismiss()
                    }
                    // A firm (not just spaces) unless it's an interview, and a day from today on.
                    .disabled(date.isEmpty || GoalsStore.daysUntil(date) < 0 || (kind != .interview && Utils.trim(firm).isEmpty))
                }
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
