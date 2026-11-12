import Foundation

/// The Sets tab's ready-made sets, shown while the student has none: their Weak and Starred
/// questions, then each technical topic's always-asked ones, in the role's topic order. Only the
/// bank's questions for the role as All questions lists them (never-asked ones left out), in its
/// own order; a set of fewer than three isn't offered.
enum StudySetStarts {
    struct Start: Hashable, Sendable, Identifiable {
        enum Kind: Hashable, Sendable {
            case weak, starred
            case topic(String)
        }

        let kind: Kind
        let name: String
        let ids: [String]
        var id: String { name }
    }

    static let minimum = 3

    static func starts(_ role: String, _ p: Progress.State, in catalog: Catalog) -> [Start] {
        // All questions' default order: the role's topics, each by number.
        let bank = QuestionOrder.orderQuestions(
            catalog.all.filter { Relevance.tierOf(role, $0, in: catalog) != .other },
            .number, role, p.drills, { catalog.topic(of: $0) }, in: catalog
        )
        func ids(_ keep: (Question) -> Bool) -> [String] { bank.filter(keep).map(\.id) }
        // The Frequency filter's top class, "Always asked".
        let topics = Curriculum.technicalChaptersFor(role, in: catalog).map { topic in
            Start(
                kind: .topic(topic), name: "\(topic): most asked",
                ids: ids { catalog.topic(of: $0) == topic && Relevance.tierOf(role, $0, in: catalog) == .always }
            )
        }
        let all = [
            Start(kind: .weak, name: "Weak", ids: ids { p.tags[$0.id] == .weak }),
            Start(kind: .starred, name: "Starred", ids: ids { p.starred[$0.id] == true }),
        ] + topics
        return all.filter { $0.ids.count >= minimum }
    }
}
