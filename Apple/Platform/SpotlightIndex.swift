import CoreSpotlight
import UniformTypeIdentifiers

// Spotlight, a native-only system feature (approved by clemente, 2026-10-16): every question in the
// bank can be found from the system search, by its number ("ACC-12"), its wording or another way
// it's asked. A result opens the question, as the link wallstreetprep://questions/ACC-12 does
// (DeepLinks.swift). Only the bundled bank is indexed: the student's own questions, notes and
// progress stay out of the system index. The index is written once per bundled bank and `version`,
// off the main thread, after the content loads.

enum SpotlightIndex {
    /// Raise when what an item holds changes, so the next launch indexes again.
    private static let version = 1
    private static let domain = "questions"
    private static let stampKey = "spotlightIndex"

    /// What was indexed: this version and the bank's size (the bank's content is fixed).
    static func stamp(questions: Int) -> String { "\(version)-\(questions)" }

    /// Where a Spotlight result for the question numbered `number` opens.
    static func link(for number: String) -> DeepLinks.Location {
        DeepLinks.Location("/questions/\(number)")
    }

    /// Indexes the bank unless this version of it already is.
    static func update(_ content: Catalog) async {
        let current = stamp(questions: content.all.count)
        guard CSSearchableIndex.isIndexingAvailable(), StoreFiles.defaults.string(forKey: stampKey) != current
        else { return }
        let items = content.all.map { x in
            let set = CSSearchableItemAttributeSet(contentType: .text)
            set.title = x.number
            set.contentDescription = x.q
            set.keywords = [x.number] + (x.variants ?? [])
            return CSSearchableItem(uniqueIdentifier: x.number, domainIdentifier: domain, attributeSet: set)
        }
        let index = CSSearchableIndex.default()
        do {
            try await index.deleteSearchableItems(withDomainIdentifiers: [domain])
            try await index.indexSearchableItems(items)
            StoreFiles.defaults.set(current, forKey: stampKey)
        } catch {
            // Not stamped, so the next launch tries again.
        }
    }
}
