import SwiftUI

// src/components/sidebar/ProfileMenu.tsx (SD-01 to SD-09). The student: their initials, name and
// role, then the card "Profile and settings" in the web's order: the large avatar and name; the
// details (Preparing for {role} · {depth}, the interview line once a date is set on Progress,
// Joined {month}, the school); "Preparing for" with its sub line and the six roles; "Depth" with
// Focused and Comprehensive and their descriptions; "Dark theme". The type is the web's px
// (index.css .profile-card, .profile-option), scaled with Dynamic Type.
//
// - `ProfileMenu`: the button at the foot of the iPad and Mac sidebar (the web at Laptop L). It
//   opens `ProfileCard` in the system's popover above it; the system gives Escape, outside clicks
//   and the return of focus to the button, and the card moves focus to the role choice.
// - `ProfileCard`: the web's card on its own, for that popover and the Mac Settings window.
// - `ProfileButton`: the same button on iPhone, the initials alone at the trailing edge of every
//   tab root's bar (Home, Questions, AI Coach, Explore), opening the card's sections in a sheet.
// - `ProfileSections`: the same pieces as `Form` sections, for that sheet and the iPad card.
//
// Native only, after the web's sections (the spec's Profile sheet): "AI connection", the Gateway
// row (GatewaySettingsView: pushed in the iPhone sheet, a sheet from the iPad card; the Mac has its
// Settings tab), since the native app sets the gateway by hand; then "About", the web's own two
// notices word for word (CoachStart.tsx:321, Welcome.tsx:305) and nothing else (owner question H3).
//
// iPhone, against the web at 375 px: the web's footer button and its full-screen profile sheet
// (closed with "Close profile") become the initials in each tab root's bar and a system sheet,
// "Profile and settings", at the large detent with the system close button (clemente, 05:44Z: "a
// profile at the top"). The card's sections become grouped sections, in the same order with the
// same copy (SD-09); the role's sub line is the role section's footer. Home's role card opens
// `ProfileRoleChoice` alone in a sheet, so the app keeps one role picker.
// iPad: the popover holds the same sections (a list, so the choices are rows with the system
// checkmark). Mac: the web's card, its sections between hairlines, with the choices as the
// system's radio groups.
//
// Native touches: the system popover (Liquid Glass, no background of its own); the web's radios
// are the system's one-of choice (checkmark rows on iOS, radio groups on the Mac) and its switch
// the system toggle, tinted Bankers' Green; a selection haptic on each change.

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

/// The profile button as a tab root's bar item on iPhone: the initials alone, without the bar's
/// glass behind them.
struct ProfileBarItem: ToolbarContent {
    @ToolbarContentBuilder var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) { ProfileButton() }
            .sharedBackgroundVisibility(.hidden)
    }
}

/// iPhone: the web's profile button as the student's initials in a tab root's bar, opening Profile
/// and settings in a sheet: the card's sections, AI connection (the Gateway, pushed) and About.
struct ProfileButton: View {
    @Environment(RoleStore.self) private var roleStore
    @Environment(LearnerStore.self) private var learnerStore
    @State private var open = false

    var body: some View {
        let name = Student.studentName(learnerStore.learner.name)
        // The avatar alone, not a Label: a bar shows a Label's title when its icon isn't an image.
        Button {
            open = true
        } label: {
            ProfileAvatar(name: name)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(roleStore.role): profile and settings")
        .sheet(isPresented: $open) {
            NavigationStack {
                Form {
                    ProfileSections()
                    SwiftUI.Section {
                        NavigationLink {
                            GatewaySettingsView()
                        } label: {
                            Label {
                                ProfileHeading("Gateway")
                                    .accessibilityRemoveTraits(.isHeader)
                            } icon: {
                                Image(systemName: "network")
                                    .foregroundStyle(.iconMuted)
                            }
                        }
                    } header: {
                        ProfileHeading("AI connection").textCase(nil)
                    }
                    .listRowBackground(Color(Token.surface))
                    ProfileAbout()
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .background(.page)
                .navigationTitle("Profile and settings")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { open = false }
                            .accessibilityLabel("Close profile")
                    }
                }
            }
            .presentationDetents([.large])
        }
    }
}

