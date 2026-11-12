import SwiftUI

// resume-builder/index.html's Version history dialog (index.html:627-637, app.js `renderVersions`,
// the version list's Restore, `saveNamedVersion`) as a sheet as tall as its content: the sheet
// header, the web's note, the name field with Save beside it (inline; the name was a system
// alert), the status line, then the open resume's saved versions, newest first, each with its
// name, the day and time it was saved and Restore (the editor's text action), which asks first and
// saves the current state as "Before restore". The status line follows the library's real save:
// "Version added. Saving…" while the write is in flight, then "Version added." or the library's
// failure words.

struct ResumeVersionsSheet: View {
    @State private var library = ResumeLibrary.shared
    @State private var name = ""
    @State private var note: Note?
    @State private var restoring: JSONValue?
    /// The content's height, for the sheet's fitted detent.
    @State private var contentHeight: CGFloat = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    init() {}

    /// What the status line reports: a version added (its save followed live), a restore, or a
    /// refusal's words.
    private enum Note: Equatable {
        case added, restored, failed(String)
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The status line and whether it reports a failure.
    private var status: (text: String, failed: Bool)? {
        switch note {
        case nil: nil
        case .added:
            library.saving ? ("Version added. Saving…", false)
                : library.saveFailed || !library.persists ? ("Version added. \(library.saveStatus).", true)
                : ("Version added.", false)
        case .restored: ("Version restored. Your previous state is saved as Before restore.", false)
        case .failed(let message): (message, true)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.loose) {
                SheetHeader("Version history", closeLabel: "Close version history") { dismiss() }
                    .padding(.horizontal, -Space.gutter)
                VStack(alignment: .leading, spacing: Space.snug) {
                    Text("Autosave keeps the latest local copy. Saved versions can be restored at any time.")
                        .textStyle(.callout)
                        .foregroundStyle(.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    naming
                    if let status {
                        Text(verbatim: status.text)
                            .textStyle(.callout)
                            .foregroundStyle(status.failed ? Color.weak : Color.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                VStack(alignment: .leading, spacing: Space.snug) {
                    Text("Saved versions")
                        .textStyle(.title1)
                        .foregroundStyle(.inkStrong)
                        .accessibilityAddTraits(.isHeader)
                    if library.versions.isEmpty {
                        Text("No saved versions.")
                            .textStyle(.callout)
                            .foregroundStyle(.muted)
                    } else {
                        HomeRowGroup {
                            ForEach(library.versions, id: \.nodeID) { version in
                                row(version)
                            }
                        }
                        .background(.card, in: .rect(cornerRadius: Corner.card, style: .continuous))
                    }
                }
            }
            .padding(.horizontal, Space.gutter)
            .padding(.bottom, Space.loose)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .background(.page)
        #if os(iOS)
        .presentationDetents([.height(contentHeight > 0 ? contentHeight : 420), .large])
        #endif
        .onChange(of: status?.text) { _, text in
            // The web's role="status".
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
        .alert(
            "Restore this version?",
            isPresented: Binding(get: { restoring != nil }, set: { if !$0 { restoring = nil } }),
            presenting: restoring
        ) { version in
            Button("Restore") { restore(version) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The current state will be saved as “Before restore”.")
        }
    }

    /// The name and Save, side by side; Save under the field at accessibility sizes.
    private var naming: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.tight))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Space.tight))
        return layout {
            TextField("Version name", text: $name)
                .textStyle(.body)
                .foregroundStyle(.ink)
                .submitLabel(.done)
                .onSubmit(save)
                .padding(.horizontal, Space.base)
                .frame(minHeight: 52)
                .background(.card, in: .rect(cornerRadius: Corner.tile, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: Corner.tile, style: .continuous).strokeBorder(Color.cardBorder) }
            Button("Save", action: save)
                .outlineButton()
                .font(.inter(.medium, size: 16, relativeTo: .body))
                .fixedSize()
                .disabled(trimmed.isEmpty)
                .accessibilityLabel("Save version")
        }
    }

    private func row(_ version: JSONValue) -> some View {
        let label = version.text("label")
        let saved = ResumeSavedJobs.date(version.text("createdAt"))
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.tight))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Space.snug))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: label)
                    .textStyle(.title)
                    .foregroundStyle(.inkStrong)
                if let saved {
                    Text(verbatim: Self.stamp(saved))
                        .textStyle(.callout)
                        .foregroundStyle(.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button("Restore") { restoring = version }
                .pillButton(.tertiary)
                .fixedSize()
                .accessibilityLabel("Restore \(label)")
        }
        .padding(.horizontal, Space.base)
        .padding(.vertical, Space.snug)
    }

    /// When a version was saved, day and time ("Nov 11, 2026, 3:14 AM"), so versions of one name
    /// saved the same day ("Before restore") tell apart.
    static func stamp(_ date: Date, timeZone: TimeZone = .current) -> String {
        let style = Date.FormatStyle(locale: Locale(identifier: "en_US"), timeZone: timeZone)
        return "\(date.formatted(style.month(.abbreviated).day().year())), \(date.formatted(style.hour().minute()))"
    }

    private func save() {
        let label = String(trimmed.prefix(200))
        guard !label.isEmpty else { return }
        library.endTextEdit()
        do {
            try library.saveVersion(label)
            name = ""
            note = .added
        } catch {
            note = .failed(error.localizedDescription)
        }
    }

    private func restore(_ version: JSONValue) {
        do {
            try library.restoreVersion(version.nodeID)
            note = .restored
        } catch {
            note = .failed("Couldn’t restore this version. Try again.")
        }
    }
}
