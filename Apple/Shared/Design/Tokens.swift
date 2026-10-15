import SwiftUI

/// The `--color-*` tokens of src/index.css: `@theme` for light, `.dark` for dark (a token the dark
/// block doesn't redefine keeps its light value). TokenTests checks every value against the CSS;
/// the light Muted, Muted Faint and Placeholder are a step darker for 4.5:1 (web-fixes.md).
enum Token: String, CaseIterable, Sendable {
    case page, surface, sidebar, tab, row, card, student, crumb, status, ink, muted, placeholder, brand, focus, meter, chart, shaky, weak, star
    case onInk = "on-ink", sidebarBorder = "sidebar-border", inkStrong = "ink-strong"
    case iconMuted = "icon-muted", iconFaint = "icon-faint", fieldBorder = "field-border", controlBorder = "control-border"
    case cardBorder = "card-border", cardBorderHover = "card-border-hover", cardBody = "card-body"
    case brandSoft = "brand-soft", studentInk = "student-ink"
    case markMastered = "mark-mastered", markWeak = "mark-weak", markStar = "mark-star", markStarFill = "mark-star-fill"
    case tierAlways = "tier-always", tierUsually = "tier-usually"
    case mutedFaint = "muted-faint", report
    case levelEasy = "level-easy", levelMedium = "level-medium", levelHard = "level-hard"
    case searchIcon = "search-icon", searchPlaceholder = "search-placeholder"
    case searchBorderFocus = "search-border-focus"

    var hex: (light: UInt32, dark: UInt32) {
        switch self {
        case .page: (0xfafbfa, 0x101614)
        case .surface: (0xffffff, 0x1b2420)
        case .onInk: (0xffffff, 0x0f1318)
        case .sidebar: (0xf1f4f2, 0x141c18)
        case .sidebarBorder: (0xdfe5e1, 0x2b3730)
        case .inkStrong: (0x0f1318, 0xf4f7f5)
        case .ink: (0x1f242b, 0xe8efe9)
        case .muted: (0x5f6d64, 0xc4d0c7)
        case .mutedFaint: (0x606c63, 0xb9c8be)
        case .placeholder: (0x657269, 0xb9c8be)
        case .iconMuted: (0x66756c, 0xb9c8be)
        case .iconFaint: (0x7c8780, 0xa8bbae)
        case .fieldBorder: (0xd9e0dc, 0x344239)
        case .controlBorder: (0x7f8d84, 0x617669)
        case .tab: (0xe7ece9, 0x28362e)
        case .crumb: (0x536a83, 0xb5c4d9)
        case .student: (0xdfede4, 0x263e30)
        case .studentInk: (0x244e38, 0xe2f2e8)
        case .meter: (0x287d56, 0x8cd6ab)
        case .chart: (0x287d56, 0x33a370)
        case .row: (0xedf2ef, 0x1d2a22)
        case .card: (0xffffff, 0x18221c)
        case .cardBorder: (0xdfe6e1, 0x2b3730)
        case .cardBorderHover: (0xbdcdc2, 0x405348)
        case .cardBody: (0x5e6a63, 0xc4d0c7)
        case .status: (0x454b52, 0xd8e0dc)
        case .report: (0xe8f0eb, 0x1b2d23)
        case .brand: (0x236747, 0xa0e6bc)
        case .brandSoft: (0xdfede4, 0x263e30)
        case .focus: (0x287d56, 0x92ddb1)
        case .shaky: (0x8a5a12, 0xe0a42c)
        case .weak: (0xb42318, 0xf0756d)
        case .star: (0x94600a, 0xf5c451)
        case .markMastered: (0x1f9d5c, 0x5fd394)
        case .markWeak: (0xff3b30, 0xff5c57)
        case .markStar: (0xc48600, 0xffc21a)
        case .markStarFill: (0xffbe0b, 0xffd23f)
        case .tierAlways: (0xe0605a, 0xf0857f)
        case .tierUsually: (0x4362d4, 0x8ea2f0)
        case .levelEasy: (0x3fb27f, 0x3fb27f)
        case .levelMedium: (0xe0a42c, 0xe0a42c)
        case .levelHard: (0xe0605a, 0xe0605a)
        case .searchIcon: (0x747474, 0xb9c8be)
        case .searchPlaceholder: (0x69756d, 0xb9c8be)
        case .searchBorderFocus: (0xb9bec4, 0x75c59c)
        }
    }

