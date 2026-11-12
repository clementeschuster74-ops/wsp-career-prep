import SwiftUI

// src/components/resume/ResumeBuilder.tsx (FEATURES RB-02 to RB-09): the Resume Builder destination,
// native (RB-15): the library ("Your resumes"), opening a resume in the native editor, which brings
// the old web editor's library over once as it opens (`ResumeWebImport`, RB-33), so no resume seems
// to vanish. Networking, the web's other view of the same editor, is native too
// (Features/Networking). On iPhone the editor covers the screen with its own stack (the design
// prototype's default); on iPad and Mac it is pushed on this destination's stack, beside the
// sidebar, with the system back button (Apple/docs/web-fixes.md, Navigation changes).

struct ResumeBuilderView: View {
    @State private var editing = false
    @Environment(\.isRegularWidth) private var regular
    @Environment(Router.self) private var router

    /// Explicit, because the private state above would make the memberwise init file-private.
    init() {}

    var body: some View {
        ResumeLibraryView { _ in editing = true }
        #if os(iOS)
            .fullScreenCover(isPresented: Binding(get: { editing && !regular }, set: { editing = $0 })) {
                // Each of the editor's tabs has its own stack.
                ResumeEditorView(onClose: { editing = false })
            }
            .navigationDestination(isPresented: Binding(get: { editing && regular }, set: { editing = $0 })) {
                ResumeEditorView(onClose: nil)
            }
            // A link, widget or quick action goes where it points: the cover closes as its Back
            // does (the text being typed kept), instead of hiding the page it opened.
            .onChange(of: router.navigations) {
                guard editing, !regular else { return }
                ResumeLibrary.shared.endTextEdit()
                editing = false
            }
        #else
            .navigationDestination(isPresented: $editing) {
                ResumeEditorView(onClose: nil)
            }
        #endif
    }
}

/// The Resume Builder's not-connected state when the gateway can't be reached (ResumeBuilder.tsx
/// 140-200): its heading, copy and recovery link. "Hosted" is an https gateway elsewhere (the web's
/// `https:` page), "local" no address or a loopback host; with no address there is no link.
enum ResumeConnection {
    nonisolated static func isHosted(_ gateway: URL?) -> Bool {
        guard let host = gateway?.host()?.lowercased() else { return false }
        return !GatewaySettings.LOOPBACK.contains(host)
    }

    nonisolated static func heading(hosted: Bool) -> String {
        hosted ? "Resume Builder couldn’t finish opening" : "Resume Builder is not connected"
    }

    /// The web's local copy on the Mac, where the workspace runs; on iPhone and iPad it runs on
    /// another computer, reached through the gateway address.
    nonisolated static func message(hosted: Bool, regularWidth: Bool, mac: Bool = GatewaySettings.isMac) -> String {
        if hosted { return "The editor did not finish opening. Retry, or open it directly. Your saved work is unchanged." }
        if mac { return "Open “Start WSP Workspace.command” in the interview folder, then reconnect. Your saved resumes remain on this computer." }
        return "Start the Wall Street Prep workspace on your computer and set its address \(GatewaySettings.place(regularWidth: regularWidth, mac: false)), then reconnect. Your saved resumes stay in that workspace."
    }

    /// The editor itself when hosted, the full local workspace's Resume Builder otherwise; none
    /// without a gateway address.
    nonisolated static func recovery(gateway: URL?) -> (label: String, url: URL)? {
        guard let gateway else { return nil }
        if isHosted(gateway) {
            return URL(string: "\(gateway.absoluteString)/resume-builder/").map { (label: "Open editor directly", url: $0) }
        }
        return GatewaySettings.workspacePage(gateway, hash: "resume-builder")
            .map { (label: "Open the full local workspace", url: $0) }
    }
}

#Preview("Resume Builder") {
    ResumeBuilderView()
        .environment(Router())
}
