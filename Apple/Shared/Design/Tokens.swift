import SwiftUI

/// The `--color-*` tokens of src/index.css: `@theme` for light, `.dark` for dark (a token the dark
/// block doesn't redefine keeps its light value). TokenTests checks every value against the CSS.
/// Cool blue-grey neutrals, the Prep Cyan brand, and green only for progress (`progress`).
enum Token: String, CaseIterable, Sendable {
    case page, surface, sidebar, tab, row, card, status, ink, muted, placeholder, brand, focus, meter, chart, progress, shaky, weak, star
    case onInk = "on-ink", sidebarBorder = "sidebar-border", inkStrong = "ink-strong"
    case iconMuted = "icon-muted", iconFaint = "icon-faint", fieldBorder = "field-border", controlBorder = "control-border"
    case cardBorder = "card-border", cardBorderHover = "card-border-hover", cardBody = "card-body"
    case brandSoft = "brand-soft", progressSoft = "progress-soft"
    case markMastered = "mark-mastered", markWeak = "mark-weak", markStar = "mark-star", markStarFill = "mark-star-fill"
    case markSilverHi = "mark-silver-hi", markSilverMid = "mark-silver-mid", markSilverLo = "mark-silver-lo"
    case tierAlways = "tier-always", tierUsually = "tier-usually"
    case mutedFaint = "muted-faint"
    case levelEasy = "level-easy", levelMedium = "level-medium", levelHard = "level-hard"
    case searchBorder = "search-border", searchIcon = "search-icon", searchPlaceholder = "search-placeholder"

    var hex: (light: UInt32, dark: UInt32) {
        switch self {
        case .page: (0xf6f8f9, 0x0f1216)
        case .surface: (0xffffff, 0x1b2025)
        case .onInk: (0xffffff, 0x0f1318)
        case .sidebar: (0xffffff, 0x15191e)
        case .sidebarBorder: (0xe8ebee, 0x262b31)
        case .inkStrong: (0x0f1318, 0xf2f4f6)
        case .ink: (0x1f242b, 0xe6e9ed)
        case .muted: (0x58626b, 0xc2c9d0)
        case .mutedFaint: (0x5c666f, 0xbcc4cb)
        case .placeholder: (0x5f6972, 0xbcc4cb)
        case .iconMuted: (0x68737c, 0xbcc4cb)
        case .iconFaint: (0x7a8690, 0xa6afb7)
        case .fieldBorder: (0xdadfe4, 0x2e343b)
        case .controlBorder: (0x76828c, 0x6b7783)
        case .tab: (0xe6eaee, 0x2a3037)
        case .meter: (0x0a89c4, 0x5cc0ee)
        case .chart: (0x0a89c4, 0x4aaee3)
        case .progress: (0x1f744c, 0x8cd6ab)
        case .progressSoft: (0xe3f1ea, 0x1d3a2c)
        case .searchBorder: (0xe1e5e8, 0x2e343b)
        case .searchIcon: (0x6c7680, 0xbcc4cb)
        case .searchPlaceholder: (0x5f6972, 0xbcc4cb)
        case .row: (0xeef1f4, 0x222830)
        case .card: (0xffffff, 0x181c21)
        case .cardBorder: (0xdfe3e7, 0x262b31)
        case .cardBorderHover: (0xc4cace, 0x3a414a)
        case .cardBody: (0x58626b, 0xc2c9d0)
        case .status: (0x454b52, 0xd3d9de)
        case .brand: (0x06709e, 0x86d3f7)
        case .brandSoft: (0xe3f1f8, 0x12354a)
        case .focus: (0x06709e, 0x86d3f7)
        case .shaky: (0x8a5a12, 0xe0a42c)
        case .weak: (0xb42318, 0xf0756d)
        case .star: (0x94600a, 0xf5c451)
        case .markMastered: (0x1f9d5c, 0x5fd394)
        case .markWeak: (0xff3b30, 0xff5c57)
        case .markStar: (0xc48600, 0xffc21a)
        case .markStarFill: (0xffbe0b, 0xffd23f)
        case .markSilverHi: (0x88929b, 0xf3f6f8)
        case .markSilverMid: (0x6e7983, 0xd3dae0)
        case .markSilverLo: (0x59636c, 0xaeb8c1)
        case .tierAlways: (0xda5233, 0xff7f61)
        case .tierUsually: (0x0a89c4, 0x5cc0ee)
        case .levelEasy: (0x3fb27f, 0x3fb27f)
        case .levelMedium: (0xe0a42c, 0xe0a42c)
        case .levelHard: (0xe0605a, 0xe0605a)
        }
    }

    /// Opacity of `.scrim`, the web's `backdrop:bg-black/25`.
    static let scrimOpacity = 0.25

    fileprivate static let colors = Dictionary(uniqueKeysWithValues: allCases.map { ($0, $0.makeColor()) })

    private func makeColor() -> Color { Color(light: hex.light, dark: hex.dark) }
}

extension Color {
    /// A color that follows light and dark mode, from two sRGB hex values.
    init(light: UInt32, dark: UInt32) {
        #if canImport(UIKit)
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: dark) : UIColor(rgb: light) })
        #else
        self.init(nsColor: NSColor(name: nil) {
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
    static var meter: Color { Color(.meter) }
    static var chart: Color { Color(.chart) }
    static var progress: Color { Color(.progress) }
    static var progressSoft: Color { Color(.progressSoft) }
    static var row: Color { Color(.row) }
    static var card: Color { Color(.card) }
    static var cardBorder: Color { Color(.cardBorder) }
    static var cardBorderHover: Color { Color(.cardBorderHover) }
    static var cardBody: Color { Color(.cardBody) }
    static var status: Color { Color(.status) }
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
    static var markSilverHi: Color { Color(.markSilverHi) }
    static var markSilverMid: Color { Color(.markSilverMid) }
    static var markSilverLo: Color { Color(.markSilverLo) }
    static var tierAlways: Color { Color(.tierAlways) }
    static var tierUsually: Color { Color(.tierUsually) }
    static var levelEasy: Color { Color(.levelEasy) }
    static var levelMedium: Color { Color(.levelMedium) }
    static var levelHard: Color { Color(.levelHard) }
    static var searchBorder: Color { Color(.searchBorder) }
    static var searchIcon: Color { Color(.searchIcon) }
    static var searchPlaceholder: Color { Color(.searchPlaceholder) }
    /// The web's dialog backdrop (Modal.tsx `backdrop:bg-black/25`), the same in light and dark.
    static var scrim: Color { Color.black.opacity(Token.scrimOpacity) }
}
