import CoreText
import SwiftUI

/// Inter (bundled, OFL) mapped to Dynamic Type. Sizes follow the iOS text styles on iPhone and
/// iPad and DESIGN.md's desktop scale on the Mac; tracking is DESIGN.md's, in em.
enum TextStyle: CaseIterable {
    case display, headline, title, body, label, caption

    private var spec: (ios: CGFloat, mac: CGFloat, relativeTo: Font.TextStyle, weight: Weight, tracking: CGFloat) {
        switch self {
        case .display: (34, 52, .largeTitle, .semibold, -0.04)
        case .headline: (28, 28, .title, .semibold, -0.035)
        case .title: (17, 15, .headline, .semibold, -0.015)
        case .body: (16, 13.5, .body, .regular, 0)
        // The web's floor: nothing under 13 px (less small text, 2026-10-29), on the Mac too.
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

    /// Registers the bundled Inter once at launch, for this process only.
    static func registerFonts() {
        guard let url = Bundle.main.url(forResource: "InterVariable", withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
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

extension View {
    /// Inter at one of the app's text styles, scaling with Dynamic Type.
    func textStyle(_ style: TextStyle) -> some View {
        font(style.font).tracking(style.tracking)
    }
}
