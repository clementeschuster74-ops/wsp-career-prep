import SwiftUI
import UniformTypeIdentifiers

/// src/components/report/ProgressMenu.tsx. The "…" beside the role on Progress: everything is saved
/// only on this device, so the student can save it as a file (Download backup), restore it from one
/// (here or on another device, a web backup included), or start over. Restore and Reset replace
/// what's here, so each asks first; a file that isn't a backup says so.
///
/// Reset clears progress only, as the web's `resetProgress` (progress.ts:806): unsent drafts stay,
/// chat drafts among them, whose chats survive the reset too. Restoring a backup leaves them as well.
///
/// Where it sits: Home's bar on every device (ReportCardView, web-fixes "Progress, iPad and Mac"),
/// as the system's toolbar menu with the "…" symbol, named "Progress actions". Its items are the
/// web's ActionMenu (same labels, the web's own glyphs), with Share backup… (native only, SYS-02)
/// after Download backup; the confirms are system alerts with the web's copy (Cancel and the
/// action, or OK); Download backup opens the Files sheet (the Mac's save panel), Share backup… the
/// share sheet, Restore the file picker (the Mac's open panel).
struct ProgressMenu: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(\.content) private var content

    @State private var confirm: Confirm?
    @State private var importing = false
    @State private var exporting = false
    @State private var backup: BackupFile?
    @State private var fileStem = ""

    /// What the menu asks after a file is picked (the web's `Ask`, less Reset, which needs no file).
    enum Ask: Hashable, Sendable {
        case restore(json: String, savedAt: String?)
        case error(message: String)
    }

    var body: some View {
        Menu {
            // The web's own glyphs: `square.and.arrow.up` is the system's Share. The shared label
            // keeps each item in VoiceOver (P-82).
            Button(action: download) {
                Label("Download backup", icon: "lucide.download")
            }
            // Native only: the same file through the share sheet (AirDrop, Mail, Messages), so a
            // backup can go straight to another device (FEATURES SYS-02).
            ShareLink(
                item: ProgressBackup(store: progress),
                preview: SharePreview(Self.fileStem(at: .now) + ".json", image: Image(systemName: "doc.text"))
            ) {
                Label("Share backup…", icon: "square.and.arrow.up")
            }
            Button {
                importing = true
            } label: {
                Label("Restore from backup…", icon: "lucide.upload")
            }
            Button {
                confirm = resetConfirm
            } label: {
                Label("Reset progress…", icon: "lucide.rotate-ccw")
            }
        } label: {
            Label("Progress actions", icon: "lucide.ellipsis")
        }
        // The web's bare "…" in Icon Muted, not the app's Bankers' Green tint; no pop-up arrow
        // beside it on the Mac.
        .tint(.iconMuted)
        .menuIndicator(.hidden)
        .help("More")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            // Cancelling picks nothing and changes nothing; the same file can be picked again.
            guard case .success(let urls) = result, let url = urls.first else { return }
            let catalog = content
            Task { @MainActor in
                let ask = await Task.detached { Self.read(url, in: catalog) }.value
                confirm = confirmation(for: ask)
            }
        }
        // A second file panel on the same view stops one of them presenting, so the exporter
        // hangs off its own (invisible) view.
        .background {
            Color.clear
                .fileExporter(
                    isPresented: $exporting,
                    document: backup,
                    contentType: .json,
                    defaultFilename: fileStem
                ) { _ in backup = nil }
        }
        .confirm($confirm)
    }

    /// The backup is written when it's asked for, never on every render.
    private func download() {
        backup = BackupFile(text: progress.backupText())
        fileStem = Self.fileStem(at: .now)
        exporting = true
    }

    private var resetConfirm: Confirm {
        Confirm(
            title: "Reset your progress?",
            message: "This clears your drills, marks, notes, your own questions, study sessions and mock interviews from this device. Download a backup first to keep a copy.",
            action: "Reset",
            role: .destructive
        ) { [progress = self.progress] in
            progress.resetProgress()
        }
    }

    private func confirmation(for ask: Ask) -> Confirm {
        switch ask {
        case .restore(let json, let savedAt):
            let catalog = content
            return Confirm(
                title: "Restore this backup?",
                message: Self.restoreMessage(savedAt: savedAt),
                action: "Restore"
            ) { [progress = self.progress] in
                do {
                    try progress.restoreBackup(json, in: catalog)
                } catch {
                    // Checked when the file was picked, so this only follows a change of catalog.
                    // After this alert has gone, so its dismissal doesn't clear the new one.
                    let failed = Self.failure(error.localizedDescription)
                    Task { @MainActor in confirm = failed }
                }
            }
        case .error(let message):
            return Self.failure(message)
        }
    }

    // MARK: Pure parts (tested)

    /// The web's file name without `.json` (the exporter adds it from the content type):
    /// `wsp-interview-prep-progress-` and the UTC date, as `toISOString().slice(0, 10)`.
    nonisolated static func fileStem(at date: Date) -> String {
        "wsp-interview-prep-progress-" + String(Date.ISO8601FormatStyle().format(date).prefix(10))
    }

    /// Reads a picked file: a backup to confirm, or why it can't be restored.
    nonisolated static func read(_ url: URL, in catalog: Catalog) -> Ask {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let json: String
        do {
            json = String(decoding: try Data(contentsOf: url), as: UTF8.self)
        } catch {
            return .error(message: error.localizedDescription)
        }
        do {
            return .restore(json: json, savedAt: try Progress.readBackup(json, in: catalog).savedAt)
        } catch {
            return .error(message: error.localizedDescription)
        }
    }

    nonisolated static func restoreMessage(savedAt: String?) -> String {
        "It replaces the progress saved on this device" + (savedAt.map { " with the backup from \(dateOf($0))" } ?? "") + "."
    }

    nonisolated static func errorMessage(_ message: String) -> String {
        "\(message) Choose a file saved with Download backup."
    }

    nonisolated static func failure(_ message: String) -> Confirm {
        Confirm(title: "Couldn’t restore", message: errorMessage(message))
    }

    /// The web's `dateOf`: the backup's date, medium style, or "an earlier date" when it isn't one.
    nonisolated static func dateOf(
        _ iso: String,
        locale: Locale = .autoupdatingCurrent,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> String {
        guard let date = parseISO(iso) else { return "an earlier date" }
        return date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, timeZone: timeZone))
    }

    /// What `new Date(iso)` reads from a backup: an ISO 8601 time (fractional seconds or not, `Z` or
    /// an offset) or a bare date (midnight UTC).
    private nonisolated static func parseISO(_ iso: String) -> Date? {
        let options: [ISO8601DateFormatter.Options] = [
            [.withInternetDateTime, .withFractionalSeconds],
            [.withInternetDateTime],
            [.withFullDate],
        ]
        for option in options {
            let parser = ISO8601DateFormatter()
            parser.formatOptions = option
            if let date = parser.date(from: iso) { return date }
        }
        return nil
    }
}

