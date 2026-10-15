import SwiftUI

// src/components/sidebar/ProfileMenu.tsx (SD-01 to SD-09). The student: their initials, name and
// role, then the card "Profile and settings" in the web's order: the large avatar and name; the
// details (Preparing for {role} · {depth}, the interview line once a date is set on Progress,
// Joined {month}, the school); "Preparing for" with its sub line and the six roles; "Depth" with
// Focused and Comprehensive and their descriptions; "Dark theme". The type is the web's px
// (index.css .profile-card, .profile-option), scaled with Dynamic Type.
//
// - `ProfileButton`: the web's footer button as the student's initials alone in a bar: on iPhone
//   at the trailing edge of every tab root's bar (Home, Questions, AI Coach, Explore), opening the
//   card's sections in a sheet; on iPad beside New conversation in the sidebar's bar (the web at
//   Laptop L), opening `ProfileCard` in the system's popover under it. The system gives Escape,
//   outside taps and the return of focus to the button, and the card moves focus to the role
//   choice. The Mac's profile is its Settings window (⌘,).
// - `ProfileCard`: the web's card on its own, for that popover and the Mac Settings window.
// - `ProfileSections`: the same pieces as `Form` sections, for that sheet and the iPad card.
//
// Native only, after the web's sections (the spec's Profile sheet): "AI connection", the Gateway
// row (GatewaySettingsView, pushed in the iPhone sheet's and the iPad popover's own stack; the Mac
// has its Settings tab), since the native app sets the gateway by hand; then "About", the web's own
// two notices word for word (CoachStart.tsx:321, Welcome.tsx:305) and nothing else (owner question
// H3).
//
// iPhone, against the web at 375 px: the web's footer button and its full-screen profile sheet
// (closed with "Close profile") become the initials in each tab root's bar and a system sheet,
// "Profile and settings", at the large detent with the system close button (clemente, 05:44Z: "a
// profile at the top"). The card's sections become grouped sections, in the same order with the
// same copy (SD-09); the role's sub line is the role section's footer. Home's role card opens
// `ProfileRoleChoice` alone in a sheet, so the app keeps one role picker.
// iPad: the popover holds the same sections in its own navigation stack (a list, so the choices
// are rows with the system checkmark, and Gateway pushes inside the popover). Mac: the web's card,
// its sections between hairlines, with the choices as the system's radio groups and its switch.
//
// Native touches: the system popover (Liquid Glass, no background of its own); the web's radios
// are the system's one-of choice (checkmark rows on iOS, radio groups on the Mac) and its switch
// the system toggle, tinted Bankers' Green; a selection haptic on each change.

/// The profile button as a bar item (a tab root's on iPhone, the sidebar's on iPad): the initials
/// alone, without the bar's glass behind them.
struct ProfileBarItem: ToolbarContent {
    /// The iPad sidebar's: the card opens in a popover, not the sheet.
    var inSidebar = false

    @ToolbarContentBuilder var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) { ProfileButton(inSidebar: inSidebar) }
            .sharedBackgroundVisibility(.hidden)
    }
}

/// The web's profile button as the student's initials in a bar, opening Profile and settings: the
/// card's sections, AI connection (the Gateway, pushed) and About. A sheet from a tab root, the
/// card in a popover from the iPad sidebar, which passes `inSidebar`: a split view's sidebar column
/// may read compact width, so the size class can't tell the two apart.
struct ProfileButton: View {
    let inSidebar: Bool

    @Environment(RoleStore.self) private var roleStore
    @Environment(LearnerStore.self) private var learnerStore
    @Environment(\.shellRevealed) private var revealed
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @State private var open = false

