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

    /// iPad and Mac have room for the web's "Preparing for" before the role; an iPhone's toolbar
    /// shows the role alone and keeps "Preparing for" as the menu's heading.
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
                Picker("Role", selection: Binding(get: { roleStore.role }, set: { roleStore.setRole($0) })) {
                    ForEach(Curriculum.ROLES, id: \.self) { role in
                        Text(verbatim: role).tag(role)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
        } label: {
            HStack(spacing: 6) {
                if showsPrefix {
                    Text("Preparing for")
                        .textStyle(.caption)
                        .foregroundStyle(.muted)
                }
                Text(verbatim: roleStore.role)
                    .textStyle(showsPrefix ? .label : .body)
                    .foregroundStyle(.inkStrong)
                Image(systemName: "chevron.down")
                    .imageScale(.small)
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            }
            .lineLimit(1)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            // Bars don't grow past the largest standard size; the large content viewer shows the
            // whole label at accessibility sizes, as system bar items do.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .menuIndicator(.hidden)
        .accessibilityLabel("Role")
        .accessibilityValue(Text(verbatim: roleStore.role))
        #if os(iOS)
        .accessibilityShowsLargeContentViewer {
            SwiftUI.Label {
                Text(verbatim: "Preparing for \(roleStore.role)")
            } icon: {
                Image(systemName: "target")
            }
        }
        #endif
        .help(Text(verbatim: "Preparing for \(roleStore.role)"))
        .sensoryFeedback(.selection, trigger: roleStore.role)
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
