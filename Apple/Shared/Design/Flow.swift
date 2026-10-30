import SwiftUI

/// The web's `flex flex-wrap items-center`, which SwiftUI has no layout for (a custom one, noted
/// as the UI rule asks): items left to right, `spacing` apart, wrapping onto rows `rowSpacing`
/// apart (the same as `spacing` unless given), each row's items centered on one another. An item
/// wider than the row (a long label at accessibility sizes) gets the row's width and wraps its
/// text. The meta line (`gap-x-3`, 4 pt rows), the Filters and Browsing lines and the composer's
/// file chips use it.
struct Flow: Layout {
    var spacing: CGFloat
    var rowSpacing: CGFloat?
    /// Each row centered in the width it is given (the Coach's starter chips), not left aligned.
    var centered = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, arrange(bounds.width, subviews).frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        let rowGap = rowSpacing ?? spacing
        let centered = centered && width.isFinite
        var lines: [[(index: Int, size: CGSize)]] = [[]]
        var lineWidth: CGFloat = 0
        for (index, view) in subviews.enumerated() {
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if lineWidth > 0 && lineWidth + size.width > width {
                lines.append([])
                lineWidth = 0
            }
            lines[lines.count - 1].append((index: index, size: size))
            lineWidth += size.width + spacing
        }
        var frames = Array(repeating: CGRect.zero, count: subviews.count)
        var y: CGFloat = 0, widest: CGFloat = 0
        for line in lines where !line.isEmpty {
            let height = line.map { $0.size.height }.max() ?? 0
            let used = line.reduce(0) { $0 + $1.size.width + spacing } - spacing
            var cursor: CGFloat = centered ? max(0, (width - used) / 2) : 0
            for item in line {
                frames[item.index] = CGRect(x: cursor, y: y + (height - item.size.height) / 2, width: item.size.width, height: item.size.height)
                cursor += item.size.width + spacing
            }
            widest = max(widest, centered ? width : cursor - spacing)
            y += height + rowGap
        }
        return (frames, CGSize(width: max(widest, 0), height: max(y - rowGap, 0)))
    }
}

extension ScrollGeometry {
    /// The height a scroll view shows between its bars and the keyboard: the bounds (`visibleRect`
    /// spans them) less the content insets. `containerSize` already leaves the safe area out on
    /// iOS 27, so subtracting the insets from it counted them twice.
    var visibleHeight: CGFloat { max(0, visibleRect.height - contentInsets.top - contentInsets.bottom) }
}
