import SwiftUI
import UniformTypeIdentifiers

// resume-builder/app/app.js's New resume dialog (index.html:558-585, `openNewResumeDialog`,
// `syncNewResumeSource`, `importResume`, `standardizeResumeFile`) as the design prototype's sheet
// (design/canvas/Resume.dc.html "Paste or upload / New resume", large detent): "Paste resume text"
// with its count and help, Upload PDF or DOCX (the system file picker; a chosen file replaces the
// text field with its name and Remove), "Resume name (optional)", and the one button at the foot:
// Create blank resume, Create resume when there is text or a file, Creating resume… while the
// engine works, Try again after a failure. "Paste or upload a resume" opens the same sheet without
// the blank option, as on the web. Pasted text stays in the library page until a resume is made.
//
// The web's separate upload dialog with its import report is folded into this sheet: an uploaded
// file opens in the editor like a paste, with the web's toast; Review shows what the engine could
// not read (Apple/FEATURES.md RB-24). Drag and drop comes with the iPad and Mac pass.

struct ResumeImportSheet: View {
    /// "Paste or upload a resume": no blank resume.
    let importOnly: Bool
    @Binding var pasted: String
    /// The new resume (now the open one) and the web's message for it.
    let onCreated: (String, String) -> Void

    @State private var library = ResumeLibrary.shared
    @State private var name = ""
    @State private var file: (name: String, data: Data)?
    @State private var choosing = false
    @State private var status: String?
    @State private var failed = false
    @State private var working: Task<Void, Never>?
    @Environment(\.dismiss) private var dismiss

    init(importOnly: Bool, pasted: Binding<String>, onCreated: @escaping (String, String) -> Void) {
        self.importOnly = importOnly
        _pasted = pasted
        self.onCreated = onCreated
    }

