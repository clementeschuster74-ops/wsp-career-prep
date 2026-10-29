import SwiftUI

// src/components/applications/ApplicationDialog.tsx: add an application, or one application's
// details (a listed firm not tracked yet opens with its name filled in): the firm and role, where it
// stands, its dates, the posting and notes. Remove is here too, for one already saved.
//
// A form sheet with Cancel and Add or Save in its bar. The web's rules stay: Add or Save checks the
// firm and the posting's address and shows what to fix under the field (the web's words), moving
// focus to the first; a fuller list than 500 says so; nothing is cut while typing but the web's
// limits (80 for the firm, 120 for the role, 500 for the link, 2000 for notes). Dates are optional:
// Set date opens the date picker on today, and its x clears it. Remove asks first, with the web's
// words. What differs: the sheet asks before discarding typed changes (the web's dialog doesn't), so
// a swipe down can't lose a note.

struct ApplicationForm: View {
    let app: JobApplication?
    /// The listed firm this opened from, when it isn't tracked yet.
    let listed: String

    @Environment(ApplicationsStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var firm: String
    @State private var role: String
    @State private var stage: ApplicationStage
    /// `YYYY-MM-DD`, or "" for no date.
    @State private var applied: String
    @State private var next: String
    @State private var link: String
    @State private var notes: String
    @State private var errors: [Field: String] = [:]
    @State private var saveError = ""
    @State private var confirmingDiscard = false
    @State private var confirmingRemove = false
    @FocusState private var focus: Field?

    /// What the form started as, to tell whether anything was typed.
    private let initial: ApplicationDraft

    private enum Field: Hashable {
        case firm, link
    }

    init(app: JobApplication?, firm listed: String) {
        self.app = app
        self.listed = listed
        // A listed firm opens as its row shows it (Not applied); Add application assumes it's in.
        let start = app.map(ApplicationDraft.init) ?? ApplicationDraft(firm: listed, stage: listed.isEmpty ? .applied : .notApplied)
        initial = start
        _firm = State(initialValue: start.firm)
        _role = State(initialValue: start.role)
        _stage = State(initialValue: start.stage)
        _applied = State(initialValue: start.applied ?? "")
        _next = State(initialValue: start.closes ?? "")
        _link = State(initialValue: start.link)
        _notes = State(initialValue: start.notes)
    }

    private var draft: ApplicationDraft {
        // What the form doesn't show (the program, other dates, the star…) stays as saved.
        var draft = initial
        draft.firm = firm
        draft.role = role
        draft.stage = stage
        draft.applied = applied.isEmpty ? nil : applied
        draft.closes = next.isEmpty ? nil : next
        draft.link = link
        draft.notes = notes
        return draft
    }

    private var title: String {
        app?.firm ?? (listed.isEmpty ? "Add application" : listed)
    }

    /// What Remove does, and that a listed firm stays on the list.
    private var removeMessage: String {
        let stays = app.map { Firms.listed($0.firm) != nil } ?? false
        return "Its status, dates, link and notes are deleted from this device." + (stays ? " The firm stays listed, as Not applied." : "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    labeled("Firm", error: errors[.firm]) {
                        TextField("Firm", text: limited($firm, ApplicationsStore.FIELD_LIMITS.firm), prompt: Text("Goldman Sachs"))
                            .labelsHidden()
                            .focused($focus, equals: .firm)
                            .firmField()
                            .onChange(of: firm) { clear(.firm) }
                    }
                    suggestions
                    Picker("Status", selection: $stage) {
                        ForEach(ApplicationStage.allCases) { Text($0.label).tag($0) }
                    }
                    labeled("Role", optional: true) {
                        TextField("Role", text: limited($role, ApplicationsStore.FIELD_LIMITS.role), prompt: Text("2028 Investment Banking Summer Analyst"))
                            .labelsHidden()
                    }
                }
                .listRowBackground(Color.surface)

                Section {
                    OptionalDay(title: "Applied on", day: $applied)
                    VStack(alignment: .leading, spacing: 4) {
                        OptionalDay(title: "Closes", day: $next)
                        Text("A deadline, test or interview.")
                            .textStyle(.caption)
                            .foregroundStyle(.muted)
                    }
                }
                .listRowBackground(Color.surface)

                Section {
                    labeled("Posting link", optional: true, error: errors[.link]) {
                        TextField("Posting link", text: limited($link, ApplicationsStore.FIELD_LIMITS.link), prompt: Text("https://"))
                            .labelsHidden()
                            .focused($focus, equals: .link)
                            .linkField()
                            .onChange(of: link) { clear(.link) }
                    }
                    labeled("Notes", optional: true) {
                        TextField(
                            "Notes", text: limited($notes, ApplicationsStore.FIELD_LIMITS.notes),
                            prompt: Text("Who you spoke to, what the process looks like, what to prepare"), axis: .vertical
                        )
                        .labelsHidden()
                        .lineLimit(3...)
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Private to you and saved on this device.")
                            .foregroundStyle(.muted)
                        if !saveError.isEmpty {
                            Text(saveError).foregroundStyle(.weak)
                        }
                    }
                    .textStyle(.caption)
                }
                .listRowBackground(Color.surface)

                if app != nil {
                    Section {
                        Button("Remove", role: .destructive) { confirmingRemove = true }
                            .frame(minHeight: 44)
                    }
                    .listRowBackground(Color.surface)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(.page)
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if draft == initial { dismiss() } else { confirmingDiscard = true } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(app == nil ? "Add" : "Save", action: save)
                }
            }
            .confirmationDialog("Discard the changes in this form?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            } message: {
                Text("Your saved applications will stay unchanged.")
            }
            .confirmationDialog("Remove \(app?.firm ?? "")?", isPresented: $confirmingRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    if let app { store.remove(app.id) }
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(removeMessage)
            }
        }
        .interactiveDismissDisabled(draft != initial)
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 560)
        #endif
    }

    // MARK: Fields

    /// The web's field: its label (semibold, "(optional)" in Muted) over the control, and what to
    /// fix under it. The control keeps the label for VoiceOver.
    private func labeled<Content: View>(
        _ title: String, optional: Bool = false, error: String? = nil, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(title: title, optional: optional)
                .accessibilityHidden(true)
            content()
                .font(.inter(.regular, size: 16, relativeTo: .body))
                .frame(minHeight: 44)
            if let error {
                Text(error)
                    .textStyle(.label)
                    .foregroundStyle(.weak)
            }
        }
    }

    /// The web's datalist: the listed firms that match what's typed.
    @ViewBuilder private var suggestions: some View {
        let key = Firms.key(firm)
        if focus == .firm, !key.isEmpty {
            ForEach(Firms.all.filter { Firms.key($0).contains(key) && Firms.key($0) != key }.prefix(5), id: \.self) { name in
                Button(name) { firm = name }
                    .buttonStyle(.borderless)
                    .frame(minHeight: 44)
            }
        }
    }

    /// The text cut to the web's `maxlength`.
    private func limited(_ text: Binding<String>, _ max: Int) -> Binding<String> {
        Binding(get: { text.wrappedValue }, set: { text.wrappedValue = Progress.slice($0, max) })
    }

    /// Typing in a field takes back what was said about it, and the full-list line.
    private func clear(_ field: Field) {
        errors[field] = nil
        saveError = ""
    }

    // MARK: Saving

    private func save() {
        var found: [Field: String] = [:]
        if Utils.trim(firm).isEmpty { found[.firm] = "Write the firm’s name." }
        if ApplicationsStore.cleanLink(link) == nil {
            found[.link] = "Paste the posting’s web address, like careers.example.com/analyst."
        }
        errors = found
        if let first = [Field.firm, .link].first(where: { found[$0] != nil }) {
            focus = first
            AccessibilityNotification.Announcement(found[first] ?? "").post()
            return
        }
        if store.save(draft) != nil {
            dismiss()
        } else {
            saveError = "You can track up to \(ApplicationsStore.FIELD_LIMITS.count) applications."
            AccessibilityNotification.Announcement(saveError).post()
        }
    }
}

