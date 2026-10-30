import SwiftUI
import UniformTypeIdentifiers

// resume-builder/app/app.js's editor shell (index.html top bar, Resume actions menu, the rename,
// duplicate, save-version and delete dialogs) for the open resume, as the design prototype draws
// it (design/ResumeEditor.dc.html): the resume's title in the navigation bar, back to "Your
// resumes" at its leading edge, and Download and Resume actions ("…") at its trailing edge, with
// Undo, Redo and Rename as one control group at the top of the actions. Below, the editor's own
// tabs (the web's phone tabs, as the redesign's brand underline tabs under the navigation bar): Resume (`ResumeOutlineView`), Coach (`ResumeCoachView`), Design
// (`ResumeDesignView`), Preview (`ResumePreviewView`) and Review (`ResumeReviewView`). The checks
// run here, shortly after each change, so the Review tab and the Preview's score agree; the tab
// shows the web's Review glyph, not a score ring, and VoiceOver reads the score with it.
//
// iPhone: presented full screen over the library, in one stack, so the editor has the whole screen;
// a section opened on the Resume tab pushes over the tabs (and shows its own title), the system back
// button returns to them. Each tab keeps its state once opened. iPad and Mac: pushed on the Resume
// Builder's stack beside the sidebar, where the system back button returns to the library and an
// item opened in the Resume tab pushes on that stack (web-fixes, Navigation changes).
//
// Download (the web's download popover): Download PDF or Download DOCX asks the engine for the
// file (`/api/pdf`, `/api/docx`, the resume as it is now) and hands it to the system's save panel,
// since the app has no downloads folder; a refusal (a page that overflows) shows the web's
// "PDF export failed: …".
//
// Tailor for job opens the job sheet (`ResumeJobsSheet`); its Check job match opens Review's Skill
// match. Version history opens `ResumeVersionsSheet`. Coach's conversation (`ResumeCoach`) lives
// here, so Review's Fix resume with AI sends to it, and Full control's app actions open the tabs,
// Version history and Jobs. Library & workspace holds Back up library and Restore backup. Not
// built yet (Apple/FEATURES.md RB-32): Edit document.

struct ResumeEditorView: View {
    /// "Back to resumes" when presented full screen; nil when pushed (the system back button).
    let onClose: (() -> Void)?

    @State private var library = ResumeLibrary.shared
    @State private var toast: ResumeToastMessage?
    /// The bullet Rewrite with AI is open on.
    @State private var rewriting: String?
    @State private var renaming = false
    @State private var title = ""
    @State private var naming = false
    @State private var versionName = ""
    @State private var deleting = false
    @State private var duplicating = false
    @State private var findingJobs = false
    @State private var showingVersions = false
    @State private var restoring = false
    @State private var tab: Tab = .resume
    /// The tabs opened so far, which stay built.
    @State private var visited: Set<Tab> = [.resume]
    /// What the student last opened or typed in on the Resume tab, which Coach looks at.
    @State private var opened: String?
    @State private var review = ResumeReview()
    /// Coach's conversation, which Review's Fix resume with AI sends to as well.
    @State private var coach = ResumeCoach()
    @State private var reviewKind: ResumeReviewView.Kind = .resume
    /// Check again's count, so the checks run again at once.
    @State private var checks = 0
    /// The format being built, while the engine makes it.
    @State private var building: ResumeFile.Format?
    @State private var exported: ResumeFile?
    @AppStorage("ai-resume-builder:skip-resume-duplicate-confirmation:v1") private var skipDuplicateConfirmation = false
    @Environment(\.dismiss) private var dismiss

    /// The editor's tabs, in the web's order.
    enum Tab: Hashable, CaseIterable {
        case resume, coach, design, preview, review

        var title: String {
            switch self {
            case .resume: "Resume"
            case .coach: "Coach"
            case .design: "Design"
            case .preview: "Preview"
            case .review: "Review"
            }
        }
    }

    init(onClose: (() -> Void)?) {
        self.onClose = onClose
    }

