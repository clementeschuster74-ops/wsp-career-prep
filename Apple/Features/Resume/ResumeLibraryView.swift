import SwiftUI

// resume-builder/app/app.js `renderResumeLibrary` and its actions (app.js:663-905, 6770-6840;
// index.html:460-480, 745-755): "Your resumes", the Resume Builder's library. Base, Job tailored and
// Examples with their counts, the search over title, role and company with the web's result line,
// and a tile per resume: its page sketch, the Default badge, title, the target or the edit date,
// and More actions (Duplicate, Set as default, Delete resume). Every change goes through
// `ResumeLibrary`, so the web's checks, limits and messages apply.
//
// The student's own resumes come first (owner, 2026-11-11: "rethink how it works"): the web files
// its examples under Base resumes, as if they were the student's; here they are a tab of their own,
// a place to start from. With no resume of their own, Base is a start composition (upload, paste,
// an example, blank) instead of an empty grid; once there is one, a blank page at the end of the
// grid is the one way to start another. The page is the motif: the resumes are pages, the upload
// tile shows an empty one and New resume is one. Each way opens the New resume sheet
// (`ResumeImportSheet`) on its source.
//
// What moved and why: on the web the library is a dialog over the editor; here it is the Resume
// Builder page itself, and a resume opens from it into the editor (`onOpen`), because a phone has
// no room for both (Apple/docs/web-fixes.md, Navigation changes). The layout is the design
// prototype's (design/Resume.dc.html, clemente's final reference): page tiles in two columns on
// iPhone (one at accessibility sizes, as many as fit on iPad and Mac) in place of the web's one
// column of large cards, with Duplicate moved into the "…" menu, which is also the tile's context
// menu. One 12 pt rhythm runs from the search field to the tabs (clemente, 2026-10-16); tiles sit
// 16 pt apart in a row and 28 pt between rows, titles wrap in full with the "…" on their first
// line, and each row's lines under the titles (the target or the date) line up. The Examples tab
// names what its tiles are, so they carry no "Example" tag. The web's h1 is the system
// navigation bar's title, its search the system search field, its tab pair the app's underline
// tabs, its delete confirm() a system alert, its duplicate dialog a small sheet with the toggle,
// and its status line a toast (`ResumeToast`).
//
// Custom views, where SwiftUI has none: the page sketch (`ResumePageSketch`), the blank page
// (`page(fill:corner:)`), and the prototype's "Default" brand pill (`.rl-default`), drawn as text
// in a capsule with standard modifiers.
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
    /// The New resume sheet and the source it starts on; nil when closed.
    @State private var starting: NewResume?
    /// Counts resumes made from the sheet, for the success haptic (the sheet is gone by then).
    @State private var created = 0
    /// The upload button's picker, opened from the page: iOS drops a picker asked for by a sheet that
    /// is itself still presenting, so the sheet opens after it, with the file in place.
    @State private var pickingFile = false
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
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isRegularWidth) private var regular

    /// Explicit, because the private state above would make the memberwise init file-private.
    init(onOpen: @escaping (String) -> Void) {
        self.onOpen = onOpen
    }

    /// The web's `libraryKind` (a tailored resume, or every other: base, copy, imported), with the
    /// examples apart, so Base holds only the student's own.
    enum Kind: String, CaseIterable, Identifiable {
        case base, tailored, examples
        var id: Self { self }
        /// The tab's label.
        var title: String {
            switch self {
            case .base: "Base"
            case .tailored: "Job tailored"
            case .examples: "Examples"
            }
        }
        /// The word in the result line and the empty title.
        var word: String {
            switch self {
            case .base: "base"
            case .tailored: "job tailored"
            case .examples: "example"
            }
        }
    }

    /// A grid cell: a resume, or the New resume tile that ends Base.
    enum Cell: Identifiable {
        case resume(JSONValue)
        case new
        var id: String {
            switch self {
            case .resume(let resume): resume.nodeID
            case .new: "new-resume"
            }
        }
    }

    /// A New resume sheet to show: its starting source, and a file already chosen for it.
    struct NewResume: Identifiable {
        let source: ResumeImportSheet.Source
        var file: URL?
        let id = UUID()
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
                // The one tab set (Figma 70): brand underline tabs with their counts, none for zero;
                // VoiceOver hears the name and the count either way.
                UnderlineTabs(
                    tabs: Kind.allCases.map { ($0, Self.tabTitle($0, count: count($0))) },
                    selection: $kind, label: "Resume type",
                    values: Dictionary(uniqueKeysWithValues: Kind.allCases.map { ($0, Self.tabValue(count($0))) }),
                    spoken: Dictionary(uniqueKeysWithValues: Kind.allCases.map { ($0, $0.title) }),
                    inset: 0)

                if shown.isEmpty && kind == .base && !searching {
                    start
                } else if shown.isEmpty {
                    empty
                } else {
                    // The prototype's two columns on iPhone (one at accessibility sizes), as many
                    // as fit wider. A Grid, so each row is as tall as its tallest tile and the
                    // footers line up; the library holds few resumes, so nothing needs to be lazy.
                    // On Base the last cell starts another resume: one more page, in the grid.
                    let columns = Self.columns(width: width, tile: min(tileWidth, 320))
                    let cells = shown.map(Cell.resume)
                        + (Self.showsNewTile(kind: kind, baseCount: count(.base), query: query) ? [Cell.new] : [])
                    Grid(alignment: .topLeading, horizontalSpacing: Self.columnGap, verticalSpacing: 28) {
                        ForEach(Array(Self.rows(cells, columns: columns).enumerated()), id: \.offset) { _, row in
                            GridRow(alignment: .top) {
                                ForEach(row) { cell in
                                    switch cell {
                                    case .resume(let resume): tile(resume)
                                    case .new: newTile
                                    }
                                }
                                // A short row keeps its columns, so one resume isn't a page wide.
                                ForEach(row.count..<columns, id: \.self) { _ in
                                    Color.clear.gridCellUnsizedAxes(.vertical)
                                }
                            }
                        }
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .frame(maxWidth: 1120, alignment: .leading)
            .padding(.horizontal, regular ? 40 : Self.gutter)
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
        .sheet(item: $starting) { start in
            ResumeImportSheet(source: start.source, picked: start.file, pasted: $pasted) { id, message in
                created += 1
                if !message.isEmpty { toast = ResumeToastMessage(text: message) }
                onOpen(id)
            }
        }
        .sensoryFeedback(.success, trigger: created)
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: ResumeImportSheet.fileTypes) { result in
            if case .success(let url) = result { starting = NewResume(source: .upload, file: url) }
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

    private var searching: Bool { !ResumePageSketch.clean(query).isEmpty }

    /// The web's empty card: no match, or no resume of this kind yet, with the one way forward.
    @ViewBuilder private var empty: some View {
        EmptyState(
            searching ? "No matching resumes" : "No \(kind.word) resumes yet",
            message: searching
                ? "Try a different title, role, or company, or clear your search."
                : kind == .tailored
                ? "Open a base resume, then choose Tailor for job from resume actions."
                : nil,
            icon: { EmptyView() },
            actions: {
                if searching {
                    Button("Clear search") { query = "" }.pillButton(.secondary)
                } else if kind == .tailored {
                    Button(count(.base) > 0 ? "View base resumes" : "Add your resume") { kind = .base }
                        .pillButton(.secondary)
                }
            }
        )
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    // MARK: Starting (no resume of the student's own yet)

    /// Base with nothing of the student's: the ways in, said once each. One upload button (the
    /// glyph and the formats are its label), the two other ways as a pair under it, then real
    /// example pages to start from, so the first screen is the library, not an empty state
    /// (owner, 2026-11-11: no helper sentence, no boxed icon, one gutter).
    private var start: some View {
        let examples = Self.shown(library.resumes, kind: .examples, query: "", defaultID: library.defaultID)
        let pair = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Space.snug))
            : AnyLayout(HStackLayout(spacing: Space.snug))
        return VStack(alignment: .leading, spacing: Space.loose) {
            VStack(alignment: .leading, spacing: Space.snug) {
                Text("Start with your resume")
                    .textStyle(.title1)
                    .foregroundStyle(.inkStrong)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Button { pickingFile = true } label: {
                    Label { Text("Upload PDF or Word") } icon: { Image(icon: "lucide.upload") }
                        .labelStyle(.chip)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(ChunkyButtonStyle())
                pair {
                    Button { starting = NewResume(source: .paste) } label: { Text("Paste text").frame(maxWidth: .infinity) }
                        .pillButton(.secondary, size: .large)
                    Button { starting = NewResume(source: .blank) } label: { Text("Start blank").frame(maxWidth: .infinity) }
                        .pillButton(.secondary, size: .large)
                }
            }
            if !examples.isEmpty {
                VStack(alignment: .leading, spacing: Space.snug) {
                    HStack(alignment: .firstTextBaseline, spacing: Space.snug) {
                        Text("Or start from an example")
                            .textStyle(.title1)
                            .foregroundStyle(.inkStrong)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: Space.tight)
                        ResumeTextAction(title: "See all") { kind = .examples }
                            .accessibilityLabel("See all examples")
                    }
                    // The first few pages, running off the trailing edge: more are a swipe away.
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: Self.columnGap) {
                            ForEach(examples.prefix(6), id: \.nodeID) { resume in
                                startTile(resume)
                            }
                        }
                        .padding(.horizontal, Self.gutter)
                    }
                    .scrollIndicators(.hidden)
                    .padding(.horizontal, -Self.gutter)
                }
            }
        }
        .padding(.top, Space.tight)
    }

    /// An example in the start row: its page and whose it is, nothing else (the Examples tab has
    /// the role line and the menu), so the row ends above the tab bar on the first screen.
    private func startTile(_ resume: JSONValue) -> some View {
        let title = Self.title(resume)
        return Button { open(resume.nodeID) } label: {
            VStack(alignment: .leading, spacing: 10) {
                thumbnail(resume, isDefault: false)
                Text(verbatim: Self.titleParts(title).name)
                    .textStyle(.title)
                    .foregroundStyle(.inkStrong)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: Self.startTileWidth, alignment: .topLeading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open example resume: \(title)")
    }

    /// The library's side margin on iPhone: the system's, so the tabs and tiles start where the
    /// large title and the search field do.
    private static let gutter: CGFloat = 16
    private static let startTileWidth: CGFloat = 132

    // MARK: A tile (design/Resume.dc.html `.rl-tile`)

    private func tile(_ resume: JSONValue) -> some View {
        let id = resume.nodeID
        let title = Self.title(resume)
        let example = ResumeLibrary.isExample(resume)
        let isDefault = !example && id == library.defaultID
        let active = id == library.activeID
        let line = Self.tileLine(resume)
        let parts = Self.titleParts(title)
        // The menu sits on the title's first line: both align on `tileTitle` (the title's first
        // baseline), so it stays there whatever the page above measures.
        return ZStack(alignment: Alignment(horizontal: .trailing, vertical: .tileTitle)) {
            Button {
                open(id)
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    thumbnail(resume, isDefault: isDefault)
                    Text(verbatim: parts.name)
                        .textStyle(.title)
                        .foregroundStyle(.inkStrong)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .alignmentGuide(.tileTitle) { $0[.firstTextBaseline] }
                        // Room for the menu's glyph beside the title (its 44 pt target reaches
                        // past the tile's edge), not beside the line under it.
                        .padding(.trailing, 26)
                    // "Avery Lin — Investment Banking Summer Analyst": the name leads, what it is
                    // for reads as the line under it, not as four heavy lines.
                    if !parts.rest.isEmpty {
                        Text(verbatim: parts.rest)
                            .textStyle(.callout)
                            .foregroundStyle(.muted)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, -6)
                    }
                    // The row's tallest title sets its height; the line keeps to the bottom, so
                    // the lines of a row line up.
                    Spacer(minLength: 0)
                    if !line.isEmpty {
                        Text(verbatim: line)
                            .textStyle(.callout)
                            .foregroundStyle(.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, -6)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(example ? "Open example resume" : active ? "Continue editing" : "Open resume"): \(title)")
            // The label replaces the tile's text, so the badge and the line are its value.
            .accessibilityValue(Text(verbatim: [isDefault ? "Default" : "", line].filter { !$0.isEmpty }.joined(separator: ", ")))

            // The web's card menu as its own panel, not the system's glass menu.
            ActionMenu(title: "More actions for \(title)", items: menu(resume, example: example, isDefault: isDefault)) {
                ZStack {
                    // Gives the label the title's baseline, for `tileTitle`.
                    Text(verbatim: "…").textStyle(.title).hidden()
                    Image(icon: "lucide.ellipsis")
                        .font(.system(size: 20))
                        .foregroundStyle(.iconMuted)
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .alignmentGuide(.tileTitle) { $0[.firstTextBaseline] }
            }
            .buttonStyle(.borderless)
            .padding(.trailing, -10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contextMenu {
            actions(resume, title: title, example: example, isDefault: isDefault)
        }
    }

    /// The last cell of Base: a blank page with a plus, the size of a resume's, under it "New
    /// resume" as a tile's title. It opens the New resume sheet on Upload.
    private var newTile: some View {
        Button { starting = NewResume(source: .upload) } label: {
            VStack(alignment: .leading, spacing: 10) {
                Self.page(fill: .surface, corner: 6)
                    .overlay {
                        Image(icon: "lucide.plus")
                            .font(.system(size: 28))
                            .foregroundStyle(.brand)
                    }
                Text("New resume")
                    .textStyle(.title)
                    .foregroundStyle(.inkStrong)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("New resume")
        .accessibilityAddTraits(.isButton)
    }

    /// A blank Letter page: the library's motif, for what has no resume yet.
    private static func page(fill: Color, corner: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .fill(fill)
            .overlay {
                RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(Color.cardBorder, lineWidth: 1)
            }
            .aspectRatio(ResumePageSketch.page.width / ResumePageSketch.page.height, contentMode: .fit)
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
            // The copy's tab: an example's copy is the student's own, in Base.
            kind = Self.kind(of: copy)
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
    static func rows<Item>(_ items: [Item], columns: Int) -> [[Item]] {
        stride(from: 0, to: items.count, by: columns).map { Array(items[$0..<min($0 + columns, items.count)]) }
    }

    /// A tab's words: its name, and its count unless that is zero ("Base", "Examples 20").
    static func tabTitle(_ kind: Kind, count: Int) -> String {
        count == 0 ? kind.title : "\(kind.title) \(count)"
    }

    /// What VoiceOver adds to a tab's name: "no resumes", "1 resume", "20 resumes".
    static func tabValue(_ count: Int) -> String {
        count == 0 ? "no resumes" : "\(count) resume\(count == 1 ? "" : "s")"
    }

    /// The New resume tile ends Base once the student has a resume there, but not in a search's
    /// results, which it isn't one of.
    static func showsNewTile(kind: Kind, baseCount: Int, query: String) -> Bool {
        kind == .base && baseCount > 0 && ResumePageSketch.clean(query).isEmpty
    }

    /// The muted line under a tile's title: the web's target line ("Role · Company") when there
    /// is one, else when the student's own resume was edited; an example has only its target.
    static func tileLine(_ resume: JSONValue) -> String {
        let target = target(resume)
        if !target.isEmpty || ResumeLibrary.isExample(resume) { return target }
        return edited(resume.text("updatedAt"))
    }

    static func kind(of resume: JSONValue) -> Kind {
        ResumeLibrary.isExample(resume) ? .examples : ResumeLibrary.isTailored(resume) ? .tailored : .base
    }

    static func title(_ resume: JSONValue) -> String {
        let title = resume.text("title")
        return title.isEmpty ? "Untitled resume" : title
    }

    /// A title at its first spaced dash: "Avery Lin — Investment Banking Summer Analyst" is the
    /// name and what it is for; a title with no such dash is all name.
    static func titleParts(_ title: String) -> (name: String, rest: String) {
        guard let dash = [" — ", " – ", " - "].compactMap({ title.range(of: $0) }).min(by: { $0.lowerBound < $1.lowerBound }) else {
            return (title, "")
        }
        let name = title[..<dash.lowerBound].trimmingCharacters(in: .whitespaces)
        let rest = title[dash.upperBound...].trimmingCharacters(in: .whitespaces)
        return name.isEmpty || rest.isEmpty ? (title, "") : (name, rest)
    }

    /// "Role · Company", either alone, or empty.
    static func target(_ resume: JSONValue) -> String {
        [resume["target"]?.text("role") ?? "", resume["target"]?.text("company") ?? ""]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// The web's order (the default, then the latest edit first; examples have a tab of their own)
    /// and search (title, role or company containing the query, ignoring case and extra spaces).
    static func shown(_ resumes: [JSONValue], kind: Kind, query: String, defaultID: String?) -> [JSONValue] {
        let needle = ResumePageSketch.clean(query).lowercased()
        return resumes
            .filter { self.kind(of: $0) == kind }
            .filter { resume in
                needle.isEmpty || [resume.text("title"), resume["target"]?.text("role") ?? "", resume["target"]?.text("company") ?? ""]
                    .contains { ResumePageSketch.clean($0).lowercased().contains(needle) }
            }
            .sorted { a, b in
                let (da, db) = (a.nodeID == defaultID, b.nodeID == defaultID)
                if da != db { return da }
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

private extension VerticalAlignment {
    /// A tile's title line, for its "…" menu.
    enum TileTitle: AlignmentID {
        static func defaultValue(in d: ViewDimensions) -> CGFloat { d[.top] }
    }

    static let tileTitle = VerticalAlignment(TileTitle.self)
}