// MARK: - A field's label

/// The web's label: semibold Ink Strong, with "(optional)" regular in Muted after it.
private struct FieldLabel: View {
    let title: String
    let optional: Bool

    var body: some View {
        let name = Text(title).font(.inter(.semibold, size: 13, relativeTo: .footnote)).foregroundStyle(.inkStrong)
        let note = Text(optional ? " (optional)" : "").font(.inter(.regular, size: 13, relativeTo: .footnote)).foregroundStyle(.muted)
        Text("\(name)\(note)")
    }
}

// MARK: - An optional day

/// A date that may be left out: "Set date" (today, to change), then the system's date picker and a
/// button that clears it. The value is the web's `YYYY-MM-DD`, or "".
private struct OptionalDay: View {
    let title: String
    @Binding var day: String

    var body: some View {
        LabeledContent {
            if day.isEmpty {
                Button("Set date") { day = CrmRules.localDay() }
                    .buttonStyle(.borderless)
                    .frame(minHeight: 44)
                    .accessibilityLabel("Set \(title) date")
            } else {
                HStack(spacing: 4) {
                    DatePicker(title, selection: date, displayedComponents: .date)
                        .labelsHidden()
                    Button {
                        day = ""
                    } label: {
                        Image(icon: "lucide.x")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(.iconMuted)
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Clear \(title)")
                }
            }
        } label: {
            FieldLabel(title: title, optional: true)
        }
    }

    /// The day as the picker's date (noon, so no time zone moves it), and back.
    private var date: Binding<Date> {
        Binding(
            get: {
                let n = day.split(separator: "-").compactMap { Int($0) }
                return n.count == 3 ? Calendar.current.date(from: DateComponents(year: n[0], month: n[1], day: n[2], hour: 12)) ?? .now : .now
            },
            set: { day = CrmRules.localDay($0) }
        )
    }
}

// MARK: - Keyboards

private extension View {
    /// A firm's name: words capitalized, no autocorrect.
    func firmField() -> some View {
        #if os(iOS)
        textInputAutocapitalization(.words).autocorrectionDisabled()
        #else
        autocorrectionDisabled()
        #endif
    }

    /// A web address: the URL keyboard, no capitals, no autocorrect.
    func linkField() -> some View {
        #if os(iOS)
        keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
        #else
        autocorrectionDisabled()
        #endif
    }
}

#Preview("Add") {
    ApplicationForm(app: nil, firm: "")
        .environment(ApplicationsStore(defaults: nil))
}

#Preview("A listed firm") {
    ApplicationForm(app: nil, firm: "Evercore")
        .environment(ApplicationsStore(defaults: nil))
}
