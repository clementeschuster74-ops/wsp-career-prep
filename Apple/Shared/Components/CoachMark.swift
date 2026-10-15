import SwiftUI

// iPhone (the web at 375 px): nothing moved. The mark is also the AI Coach tab's icon in the
// iPhone tab bar (`image(size:)`), where the web's phone menu showed it beside the label.

/// The AI Coach mark (src/components/shared/CoachMark.tsx): a speech bubble with two sparkles, drawn
/// in the current foreground style (the web's `currentColor`), so the caller's `.foregroundStyle`
/// or a selected tab's tint colors it. Decorative, as the web's `aria-hidden`: the text beside it
/// names it. 24 pt by default, the web's `width={24}`, scaled with Dynamic Type like a symbol:
/// inline marks with body text, hero marks (the 48 pt "not connected" state) with large titles,
/// so they grow with the heading beside them instead of tripling at AX5.
struct CoachMark: View {
    @ScaledMetric private var size: CGFloat

    init(size: CGFloat = 24) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: size >= 40 ? .largeTitle : .body)
    }

    var body: some View {
        CoachMarkShape()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    /// The mark as a template image, for places that take an `Image` rather than a view (the
    /// iPhone's AI Coach tab, SH-04): the tab bar tints it, gray when not current and Bankers'
    /// Green when current.
    static func image(size: CGFloat = 24) -> Image {
        let mark = CoachMarkShape().path(in: CGRect(x: 0, y: 0, width: size, height: size))
        return Image(size: CGSize(width: size, height: size)) { context in
            context.fill(mark, with: .foreground)
        }
        .renderingMode(.template)
    }
}

/// The mark's outline, filled: the web's stroked bubble (width 2, round caps and joins) and its
/// filled sparkles, in the SVG's 32 × 32 viewBox, scaled to fit and centered (`aspect-square`).
struct CoachMarkShape: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 32
        let move = CGAffineTransform(translationX: rect.midX - 16 * scale, y: rect.midY - 16 * scale)
            .scaledBy(x: scale, y: scale)
        return Self.unit.applying(move)
    }

    /// The artwork in viewBox units. The bubble's two SVG arcs (radius 11.5, small arc,
    /// counterclockwise) are written as the cubic curves they convert to, two per arc.
    nonisolated static let unit: Path = {
        func points(_ xy: [CGFloat]) -> [CGPoint] {
            stride(from: 0, to: xy.count, by: 2).map { CGPoint(x: xy[$0], y: xy[$0 + 1]) }
        }
        var bubble = Path()
        // M19.3 6.1 A11.5 11.5 0 0 0 5.4 22.4
        bubble.move(to: CGPoint(x: 19.3, y: 6.1))
        bubble.addCurve(to: CGPoint(x: 6.785, y: 9.504), control1: CGPoint(x: 14.825, y: 4.550), control2: CGPoint(x: 9.858, y: 5.901))
        bubble.addCurve(to: CGPoint(x: 5.4, y: 22.4), control1: CGPoint(x: 3.712, y: 13.108), control2: CGPoint(x: 3.162, y: 18.226))
        // L3.5 29 l6.6-1.9
        bubble.addLine(to: CGPoint(x: 3.5, y: 29))
        bubble.addLine(to: CGPoint(x: 10.1, y: 27.1))
        // A11.5 11.5 0 0 0 26 15
        bubble.addCurve(to: CGPoint(x: 21.565, y: 25.669), control1: CGPoint(x: 13.901, y: 28.717), control2: CGPoint(x: 18.278, y: 28.170))
        bubble.addCurve(to: CGPoint(x: 26, y: 15), control1: CGPoint(x: 24.852, y: 23.167), control2: CGPoint(x: 26.545, y: 19.095))

        var mark = bubble.strokedPath(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        // m23.3 3.7 1.5 3.7 3.7 1.5-3.7 1.5-1.5 3.7-1.5-3.7-3.7-1.5 3.7-1.5Z
        mark.addLines(points([23.3, 3.7, 24.8, 7.4, 28.5, 8.9, 24.8, 10.4, 23.3, 14.1, 21.8, 10.4, 18.1, 8.9, 21.8, 7.4]))
        mark.closeSubpath()
        // M28.7.5l.8 1.9 1.9.8-1.9.8-.8 1.9-.8-1.9-1.9-.8 1.9-.8Z
        mark.addLines(points([28.7, 0.5, 29.5, 2.4, 31.4, 3.2, 29.5, 4.0, 28.7, 5.9, 27.9, 4.0, 26.0, 3.2, 27.9, 2.4]))
        mark.closeSubpath()
        return mark
    }()
}

#Preview {
    VStack(spacing: 24) {
        HStack(spacing: 16) {
            CoachMark(size: 16)
            CoachMark(size: 22)
            CoachMark()
            CoachMark(size: 30)
            CoachMark(size: 48)
        }
        .foregroundStyle(.ink)
        HStack(spacing: 16) {
            CoachMark().foregroundStyle(.brand)
            CoachMark.image().foregroundStyle(.muted)
        }
    }
    .padding()
    .background(.page)
}
