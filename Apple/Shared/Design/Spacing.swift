import CoreGraphics

/// The redesign's one spacing scale (Figma variables `spacing/*`, 2026-10-29), named by role.
/// More space above a heading than below it: `section` above, `snug` below.
enum Space {
    /// A line and its own meta line.
    static let hair: CGFloat = 4
    /// Icon to label; chips in a row.
    static let tight: CGFloat = 8
    /// Items inside a group; a heading to its content.
    static let snug: CGFloat = 12
    /// Card inner gaps; a row's side padding inside a card.
    static let base: CGFloat = 16
    /// The page's side gutter and a card's padding on iPhone.
    static let gutter: CGFloat = 20
    /// Between related groups.
    static let loose: CGFloat = 24
    /// Between sections of a page.
    static let section: CGFloat = 40
    /// Before a page's closing action.
    static let stage: CGFloat = 56
}

/// The redesign's corner radii (Figma variables `corner/*`), drawn continuous.
///
/// The Nesting Rule (DESIGN.md): a shape in the corner of another takes the outer radius minus the
/// spacing between them (`Corner.menu - 6` for a menu's rows), never a radius picked by eye.
enum Corner {
    /// A row and its selection or hover highlight.
    static let row: CGFloat = 8
    static let control: CGFloat = 10
    /// A menu or select panel; its rows sit 6 pt in, at 6 pt.
    static let menu: CGFloat = 12
    static let tile: CGFloat = 14
    static let card: CGFloat = 20
    /// The student's chat bubble, in every chat.
    static let bubble: CGFloat = 22
    static let question: CGFloat = 24
    static let composer: CGFloat = 26
}