    var body: some View {
        let name = Student.studentName(learnerStore.learner.name)
        let label = "\(name), \(roleStore.role): profile and settings"
        // A Label whose icon is an image, as the bar's own buttons are: the bar shows the icon
        // alone and names the button with the title. Text in a bar keeps its size at every text
        // size, which the Dynamic Type audit fails, so the initials are drawn as the image.
        Button {
            open = true
        } label: {
            Label {
                Text(label)
            } icon: {
                avatarImage(name)
            }
            .labelStyle(.iconOnly)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        // One element with the full label (the initials are hidden). A bar item keeps its size at
        // accessibility text sizes, so a long press shows the system's large content viewer, as
        // the bar's own buttons do.
        .accessibilityLabel(label)
        .accessibilityShowsLargeContentViewer {
            Label(label, systemImage: "person.crop.circle")
        }
        // The bar sits behind the welcome until the student goes in: out of reach until then, as
        // the rest of the app is (AppShell's `shellRevealed`).
        .accessibilityHidden(!revealed)
        .disabled(!revealed)
        .popover(isPresented: Binding(get: { open && inSidebar }, set: { open = $0 })) {
            ProfileCard(focusesRole: true)
                .frame(minWidth: 300, idealWidth: 320, minHeight: 420, idealHeight: 640)
                .presentationCompactAdaptation(.popover)
        }
        .sheet(isPresented: Binding(get: { open && !inSidebar }, set: { open = $0 })) {
            NavigationStack {
                Form { ProfileSections(gatewayPaintsPage: true) }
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
/// iPad it is the profile's sections in a list (rows with the system checkmark need one) in the
/// popover's own navigation stack, so Gateway pushes inside it; on the Mac the web's card with the
/// system's radio groups and switch. The popover is the card, so it paints no background of its own.
struct ProfileCard: View {
    /// Opening moves keyboard focus to the role choice, as the web's card does.
    var focusesRole = false

    #if os(macOS)
    @Environment(LearnerStore.self) private var learnerStore
    #endif

    init(focusesRole: Bool = false) {
        self.focusesRole = focusesRole
    }

    var body: some View {
        #if os(iOS)
        // On iOS this card shows only from the iPad sidebar, which has no Settings window, so the
        // gateway's settings push from here.
        NavigationStack {
            Form { ProfileSections(focusesRole: focusesRole, gatewayPaintsPage: false) }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .navigationTitle("Profile and settings")
                .navigationBarTitleDisplayMode(.inline)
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
/// for" and "Depth" are each a section of rows with the system checkmark under the web's heading;
/// then AI connection and About.
struct ProfileSections: View {
    var focusesRole = false
    /// The pushed Gateway paints Page under the iPhone sheet's Page list; in the iPad popover the
    /// system draws both.
    let gatewayPaintsPage: Bool

    @Environment(LearnerStore.self) private var learnerStore

    // Explicit: the private environment value would make the memberwise init file-private.
    init(focusesRole: Bool = false, gatewayPaintsPage: Bool) {
        self.focusesRole = focusesRole
        self.gatewayPaintsPage = gatewayPaintsPage
    }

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

        // Native only: the gateway's settings, pushed in this list's own stack.
        SwiftUI.Section {
            NavigationLink {
                GatewaySettingsView(paintsPage: gatewayPaintsPage)
            } label: {
                Label {
                    Text("Gateway")
                        .textStyle(.body)
                        .foregroundStyle(.ink)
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
}

// MARK: - Pieces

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
                .font(.inter(.semibold, size: 16, relativeTo: .callout))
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
                .font(.inter(.regular, size: 14, relativeTo: .subheadline))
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
                // The chosen one in Ink Strong with the checkmark, as `.profile-option:has(:checked)`
                // (index.css:2048-2051). The weight stays regular, as Welcome's roles, so a tap
                // changes no width and nothing bounces.
                Text(role)
                    .font(.inter(.regular, size: 14.5, relativeTo: .subheadline))
                    .foregroundStyle(role == roleStore.role ? Color.inkStrong : Color.ink)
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
                        .font(.inter(.regular, size: 14.5, relativeTo: .subheadline))
                        .foregroundStyle(depth.id == roleStore.depth ? Color.inkStrong : Color.ink)
                    Text(depth.detail)
                        .font(.inter(.regular, size: 13, relativeTo: .footnote))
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
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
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
        // The Mac's default is a checkbox; the web's control is a switch, as iOS draws it.
        .toggleStyle(.switch)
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
            .font(.inter(.regular, size: 14, relativeTo: .subheadline))
            .foregroundStyle(.cardBody)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A card section's title: 14 px semibold Ink Strong (Profile's sections and Explore's groups).
struct ProfileHeading: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.inter(.semibold, size: 14, relativeTo: .subheadline))
            .foregroundStyle(.inkStrong)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The student's initials in a Tab-colored circle; decorative, since the name sits beside it (or,
/// on Home's profile button, the button's label names it).
extension ProfileButton {
    /// The avatar drawn once as an image in this scheme and scale, kept in its own colours (a bar
    /// tints template images).
    fileprivate func avatarImage(_ name: String) -> Image {
        let renderer = ImageRenderer(content: ProfileAvatar(name: name).environment(\.colorScheme, colorScheme))
        renderer.scale = displayScale
        #if os(iOS)
        let image = renderer.uiImage.map { Image(uiImage: $0) }
        #else
        let image = renderer.nsImage.map { Image(nsImage: $0) }
        #endif
        return (image ?? Image(systemName: "person.crop.circle")).renderingMode(.original)
    }
}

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
            .font(large ? Font.inter(.semibold, size: 14, relativeTo: .subheadline) : Font.inter(.semibold, size: 12, relativeTo: .caption))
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
    NavigationStack {
        Form { ProfileSections(gatewayPaintsPage: true) }
            .formStyle(.grouped)
    }
    .environment(RoleStore(defaults: nil))
    .environment(GoalsStore(defaults: nil))
    .environment(LearnerStore(defaults: nil))
    .environment(AppearanceStore(defaults: nil))
}
