import SwiftUI

/// src/components/sidebar/ProfileMenu.tsx. The student: their initials, name and role, with what
/// they're preparing for (the role and depth, and the interview once it's set on Progress), when
/// they joined and their school, the role to switch to (the app's one role setting, as on
/// Progress), how deep to go (Focused or Comprehensive, see Relevance) and the appearance.
///
/// - `ProfileMenu`: the button at the foot of the iPad and Mac sidebar; it opens `ProfileCard` in a
///   popover above it (the system gives Escape, outside clicks and the return of focus).
/// - `ProfileCard`: the profile and settings on their own, for that popover and the Mac Settings
///   window.
/// - `ProfileSections`: the same sections without a container, so the iPhone More tab can put
///   them in its own `Form` (the web's full-screen card on phones).
struct ProfileMenu: View {
    @Environment(RoleStore.self) private var roleStore
    @Environment(LearnerStore.self) private var learnerStore
    @State private var open = false
    @State private var hovering = false

    var body: some View {
        let name = Student.studentName(learnerStore.learner.name)
        Button {
            open.toggle()
        } label: {
            HStack(spacing: 10) {
                ProfileAvatar(name: name)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name)
                        .textStyle(.label)
                        .foregroundStyle(.inkStrong)
                    Text(roleStore.role)
                        .textStyle(.caption)
                        .foregroundStyle(.muted)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.up")
                    .imageScale(.small)
                    .foregroundStyle(.iconMuted)
                    .rotationEffect(.degrees(open ? 0 : 180))
                    .motion(Motion.control, value: open)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(minHeight: 48)
            .background(Color(Token.row).opacity(open || hovering ? 1 : 0), in: .rect(cornerRadius: 12))
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .motion(Motion.feedback, value: hovering)
        .accessibilityLabel("\(name), \(roleStore.role): profile and settings")
        .popover(isPresented: $open, arrowEdge: .top) {
            ProfileCard(focusesRole: true)
                .frame(minWidth: 300, idealWidth: 340, minHeight: 420, idealHeight: 640)
                .presentationCompactAdaptation(.popover)
        }
    }
}

/// The profile and settings as one scrolling page: the sidebar's popover and the Mac Settings
/// window.
struct ProfileCard: View {
    /// Opening moves keyboard focus to the role picked, as the web's card does.
    var focusesRole = false

    var body: some View {
        Form {
            ProfileSections(focusesRole: focusesRole)
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(.page)
    }
}

/// Who the student is, then Preparing for, Depth and Appearance, as `Form` sections.
struct ProfileSections: View {
    var focusesRole = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(RoleStore.self) private var roleStore
    @Environment(GoalsStore.self) private var goalsStore
    @Environment(LearnerStore.self) private var learnerStore
    @Environment(AppearanceStore.self) private var appearance
    @FocusState private var roleFocused: Bool

    var body: some View {
        let name = Student.studentName(learnerStore.learner.name)
        let depthLabel = RoleStore.DEPTHS.first { $0.id == roleStore.depth }?.label ?? ""
        let goals = goalsStore.goals

        SwiftUI.Section {
            identity(name)
            detail("target", "Preparing for \(roleStore.role) · \(depthLabel)")
            if let date = goals.interviewDate {
                detail("calendar.badge.clock", GoalsStore.interviewLine(date, goals.bank))
            }
            detail("calendar", "Joined \(Student.STUDENT_JOINED)")
            detail("graduationcap", Student.STUDENT_SCHOOL)
        }
        .listRowBackground(Color(Token.surface))

        SwiftUI.Section {
            Picker("Preparing for", selection: Binding(get: { roleStore.role }, set: { roleStore.setRole($0) })) {
                ForEach(Curriculum.ROLES, id: \.self) { role in
                    Text(role)
                        .textStyle(.body)
                        .foregroundStyle(.ink)
                        .tag(role)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            .focused($roleFocused)
            .task { if focusesRole { roleFocused = true } }
            .sensoryFeedback(.selection, trigger: roleStore.role)
        } header: {
            heading("Preparing for")
        } footer: {
            Text("Questions, your plan and Progress follow this role.")
                .textStyle(.label)
                .foregroundStyle(.muted)
        }
        .listRowBackground(Color(Token.surface))

        SwiftUI.Section {
            Picker("Depth", selection: Binding(get: { roleStore.depth }, set: { roleStore.setDepth($0) })) {
                ForEach(RoleStore.DEPTHS, id: \.id) { depth in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(depth.label)
                            .textStyle(.body)
                            .foregroundStyle(.ink)
                        Text(depth.detail)
                            .textStyle(.label)
                            .foregroundStyle(.muted)
                    }
                    .padding(.vertical, 4)
                    .tag(depth.id)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            .sensoryFeedback(.selection, trigger: roleStore.depth)
        } header: {
            heading("Depth")
        }
        .listRowBackground(Color(Token.surface))

        SwiftUI.Section {
            Picker("Appearance", selection: Binding(get: { appearance.theme }, set: { appearance.setTheme($0) })) {
                Text("System").tag(AppearanceStore.Theme?.none)
                Text("Light").tag(AppearanceStore.Theme?.some(.light))
                Text("Dark").tag(AppearanceStore.Theme?.some(.dark))
            }
            .pickerStyle(.inline)
            .labelsHidden()
            .textStyle(.body)
            .foregroundStyle(.ink)
            .sensoryFeedback(.selection, trigger: appearance.theme)
        } header: {
            heading("Appearance")
        }
        .listRowBackground(Color(Token.surface))
    }

    /// The avatar and name; side by side, stacked at accessibility sizes.
    private func identity(_ name: String) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            ProfileAvatar(name: name, large: true)
            Text(name)
                .textStyle(.title)
                .foregroundStyle(.inkStrong)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// One line about the student, with a muted icon.
    private func detail(_ symbol: String, _ text: String) -> some View {
        SwiftUI.Label {
            Text(text)
                .textStyle(.body)
                .foregroundStyle(.cardBody)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(.iconMuted)
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .textStyle(.label)
            .foregroundStyle(.inkStrong)
            .textCase(nil)
    }
}

/// The student's initials in a circle; decorative, since the name sits beside it.
private struct ProfileAvatar: View {
    let name: String
    var large = false
    @ScaledMetric(relativeTo: .caption) private var small: CGFloat = 32
    @ScaledMetric(relativeTo: .body) private var big: CGFloat = 40

    var body: some View {
        let size = large ? big : small
        Text(Student.initials(name))
            .textStyle(large ? .label : .caption)
            .foregroundStyle(.inkStrong)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: size, height: size)
            .background(.tab, in: .circle)
            .accessibilityHidden(true)
    }
}

#Preview("Profile and settings") {
    ProfileCard()
        .environment(RoleStore(defaults: nil))
        .environment(GoalsStore(defaults: nil))
        .environment(LearnerStore(defaults: nil))
        .environment(AppearanceStore(defaults: nil))
}

#Preview("Sidebar button") {
    ProfileMenu()
        .padding()
        .frame(width: 280)
        .environment(RoleStore(defaults: nil))
        .environment(GoalsStore(defaults: nil))
        .environment(LearnerStore(defaults: nil))
        .environment(AppearanceStore(defaults: nil))
}
