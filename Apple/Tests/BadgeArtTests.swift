import Foundation
import SwiftUI
import Testing
@testable import WSPPrep

/// BadgeArt matches src/components/home/BadgeEmblem.tsx for every badge of every role, earned and
/// not: its outline, the frame's metal, the sparkles, its icon, the icon's size and place. The web
/// rendered the goldens (Apple/scripts/goldens/badge-art.goldens.tsx), so a new badge or a changed
/// mapping in the TSX shows up here.
struct BadgeArtTests {
    struct Row: Decodable {
        let id: String
        let kind: String
        let earned: Bool
        let outline: String
        let strokeWidth: String
        let frame: [[String]]
        let sparkles: [[String]]
        let ribbon: Bool
        let icon: String
        let iconSize: String
        let iconWeight: String
        let iconTop: String
    }

    static func rows() throws -> [Row] {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../scripts/goldens/badge-art.json").standardized
        return try JSONDecoder().decode([Row].self, from: Data(contentsOf: url))
    }

    static func hex(_ color: Color) -> String {
        let c = color.resolve(in: EnvironmentValues())
        return String(format: "#%02x%02x%02x", Int((c.red * 255).rounded()), Int((c.green * 255).rounded()), Int((c.blue * 255).rounded()))
    }

    /// An SVG path of the commands BadgeEmblem uses: M, L, Q, A and Z.
    enum Step: Equatable {
        case move(Double, Double), line(Double, Double), quad(Double, Double, Double, Double), arc(Double), close
    }

    static func parse(_ d: String) -> [Step] {
        let tokens = d.matches(of: /[MLQAZ]|-?[\d.]+/).map { String($0.output) }
        var steps: [Step] = []
        var i = 0
        func number(_ k: Int) -> Double { Double(tokens[i + k])! }
        while i < tokens.count {
            switch tokens[i] {
            case "M": steps.append(.move(Double(tokens[i + 1])!, Double(tokens[i + 2])!)); i += 3
            case "L": steps.append(.line(Double(tokens[i + 1])!, Double(tokens[i + 2])!)); i += 3
            case "Q": steps.append(.quad(Double(tokens[i + 1])!, Double(tokens[i + 2])!, Double(tokens[i + 3])!, Double(tokens[i + 4])!)); i += 5
            case "A": steps.append(.arc(Double(tokens[i + 1])!)); i += 8
            default: steps.append(.close); i += 1
            }
        }
        return steps
    }

    static func steps(_ path: Path) -> [Step] {
        var out: [Step] = []
        path.forEach {
            switch $0 {
            case .move(let p): out.append(.move(p.x, p.y))
            case .line(let p): out.append(.line(p.x, p.y))
            case .quadCurve(let p, let c): out.append(.quad(c.x, c.y, p.x, p.y))
            case .curve, .closeSubpath: out.append(.close)
            }
        }
        return out
    }

    @Test func outlinesMatchTheWebForEveryKind() throws {
        var seen = Set<BadgeArt.Kind>()
        for row in try Self.rows() {
            let kind = try #require(BadgeArt.Kind(rawValue: row.kind))
            let outline = BadgeArt.outline(BadgeArt.shape(of: kind))
            let web = Self.parse(row.outline)
            if case .arc(let r)? = web.dropFirst().first, case .move(let x, let y)? = web.first {
                // A coin or a medal: a circle starting at its top
                #expect(outline.boundingRect.isApproximately(CGRect(x: x - r, y: y, width: 2 * r, height: 2 * r)), "\(row.id)")
            } else {
                let mine = Self.steps(outline)
                // The web closes with a Z after its last line; so do the shapes here.
                #expect(mine.count == web.count, "\(row.id)")
                for (a, b) in zip(mine, web) { #expect(a.isApproximately(b), "\(row.id): \(a) vs \(b)") }
            }
            #expect(row.strokeWidth == (row.earned ? "7" : "4"))
            seen.insert(kind)
        }
        #expect(seen == Set(BadgeArt.Kind.allCases))
    }

    @Test func iconsFollowByIDThenByKind() throws {
        for row in try Self.rows() {
            let kind = try #require(BadgeArt.Kind(rawValue: row.kind))
            #expect(BadgeArt.icon(id: row.id, kind: kind) == row.icon, "\(row.id)")
            #expect(row.iconWeight == (row.earned ? "fill" : "regular"))
        }
    }

    @Test func everyIconHasItsSymbols() throws {
        let sets = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../App/Assets.xcassets/Phosphor").standardized
        for icon in Set(try Self.rows().map(\.icon)) {
            for earned in [true, false] {
                let name = BadgeArt.symbol(icon, earned: earned)
                #expect(FileManager.default.fileExists(atPath: sets.appending(path: "\(name).symbolset").path), "\(name)")
            }
        }
        #expect(BadgeArt.symbol("ChatCircleDots", earned: true) == "phosphor.chat-circle-dots.solid")
        #expect(BadgeArt.symbol("Fire", earned: false) == "phosphor.fire")
    }

    @Test func metalFrameSparklesAndIconPlaceMatchTheWeb() throws {
        for row in try Self.rows() where row.earned {
            let kind = try #require(BadgeArt.Kind(rawValue: row.kind))
            let shape = BadgeArt.shape(of: kind)
            let metal = BadgeArt.metal(id: row.id, kind: kind)
            let stops = BadgeArt.frame(metal).stops
            #expect(stops.map { Double($0.location) } == row.frame.map { Double($0[0])! }, "\(row.id)")
            #expect(stops.map { Self.hex($0.color) } == row.frame.map { $0[1] }, "\(row.id)")
            let sparkles = BadgeArt.sparkles(centerY: BadgeArt.centerY(shape), metal: metal)
            #expect(sparkles.map { Self.hex($0.color) } == row.sparkles.map { $0[0] }, "\(row.id)")
            #expect(sparkles.map { String($0.opacity) } == row.sparkles.map { String(Double($0[1])!) }, "\(row.id)")
            #expect((shape == .medal) == row.ribbon)
            #expect(Double(row.iconSize) == Double(BadgeArt.box.width * BadgeArt.iconScale(shape)), "\(row.id)")
            #expect(row.iconTop.hasPrefix("top:"))
            let top = Double(row.iconTop.dropFirst(4).prefix { $0 != "%" })!
            #expect(abs(top - Double(BadgeArt.centerY(shape) / BadgeArt.box.height * 100)) < 0.001, "\(row.id)")
        }
    }
}

private extension CGRect {
    func isApproximately(_ o: CGRect) -> Bool {
        abs(minX - o.minX) < 1e-6 && abs(minY - o.minY) < 1e-6 && abs(width - o.width) < 1e-6 && abs(height - o.height) < 1e-6
    }
}

private extension BadgeArtTests.Step {
    func isApproximately(_ o: Self) -> Bool {
        func close(_ a: [Double], _ b: [Double]) -> Bool { zip(a, b).allSatisfy { abs($0 - $1) < 1e-3 } }
        switch (self, o) {
        case let (.move(a, b), .move(c, d)), let (.line(a, b), .line(c, d)): return close([a, b], [c, d])
        case let (.quad(a, b, c, d), .quad(e, f, g, h)): return close([a, b, c, d], [e, f, g, h])
        case (.close, .close): return true
        default: return false
        }
    }
}
