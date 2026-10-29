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
                    form = UpcomingRules.Draft(kind: .interview, firm: "", date: "")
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
                            : UpcomingRules.Draft(saved: true, kind: .interview, firm: goals.bank, date: goals.interviewDate ?? "")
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
                form = UpcomingRules.Draft(saved: true, kind: .interview, firm: bank, date: date)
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

    private var planner: Plan.Builder { injectedPlanner ?? .shared }

    /// An interview sets the study plan's bank and day.
    private func save(_ was: UpcomingRules.Draft, _ next: UpcomingRules.Draft) {
        let goals = goalsStore.goals
        var updated = goals
        updated.bank = Progress.slice(Utils.trim(next.firm), GoalsStore.MAX_BANK)
        updated.interviewDate = next.date
        planner.saveGoals(goals, updated, roles.role, in: catalog)
        saves += 1
    }

    private func delete(_ was: UpcomingRules.Draft) {
        let goals = goalsStore.goals
        var updated = goals
        updated.bank = ""
        updated.interviewDate = nil
        planner.saveGoals(goals, updated, roles.role, in: catalog)
    }
}

/// Upcoming's words and its form's draft.
enum UpcomingRules {
    /// What the date form holds: what (Interview), when, and the firm; `saved` once it exists.
    struct Draft: Hashable, Identifiable {
        enum Kind: String, CaseIterable, Hashable { case interview }
        var saved = false
        var kind: Kind
        var firm: String
        var date: String
        var id: String { "\(saved) \(kind) \(firm) \(date)" }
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

/// One date to add or edit: the firm (optional for an interview), then when; Delete once it's saved.
private struct UpcomingForm: View {
    let draft: UpcomingRules.Draft
    let onSave: (UpcomingRules.Draft, UpcomingRules.Draft) -> Void
    let onDelete: (UpcomingRules.Draft) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var firm = ""
    @State private var date = ""
    @State private var loaded = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                SwiftUI.Section {
                    TextField("Firm", text: $firm, prompt: Text("Optional"))
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textContentType(.organizationName)
                        #endif
                        .focused($focused)
                        .onChange(of: firm) { _, now in
                            if now.utf16.count > GoalsStore.MAX_BANK { firm = Progress.slice(now, GoalsStore.MAX_BANK) }
                        }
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
                        onSave(draft, UpcomingRules.Draft(saved: true, kind: draft.kind, firm: firm, date: date))
                        dismiss()
                    }
                    .disabled(date.isEmpty || GoalsStore.daysUntil(date) < 0)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                firm = draft.firm
                date = draft.date
                focused = true
            }
        }
    }
}
