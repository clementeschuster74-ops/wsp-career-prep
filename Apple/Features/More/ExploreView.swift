import SwiftUI

// Explore, the iPhone tab for the destinations the tab bar doesn't hold (clemente's mockup; the
// spec's "Home and Explore", owner question H2): Resume Builder, Networking and Applications under
// "Career tools", Books under "Learning resources", each with its icon, name and the web's blurb
// (src/data/nav.ts), pushing its page. The web's phone menu listed them with the rest; on iPhone the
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
        .scrollContentBackground(.hidden)
        .background(.page)
        .navigationTitle("Explore")
        .toolbar {
            ProfileBarItem()
        }
    }

    /// A group's heading in the web's style, as Profile's sections have.
    private func header(_ text: String) -> some View {
        ProfileHeading(text).textCase(nil)
    }

    /// A destination: its icon, name and blurb, in the same Surface row as Profile and settings.
    private func row(_ page: Page) -> some View {
        NavigationLink(value: page) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(page.label)
                        .textStyle(.body)
                        .foregroundStyle(.ink)
                    Text(page.blurb)
                        .textStyle(.label)
                        .foregroundStyle(.muted)
                }
            } icon: {
                // The web's menu rows: the icon inherits Ink at 20 px, stroke 1.75
                // (Sidebar.tsx:650-654), unlike the Icon Muted rows in Profile and Search.
                page.icon
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(.ink)
            }
        }
        .listRowBackground(Color(Token.surface))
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
