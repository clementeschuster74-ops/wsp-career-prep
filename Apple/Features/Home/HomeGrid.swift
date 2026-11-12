import SwiftUI

/// Home's tile grid (Quick actions, By topic): as many equal columns as fit tiles at least
/// `minWidth` wide in the width given (two on iPhone, one at accessibility sizes, more in the wide
/// layout's main column), filled left to right. Each row is as tall as its tallest tile and every
/// tile in it is offered that height, so their edges line up; the last tile takes what its row
/// leaves, so an odd one spans the row instead of leaving a hole.
struct HomeGrid: Layout {
    var minWidth: CGFloat
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // A stack measuring its children proposes an unbounded width: one column's then.
        // (`minWidth` itself is unbounded at accessibility sizes: a phone's width stands in.)
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? (minWidth.isFinite ? minWidth : 320)
        let heights = rows(subviews.count, width: width).map { height(of: $0, subviews, width: width) }
        return CGSize(width: width, height: heights.reduce(0, +) + spacing * CGFloat(max(0, heights.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews.count, width: bounds.width) {
            let h = height(of: row, subviews, width: bounds.width)
            var x = bounds.minX
            for cell in row {
                let w = cellWidth(cell.span, in: bounds.width)
                subviews[cell.index].place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: w, height: h))
                x += w + spacing
            }
            y += h + spacing
        }
    }

    func columns(_ width: CGFloat) -> Int {
        guard width.isFinite else { return 1 }
        return max(1, Int((width + spacing) / (minWidth + spacing)))
    }

    private func cellWidth(_ span: Int, in width: CGFloat) -> CGFloat {
        let n = columns(width)
        let column = (width - spacing * CGFloat(n - 1)) / CGFloat(n)
        return column * CGFloat(span) + spacing * CGFloat(span - 1)
    }

    /// The tiles row by row, each with the columns it spans: one, but the last spans what's left.
    private func rows(_ count: Int, width: CGFloat) -> [[(index: Int, span: Int)]] {
        let n = columns(width)
        return stride(from: 0, to: count, by: n).map { start in
            (start..<min(start + n, count)).map { i in (i, i == count - 1 ? n - (i - start) : 1) }
        }
    }

    private func height(of row: [(index: Int, span: Int)], _ subviews: Subviews, width: CGFloat) -> CGFloat {
        row.map { subviews[$0.index].sizeThatFits(ProposedViewSize(width: cellWidth($0.span, in: width), height: nil)).height }.max() ?? 0
    }
}
