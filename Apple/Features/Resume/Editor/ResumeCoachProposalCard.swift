import SwiftUI

// resume-builder/app/app.js `coachDraftMarkup` (app.js:2810-2869): a Coach reply's proposed changes
// under the reply. Review changes, one Toggle per change (the web's checkbox) with its description
// and what it changes (Before and After for a field or Design value, the new text, the bullets,
// and "Why this change" with the engine's line check), then Check selected changes when the engine
// ran the draft on a working copy and hasn't checked this selection yet, Preview changes once it
// has (the engine's page images, before and after), and Apply selected changes. Applied, the card
// says what changed, keeps the changes under "Compare", and offers Undo while they are still the
// latest step.

struct ResumeCoachProposalCard: View {
    let coach: ResumeCoach
    let message: ResumeCoach.Message

    @State private var library = ResumeLibrary.shared
    @State private var previewing = false

    init(coach: ResumeCoach, message: ResumeCoach.Message) {
        self.coach = coach
        self.message = message
    }

    var body: some View {
        let resume = library.current ?? .null
        let fields = library.engine?.designFields ?? .null
        let proposal = message.proposal ?? .null
        let changes = proposal["changes"]?.items ?? []
        let applied = message.applied
        let appliedCurrent = applied && message.appliedRevision == resume["revision"]?.integerValue
        let stale = coach.isStale(message)
        let readOnly = coach.permission == .readOnly
        let disabled = applied || stale || coach.busy || readOnly
        let matches = coach.reviewMatches(message)
        let selected = coach.selection(message)
        let ran = !proposal.text("runId").isEmpty
        let single = changes.count == 1 && changes[0].text("kind") == "set-formatting"
            ? ResumeCoach.describe(changes[0], in: resume, fields: fields) : nil
        let shown = applied ? changes.filter { message.appliedChangeIDs.contains($0.nodeID) } : changes
        VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: applied ? appliedCurrent ? "Changes applied" : "Applied to an earlier version" : single.map { "\($0) change" } ?? "Review changes")
                .font(.inter(.semibold, size: 17, relativeTo: .headline))
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
            if applied {
                Text(ResumeCoach.summary(message, in: resume, fields: fields))
            }
            if applied && !appliedCurrent {
                note("The resume has changed since this draft was applied.")
            } else if !applied && stale {
                note("Earlier resume version. Ask Coach for an updated draft.")
            }
            if ran && !applied && !matches {
                note("Check the selected changes to prepare your preview.")
                Button { coach.check(message.id) } label: {
                    Text("Check selected changes").frame(maxWidth: .infinity)
                }
                .pillButton(.quiet)
                .disabled(disabled || selected.isEmpty)
            }
            if applied {
                DisclosureGroup(shown.count == 1 ? "Compare change" : "Compare \(shown.count) changes") {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(shown, id: \.nodeID) { change in
                            ResumeCoachChangeRow(coach: coach, message: message, change: change, disabled: true)
                        }
                    }
                    .padding(.top, 8)
                }
                if coach.canUndo(message) {
                    Button("Undo") { coach.undoApplied(message.id) }
                        .pillButton(.quiet)
                        .disabled(coach.busy)
                        .accessibilityLabel("Undo these applied Coach changes")
                }
            } else {
                ForEach(changes, id: \.nodeID) { change in
                    ResumeCoachChangeRow(coach: coach, message: message, change: change, disabled: disabled)
                }
            }
            if !applied, proposal["layout"]?["remainingOverflow"]?.flagValue == true {
                note("Existing layout issues remain elsewhere. Exports stay blocked until they are resolved.")
            }
            if !applied {
                VStack(spacing: 10) {
                    if ran, matches, coach.previews[proposal.text("proposalHash")] != nil {
                        Button { previewing = true } label: {
                            Text("Preview changes").frame(maxWidth: .infinity)
                        }
                        .pillButton(.secondary)
                        .disabled(stale || coach.busy)
                    }
                    Button { coach.applySelected(message.id) } label: {
                        Text(verbatim: readOnly ? "Read only — edits disabled" : single.map { "Apply \($0.lowercased()) change" } ?? "Apply selected changes")
                            .frame(maxWidth: .infinity)
                    }
                    .pillButton(.primary)
                    .disabled(disabled || !matches || selected.isEmpty)
                }
            }
        }
        .font(.inter(.regular, size: 15, relativeTo: .subheadline))
        .foregroundStyle(.ink)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.card, in: .rect(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.cardBorder))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(applied ? "Applied resume changes" : "Proposed resume changes")
        .sheet(isPresented: $previewing) {
            if let preview = coach.previews[proposal.text("proposalHash")] {
                ResumeCoachPagePreview(preview: preview)
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).foregroundStyle(.muted)
    }
}

