import SwiftUI

// resume-builder/app/app.js `renderResumeLibrary` and its actions (app.js:663-905, 6770-6840;
// index.html:460-480, 745-755): "Your resumes", the Resume Builder's library. Base resumes and Job
// tailored with their counts, the search over title, role and company with the web's result line,
// and a tile per resume: its page sketch, the Default badge, title, target, "Example" or the edit date,
// and More actions (Duplicate, Set as default, Delete resume). New resume names and creates
// a blank resume, then opens it. Every change goes through `ResumeLibrary`, so the web's checks,
// limits and messages apply.
//
// What moved and why: on the web the library is a dialog over the editor; here it is the Resume
// Builder page itself, and a resume opens from it into the editor (`onOpen`), because a phone has
// no room for both (Apple/docs/web-fixes.md, Navigation changes). The layout is the design
// prototype's (design/Resume.dc.html, clemente's final reference): page tiles in two columns on
// iPhone (one at accessibility sizes, as many as fit on iPad and Mac) in place of the web's one
// column of large cards, with Duplicate moved into the "…" menu, which is also the tile's context
// menu. One 12 pt rhythm runs from the search field to New resume to the Base/Job tailored switch
// (clemente, 2026-10-16); tiles sit 16 pt apart in a row and 28 pt between rows, titles wrap in
// full, and each row's footers (Example or the date, and "…") line up. New resume takes the full
// width with Paste or upload, side by side, stacked when large text doesn't fit them. Both open
// the New resume sheet (`ResumeImportSheet`), the web's dialog; Paste or upload without the blank
// option. The web's h1 is the system navigation bar's title, its search the system search field,
// its tab pair the system segmented picker, its delete confirm() a system alert, its duplicate
// dialog a small sheet with the toggle, and its status line a toast (`ResumeToast`).
//
// Custom views, where SwiftUI has none: the page sketch (`ResumePageSketch`), and the tile's two
// badges, the prototype's "Example" outline capsule and "Default" brand pill (`.rl-tag`,
// `.rl-default`), drawn as text in a capsule with standard modifiers.
//
// Find jobs (the bar) and the card's Tailor for job (when AI is on) open the job sheet
// (`ResumeJobsSheet`); the tailored copy opens in the editor. The card's Preview opens
// `ResumeLibraryPreview`, whose Edit now opens the resume. The first time the library is ready, the
// web editor's resumes, saved jobs and chats come over (`ResumeWebImport`), with a toast.

struct ResumeLibraryView: View {
    /// Opens a resume in the editor; the library has made it the open one.
    let onOpen: (String) -> Void

    @State private var library = ResumeLibrary.shared
    @State private var kind: Kind = .base
    @State private var query = ""
    /// The New resume sheet: nil when closed, else whether it is Paste or upload.
    @State private var importing: Bool?
    /// Pasted text, kept until a resume is made, as on the web.
    @State private var pasted = ""
    @State private var duplicating: String?
    /// The resume Find jobs or Tailor for job makes a copy of.
    @State private var tailoring: String?
    @State private var previewing: String?
    @State private var deleting: String?
    @State private var resetting = false
    @State private var backingUp = false
    @State private var toast: ResumeToastMessage?
    @State private var original: URL?
    /// The grid's width, for its column count; it changes only when the window does.
    @State private var width: CGFloat = 0
    /// The web's SKIP_RESUME_DUPLICATE_KEY.
    @AppStorage("ai-resume-builder:skip-resume-duplicate-confirmation:v1") private var skipDuplicateConfirmation = false
    @ScaledMetric(relativeTo: .body) private var tileWidth: CGFloat = 150
    @Environment(\.isRegularWidth) private var regular

    /// Explicit, because the private state above would make the memberwise init file-private.
    init(onOpen: @escaping (String) -> Void) {
        self.onOpen = onOpen
    }