/// The web's "Profile and settings" card: the sidebar's popover and the Mac Settings window. On the
/// iPad it is the profile's sections in a list (rows with the system checkmark need one); on the Mac the
/// web's card with the system's radio groups and toggle. The popover is the card, so it paints no
/// background of its own.
struct ProfileCard: View {
    /// Opening moves keyboard focus to the role choice, as the web's card does.
    var focusesRole = false

    #if os(iOS)
    /// The Gateway settings sheet (iPad only, below).
    @State private var gatewayOpen = false
    #else
    @Environment(LearnerStore.self) private var learnerStore
    #endif

    init(focusesRole: Bool = false) {
        self.focusesRole = focusesRole
    }

    var body: some View {
        #if os(iOS)
        Form {
            ProfileSections(focusesRole: focusesRole)
            // Native only, below the web's rows: on iOS this card shows only from the iPad
            // sidebar, which has no Settings window, so the gateway's settings open from here.
            SwiftUI.Section {
                ProfileGatewayRow { gatewayOpen = true }
            } header: {
                ProfileHeading("AI connection").textCase(nil)
            }
            .listRowBackground(Color(Token.surface))
            ProfileAbout()
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .sheet(isPresented: $gatewayOpen) {
            NavigationStack {
                GatewaySettingsView(paintsPage: false)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { gatewayOpen = false }
                        }
                    }
            }
            .presentationSizing(.form)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Profile and settings")
        #else
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ProfileIdentity(name: Student.studentName(learnerStore.learner.name))
                ProfileDetails()
                    .padding(.top, 14)
                section {
                    ProfileRoleChoice(focusesRole: focusesRole)
                }
                section {
                    ProfileDepthChoice()
                }
                section {
                    ProfileThemeToggle()
                }
                section {
                    ProfileAbout()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 18)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Profile and settings")
        #endif
    }

    #if os(macOS)
    /// `.profile-card-section`: 14 above a card-border rule, 14 below it.
    private func section<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 14)
            .overlay(alignment: .top) { Rectangle().fill(.cardBorder).frame(height: 1) }
            .padding(.top, 14)
    }
    #endif
}

/// The card's pieces as `Form` sections: the iPhone profile sheet and the iPad's card. "Preparing
/// for" and "Depth" are each a section of rows with the system checkmark under the web's heading.
struct ProfileSections: View {
    var focusesRole = false

    @Environment(LearnerStore.self) private var learnerStore

