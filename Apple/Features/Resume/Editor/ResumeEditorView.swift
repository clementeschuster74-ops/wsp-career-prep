import SwiftUI

// resume-builder/app/app.js's editor shell (index.html top bar, Resume actions menu, the rename,
// duplicate, save-version and delete dialogs) for the open resume, as the design prototype draws
// it (design/ResumeEditor.dc.html): the resume's title in the navigation bar, back to "Your
// resumes" at its leading edge, and Resume actions ("…") at its trailing edge with Undo, Redo and
// Rename as one control group at the top. The Resume tab's sections fill the page
// (`ResumeOutlineView`).
//
// iPhone: presented full screen over the library from its own stack, the prototype's default, so
// the editor has the whole screen. iPad and Mac: pushed on the Resume Builder's stack beside the
// sidebar, where the system back button returns to the library (web-fixes, Navigation changes).
//
// Not built yet (Apple/FEATURES.md): the Coach, Design, Preview and Review tabs, Download, Tailor
// for job, Version history, Paste or upload, Library & workspace and Edit document.

struct ResumeEditorView: View {
    /// "Back to resumes" when presented full screen; nil when pushed (the system back button).
    let onClose: (() -> Void)?

    @State private var library = ResumeLibrary.shared
    @State private var toast: ResumeToastMessage?
    @State private var renaming = false
    @State private var title = ""
    @State private var naming = false
    @State private var versionName = ""
    @State private var deleting = false
    @State private var duplicating = false
    @AppStorage("ai-resume-builder:skip-resume-duplicate-confirmation:v1") private var skipDuplicateConfirmation = false
    @Environment(\.dismiss) private var dismiss

    init(onClose: (() -> Void)?) {
        self.onClose = onClose
    }

    var body: some View {
        SwiftUI.Group {
            if library.current != nil {
                ResumeOutlineView()
            } else {
                EmptyState("That resume is no longer in the library.", titleStyle: .page) { EmptyView() }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(.page)
        .navigationTitle(library.current.map(ResumeLibraryView.title) ?? "")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .navigation) {
                    Button {
                        library.endTextEdit()
                        onClose()
                    } label: {
                        Label("Back to resumes", systemImage: "chevron.left")
                    }
                    .labelStyle(.iconOnly)
                }
            }
            ToolbarItem(placement: .primaryAction) { actions }
        }
        .environment(\.resumeReport) { toast = ResumeToastMessage(text: $0) }
        .resumeToast($toast)
        .onDisappear { library.endTextEdit() }
        .alert("Rename resume", isPresented: $renaming) {
            TextField("Document title", text: $title)
            Button("Cancel", role: .cancel) {}
            Button("Done") { rename() }
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text("Changes save automatically.")
        }
        .alert("Save named version", isPresented: $naming) {
            TextField("Version name", text: $versionName)
            Button("Cancel", role: .cancel) {}
            Button("Save version") { saveVersion() }
                .disabled(versionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text("Save a snapshot you can restore from Version history.")
        }
        .alert("Delete resume?", isPresented: $deleting) {
            Button("Delete resume", role: .destructive) { deleteResume() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Delete “\(library.current.map(ResumeLibraryView.title) ?? "")” and its saved chats from this device? This cannot be undone.")
        }
        .sheet(isPresented: $duplicating) {
            ResumeConfirmSheet(
                "Duplicate resume?",
                message: "This copies the resume. Are you sure you want to do this?",
                toggle: "Don’t show again",
                confirm: "Duplicate"
            ) { dontShowAgain in
                if dontShowAgain { skipDuplicateConfirmation = true }
                duplicating = false
                duplicate()
            }
        }
    }

    // MARK: Resume actions (app.js resume-actions menu)

    private var actions: some View {
        Menu {
            ControlGroup {
                Button("Undo", systemImage: "arrow.uturn.backward") { undo(redo: false) }
                    .disabled(!library.canUndo)
                Button("Redo", systemImage: "arrow.uturn.forward") { undo(redo: true) }
                    .disabled(!library.canRedo)
                Button("Rename", systemImage: "pencil") {
                    library.endTextEdit()
                    title = library.current?.text("title") ?? ""
                    renaming = true
                }
            }
            Button("Duplicate resume", systemImage: "doc.on.doc") {
                library.endTextEdit()
                if skipDuplicateConfirmation { duplicate() } else { duplicating = true }
            }
            Button("Save version", systemImage: "clock.arrow.circlepath") {
                library.endTextEdit()
                versionName = ""
                naming = true
            }
            Divider()
            Button("Delete resume", systemImage: "trash", role: .destructive) {
                library.endTextEdit()
                deleting = true
            }
            .disabled(library.resumes.count == 1)
        } label: {
            Label("Resume actions", systemImage: "ellipsis")
        }
    }

    private func undo(redo: Bool) {
        do {
            if redo { try library.redo() } else { try library.undo() }
            toast = ResumeToastMessage(text: redo ? "Change redone." : "Change undone.")
        } catch {
            toast = ResumeToastMessage(text: error.localizedDescription)
        }
    }

    private func rename() {
        do {
            try library.setTitle(title.trimmingCharacters(in: .whitespacesAndNewlines))
            library.endTextEdit()
        } catch {
            toast = ResumeToastMessage(text: error.localizedDescription)
        }
    }

    private func saveVersion() {
        let name = String(versionName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        guard !name.isEmpty else { return }
        do {
            try library.saveVersion(name)
            toast = ResumeToastMessage(text: "Version added. Saving…")
        } catch {
            toast = ResumeToastMessage(text: error.localizedDescription)
        }
    }

    private func duplicate() {
        guard let id = library.current?.nodeID else { return }
        let limit = library.engine?.limits.maxResumes ?? ResumeLimits().maxResumes
        guard library.resumes.count < limit else {
            toast = ResumeToastMessage(
                text: "The library limit is \(limit) resumes. Back up the library, then remove a resume before creating another copy.")
            return
        }
        do {
            let copy = try library.duplicate(id)
            toast = ResumeToastMessage(text: "“\(ResumeLibraryView.title(copy))” saved. Open it when you’re ready.")
        } catch {
            toast = ResumeToastMessage(text: error.localizedDescription)
        }
    }

    /// Delete returns to the library, which says it's done.
    private func deleteResume() {
        guard let id = library.current?.nodeID else { return }
        do {
            try library.delete(id)
            if let onClose { onClose() } else { dismiss() }
        } catch {
            toast = ResumeToastMessage(text: error.localizedDescription)
        }
    }
}

extension EnvironmentValues {
    /// Shows a Resume Builder message (an edit the library refused) in the editor's toast.
    @Entry var resumeReport: @MainActor (String) -> Void = { _ in }
}
