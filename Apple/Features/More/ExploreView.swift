import SwiftUI

// Explore, the iPhone tab for the destinations the tab bar doesn't hold (clemente's mockup; the
// spec's "Home and Explore", owner question H2): Resume Builder, Networking and Applications under
// "Career tools", Books under "Learning resources", each with its icon and name (the web's menu
// has no blurbs), pushing its page. The web's phone menu listed them with the rest; on iPhone the
// tab bar holds Home, Questions and AI Coach, so these four gather here. iPad and Mac list them in the sidebar.
//
// The shell owns the tab's stack (its path is `[Page]`, so a row is `NavigationLink(value: page)`)
// and its destinations; this is the stack's root.
//
// Native touches: a grouped form with system rows and disclosure chevrons, the large title, the
// profile's initials in the bar.
struct ExploreView: View {
    var body: some View {
        Form {
            SwiftUI.Section {
                row(.resume)
                row(.networking)
                row(.applications)
            } header: {
                header("Career tools")
            }
            SwiftUI.Section {
                row(.path)
                row(.books)
            } header: {
                header("Learning resources")
            }
        }
        .formStyle(.grouped)
        #if os(iOS)
        .listSectionSpacing(Space.loose)
        #endif
        .scrollContentBackground(.hidden)
        .background(.page)
        .navigationTitle("Explore")
        .toolbar {
            ProfileBarItem()
        }
    }

    /// A group's heading at Title 1 (Figma 69): more room above it than below.
    private func header(_ text: String) -> some View {
        Text(text)
            .textStyle(.title1)
            .foregroundStyle(.inkStrong)
            .textCase(nil)
            .resumeHeaderInset()
            .accessibilityAddTraits(.isHeader)
    }

    /// A destination: its icon and name, in the same Surface row as Profile and settings.
    private func row(_ page: Page) -> some View {
        NavigationLink(value: page) {
            Label {
                Text(page.label)
                    .textStyle(.title)
                    .foregroundStyle(.inkStrong)
            } icon: {
                // Row v2: a plain 22 pt glyph in Muted, 16 before the title.
                page.icon
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.iconMuted)
                    .frame(width: 28)
            }
            .labelStyle(ExploreRowLabel())
            .frame(minHeight: 44)
        }
        .listRowBackground(Color(Token.card))
    }
}

/// Icon, 16 pt, title: the Row v2 label.
private struct ExploreRowLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Space.base) {
            configuration.icon
            configuration.title
        }
    }
}

#Preview {
    NavigationStack {
        ExploreView()
            .navigationDestination(for: Page.self) { Text($0.label) }
    }
    .environment(RoleStore(defaults: nil))
    .environment(LearnerStore(defaults: nil))
    .environment(AppearanceStore(defaults: nil))
}
