import SwiftUI
import Testing
@testable import WSPPrep

/// A callback box wired the way ResumeEditorView.body wires its boxes (bindings captured, never the
/// provider) doesn't keep the provider's state alive. SwiftUI's @State only lives inside a view,
/// so the provider here is a class holding what the editor's @State holds: the box and the state.
@MainActor struct EnvActionTests {
    /// The state a binding points at (the editor's toast).
    final class Toast { var text: String? }

    @MainActor final class Provider {
        let box = ActionBox<String>()
        let toast = Toast()

        /// The editor's wiring: the closure holds a binding to the state, not `self`.
        func wire() {
            let toastNow = Binding(get: { [toast] in toast.text }, set: { [toast] in toast.text = $0 })
            box.run = { toastNow.wrappedValue = $0 }
        }
    }

    @Test func aBoxWiredWithBindingsReleasesItsProvidersState() {
        weak var state: Toast?
        do {
            let provider = Provider()
            provider.wire()
            state = provider.toast
            let action = EnvAction(provider.box)
            action("Saved.")
            #expect(provider.toast.text == "Saved.")
        }
        #expect(state == nil)
    }
}
