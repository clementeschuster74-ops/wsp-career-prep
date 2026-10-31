import Foundation
import Observation
import UniformTypeIdentifiers

/// Hands a request to the Chat (the AI Coach's Ask mode) from elsewhere in the app: the AI Coach
/// start screen, a question page or the sidebar (src/lib/coachBridge.ts). The Chat takes it once it
/// is showing, so each request is delivered exactly once and never resent (C-38). Memory only, and
/// one per window, like `Router`: RootView owns it as `@State` (`CoachBridge(router:chats:)` with the
/// window's router) and injects it; views read it with `@Environment(CoachBridge.self)`. Pins don't
/// wait for the Chat: natively `ChatStore` holds the chats, so a pin is saved at once.
///
/// The web's window globals for the Coach frame (`wspCoachContext`, `wspWaveform`, `wspLiveVoice`,
/// `wspOrb`) have no counterpart: the native Chat is in-process and calls `CoachContext`, the
/// waveform and the orb directly, and live voice is deferred.
@MainActor @Observable final class CoachBridge {
    /// The web's Ask path, for links and deep links; in the app it is `Route.chat`.
    nonisolated static let ASK_PATH = "/ask"

    /// What the Chat is asked to do.
    enum CoachRequest: Hashable, Sendable {
        /// Start a new chat with this message and its files.
        case ask(text: String, files: [CoachFile] = [])
        /// A chat about one bank question.
        case question(id: String, answerShown: Bool)
        /// One of the Chat's own conversations (the sidebar's).
        case thread(id: String)
        /// A new chat by voice, as ChatGPT's voice button on its empty chat: what is said becomes
        /// the chat's messages, so the conversation stays once voice ends.
        case voice
    }

    /// A file sent with an Ask message, staged as the Chat's composer stages them: .txt, .md, .csv
    /// or .json, up to 12 KB each and three at a time, read as text. The Chat wraps them and the
    /// message into one request of at most 8,000 characters; `WRAPPER` rounds up its fixed text.
    struct CoachFile: Codable, Hashable, Sendable {
        var name: String
        var type: String
        var size: Int
        var content: String
    }

    /// The files with the picked ones added, or why they can't be (shown on the composer's status
    /// line until the student edits, C-12).
    enum Staged: Hashable, Sendable {
        case files([CoachFile])
        case notice(String)
    }

    /// For `.fileImporter(allowedContentTypes:)` and drops: the web's
    /// `.txt,.md,.csv,.json,text/plain,text/markdown,text/csv,application/json`.
    /// Markdown is looked up by extension: the system's declared type when it has one.
    nonisolated static let COACH_FILE_ACCEPT: [UTType] =
        [.plainText, .commaSeparatedText, .json] + [UTType(filenameExtension: "md")].compactMap { $0 }

    nonisolated static let MAX_FILES = 3
    private nonisolated static let MAX_FILE_BYTES = 12 * 1024
    private nonisolated static let WRAPPER = 200
    nonisolated static let TOO_LARGE =
        "Attached text is too large for one Coach request. Remove a file or shorten your message."
    nonisolated static let TOO_MANY = "Attach up to \(MAX_FILES) files at a time."
    private nonisolated static let UNSUPPORTED =
        "Supported files are .txt, .md, .csv, and .json up to 12 KB each."
    private nonisolated static let UNREADABLE =
        "Could not read the selected files. Try selecting them again."

    /// Whether `text` and `files` together exceed one request, measured as the web measures it:
    /// the files' JSON plus the trimmed message, in UTF-16 code units.
    nonisolated static func tooLarge(_ text: String, _ files: [CoachFile]) -> Bool {
        !files.isEmpty
            && jsonLength(files) + text.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count
                + WRAPPER > 8000
    }

