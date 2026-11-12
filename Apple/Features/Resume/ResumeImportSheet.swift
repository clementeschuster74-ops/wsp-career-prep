import SwiftUI
import UniformTypeIdentifiers

// resume-builder/app/app.js's New resume dialog (index.html:558-585, `openNewResumeDialog`,
// `syncNewResumeSource`, `importResume`, `standardizeResumeFile`) as a sheet that asks one thing
// first: where the resume comes from. Three source rows (Upload a file, Paste text, Blank; the
// chosen one as `ChoiceRow` draws it), then only that source's control (the file picker's button
// or the chosen file with Replace and Remove; the paste field with its count; nothing for Blank),
// "Resume name (optional)", the status, and one button whose words follow the source: Import resume,
// Create blank resume, Organizing your resume… with a spinner while the engine works, Try again
// after a failure. Switching sources keeps what was typed or chosen in the others; only the chosen
// one is sent. Pasted text stays in the library page until a resume is made.
//
// The sheet is as tall as its content (no empty band under a short form); Paste, or the keyboard,
// lets it grow to the large detent. The web's separate upload dialog with its import report is
// folded into this sheet: an uploaded file opens in the editor like a paste, with the web's toast;
// Review shows what the engine could not read (Apple/FEATURES.md RB-24). Drag and drop comes with
// the iPad and Mac pass.

struct ResumeImportSheet: View {
    /// Where the new resume comes from.
    enum Source: CaseIterable {
        case upload, paste, blank

        var title: String {
            switch self {
            case .upload: "Upload a file"
            case .paste: "Paste text"
            case .blank: "Blank"
            }
        }

        var detail: String {
            switch self {
            case .upload: "PDF or Word"
            case .paste: "Copy it from any document"
            case .blank: "Start from empty sections"
            }
        }
    }

    @Binding var pasted: String
    /// The new resume (now the open one) and the web's message for it.
    let onCreated: (String, String) -> Void

    @State private var source: Source
    @State private var library = ResumeLibrary.shared
    @State private var name = ""
    @State private var file: (name: String, data: Data)?
    @State private var choosing = false
    @State private var status: String?
    @State private var failed = false
    @State private var working: Task<Void, Never>?
    /// The content's and the button bar's heights, for the sheet's fitted detent. Measured on the
    /// views themselves, never the safe area, which changes with the detent (a layout cycle).
    @State private var contentHeight: CGFloat = 0
    @State private var barHeight: CGFloat = 0
    /// At the large detent (dragged up while Paste or the keyboard allows it).
    @State private var large = false
    @FocusState private var focus: Field?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Field { case paste, name }

    /// `picked` is a file already chosen (the library's Choose a file), staged as the sheet opens.
    init(source: Source, picked: URL? = nil, pasted: Binding<String>, onCreated: @escaping (String, String) -> Void) {
        _source = State(initialValue: source)
        self.picked = picked
        _pasted = pasted
        self.onCreated = onCreated
    }

    private let picked: URL?

    /// What the picker offers: PDF and Word.
    static let fileTypes: [UTType] = [.pdf, ResumeFile.Format.docx.type]

    /// The chosen source has something to import (Blank always can).
    private var ready: Bool {
        switch source {
        case .upload: file != nil
        case .paste: !pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && pasted.utf16.count <= ResumeImport.pasteLimit
        case .blank: true
        }
    }

    /// The one button's words for this source and state.
    static func createLabel(_ source: Source, working: Bool, failed: Bool) -> String {
        working ? "Organizing your resume…" : failed ? "Try again" : source == .blank ? "Create blank resume" : "Import resume"
    }

