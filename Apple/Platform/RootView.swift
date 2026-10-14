import SwiftUI

/// Loads the bundled content off the main thread, then shows the device's navigation shell.
struct RootView: View {
    @State private var content: Catalog?
    @State private var failed = false

    var body: some View {
        Group {
            if let content {
                AppShell()
                    .environment(\.content, content)
            } else if failed {
                ContentUnavailableView {
                    Label("Couldn't load the questions", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Reinstall the app to restore them.")
                } actions: {
                    Button("Try again") { Task { await load() } }
                }
            } else {
                ProgressView()
                    .controlSize(.large)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(.page)
        .tint(.brand)
        .task { await load() }
    }

    private func load() async {
        failed = false
        do {
            content = try await ContentStore.shared.content()
        } catch {
            failed = true
        }
    }
}

extension EnvironmentValues {
    /// The bundled content; RootView sets it once loaded, before any screen reads it.
    @Entry var content: Catalog = .empty
}

extension Catalog {
    static let empty = try! Catalog(data: Data(#"{"roles":[],"chapters":[],"priorities":{},"questions":{},"tiers":{},"concepts":{},"tags":{},"placement":[]}"#.utf8))
}
