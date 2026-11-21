import CoreText
import SwiftUI

/// Inter (bundled, OFL) mapped to Dynamic Type. Sizes are the 2026-10-29 redesign's ramp on
/// iPhone and iPad (Figma "Redesign · System": fewer roles, 15 pt the working floor, one 13 pt
/// line at most per item) and DESIGN.md's desktop scale on the Mac; tracking in em.
enum TextStyle: CaseIterable {
    /// Display 40: Welcome and one-off big moments.
    case display
    /// Large Title 32: a tab root's heading, a sheet's hero number.
    case largeTitle
    /// 28: page headings that predate the redesign.
    case headline
    /// Title 1 22: section headings, sheet titles, card heroes.
    case title1
    /// Title 2 17: row and card titles.
    case title
    /// Body 17: answers, messages, descriptions.
    case body
    /// Body 17 medium: list choices and secondary button labels.
    case bodyMedium
    /// Callout 15: the one supporting line under a title.
    case callout
    /// Callout 15 medium: chips and compact labels.
    case calloutMedium
    /// Footnote 13: metadata only.
    case label, caption

    private var spec: (ios: CGFloat, mac: CGFloat, relativeTo: Font.TextStyle, weight: Weight, tracking: CGFloat) {
        switch self {
        case .display: (40, 52, .largeTitle, .semibold, -0.04)
        case .largeTitle: (32, 32, .largeTitle, .semibold, -0.031)
        case .headline: (28, 28, .title, .semibold, -0.035)
        case .title1: (22, 20, .title2, .semibold, -0.018)
        case .title: (17, 15, .headline, .semibold, -0.012)
        case .body: (17, 13.5, .body, .regular, 0)
        case .bodyMedium: (17, 13.5, .body, .medium, -0.006)
        case .callout: (15, 13, .callout, .regular, 0)
        case .calloutMedium: (15, 13, .callout, .medium, 0)
        // The floor: nothing under 13 pt, on the Mac too.
        case .label: (13, 13, .footnote, .medium, 0)
        case .caption: (13, 13, .caption, .medium, 0)
        }
    }

    var size: CGFloat {
        #if os(macOS)
        spec.mac
        #else
        spec.ios
        #endif
    }

    var font: Font { .inter(spec.weight, size: size, relativeTo: spec.relativeTo) }
    var tracking: CGFloat { spec.tracking * size }

    enum Weight {
        case regular, medium, semibold, bold
        var postScriptName: String {
            switch self {
            case .regular: "InterVariable"
            case .medium: "InterVariable-Medium"
            case .semibold: "InterVariable-SemiBold"
            case .bold: "InterVariable-Bold"
            }
        }
    }

    /// Registers the bundled Inter and Nunito once at launch, for this process only.
    static func registerFonts() {
        for name in ["InterVariable", "Nunito"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

extension Font {
    /// Inter at the web's size and weight, scaling with Dynamic Type like `style`. Prefer a
    /// `TextStyle` (`.textStyle(_:)`); this is for the web's other sizes. (Inside `Font`,
    /// `TextStyle` is SwiftUI's own, hence the module name.)
    static func inter(_ weight: WSPPrep.TextStyle.Weight, size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        .custom(weight.postScriptName, size: size, relativeTo: style)
    }
}

extension Font {
    /// Home's display face, for the greeting, the hero and the tiles' titles (the web's
    /// `--font-display`): Nunito ExtraBold (800), or Black (900), at the web's size for a system
    /// text style, scaling with Dynamic Type.
    static func display(_ style: Font.TextStyle, weight: Font.Weight = .heavy) -> Font {
        let size: CGFloat = switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 24
        case .title3: 19
        default: 17
        }
        return .custom(weight == .black ? "Nunito-Black" : "Nunito-ExtraBold", size: size, relativeTo: style)
    }
}

extension View {
    /// Inter at one of the app's text styles, scaling with Dynamic Type.
    func textStyle(_ style: TextStyle) -> some View {
        font(style.font).tracking(style.tracking)
    }
}
