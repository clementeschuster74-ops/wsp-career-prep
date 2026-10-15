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
/// iPhone layout (compared with the web at 375 px): nothing moved. ReportCardView puts "…" beside
/// the full-width role select at the top of the page, as the web does. Its three items are a native menu (the web's
/// ActionMenu, same labels and icons); the confirms are system alerts with the web's copy (Cancel
/// and the action, or OK); Download backup opens the Files sheet, Restore the file picker. iPad and
/// Mac keep it at the top right of the page beside the role, as at Laptop L (the Mac's save panel
/// and open panel in place of the browser's download and file input).
struct ProgressMenu: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(\.content) private var content

    @State private var confirm: Confirm?
    @State private var importing = false
    @State private var exporting = false
    @State private var backup: BackupFile?
    @State private var fileStem = ""
    @State private var hovering = false

    /// What the menu asks after a file is picked (the web's `Ask`, less Reset, which needs no file).
    enum Ask: Hashable, Sendable {
        case restore(json: String, savedAt: String?)
        case error(message: String)
    }

    var body: some View {
        Menu {
            Button("Download backup", systemImage: "square.and.arrow.down", action: download)
            Button("Restore from backup…", systemImage: "square.and.arrow.up") { importing = true }
            Button("Reset progress…", systemImage: "arrow.counterclockwise") { confirm = resetConfirm }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(hovering ? Color.inkStrong : Color.iconMuted)
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { hovering = $0 }
        .help("More")
        .accessibilityLabel("Progress actions")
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
    /// The cancel button's label, when the web's isn't "Cancel" (Paper LBO's "Keep working").
    var cancel = "Cancel"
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
                Button(shown.cancel, role: .cancel) {}
                Button(action, role: shown.role) { shown.onConfirm() }
            } else {
                Button("OK") {}
            }
        } message: { shown in
            // A confirmation that is only its question (Paper LBO's) has no message line.
            if !shown.message.isEmpty { Text(shown.message) }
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
