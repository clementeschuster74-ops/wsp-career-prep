import SwiftUI

/// The navigation shell. Phase 1 fills it with the Questions surface.
struct AppShell: View {
    @Environment(\.content) private var content

    var body: some View {
        NavigationStack {
            List(content.chapters) { chapter in
                LabeledContent(chapter.name, value: content.topicQuestions[chapter.name]?.count ?? 0, format: .number)
                    .textStyle(.body)
            }
            .navigationTitle("Questions")
        }
    }
}

#Preview {
    AppShell()
        .environment(\.content, try! Catalog(contentsOf: Bundle.main.url(forResource: "content", withExtension: "json")!))
}
