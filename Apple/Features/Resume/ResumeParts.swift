import SwiftUI

// The Resume Builder's shared pieces of the 2026-10-29 redesign (Figma "Redesign · Resume"): a
// Title 1 section heading with an optional trailing action, and the menu row
// (a title, its value and a down chevron) that opens a system menu. Kept here, in the feature,
// so the editor's screens read the same.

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