    var body: some View {
        let aiOn = library.engine?.aiConfigured == true
        shell
        // A short pause after each change (in `refresh`), so typing checks once it settles.
        // "Fix resume with AI" checks once, at its end (`runAnalysis` returns while it runs).
        .task(id: ReviewKey(generation: library.generation, checks: checks, aiOn: aiOn, fixing: coach.fixRun != nil)) {
            guard coach.fixRun == nil else { return }
            let generation = library.generation
            guard let resume = library.current else { return }
            await review.refresh(resume, generation: generation, aiOn: aiOn)
        }
        .environment(\.resumeReport) { toast = ResumeToastMessage(text: $0) }
        .environment(\.resumeOpened) { opened = $0 }
        .environment(\.resumeRewrite) { rewriting = $0 }
        .sheet(item: Binding(get: { rewriting.map(RewriteTarget.init) }, set: { rewriting = $0?.id })) { target in
            ResumeRewriteSheet(nodeID: target.id) { message in
                // The web's toast after Replace bullet: Undo is the editor's, so ⌘Z agrees.
                toast = ResumeToastMessage(text: message, action: .init(label: "Undo") { undo(redo: false) })
            }
            .presentationDetents([.large])
        }
        .onAppear {
            coach.open = { openView($0, $1) }
            coach.currentFindings = { review.currentFindings(generation: library.generation, aiOn: library.engine?.aiConfigured == true) }
        }
        // Coach follows the open resume (a tailored copy opens in place).
        .onChange(of: library.activeID, initial: true) { coach.load(library.activeID) }
        .onDisappear {
            library.endTextEdit()
            coach.save()
        }
        .fileExporter(
            isPresented: Binding(get: { exported != nil }, set: { if !$0 { exported = nil } }),
            document: exported,
            contentType: exported?.format.type ?? .pdf,
            defaultFilename: exported?.filename
        ) { result in
            if case .failure(let error) = result { toast = ResumeToastMessage(text: error.localizedDescription) }
            exported = nil
        }
        .fileImporter(isPresented: $restoring, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result { Task { await restore(url) } }
        }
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
        .sheet(isPresented: $showingVersions) { ResumeVersionsSheet() }
        .sheet(isPresented: $findingJobs) {
            if let id = library.current?.nodeID {
                ResumeJobsSheet(resumeID: id) {
                    reviewKind = .job
                    tab = .review
                } onTailored: { message in
                    tab = .resume
                    toast = ResumeToastMessage(text: message)
                }
            }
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

    private struct ReviewKey: Equatable {
        let generation: Int
        let checks: Int
        let aiOn: Bool
        let fixing: Bool
    }

    /// The tab strip over the open tab's page, with the resume's name and save status in the bar. A
    /// tab is built when first opened and kept, so what was typed or scrolled on it is still there
    /// on coming back; only the open one is seen or read aloud.
    @ViewBuilder private var shell: some View {
        let content = VStack(spacing: 0) {
            ResumeUnderlineTabs(
                tabs: Tab.allCases.map { ($0, $0.title) },
                selection: $tab,
                label: "Editor sections",
                values: [.review: ResumeReviewView.spoken(review, library.current ?? .null, generation: library.generation)]
            )
            .background(.page)
            ZStack {
                ForEach(Tab.allCases, id: \.self) { which in
                    if built(which) {
                        page(which)
                            .opacity(tab == which ? 1 : 0)
                            .allowsHitTesting(tab == which)
                            .accessibilityHidden(tab != which)
                            .zIndex(tab == which ? 1 : 0)
                    }
                }
            }
        }
        .background(.page)
        // The person's name, so the bar never cuts it off; the full title is in Rename.
        .navigationTitle(library.current.map(Self.name) ?? "")
        // One modifier, so a change of status never rebuilds the editor.
        .navigationSubtitle(library.saveStatus)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { chrome }
        // Above the page, inside it.
        .resumeToast($toast)
        .onAppear { visited.insert(tab) }
        .onChange(of: tab) { _, now in
            visited.insert(now)
            library.endTextEdit()
            #if os(iOS)
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            #endif
        }
        if onClose != nil {
            NavigationStack { content }
        } else {
            content
        }
    }

    private func built(_ which: Tab) -> Bool { visited.contains(which) || which == tab }

    /// One tab's page (the open resume, or a note when it is no longer in the library).
    @ViewBuilder private func page(_ which: Tab) -> some View {
        SwiftUI.Group {
            if library.current == nil {
                EmptyState("That resume is no longer in the library.", titleStyle: .page) { EmptyView() }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                switch which {
                case .resume: ResumeOutlineView()
                case .coach: ResumeCoachView(nodeID: opened, coach: coach, active: tab == .coach)
                case .design: ResumeDesignView()
                case .preview: ResumePreviewView(review: review, active: tab == .preview) { tab = .review }
                case .review:
                    ResumeReviewView(review: review, kind: $reviewKind, coach: coach) { checks += 1 } onCoach: { node in
                        // Fix with AI and Ask AI: Coach, about the item when there is one.
                        if let node { opened = node }
                        tab = .coach
                    }
                }
            }
        }
        .background(.page)
    }

    /// The title before " — " (the web's "Avery Lin — IB 2026" names the person first).
    static func name(_ resume: JSONValue) -> String {
        let title = ResumeLibraryView.title(resume)
        let name = title.components(separatedBy: " — ").first?.trimmingCharacters(in: .whitespaces) ?? ""
        return name.isEmpty ? title : name
    }

    @ToolbarContentBuilder private var chrome: some ToolbarContent {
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
        ToolbarItemGroup(placement: .primaryAction) {
            download
            actions
        }
    }

    // MARK: Download (app.js downloadResume)

    private var download: some View {
        Menu {
            Section("Download resume") {
                ForEach(ResumeFile.Format.allCases, id: \.self) { format in
                    Button { Task { await build(format) } } label: {
                        Label(format.menuLabel, systemImage: format == .pdf ? "doc.richtext" : "doc.text")
                    }
                }
            }
        } label: {
            // The icon keeps its frame while the file builds; the spinner sits over it.
            Label("Download", systemImage: "square.and.arrow.down")
                .opacity(building == nil ? 1 : 0)
                .overlay {
                    ProgressView()
                        .opacity(building == nil ? 0 : 1)
                        .accessibilityHidden(true)
                }
        }
        .disabled(building != nil || library.current == nil)
    }

    private func build(_ format: ResumeFile.Format) async {
        library.endTextEdit()
        guard let resume = library.current, building == nil else { return }
        building = format
        defer { building = nil }
        guard let reply = await ResumeRenderGate.run({
            await ResumeGateway.live.file("/api/\(format.rawValue)", .object(["resume": resume]))
        }) else { return }
        switch reply {
        case .file(let data):
            exported = ResumeFile(data: data, format: format, filename: ResumeFile.filename(resume.text("title")))
        case .failed(let error):
            toast = ResumeToastMessage(text: "\(format.rawValue.uppercased()) export failed: \(error.message)")
        case .json:
            toast = ResumeToastMessage(text: "\(format.rawValue.uppercased()) export failed: \(ResumeGateway.unreadable.message)")
        }
    }

    // MARK: Resume actions (app.js resume-actions menu)

    private var actions: some View {
        Menu {
            ControlGroup {
                Button { undo(redo: false) } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                    .disabled(!library.canUndo)
                Button { undo(redo: true) } label: { Label("Redo", systemImage: "arrow.uturn.forward") }
                    .disabled(!library.canRedo)
                Button {
                    library.endTextEdit()
                    title = library.current?.text("title") ?? ""
                    renaming = true
                } label: {
                    Label("Rename", systemImage: "pencil")
                }
            }
            Button {
                library.endTextEdit()
                if skipDuplicateConfirmation { duplicate() } else { duplicating = true }
            } label: {
                Label("Duplicate resume", systemImage: "doc.on.doc")
            }
            Button {
                library.endTextEdit()
                findingJobs = true
            } label: {
                Label("Tailor for job", systemImage: "briefcase")
            }
            Button {
                library.endTextEdit()
                versionName = ""
                naming = true
            } label: {
                Label("Save version", systemImage: "bookmark")
            }
            Button {
                library.endTextEdit()
                showingVersions = true
            } label: {
                Label("Version history", systemImage: "clock.arrow.circlepath")
            }
            // Library & workspace (index.html:92-101). The web's Reset workspace layout resets its
            // resizable panes, which the app doesn't have (the system sizes the split view).
            Menu {
                // Also how work leaves the device when saving has stopped.
                ShareLink(item: ResumeBackupFile(), preview: SharePreview("Resume library backup")) {
                    Label {
                        Text("Back up library")
                        Text("Includes resumes, versions and review notes. Coach chats and saved jobs stay on this device.")
                    } icon: {
                        Image(systemName: "square.and.arrow.down")
                    }
                }
                Button {
                    library.endTextEdit()
                    restoring = true
                } label: {
                    Label("Restore backup", systemImage: "square.and.arrow.up")
                }
            } label: {
                Label("Library & workspace", systemImage: "books.vertical")
            }
            Divider()
            Button(role: .destructive) {
                library.endTextEdit()
                deleting = true
            } label: {
                Label("Delete resume", systemImage: "trash")
            }
            .disabled(library.resumes.count == 1)
        } label: {
            Label("Resume actions", systemImage: "ellipsis")
                .tint(.brand)
        }
        // The menu's icons in ink, not the app's cyan (Figma 76); the bar's own glyph keeps its tint.
        .tint(.ink)
    }

    /// Restore backup (app.js `#restore-file`): the engine checks the backup (`/api/validate-backup`),
    /// then the library takes it with its own checks; nothing changes when either refuses it.
    private func restore(_ url: URL) async {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= 150 * 1024 * 1024 else {
            toast = ResumeToastMessage(text: "Restore failed: Backup exceeds the 150 MB limit.")
            return
        }
        guard let file = try? Data(contentsOf: url), let value = JSONValue.decoded(file) else {
            toast = ResumeToastMessage(text: "Restore failed: Backup library is invalid.")
            return
        }
        // A backup with Docs documents (document-store.mjs `DOCUMENT_BACKUP_KIND`) holds the library
        // beside them; resumes that live as documents can't open here yet (RB-32 Edit document).
        let backup = value.text("kind") == "resume-document-backup" ? value["library"] ?? .null : value
        guard !(backup["resumes"]?.items ?? []).contains(where: { $0["documentRef"] != nil }) else {
            toast = ResumeToastMessage(text: "Restore failed: This backup has complete Docs documents, which the app can't open yet. Restore it in the web editor.")
            return
        }
        guard let data = backup.encoded() else {
            toast = ResumeToastMessage(text: "Restore failed: Backup library is invalid.")
            return
        }
        let generation = library.generation
        let reply = await ResumeGateway.live.post("/api/validate-backup", .object(["backup": backup]))
        if case .failed(let error) = reply {
            toast = ResumeToastMessage(text: "Restore failed: \(error.message)")
            return
        }
        guard library.generation == generation else {
            toast = ResumeToastMessage(text: "Restore cancelled because the resume library changed during validation.")
            return
        }
        do {
            try library.restore(data)
            toast = ResumeToastMessage(text: "Resume library restored.")
        } catch {
            toast = ResumeToastMessage(text: "Restore failed: \(error.localizedDescription)")
        }
    }

    /// Full control's "open" app action (`executeCoachAppAction`): the views the editor has.
    private func openView(_ target: String, _ nodeID: String?) -> Bool {
        switch target {
        case "resume":
            if let nodeID { opened = nodeID }
            tab = .resume
        case "coach": tab = .coach
        case "design": tab = .design
        case "preview": tab = .preview
        case "review": tab = .review
        case "versions": showingVersions = true
        case "jobs": findingJobs = true
        default: return false
        }
        return true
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
            ResumeChatStore.shared.remove(id)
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

/// The web's "Back up library" file (`resume-library-backup-{date}.json`), written when shared.
struct ResumeBackupFile: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { _ in
            let data = try await MainActor.run { try ResumeLibrary.shared.backup() }
            let day = Date.now.formatted(.iso8601.year().month().day())
            let url = FileManager.default.temporaryDirectory.appending(path: "resume-library-backup-\(day).json")
            try data.write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

/// A PDF or DOCX from the engine, for the save panel.
struct ResumeFile: FileDocument {
    enum Format: String, CaseIterable {
        case pdf, docx

        var type: UTType {
            self == .pdf ? .pdf : UTType("org.openxmlformats.wordprocessingml.document") ?? .data
        }

        /// The web's download menu items.
        var menuLabel: String { self == .pdf ? "Download PDF" : "Download DOCX" }
    }

    static let readableContentTypes: [UTType] = [Format.pdf.type, Format.docx.type]

    let data: Data
    let format: Format
    let filename: String

    init(data: Data, format: Format, filename: String) {
        self.data = data
        self.format = format
        self.filename = filename
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
        format = configuration.contentType == Format.pdf.type ? .pdf : .docx
        filename = configuration.file.filename ?? "resume"
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }

    /// The web's file name: the title's letters and digits joined by dashes, lowercased, or
    /// "resume"; the save panel adds the extension.
    static func filename(_ title: String) -> String {
        let words = title.unicodeScalars
            .split { !($0.isASCII && CharacterSet.alphanumerics.contains($0)) }
            .map { String($0) }
        let name = words.joined(separator: "-").lowercased()
        return name.isEmpty ? "resume" : name
    }
}