    /// The web's `libraryKind`: a tailored resume, or every other (base, copy, imported).
    enum Kind: String, CaseIterable, Identifiable {
        case base, tailored
        var id: Self { self }
        /// The web's tab label.
        var title: String { self == .base ? "Base resumes" : "Job tailored" }
        /// The word in the result line and the empty title.
        var word: String { rawValue }
    }

    var body: some View {
        content
            .background(.page)
            .navigationTitle("Your resumes")
            .toolbar {
                if library.phase == .ready {
                    // A plain glyph, no glass behind it (owner, 2026-10-31).
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: findJobs) {
                            Label("Find jobs", icon: "web.rb-library-jobs")
                        }
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
            .sheet(isPresented: Binding(get: { tailoring != nil }, set: { if !$0 { tailoring = nil } })) {
                if let id = tailoring {
                    ResumeJobsSheet(resumeID: id) { message in
                        toast = ResumeToastMessage(text: message)
                        onOpen(library.activeID)
                    }
                }
            }
            .sheet(isPresented: Binding(get: { previewing != nil }, set: { if !$0 { previewing = nil } })) {
                if let id = previewing {
                    ResumeLibraryPreview(resumeID: id) { open(id) }
                }
            }
            .resumeToast($toast)
            // The editor's Back up library, offered where the delete warning asks for one.
            .fileExporter(isPresented: $backingUp, item: ResumeBackupFile(), contentTypes: [.json], defaultFilename: ResumeBackupFile.name) { result in
                if let message = ResumeBackupFile.finished(result) { toast = ResumeToastMessage(text: message) }
            }
            .task { library.open() }
            // The web editor's library, saved jobs and chats come over once (RB-33).
            .task(id: library.phase) { await ResumeWebImport.shared.runOnce() }
            // Also a report made before this view appeared (an import that finished after a
            // reconnect or a reopening re-created it), cleared once shown so the next one shows too.
            .onChange(of: ResumeWebImport.shared.report, initial: true) { _, report in
                guard let report else { return }
                toast = ResumeToastMessage(text: report)
                ResumeWebImport.shared.report = nil
            }
    }

    @ViewBuilder private var content: some View {
        switch library.phase {
        case .opening:
            EmptyState("Opening Resume Builder…", titleStyle: .page) { fileIcon }
                .padding(.horizontal, regular ? 40 : 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .unavailable:
            let gateway = GatewaySettings.baseURL
            NotConnectedState(
                ResumeConnection.heading(hosted: ResumeConnection.isHosted(gateway)),
                message: ResumeConnection.message(hosted: ResumeConnection.isHosted(gateway), regularWidth: regular),
                link: ResumeConnection.recovery(gateway: gateway),
                onReconnect: { library.reconnect() }
            ) {
                fileIcon
            }
        case .recovery:
            recovery
        case .ready:
            grid
        }
    }

    /// Lucide FileText at the web's `size-8`, text-muted.
    private var fileIcon: some View {
        Image(icon: "lucide.file-text")
            .font(.system(size: 32))
            .foregroundStyle(.muted)
    }

    // MARK: The library

    private var grid: some View {
        let shown = Self.shown(library.resumes, kind: kind, query: query, defaultID: library.defaultID)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // Side by side, stacked when large text doesn't fit; it follows the text size only.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { creation }
                    VStack(spacing: 12) { creation }
                }

                // The one tab set (Figma 70): brand underline tabs with their counts.
                UnderlineTabs(
                    tabs: Kind.allCases.map { ($0, "\($0.title) \(count($0))") },
                    selection: $kind, label: "Resume type", inset: 0)

                if shown.isEmpty {
                    empty
                } else {
                    // The prototype's two columns on iPhone (one at accessibility sizes), as many
                    // as fit wider. A Grid, so each row is as tall as its tallest tile and the
                    // footers line up; the library holds few resumes, so nothing needs to be lazy.
                    let columns = Self.columns(width: width, tile: min(tileWidth, 320))
                    Grid(alignment: .topLeading, horizontalSpacing: Self.columnGap, verticalSpacing: 28) {
                        ForEach(Array(Self.rows(shown, columns: columns).enumerated()), id: \.offset) { _, row in
                            GridRow(alignment: .top) {
                                ForEach(row, id: \.nodeID) { resume in
                                    tile(resume)
                                }
                            }
                        }
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .frame(maxWidth: 1120, alignment: .leading)
            .padding(.horizontal, regular ? 40 : Space.gutter)
            .padding(.top, regular ? 24 : 12)
            .padding(.bottom, 64)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .searchable(text: $query, placement: Self.searchPlacement, prompt: "Search resumes")
        .onChange(of: query) {
            // The web's role="status" result line.
            let count = Self.shown(library.resumes, kind: kind, query: query, defaultID: library.defaultID).count
            AccessibilityNotification.Announcement(Self.resultLine(count, kind: kind, query: query)).post()
        }
        .sheet(isPresented: Binding(get: { importing != nil }, set: { if !$0 { importing = nil } })) {
            ResumeImportSheet(importOnly: importing == true, pasted: $pasted) { id, message in
                if !message.isEmpty { toast = ResumeToastMessage(text: message) }
                onOpen(id)
            }
        }
        .sheet(isPresented: Binding(get: { duplicating != nil }, set: { if !$0 { duplicating = nil } })) {
            // The web's duplicate dialog (index.html:748-755).
            ResumeConfirmSheet(
                "Duplicate resume?",
                message: "This copies the resume. Are you sure you want to do this?",
                toggle: "Don’t show again",
                confirm: "Duplicate"
            ) { dontShowAgain in
                if dontShowAgain { skipDuplicateConfirmation = true }
                if let id = duplicating { duplicate(id) }
                duplicating = nil
            }
        }
        .alert(
            deleteTitle,
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { id in
            Button("Delete resume", role: .destructive) { delete(id) }
            Button("Back up library") { backingUp = true }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("This cannot be undone. Back up your library first if you may need the resume later.")
        }
    }

    /// New resume and Paste or upload.
    @ViewBuilder private var creation: some View {
        Button { importing = false } label: {
            Text("New resume")
                .frame(maxWidth: .infinity)
        }
        .pillButton(.primary)
        Button { importing = true } label: {
            Text("Paste or upload")
                .frame(maxWidth: .infinity)
        }
        .pillButton(.secondary)
    }

    #if os(iOS)
    private static let searchPlacement = SearchFieldPlacement.navigationBarDrawer(displayMode: .always)
    #else
    private static let searchPlacement = SearchFieldPlacement.automatic
    #endif

    private func count(_ kind: Kind) -> Int {
        library.resumes.filter { Self.kind(of: $0) == kind }.count
    }

    private var deleteTitle: String {
        let title = deleting.flatMap { library.resume($0) }.map(Self.title) ?? "Untitled resume"
        return "Delete “\(title)” and its saved chats from this device?"
    }

    /// The web's empty card: no match, or no resume of this kind yet, with the one way forward.
    @ViewBuilder private var empty: some View {
        let searching = !ResumePageSketch.clean(query).isEmpty
        EmptyState(
            searching ? "No matching resumes" : "No \(kind.word) resumes yet",
            message: searching
                ? "Try a different title, role, or company, or clear your search."
                : kind == .tailored
                ? "Open a base resume, then choose Tailor for job from resume actions."
                : "Paste or upload your resume above, or start a new one.",
            icon: { EmptyView() },
            actions: {
                if searching {
                    Button("Clear search") { query = "" }.pillButton(.secondary)
                } else if kind == .tailored {
                    Button("View base resumes") { kind = .base }.pillButton(.secondary)
                } else {
                    Button("New resume") { importing = false }
                        .pillButton(.secondary)
                }
            }
        )
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    // MARK: A tile (design/Resume.dc.html `.rl-tile`)

    private func tile(_ resume: JSONValue) -> some View {
        let id = resume.nodeID
        let title = Self.title(resume)
        let example = ResumeLibrary.isExample(resume)
        let isDefault = !example && id == library.defaultID
        let active = id == library.activeID
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                open(id)
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    thumbnail(resume, isDefault: isDefault)
                    Text(verbatim: title)
                        .textStyle(.title)
                        .foregroundStyle(.inkStrong)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    // The web's target line, for a tailored resume or copy with a role or company.
                    let target = Self.target(resume)
                    if !target.isEmpty {
                        Text(verbatim: target)
                            .textStyle(.callout)
                            .foregroundStyle(.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, -6)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(example ? "Open example resume" : active ? "Continue editing" : "Open resume"): \(title)")
            // The label replaces the tile's text, so the badge and the target line are its value.
            .accessibilityValue(Text(verbatim: ([isDefault ? "Default" : ""] + [Self.target(resume)]).filter { !$0.isEmpty }.joined(separator: ", ")))

            // The row's tallest title sets its height; the footer keeps to the bottom.
            Spacer(minLength: 0)

            HStack(spacing: 8) {
                if example {
                    Text("Example")
                        .textStyle(.label)
                        .foregroundStyle(.cardBody)
                        .padding(.horizontal, 9)
                        .frame(minHeight: 24)
                        .overlay { Capsule().strokeBorder(Color.cardBorderHover, lineWidth: 1) }
                } else {
                    Text(verbatim: Self.edited(resume.text("updatedAt")))
                        .textStyle(.label)
                        .monospacedDigit()
                        .foregroundStyle(.muted)
                }
                Spacer(minLength: 0)
                // The web's card menu as its own panel, not the system's glass menu.
                ActionMenu(title: "More actions for \(title)", items: menu(resume, example: example, isDefault: isDefault)) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 20))
                        .foregroundStyle(.iconMuted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .padding(.trailing, -10)
            }
            .frame(minHeight: 44)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contextMenu {
            actions(resume, title: title, example: example, isDefault: isDefault)
        }
    }

    /// The page on white paper in both themes, with the Default badge in its corner; the open
    /// resume has the web's brand border (`is-current`).
    private func thumbnail(_ resume: JSONValue, isDefault: Bool) -> some View {
        let active = resume.nodeID == library.activeID
        return ResumePageSketch(resume: resume)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(active ? Color.brand : Color.cardBorder, lineWidth: 1)
            }
            .overlay(alignment: .bottomLeading) {
                if isDefault {
                    Label {
                        Text("Default")
                    } icon: {
                        Image(icon: "web.star.fill")
                    }
                    .textStyle(.label)
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(.brand)
                    .padding(.horizontal, 8)
                    .frame(minHeight: 24)
                    .background(.brandSoft, in: Capsule())
                    .padding(8)
                    .accessibilityHidden(true)
                }
            }
    }

    /// The card's More actions, also its context menu.
    /// A card's actions (the web's card menu), once: the "…" shows them as the web's panel, a long
    /// press as the system's menu.
    private func menu(_ resume: JSONValue, example: Bool, isDefault: Bool) -> [ActionMenuItem] {
        let id = resume.nodeID
        let last = library.resumes.count == 1
        var items = [
            ActionMenuItem(label: "Preview", icon: "web.rb-eye") { previewing = id },
            ActionMenuItem(label: "Duplicate", icon: "web.rb-menu-duplicate") { askDuplicate(id) },
        ]
        if library.engine?.aiConfigured == true {
            items.append(ActionMenuItem(label: "Tailor for job", icon: "web.rb-menu-tailor") { tailor(id) })
        }
        if !example {
            items.append(ActionMenuItem(label: isDefault ? "Default resume" : "Set as default", icon: "lucide.star",
                                        disabled: isDefault) { setDefault(id) })
        }
        items.append(ActionMenuItem(label: "Delete resume", icon: "web.rb-menu-delete",
                                    detail: last ? "Keep at least one resume in your library." : nil,
                                    destructive: true, disabled: last, startsGroup: true) { deleting = id })
        return items
    }

    @ViewBuilder private func actions(_ resume: JSONValue, title: String, example: Bool, isDefault: Bool) -> some View {
        ForEach(menu(resume, example: example, isDefault: isDefault)) { item in
            Button(role: item.destructive ? .destructive : nil, action: item.action) {
                Label(item.label, icon: item.icon ?? "")
                if let detail = item.detail { Text(detail) }
            }
            .disabled(item.disabled)
        }
    }

    // MARK: Recovery (app.js renderStorageState, recovery)

    private var recovery: some View {
        EmptyState(
            "Recover your resume library",
            message: "The original stored data is preserved. Download it before choosing a recovery action.",
            titleStyle: .page,
            icon: { fileIcon },
            actions: {
                if let original {
                    ShareLink(item: original) {
                        Text("Download original data")
                    }
                    .pillButton(.secondary)
                }
                Button("Retry recovery") { library.retryRecovery() }
                    .pillButton(.secondary)
                Button("Reset library", role: .destructive) { resetting = true }
                    .pillButton(.quiet)
            }
        )
        .padding(.horizontal, regular ? 40 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: library.recoveryOriginal) { original = Self.originalFile(library.recoveryOriginal) }
        .alert("Reset library?", isPresented: $resetting) {
            Button("Reset library", role: .destructive) { reset() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Replace the unreadable library with a fresh library? Download the original first. This cannot be undone.")
        }
    }

    /// The unreadable original as the web's download, `resume-original-storage.json`, in the
    /// temporary folder for the share sheet.
    private static func originalFile(_ data: Data?) -> URL? {
        guard let data else { return nil }
        let url = FileManager.default.temporaryDirectory.appending(path: "resume-original-storage.json")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    // MARK: Actions

    private func open(_ id: String) {
        guard library.resume(id) != nil else {
            toast = ResumeToastMessage(text: "That resume is no longer in the library.")
            return
        }
        do {
            if id != library.activeID { try library.activate(id) }
            onOpen(id)
        } catch {
            toast = ResumeToastMessage(text: error.localizedDescription)
        }
    }

    /// Find jobs tailors the student's own resume (the open one, the default, then the latest),
    /// never an example.
    private func findJobs() {
        let latest = library.resumes.sorted { $0.text("updatedAt") > $1.text("updatedAt") }
        let first = [library.current, library.defaultID.flatMap { library.resume($0) }].compactMap { $0 }
        let own = (first + latest).first { !ResumeLibrary.isExample($0) }
        guard let own else {
            toast = ResumeToastMessage(text: "Add your own resume first. Paste or upload it, then find jobs to tailor it for.")
            return
        }
        tailoring = own.nodeID
    }

    private func tailor(_ id: String) {
        guard !full else {
            let limit = library.engine?.limits.maxResumes ?? ResumeLimits().maxResumes
            toast = ResumeToastMessage(
                text: "The library limit is \(limit) resumes. Back up the library, then remove a resume before creating another copy.")
            return
        }
        tailoring = id
    }

    private var full: Bool {
        library.resumes.count >= (library.engine?.limits.maxResumes ?? ResumeLimits().maxResumes)
    }

    private func askDuplicate(_ id: String) {
        guard !full else {
            let limit = library.engine?.limits.maxResumes ?? ResumeLimits().maxResumes
            toast = ResumeToastMessage(
                text: "The library limit is \(limit) resumes. Back up the library, then remove a resume before creating another copy.")
            return
        }
        if skipDuplicateConfirmation { duplicate(id) } else { duplicating = id }
    }

    private func duplicate(_ id: String) {
        do {
            let copy = try library.duplicate(id)
            if let source = library.resume(id) { kind = Self.kind(of: source) }
            query = ""
            toast = ResumeToastMessage(text: "“\(Self.title(copy))” saved. Open it when you’re ready.")
        } catch {
            toast = ResumeToastMessage(text: error.localizedDescription)
        }
    }

    private func setDefault(_ id: String) {
        do {
            try library.setDefault(id)
            toast = ResumeToastMessage(text: "Default resume updated.")
        } catch {
            toast = ResumeToastMessage(text: error.localizedDescription)
        }
    }

    private func delete(_ id: String) {
        do {
            try library.delete(id)
            ResumeChatStore.shared.remove(id)
            toast = ResumeToastMessage(text: "Resume deleted.")
        } catch {
            toast = ResumeToastMessage(text: error.localizedDescription)
        }
    }

    private func reset() {
        do {
            try library.resetLibrary()
        } catch {
            toast = ResumeToastMessage(text: error.localizedDescription)
        }
    }

    // MARK: Rules (app.js renderResumeLibrary, libraryDate)

    static let columnGap: CGFloat = 16

    /// As many columns of at least `tile` points as fit `width`, at least one.
    static func columns(width: CGFloat, tile: CGFloat) -> Int {
        max(1, Int((width + columnGap) / (tile + columnGap)))
    }

    /// The tiles in rows of `columns`.
    static func rows(_ resumes: [JSONValue], columns: Int) -> [[JSONValue]] {
        stride(from: 0, to: resumes.count, by: columns).map { Array(resumes[$0..<min($0 + columns, resumes.count)]) }
    }

    static func kind(of resume: JSONValue) -> Kind { ResumeLibrary.isTailored(resume) ? .tailored : .base }

    static func title(_ resume: JSONValue) -> String {
        let title = resume.text("title")
        return title.isEmpty ? "Untitled resume" : title
    }

    /// "Role · Company", either alone, or empty.
    static func target(_ resume: JSONValue) -> String {
        [resume["target"]?.text("role") ?? "", resume["target"]?.text("company") ?? ""]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// The web's order (examples last, then the default, then the latest edit first) and search
    /// (title, role or company containing the query, ignoring case and extra spaces).
    static func shown(_ resumes: [JSONValue], kind: Kind, query: String, defaultID: String?) -> [JSONValue] {
        let needle = ResumePageSketch.clean(query).lowercased()
        func rank(_ resume: JSONValue) -> (Int, Int) {
            (ResumeLibrary.isExample(resume) ? 1 : 0, resume.nodeID == defaultID ? 0 : 1)
        }
        return resumes
            .filter { self.kind(of: $0) == kind }
            .filter { resume in
                needle.isEmpty || [resume.text("title"), resume["target"]?.text("role") ?? "", resume["target"]?.text("company") ?? ""]
                    .contains { ResumePageSketch.clean($0).lowercased().contains(needle) }
            }
            .sorted { a, b in
                let (ra, rb) = (rank(a), rank(b))
                if ra != rb { return ra < rb }
                return a.text("updatedAt") > b.text("updatedAt")
            }
    }

    /// The web's result line: "2 base resumes." or "1 tailored resume matches “IB”."
    static func resultLine(_ count: Int, kind: Kind, query: String) -> String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if ResumePageSketch.clean(query).isEmpty {
            return "\(count) \(kind.word) resume\(count == 1 ? "" : "s")."
        }
        return "\(count) \(kind.word) resume\(count == 1 ? " matches" : "s match") “\(trimmed)”."
    }

    /// "Edited Oct 1, 2026" in the web's en-US form, or "Edited recently" for a date it can't read.
    static func edited(_ value: String) -> String {
        let withFraction = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        guard let date = (try? withFraction.parse(value)) ?? (try? Date.ISO8601FormatStyle().parse(value)) else {
            return "Edited recently"
        }
        let style = Date.FormatStyle(locale: Locale(identifier: "en_US")).month(.abbreviated).day().year()
        return "Edited \(date.formatted(style))"
    }
}
