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

extension Label where Icon == Image {
    /// A label with an icon by name, for system menus, swipe actions and context menus: they take a
    /// web glyph by its asset name. `Image(icon:)`'s decorative image drops the item from a menu's
    /// accessibility tree, so VoiceOver can't reach it (P-82); the title names the item instead.
    init(icon name: String, @ViewBuilder title: () -> Title) {
        self.init(title: title) {
            Image.isWebGlyph(name) ? Image(name) : Image(systemName: name)
        }
    }
}

extension Label where Title == Text, Icon == Image {
    /// `Label("Rename…", icon: "lucide.pencil")`: as `init(icon:title:)`, with a plain title.
    init(_ title: String, icon name: String) {
        self.init(icon: name) { Text(title) }
    }
}
