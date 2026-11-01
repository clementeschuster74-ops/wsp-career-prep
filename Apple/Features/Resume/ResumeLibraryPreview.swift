import SwiftUI

// resume-builder/app/app.js's library Preview (index.html:506-528, `openLibraryPreview`,
// `downloadLibraryPreview`) as a sheet: "Preview" with the resume's title, its page as the engine
// renders it (the editor's Preview, `ResumePDFView`), and the web's footer: Download (PDF "Ready to
// share", Word (DOCX) "Editable document") to the system's save panel, Actual size / Fit width, and
// Edit now, which opens the resume in the editor. A download that finds the resume changed since
// the preview opened is refused with the web's message.
//
// The web's audit of an imported resume against its source text before downloading needs the
// source text, which the app doesn't keep; the engine checks the page itself when it renders.

struct ResumeLibraryPreview: View {
    let resumeID: String
    let onEdit: () -> Void

    @State private var library = ResumeLibrary.shared
    @State private var snapshot: JSONValue?
    @State private var pdf: Data?
    @State private var failure: String?
    @State private var actualSize = false
    @State private var building: ResumeFile.Format?
    @State private var exported: ResumeFile?
    @State private var status: String?
    @State private var attempt = 0
    @Environment(\.dismiss) private var dismiss

    init(resumeID: String, onEdit: @escaping () -> Void) {
        self.resumeID = resumeID
        self.onEdit = onEdit
    }

    var body: some View {
        NavigationStack {
            page
                .background(.page)
                .navigationTitle("Preview")
                .navigationSubtitle(snapshot.map(ResumeLibraryView.title) ?? "")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .cancel) { dismiss() } label: {
                            Label("Close preview", icon: "lucide.x")
                        }
                        .labelStyle(.iconOnly)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
                .safeAreaBar(edge: .bottom) { footer }
        }
        .task(id: attempt) { await render() }
        .fileExporter(
            isPresented: Binding(get: { exported != nil }, set: { if !$0 { exported = nil } }),
            document: exported,
            contentType: exported?.format.type ?? .pdf,
            defaultFilename: exported?.filename
        ) { result in
            if case .failure(let error) = result { status = error.localizedDescription }
            exported = nil
        }
    }

    @ViewBuilder private var page: some View {
        if let pdf {
            ResumePDFView(data: pdf, zoom: actualSize ? .p100 : .width)
                .accessibilityLabel("Resume preview")
        } else if let failure {
            EmptyState(failure, icon: { EmptyView() }, actions: {
                Button("Retry") { attempt += 1 }.pillButton(.secondary)
            })
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ProgressView()
                .accessibilityLabel("Loading preview")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let status {
                Text(status)
                    .font(.inter(.medium, size: 14, relativeTo: .footnote))
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { buttons }
                VStack(spacing: 8) { buttons }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    @ViewBuilder private var buttons: some View {
        // The web's panel, no glass (owner 2026-10-31), its heading as the panel's note.
        ActionMenu(title: "Download", items: [
            ActionMenuItem(label: "PDF", icon: "web.rb-export-pdf", detail: "Ready to share") { Task { await download(.pdf) } },
            ActionMenuItem(label: "Word (DOCX)", icon: "web.rb-export-docx", detail: "Editable document") { Task { await download(.docx) } },
        ], note: { "Download previewed resume" }) {
            Label {
                // Both labels held in place, so the button keeps its width while it prepares.
                ZStack {
                    Text("Preparing…").hidden()
                    Text("Download").hidden()
                    Text(building == nil ? "Download" : "Preparing…")
                }
            } icon: {
                Image(icon: "web.rb-download")
            }
        }
        .pillButton(.secondary)
        .disabled(building != nil || snapshot == nil)
        Button { actualSize.toggle() } label: {
            Label {
                ZStack {
                    Text("Actual size").hidden()
                    Text("Fit width").hidden()
                    Text(actualSize ? "Fit width" : "Actual size")
                }
            } icon: {
                // The web's corner-arrows glyph has no symbol yet; the system's matches it.
                Image(systemName: "arrow.up.left.and.arrow.down.right")
            }
        }
        .pillButton(.quiet)
        .accessibilityLabel(actualSize ? "Fit preview to width" : "Preview at actual size")
        .disabled(pdf == nil)
        Button {
            dismiss()
            onEdit()
        } label: {
            Label("Edit now", icon: "web.rb-edit")
                .frame(maxWidth: .infinity)
        }
        .pillButton(.primary)
    }

    // MARK: Actions

    private func render() async {
        guard let resume = library.resume(resumeID) else {
            failure = "That resume is no longer in the library."
            return
        }
        snapshot = resume
        failure = nil
        let reply = await ResumeRenderGate.run { await ResumeGateway.live.file("/api/pdf", .object(["resume": resume])) }
        guard let reply, !Task.isCancelled else { return }
        switch reply {
        case .file(let data): pdf = data
        case .failed(let error): failure = error.message
        case .json: failure = ResumeGateway.unreadable.message
        }
    }

    /// `downloadLibraryPreview`: the resume as previewed, refused when it changed since.
    private func download(_ format: ResumeFile.Format) async {
        guard building == nil, let snapshot else { return }
        let changed = "The resume changed. Close this preview and open it again before downloading."
        guard library.resume(resumeID) == snapshot else {
            status = changed
            return
        }
        building = format
        status = nil
        defer { building = nil }
        guard let reply = await ResumeRenderGate.run({
            await ResumeGateway.live.file("/api/\(format.rawValue)", .object(["resume": snapshot]))
        }) else { return }
        switch reply {
        case .file(let data):
            guard library.resume(resumeID) == snapshot else {
                status = changed
                return
            }
            exported = ResumeFile(data: data, format: format, filename: ResumeFile.filename(snapshot.text("title")))
        case .failed(let error):
            status = error.code == ResumeGateway.unreachable.code ? "The download took too long. Please try again." : error.message
        case .json:
            status = "The download couldn't finish. Please try again."
        }
    }
}
