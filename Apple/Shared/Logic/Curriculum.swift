import Foundation

/// Topic order for a role (src/data/curriculum.ts). The topics, sections and priorities themselves
/// are `Catalog`'s.
enum Curriculum {
    /// curriculum.ts `chaptersFor`: topics in order of how much they matter for the role (high,
    /// medium, low, varies; core first), otherwise in their usual order.
    static func chaptersFor(_ role: String, in catalog: Catalog) -> [String] {
        func rank(_ topic: String) -> Int {
            switch catalog.priorities[role]?[topic] {
            case .high, nil: 0
            case .medium: 1
            case .low: 2
            case .varies: 3
            }
        }
        return catalog.chapters.map(\.name).stableSorted { rank($0) < rank($1) }
    }
}
