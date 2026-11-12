import SwiftUI

// src/components/sidebar/ProfileMenu.tsx (SD-01 to SD-09). The student: their initials, name and
// role, then the card "Profile and settings" in the web's order: the large avatar and name; the
// details (Preparing for {role}, the interview line once a date is set on Progress,
// Joined {month}, the school); "Preparing for" with its sub line and the six roles; "Dark theme". The type is the web's px
// (index.css .profile-card, .profile-option), scaled with Dynamic Type.
//
// - `ProfileButton`: the web's footer button. On iPhone the initials and first name at the trailing
//   edge of every tab root's bar (Home, Questions, AI Coach, Explore), opening the card's sections
//   in a sheet; on iPad the web's footer itself (initials, name and role) at the foot of the
//   sidebar, opening `ProfileCard` in the system's popover (owner, 2026-10-21). The system gives
//   Escape, outside taps and the return of focus to the button, and the card moves focus to the
//   role choice. The Mac's profile is its Settings window (⌘,).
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
// are `ChoiceRow`s, and Gateway pushes inside the popover). Mac: the web's card,
// its sections between hairlines, with the choices as the system's radio groups and its switch.
//
// Native only (SD-11, clemente 2026-10-16): the name and interview date are edited here too: Edit
// in the bar (or a tap on the name) swaps the identity for a Name field and the interview date,
// with Cancel and Save; the Mac card puts its Edit, Cancel and Save in the card (`ProfileEditor`).
//
// Native touches: the system popover (Liquid Glass, no background of its own); the web's radios
// are one-of choices (`ChoiceRow`s on iOS, the chosen one Prep Cyan on Brand Soft with no check;
// radio groups on the Mac) and its switch
// the system toggle, tinted Prep Cyan; a selection haptic on each change.

/// The profile button as an iPhone tab root's bar item: the initials and the first name in the
/// bar's glass (owner, 2026-10-21: "the icon and the name").
struct ProfileBarItem: ToolbarContent {
    @ToolbarContentBuilder var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) { ProfileButton(inSidebar: false) }
        .sharedBackgroundVisibility(.hidden)
    }
}

/// The web's profile button, opening Profile and settings: the card's sections, AI connection (the
/// Gateway, pushed) and About. In an iPhone bar it is the initials and the first name, opening a
/// sheet; at the foot of the iPad sidebar it is the web's footer (initials, name and role), opening
/// the card in a popover. The sidebar passes `inSidebar`: a split view's sidebar column may read
/// compact width, so the size class can't tell the two apart.
struct ProfileButton: View {
    let inSidebar: Bool
    /// The sidebar's footer that opens the sheet, as the iPhone Chats drawer's foot does.
    var asSheet = false

    @Environment(RoleStore.self) private var roleStore
    @Environment(LearnerStore.self) private var learnerStore
    @Environment(\.shellRevealed) private var revealed
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var open = false
    /// The name and interview date being edited, nil while viewing.
    @State private var draft: ProfileDraft?

