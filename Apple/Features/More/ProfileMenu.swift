import SwiftUI

// src/components/sidebar/ProfileMenu.tsx (SD-01 to SD-09). The student: their initials, name and
// role, then the card "Profile and settings" in the web's order: the large avatar and name; the
// details (Preparing for {role} · {depth}, the interview line once a date is set on Progress,
// Joined {month}, the school); "Preparing for" with its sub line and the six roles as radios;
// "Depth" with Focused and Comprehensive and their descriptions; the "Dark theme" switch. The
// sizes are the web's px (index.css .profile-card, .profile-option), scaled with Dynamic Type.
//
// - `ProfileMenu`: the button at the foot of the iPad and Mac sidebar (the web at Laptop L). It
//   opens `ProfileCard` in a popover above it; the system gives Escape, outside clicks and the
//   return of focus to the button, and the card moves focus to the role picked, as the web's does.
// - `ProfileCard`: the web's card on its own, for that popover and the Mac Settings window.
// - `ProfileSections`: the same pieces as `Form` sections, for the iPhone More tab.
//
// Native only: on iOS the card also ends with a "Gateway" row that opens GatewaySettingsView in a
// sheet. The card shows on iOS only from the iPad sidebar, and the iPad has neither the iPhone's
// More tab nor the Mac's Settings window, so without it an iPad could never set the gateway.
//
// iPhone, against the web at 375 px: the web's full-screen profile sheet (opened from the menu's
// footer button, closed with "Close profile") is the More tab's profile sections, so there is no
// button to open it and no Close: the tab bar is the way in and out (SD-09). The card's sections
// become grouped sections in More's list, in the same order with the same copy, radios and switch.

/// The sidebar footer's profile button and its card.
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
                        .font(ProfileFont.medium(13, .footnote))
                        .foregroundStyle(.inkStrong)
                    Text(roleStore.role)
                        .font(ProfileFont.regular(12, .caption))
                        .foregroundStyle(.muted)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.up")
                    .font(.system(size: 13, weight: .medium))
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
        .accessibilityValue(open ? "Expanded" : "Collapsed")
        .popover(isPresented: $open, arrowEdge: .top) {
            ProfileCard(focusesRole: true)
                .frame(minWidth: 300, idealWidth: 320, minHeight: 420, idealHeight: 640)
                .presentationCompactAdaptation(.popover)
        }
    }
}

/// The web's "Profile and settings" card: the sidebar's popover and the Mac Settings window.
struct ProfileCard: View {
    /// Opening moves keyboard focus to the role picked, as the web's card does.
    var focusesRole = false

    @Environment(LearnerStore.self) private var learnerStore
    #if os(iOS)
    /// The Gateway settings sheet (iPad only, below).
    @State private var gatewayOpen = false
    #endif

    init(focusesRole: Bool = false) {
        self.focusesRole = focusesRole
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ProfileIdentity(name: Student.studentName(learnerStore.learner.name))
                ProfileDetails()
                    .padding(.top, 14)
                section {
                    ProfileRoleOptions(focusesRole: focusesRole)
                }
                section {
                    ProfileDepthOptions()
                }
                section {
                    ProfileThemeSwitch()
                }
                #if os(iOS)
                // Native only, below the web's rows: on iOS this card shows only from the iPad
                // sidebar, which has no More tab and no Settings window, so the gateway's settings
                // open from here (the iPhone has its More row, the Mac its Settings tab).
                section {
                    ProfileGatewayRow { gatewayOpen = true }
                }
                .sheet(isPresented: $gatewayOpen) {
                    NavigationStack {
                        GatewaySettingsView()
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button("Done") { gatewayOpen = false }
                                }
                            }
                    }
                    .presentationSizing(.form)
                }
                #endif
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 18)
        }
        .background(.surface)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Profile and settings")
    }

    /// `.profile-card-section`: 14 above a card-border rule, 14 below it.
    private func section<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.top, 14)
            .overlay(alignment: .top) { Rectangle().fill(.cardBorder).frame(height: 1) }
            .padding(.top, 14)
    }
}

