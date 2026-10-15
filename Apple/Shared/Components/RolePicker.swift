import SwiftUI

/// "Preparing for [role]" (src/components/shared/RolePicker.tsx), on the pages it tailors
/// (Progress, Questions, AI Coach, Study, Mock). It's one setting for the whole app: changing it on
/// any page changes it everywhere, since it writes `RoleStore.shared`'s role, which every page reads.
///
/// The web's control: the muted 12 px words "Preparing for", then a bordered select (44 pt tall,
/// Surface, Control Border, 8 pt radius, the role 13 px medium Ink Strong, a 16 pt chevron at the
/// right, Row Tint under the pointer) named "Role". The select's option list is the system menu it
/// opens, the six roles under a "Preparing for" heading, the current one checked.
///
/// Styles, by where the page puts it:
/// - `.automatic` (the default): the web's control at regular width (iPad and Mac, Laptop L); on
///   iPhone, where the pages carry it in the navigation bar, `.toolbar`.
/// - `.field`: the web's control on one line, the select taking the rest of the row on iPhone (the
///   Question Bank's phone header, `.question-bank-header .role-picker`).
/// - `.stacked`: the words above a full-width select (the web's phone `.role-picker` grid, 6 px gap).
/// - `.toolbar`: for a navigation bar item: the role and its chevron as the item's label, the
///   system drawing the bar's glass (no box of its own); "Preparing for" leads on iPad and Mac and
///   is the menu's heading on iPhone, as the web drops the words on narrow screens.
///
/// iPhone, what moved and why: in the navigation bar (`.toolbar`) the bordered box gives way to the
/// bar's own item, since a box inside the bar's glass would be a second frame; the words stay as
/// the menu's heading. In the page (`.field`, `.stacked`) nothing moved: it is the web's phone
/// control with its 16 px select text. At accessibility sizes `.field` stacks as `.stacked` does.
///
/// Native touches:
/// - The role list is the system menu (on iOS 26 and macOS 26 its glass), the current role checked,
///   as the web's select opens the system's list.
/// - A selection tap (`.sensoryFeedback(.selection)`) when the student picks another role here.
/// - Hover on iPad and Mac: Row Tint on the box, as the web's `hover:bg-row` (at once, no fade).
/// - In a navigation bar, the system's bar item and its glass; the large content viewer shows the
///   whole "Preparing for [role]" at accessibility sizes.
struct RolePicker: View {
    enum Style: Sendable {
        case automatic, field, stacked, toolbar
    }

    let style: Style

    init(_ style: Style = .automatic) {
        self.style = style
    }

    @Environment(RoleStore.self) private var roleStore
    @Environment(\.isRegularWidth) private var isRegularWidth
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Counts this picker's own choices, so a role changed elsewhere (the profile menu, which has
    /// its own haptic) doesn't tap twice.
    @State private var picks = 0

    private var resolved: Style { Self.resolve(style, regularWidth: isRegularWidth) }

    /// `.automatic` is the web's control where the page draws it (iPad and Mac) and the navigation
    /// bar's item on iPhone, where the pages carry it in the bar; the others are what they say.
    nonisolated static func resolve(_ style: Style, regularWidth: Bool) -> Style {
        guard style == .automatic else { return style }
        return regularWidth ? .field : .toolbar
    }

    var body: some View {
        Group {
            switch resolved {
            case .toolbar: toolbarMenu
            case .stacked: stacked
            default:
                if typeSize.isAccessibilitySize { stacked } else { inline }
            }
        }
        .sensoryFeedback(.selection, trigger: picks)
    }

    // MARK: The web's control