    static let createLabels = ["Import resume", "Create blank resume", "Organizing your resume…", "Try again"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.loose) {
                    #if os(iOS)
                    // Sheet header v2 (Figma 70): the title at Title 1 and the close circle on one row.
                    HStack(alignment: .center, spacing: Space.snug) {
                        Text("New resume")
                            .textStyle(.title1)
                            .foregroundStyle(.inkStrong)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        CloseCircle { dismiss() }
                    }
                    .padding(.trailing, -Space.tight)
                    #endif
                    VStack(alignment: .leading, spacing: Space.snug) {
                        sources
                        control
                    }
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Text("Resume name (optional)")
                            .textStyle(.callout)
                            .foregroundStyle(.muted)
                        TextField("Untitled resume", text: $name)
                            .textStyle(.body)
                            .focused($focus, equals: .name)
                            .disabled(working != nil)
                            .padding(.horizontal, Space.base)
                            .frame(minHeight: 52)
                            .fieldBox()
                    }
                    // While working the button says so; the block is for what the student must act on.
                    if let status, working == nil {
                        VStack(alignment: .leading, spacing: 4) {
                            if failed { Text("Resume wasn’t created").textStyle(.title) }
                            Text(status).textStyle(.body)
                        }
                        .foregroundStyle(failed ? Color.weak : Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, Space.gutter)
                .padding(.top, Space.base)
                .padding(.bottom, Space.loose)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .background(.page)
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #else
            .navigationTitle("New resume")
            .toolbar { SheetClose { dismiss() } }
            #endif
            .safeAreaBar(edge: .bottom) {
                Button(action: create) {
                    // Every label held in place, so the bar keeps its height when it changes.
                    ZStack {
                        ForEach(Self.createLabels, id: \.self) { Text($0).hidden() }
                        HStack(spacing: Space.tight) {
                            if working != nil { ProgressView().tint(.onInk) }
                            Text(Self.createLabel(source, working: working != nil, failed: failed))
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .pillButton(.primary, size: .large)
                .disabled(working != nil || !ready)
                .padding(.horizontal, Space.gutter)
                .padding(.vertical, Space.tight)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
            }
            .fileImporter(isPresented: $choosing, allowedContentTypes: Self.fileTypes) { result in
                if case .success(let url) = result { stage(url) }
            }
        }
        #if os(iOS)
        .presentationDetents(detents, selection: Binding(get: { large ? .large : fitted }, set: { large = $0 == .large }))
        #endif
        .interactiveDismissDisabled(working != nil)
        .task {
            if source == .paste { focus = .paste }
            if let picked { stage(picked) }
        }
        .onDisappear { working?.cancel() }
        .onChange(of: pasted) { if !failed { status = nil } }
        // The large detent goes with what allowed it.
        .onChange(of: focus) { if source != .paste && focus == nil { large = false } }
        .onChange(of: source) {
            if source != .paste && focus == nil { large = false }
            if !failed { status = nil }
        }
    }

    // MARK: Sources

    /// As tall as the content and its bars; until measured, a guess that fits the rows.
    private var fitted: PresentationDetent { .height(contentHeight > 0 ? contentHeight + barHeight : 480) }

    private var detents: Set<PresentationDetent> {
        source == .paste || focus != nil ? [fitted, .large] : [fitted]
    }

    /// The three sources in one group, the chosen one Prep Cyan on Brand Soft.
    private var sources: some View {
        VStack(spacing: 0) {
            ForEach(Source.allCases, id: \.self) { option in
                if option != .upload {
                    Rectangle().fill(Color.cardBorder).frame(height: 1).padding(.leading, Space.base)
                }
                ChoiceRow(option.title, chosen: source == option) {
                    withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { source = option }
                } detail: {
                    Text(option.detail)
                        .textStyle(.callout)
                        .foregroundStyle(.muted)
                }
                .padding(.horizontal, Space.base)
                .padding(.vertical, Space.tight)
                .background(source == option ? Color.brandSoft : Color.clear)
                .disabled(working != nil)
            }
        }
        .background(.surface, in: .rect(cornerRadius: Corner.card, style: .continuous))
        .clipShape(.rect(cornerRadius: Corner.card, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Start from")
    }

    /// The chosen source's own control, dropping in under the rows.
    @ViewBuilder private var control: some View {
        switch source {
        case .upload:
            Group {
                if let file { chosen(file.name) } else {
                    Button { choosing = true } label: {
                        Label("Choose a file", icon: "lucide.upload")
                            .frame(maxWidth: .infinity)
                    }
                    .outlineButton()
                    .disabled(working != nil)
                }
            }
            .dropReveal()
        case .paste:
            VStack(alignment: .leading, spacing: Space.tight) {
                TextField("Paste resume text", text: $pasted, axis: .vertical)
                    .textStyle(.body)
                    .lineLimit(5...)
                    .labelsHidden()
                    .focused($focus, equals: .paste)
                    .disabled(working != nil)
                    .padding(Space.base)
                    .fieldBox()
                if !pasted.isEmpty {
                    Text(verbatim: ResumeImport.count(pasted))
                        .textStyle(.label)
                        .monospacedDigit()
                        .foregroundStyle(pasted.utf16.count > ResumeImport.pasteLimit ? Color.weak : Color.muted)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .dropReveal()
        case .blank:
            EmptyView()
        }
    }

    /// The chosen file: its name, Ready to import, Remove; Replace opens the picker again.
    private func chosen(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.snug) {
                Image(icon: "lucide.file-text")
                    .font(.system(size: 22))
                    .foregroundStyle(.muted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: name).textStyle(.title).foregroundStyle(.inkStrong)
                    Text("Ready to import").textStyle(.callout).foregroundStyle(.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                Button {
                    file = nil
                    status = nil
                } label: {
                    Image(icon: "lucide.x")
                        .foregroundStyle(.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Remove file")
                .disabled(working != nil)
                .padding(.trailing, -Space.tight)
            }
            .padding(.leading, Space.base)
            .padding(.trailing, Space.tight)
            .padding(.vertical, Space.snug)
            Button("Replace") { choosing = true }
                .pillButton(.tertiary)
                .accessibilityLabel("Replace file")
                .padding(.leading, Space.tight)
                .padding(.bottom, Space.hair)
                .disabled(working != nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fieldBox()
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

    /// Only the chosen source is sent; the others keep what was typed or chosen.
    private func create() {
        guard working == nil else { return }
        switch source {
        case .upload:
            if let file { working = Task { await upload(file) } }
        case .paste:
            working = Task { await paste() }
        case .blank:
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

private extension View {
    /// A field's box: Card fill and its hairline, the tile's corners.
    func fieldBox() -> some View {
        background(.card, in: .rect(cornerRadius: Corner.tile, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Corner.tile, style: .continuous).strokeBorder(Color.cardBorder) }
    }
}
