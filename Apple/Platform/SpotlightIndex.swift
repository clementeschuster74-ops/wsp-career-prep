import CoreSpotlight
import OSLog
import UniformTypeIdentifiers

// Spotlight, a native-only system feature (approved by clemente, 2026-10-16): every question in the
// bank can be found from the system search, by its number ("ACC-12"), its wording or another way
// it's asked. A result opens the question, as the link wallstreetprep://questions/ACC-12 does
// (DeepLinks.swift). Only the bundled bank is indexed: the student's own questions, notes and
// progress stay out of the system index. The index is written once per bundled bank and `version`,
// off the main thread, after the content loads; each outcome is logged (subsystem WSPPrep, category
// spotlight), so a launch that indexed, skipped or failed can be told apart from the device log.

enum SpotlightIndex {
    /// Raise when what an item holds changes, so the next launch indexes again.
    private static let version = 2
    private static let domain = "questions"
    private static let stampKey = "spotlightIndex"
    private static let logger = Logger(subsystem: "WSPPrep", category: "spotlight")

    /// What was indexed: this version and the bank's size (the bank's content is fixed).
    static func stamp(questions: Int) -> String { "\(version)-\(questions)" }

    /// Where a Spotlight result for the question numbered `number` opens.
    static func link(for number: String) -> DeepLinks.Location {
        DeepLinks.Location("/questions/\(number)")
    }

    /// Indexes the bank unless this version of it already is.
    static func update(_ content: Catalog) async {
        let current = stamp(questions: content.all.count)
        guard CSSearchableIndex.isIndexingAvailable() else {
            logger.notice("Spotlight indexing isn't available on this device")
            return
        }
        guard StoreFiles.defaults.string(forKey: stampKey) != current else {
            logger.notice("Spotlight already holds bank \(current, privacy: .public)")
            return
        }
        // The wording is the result's title (Spotlight matches and ranks titles first), the number
        // its subtitle and a keyword.
        let items = content.all.map { x in
            let set = CSSearchableItemAttributeSet(contentType: .text)
            set.title = x.q
            set.contentDescription = x.number
            set.keywords = [x.number] + (x.variants ?? [])
            return CSSearchableItem(uniqueIdentifier: x.number, domainIdentifier: domain, attributeSet: set)
        }
        let index = CSSearchableIndex.default()
        do {
            try await index.deleteSearchableItems(withDomainIdentifiers: [domain])
            try await index.indexSearchableItems(items)
            StoreFiles.defaults.set(current, forKey: stampKey)
            logger.notice("Spotlight indexed \(items.count) questions (bank \(current, privacy: .public))")
        } catch {
            // Not stamped, so the next launch tries again.
            logger.error("Spotlight indexing failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
