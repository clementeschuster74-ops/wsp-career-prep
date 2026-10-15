import SwiftUI

extension Image {
    /// An icon by name: an SF Symbol, or one of the web's own glyphs that no SF Symbol matches
    /// (`lucide.…`, `phosphor.…` and the study marks' `web.…` in Assets.xcassets, made by
    /// Apple/scripts/make-symbols.py).
    /// Either sizes, weighs and colors as a symbol does; the web's glyphs are decorative, so a
    /// control that shows one alone names itself.
    init(icon name: String) {
        if Self.isWebGlyph(name) {
            self.init(decorative: name)
        } else {
            self.init(systemName: name)
        }
    }

    /// Whether `name` is one of the web's own glyphs, not an SF Symbol.
    static func isWebGlyph(_ name: String) -> Bool {
        name.hasPrefix("lucide.") || name.hasPrefix("phosphor.") || name.hasPrefix("web.")
    }
}
