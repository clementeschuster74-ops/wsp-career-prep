import SwiftUI

// Home's iPhone role line (clemente's mockup; the spec's "Home and Explore"): the web's role picker
// beside the greeting, as one line under it with the role and the Your level panel's level. HomeView
// places it on iPhone only; iPad and Mac set the role in Profile and settings.
//
// Native touches: a list row; the system sheet at the medium detent with the system close button.

/// The role and its level under the greeting, with the web's chevron-down: one line of the Home
/// list's first row (the design thread's Home, 2026-10-16, replacing the "Preparing for" card). It
/// opens the role choice (Profile and settings' own) in a sheet, which sets the role at once.
struct RoleLine: View {
    /// The Your level panel's level for the role (`Readiness.Measure.level`).
    let level: String

    @Environment(RoleStore.self) private var roles
    @State private var open = false
    @ScaledMetric(relativeTo: .footnote) private var chevron: CGFloat = 14

    // Explicit: the private state would make the memberwise init file-private.
    init(level: String) {
        self.level = level
    }

    var body: some View {
        Button {
            open = true
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                // Wraps at large text as one leading block, never truncates: a button centres its
                // label's lines unless told otherwise (Mac AX5 shot on 25c54e3).
                Text(verbatim: "\(roles.role) · \(level)")
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                Image(icon: "lucide.chevron-down")
                    .font(.system(size: chevron, weight: .medium))
                    .foregroundStyle(.iconMuted)
            }
            .font(.inter(.medium, size: 13, relativeTo: .footnote))
            .foregroundStyle(.muted)
            // A real 44 pt target: a list hit-tests a row only inside its own bounds.
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Preparing for \(roles.role)")
        .accessibilityValue(level)
        .sheet(isPresented: $open) {
            NavigationStack {
                // The sheet's title is the section's heading, so the section has none.
                Form { ProfileRoleChoice(titled: false) }
                    .formStyle(.grouped)
                    .sensoryFeedback(.selection, trigger: roles.role)
                    .navigationTitle("Preparing for")
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) { open = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
    }
}