/// The card's pieces as `Form` sections, for the iPhone More tab.
struct ProfileSections: View {
    var focusesRole = false

    @Environment(LearnerStore.self) private var learnerStore

    var body: some View {
        SwiftUI.Section {
            ProfileIdentity(name: Student.studentName(learnerStore.learner.name))
            ProfileDetails()
        }
        .listRowBackground(Color(Token.surface))

        SwiftUI.Section {
            ProfileRoleOptions(focusesRole: focusesRole)
        }
        .listRowBackground(Color(Token.surface))

        SwiftUI.Section {
            ProfileDepthOptions()
        }
        .listRowBackground(Color(Token.surface))

        SwiftUI.Section {
            ProfileThemeSwitch()
        }
        .listRowBackground(Color(Token.surface))
    }
}

// MARK: - Pieces

/// The web's exact px sizes in Inter, scaled with Dynamic Type.
private enum ProfileFont {
    static func regular(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom(TextStyle.Weight.regular.postScriptName, size: size, relativeTo: style)
    }
    static func medium(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom(TextStyle.Weight.medium.postScriptName, size: size, relativeTo: style)
    }
    static func semibold(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom(TextStyle.Weight.semibold.postScriptName, size: size, relativeTo: style)
    }
}

/// The large avatar and the name; stacked at accessibility sizes.
private struct ProfileIdentity: View {
    let name: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            ProfileAvatar(name: name, large: true)
            Text(name)
                .font(ProfileFont.semibold(16, .callout))
                .foregroundStyle(.inkStrong)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Preparing for {role} · {depth}, the interview line once a date is set, Joined, the school.
private struct ProfileDetails: View {
    @Environment(RoleStore.self) private var roleStore
    @Environment(GoalsStore.self) private var goalsStore

    var body: some View {
        let depthLabel = RoleStore.DEPTHS.first { $0.id == roleStore.depth }?.label ?? ""
        let goals = goalsStore.goals
        VStack(alignment: .leading, spacing: 8) {
            detail("target", "Preparing for \(roleStore.role) · \(depthLabel)")
            if let date = goals.interviewDate {
                detail("calendar.badge.clock", GoalsStore.interviewLine(date, goals.bank))
            }
            detail("calendar", "Joined \(Student.STUDENT_JOINED)")
            detail("graduationcap", Student.STUDENT_SCHOOL)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func detail(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(.iconMuted)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(text)
                .font(ProfileFont.regular(14, .subheadline))
                .foregroundStyle(.cardBody)
        }
    }
}

/// "Preparing for": the six roles as the web's radios (the app's one role setting).
private struct ProfileRoleOptions: View {
    var focusesRole = false
    @Environment(RoleStore.self) private var roleStore
    @FocusState private var focused: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProfileHeading("Preparing for")
            Text("Questions, your plan and Progress follow this role.")
                .font(ProfileFont.regular(13, .footnote))
                .foregroundStyle(.muted)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Curriculum.ROLES, id: \.self) { role in
                    ProfileOption(checked: role == roleStore.role) {
                        roleStore.setRole(role)
                    } label: {
                        Text(role)
                    }
                    .focused($focused, equals: role)
                }
            }
            .padding(.top, 8)
        }
        .sensoryFeedback(.selection, trigger: roleStore.role)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Preparing for")
        .task { if focusesRole, focused == nil { focused = roleStore.role } }
    }
}

/// "Depth": Focused or Comprehensive, each with its description.
private struct ProfileDepthOptions: View {
    @Environment(RoleStore.self) private var roleStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProfileHeading("Depth")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(RoleStore.DEPTHS, id: \.id) { depth in
                    ProfileOption(checked: depth.id == roleStore.depth) {
                        roleStore.setDepth(depth.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(depth.label)
                            Text(depth.detail)
                                .font(ProfileFont.regular(13, .footnote))
                                .foregroundStyle(.muted)
                        }
                        .padding(.vertical, 6)
                    }
                }
            }
            .padding(.top, 8)
        }
        .sensoryFeedback(.selection, trigger: roleStore.depth)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Depth")
    }
}