    var body: some View {
        SwiftUI.Section {
            ProfileIdentity(name: Student.studentName(learnerStore.learner.name))
            ProfileDetails()
        }
        .listRowBackground(Color(Token.surface))

        ProfileRoleChoice(focusesRole: focusesRole)

        ProfileDepthChoice()

        SwiftUI.Section {
            ProfileThemeToggle()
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

/// "Preparing for": the six roles as the system's one-of choice (the app's one role setting), also
/// the sheet Home's role card opens on iPhone (HomeParts), which is titled "Preparing for" itself,
/// so there the section has no heading (`titled: false`).
struct ProfileRoleChoice: View {
    var focusesRole = false
    var titled = true
    @Environment(RoleStore.self) private var roleStore

    var body: some View {
        ProfileChoice(
            title: "Preparing for",
            sub: "Questions, your plan and Progress follow this role.",
            selection: Binding(get: { roleStore.role }, set: { roleStore.setRole($0) }),
            focusesOnOpen: focusesRole,
            titled: titled
        ) {
            ForEach(Curriculum.ROLES, id: \.self) { role in
                Text(role)
                    .font(ProfileFont.regular(14.5, .subheadline))
                    .foregroundStyle(.ink)
                    .tag(role)
            }
        }
    }
}

/// "Depth": Focused or Comprehensive, each with its description as a second line.
private struct ProfileDepthChoice: View {
    @Environment(RoleStore.self) private var roleStore

    var body: some View {
        ProfileChoice(
            title: "Depth",
            selection: Binding(get: { roleStore.depth }, set: { roleStore.setDepth($0) })
        ) {
            ForEach(RoleStore.DEPTHS, id: \.id) { depth in
                VStack(alignment: .leading, spacing: 0) {
                    Text(depth.label)
                        .font(ProfileFont.regular(14.5, .subheadline))
                        .foregroundStyle(.ink)
                    Text(depth.detail)
                        .font(ProfileFont.regular(13, .footnote))
                        .foregroundStyle(.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .tag(depth.id)
            }
        }
    }
}

/// A one-of choice under the web's heading (and its sub line), named with the heading: on iOS a
/// `Form` section of rows with the system checkmark, on the Mac a radio group.
private struct ProfileChoice<Value: Hashable, Options: View>: View {
    let title: String
    var sub: String? = nil
    @Binding var selection: Value
    /// Opening moves keyboard focus to the choice, as the web's card does.
    var focusesOnOpen = false
    /// Without the heading (a sheet titled with it), the caller gives the haptic.
    var titled = true
    @ViewBuilder let options: Options

    @FocusState private var focused: Bool

    var body: some View {
        let picker = Picker(title, selection: $selection) { options }
            .labelsHidden()
            .focused($focused)
        #if os(iOS)
        // The sub line is the section's footer, under the choices.
        SwiftUI.Section {
            picker.pickerStyle(.inline)
        } header: {
            if titled { heading }
        } footer: {
            if let sub { subLine(sub) }
        }
        .listRowBackground(Color(Token.surface))
        #else
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                heading
                if let sub { subLine(sub) }
            }
            picker.pickerStyle(.radioGroup)
        }
        #endif
    }

    /// The heading carries the haptic and the opening focus, since a section's modifiers would
    /// reach each of its rows.
    private var heading: some View {
        ProfileHeading(title)
            .textCase(nil)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sensoryFeedback(.selection, trigger: selection)
            .task { if focusesOnOpen { focused = true } }
    }

    private func subLine(_ text: String) -> some View {
        Text(text)
            .font(ProfileFont.regular(13, .footnote))
            .foregroundStyle(.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// "Dark theme", the system's toggle. Until the student picks, it shows the system's appearance
/// (theme.ts reads the `dark` class index.html set from it).
private struct ProfileThemeToggle: View {
    @Environment(AppearanceStore.self) private var appearance
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = appearance.theme.map { $0 == .dark } ?? (colorScheme == .dark)
        Toggle(isOn: Binding(get: { dark }, set: { appearance.setTheme($0 ? .dark : .light) })) {
            ProfileHeading("Dark theme")
                .accessibilityRemoveTraits(.isHeader)
        }
        .frame(minHeight: 44)
        .sensoryFeedback(.selection, trigger: dark)
    }
}

/// "About": the web's own notices, word for word (CoachStart.tsx:321, Welcome.tsx:305). Any other
/// disclaimer or disclosure waits for its text (owner question H3). A `Form` section on iOS; on the
/// Mac card a heading over the lines.
private struct ProfileAbout: View {
    private static let lines = [
        "AI Coach can make mistakes. Double-check important answers.",
        "Saved on this device only.",
    ]

    var body: some View {
        #if os(iOS)
        SwiftUI.Section {
            ForEach(Self.lines, id: \.self) { line($0) }
        } header: {
            ProfileHeading("About").textCase(nil)
        }
        .listRowBackground(Color(Token.surface))
        #else
        VStack(alignment: .leading, spacing: 8) {
            ProfileHeading("About")
            ForEach(Self.lines, id: \.self) { line($0) }
        }
        #endif
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(ProfileFont.regular(14, .subheadline))
            .foregroundStyle(.cardBody)
            .fixedSize(horizontal: false, vertical: true)
    }
}

#if os(iOS)
/// "Gateway" on the iPad's profile card: the section title's type, the Explore row's network icon, and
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

/// The student's initials in a Tab-colored circle; decorative, since the name sits beside it (or,
/// on Home's profile button, the button's label names it).
struct ProfileAvatar: View {
    let name: String
    var large = false
    @ScaledMetric(relativeTo: .caption) private var small: CGFloat = 32
    @ScaledMetric(relativeTo: .body) private var big: CGFloat = 40

    // Explicit: the private scaled metrics would make the memberwise init file-private.
    init(name: String, large: Bool = false) {
        self.name = name
        self.large = large
    }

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

#Preview("Profile sections") {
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