    var body: some View {
        let name = Student.studentName(learnerStore.learner.name)
        let label = "\(name), \(roleStore.role): profile and settings"
        Button {
            open = true
        } label: {
            if inSidebar {
                // The web's footer button: initials, name, role (ProfileMenu.tsx:61-69). At
                // accessibility sizes the initials sit above, so the name and role wrap whole words.
                let stack = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 10))
                stack {
                    // A hairline ring: the avatar's Tab fill alone vanishes on the sidebar's gray.
                    ProfileAvatar(name: name)
                        .overlay(Circle().strokeBorder(Color.cardBorder))
                    // Name over role, as ChatGPT's foot (name over plan).
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: name)
                            .font(.inter(.medium, size: 15, relativeTo: .subheadline))
                            .foregroundStyle(.inkStrong)
                        Text(verbatim: roleStore.role)
                            .font(.inter(.regular, size: 13, relativeTo: .footnote))
                            .foregroundStyle(.muted)
                    }
                    .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(.rect)
            } else {
                // A bar item doesn't grow with the text size (the system clamps it, and the long
                // press shows the large content viewer), so its words and avatar are drawn at fixed
                // sizes: a scaling font would spill out of the bar's capsule at accessibility sizes.
                HStack(spacing: 8) {
                    ProfileAvatar(name: name, fixed: true)
                    Text(verbatim: HomeRules.firstName(name))
                        .font(.custom(TextStyle.Weight.medium.postScriptName, fixedSize: TextStyle.calloutMedium.size))
                        .foregroundStyle(.inkStrong)
                        .fixedSize()
                }
                .padding(.trailing, 4)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
        }
        .buttonStyle(.borderless)
        // One element with the full label (the initials are hidden). A bar item keeps its size at
        // accessibility text sizes, so a long press shows the system's large content viewer, as
        // the bar's own buttons do.
        .accessibilityLabel(label)
        .accessibilityShowsLargeContentViewer {
            Label(label, icon: "lucide.circle-user-round")
        }
        // The bar sits behind the welcome until the student goes in: out of reach until then, as
        // the rest of the app is (AppShell's `shellRevealed`).
        .accessibilityHidden(!revealed)
        .disabled(!revealed)
        .popover(isPresented: Binding(get: { open && inSidebar && !asSheet }, set: { open = $0 })) {
            ProfileCard(focusesRole: true)
                .frame(minWidth: 300, idealWidth: 320, minHeight: 420, idealHeight: 640)
                .presentationCompactAdaptation(.popover)
        }
        .sheet(isPresented: Binding(get: { open && (!inSidebar || asSheet) }, set: { open = $0 })) {
            NavigationStack {
                // Sheet header v2: "Profile" and the close circle on one row. While editing, the
                // bar's Cancel and Save take over and the title sits under them.
                VStack(spacing: 0) {
                    if draft == nil {
                        SheetHeader("Profile", closeLabel: "Close profile") { open = false }
                    } else {
                        SheetHeader("Profile", top: 0)
                    }
                    Form { ProfileSections(gatewayPaintsPage: true, draft: $draft) }
                        .formStyle(.grouped)
                        .scrollContentBackground(.hidden)
                        #if os(iOS)
                        .listSectionSpacing(Space.loose)
                        #endif
                }
                .background(.page)
                #if os(iOS)
                .toolbar(draft == nil ? .hidden : .visible, for: .navigationBar)
                #endif
                .profileEditBar($draft)
            }
            .presentationDetents([.large])
            // An unsaved edit isn't swiped away.
            .interactiveDismissDisabled(draft != nil)
            .onDisappear { draft = nil }
        }
    }
}

/// The web's "Profile and settings" card: the sidebar's popover and the Mac Settings window. On the
/// iPad it is the profile's sections in a list (its `ChoiceRow`s need one) in the
/// popover's own navigation stack, so Gateway pushes inside it; on the Mac the web's card with the
/// system's radio groups and switch. The popover is the card, so it paints no background of its own.
struct ProfileCard: View {
    /// Opening moves keyboard focus to the role choice, as the web's card does.
    var focusesRole = false

    /// The name and interview date being edited, nil while viewing.
    @State private var draft: ProfileDraft?

    init(focusesRole: Bool = false) {
        self.focusesRole = focusesRole
    }