/// One proposed change: its Toggle (or name, once applied) and what it changes.
struct ResumeCoachChangeRow: View {
    let coach: ResumeCoach
    let message: ResumeCoach.Message
    let change: JSONValue
    let disabled: Bool

    @State private var library = ResumeLibrary.shared
    @State private var before = false

    init(coach: ResumeCoach, message: ResumeCoach.Message, change: JSONValue, disabled: Bool) {
        self.coach = coach
        self.message = message
        self.change = change
        self.disabled = disabled
    }

    var body: some View {
        let resume = library.current ?? .null
        let fields = library.engine?.designFields ?? .null
        let kind = change.text("kind")
        let target = change.text("targetId")
        let field = change.text("field")
        let label = kind == "replace-field" ? ResumeCoach.name(target, in: resume) : ResumeCoach.describe(change, in: resume, fields: fields)
        let excluded = message.excluded.contains(change.nodeID)
        // An old draft never shows today's text as its original wording.
        let original = change["originalValue"]
            ?? (!message.applied && !coach.isStale(message) ? ResumeTree.node(resume, target)?[field] : nil)
        let value = change["value"]
        let compared = kind == "replace-field" || kind == "set-formatting"
        let compact = compared && (kind == "set-formatting" || field != "text")
            && (value?.textValue ?? value?.canonical ?? "").count <= 120
        VStack(alignment: .leading, spacing: 8) {
            if message.applied {
                Text(label).font(.inter(.semibold, size: 15, relativeTo: .subheadline))
            } else {
                Toggle(isOn: Binding(
                    get: { !excluded },
                    set: { coach.setExcluded(message.id, change: change.nodeID, excluded: !$0) }
                )) {
                    Text(label).font(.inter(.semibold, size: 15, relativeTo: .subheadline))
                }
                .disabled(disabled)
            }
            if compact {
                VStack(alignment: .leading, spacing: 4) {
                    line("Before", ResumeCoach.comparison(change, original, fields: fields))
                    line("After", ResumeCoach.comparison(change, value, fields: fields))
                }
            } else if compared {
                Picker("Compare \(kind == "set-formatting" ? "formatting" : "wording") for \(label)", selection: $before) {
                    Text("Before").tag(true)
                    Text("After").tag(false)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                // Both versions held in place, so switching keeps the row's height.
                ZStack(alignment: .topLeading) {
                    Text(ResumeCoach.comparison(change, original, fields: fields))
                        .opacity(before ? 1 : 0)
                        .accessibilityHidden(!before)
                        .accessibilityLabel("Before: \(ResumeCoach.comparison(change, original, fields: fields))")
                    Text(ResumeCoach.comparison(change, value, fields: fields))
                        .opacity(before ? 0 : 1)
                        .accessibilityHidden(before)
                        .accessibilityLabel("After: \(ResumeCoach.comparison(change, value, fields: fields))")
                }
                .fixedSize(horizontal: false, vertical: true)
            } else if !change.text("text").isEmpty {
                Text(change.text("text"))
            }
            if kind == "delete-section" {
                let count = change["removedItemCount"]?.integerValue
                let items = count.map { String($0) } ?? "all"
                Text("Removes this section and \(items) item\(count == 1 ? "" : "s") inside it. Undo restores them.")
            }
            if kind == "add-entry", let entry = change["fields"]?.fields {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Self.order(entry.keys), id: \.self) { key in
                        if let text = entry[key]?.textValue, !text.isEmpty {
                            line(Self.title(key), text)
                        }
                    }
                }
            }
            if let bullets = change["bullets"]?.items {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(bullets.enumerated()), id: \.offset) { _, bullet in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(verbatim: "•").accessibilityHidden(true)
                            Text(bullet.text("text"))
                        }
                    }
                }
            }
            let reason = change.text("rationale")
            if !reason.isEmpty, !ResumeCoach.requested(change, message.proposal ?? .null, fields: fields) {
                DisclosureGroup("Why this change") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(reason)
                        ForEach(Array(measures.enumerated()), id: \.offset) { _, measure in
                            let lines = measure["lines"]?.integerValue ?? 0
                            Text("\(lines) line\(lines == 1 ? "" : "s") · \(measure["characters"]?.integerValue ?? 0) characters · PDF checked")
                                .foregroundStyle(.muted)
                        }
                    }
                    .padding(.top, 6)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func line(_ name: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(name).foregroundStyle(.muted)
            Text(value)
        }
        .accessibilityElement(children: .combine)
    }

    /// The engine's line check for this change's bullets.
    private var measures: [JSONValue] {
        let texts = (change["bullets"]?.items ?? []).map { $0.text("text") }
        return (message.proposal?["layout"]?["bullets"]?.items ?? []).filter { bullet in
            guard let text = bullet["text"]?.textValue else { return false }
            return bullet.text("nodeId") == change.text("targetId") || text == change.text("text") || texts.contains(text)
        }
    }

    /// `GPA`, or the field's name capitalized.
    static func title(_ key: String) -> String {
        key == "gpa" ? "GPA" : key.prefix(1).uppercased() + String(key.dropFirst())
    }

    /// An entry's fields in reading order (the web keeps the engine's order, which JSON objects
    /// here don't carry).
    static func order(_ keys: Dictionary<String, JSONValue>.Keys) -> [String] {
        let known = ["organization", "role", "label", "value", "location", "date", "degree", "gpa"]
        return known.filter { keys.contains($0) } + keys.filter { !known.contains($0) }.sorted()
    }
}

