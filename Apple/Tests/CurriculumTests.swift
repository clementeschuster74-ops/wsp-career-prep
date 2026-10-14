import Foundation
import Testing
@testable import WSPPrep

fileprivate let acc = "Accounting", ev = "EV / Equity Value / Capital Structure", val = "Valuation", ma = "M&A"
fileprivate let lbo = "LBO / Sponsors", mod = "Financial Modeling / Excel Logic", cf = "Corporate Finance / Markets"
fileprivate let bt = "Brainteasers", ind = "Industry / Deal Judgment", beh = "Behavioral / Practical Judgment"

/// src/data/curriculum.ts: the roles and icon fills match the web file, the bundle carries the same
/// roles and priorities, and `chaptersFor` gives each role's topic order exactly as the web does
/// (the orders below are the web function's own output).
struct CurriculumTests {
    static func source() throws -> String {
        try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../src/data/curriculum.ts"), encoding: .utf8)
    }

    /// The quoted strings or hex colors inside `export const NAME = [ … ]`.
    static func array(_ ts: String, _ name: String) throws -> [String] {
        let start = try #require(ts.range(of: "export const \(name) = ["))
        let end = try #require(ts[start.upperBound...].range(of: "]"))
        return ts[start.upperBound..<end.lowerBound].matches(of: /'([^']*)'/).map { String($0.1) }
    }

    @Test func rolesMatchTheWebAndTheBundle() async throws {
        let ts = try Self.source()
        let web = try Self.array(ts, "ROLES")
        #expect(Curriculum.ROLES == web)
        #expect(Curriculum.ROLES.first == "Investment Banking")
        #expect(!Curriculum.ROLES.contains("Wealth Management"))
        let catalog = try await ContentStore.shared.content()
        #expect(catalog.roles == Curriculum.ROLES)
    }

    @Test func iconFillsMatchTheWeb() throws {
        let web = try Self.array(Self.source(), "ICON_FILLS").map { try #require(UInt32($0.dropFirst(), radix: 16)) }
        #expect(web == Curriculum.ICON_FILLS)
        #expect(Curriculum.ICON_FILLS.count == 8)
    }

    @Test func lookupsByTopic() async throws {
        let catalog = try await ContentStore.shared.content()
        #expect(Curriculum.short("EV / Equity Value / Capital Structure", in: catalog) == "EV & Cap Structure")
        #expect(Curriculum.short("LBO / Sponsors", in: catalog) == "LBOs")
        #expect(Curriculum.short("Not a topic", in: catalog) == "Not a topic")
        let accounting = try #require(catalog.chapters.first { $0.name == "Accounting" })
        #expect(!accounting.sections.isEmpty)
        #expect(Curriculum.sections("Accounting", in: catalog) == accounting.sections)
        #expect(Curriculum.sections("Not a topic", in: catalog).isEmpty)
    }

    @Test func priorities() async throws {
        let catalog = try await ContentStore.shared.content()
        for role in Curriculum.ROLES {
            #expect(Curriculum.priorityFor(role, "Industry / Deal Judgment", in: catalog) == .varies)
            for chapter in catalog.chapters {
                #expect(Curriculum.priorityFor(role, chapter.name, in: catalog) != nil, "\(role) · \(chapter.name)")
            }
        }
        #expect(Curriculum.priorityFor("Investment Banking", "LBO / Sponsors", in: catalog) == .medium)
        #expect(Curriculum.priorityFor("Sales & Trading", "Brainteasers", in: catalog) == .high)
        #expect(Curriculum.priorityFor("Corporate FP&A", "M&A", in: catalog) == .low)
        #expect(Curriculum.priorityFor("Wealth Management", "Accounting", in: catalog) == nil)
    }

    @Test(arguments: [
        ("Investment Banking", [acc, ev, val, ma, mod, cf, beh, lbo, bt, ind]),
        ("Private Equity", [acc, ev, val, lbo, mod, cf, beh, ma, bt, ind]),
        ("Restructuring", [acc, ev, val, mod, cf, beh, ma, lbo, bt, ind]),
        ("Hedge Fund / Equity Research", [acc, ev, val, cf, beh, ma, mod, bt, lbo, ind]),
        ("Corporate FP&A", [acc, mod, beh, ev, val, ma, lbo, cf, bt, ind]),
        ("Sales & Trading", [cf, bt, beh, acc, ev, val, ma, lbo, mod, ind]),
    ])
    func chaptersFor(role: String, order: [String]) async throws {
        let catalog = try await ContentStore.shared.content()
        #expect(Curriculum.chaptersFor(role, in: catalog) == order)
    }
}
