import Foundation
import SwiftUI
import Testing
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif
@testable import WSPPrep

/// The Study library (src/components/home/CurriculumSections.tsx) against what the web rendered
/// (Apple/scripts/goldens/curriculum-sections.json, written by curriculum-sections.goldens.tsx): for
/// every topic, Status filter and a set of queries over the bundled curriculum, with sessions in
/// progress and complete, the same lines, other topics, sections, "X of Y complete", icon colors,
/// cards (the session each opens) and status labels, in the same order.
struct CurriculumSectionsTests {
    struct Golden: Decodable {
        struct LessonOut: Decodable, Equatable {
            let id: String
            let title: String
            let status: String?
        }
        struct Block: Decodable, Equatable {
            let kind: String
            var text: String?
            var name: String?
            var id: String?
            var title: String?
            var aside: String?
            var fill: String?
            var lessons: [LessonOut]?
        }
        struct Library: Decodable {
            let progress: String
            let topic: String
            let status: String?
            let blocks: [Block]
        }
        struct Search: Decodable {
            let current: String
            let query: String
            let status: String?
            let blocks: [Block]
        }
        let progress: Progress.State
        let library: [Library]
        let search: [Search]
    }

    private static func hex(_ row: Int) -> String {
        "#" + String(format: "%06x", Curriculum.ICON_FILLS[row % Curriculum.ICON_FILLS.count])
    }

    /// What CurriculumSections shows, as the golden's blocks.
    private static func sections(
        _ curriculum: [CurriculumSection], _ query: String, _ only: SessionStatus.LessonStatus?,
        _ statusOf: (Lesson) -> SessionStatus.LessonStatus
    ) -> [Golden.Block] {
        let shown = CurriculumSections.shown(curriculum, query, only: only, status: statusOf)
        if shown.isEmpty {
            let topic = Utils.trim(query)
            return [Golden.Block(kind: "text", text: topic.isEmpty
                ? "No sessions here match that filter."
                : "No session covers “\(topic)” yet.")]
        }
        return shown.map { match in
            let complete = match.section.lessons.filter { statusOf($0) == .complete }.count
            return Golden.Block(
                kind: "section",
                id: match.section.id,
                title: match.section.title,
                aside: "\(complete) of \(match.section.lessons.count) complete",
                fill: hex(match.row),
                lessons: match.lessons.map {
                    Golden.LessonOut(id: $0.id, title: $0.title, status: StatusIcon.label(statusOf($0)))
                }
            )
        }
    }

    /// What SessionSearchResults shows, as the golden's blocks.
    private static func search(
        _ current: String, _ query: String, _ only: SessionStatus.LessonStatus?, in catalog: Catalog,
        _ statusOf: (Lesson) -> SessionStatus.LessonStatus
    ) -> [Golden.Block] {
        let found = SessionSearchResults.found(current: current, query: query, status: only, in: catalog, statusOf: statusOf)
        if !found.here && found.others.isEmpty { return sections([], query, nil, statusOf) }
        var blocks = found.here
            ? sections(Curriculum.sections(current, in: catalog), query, only, statusOf)
            : [Golden.Block(kind: "text", text: "No matches in \(current).")]
        if !found.others.isEmpty { blocks.append(Golden.Block(kind: "text", text: "Also in other topics")) }
        for topic in found.others {
            blocks.append(Golden.Block(kind: "topic", name: topic))
            blocks += sections(Curriculum.sections(topic, in: catalog), query, only, statusOf)
        }
        return blocks
    }

    private static func status(_ raw: String?) throws -> SessionStatus.LessonStatus? {
        guard let raw else { return nil }
        // A status the golden spells but the app doesn't know fails here, not as "no filter".
        let status = try #require(SessionStatus.LessonStatus(rawValue: raw), "unknown status \(raw)")
        return status
    }

    @Test func libraryAndSearchMatchTheWeb() async throws {
        let catalog = try await ContentStore.shared.content()
        let golden = try MetaOrderGoldens.load(Golden.self, "curriculum-sections")
        let seeded = golden.progress
        let empty = Progress.State()
        func statusOf(_ state: Progress.State) -> (Lesson) -> SessionStatus.LessonStatus {
            { SessionStatus.sessionStatus($0, state, in: catalog) }
        }

        // Both accepted (sections shown) and rejected (empty states) cases are in the fixture.
        let texts = Set((golden.library.map(\.blocks) + golden.search.map(\.blocks)).joined().compactMap(\.text))
        #expect(texts.contains("No sessions here match that filter."))
        #expect(texts.contains("Also in other topics"))
        #expect(texts.contains { $0.hasPrefix("No session covers") })
        #expect(texts.contains { $0.hasPrefix("No matches in") })
        #expect(golden.library.count == catalog.chapters.count * 8)

        for c in golden.library {
            let state = c.progress == "empty" ? empty : seeded
            let got = Self.sections(Curriculum.sections(c.topic, in: catalog), "", try Self.status(c.status), statusOf(state))
            #expect(got == c.blocks, "library \(c.progress) \(c.topic) \(c.status ?? "all")")
        }
        for c in golden.search {
            let got = Self.search(c.current, c.query, try Self.status(c.status), in: catalog, statusOf(seeded))
            #expect(got == c.blocks, "search \(c.current) “\(c.query)” \(c.status ?? "all")")
        }
    }

    @Test func statusLabelsAreTheWebs() {
        #expect(StatusIcon.label(.notStarted) == nil)
        #expect(StatusIcon.label(.inProgress) == "In progress")
        #expect(StatusIcon.label(.complete) == "Complete")
    }

    /// Every icon the bundled lessons name has its own symbol (none falls to the default).
    @Test func everyLessonIconIsMapped() async throws {
        let catalog = try await ContentStore.shared.content()
        let icons = Set(catalog.chapters.flatMap { $0.sections.flatMap { $0.lessons.map(\.icon) } })
        #expect(icons.count > 50)
        for icon in icons where icon != "Notebook" {
            #expect(LessonIcon.symbol(icon).name != LessonIcon.symbol("NotAnIcon").name, "\(icon)")
        }
    }

    /// Every lesson icon, and its `.fill` twin where the card colors one, is an SF Symbol on this
    /// system or one of the web's glyphs in the app's assets: a wrong name draws nothing.
    @Test func everyLessonSymbolExists() async throws {
        let catalog = try await ContentStore.shared.content()
        let icons = Set(catalog.chapters.flatMap { $0.sections.flatMap { $0.lessons.map(\.icon) } })
        for icon in icons {
            let symbol = LessonIcon.symbol(icon)
            for name in symbol.fills ? [symbol.name, symbol.name + ".fill"] : [symbol.name] {
                #expect(Self.symbolExists(name), "\(icon): \(name)")
            }
        }
    }

    private static func symbolExists(_ name: String) -> Bool {
        #if canImport(UIKit)
        Image.isWebGlyph(name) ? UIImage(named: name) != nil : UIImage(systemName: name) != nil
        #else
        Image.isWebGlyph(name)
            ? NSImage(named: name) != nil
            : NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
        #endif
    }
}
