import SwiftUI

/// A question's must-say points as bullets, with a trailing "Watch out:" trap called out in amber
/// (src/components/questions/KeyPoints.tsx): the question page's answer, and an attached question's
/// Key points. Like the web, it sets its own type and color: 14.5 px Ink, `leading-normal`.
///
/// iPhone (the web at 375 px): nothing moved; the list is one column on every device, the text
/// wrapping beside its marker as on the web.
struct KeyPointList: View {
    let points: [String]

    init(points: [String]) { self.points = points }

    /// The web's `space-y-2`, `gap-3` and `size-1.5` / `size-3.5`, growing with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var rowGap: CGFloat = 8
    @ScaledMetric(relativeTo: .body) private var markerGap: CGFloat = 12
    @ScaledMetric(relativeTo: .body) private var dot: CGFloat = 6
    @ScaledMetric(relativeTo: .body) private var markerWidth: CGFloat = 14
    /// An SF Symbol's triangle runs about 1.2 times its point size wide, so 12 pt fills the web's
    /// 14 px icon box (lucide's triangle is drawn about 12 px wide in it) without spilling into the gap.
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 12
    /// Lifts the dot off the baseline to sit on the middle of the x-height, as the web's `mt-[8px]`.
    @ScaledMetric(relativeTo: .body) private var dotLift: CGFloat = 2.5
    /// The web's `leading-normal` (1.5) over Inter's own line height.
    @ScaledMetric(relativeTo: .body) private var lineGap: CGFloat = 4

    var body: some View {
        VStack(alignment: .leading, spacing: rowGap) {
            ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                row(Self.parse(point))
            }
        }
    }

    private func row(_ point: (warn: Bool, text: String)) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: markerGap) {
            Group {
                if point.warn {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: iconSize, weight: .semibold))
                        .foregroundStyle(.levelMedium)
                } else {
                    Circle()
                        .fill(.brand)
                        .frame(width: dot, height: dot)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] + dotLift }
                }
            }
            .frame(width: markerWidth)
            .accessibilityHidden(true)

            text(point)
                .font(Self.font)
                .foregroundStyle(.ink)
                .lineSpacing(lineGap)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .textSelection(.enabled)
        .accessibilityElement(children: .combine)
    }

    private func text(_ point: (warn: Bool, text: String)) -> Text {
        guard point.warn else { return Text(verbatim: point.text) }
        let prefix = Text("Watch out: ")
            .font(.custom(TextStyle.Weight.medium.postScriptName, size: 14.5, relativeTo: .body))
            .foregroundStyle(.inkStrong)
        return Text("\(prefix)\(Text(verbatim: point.text))")
    }

    /// The web's `text-[14.5px]`, growing with Dynamic Type.
    private static let font = Font.custom(TextStyle.Weight.regular.postScriptName, size: 14.5, relativeTo: .body)

    /// The web's `WATCH_OUT.test(point)` and `point.replace(WATCH_OUT, '')` for `/^Watch out:\s*/i`:
    /// the prefix is matched by `Drill.isWatchOut` (ASCII case-folding, as without the `u` flag), and
    /// the whitespace after it is JavaScript's `\s`.
    nonisolated static func parse(_ point: String) -> (warn: Bool, text: String) {
        guard Drill.isWatchOut(point) else { return (false, point) }
        let rest = point.unicodeScalars.dropFirst(10).drop(while: { jsWhitespace.contains($0.value) })
        return (true, String(String.UnicodeScalarView(rest)))
    }

    /// JavaScript's `\s`: WhiteSpace and LineTerminator.
    private nonisolated static let jsWhitespace: Set<UInt32> = [
        0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0xA0, 0x1680,
        0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200A,
        0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF,
    ]
}

#Preview {
    let catalog = try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!)
    ScrollView {
        KeyPointList(points: catalog.all.first(where: { $0.keyPoints?.contains(where: Drill.isWatchOut) == true })?.keyPoints ?? [])
            .padding(16)
    }
    .background(.page)
}
