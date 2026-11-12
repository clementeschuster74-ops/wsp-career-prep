import SwiftUI

// The Resume Builder's shared pieces of the 2026-10-29 redesign (Figma "Redesign · Resume"): a
// Title 1 section heading with an optional trailing action. Kept here, in the feature, so the
// editor's screens read the same; the menu row is the shared `MenuRow`.

/// A section heading at Title 1 with an optional trailing tertiary action ("Add", "Edit"):
/// 40 above, 12 below, as the redesign's headings are.
struct ResumeHeading: View {
    let title: String
    var action: (title: String, run: () -> Void)?
    /// What VoiceOver calls the action ("Add bullet"), when "Add" alone would not say enough.
    var actionLabel: String?
    /// The action as a glyph in place of its word (a plus for Add: owner, 2026-11-11).
    var actionIcon: String?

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
            if let action, let actionIcon {
                Button(action: action.run) {
                    Image(icon: actionIcon)
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(.brand)
                        // The glyph stands on the card's trailing edge, as the heading on its leading one.
                        .frame(width: 44, height: 44, alignment: .trailing)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(actionLabel ?? action.title)
            } else if let action {
                Button(action.title, action: action.run)
                    .pillButton(.tertiary)
                    .accessibilityLabel(actionLabel ?? action.title)
            }
        }
        .textCase(nil)
        .resumeHeaderInset()
    }
}

extension View {
    /// A grouped list's section heading, pulled out to the card's edge (the system sets it 16 pt in),
    /// so it stands on the page gutter as in the redesign.
    func resumeHeaderInset() -> some View {
        padding(.horizontal, -Space.base)
    }

    /// A Form row with no card behind it (a heading, a button, the tabs) that spans the card's width.
    func resumeBareRow(top: CGFloat = 0, bottom: CGFloat = 0) -> some View {
        listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: top, leading: 0, bottom: bottom, trailing: 0))
            .listRowSeparator(.hidden)
    }
}

/// What the last checks flag on a field or bullet: one short line ("3 to fix") that opens to the
/// problems, beside the row's own action when it has one. The words being edited stay readable
/// (owner, 2026-11-11: paragraphs of amber under a bullet were impossible to read).
struct ResumeProblemLines<Accessory: View>: View {
    let problems: [String]
    /// What they are about, for VoiceOver ("Dates").
    var subject = ""
    @ViewBuilder var accessory: Accessory

    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            if problems.isEmpty {
                accessory
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.base) {
                        toggle
                        Spacer(minLength: 0)
                        accessory
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        toggle
                        accessory
                    }
                }
            }
            if open, !problems.isEmpty {
                ForEach(problems, id: \.self) { problem in
                    Text(verbatim: problem)
                        .textStyle(.callout)
                        .foregroundStyle(.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var toggle: some View {
        if !problems.isEmpty {
            Button {
                withAnimation(Motion.resolved(Motion.disclosure, reduceMotion: reduceMotion)) { open.toggle() }
            } label: {
                HStack(spacing: Space.hair) {
                    Text(verbatim: "\(problems.count) to fix")
                        .textStyle(.calloutMedium)
                    Image(icon: "lucide.chevron-down")
                        .font(.system(size: 13, weight: .semibold))
                        .rotationEffect(.degrees(open ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(.shaky)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Text(verbatim: subject.isEmpty ? "\(problems.count) to fix" : "\(subject), \(problems.count) to fix"))
            .accessibilityValue(open ? "Expanded" : "Collapsed")
        }
    }
}

extension ResumeProblemLines where Accessory == EmptyView {
    init(problems: [String], subject: String = "") {
        self.init(problems: problems, subject: subject) { EmptyView() }
    }
}

/// The last row of a list ("Add section", "Add experience"): a plain plus and the words at Title 2 in
/// Prep Cyan, in the Row v2 height.
struct ResumeAddLabel: View {
    let title: String

    var body: some View {
        HStack(spacing: Space.base) {
            Image(icon: "lucide.plus")
                .font(.system(size: 20, weight: .semibold))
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