    var body: some View {
        #if os(iOS)
        // On iOS this card shows only from the iPad sidebar, which has no Settings window, so the
        // gateway's settings push from here.
        NavigationStack {
            Form { ProfileSections(focusesRole: focusesRole, gatewayPaintsPage: false, draft: $draft) }
                .formStyle(.grouped)
                .profileEditBar($draft)
                .scrollContentBackground(.hidden)
                .navigationTitle("Profile and settings")
                .navigationBarTitleDisplayMode(.inline)
        }
        // A tap outside the popover doesn't drop a half-typed edit.
        .interactiveDismissDisabled(draft != nil)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Profile and settings")
        #else
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ProfileEditor(draft: $draft)
                section {
                    ProfileRoleChoice(focusesRole: focusesRole)
                }
                section {
                    ProfileThemeToggle()
                }
                section {
                    ProgressActions()
                }
                section {
                    ProfileAbout()
                }
                section {
                    ProfileSignOut()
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
/// for" is a section of `ChoiceRow`s under the web's heading; then AI
/// connection and About.
struct ProfileSections: View {
    var focusesRole = false
    /// The pushed Gateway paints Page under the iPhone sheet's Page list; in the iPad popover the
    /// system draws both.
    let gatewayPaintsPage: Bool
    /// The name and interview date being edited (SD-11), nil while viewing; the host's
    /// `profileEditBar` holds Edit, Cancel and Save.
    @Binding var draft: ProfileDraft?
    /// "Not set up", "Connected" or "Not connected"; nil while the Coach's status is checked.
    @State private var connection: String?

    // Explicit: the private state would make the memberwise init file-private.
    init(focusesRole: Bool = false, gatewayPaintsPage: Bool, draft: Binding<ProfileDraft?>) {
        self.focusesRole = focusesRole
        self.gatewayPaintsPage = gatewayPaintsPage
        _draft = draft
    }

    var body: some View {
        ProfileEditor(draft: $draft)

        ProfileRoleChoice(focusesRole: focusesRole)

        SwiftUI.Section {
            ProfileThemeToggle()
        } header: {
            #if os(iOS)
            ProfileHeading("Appearance").textCase(nil)
            #endif
        }
        .listRowBackground(Color(Token.surface))

        // Native only: the gateway's settings, pushed in this list's own stack.
        SwiftUI.Section {
            NavigationLink {
                GatewaySettingsView(paintsPage: gatewayPaintsPage).plainBack()
            } label: {
                // The connection as the row's value (P-74), so it shows without opening Gateway:
                // "Not set up" with no address, "Connected" when the Coach answers with its AI
                // ready (Chat and Study's check), else "Not connected" (their wording).
                LabeledContent {
                    if let connection {
                        Text(verbatim: connection)
                            .textStyle(.callout)
                            .foregroundStyle(.muted)
                    }
                } label: {
                    Label {
                        Text("Gateway")
                            .textStyle(.title)
                            .foregroundStyle(.inkStrong)
                    } icon: {
                        Image(icon: "lucide.network")
                            .foregroundStyle(.muted)
                    }
                }
                .frame(minHeight: 44)
            }
            // Checked again on coming back from Gateway, where it may have changed.
            .task {
                guard GatewaySettings.baseURL != nil else { connection = "Not set up"; return }
                connection = SessionModel.answers(await CoachAPI.status()) ? "Connected" : "Not connected"
            }
        } header: {
            ProfileHeading("AI connection").textCase(nil)
        }
        .listRowBackground(Color(Token.surface))

        ProgressActions()

        ProfileFeedback()

        SwiftUI.Section {
            ProfileSignOut()
        }
        .listRowBackground(Color(Token.surface))

        #if os(macOS)
        ProfileAbout()
        #endif
    }
}

private struct ProfileSignOut: View {
    @AppStorage(SignIn.signedInKey) private var signedIn = false
    @AppStorage(SignIn.emailKey) private var signedInEmail = ""
    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false

    var body: some View {
        Button {
            confirming = true
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Log out")
                    .textStyle(.title)
                    .foregroundStyle(.inkStrong)
                if !signedInEmail.isEmpty {
                    Text(verbatim: signedInEmail)
                        .textStyle(.callout)
                        .foregroundStyle(.muted)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .confirmationDialog("Log out of Wall Street Prep?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Log out", role: .destructive) {
                dismiss()
                signedInEmail = ""
                signedIn = false
            }
        } message: {
            Text("Your progress stays on this device.")
        }
    }
}

// MARK: - Name and interview date (SD-11)

/// The name and interview date being edited ("" for no date).
struct ProfileDraft: Equatable {
    var name: String
    var date: String

    @MainActor init(learner: LearnerStore, goals: GoalsStore) {
        name = learner.learner.name
        date = goals.goals.interviewDate ?? ""
    }

    /// Save waits for a name, cleaned as Welcome cleans it.
    var cleanName: String { LearnerStore.cleanName(name) }

    /// The name kept as Welcome keeps it, the date saved as Edit goals saves it (a new date
    /// rebuilds the plan).
    @MainActor func save(learner: LearnerStore, goals: GoalsStore, planner: Plan.Builder, role: String, in catalog: Catalog) {
        learner.setLearner(LearnerStore.Learner(name: cleanName, declined: false))
        var next = goals.goals
        next.interviewDate = date.isEmpty ? nil : date
        planner.saveGoals(goals.goals, next, role, in: catalog)
    }
}

extension View {
    /// The profile's bar on iOS: Edit while viewing; Cancel and Save (once there is a name) while
    /// editing.
    func profileEditBar(_ draft: Binding<ProfileDraft?>) -> some View {
        modifier(ProfileEditBar(draft: draft))
    }
}

private struct ProfileEditBar: ViewModifier {
    @Binding var draft: ProfileDraft?

    @Environment(LearnerStore.self) private var learnerStore
    @Environment(GoalsStore.self) private var goalsStore
    @Environment(RoleStore.self) private var roleStore
    @Environment(\.content) private var catalog
    /// RootView injects `Plan.Builder.shared`; a preview without it falls back to the same instance.
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?

    func body(content: Content) -> some View {
        content.toolbar {
            if let current = draft {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { draft = nil }
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        current.save(learner: learnerStore, goals: goalsStore, planner: injectedPlanner ?? .shared, role: roleStore.role, in: catalog)
                        draft = nil
                    }
                    .disabled(current.cleanName.isEmpty)
                }
                .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .primaryAction) {
                    Button("Edit") { draft = ProfileDraft(learner: learnerStore, goals: goalsStore) }
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .sensoryFeedback(.success, trigger: learnerStore.learner)
    }
}

/// SD-11 (clemente, 2026-10-16): the name and the interview date, which the web changes only in
/// Welcome and Edit goals. Viewing: the identity, a button that starts editing as Edit does, and
/// the details. Editing: a Name field (Welcome's 24 characters) and the interview date as the
/// control Edit goals uses (`InterviewDateField`), under Welcome's line.
/// On iOS a `Form` section, with Edit, Cancel and Save in the bar (`profileEditBar`); the Mac card
/// has no bar, so its Edit, Cancel and Save sit in the card.
private struct ProfileEditor: View {
    @Binding var draft: ProfileDraft?

    @Environment(LearnerStore.self) private var learnerStore
    @Environment(GoalsStore.self) private var goalsStore
    #if os(macOS)
    @Environment(RoleStore.self) private var roleStore
    @Environment(\.content) private var catalog
    @Environment(Plan.Builder.self) private var injectedPlanner: Plan.Builder?
    #endif

    private static let footer = "Saved on this device only. Home counts down to your interview, and the placement test plans your weeks around it."

    var body: some View {
        let name = Student.studentName(learnerStore.learner.name)
        #if os(iOS)
        SwiftUI.Section {
            if draft != nil {
                fields
            } else {
                // The identity row (Figma 95): avatar, name in Title 2 over the school and the
                // date joined in Callout, and Edit at the end; the whole row starts editing.
                Button(action: begin) {
                    ProfileIdentityRow(name: name)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(name)
                .accessibilityValue(ProfileIdentityRow.lines(goalsStore.goals).joined(separator: ". "))
                .accessibilityHint("Edit name and interview date")
            }
        } footer: {
            if draft != nil { footerText }
        }
        .listRowBackground(Color(Token.surface))
        #else
        VStack(alignment: .leading, spacing: 14) {
            if let current = draft {
                fields
                footerText
                HStack {
                    Button("Cancel") { draft = nil }
                        .keyboardShortcut(.cancelAction)
                    Button("Save") {
                        current.save(learner: learnerStore, goals: goalsStore, planner: injectedPlanner ?? .shared, role: roleStore.role, in: catalog)
                        draft = nil
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(current.cleanName.isEmpty)
                }
            } else {
                HStack(spacing: 12) {
                    ProfileIdentity(name: name)
                    Button("Edit", action: begin)
                        .accessibilityHint("Edit name and interview date")
                }
                ProfileDetails()
            }
        }
        #endif
    }

    private func begin() {
        draft = ProfileDraft(learner: learnerStore, goals: goalsStore)
    }

    @ViewBuilder private var fields: some View {
        LabeledContent {
            TextField("Name", text: Binding(get: { draft?.name ?? "" }, set: { draft?.name = Welcome.limitName($0) }),
                      prompt: Text(verbatim: "What should we call you?"))
                .textStyle(.body)
                .foregroundStyle(.inkStrong)
                .autocorrectionDisabled()
                #if os(iOS)
                .multilineTextAlignment(.trailing)
                .textContentType(.name)
                .textInputAutocapitalization(.words)
                #endif
        } label: {
            fieldLabel("Name")
        }
        // Edit goals' own interview-date control.
        LabeledContent {
            InterviewDateField(date: Binding(get: { draft?.date ?? "" }, set: { draft?.date = $0 }))
        } label: {
            fieldLabel("Interview date")
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(verbatim: text)
            .textStyle(.body)
            .foregroundStyle(.ink)
    }

    private var footerText: some View {
        Text(verbatim: Self.footer)
            .textStyle(.callout)
            .foregroundStyle(.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Pieces

#if os(iOS)
/// The profile's identity row (Figma 95): the 48 pt avatar, the name in Title 2 over the school
/// and joined date (and the interview line once a date is set) in Callout, and "Edit" at the end;
/// stacked at accessibility sizes so no word is cut.
private struct ProfileIdentityRow: View {
    let name: String

    @Environment(GoalsStore.self) private var goalsStore
    @Environment(\.dynamicTypeSize) private var typeSize

    /// "Wall Street Prep University · Joined Oct 2026", then the interview line when there is one.
    static func lines(_ goals: GoalsStore.Goals) -> [String] {
        ["\(Student.STUDENT_SCHOOL) · Joined \(Student.STUDENT_JOINED)"]
            + (goals.interviewDate.map { [GoalsStore.interviewLine($0, goals.bank)] } ?? [])
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.tight))
            : AnyLayout(HStackLayout(spacing: Space.snug))
        layout {
            ProfileAvatar(name: name, large: true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name)
                    .textStyle(.title)
                    .foregroundStyle(.inkStrong)
                ForEach(Self.lines(goalsStore.goals), id: \.self) { line in
                    Text(verbatim: line)
                        .textStyle(.callout)
                        .foregroundStyle(.muted)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("Edit")
                .textStyle(.bodyMedium)
                .foregroundStyle(.brand)
                .frame(minHeight: 44)
        }
        .frame(minHeight: 60)
    }
}
#endif

/// The large avatar and the name; stacked at accessibility sizes (the Mac card's).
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
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Preparing for {role}, the interview line once a date is set, Joined, the school.
private struct ProfileDetails: View {
    @Environment(RoleStore.self) private var roleStore
    @Environment(GoalsStore.self) private var goalsStore

    var body: some View {
        let goals = goalsStore.goals
        VStack(alignment: .leading, spacing: 8) {
            detail("lucide.target", "Preparing for \(roleStore.role)")
            if let date = goals.interviewDate {
                detail("lucide.calendar-clock", GoalsStore.interviewLine(date, goals.bank))
            }
            detail("lucide.calendar-days", "Joined \(Student.STUDENT_JOINED)")
            detail("lucide.graduation-cap", Student.STUDENT_SCHOOL)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func detail(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Image(icon: symbol)
                .font(.system(size: 13, weight: .semibold))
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
    #if os(iOS)
    @FocusState private var focused: String?
    #endif

    var body: some View {
        #if os(iOS)
        // The chosen role is bold Prep Cyan on Brand Soft with no check, as Welcome draws it; the
        // selected trait tells VoiceOver. Each row is the whole button.
        SwiftUI.Section {
            ForEach(Curriculum.ROLES, id: \.self) { role in
                ChoiceRow(role, chosen: role == roleStore.role) { roleStore.setRole(role) }
                    .focused($focused, equals: role)
            }
        } header: {
            if titled {
                ProfileHeading("Preparing for")
                    .textCase(nil)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .sensoryFeedback(.selection, trigger: roleStore.role)
                    .task { if focusesRole { focused = roleStore.role } }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Preparing for")
        #else
        ProfileChoice(
            title: "Preparing for",
            sub: "Questions, your plan and Progress follow this role.",
            selection: Binding(get: { roleStore.role }, set: { roleStore.setRole($0) }),
            focusesOnOpen: focusesRole,
            titled: titled
        ) {
            ForEach(Curriculum.ROLES, id: \.self) { role in
                Text(role)
                    .textStyle(.body)
                    .foregroundStyle(role == roleStore.role ? Color.inkStrong : Color.ink)
                    .tag(role)
            }
        }
        #endif
    }
}

#if !os(iOS)
/// The Mac card's one-of choice under the web's heading (and its sub line), named with the
/// heading, as a radio group. iOS draws its own rows (`ProfileRoleChoice`).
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
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                heading
                if let sub { subLine(sub) }
            }
            Picker(title, selection: $selection) { options }
                .labelsHidden()
                .focused($focused)
                .pickerStyle(.radioGroup)
        }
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
            .textStyle(.callout)
            .foregroundStyle(.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}
#endif

/// "Dark theme", the system's toggle. Until the student picks, it shows the system's appearance
/// (theme.ts reads the `dark` class index.html set from it).
private struct ProfileThemeToggle: View {
    @Environment(AppearanceStore.self) private var appearance
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = appearance.theme.map { $0 == .dark } ?? (colorScheme == .dark)
        Toggle(isOn: Binding(get: { dark }, set: { appearance.setTheme($0 ? .dark : .light) })) {
            Text("Dark theme")
                .textStyle(.title)
                .foregroundStyle(.inkStrong)
        }
        .tint(.brand)
        // The Mac's default is a checkbox; the web's control is a switch, as iOS draws it.
        .toggleStyle(.switch)
        .frame(minHeight: 44)
        .sensoryFeedback(.selection, trigger: dark)
    }
}

/// "Send feedback" (the web's profile-menu item): Report a problem about the app, with the screen the
/// student came from.
private struct ProfileFeedback: View {
    @Environment(Router.self) private var router: Router?
    @State private var path = "/home"
    @State private var open = false

    var body: some View {
        SwiftUI.Section {
            Button {
                path = router.map { ReportProblem.screenPath(page: $0.page, route: $0.paths[$0.page]?.last) } ?? "/home"
                open = true
            } label: {
                SwiftUI.Label {
                    Text("Send feedback")
                        .textStyle(.title)
                        .foregroundStyle(.inkStrong)
                } icon: {
                    Image(icon: "lucide.message-square-plus")
                        .foregroundStyle(.muted)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .overlay(alignment: .trailing) {
                    Image(icon: "lucide.chevron-right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.muted)
                        .accessibilityHidden(true)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .sheet(isPresented: $open) { ReportProblemSheet(feedbackFrom: path) }
        }
        .listRowBackground(Color(Token.surface))
    }
}

/// "About": the web's own notices, word for word (CoachStart.tsx:321, Welcome.tsx:305). Any other
/// disclaimer or disclosure waits for its text (owner question H3). A `Form` section on iOS; on the
/// Mac card a heading over the lines.
private struct ProfileAbout: View {
    private static let lines = [
        "Coach can make mistakes. Double-check important answers.",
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
            #if os(iOS)
            .textStyle(.title1)
            // The grouped list insets its headers 16 pt past its cards: back to the card's edge.
            .padding(.leading, -Space.base)
            #else
            .font(.inter(.semibold, size: 14, relativeTo: .subheadline))
            #endif
            .foregroundStyle(.inkStrong)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The student's initials in a Tab-colored circle; decorative, since the name sits beside it (or,
/// on Home's profile button, the button's label names it).
struct ProfileAvatar: View {
    let name: String
    var large = false
    /// Drawn at its base size whatever the text size: for a navigation bar item, which doesn't grow.
    var fixed = false
    @ScaledMetric(relativeTo: .caption) private var small: CGFloat = 32
    @ScaledMetric(relativeTo: .body) private var big: CGFloat = 48

    // Explicit: the private scaled metrics would make the memberwise init file-private.
    init(name: String, large: Bool = false, fixed: Bool = false) {
        self.name = name
        self.large = large
        self.fixed = fixed
    }

    var body: some View {
        let size = fixed ? 32 : large ? big : small
        Text(Student.initials(name))
            .font(fixed ? Font.custom(TextStyle.Weight.semibold.postScriptName, fixedSize: 13)
                : large ? Font.inter(.semibold, size: 15, relativeTo: .callout) : Font.inter(.semibold, size: 13, relativeTo: .caption))
            .foregroundStyle(.inkStrong)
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
        Form { ProfileSections(gatewayPaintsPage: true, draft: .constant(nil)) }
            .formStyle(.grouped)
    }
    .environment(RoleStore(defaults: nil))
    .environment(GoalsStore(defaults: nil))
    .environment(LearnerStore(defaults: nil))
    .environment(AppearanceStore(defaults: nil))
}
