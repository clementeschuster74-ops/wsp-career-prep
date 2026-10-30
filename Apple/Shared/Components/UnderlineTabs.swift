import SwiftUI

/// Underline tabs (Figma "Underline tab v2"), the one tab row of the 2026-10-29 redesign: 17 medium,
/// the selected one in Ink Strong with a 2 pt Prep Cyan underline, the rest Muted, on one hairline.
/// The row scrolls sideways when the words are wider than the screen (large text), so a word is
/// never broken or cut; the selected tab scrolls into view. Each tab is a 44 pt button VoiceOver
/// reads as selected.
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: Space.gutter) {
                    ForEach(tabs.indices, id: \.self) { index in
                        tab(tabs[index].value, tabs[index].title)
                            .id(index)
                    }
                }
                .padding(.horizontal, inset)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .onAppear { reveal(proxy, animated: false) }
            .onChange(of: selection) { reveal(proxy, animated: true) }
        }
        .background(alignment: .bottom) {
            Rectangle().fill(Color.cardBorder).frame(height: 1).padding(.horizontal, -bleed)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    /// Scrolls the selected tab into view (it can start off screen at large text sizes).
    private func reveal(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let index = tabs.firstIndex(where: { $0.value == selection }) else { return }
        withAnimation(animated && !reduceMotion ? .easeOut(duration: 0.2) : nil) {
            proxy.scrollTo(index, anchor: .center)
        }
    }

    private func tab(_ value: Value, _ title: String) -> some View {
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
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: spoken[value] ?? title))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(values[value] ?? "")
    }
}
