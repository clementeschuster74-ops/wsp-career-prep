import SwiftUI

// src/components/home/ChapterTabs.tsx (the topics, new web): the topics as one segmented row. Each
// by its short name (the full one is its accessibility label) with how many questions it has under
// the filters and search, the selected one raised on the track. The count is muted at 0, but the
// topic stays pressable. It stays one line: wider than the page, it scrolls sideways and fades at
// the edge that has more, so a topic is never cut at a hard line (`useSegmentFade`); the selected
// one stays in view. iPhone keeps ChapterTabs' "Topic" select, as the web's phones do.
struct TopicSegments: View {
    let value: String
    let topics: [String]
    let counts: [String: Int]
    let onChange: (String) -> Void

    @Environment(\.content) private var content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Whether the row has more to the left or the right of what shows.
    @State private var more = Edge.Set()

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(topics, id: \.self) { topic in segment(topic) }
                }
                .padding(4)
                .background(Color.row, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.cardBorder))
                .padding(.horizontal, 1)
            }
            .scrollClipDisabled()
            .onScrollGeometryChange(for: Edge.Set.self) { g in
                var edges = Edge.Set()
                if g.contentOffset.x > 1 { edges.insert(.leading) }
                if g.contentOffset.x + g.containerSize.width < g.contentSize.width - 1 { edges.insert(.trailing) }
                return edges
            } action: { _, edges in more = edges }
            .mask(fade)
            .onAppear { proxy.scrollTo(value, anchor: nil) }
            .onChange(of: value) {
                withAnimation(reduceMotion ? nil : Motion.control) { proxy.scrollTo(value, anchor: nil) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Topic")
    }

    /// 28 pt of fade at an edge that has more (`linear-gradient(… transparent 0, #000 28px …)`).
    private var fade: some View {
        LinearGradient(
            stops: [
                .init(color: more.contains(.leading) ? .clear : .black, location: 0),
                .init(color: .black, location: 0.06),
                .init(color: .black, location: 0.94),
                .init(color: more.contains(.trailing) ? .clear : .black, location: 1),
            ],
            startPoint: .leading, endPoint: .trailing
        )
    }

    private func segment(_ topic: String) -> some View {
        let selected = topic == value
        let n = counts[topic] ?? 0
        let short = Curriculum.short(topic, in: content)
        return Button { if !selected { onChange(topic) } } label: {
            HStack(spacing: 6) {
                Text(verbatim: short)
                Text(verbatim: "\(n)")
                    .font(.inter(.regular, size: 12, relativeTo: .caption))
                    .monospacedDigit()
                    .foregroundStyle(selected ? Color.brand : .muted)
            }
            .font(.inter(selected ? .medium : .regular, size: 13, relativeTo: .footnote))
            .foregroundStyle(selected ? Color.inkStrong : n == 0 ? Color.muted : Color.cardBody)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(selected ? Color.surface : .clear, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? Color.cardBorder : .clear))
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .id(topic)
        .accessibilityLabel("\(topic), \(n)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
