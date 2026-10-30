import SwiftUI
import UniformTypeIdentifiers

// resume-builder/app/app.js's New resume dialog (index.html:558-585, `openNewResumeDialog`,
// `syncNewResumeSource`, `importResume`, `standardizeResumeFile`) as the redesign's sheet (Figma 70):
// one drop-zone card with "Paste resume text" and, inside it, Upload PDF or DOCX (the system file picker; a chosen file replaces the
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
            ScrollView {
                VStack(alignment: .leading, spacing: Space.loose) {
                    #if os(iOS)
                    // Sheet header v2 (Figma 70): the title at Title 1 and the close circle on one row.
                    HStack(alignment: .center, spacing: Space.snug) {
                        Text(importOnly ? "Paste or upload a resume" : "New resume")
                            .textStyle(.title1)
                            .foregroundStyle(.inkStrong)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        CloseCircle { dismiss() }
                    }
                    .padding(.trailing, -Space.tight)
                    #endif
                    zone
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Text("Resume name (optional)")
                            .textStyle(.callout)
                            .foregroundStyle(.muted)
                        TextField("Untitled resume", text: $name)
                            .textStyle(.body)
                            .disabled(working != nil)
                            .padding(.horizontal, Space.base)
                            .frame(minHeight: 52)
                            .background(.card, in: .rect(cornerRadius: Corner.tile, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: Corner.tile, style: .continuous).strokeBorder(Color.cardBorder) }
                    }
                    if let status {
                        VStack(alignment: .leading, spacing: 4) {
                            if failed { Text("Resume wasn’t created").textStyle(.title) }
                            Text(status).textStyle(.body)
                        }
                        .foregroundStyle(failed ? Color.weak : Color.ink)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, Space.gutter)
                .padding(.top, Space.base)
                .padding(.bottom, Space.loose)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(.page)
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #else
            .navigationTitle(importOnly ? "Paste or upload a resume" : "New resume")
            .toolbar { SheetClose { dismiss() } }
            #endif
            .safeAreaBar(edge: .bottom) {
                Button(action: create) {
                    // Every label held in place, so the bar keeps its height when it changes.
                    ZStack {
                        ForEach(Self.createLabels, id: \.self) { Text($0).hidden() }
                        Text(createLabel)
                    }
                    .frame(maxWidth: .infinity)
                }
                .pillButton(.primary, size: .large)
                .disabled(working != nil || pasted.utf16.count > ResumeImport.pasteLimit && file == nil)
                .padding(.horizontal, Space.gutter)
                .padding(.vertical, Space.tight)
            }
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.pdf, ResumeFile.Format.docx.type]) { result in
                if case .success(let url) = result { stage(url) }
            }
        }
        .interactiveDismissDisabled(working != nil)
        .onDisappear { working?.cancel() }
        .onChange(of: pasted) { if !failed { status = nil } }
    }

    /// The drop zone (Figma 70): a Row-filled card with the paste field, or the chosen file, and the
    /// upload button at its foot under a hairline.
    private var zone: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Space.tight) {
                if let file {
                    HStack(spacing: Space.snug) {
                        Image(icon: "lucide.file-text")
                            .font(.system(size: 22))
                            .foregroundStyle(.muted)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: file.name).textStyle(.title)
                            Text("Ready to import").textStyle(.callout).foregroundStyle(.muted)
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
                        .textStyle(.body)
                        .lineLimit(6...14)
                        .labelsHidden()
                        .disabled(working != nil)
                    if !pasted.isEmpty {
                        Text(verbatim: ResumeImport.count(pasted))
                            .textStyle(.label)
                            .monospacedDigit()
                            .foregroundStyle(pasted.utf16.count > ResumeImport.pasteLimit ? Color.weak : Color.muted)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            .padding(Space.base)
            Rectangle().fill(Color.cardBorder).frame(height: 1).padding(.horizontal, Space.base)
            Button { choosing = true } label: {
                Label(file == nil ? "Upload PDF or DOCX" : "Replace file", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .pillButton(.tertiary)
            .padding(.horizontal, Space.base)
            .disabled(working != nil)
        }
        .background(.row, in: .rect(cornerRadius: Corner.card, style: .continuous))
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
