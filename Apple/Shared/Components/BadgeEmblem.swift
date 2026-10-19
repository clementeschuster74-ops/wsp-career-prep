import SwiftUI

/// A badge's emblem (src/components/home/BadgeEmblem.tsx): a shape for its kind with a metal frame
/// and a dark inside, its icon in the middle in a blue to lime gradient, a few sparkles around it,
/// all in a 100 × 112 box scaled to `size` wide. Not earned yet: a grey outline and a grey icon.
/// The geometry and colors are `BadgeArt`'s.
///
/// The emblem is decorative; the caller labels the badge (the name, and whether it is earned).
///
///     BadgeEmblem(id: badge.id, earned: earned, size: 56)
struct BadgeEmblem: View {
    let kind: BadgeArt.Kind
    let metal: BadgeArt.Metal
    /// A Phosphor icon's name, e.g. `ChatCircleDots`.
    let icon: String
    let earned: Bool
    @ScaledMetric private var size: CGFloat

    /// The emblem of a badge by its id (`BY_ID` and `BY_KIND`: its own icon, else its kind's), and
    /// the metal its id's tier sets.
    init(id: String, kind: BadgeArt.Kind, earned: Bool, size: CGFloat = 72) {
        self.init(kind: kind, metal: BadgeArt.metal(id: id, kind: kind), icon: BadgeArt.icon(id: id, kind: kind), earned: earned, size: size)
    }

    /// An emblem by its parts.
    init(kind: BadgeArt.Kind, metal: BadgeArt.Metal, icon: String, earned: Bool, size: CGFloat = 72) {
        self.kind = kind
        self.metal = metal
        self.icon = icon
        self.earned = earned
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        let shape = BadgeArt.shape(of: kind)
        let cy = BadgeArt.centerY(shape)
        let height = size * BadgeArt.box.height / BadgeArt.box.width
        let glyph = size * BadgeArt.iconScale(shape)
        ZStack {
            Canvas { context, canvas in
                context.scaleBy(x: canvas.width / BadgeArt.box.width, y: canvas.height / BadgeArt.box.height)
                draw(&context, shape: shape, cy: cy)
            }
            Image(icon: BadgeArt.symbol(icon, earned: earned))
                .font(.system(size: glyph))
                .frame(width: glyph, height: glyph)
                .foregroundStyle(earned ? AnyShapeStyle(LinearGradient(
                    gradient: BadgeArt.iconGradient, startPoint: .bottomLeading, endPoint: .topTrailing
                )) : AnyShapeStyle(Color.iconFaint))
                .position(x: size / 2, y: cy / BadgeArt.box.height * height)
        }
        .frame(width: size, height: height)
        .accessibilityHidden(true)
    }

    private func draw(_ context: inout GraphicsContext, shape: BadgeArt.Shape, cy: CGFloat) {
        let outline = BadgeArt.outline(shape)
        let box = outline.boundingRect
        let join = StrokeStyle(lineWidth: 7, lineJoin: .round)
        if shape == .medal {
            // The ribbon, behind the medal
            if earned {
                context.fill(BadgeArt.ribbon, with: .color(BadgeArt.ribbonColor))
            } else {
                context.stroke(BadgeArt.ribbon, with: .color(.cardBorderHover), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
            }
        }
        guard earned else {
            context.stroke(outline, with: .color(.cardBorderHover), style: StrokeStyle(lineWidth: 4, lineJoin: .round))
            return
        }
        context.fill(outline, with: .linearGradient(BadgeArt.fill, startPoint: CGPoint(x: box.midX, y: box.minY), endPoint: CGPoint(x: box.midX, y: box.maxY)))
        context.stroke(
            outline,
            with: .linearGradient(BadgeArt.frame(metal), startPoint: CGPoint(x: box.minX, y: box.minY), endPoint: CGPoint(x: box.maxX, y: box.maxY)),
            style: join
        )
        // A thin inner ring, like a struck medal: the outline at 0.8 around the icon's center.
        let ring = outline.applying(
            CGAffineTransform(translationX: 50, y: cy).scaledBy(x: 0.8, y: 0.8).translatedBy(x: -50, y: -cy)
        )
        context.stroke(ring, with: .color(BadgeArt.innerRing), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
        for s in BadgeArt.sparkles(centerY: cy, metal: metal) {
            context.fill(s.path, with: .color(s.color.opacity(s.opacity)))
        }
    }
}

/// A row per kind, in each metal: earned, then not.
private struct EmblemGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(BadgeArt.Kind.allCases, id: \.self) { kind in
                VStack(alignment: .leading, spacing: 4) {
                    Text(kind.rawValue).textStyle(.caption).foregroundStyle(.muted)
                    HStack(spacing: 10) {
                        ForEach(BadgeArt.Metal.allCases, id: \.self) { metal in
                            BadgeEmblem(kind: kind, metal: metal, icon: BadgeArt.icon(id: "", kind: kind), earned: true, size: 52)
                        }
                        BadgeEmblem(kind: kind, metal: .silver, icon: BadgeArt.icon(id: "", kind: kind), earned: false, size: 52)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.page)
    }
}

#Preview("Emblem gallery: every kind and metal, earned and not, light and dark") {
    ScrollView {
        EmblemGallery().environment(\.colorScheme, .light)
        EmblemGallery().environment(\.colorScheme, .dark)
    }
}
