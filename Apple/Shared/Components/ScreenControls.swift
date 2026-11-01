import SwiftUI

// A screen's own bar controls (the question page's Filters and Contents, Home's "…", a mock's End
// and round pill), where the web keeps them: at the right of its top row. On iOS that is the
// navigation bar's primary-action slot, its trailing edge. On the Mac the primary action is the
// toolbar's leading edge (Apple's docs for `ToolbarItemPlacement.primaryAction`), so there the
// controls take the automatic place after a flexible spacer, which keeps them at the trailing
// end (senior review 0e1e3f6, MAJOR 3). New chat and New conversation keep `.primaryAction`, as
// the spec places them.

/// The screen's own bar controls, trailing on every platform.
struct ScreenControls<Content: View>: ToolbarContent {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    @ToolbarContentBuilder var body: some ToolbarContent {
        #if os(macOS)
        ToolbarSpacer(.flexible)
        ToolbarItemGroup(placement: .automatic) { content }
        .sharedBackgroundVisibility(.hidden)
        #else
        ToolbarItemGroup(placement: .primaryAction) { content }
        .sharedBackgroundVisibility(.hidden)
        #endif
    }
}
