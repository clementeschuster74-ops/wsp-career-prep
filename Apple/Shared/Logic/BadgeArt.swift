import SwiftUI

/// What a badge's emblem draws (src/components/home/BadgeEmblem.tsx): the outline for its kind, the
/// metal of its frame for its tier, its icon, and the artwork's colors. All in the web's 100 × 112
/// design box. The colors are artwork, not themed chrome, so they are literals here, the one place.
enum BadgeArt {
    /// `BadgeKind` in src/data/badges.ts.
    enum Kind: String, CaseIterable, Sendable {
        case first, level, category, nailed, learning, streak, mock, game
    }

    enum Shape: CaseIterable, Sendable {
        case hexagon, shield, coin, diamond, burst, medal
    }

    enum Metal: CaseIterable, Sendable {
        case bronze, silver, gold
    }

    static let box = CGSize(width: 100, height: 112)

    // MARK: - Shape

    /// A hexagon for firsts and games, a shield for Report Card levels, a coin for Nailed counts, a
    /// diamond for streaks, a star burst for mastering a category, a ribboned medal for interviews
    /// and learning.
    static func shape(of kind: Kind) -> Shape {
        switch kind {
        case .first, .game: .hexagon
        case .level: .shield
        case .nailed: .coin
        case .streak: .diamond
        case .category: .burst
        case .mock, .learning: .medal
        }
    }

    /// Where the icon sits (the medal hangs lower, under its ribbon).
    static func centerY(_ shape: Shape) -> CGFloat {
        switch shape {
        case .shield: 54
        case .medal: 64
        default: 56
        }
    }

    /// The icon's size as a share of the box width.
    static func iconScale(_ shape: Shape) -> CGFloat {
        shape == .medal || shape == .burst ? 0.36 : 0.42
    }

    /// The outline, as `OUTLINE` in BadgeEmblem.tsx draws it.
    static func outline(_ shape: Shape) -> Path {
        var p = Path()
        switch shape {
        case .hexagon:
            polygon(&p, [(50, 5), (91, 28), (91, 84), (50, 107), (9, 84), (9, 28)])
        case .shield:
            p.move(to: CGPoint(x: 50, y: 5))
            p.addLine(to: CGPoint(x: 89, y: 17))
            p.addLine(to: CGPoint(x: 89, y: 55))
            p.addQuadCurve(to: CGPoint(x: 50, y: 107), control: CGPoint(x: 89, y: 91))
            p.addQuadCurve(to: CGPoint(x: 11, y: 55), control: CGPoint(x: 11, y: 91))
            p.addLine(to: CGPoint(x: 11, y: 17))
            p.closeSubpath()
        case .coin:
            p.addEllipse(in: CGRect(x: 2, y: 8, width: 96, height: 96))
        case .diamond:
            polygon(&p, [(50, 5), (95, 56), (50, 107), (5, 56)])
        case .burst:
            // 16 points, alternately at radius 50 and 40, to a tenth as the web writes them.
            let tenth = { (v: Double) in (v * 10).rounded() / 10 }
            let points = (0..<16).map { i -> (Double, Double) in
                let a = Double.pi * 2 * Double(i) / 16 - Double.pi / 2
                let r: Double = i % 2 == 1 ? 40 : 50
                return (tenth(50 + r * cos(a)), tenth(56 + r * sin(a)))
            }
            polygon(&p, points)
        case .medal:
            p.addEllipse(in: CGRect(x: 8, y: 22, width: 84, height: 84))
        }
        return p
    }

    private static func polygon(_ p: inout Path, _ points: [(Double, Double)]) {
        p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        p.closeSubpath()
    }

    /// The medal's two ribbon tails, behind it.
    static let ribbon: Path = {
        var p = Path()
        p.addLines([CGPoint(x: 34, y: 0), CGPoint(x: 48, y: 0), CGPoint(x: 56, y: 26), CGPoint(x: 44, y: 30)])
        p.closeSubpath()
        p.addLines([CGPoint(x: 66, y: 0), CGPoint(x: 52, y: 0), CGPoint(x: 44, y: 26), CGPoint(x: 56, y: 30)])
        p.closeSubpath()
        return p
    }()