/// The backup's text as a file for `fileExporter` (the iPhone and iPad Files sheet, the Mac save
/// panel), byte for byte what `ProgressStore.backupText()` gives.
struct BackupFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    let text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

/// The backup for the share sheet: written when a destination is picked, never on every render,
/// with the same bytes and file name as Download backup.
struct ProgressBackup: Transferable {
    let store: ProgressStore

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { backup in
            let text = await backup.store.backupText()
            let file = FileManager.default.temporaryDirectory
                .appending(path: ProgressMenu.fileStem(at: .now) + ".json")
            try Data(text.utf8).write(to: file, options: .atomic)
            return SentTransferredFile(file)
        }
    }
}

// MARK: - Confirm (SD-19)

/// The web's `Confirm`: a title, a line, and the action with Cancel beside it, or just OK when
/// there's nothing to confirm. Shown as a system alert, which takes Escape (Cancel) and gives
/// focus back to the control that opened it. Deleting a study set or an own question asks with it.
///
///     @State private var confirm: Confirm?
///     … .confirm($confirm)
///     confirm = Confirm(title: "Delete MY-3?", message: "…", action: "Delete", role: .destructive) { … }
struct Confirm {
    var title: String
    var message: String
    /// The action's label; nil shows OK alone.
    var action: String? = nil
    var role: ButtonRole? = nil
    var onConfirm: @MainActor () -> Void = {}
}

extension View {
    /// Shows `ask` while it's set and clears it when the alert closes.
    func confirm(_ ask: Binding<Confirm?>) -> some View {
        alert(
            ask.wrappedValue?.title ?? "",
            isPresented: Binding(
                get: { ask.wrappedValue != nil },
                set: { if !$0 { ask.wrappedValue = nil } }
            ),
            presenting: ask.wrappedValue
        ) { shown in
            if let action = shown.action {
                Button("Cancel", role: .cancel) {}
                Button(action, role: shown.role) { shown.onConfirm() }
            } else {
                Button("OK") {}
            }
        } message: { shown in
            Text(shown.message)
        }
    }
}

#Preview {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    ProgressMenu()
        .padding()
        .background(.page)
        .environment(\.content, catalog)
        .environment(ProgressStore(fileURL: nil))
}
