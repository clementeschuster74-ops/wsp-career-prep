import SwiftUI
import UniformTypeIdentifiers

// resume-builder/app/app.js's editor shell (index.html top bar, Resume actions menu, the rename,
// duplicate, save-version and delete dialogs) for the open resume, as the design prototype draws
// it (design/ResumeEditor.dc.html): the resume's title in the navigation bar, back to "Your
// resumes" at its leading edge (the back chevron), and Download and Resume actions ("…") at its
// trailing edge, all three plain glyphs with no glass, each menu the web's panel (`ActionMenu`,
// owner 2026-10-31). Below, the editor's own tabs, four that share the width so none runs off or
// shifts (2026-11-11): Edit (`ResumeOutlineView`), Preview (`ResumePreviewView`, with Design
// over the page), Review (`ResumeReviewView`) and Coach (`ResumeCoachView`). The checks run
// here, shortly after each change, so Review, the Edit tab's marks and the Preview's score agree;
// VoiceOver reads the score with the Review tab.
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
// match. Version history opens `ResumeVersionsSheet`, which also names and saves a version. Coach's conversation (`ResumeCoach`) lives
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
    @State private var deleting = false
    @State private var duplicating = false
    @State private var findingJobs = false
    @State private var showingVersions = false
    @State private var restoring = false
    @State private var backingUp = false
    @State private var tab: Tab = .edit
    /// The tabs opened so far, which stay built.
    @State private var visited: Set<Tab> = [.edit]
    /// Design is open over the Preview's page.
    @State private var designing = false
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
    /// Download's and Resume actions' menus, opened once Design has closed (`closesDesignFirst`).
    @State private var downloadPending = false
    @State private var actionsPending = false
    @AppStorage("ai-resume-builder:skip-resume-duplicate-confirmation:v1") private var skipDuplicateConfirmation = false
    @Environment(\.dismiss) private var dismiss
    /// What the editor's pages call back with (EnvAction).
    @State private var reportBox = ActionBox<String>()
    @State private var openedBox = ActionBox<String>()
    @State private var rewriteBox = ActionBox<String>()
    @State private var fixBox = ActionBox<JSONValue>()

    /// The editor's tabs: writing, the page, the checks, then Coach.
    enum Tab: Hashable, CaseIterable {
        case edit, preview, review, coach

        var title: String {
            switch self {
            case .edit: "Edit"
            case .preview: "Preview"
            case .review: "Review"
            case .coach: "Coach"
            }
        }
    }

    init(onClose: (() -> Void)?) {
        self.onClose = onClose
    }

    var body: some View {
        let aiOn = library.engine?.aiConfigured == true
        // The boxes hold bindings only: a closure over `self` would keep this view's state alive
        // through its own box (box -> closure -> view -> box).
        let (toastNow, openedNow, rewritingNow, tabNow, coachNow) = ($toast, $opened, $rewriting, $tab, coach)
        reportBox.run = { toastNow.wrappedValue = ResumeToastMessage(text: $0) }
        openedBox.run = { openedNow.wrappedValue = $0 }
        rewriteBox.run = { rewritingNow.wrappedValue = $0 }
        // A section's Fix with AI: what Review's Fix does (Coach, about the finding's item).
        fixBox.run = { finding in
            tabNow.wrappedValue = .coach
            coachNow.fix(finding)
        }
        return shell
        // A short pause after each change (in `refresh`), so typing checks once it settles.
        // "Fix resume with AI" checks once, at its end (`runAnalysis` returns while it runs).
        .task(id: ReviewKey(generation: library.generation, checks: checks, aiOn: aiOn, fixing: coach.fixRun != nil)) {
            guard coach.fixRun == nil else { return }
            let generation = library.generation
            guard let resume = library.current else { return }
            await review.refresh(resume, generation: generation, aiOn: aiOn)
        }
        .environment(\.resumeReport, EnvAction(reportBox))
        .environment(\.resumeOpened, EnvAction(openedBox))
        .environment(\.resumeRewrite, EnvAction(rewriteBox))
        .environment(\.resumeFix, EnvAction(fixBox))
        .environment(\.resumeFixBusy, coach.busy)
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
            // Closing the save panel isn't a failure.
            if case .failure(let error) = result, (error as? CocoaError)?.code != .userCancelled {
                toast = ResumeToastMessage(text: error.localizedDescription)
            }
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
                    tab = .edit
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
            UnderlineTabs(
                tabs: Tab.allCases.map { ($0, $0.title) },
                selection: $tab,
                label: "Editor sections",
                values: [.review: ResumeReviewView.spoken(review, library.current ?? .null, generation: library.generation)],
                fitted: true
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
        // Back up library: the web's download of the library file, to the save panel.
        .fileExporter(isPresented: $backingUp, item: ResumeBackupFile(), contentTypes: [.json],
                      defaultFilename: ResumeBackupFile.name) { result in
            if let message = ResumeBackupFile.finished(result) { toast = ResumeToastMessage(text: message) }
        }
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
            if now != .preview { designing = false }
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
                case .edit: ResumeOutlineView(review: review) { tab = .review }
                case .coach: ResumeCoachView(nodeID: opened, coach: coach, active: tab == .coach)
                case .preview: ResumePreviewView(review: review, active: tab == .preview, designing: $designing) { tab = .review }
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

    /// The title before its first spaced dash (the web's "Avery Lin — IB 2026" names the person
    /// first), as the library's tiles split it.
    static func name(_ resume: JSONValue) -> String {
        ResumeLibraryView.titleParts(ResumeLibraryView.title(resume)).name
    }

    /// The bar's three controls as plain glyphs, with no glass behind them (owner, 2026-10-31:
    /// "limit the amount of liquid glass"), as the web's top bar draws them.
    @ToolbarContentBuilder private var chrome: some ToolbarContent {
        if let onClose {
            ToolbarItem(placement: .navigation) {
                Button {
                    library.endTextEdit()
                    onClose()
                } label: {
                    // The back chevron, the shape of the system back button on the app's other screens.
                    Self.barGlyph("lucide.chevron-left")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Back to resumes")
            }
            .sharedBackgroundVisibility(.hidden)
        }
        ToolbarItem(placement: .primaryAction) { download }
            .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .primaryAction) { actions }
            .sharedBackgroundVisibility(.hidden)
    }

    /// A bar glyph in a 44 pt target.
    private static func barGlyph(_ icon: String, color: Color = .ink) -> some View {
        Image(icon: icon)
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
    }

    // MARK: Download (app.js downloadResume)

    private var download: some View {
        let items = ResumeFile.Format.allCases.map { format in
            ActionMenuItem(label: format.menuLabel, icon: format == .pdf ? "web.rb-export-pdf" : "web.rb-export-docx") {
                Task { await build(format) }
            }
        }
        return ActionMenu(title: "Download", items: items) {
            // The glyph keeps its frame while the file builds; the spinner sits over it.
            Self.barGlyph("web.rb-download", color: .brand)
                .opacity(building == nil ? 1 : 0)
                .overlay {
                    ProgressView()
                        .opacity(building == nil ? 0 : 1)
                        .accessibilityHidden(true)
                }
        }
        .buttonStyle(.borderless)
        .disabled(building != nil || library.current == nil)
        .actionMenu(isPresented: $downloadPending, title: "Download", items: items)
        .closesDesignFirst($designing, open: $downloadPending, label: "Download")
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

    /// The web's resume actions in its groups: undo and the resume itself, the job, versions,
    /// the library, then Delete in red. The web's Coach, Resume fields and Page setup are the tabs
    /// here; its Reset workspace layout resets panes the app doesn't have.
    private var actions: some View {
        let items = [
            ActionMenuItem(label: "Undo", icon: "web.rb-undo", disabled: !library.canUndo) { undo(redo: false) },
            ActionMenuItem(label: "Redo", icon: "web.rb-redo", disabled: !library.canRedo) { undo(redo: true) },
            ActionMenuItem(label: "Rename resume", icon: "web.rb-menu-rename") {
                library.endTextEdit()
                title = library.current?.text("title") ?? ""
                renaming = true
            },
            ActionMenuItem(label: "Duplicate resume", icon: "web.rb-menu-duplicate", startsGroup: true) {
                library.endTextEdit()
                if skipDuplicateConfirmation { duplicate() } else { duplicating = true }
            },
            ActionMenuItem(label: "Tailor for job", icon: "web.rb-menu-tailor") {
                library.endTextEdit()
                findingJobs = true
            },
            ActionMenuItem(label: "Version history", icon: "web.rb-menu-versions", startsGroup: true) {
                library.endTextEdit()
                showingVersions = true
            },
            // Library & workspace (index.html:92-101); also how work leaves the device when saving
            // has stopped.
            ActionMenuItem(label: "Back up library", icon: "lucide.download",
                           detail: "Resumes, versions and review notes. Coach chats and saved jobs stay on this device.",
                           startsGroup: true) {
                library.endTextEdit()
                backingUp = true
            },
            ActionMenuItem(label: "Restore backup", icon: "lucide.upload") {
                library.endTextEdit()
                restoring = true
            },
            ActionMenuItem(label: "Delete resume", icon: "web.rb-menu-delete", destructive: true,
                           disabled: library.resumes.count == 1, startsGroup: true) {
                library.endTextEdit()
                deleting = true
            },
        ]
        return ActionMenu(title: "Resume actions", items: items) {
            Self.barGlyph("web.rb-more")
        }
        .buttonStyle(.borderless)
        .actionMenu(isPresented: $actionsPending, title: "Resume actions", items: items)
        .closesDesignFirst($designing, open: $actionsPending, label: "Resume actions")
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
            tab = .edit
        case "coach": tab = .coach
        case "design":
            tab = .preview
            designing = true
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
    @Entry var resumeReport: EnvAction<String> = EnvAction()
    /// Fix with AI on one finding from a section's To fix list: Coach, as Review's Fix.
    @Entry var resumeFix: EnvAction<JSONValue> = EnvAction()
    /// Coach is answering or fixing, so another Fix with AI waits.
    @Entry var resumeFixBusy = false
}

/// The web's "Back up library" file (`resume-library-backup-{date}.json`), written when shared.
struct ResumeBackupFile: Transferable {
    static var name: String { "resume-library-backup-\(Date.now.formatted(.iso8601.year().month().day()))" }
    private static var temporary: URL { FileManager.default.temporaryDirectory.appending(path: "\(name).json") }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { _ in
            let data = try await MainActor.run { try ResumeLibrary.shared.backup() }
            try data.write(to: temporary, options: .atomic)
            return SentTransferredFile(temporary)
        }
    }

    /// The save panel is done: the temporary copy goes, and a failure's words come back (none when
    /// the student only closed the panel).
    static func finished(_ result: Result<URL, Error>) -> String? {
        try? FileManager.default.removeItem(at: temporary)
        guard case .failure(let error) = result, (error as? CocoaError)?.code != .userCancelled else { return nil }
        return error.localizedDescription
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
