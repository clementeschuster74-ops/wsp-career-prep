import Foundation

/// Decodes the bundled content once, off the main thread, and hands the same instance to everyone.
actor ContentStore {
    static let shared = ContentStore()

    private var loaded: Catalog?

    func content() throws -> Catalog {
        if let loaded { return loaded }
        guard let url = Bundle.main.url(forResource: "content", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let content = try Catalog(contentsOf: url)
        loaded = content
        return content
    }
}