    /// The files with `picked` added (URLs from `.fileImporter` or a drop), or why they can't be.
    /// Reads off the main actor; security-scoped URLs are opened for the read.
    @concurrent nonisolated static func addCoachFiles(
        _ files: [CoachFile], picked: [URL], text: String
    ) async -> Staged {
        if files.count + picked.count > MAX_FILES { return .notice(TOO_MANY) }
        // Every name and every known size is checked before anything is read, as the web does.
        let sizes = picked.map { url in
            scoped(url) { try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize }
        }
        if picked.contains(where: { !accepted($0.lastPathComponent) })
            || sizes.contains(where: { ($0 ?? 0) > MAX_FILE_BYTES })
        {
            return .notice(UNSUPPORTED)
        }
        var added: [CoachFile] = []
        for url in picked {
            guard let data = scoped(url, { try? Data(contentsOf: url) }) else {
                return .notice(UNREADABLE)
            }
            if data.count > MAX_FILE_BYTES { return .notice(UNSUPPORTED) }
            // File.text() decodes UTF-8 with replacement characters and drops a byte order mark.
            let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
            let bytes = data.starts(with: bom) ? data.dropFirst(bom.count) : data
            added.append(CoachFile(
                name: clipped(url.lastPathComponent, 120),
                type: UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "text/plain",
                size: data.count,
                content: String(decoding: bytes, as: UTF8.self)))
        }
        let next = files + added
        return tooLarge(text, next) ? .notice(TOO_LARGE) : .files(next)
    }

    /// The request waiting for the Chat. The Chat takes it while it is the screen showing: when it
    /// appears or becomes active, and on `.onChange(of:)` (the web's `wsp-coach-request` event). A
    /// Chat kept alive in a hidden tab leaves it for when it shows.
    private(set) var pending: CoachRequest?

    private let router: Router
    private let chats: ChatStore

    init(router: Router, chats: ChatStore) {
        self.router = router
        self.chats = chats
    }

    /// Where the Chat was opened from, for its way back: Ask Coach on a question leaves the
    /// question's tab, so the Chat leads with a Back to it until the student leaves the AI Coach
    /// (owner, 2026-10-31: "you can't get out").
    struct ReturnPoint: Equatable {
        let page: Page
        /// The Back button's words: the question's number.
        let title: String
    }

    var returnPoint: ReturnPoint?

    /// Opens the Chat with `request`. When the Chat is already the AI Coach's top screen it only
    /// selects AI Coach, so the open Chat takes the request instead of a second one being pushed.
    func openCoach(_ request: CoachRequest? = nil, returningTo point: ReturnPoint? = nil) {
        pending = request
        returnPoint = point
        if case .chat = router.paths[.coach]?.last {
            router.page = .coach
        } else {
            router.open(.chat)
        }
    }

    /// Pins or unpins a chat without leaving the screen. The web hands this to the Coach frame,
    /// loaded in the background if need be; natively the chats are in `ChatStore`, so it is saved
    /// now, once, and every list showing the chat follows.
    func pinCoachChat(_ id: String, _ pinned: Bool) {
        chats.update(id) { $0.pinned = pinned }
    }

    /// The pending request; taking it clears it, so it is delivered once. (The web's `kinds` filter
    /// only let a hidden Coach take pins, which natively never wait here.)
    func takeCoachRequest() -> CoachRequest? {
        defer { pending = nil }
        return pending
    }

    // MARK: Helpers

    private nonisolated static func accepted(_ name: String) -> Bool {
        name.range(of: #"\.(txt|md|csv|json)$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private nonisolated static func scoped<T>(_ url: URL, _ body: () -> T) -> T {
        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }
        return body()
    }

    /// The web's `name.slice(0, 120)`: at most `limit` UTF-16 code units, never half a character.
    private nonisolated static func clipped(_ text: String, _ limit: Int) -> String {
        var out = String.UnicodeScalarView()
        var units = 0
        for scalar in text.unicodeScalars {
            units += scalar.utf16.count
            if units > limit { break }
            out.append(scalar)
        }
        return String(out)
    }

    /// `JSON.stringify(files).length`: the same text whatever the key order, counted in UTF-16.
    private nonisolated static func jsonLength(_ files: [CoachFile]) -> Int {
        // `{"name":` `,"type":` `,"size":` `,"content":` `}` is 36 units around the four values.
        let objects: [Int] = files.map { (file: CoachFile) -> Int in
            let values: [Int] = [
                jsonLength(file.name), jsonLength(file.type), String(file.size).utf16.count,
                jsonLength(file.content),
            ]
            return 36 + values.reduce(0, +)
        }
        return 2 + objects.reduce(0, +) + max(files.count - 1, 0)
    }

    private nonisolated static func jsonLength(_ text: String) -> Int {
        2 + text.utf16.reduce(0) { (total: Int, unit: UInt16) -> Int in
            switch unit {
            case 0x22, 0x5C, 0x08, 0x09, 0x0A, 0x0C, 0x0D: total + 2
            case ..<0x20: total + 6
            default: total + 1
            }
        }
    }
}
