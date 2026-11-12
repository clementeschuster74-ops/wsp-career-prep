import Foundation
import Testing
@testable import WSPPrep

/// The Sets tab's ready-made sets (StudySetStarts) over a small catalog: Valuation and Behavioral
/// matter most for the role, then Accounting, then M&A and LBO.
struct StudySetStartsTests {
    static func catalog() throws -> Catalog {
        func chapter(_ name: String, _ section: String) -> String {
            #"{"name": "\#(name)", "short": "\#(name)", "sections": [{"id": "\#(section)", "title": "", "color": "", "lessons": []}]}"#
        }
        func questions(_ section: String, _ prefix: String, _ ns: [Int]) -> String {
            let xs = ns.map { #"{"id": "\#(section)-\#($0)", "number": "\#(prefix)-\#($0)", "lesson": "", "q": "", "a": "", "difficulty": "easy"}"# }
            return #""\#(section)": [\#(xs.joined(separator: ","))]"#
        }
        let tiers: [String: String] = [
            "ACC-1": "always", "ACC-2": "always", "ACC-3": "always", "ACC-4": "usually",
            "VAL-1": "always", "VAL-2": "always", "VAL-10": "always", "VAL-3": "never",
            "MA-1": "always", "MA-2": "always", "MA-3": "usually",
            "LBO-1": "usually", "LBO-2": "usually", "LBO-3": "usually",
            "BEH-1": "always", "BEH-2": "always", "BEH-3": "always",
        ]
        let json = #"""
        {"roles": ["IB"],
         "chapters": [\#([
             chapter("Accounting", "acc-a"), chapter("Valuation", "val-a"),
             chapter(Curriculum.BEHAVIORAL_CHAPTER, "beh-a"), chapter("M&A", "ma-a"), chapter("LBO / Sponsors", "lbo-a"),
         ].joined(separator: ","))],
         "priorities": {"IB": {"Valuation": "high", "\#(Curriculum.BEHAVIORAL_CHAPTER)": "high", "Accounting": "medium", "M&A": "low", "LBO / Sponsors": "low"}},
         "questions": {\#([
             questions("acc-a", "ACC", [1, 2, 3, 4]), questions("val-a", "VAL", [1, 2, 3, 10]),
             questions("beh-a", "BEH", [1, 2, 3]), questions("ma-a", "MA", [1, 2, 3]), questions("lbo-a", "LBO", [1, 2, 3]),
         ].joined(separator: ","))},
         "tiers": {\#(tiers.map { #""\#($0.key)": {"IB": "\#($0.value)"}"# }.joined(separator: ","))},
         "concepts": {}, "tags": {}, "placement": []}
        """#
        return try Catalog(data: Data(json.utf8))
    }

    @Test func weakAndStarredComeFirstThenTheRolesTechnicalTopicsInItsOrder() throws {
        let catalog = try Self.catalog()
        var p = Progress.State()
        // VAL-3 is never asked for the role, so All questions doesn't list it: it isn't counted.
        for id in ["acc-a-1", "val-a-10", "beh-a-1", "val-a-3"] { p.tags[id] = .weak }
        for id in ["ma-a-3", "acc-a-2", "val-a-1"] { p.starred[id] = true }
        let starts = StudySetStarts.starts("IB", p, in: catalog)
        #expect(starts.map(\.name) == ["Weak", "Starred", "Valuation: most asked", "Accounting: most asked"])
        // The bank's order: the role's topics, each by number (VAL-10 after VAL-2).
        #expect(starts[0].ids == ["val-a-10", "beh-a-1", "acc-a-1"])
        #expect(starts[1].ids == ["val-a-1", "acc-a-2", "ma-a-3"])
        #expect(starts[2].ids == ["val-a-1", "val-a-2", "val-a-10"])
        #expect(starts[3].ids == ["acc-a-1", "acc-a-2", "acc-a-3"])
        #expect(starts[2].kind == .topic("Valuation"))
    }

    @Test func aSetUnderThreeQuestionsOrATopicWithNoAlwaysAskedOneIsLeftOut() throws {
        let catalog = try Self.catalog()
        var p = Progress.State()
        p.tags["acc-a-1"] = .weak
        p.tags["acc-a-2"] = .mastered
        for id in ["acc-a-1", "acc-a-2"] { p.starred[id] = true }
        // M&A has two always-asked questions, LBO none, Behavioral isn't technical.
        #expect(StudySetStarts.starts("IB", p, in: catalog).map(\.name) == ["Valuation: most asked", "Accounting: most asked"])
        // A role the catalog doesn't rate has no always-asked questions at all.
        #expect(StudySetStarts.starts("Other", Progress.State(), in: catalog).isEmpty)
    }
}
