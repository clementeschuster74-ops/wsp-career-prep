import SwiftUI

/// src/data/curriculum.ts. The topics (`CHAPTERS`), their short labels (`CHAPTER_SHORT`), sections
/// (`CURRICULA`) and the role × topic priority table are bundled content, read from `Catalog`
/// (`catalog.chapters`, `Chapter.short`, `Chapter.sections`, `catalog.priorities`); this adds the
/// lookups and the constants the app needs before content loads.
enum Curriculum {
    /// curriculum.ts `ROLES`: the roles a student can prepare for, Investment Banking first (the
    /// default). The same list as `catalog.roles` (CurriculumTests pins both to the web file), kept
    /// here so the role store can validate a saved role before the catalog has loaded.
    static let ROLES = [
        "Investment Banking",
        "Private Equity",
        "Restructuring",
        "Hedge Fund / Equity Research",
        "Corporate FP&A",
        "Sales & Trading",
    ]

    /// curriculum.ts `ICON_FILLS`: a session card's icon fill by row (section position), the same in
    /// every chapter and in both themes (DESIGN.md's one exception to twin tokens). Outlines stay ink.
    static let ICON_FILLS: [UInt32] = [
        0x87d9ff, // light blue
        0x73ffab, // mint
        0xc79fff, // violet
        0xff9f9f, // salmon
        0x9fbdff, // periwinkle
        0xffc288, // peach
        0xb6c7dc, // blue-grey
        0xf5a3c7, // pink
    ]

    /// `ICON_FILLS[row % ICON_FILLS.length]` as a color.
    static func iconFill(row: Int) -> Color {
        let rgb = ICON_FILLS[row % ICON_FILLS.count]
        return Color(red: Double(rgb >> 16 & 0xff) / 255, green: Double(rgb >> 8 & 0xff) / 255, blue: Double(rgb & 0xff) / 255)
    }

    /// `CHAPTER_SHORT[topic] ?? topic`: the topic's short label (filter buttons, chips, "Modeling 3").
    static func short(_ topic: String, in catalog: Catalog) -> String {
        catalog.chapters.first { $0.name == topic }?.short ?? topic
    }

    /// `CURRICULA[topic]`: the topic's sections, empty for a name that isn't a topic.
    static func sections(_ topic: String, in catalog: Catalog) -> [CurriculumSection] {
        catalog.chapters.first { $0.name == topic }?.sections ?? []
    }

    /// curriculum.ts `priorityFor`: how much a topic matters for a role. Industry / Deal Judgment is
    /// `.varies` for every role (it depends on the group); nil only for a role or topic the bundle
    /// doesn't have.
    static func priorityFor(_ role: String, _ chapter: String, in catalog: Catalog) -> Priority? {
        catalog.priorities[role]?[chapter]
    }

    /// curriculum.ts `chaptersFor`: topics in order of how much they matter for the role (high,
    /// medium, low, varies; core first), otherwise in their usual order.
    static func chaptersFor(_ role: String, in catalog: Catalog) -> [String] {
        func rank(_ topic: String) -> Int {
            switch priorityFor(role, topic, in: catalog) {
            case .high, nil: 0
            case .medium: 1
            case .low: 2
            case .varies: 3
            }
        }
        return catalog.chapters.map(\.name).stableSorted { rank($0) < rank($1) }
    }

    /// curriculum.ts `BEHAVIORAL_CHAPTER`: its questions count toward the Behavioral milestones, so
    /// Technical readiness is measured on the other topics.
    static let BEHAVIORAL_CHAPTER = "Behavioral / Practical Judgment"

    /// curriculum.ts `technicalChaptersFor`: `chaptersFor` without the behavioral topic.
    static func technicalChaptersFor(_ role: String, in catalog: Catalog) -> [String] {
        chaptersFor(role, in: catalog).filter { $0 != BEHAVIORAL_CHAPTER }
    }
}
