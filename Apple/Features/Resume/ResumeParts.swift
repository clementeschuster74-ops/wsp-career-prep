import SwiftUI

// The Resume Builder's shared pieces of the 2026-10-29 redesign (Figma "Redesign · Resume"): the
// brand underline tabs under the editor's navigation bar and Review's Analysis | Guidance |
// Consistency, a Title 1 section heading with an optional trailing action, and the menu row
// (a title, its value and a down chevron) that opens a system menu. Kept here, in the feature,
// so the editor's screens read the same.

/// Underline tabs (Figma "Underline tab v2"): 17 medium, the selected one in Ink Strong with a 2 pt
/// Prep Cyan underline, the rest Muted, on one hairline. The row scrolls sideways when the words
/// are wider than the screen (large text), so a word is never broken or cut; the selected tab
/// scrolls into view.
struct ResumeUnderlineTabs<Value: Hashable>: View {
    let tabs: [(value: Value, title: String)]
    @Binding var selection: Value
    /// Names the set for VoiceOver ("Editor sections").
    var label: String
    /// What VoiceOver adds to a tab (the Review tab's score).
    var values: [Value: String] = [:]
    /// The side padding of the row: the page gutter, or 0 inside a list whose margin is already it.
    var inset: CGFloat = Space.gutter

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
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.cardBorder).frame(height: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    /// Scrolls the selected tab into view (it can start off screen at large text sizes).
    private func reveal(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let index = tabs.firstIndex(where: { $0.value == selection }) else { return }
        if animated {
            withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(index, anchor: .center) }
        } else {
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
                .frame(minHeight: 44)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(selected ? Color.brand : Color.clear)
                        .frame(height: 2)
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(values[value] ?? "")
    }
}

/// A section heading at Title 1 with an optional trailing tertiary action ("Add", "Edit"):
/// 40 above, 12 below, as the redesign's headings are.
struct ResumeHeading: View {
    let title: String
    var action: (title: String, run: () -> Void)?
    /// What VoiceOver calls the action ("Add bullet"), when "Add" alone would not say enough.
    var actionLabel: String?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.tight))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.snug))
        layout {
            Text(verbatim: title)
                .textStyle(.title1)
                .foregroundStyle(.inkStrong)
                .accessibilityAddTraits(.isHeader)
            if !typeSize.isAccessibilitySize { Spacer(minLength: Space.tight) }
            if let action {
                Button(action.title, action: action.run)
                    .pillButton(.tertiary)
                    .accessibilityLabel(actionLabel ?? action.title)
            }
        }
        .textCase(nil)
        .resumeHeaderInset()
    }
}

/// A row that opens a system menu (Figma "Row v2" with a value): the title at Title 2, the chosen
/// value in Callout Muted and a down chevron. The choices are an inline Picker, so the menu opens
/// downward from the row. At accessibility sizes the value goes under the title.
struct ResumeMenuRow<Choices: View>: View {
    let title: String
    let value: String
    @ViewBuilder let choices: Choices

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Menu {
            choices
        } label: {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.hair))
                : AnyLayout(HStackLayout(spacing: Space.snug))
            HStack(spacing: Space.tight) {
                layout {
                    Text(verbatim: title)
                        .textStyle(.title)
                        .foregroundStyle(.inkStrong)
                    if !typeSize.isAccessibilitySize { Spacer(minLength: Space.snug) }
                    Text(verbatim: value)
                        .textStyle(.callout)
                        .foregroundStyle(.muted)
                        .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                }
                if typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Image(systemName: "chevron.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(.rect)
        }
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

extension View {
    /// A grouped list's section heading, pulled out to the card's edge (the system sets it 16 pt in),
    /// so it stands on the page gutter as in the redesign.
    func resumeHeaderInset() -> some View {
        padding(.horizontal, -Space.base)
    }

    /// A Form row set to the redesign's gutter (20 side, no extra height), for rows that draw
    /// their own padding.
    func resumeRowInsets(vertical: CGFloat = 0) -> some View {
        listRowInsets(EdgeInsets(top: vertical, leading: Space.gutter, bottom: vertical, trailing: Space.gutter))
    }

    /// A Form row with no card behind it (a heading, a button, the tabs) that spans the card's width.
    func resumeBareRow(top: CGFloat = 0, bottom: CGFloat = 0) -> some View {
        listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: top, leading: 0, bottom: bottom, trailing: 0))
            .listRowSeparator(.hidden)
    }
}

/// The last row of a list ("Add section", "Add experience"): a plain plus and the words at Title 2 in
/// Prep Cyan, in the Row v2 height.
struct ResumeAddLabel: View {
    let title: String

    var body: some View {
        HStack(spacing: Space.base) {
            Image(systemName: "plus")
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(.iconMuted)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(verbatim: title)
                .textStyle(.title)
                .foregroundStyle(.brand)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
    }
}