/// Preview changes (`#coach-page-preview`): the engine's page with the selected changes, and as it
/// was before them.
struct ResumeCoachPagePreview: View {
    let preview: ResumeCoach.Preview

    @State private var after = true
    @Environment(\.dismiss) private var dismiss

    init(preview: ResumeCoach.Preview) {
        self.preview = preview
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                // Both pages held in place, so switching keeps the scroll position.
                ZStack(alignment: .top) {
                    page(preview.before, "Resume before the proposed changes").opacity(after ? 0 : 1).accessibilityHidden(after)
                    page(preview.after, "Resume with the selected proposed changes").opacity(after ? 1 : 0).accessibilityHidden(!after)
                }
                .padding(16)
            }
            .background(.page)
            .safeAreaBar(edge: .top) {
                Picker("Page version", selection: $after) {
                    Text("Before").tag(false)
                    Text("After").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .navigationTitle("Preview changes")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() } label: {
                        Label("Close preview", icon: "lucide.x")
                    }
                    .labelStyle(.iconOnly)
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
    }

    @ViewBuilder private func page(_ data: Data, _ label: String) -> some View {
        #if os(iOS)
        if let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFit().accessibilityLabel(label)
        }
        #else
        if let image = NSImage(data: data) {
            Image(nsImage: image).resizable().scaledToFit().accessibilityLabel(label)
        }
        #endif
    }
}
