import SwiftUI

/// "Preparing for [role]" (src/components/shared/RolePicker.tsx), on the pages it tailors
/// (Progress, Questions, AI Coach, Study, Mock). It's one setting for the whole app: changing it on
/// any page changes it everywhere, since it writes `RoleStore.shared`'s role, which every page reads.
///
/// The web's control: the muted 12 px words "Preparing for", then a select named "Role" (44 pt
/// tall) whose options are the six roles, the current one checked.
///
/// Styles, by where the page puts it:
/// - `.automatic` (the default): the web's control at regular width (iPad and Mac, Laptop L); on
///   iPhone, where the pages carry it in the navigation bar, `.toolbar`.
/// - `.field`: the words and the select on one line, the select taking the rest of the row on
///   iPhone (the Question Bank's phone header, `.question-bank-header .role-picker`).
/// - `.stacked`: the words above the select (the web's phone `.role-picker` grid, 6 px gap).
/// - `.toolbar`: for a navigation bar item: the role and its chevron as the item's label, the
///   system drawing the bar's glass; "Preparing for" leads on iPad and Mac and is the menu's
///   heading on iPhone, as the web drops the words on narrow screens.
///
/// iPhone, what moved and why: in the navigation bar (`.toolbar`) the select gives way to the bar's
/// own item, since a control inside the bar's glass would be a second frame; the words stay as the
/// menu's heading. In the page (`.field`, `.stacked`) nothing moved: the words, then the select,
/// 44 pt tall. At accessibility sizes `.field` stacks as `.stacked` does.
/// iPad and Mac: `.field`, the words beside the select, both at their own width.
///
/// Native touches:
/// - The select is the system's (a menu picker: on iOS 26 the menu button with the current role
///   and up-down chevrons in the app's tint, on macOS 26 the pop-up button), which draws its own
///   hover and keyboard focus; its list is the system menu, the current role checked, as the web's
///   select opens the system's list.
/// - A selection tap (`.sensoryFeedback(.selection)`) when the student picks another role here.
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

    /// The system's select, named "Role" (its words are drawn beside or above it). It takes the rest
    /// of the row on phones and keeps the web's 44 pt touch height on iPhone and iPad.
    private var select: some View {
        rolePicker
            .systemSelect()
            .frame(maxWidth: isRegularWidth ? nil : .infinity, alignment: .leading)
            .help(Text("Preparing for \(roleStore.role)"))
    }

    /// The six roles, the current one checked. Picking another sets the app's role and taps.
    private var rolePicker: some View {
        Picker("Role", selection: Binding(get: { roleStore.role }, set: { next in
            guard next != roleStore.role else { return }
            roleStore.setRole(next)
            picks += 1
        })) {
            ForEach(Curriculum.ROLES, id: \.self) { role in
                Text(verbatim: role).tag(role)
            }
        }
    }

    // MARK: In a navigation bar

    private var toolbarMenu: some View {
        SwiftUI.Menu {
            // The six roles under "Preparing for", the current one checked.
            SwiftUI.Section("Preparing for") {
                rolePicker
                    .pickerStyle(.inline)
                    .labelsHidden()
            }
        } label: {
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
