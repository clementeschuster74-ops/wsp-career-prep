import SwiftUI

/// Underline tabs (Figma "Underline tab v2"), the one tab row of the 2026-10-29 redesign: 17 medium,
/// the selected one in Ink Strong with a 2 pt Prep Cyan underline, the rest Muted, on one hairline.
/// The row scrolls sideways when the words are wider than the screen (large text), so a word is
/// never broken or cut; the selected tab scrolls into view as the row appears, as the text size
/// changes and as the selection does. With `fitted`, a set that fits fills the width instead
/// (equal shares, or even gaps between the words), so nothing scrolls or shifts as the selection
/// changes; it falls back to the scrolling row when it doesn't fit. Each tab is a 44 pt button VoiceOver reads as selected.
struct UnderlineTabs<Value: Hashable>: View {
    let tabs: [(value: Value, title: String)]
    @Binding var selection: Value
    /// Names the set for VoiceOver ("Editor sections").
    var label: String
    /// What VoiceOver adds to a tab (the Review tab's score).
    var values: [Value: String] = [:]
    /// What VoiceOver calls a tab when its visible title is short ("LBO" is "Paper LBO").
    var spoken: [Value: String] = [:]
    /// The side padding of the row: the page gutter, or 0 inside a list whose margin is already it.
    var inset: CGFloat = Space.gutter
    /// How far the hairline runs past the row on each side, to reach the screen's edges from
    /// inside a padded page.
    var bleed: CGFloat = 0
    /// Equal shares of the width while every word fits at its natural size.
    var fitted = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        SwiftUI.Group {
            if fitted {
                // The first that fits: equal shares (each as wide as the widest word) with the
                // scrolling row's gap between them; else each word at its own width with the room
                // left split evenly between them, 12 pt at least; else the scrolling row.
                ViewThatFits(in: .horizontal) {
                    row(TabRow(spacing: Space.gutter, equal: true))
                    row(TabRow(spacing: Space.snug, equal: false))
                    scrolling
                }
            } else {
                scrolling
            }
        }
        .background(alignment: .bottom) {
            Rectangle().fill(Color.cardBorder).frame(height: 1).padding(.horizontal, -bleed)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func row(_ layout: TabRow) -> some View {
        layout {
            ForEach(tabs.indices, id: \.self) { index in
                tab(tabs[index].value, tabs[index].title, share: true)
            }
        }
        .padding(.horizontal, inset)
    }

    private var scrolling: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: Space.gutter) {
                    ForEach(tabs.indices, id: \.self) { index in
                        tab(tabs[index].value, tabs[index].title, share: false)
                            .id(index)
                    }
                }
                .padding(.horizontal, inset)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            // After the first layout (on appear the row has no width yet, so the selected tab
            // stayed off screen at the largest text sizes), and again when the text size changes.
            .task(id: typeSize) {
                await Task.yield()
                reveal(proxy, animated: false)
            }
            .onChange(of: selection) { reveal(proxy, animated: true) }
        }
    }

    /// Scrolls the selected tab into view (it can start off screen at large text sizes).
    private func reveal(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let index = tabs.firstIndex(where: { $0.value == selection }) else { return }
        withAnimation(animated ? Motion.resolved(Motion.reveal, reduceMotion: reduceMotion) : nil) {
            proxy.scrollTo(index, anchor: .center)
        }
    }

    private func tab(_ value: Value, _ title: String, share: Bool) -> some View {
        let selected = selection == value
        return Button {
            selection = value
        } label: {
            Text(verbatim: title)
                .textStyle(.bodyMedium)
                .foregroundStyle(selected ? Color.inkStrong : Color.muted)
                .fixedSize()
                .frame(minWidth: 44, minHeight: 44)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(selected ? Color.brand : Color.clear)
                        .frame(height: 2)
                }
                // A share is the whole tap target; the underline stays under the word.
                .frame(maxWidth: share ? .infinity : nil)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: spoken[value] ?? title))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(values[value] ?? "")
    }
}

/// The fitted tab row. Its ideal width is what the tabs need: equal shares as wide as the widest
/// word, or each word's own width, plus the gaps; `ViewThatFits` takes it only when that fits.
/// Placed, it fills the width: equal shares, or the words at their widths with even gaps.
private struct TabRow: Layout {
    let spacing: CGFloat
    let equal: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let widths = sizes.map(\.width)
        let words = equal ? (widths.max() ?? 0) * CGFloat(widths.count) : widths.reduce(0, +)
        let ideal = words + spacing * CGFloat(max(widths.count - 1, 0))
        return CGSize(width: max(ideal, proposal.width ?? 0), height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let count = CGFloat(subviews.count)
        guard count > 0 else { return }
        let widths = subviews.map { $0.sizeThatFits(.unspecified).width }
        let share = (bounds.width - spacing * (count - 1)) / count
        let gap = count > 1 ? (bounds.width - widths.reduce(0, +)) / (count - 1) : 0
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths) {
            let placed = equal ? share : width
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: placed, height: bounds.height))
            x += placed + (equal ? spacing : gap)
        }
    }
}
