import SwiftUI

// The question's private note (QuestionDetail.tsx `NotePanel`): "Note {NUM}" over the question, a
// text field that saves as you type (after a short pause, and when the panel closes, so there is no
// Save), a quiet "Saved", a counter near the 2,000-character limit and Delete note once there is
// one. The AI Coach reads it. The page docks it at the right edge on iPad and Mac (`dockedNote`) and
// shows it as a sheet with medium and large detents on iPhone, so the card stays put.
// The rules (pause, limit, counter) are `NoteDraft`, pinned by CardRulesTests.
struct NotePanel: View {
    let question: Question

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var draft: NoteDraft
    @FocusState private var focused: Bool

    init(question: Question, progress: ProgressStore) {
        self.question = question
        let id = question.id
        _draft = State(initialValue: NoteDraft(note: progress.noteOf(id) ?? "") { progress.setNote(id, $0) })
    }

    static let placeholder = "What to remember, a mistake you made, how you'd say it…"
    static let hint = "Private, saved on this device. The AI Coach sees it when you practice this question."

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                editor
                Text(verbatim: Self.hint)
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
                    .foregroundStyle(.muted)
                    .padding(.top, 8)
                    .accessibilityHidden(true)
                status
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .background(Color.page)
            .navigationTitle(Text(verbatim: "Note \(question.number)"))
            .navigationSubtitle(Text(verbatim: question.q))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                        .accessibilityLabel("Close note")
                }
            }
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
            .environment(\.font, .inter(.regular, size: 16, relativeTo: .body))
            .foregroundStyle(.ink)
            .scrollContentBackground(.hidden)
            .focused($focused)
            .padding(8)
            .frame(minHeight: 128, maxHeight: .infinity)
            .background(.surface, in: .rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.controlBorder) }
            .overlay(alignment: .topLeading) {
                if draft.text.isEmpty {
                    Text(verbatim: Self.placeholder)
                        .font(.inter(.regular, size: 16, relativeTo: .body))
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
                    draft.delete()
                    focused = true
                } label: {
                    Text(verbatim: "Delete note")
                        .font(.inter(.medium, size: 14, relativeTo: .subheadline))
                        .foregroundStyle(.weak)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
            }
        }
        .font(.inter(.regular, size: 12.5, relativeTo: .caption))
        .foregroundStyle(.muted)
        .frame(minHeight: 44)
    }
}

extension View {
    /// The note docked at the right edge (`.inspector`) when `docked`. Off it the modifier is absent,
    /// not just closed: an inspector on a pushed page pops that page on iPhone.
    @ViewBuilder func dockedNote<Panel: View>(_ docked: Bool, isPresented: Binding<Bool>, @ViewBuilder panel: () -> Panel) -> some View {
        if docked {
            inspector(isPresented: isPresented) {
                panel().inspectorColumnWidth(min: 320, ideal: 380, max: 420)
            }
        } else {
            self
        }
    }
}
