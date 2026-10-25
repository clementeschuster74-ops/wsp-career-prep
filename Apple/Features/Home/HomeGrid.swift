import SwiftUI

/// The web's CSS grid for Home's cards (`grid gap-3 md:grid-cols-2 xl:grid-cols-12`): `columns`
/// equal columns, each child spanning `gridSpan(_:)` of them (default 1), laid out in rows left to
/// right. With `stretch` (the default) the cards of a row take the row's height, as grid items do;
/// without it each keeps its own (`items-start`).
///
///     HomeGrid(columns: 12) {
///         UpNextCard(…).gridSpan(7)
///         StreakCard(…).gridSpan(5)
///     }
struct HomeGrid: Layout {
    var columns: Int
    var spacing: CGFloat = 12
    var stretch = true

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 600
        let heights = rowHeights(width: width, subviews: subviews)
        return CGSize(width: width, height: heights.reduce(0, +) + spacing * CGFloat(max(0, heights.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let heights = rowHeights(width: bounds.width, subviews: subviews)
        var y = bounds.minY
        for (r, row) in rows(subviews).enumerated() {
            var column = 0
            for i in row {
                let span = self.span(subviews[i])
                let w = width(span, in: bounds.width)
                subviews[i].place(
                    at: CGPoint(x: bounds.minX + CGFloat(column) * (columnWidth(bounds.width) + spacing), y: y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: w, height: stretch ? heights[r] : nil)
                )
                column += span
            }
            y += heights[r] + spacing
        }
    }

    private func span(_ subview: LayoutSubview) -> Int {
        min(columns, max(1, subview[GridSpan.self]))
    }

    private func columnWidth(_ total: CGFloat) -> CGFloat {
        (total - spacing * CGFloat(columns - 1)) / CGFloat(columns)
    }

    private func width(_ span: Int, in total: CGFloat) -> CGFloat {
        columnWidth(total) * CGFloat(span) + spacing * CGFloat(span - 1)
    }

    /// The children's indices, row by row.
    private func rows(_ subviews: Subviews) -> [[Int]] {
        var rows: [[Int]] = []
        var used = 0
        for i in subviews.indices {
            let span = self.span(subviews[i])
            if rows.isEmpty || used + span > columns {
                rows.append([])
                used = 0
            }
            rows[rows.count - 1].append(i)
            used += span
        }
        return rows
    }

    private func rowHeights(width total: CGFloat, subviews: Subviews) -> [CGFloat] {
        rows(subviews).map { row in
            row.map { i in
                subviews[i].sizeThatFits(ProposedViewSize(width: width(span(subviews[i]), in: total), height: nil)).height
            }.max() ?? 0
        }
    }
}

private struct GridSpan: LayoutValueKey {
    static let defaultValue = 1
}

extension View {
    /// How many of a `HomeGrid`'s columns this child spans.
    func gridSpan(_ columns: Int) -> some View {
        layoutValue(key: GridSpan.self, value: columns)
    }
}