    /// A four-pointed sparkle centered on (x, y).
    static func sparkle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
        let k = r * 0.18
        var p = Path()
        p.move(to: CGPoint(x: x, y: y - r))
        p.addQuadCurve(to: CGPoint(x: x + r, y: y), control: CGPoint(x: x + k, y: y - k))
        p.addQuadCurve(to: CGPoint(x: x, y: y + r), control: CGPoint(x: x + k, y: y + k))
        p.addQuadCurve(to: CGPoint(x: x - r, y: y), control: CGPoint(x: x - k, y: y + k))
        p.addQuadCurve(to: CGPoint(x: x, y: y - r), control: CGPoint(x: x - k, y: y - k))
        p.closeSubpath()
        return p
    }

    /// The sparkles around the icon: silver-white ones for every
    /// emblem, two more gold ones for the gold metal.
    static func sparkles(centerY cy: CGFloat, metal: Metal) -> [(path: Path, color: Color, opacity: Double)] {
        var out = [
            (sparkle(30, cy - 24, 5), spark, 1.0),
            (sparkle(72, cy + 18, 3.5), spark, 0.8),
            (sparkle(70, cy - 26, 2.5), spark, 0.6),
        ]
        if metal == .gold {
            out += [(sparkle(27, cy + 20, 3), goldSpark, 0.9), (sparkle(50, cy - 34, 2.5), goldSpark, 0.8)]
        }
        return out.map { (path: $0.0, color: $0.1, opacity: $0.2) }
    }

    // MARK: - Metal

    /// Bronze for the first rungs (Nailed 10, a 3-day streak, a role's Technical 50%, the first
    /// game), gold for the hardest (Nailed 150, a 14-day streak, a role's Ready, Superday, a
    /// flawless mock, category mastery), silver for the rest.
    static func metal(id: String, kind: Kind) -> Metal {
        if ["nailed-10", "streak-3", "technical-half-", "first-game"].contains(where: id.hasPrefix) { return .bronze }
        if ["nailed-150", "streak-14", "ready-", "superday", "flawless-mock"].contains(where: id.hasPrefix) || kind == .category {
            return .gold
        }
        return .silver
    }

    // MARK: - Icon

    /// A badge's own Phosphor icon where it has one (matched in this order), else its kind's.
    private static let byID: [(match: Match, icon: String)] = [
        (.exactly("first-drill"), "ChatCircleDots"),
        (.exactly("first-nailed"), "SealCheck"),
        (.exactly("first-study"), "Brain"),
        (.exactly("first-mock"), "MicrophoneStage"),
        (.starting("technical-half-"), "Barbell"),
        (.starting("technical-ready-"), "Lightning"),
        (.starting("ready-"), "LockKey"),
        (.exactly("nailed-10"), "Star"),
        (.exactly("nailed-50"), "Rocket"),
        (.exactly("nailed-150"), "Diamond"),
        (.exactly("comeback"), "ArrowsClockwise"),
        (.exactly("superday"), "Trophy"),
        (.exactly("flawless-mock"), "Diamond"),
        (.exactly("first-game"), "PuzzlePiece"),
        (.exactly("perfect-puzzle"), "Sparkle"),
        (.exactly("daily-puzzler"), "CalendarCheck"),
        (.exactly("games-25"), "GameController"),
        // A category's own icon, as on its Question Drills tile.
        (.exactly("category-accounting"), "Calculator"),
        (.starting("category-ev-"), "Scales"),
        (.exactly("category-valuation"), "ChartLineUp"),
        (.exactly("category-m-a"), "Handshake"),
        (.starting("category-lbo-"), "Bank"),
        (.starting("category-financial-"), "Table"),
        (.starting("category-corporate-"), "ChartLine"),
        (.exactly("category-brainteasers"), "PuzzlePiece"),
        (.starting("category-industry-"), "Factory"),
        (.starting("category-behavioral-"), "UserCircle"),
    ]

    /// The web's `^id$` and `^prefix` patterns.
    private enum Match: Sendable {
        case exactly(String), starting(String)

        func matches(_ id: String) -> Bool {
            switch self {
            case .exactly(let s): id == s
            case .starting(let s): id.hasPrefix(s)
            }
        }
    }

    private static func kindIcon(_ kind: Kind) -> String {
        switch kind {
        case .first: "Star"
        case .level: "LockKey"
        case .category: "Crown"
        case .nailed: "SealCheck"
        case .learning: "Brain"
        case .streak: "Fire"
        case .mock: "Trophy"
        case .game: "PuzzlePiece"
        }
    }

    /// The Phosphor icon's name (`ChatCircleDots`).
    static func icon(id: String, kind: Kind) -> String {
        byID.first { $0.match.matches(id) }?.icon ?? kindIcon(kind)
    }

    /// The icon's custom symbol (make-symbols.py): the solid Fill weight when earned, the regular
    /// outline when not.
    static func symbol(_ icon: String, earned: Bool) -> String {
        let kebab = icon.enumerated().map { $0 > 0 && $1.isUppercase ? "-\($1.lowercased())" : $1.lowercased() }.joined()
        return "phosphor.\(kebab)" + (earned ? ".solid" : "")
    }

    // MARK: - Colors

    private static func rgb(_ hex: UInt32) -> Color {
        Color(.sRGB, red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255, blue: Double(hex & 0xff) / 255)
    }

    /// The frame's four gradient stops, at 0, .35, .6 and 1.
    static func frame(_ metal: Metal) -> Gradient {
        let hex: [UInt32] = switch metal {
        case .bronze: [0xf6d2ae, 0xb8743f, 0xf2c08f, 0x8a4c22]
        case .silver: [0xf4f6f8, 0xa9b2bb, 0xeef1f4, 0x8a949e]
        case .gold: [0xfff4bf, 0xd8a420, 0xffe78a, 0xa77905]
        }
        return Gradient(stops: zip(hex, [0.0, 0.35, 0.6, 1.0]).map { .init(color: rgb($0), location: $1) })
    }

    /// The emblem's dark inside, top to bottom.
    static let fill = Gradient(colors: [rgb(0x163a55), rgb(0x0c1e2c)])
    /// The icon: the theme blue at the bottom left to lime at the top right.
    static let iconGradient = Gradient(colors: [rgb(0x0b8ecc), rgb(0x72ffab)])
    static let ribbonColor = rgb(0x0b8ecc)
    static let spark = rgb(0xe6ebef)
    static let goldSpark = rgb(0xffe78a)
    static let innerRing = Color.white.opacity(0.14)
}
