import CoreSpotlight
import SwiftUI

// src/main.tsx's mount point, per window: the web renders `<Welcome><App /></Welcome>` once its
// bundled files load; here the bundled content loads off the main thread first, then AppShell
// shows the app with the welcome over it. Three states, one centred column at every size, so
// nothing moved for iPhone:
// - the shell;
// - while the content loads, the web's Skeleton for a lazy page ("Loading questions", App.tsx:
//   208-212): quiet Row Tint bars where the page's title and first lines go, named for VoiceOver;
// - if the bundled content can't be read, a short message with Try again. The web has no such
//   state (its content ships inside the page, and a page file that fails to load reloads it,
//   main.tsx), so this is the smallest message in the web's type, colors and pill button.
// A link that opens the window arrives here at once, even while the content loads; it waits on
// the window's Router (`pendingLink`) until AppShell can show it.

/// One window's root: loads the bundled content off the main thread, then shows the navigation
/// shell. It owns the window's `Router`, `CoachBridge`, `ChatModel`, `ResumeEditor` and
/// `MockRetention` (one per window, so Mac ⌘N and iPad Stage Manager windows navigate on their own)
/// and injects them with every shared store.
struct RootView: View {
    @State private var content: Catalog?
    @State private var failed = false
    @State private var router: Router
    @State private var bridge: CoachBridge
    @State private var chat: ChatModel
    @State private var resumeEditor: ResumeEditor
    @State private var mockRetention = MockRetention()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let router = Router()
        _router = State(initialValue: router)
        _bridge = State(initialValue: CoachBridge(router: router, chats: .shared))
        _chat = State(initialValue: ChatModel(chats: .shared, drafts: .shared))
        _resumeEditor = State(initialValue: ResumeEditor(router: router))
    }

    var body: some View {
        Group {
            if let content {
                AppShell()
                    .environment(\.content, content)
                    .restoresNavigation()
            } else if failed {
                LoadFailed { Task { await load() } }
            } else {
                LoadingQuestions()
            }
        }
        .background(.page)
        // AppShell applies it once it shows (main.tsx: the welcome, then the app, reads the address).
        .onOpenURL { router.pendingLink = DeepLinks.location(from: $0) }
        // A Spotlight result: its question, as its link opens it (SpotlightIndex.swift).
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            guard let number = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String else { return }
            router.pendingLink = SpotlightIndex.link(for: number)
        }
        // A Home Screen quick action or a Shortcut, at launch or while running: its address, as a
        // link opens it (QuickActions.swift). The first window to see it takes it.
        .onChange(of: QuickActions.shared.pending, initial: true) {
            if let link = QuickActions.shared.take() { router.pendingLink = link }
        }
        .tint(.brand)
        .environment(router)
        .environment(bridge)
        .environment(chat)
        .environment(resumeEditor)
        .environment(mockRetention)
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
            ProgressStore.shared.moveMerged(in: loaded)
            content = loaded
            // The break-it runs' fresh-store launches leave the system index alone.
            if !ProcessInfo.processInfo.arguments.contains(StoreFiles.freshStoreArgument) {
                await SpotlightIndex.update(loaded)
            }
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
            .environment(Plan.Builder.shared)
            // `@AppStorage` reads the same settings as the stores (a fresh-store launch's own).
            .defaultAppStorage(StoreFiles.defaults)
            .preferredColorScheme(AppearanceStore.shared.colorScheme)
    }
}

/// The web's Skeleton (Skeleton.tsx) as the question bank's stand-in: `mx-auto max-w-[820px] pt-3`
/// with the bars `h-8 w-60`, `mt-8 h-6 w-3/4` and `mt-3 h-6 w-1/2`, Row Tint, 8 pt corners.
private struct LoadingQuestions: View {
    @Environment(\.isRegularWidth) private var regular

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            bar(height: 32).frame(width: 240)
            GeometryReader { geo in
                VStack(alignment: .leading, spacing: 12) {
                    bar(height: 24).frame(width: geo.size.width * 0.75)
                    bar(height: 24).frame(width: geo.size.width * 0.5)
                }
            }
            .frame(height: 60)
            .padding(.top, 32)
        }
        .frame(maxWidth: 820, alignment: .leading)
        .padding(.top, regular ? 36 : 20)
        .padding(.horizontal, regular ? 28 : 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement()
        .accessibilityLabel("Loading questions")
    }

    private func bar(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 8).fill(.row).frame(height: height)
    }
}

/// The bundled content couldn't be read: what happened, what fixes it, and Try again.
private struct LoadFailed: View {
    let retry: () -> Void

    var body: some View {
        EmptyState("Couldn’t load the questions", message: "Reinstall the app to restore them.", titleStyle: .page) {
            EmptyView()
        } actions: {
            Button("Try again", action: retry).pillButton(.secondary)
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
