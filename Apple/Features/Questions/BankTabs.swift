import SwiftUI

// The Questions page's view tabs on iPhone (Figma "Underline tab v2"): All, Mine, Sets, LBO and
// Teasers as 17 pt medium labels, the selected one Ink Strong over a 2 pt Prep Cyan underline, the
// rest Muted, all over a hairline that runs edge to edge. They sit in a horizontal scroll view, so
// large text scrolls the row (the selected tab kept in view) instead of squeezing or cutting a
// name. Each tab is one 44 pt button that VoiceOver reads by its full name ("Paper LBO") and
// announces as selected. The iPad and Mac keep the system's segmented control.
struct BankTabs: View {
    let selected: QuestionBank.ViewTab
    let onSelect: (QuestionBank.ViewTab) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: Space.loose) {
                    ForEach(QuestionBank.ViewTab.allCases) { tab in
                        tabButton(tab).id(tab)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .onChange(of: selected) { _, tab in
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { proxy.scrollTo(tab, anchor: .center) }
            }
            .onAppear { proxy.scrollTo(selected, anchor: .center) }
        }
        // The hairline runs past the page's gutter to the screen's edges.
        .background(alignment: .bottom) {
            Rectangle().fill(.cardBorder).frame(height: 1).padding(.horizontal, -48).accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Questions"))
    }

    private func tabButton(_ tab: QuestionBank.ViewTab) -> some View {
        let on = tab == selected
        return Button { onSelect(tab) } label: {
            Text(verbatim: tab.short ?? tab.label)
                .textStyle(.bodyMedium)
                .foregroundStyle(on ? Color.inkStrong : Color.muted)
                .fixedSize()
                .frame(minWidth: 44, minHeight: 44)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(on ? Color.brand : .clear).frame(height: 2)
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: tab.label))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("questions.tab.\(tab.rawValue)")
    }
}

#Preview {
    @Previewable @State var tab = QuestionBank.ViewTab.all
    BankTabs(selected: tab) { tab = $0 }
        .padding(.horizontal, Space.gutter)
        .background(.page)
}