    private var hasSource: Bool { file != nil || !pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var createLabel: String {
        working != nil ? "Creating resume…" : failed ? "Try again" : hasSource || importOnly ? "Create resume" : "Create blank resume"
    }

    static let createLabels = ["Create blank resume", "Create resume", "Creating resume…", "Try again"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let file {
                        HStack(spacing: 12) {
                            Image(icon: "lucide.file-text")
                                .font(.system(size: 22))
                                .foregroundStyle(.muted)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: file.name).font(.inter(.semibold, size: 16, relativeTo: .body))
                                Text("Ready to import").font(.inter(.regular, size: 14, relativeTo: .subheadline)).foregroundStyle(.muted)
                            }
                            Spacer(minLength: 8)
                            Button {
                                self.file = nil
                                status = nil
                            } label: {
                                Image(icon: "lucide.x")
                                    .frame(width: 44, height: 44)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Remove file")
                            .disabled(working != nil)
                        }
                        .accessibilityElement(children: .contain)
                    } else {
                        TextField("Paste resume text", text: $pasted, axis: .vertical)
                            .lineLimit(5...14)
                            .labelsHidden()
                            .disabled(working != nil)
                    }
                    Button { choosing = true } label: {
                        Label(file == nil ? "Upload PDF or DOCX" : "Replace file", icon: "lucide.upload")
                    }
                    .disabled(working != nil)
                } header: {
                    if file == nil {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Paste resume text")
                            Spacer(minLength: 8)
                            Text(verbatim: ResumeImport.count(pasted))
                                .monospacedDigit()
                                .foregroundStyle(pasted.utf16.count > ResumeImport.pasteLimit ? Color.weak : Color.muted)
                        }
                        .textCase(nil)
                    }
                } footer: {
                    if file == nil {
                        Text("Copy everything from your resume and paste it here. We sort it into sections and open it in the editor.")
                    }
                }
                .listRowBackground(Color.card)

                Section {
                    TextField("Untitled resume", text: $name)
                        .disabled(working != nil)
                } header: {
                    Text("Resume name (optional)").textCase(nil)
                }
                .listRowBackground(Color.card)

                if let status {
                    Section {
                        VStack(alignment: .leading, spacing: 4) {
                            if failed { Text("Resume wasn’t created").font(.inter(.semibold, size: 16, relativeTo: .body)) }
                            Text(status)
                        }
                        .foregroundStyle(failed ? Color.weak : Color.ink)
                        .accessibilityElement(children: .combine)
                    }
                    .listRowBackground(Color.card)
                }
            }
            .font(.inter(.regular, size: 16, relativeTo: .body))
            .scrollContentBackground(.hidden)
            .background(.page)
            .navigationTitle(importOnly ? "Paste or upload a resume" : "New resume")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", role: .cancel) { dismiss() }
                }
            }
            .safeAreaBar(edge: .bottom) {
                Button(action: create) {
                    // Every label held in place, so the bar keeps its height when it changes.
                    ZStack {
                        ForEach(Self.createLabels, id: \.self) { Text($0).hidden() }
                        Text(createLabel)
                    }
                    .frame(maxWidth: .infinity)
                }
                .pillButton(.primary)
                .disabled(working != nil || pasted.utf16.count > ResumeImport.pasteLimit && file == nil)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.pdf, ResumeFile.Format.docx.type]) { result in
                if case .success(let url) = result { stage(url) }
            }
        }
        .interactiveDismissDisabled(working != nil)
        .onDisappear { working?.cancel() }
        .onChange(of: pasted) { if !failed { status = nil } }
    }

    // MARK: Actions

    /// `stageNewResumeFile`: the chosen file, after the web's checks.
    private func stage(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let limit = library.engine?.limits.maxImportSourceBytes ?? ResumeLimits().maxImportSourceBytes
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if let problem = ResumeImport.fileProblem(name: url.lastPathComponent, size: size, limit: limit) {
            failed = false
            status = problem
            return
        }
        guard let data = try? Data(contentsOf: url) else {
            status = "The selected file could not be read."
            return
        }
        file = (url.lastPathComponent, data)
        failed = false
        status = nil
    }

    private func create() {
        guard working == nil else { return }
        if let file {
            working = Task { await upload(file) }
        } else if hasSource || importOnly {
            working = Task { await paste() }
        } else {
            do {
                let id = try library.create(blank: true, title: name)
                onCreated(id, "")
                dismiss()
            } catch {
                failed = true
                status = error.localizedDescription
            }
        }
    }

    /// `importResume`: the pasted text, organized by the engine's AI.
    private func paste() async {
        defer { working = nil }
        let text = pasted
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            failed = false
            status = "Paste your resume text or upload a PDF or DOCX to continue."
            return
        }
        failed = false
        status = "Organizing your resume…"
        let generation = library.generation
        let reply = await ResumeGateway.live.post("/api/import", .object(["text": .string(text)]), timeout: ResumeImport.timeout)
        guard !Task.isCancelled else { return }
        do {
            guard case .json(let result) = reply else {
                throw Self.failure(reply)
            }
            guard library.generation == generation else {
                throw ResumeError("changed", "Your resume changed during import. Try again; nothing was replaced.")
            }
            let message = try library.addPasted(result, title: name)
            pasted = ""
            finish(message)
        } catch let error as ResumeError {
            failed = true
            status = ResumeImport.pasteFailure(error)
        } catch {
            failed = true
            status = "\(error.localizedDescription) Your pasted text is still here. Try again when you’re ready."
        }
    }

    /// `standardizeResumeFile`: the file, converted by the engine.
    private func upload(_ file: (name: String, data: Data)) async {
        defer { working = nil }
        guard library.resumes.count < (library.engine?.limits.maxResumes ?? ResumeLimits().maxResumes) else {
            failed = true
            status = "Your resume library is full. Remove an unused copy before uploading another."
            return
        }
        library.endTextEdit()
        guard let active = library.current else {
            failed = true
            status = "That resume is no longer in the library."
            return
        }
        failed = false
        status = "Organizing your resume…"
        let token = String(library.generation)
        let reply = await ResumeGateway.live.post("/api/import-audit", .object([
            "filename": .string(file.name), "mime": .string(ResumeImport.mime(file.name)),
            "contentBase64": .string(file.data.base64EncodedString()), "activeResume": active, "stateToken": .string(token),
        ]), timeout: ResumeImport.timeout)
        guard !Task.isCancelled else { return }
        do {
            guard case .json(let response) = reply else {
                throw Self.failure(reply)
            }
            guard String(library.generation) == token,
                  response["validation"]?["stateToken"].map({ $0.textValue == token }) ?? true
            else { throw ResumeError("changed", "Your current resume changed during upload. Try again; nothing was replaced.") }
            try library.addUploaded(response, title: name)
            finish("Resume imported. Download → Word saves an editable DOCX.")
        } catch {
            failed = true
            status = error.localizedDescription
        }
    }

    private static func failure(_ reply: ResumeGateway.Reply) -> ResumeError {
        if case .failed(let error) = reply { error } else { ResumeGateway.unreadable }
    }

    private func finish(_ message: String) {
        let id = library.activeID
        guard !id.isEmpty else { return }
        name = ""
        status = nil
        failed = false
        onCreated(id, message)
        dismiss()
    }
}
