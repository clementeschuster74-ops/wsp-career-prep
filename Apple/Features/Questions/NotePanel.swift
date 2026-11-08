import SwiftUI

// The question's private note (QuestionDetail.tsx `NotePanel`): "Note {NUM}" over the question, a
// text field that saves as you type (after a short pause, and when the panel closes, so there is no
// Save), a quiet "Saved", a counter near the 2,000-character limit and Delete note once there is
// one. The AI Coach reads it. The page shows it as a sheet (medium and large detents on iPhone), as
// the web's is a modal drawer.
// The rules (pause, limit, counter) are `NoteDraft`, pinned by CardRulesTests.
struct NotePanel: View {
    let question: Question

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var draft: NoteDraft
    @FocusState private var focused: Bool
    @State private var confirmingDelete = false

    init(question: Question, progress: ProgressStore) {
        self.question = question
        let id = question.id
        _draft = State(initialValue: NoteDraft(note: progress.noteOf(id) ?? "") { progress.setNote(id, $0) })
    }

    static let placeholder = "What to remember, a mistake you made, how you'd say it…"
    static let hint = "Private, saved on this device. Coach sees it when you practice this question."

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                // The question, under the title (it was the bar's subtitle).
                Text(verbatim: question.q)
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                    .padding(.bottom, Space.snug)
                editor
                // The privacy line stays, as a Callout on its own.
                Text(verbatim: Self.hint)
                    .textStyle(.callout)
                    .foregroundStyle(.muted)
                    .padding(.top, Space.tight)
                    .accessibilityHidden(true)
                status
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .background(Color.page)
            .sheetHeader("Note \(question.number)", closeLabel: "Close note") { dismiss() }
        }
        .tint(.brand)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onDisappear { draft.flush() }
        .onChange(of: scenePhase) { if scenePhase != .active { draft.flush() } }
        .task { focused = true }
    }

    private var editor: some View {
        TextEditor(text: Binding(get: { draft.text }, set: { draft.edit($0) }))
            .environment(\.font, TextStyle.body.font)
            .foregroundStyle(.ink)
            .scrollContentBackground(.hidden)
            .focused($focused)
            .padding(8)
            .frame(minHeight: 128, maxHeight: .infinity)
            .background(.surface, in: .rect(cornerRadius: Corner.card, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(.controlBorder) }
            .overlay(alignment: .topLeading) {
                if draft.text.isEmpty {
                    Text(verbatim: Self.placeholder)
                        .textStyle(.body)
                        .foregroundStyle(Color.placeholder)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 16)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel("Note")
            .accessibilityHint(Self.hint)
            .scrollDismissesKeyboard(.interactively)
    }

    /// A fixed row, so nothing moves as it saves or when Delete note appears.
    private var status: some View {
        HStack(spacing: 12) {
            Text(verbatim: "Saved")
                .opacity(draft.saved ? 1 : 0)
                .accessibilityHidden(!draft.saved)
            if let counter = draft.counter {
                Text(verbatim: counter).monospacedDigit()
            }
            Spacer(minLength: 0)
            if !draft.text.isEmpty {
                Button(role: .destructive) {
                    confirmingDelete = true
                } label: {
                    Text(verbatim: "Delete note")
                        .font(.inter(.medium, size: 14, relativeTo: .subheadline))
                        .foregroundStyle(.weak)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .confirmationDialog("Delete this note?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) {
                        draft.delete()
                        focused = true
                    }
                } message: {
                    Text("It can't be brought back.")
                }
            }
        }
        .font(.inter(.regular, size: 13, relativeTo: .caption))
        .foregroundStyle(.muted)
        .frame(minHeight: 44)
    }
}