/// "Dark theme" with the web's switch: the knob carries a sun or a moon. Until the student picks,
/// it shows the system's appearance (theme.ts reads the `dark` class index.html set from it).
private struct ProfileThemeSwitch: View {
    @Environment(AppearanceStore.self) private var appearance
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = appearance.theme.map { $0 == .dark } ?? (colorScheme == .dark)
        Toggle(isOn: Binding(get: { dark }, set: { appearance.setTheme($0 ? .dark : .light) })) {
            ProfileHeading("Dark theme")
        }
        .toggleStyle(ThemeSwitchStyle())
        .sensoryFeedback(.selection, trigger: dark)
    }
}

#if os(iOS)
/// "Gateway" on the iPad's profile card: the section title's type, the More row's network icon, and
/// a chevron, as a 44 pt row that opens the gateway's settings.
private struct ProfileGatewayRow: View {
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                Image(systemName: "network")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(.iconMuted)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                ProfileHeading("Gateway")
                    .accessibilityRemoveTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.iconMuted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel("Gateway")
    }
}
#endif

/// A card section's title: 14 px semibold Ink Strong.
private struct ProfileHeading: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(ProfileFont.semibold(14, .subheadline))
            .foregroundStyle(.inkStrong)
            .accessibilityAddTraits(.isHeader)
    }
}

/// `.profile-option`: a 16 pt radio in Bankers' Green and its label at 14.5 px, Ink Strong and
/// medium when checked; 44 pt tall, the row lit on hover.
private struct ProfileOption<Content: View>: View {
    let checked: Bool
    let action: () -> Void
    let label: Content
    @State private var hovering = false

    init(checked: Bool, action: @escaping () -> Void, @ViewBuilder label: () -> Content) {
        self.checked = checked
        self.action = action
        self.label = label()
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().strokeBorder(checked ? Color.brand : Color.controlBorder, lineWidth: checked ? 5 : 1)
                }
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
                label
                    .font(checked ? ProfileFont.medium(14.5, .subheadline) : ProfileFont.regular(14.5, .subheadline))
                    .foregroundStyle(checked ? Color.inkStrong : Color.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 8)
            .frame(minHeight: 44)
            .background(Color(Token.row).opacity(hovering ? 1 : 0), in: .rect(cornerRadius: 6))
            .contentShape(.rect(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -8)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(checked ? [.isButton, .isSelected] : .isButton)
    }
}

/// The web's 36 × 20 track (Bankers' Green on, Tab off) with a 16 pt Surface knob holding a sun
/// or moon, in a 44 pt target.
private struct ThemeSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 12) {
                configuration.label
                    .accessibilityHidden(true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Capsule()
                    .fill(configuration.isOn ? Color.brand : Color.tab)
                    .frame(width: 36, height: 20)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Image(systemName: configuration.isOn ? "moon.fill" : "sun.max.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.iconMuted)
                            .frame(width: 16, height: 16)
                            .background(.surface, in: .circle)
                            .padding(2)
                    }
                    .motion(Motion.control, value: configuration.isOn)
                    .frame(width: 44, height: 44, alignment: .trailing)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dark theme")
        .accessibilityValue(configuration.isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}

/// The student's initials in a Tab-colored circle; decorative, since the name sits beside it.
private struct ProfileAvatar: View {
    let name: String
    var large = false
    @ScaledMetric(relativeTo: .caption) private var small: CGFloat = 32
    @ScaledMetric(relativeTo: .body) private var big: CGFloat = 40

    var body: some View {
        let size = large ? big : small
        Text(Student.initials(name))
            .font(large ? ProfileFont.semibold(14, .subheadline) : ProfileFont.semibold(12, .caption))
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
        .frame(width: 320, height: 640)
        .environment(RoleStore(defaults: nil))
        .environment(GoalsStore(defaults: nil))
        .environment(LearnerStore(defaults: nil))
        .environment(AppearanceStore(defaults: nil))
}

#Preview("More sections") {
    Form { ProfileSections() }
        .formStyle(.grouped)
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