    /// Opacity of `.scrim`, the web's `backdrop:bg-black/25`.
    static let scrimOpacity = 0.25

    fileprivate static let colors = Dictionary(uniqueKeysWithValues: allCases.map { ($0, $0.makeColor()) })

    private func makeColor() -> Color {
        let (light, dark) = hex
        #if canImport(UIKit)
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: dark) : UIColor(rgb: light) })
        #else
        return Color(nsColor: NSColor(name: nil) {
            $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(rgb: dark) : NSColor(rgb: light)
        })
        #endif
    }
}

#if canImport(UIKit)
private extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat(rgb >> 16 & 0xff) / 255, green: CGFloat(rgb >> 8 & 0xff) / 255, blue: CGFloat(rgb & 0xff) / 255, alpha: 1)
    }
}
#else
private extension NSColor {
    convenience init(rgb: UInt32) {
        self.init(srgbRed: CGFloat(rgb >> 16 & 0xff) / 255, green: CGFloat(rgb >> 8 & 0xff) / 255, blue: CGFloat(rgb & 0xff) / 255, alpha: 1)
    }
}
#endif

extension Color {
    init(_ token: Token) { self = Token.colors[token]! }
}

extension ShapeStyle where Self == Color {
    static var page: Color { Color(.page) }
    static var surface: Color { Color(.surface) }
    static var onInk: Color { Color(.onInk) }
    static var sidebar: Color { Color(.sidebar) }
    static var sidebarBorder: Color { Color(.sidebarBorder) }
    static var inkStrong: Color { Color(.inkStrong) }
    static var ink: Color { Color(.ink) }
    static var muted: Color { Color(.muted) }
    static var mutedFaint: Color { Color(.mutedFaint) }
    static var placeholder: Color { Color(.placeholder) }
    static var iconMuted: Color { Color(.iconMuted) }
    static var iconFaint: Color { Color(.iconFaint) }
    static var fieldBorder: Color { Color(.fieldBorder) }
    static var controlBorder: Color { Color(.controlBorder) }
    static var tab: Color { Color(.tab) }
    static var crumb: Color { Color(.crumb) }
    static var student: Color { Color(.student) }
    static var studentInk: Color { Color(.studentInk) }
    static var meter: Color { Color(.meter) }
    static var chart: Color { Color(.chart) }
    static var row: Color { Color(.row) }
    static var card: Color { Color(.card) }
    static var cardBorder: Color { Color(.cardBorder) }
    static var cardBorderHover: Color { Color(.cardBorderHover) }
    static var cardBody: Color { Color(.cardBody) }
    static var status: Color { Color(.status) }
    static var report: Color { Color(.report) }
    static var brand: Color { Color(.brand) }
    static var brandSoft: Color { Color(.brandSoft) }
    static var focus: Color { Color(.focus) }
    static var shaky: Color { Color(.shaky) }
    static var weak: Color { Color(.weak) }
    static var star: Color { Color(.star) }
    static var markMastered: Color { Color(.markMastered) }
    static var markWeak: Color { Color(.markWeak) }
    static var markStar: Color { Color(.markStar) }
    static var markStarFill: Color { Color(.markStarFill) }
    static var tierAlways: Color { Color(.tierAlways) }
    static var tierUsually: Color { Color(.tierUsually) }
    static var levelEasy: Color { Color(.levelEasy) }
    static var levelMedium: Color { Color(.levelMedium) }
    static var levelHard: Color { Color(.levelHard) }
    static var searchIcon: Color { Color(.searchIcon) }
    static var searchPlaceholder: Color { Color(.searchPlaceholder) }
    static var searchBorderFocus: Color { Color(.searchBorderFocus) }
    /// The web's dialog backdrop (Modal.tsx `backdrop:bg-black/25`), the same in light and dark.
    static var scrim: Color { Color.black.opacity(Token.scrimOpacity) }
}