    private var inline: some View {
        HStack(spacing: isRegularWidth ? 8 : 10) {
            words
            select
        }
        .frame(maxWidth: isRegularWidth ? nil : .infinity, alignment: .leading)
        .fixedSize(horizontal: isRegularWidth, vertical: false)
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 6) {
            words
            select
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// `text-[12px] text-muted`; the select is named "Role", so VoiceOver skips the words.
    private var words: some View {
        Text("Preparing for")
            .font(.custom(TextStyle.Weight.regular.postScriptName, size: 12, relativeTo: .caption))
            .foregroundStyle(.muted)
            .lineLimit(1)
            .fixedSize()
            .accessibilityHidden(true)
    }

    /// The bordered select. Phones set the select's text at 16 px, as the web does under 700 px.
    private var select: some View {
        let size: CGFloat = isRegularWidth ? 13 : 16
        return SwiftUI.Menu { options } label: {
            SelectBox(role: roleStore.role, size: size, fill: !isRegularWidth)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        // The box draws DESIGN.md's ring itself (SelectBox), in place of the system's.
        .focusEffectDisabled()
        .accessibilityLabel("Role")
        .accessibilityValue(Text(verbatim: roleStore.role))
        .help(Text("Preparing for \(roleStore.role)"))
    }

    /// The six roles under "Preparing for", the current one checked.
    private var options: some View {
        SwiftUI.Section("Preparing for") {
            Picker("Role", selection: Binding(get: { roleStore.role }, set: { next in
                guard next != roleStore.role else { return }
                roleStore.setRole(next)
                picks += 1
            })) {
                ForEach(Curriculum.ROLES, id: \.self) { role in
                    Text(verbatim: role).tag(role)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
    }

    // MARK: In a navigation bar

    private var toolbarMenu: some View {
        SwiftUI.Menu { options } label: {
            toolbarLabel
                .lineLimit(1)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                // Bars don't grow past the largest standard size; the large content viewer shows
                // the whole label at accessibility sizes, as system bar items do.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .menuIndicator(.hidden)
        .accessibilityLabel("Role")
        .accessibilityValue(Text(verbatim: roleStore.role))
        #if os(iOS)
        .accessibilityShowsLargeContentViewer {
            SwiftUI.Label {
                Text("Preparing for \(roleStore.role)")
            } icon: {
                Image(systemName: "target")
            }
        }
        #endif
        .help(Text("Preparing for \(roleStore.role)"))
    }

    /// One `Text` rather than a stack: menu labels on the Mac keep only text and images, so a stack
    /// of views could lose the role. The role 13 px medium (16 px on phones) after the muted 12 px
    /// words, with its chevron.
    private var toolbarLabel: Text {
        let font = Font.custom(TextStyle.Weight.medium.postScriptName, size: isRegularWidth ? 13 : 16, relativeTo: .footnote)
        let role = Text(verbatim: roleStore.role)
            .font(font)
            .foregroundStyle(.inkStrong)
        let chevron = Text(Image(systemName: "chevron.down"))
            .font(font)
            .foregroundStyle(.iconMuted)
        guard isRegularWidth else { return Text("\(role) \(chevron)") }
        let prefix = Text("Preparing for")
            .font(.custom(TextStyle.Weight.regular.postScriptName, size: 12, relativeTo: .caption))
            .foregroundStyle(.muted)
        return Text("\(prefix) \(role) \(chevron)")
    }
}

/// The select's box: `min-h-11 rounded-lg border border-control-border bg-surface py-2 pr-9 pl-3`,
/// the role `font-medium text-ink-strong leading-5`, the chevron 16 pt at `right-2.5`, Row Tint
/// under the pointer (no transition, as the web's select has none), and with keyboard focus the
/// web's `:focus-visible` ring: 2 pt Focus, 3 pt outside. `fill` stretches it over the rest of the
/// row (phones).
private struct SelectBox: View {
    let role: String
    let size: CGFloat
    let fill: Bool
    @State private var hovering = false
    /// The menu's focus: the box is its label.
    @Environment(\.isFocused) private var focused
    @ScaledMetric(relativeTo: .footnote) private var chevron: CGFloat = 16

    var body: some View {
        Text(verbatim: role)
            .font(.custom(TextStyle.Weight.medium.postScriptName, size: size, relativeTo: .footnote))
            .foregroundStyle(.inkStrong)
            .lineLimit(1)
            .frame(maxWidth: fill ? .infinity : nil, alignment: .leading)
            .padding(.leading, 12)
            .padding(.trailing, 10 + chevron + 10)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .overlay(alignment: .trailing) {
                Image(systemName: "chevron.down")
                    .font(.system(size: chevron * 0.75, weight: .medium))
                    .frame(width: chevron, height: chevron)
                    .foregroundStyle(.iconMuted)
                    .padding(.trailing, 10)
                    .accessibilityHidden(true)
            }
            .background(hovering ? Color.row : .surface, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.controlBorder))
            .overlay { if focused { RoundedRectangle(cornerRadius: 11).strokeBorder(.focus, lineWidth: 2).padding(-5) } }
            .contentShape(RoundedRectangle(cornerRadius: 8))
            .onHover { hovering = $0 }
    }
}

#Preview {
    NavigationStack {
        VStack(alignment: .leading, spacing: 24) {
            RolePicker(.field)
            RolePicker(.stacked)
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.page)
        .navigationTitle("Questions")
        .toolbar {
            ToolbarItem(placement: .primaryAction) { RolePicker(.toolbar) }
        }
    }
    .environment(RoleStore(defaults: nil))
}
