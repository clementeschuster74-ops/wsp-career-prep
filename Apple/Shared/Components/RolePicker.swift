import SwiftUI

/// "Preparing for [role]" (src/components/shared/RolePicker.tsx), in the toolbar of the pages it
/// tailors (Progress, Questions, AI Coach, Mock). It's one setting for the whole app: changing it on
/// any page changes it everywhere, since it writes `RoleStore.shared`'s role, which every page reads.
///
/// Native form of the web's labelled select: a toolbar menu whose label is the current role and
/// whose items are the six roles under a "Preparing for" heading, the current one checked. The
/// system draws the toolbar's glass, so the label has no pill of its own. Place it with
/// `.toolbar { ToolbarItem(placement: .primaryAction) { RolePicker() } }`.
struct RolePicker: View {
    @Environment(RoleStore.self) private var roleStore
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    /// Counts this picker's own choices, so a role changed elsewhere (the profile menu, which has
    /// its own haptic) doesn't tap twice.
    @State private var picks = 0

    /// iPad and Mac have room for the web's "Preparing for" before the role; an iPhone's toolbar
    /// shows the role alone (the web drops the words on narrow screens too) and keeps
    /// "Preparing for" as the menu's heading.
    private var showsPrefix: Bool {
        #if os(iOS)
        sizeClass != .compact
        #else
        true
        #endif
    }

    var body: some View {
        SwiftUI.Menu {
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
        } label: {
            label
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
        .sensoryFeedback(.selection, trigger: picks)
    }

    /// One `Text` rather than a stack: menu labels on the Mac keep only text and images, so a stack
    /// of views could lose the role. The web's 13px medium role (16px on phones) after the muted
    /// 12px words, with its chevron. Styles have no tracking at these sizes, so the fonts carry
    /// everything `.textStyle` would.
    private var label: Text {
        let style: TextStyle = showsPrefix ? .label : .body
        let role = Text(verbatim: roleStore.role)
            .font(style.font)
            .foregroundStyle(.inkStrong)
        let chevron = Text(Image(systemName: "chevron.down"))
            .font(style.font)
            .foregroundStyle(.iconMuted)
        guard showsPrefix else { return Text("\(role) \(chevron)") }
        let prefix = Text("Preparing for")
            .font(TextStyle.caption.font)
            .foregroundStyle(.muted)
        return Text("\(prefix) \(role) \(chevron)")
    }
}

#Preview {
    NavigationStack {
        Color.clear
            .background(.page)
            .navigationTitle("Questions")
            .toolbar {
                ToolbarItem(placement: .primaryAction) { RolePicker() }
            }
    }
    .environment(RoleStore(defaults: nil))
}
