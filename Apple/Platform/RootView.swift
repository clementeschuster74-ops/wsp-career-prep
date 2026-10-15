import SwiftUI

/// One window's root: loads the bundled content off the main thread, then shows the navigation
/// shell. It owns the window's `Router` and `CoachBridge` (one per window, so Mac ⌘N and iPad
/// Stage Manager windows navigate on their own) and injects them with every shared store.
struct RootView: View {
    @State private var content: Catalog?
    @State private var failed = false
    @State private var router: Router
    @State private var bridge: CoachBridge
    @State private var resumeEditor: ResumeEditor
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let router = Router()
        _router = State(initialValue: router)
        _bridge = State(initialValue: CoachBridge(router: router, chats: .shared))
        _resumeEditor = State(initialValue: ResumeEditor(router: router))
    }

    var body: some View {
        Group {
            if let content {
                AppShell()
                    .environment(\.content, content)
                    .restoresNavigation()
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
        .environment(router)
        .environment(bridge)
        .environment(resumeEditor)
        .focusedSceneValue(router)
        .appStores()
        .task { await load() }
        // Saves still on their way are written before the app is suspended or quit.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { Self.flushStores() }
        }
    }

    private func load() async {
        failed = false
        do {
            let loaded = try await ContentStore.shared.content()
            // The web checks own questions' topics against the chapters on every read.
            ProgressStore.shared.validateTopics(in: loaded)
            content = loaded
        } catch {
            failed = true
        }
    }

    /// Writes every store's pending save now.
    static func flushStores() {
        ProgressStore.shared.flush()
        ChatStore.shared.flush()
    }
}

extension View {
    /// Every shared store, injected once for a window (RootView) or the Mac Settings window, with
    /// the student's appearance applied (System, Light or Dark) so loading and error screens follow
    /// it too.
    func appStores() -> some View {
        modifier(AppStores())
    }
}

private struct AppStores: ViewModifier {
    func body(content: Content) -> some View {
        content
            .environment(ProgressStore.shared)
            .environment(RoleStore.shared)
            .environment(GoalsStore.shared)
            .environment(LearnerStore.shared)
            .environment(AppearanceStore.shared)
            .environment(DraftStore.shared)
            .environment(ChatStore.shared)
            .preferredColorScheme(AppearanceStore.shared.colorScheme)
    }
}

extension EnvironmentValues {
    /// The bundled content; RootView sets it once loaded, before any screen reads it.
    @Entry var content: Catalog = .empty
}

extension Catalog {
    static let empty = try! Catalog(data: Data(#"{"roles":[],"chapters":[],"priorities":{},"questions":{},"tiers":{},"concepts":{},"tags":{},"placement":[]}"#.utf8))
}
